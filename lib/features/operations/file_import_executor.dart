import 'dart:io';

import '../files/file_import_service.dart';

import 'file_transfer_engine.dart';
import 'operation_controller.dart';
import 'operation_executor.dart';
import 'operation_models.dart';
import 'operation_path_utils.dart';
import 'operation_recovery_journal.dart';

class FileImportExecutor extends OperationExecutor {
  static const int _chunkSize = 1024 * 1024;

  final OperationRecoveryJournal _journal = OperationRecoveryJournal.instance;

  @override
  OperationBackend get backend => OperationBackend.fileImport;

  @override
  bool supports(OperationRequest request) {
    return request.backend == backend && request.type == OperationType.copy;
  }

  @override
  OperationCapabilities capabilitiesFor(
    OperationRequest request,
  ) {
    return const OperationCapabilities(
      supportsByteProgress: true,
      supportsPause: true,
      supportsCancellation: true,
      supportsRecovery: false,
    );
  }

  Future<void> _ensureJournalAvailable() async {
    await _journal.initialize();

    if (!_journal.isInitialized || _journal.isWriteBlocked) {
      throw const OperationValidationException(
        'The recovery journal is unavailable. '
        'Imports cannot continue safely.',
      );
    }
  }

  void _ensureRecoverySafePath(String path) {
    for (final record in _journal.pendingRecords) {
      if (record.backend == OperationBackend.androidSaf) {
        continue;
      }

      final protectedPaths = <String?>[
        record.sourcePath,
        record.destinationPath,
        record.stagingPath,
        record.workspacePath,
        record.backupPath,
        record.sourceQuarantinePath,
        record.sourceWorkspacePath,
      ];

      for (final protectedPath in protectedPaths) {
        if (protectedPath == null || protectedPath.trim().isEmpty) {
          continue;
        }

        if (OperationPathUtils.pathsOverlap(
          path,
          protectedPath,
        )) {
          throw const OperationValidationException(
            'This path is associated with an '
            'unfinished recovery record. '
            'Review the existing operation first.',
          );
        }
      }
    }
  }

  @override
  Future<void> validate(
    OperationRequest request,
  ) async {
    if (!Platform.isAndroid && !Platform.isWindows) {
      throw const OperationValidationException(
        'File imports are not supported '
        'on this platform.',
      );
    }

    if (!supports(request)) {
      throw const OperationValidationException(
        'Unsupported import operation.',
      );
    }

    if (request.items.isEmpty) {
      throw const OperationValidationException(
        'No files were selected for import.',
      );
    }

    final destination = request.destination;

    if (destination == null || destination.trim().isEmpty) {
      throw const OperationValidationException(
        'Import destination is missing.',
      );
    }

    if (request.conflictPolicy == OperationConflictPolicy.replace) {
      throw const OperationValidationException(
        'Replacing existing imported files '
        'is not currently supported.',
      );
    }

    await _ensureJournalAvailable();

    await FileImportService.validateImportDestination(
      destination,
    );

    final sources = <String>{};

    for (final item in request.items) {
      if (item.isDirectory) {
        throw const OperationValidationException(
          'Folder imports are not supported.',
        );
      }

      final normalized = OperationPathUtils.normalize(
        item.source,
      );

      if (!sources.add(normalized)) {
        throw const OperationValidationException(
          'Duplicate prepared import source.',
        );
      }

      OperationPathUtils.validateName(item.name);

      await FileImportService.validatePreparedItem(item);

      _ensureRecoverySafePath(item.source);
    }
  }

  @override
  Future<OperationResult> execute({
    required OperationRequest request,
    required OperationController controller,
    required OperationProgressCallback onProgress,
    required OperationConflictCallback onConflict,
  }) async {
    final context = OperationExecutionContext(
      request: request,
      controller: controller,
      onProgress: onProgress,
      onConflict: onConflict,
    );

    final state = _ImportExecutionState();

    final speedMeter = TransferSpeedMeter();

    context.start();

    void report({
      String? currentItem,
      double speed = 0,
    }) {
      context.reportProgress(
        processedBytes: state.processedBytes,
        totalBytes: state.totalBytes,
        completedItems: state.completedItems,
        failedItems: state.failures.length,
        skippedItems: state.skippedItems,
        recoveryRequiredItems: state.recoveryItems.length,
        bytesPerSecond: speed,
        currentItem: currentItem,
      );
    }

    OperationResult buildResult({
      bool cancelled = false,
    }) {
      return OperationResult(
        successfulItems: state.completedItems,
        skippedItems: state.skippedItems,
        failures: state.failures,
        recoveryItems: state.recoveryItems,
        cancelled: cancelled,
        successfulSources: state.successfulSources,
      );
    }

    try {
      await context.checkpoint();

      await validate(request);

      final destinationPath = request.destination!;

      state.totalBytes = await _calculateTotalBytes(
        request.items,
        controller,
      );

      report();

      for (var index = 0; index < request.items.length; index++) {
        await context.checkpoint();

        final item = request.items[index];

        final previousBytes = state.processedBytes;

        report(currentItem: item.name);

        speedMeter.reset();
        speedMeter.resume(previousBytes);

        try {
          await _ensureJournalAvailable();

          await FileImportService.validatePreparedItem(
            item,
          );

          await FileImportService.validateImportDestination(
            destinationPath,
          );

          _ensureRecoverySafePath(item.source);

          final target = await _resolveDestination(
            item: item,
            destinationPath: destinationPath,
            context: context,
          );

          if (target == null) {
            state.skippedItems++;
            continue;
          }

          _ensureRecoverySafePath(target.path);

          await context.checkpoint();

          await _importSingleFile(
            operationId: request.id,
            item: item,
            target: target,
            destinationPath: destinationPath,
            controller: controller,
            onBytes: (bytes) {
              state.processedBytes = previousBytes + bytes;

              final speed = speedMeter.update(
                state.processedBytes,
              );

              report(
                currentItem: item.name,
                speed: controller.isPaused ? 0 : speed,
              );
            },
            onActivity: (activity) {
              speedMeter.pause();

              report(
                currentItem: '$activity ${item.name}',
              );
            },
          );

          // Record success only after transfer,
          // verification, workspace cleanup and
          // recovery journal completion succeed.
          state.successfulSources.add(item.source);
          state.completedItems++;
        } on _ImportRecoveryException catch (error) {
          state.recoveryItems.add(
            OperationRecoveryItem(
              source: item.source,
              name: item.name,
              destination: error.destination,
              recoveryRecordId: error.recoveryRecordId,
              message: error.message,
              destinationPublished: error.destinationPublished,
              destinationVerified: error.destinationVerified,
              sourceRemoved: false,
            ),
          );

          // Stop this batch after an uncertain
          // filesystem or journal outcome.
          for (var remaining = index + 1;
              remaining < request.items.length;
              remaining++) {
            final pending = request.items[remaining];

            state.failures.add(
              OperationFailure(
                source: pending.source,
                name: pending.name,
                message: 'Not attempted because an '
                    'earlier import requires recovery.',
                retryable: false,
              ),
            );
          }

          return buildResult(
            cancelled: controller.isCancelled,
          );
        } on OperationCancelledException {
          rethrow;
        } catch (error) {
          final retryable = await _canRetrySource(item);

          state.failures.add(
            OperationFailure(
              source: item.source,
              name: item.name,
              message: error.toString(),
              retryable: retryable,
            ),
          );

          if (_journal.isWriteBlocked) {
            for (var remaining = index + 1;
                remaining < request.items.length;
                remaining++) {
              final pending = request.items[remaining];

              state.failures.add(
                OperationFailure(
                  source: pending.source,
                  name: pending.name,
                  message: 'Not attempted because the '
                      'recovery journal is unavailable.',
                  retryable: false,
                ),
              );
            }

            return buildResult();
          }
        } finally {
          speedMeter.stop();
          report();
        }

        if (controller.isCancelled) {
          return buildResult(
            cancelled: true,
          );
        }
      }

      return buildResult();
    } on OperationCancelledException {
      return buildResult(
        cancelled: true,
      );
    } finally {
      speedMeter.stop();
      context.stop();
      report();
    }
  }

  Future<int?> _calculateTotalBytes(
    List<OperationItem> items,
    OperationController controller,
  ) async {
    var total = 0;

    for (final item in items) {
      await controller.checkpoint();

      try {
        await FileImportService.validatePreparedItem(
          item,
        );

        total += await File(
          item.source,
        ).length();
      } on OperationCancelledException {
        rethrow;
      } catch (_) {
        return null;
      }
    }

    return total;
  }

  Future<File?> _resolveDestination({
    required OperationItem item,
    required String destinationPath,
    required OperationExecutionContext context,
  }) async {
    OperationPathUtils.validateName(item.name);

    final originalTarget = File(
      OperationPathUtils.join(
        destinationPath,
        item.name,
      ),
    );

    _ensureRecoverySafePath(
      originalTarget.path,
    );

    final existingType = await FileSystemEntity.type(
      originalTarget.path,
      followLinks: false,
    );

    if (existingType == FileSystemEntityType.notFound) {
      return originalTarget;
    }

    final policy = await context.resolveConflict(
      source: item.source,
      destination: originalTarget.path,
      name: item.name,
      isDirectory: false,
    );

    await context.checkpoint();

    switch (policy) {
      case OperationConflictPolicy.skip:
        return null;

      case OperationConflictPolicy.keepBoth:
        final availablePath = await OperationPathUtils.findAvailableName(
          destinationFolder: destinationPath,
          originalName: item.name,
          isDirectory: false,
          forceSuffix: true,
        );

        _ensureRecoverySafePath(
          availablePath,
        );

        return File(availablePath);

      case OperationConflictPolicy.replace:
        throw const OperationValidationException(
          'Replacing existing imported files '
          'is not currently supported. '
          'Choose Keep both or Skip.',
        );

      case OperationConflictPolicy.ask:
        throw const OperationValidationException(
          'Import conflict was not resolved.',
        );
    }
  }

  Future<void> _importSingleFile({
    required String operationId,
    required OperationItem item,
    required File target,
    required String destinationPath,
    required OperationController controller,
    required void Function(int bytes) onBytes,
    required void Function(String activity) onActivity,
  }) async {
    await controller.checkpoint();

    await _ensureJournalAvailable();

    await FileImportService.validatePreparedItem(item);

    await FileImportService.validateImportDestination(
      destinationPath,
    );

    _ensureRecoverySafePath(item.source);
    _ensureRecoverySafePath(target.path);

    if (!OperationPathUtils.samePath(
      target.parent.path,
      destinationPath,
    )) {
      throw const OperationValidationException(
        'Invalid import target location.',
      );
    }

    OperationPathUtils.validateName(
      OperationPathUtils.basename(target.path),
    );

    final source = File(item.source);

    await _ensureRegularFile(source);

    final sourceStat = await source.stat();

    if (sourceStat.type != FileSystemEntityType.file) {
      throw const OperationValidationException(
        'Prepared import source is unavailable.',
      );
    }

    await _ensureTargetAbsent(target);

    Directory? workspace;
    File? stagedFile;

    String? recoveryRecordId;

    var publicationIntent = false;
    var targetCreated = false;
    var destinationVerified = false;

    try {
      // Record the transaction before writing
      // any destination data.
      final record = await _journal.begin(
        operationId: operationId,
        type: OperationType.copy,
        backend: backend,
        sourcePath: source.path,
        destinationPath: target.path,
        isDirectory: false,
      );

      recoveryRecordId = record.id;

      await controller.checkpoint();

      workspace = await Directory(
        destinationPath,
      ).createTemp(
        '.smartvault_import_',
      );

      stagedFile = File(
        OperationPathUtils.join(
          workspace.path,
          'payload',
        ),
      );

      await _journal.update(
        id: recoveryRecordId,
        phase: RecoveryPhase.staging,
        workspacePath: workspace.path,
        stagingPath: stagedFile.path,
      );

      await _ensureWorkspace(
        workspace: workspace,
        destinationPath: destinationPath,
      );

      await stagedFile.create(
        exclusive: true,
      );

      final copiedBytes = await _copyContents(
        source: source,
        destination: stagedFile,
        controller: controller,
        onBytes: onBytes,
      );

      await controller.checkpoint();

      await FileImportService.validatePreparedItem(item);

      _ensureUnchanged(
        sourceStat,
        await source.stat(),
        source.path,
      );

      if (copiedBytes != sourceStat.size ||
          await stagedFile.length() != sourceStat.size) {
        throw FileSystemException(
          'Import staging size mismatch.',
          stagedFile.path,
        );
      }

      onActivity('Verifying');

      await _verifyFiles(
        source: source,
        destination: stagedFile,
        controller: controller,
      );

      await _journal.update(
        id: recoveryRecordId,
        phase: RecoveryPhase.staged,
      );

      await controller.checkpoint();

      await FileImportService.validateImportDestination(
        destinationPath,
      );

      await _ensureWorkspace(
        workspace: workspace,
        destinationPath: destinationPath,
      );

      await _ensureRegularFile(stagedFile);

      await _ensureTargetAbsent(target);

      // Once publishing is recorded, an
      // uncertain outcome requires inspection.
      await _journal.update(
        id: recoveryRecordId,
        phase: RecoveryPhase.publishing,
      );

      publicationIntent = true;

      await controller.checkpoint();

      onActivity('Publishing');

      // Exclusive creation prevents normal
      // existing-file overwrite conflicts.
      await target.create(
        exclusive: true,
      );

      targetCreated = true;

      await _journal.markDestinationPublished(
        recoveryRecordId,
      );

      final publishedBytes = await _copyContents(
        source: stagedFile,
        destination: target,
        controller: controller,
      );

      if (publishedBytes != sourceStat.size) {
        throw FileSystemException(
          'Published import size mismatch.',
          target.path,
        );
      }

      await _journal.update(
        id: recoveryRecordId,
        phase: RecoveryPhase.verifying,
      );

      onActivity('Verifying destination');

      await _verifyFiles(
        source: source,
        destination: target,
        controller: controller,
      );

      await FileImportService.validatePreparedItem(item);

      await FileImportService.validateImportDestination(
        destinationPath,
      );

      _ensureUnchanged(
        sourceStat,
        await source.stat(),
        source.path,
      );

      destinationVerified = true;

      await _journal.markDestinationVerified(
        recoveryRecordId,
      );

      onActivity('Finalizing');

      await _journal.update(
        id: recoveryRecordId,
        phase: RecoveryPhase.cleanupPending,
      );

      // Only the transaction's temporary
      // workspace is cleaned here.
      // Prepared sources remain untouched.
      await _cleanupWorkspace(
        workspace: workspace,
        stagedFile: stagedFile,
        destinationPath: destinationPath,
      );

      await _journal.complete(
        recoveryRecordId,
      );
    } catch (error) {
      if (publicationIntent || targetCreated || destinationVerified) {
        // Do not delete or overwrite an
        // uncertain destination. Another
        // process may have modified it.
        final message = 'Import requires recovery: $error\n'
            'The destination may contain '
            'incomplete or verified data. '
            'The prepared source has been '
            'retained for inspection.';

        await _markNeedsAttention(
          recoveryRecordId,
          message,
        );

        throw _ImportRecoveryException(
          destination: target.path,
          recoveryRecordId: recoveryRecordId,
          message: message,
          destinationPublished: targetCreated,
          destinationVerified: destinationVerified,
        );
      }

      // Publication has not started.
      // Clean only the known workspace.
      try {
        await _cleanupWorkspace(
          workspace: workspace,
          stagedFile: stagedFile,
          destinationPath: destinationPath,
        );

        if (recoveryRecordId != null) {
          await _journal.markRolledBack(
            recoveryRecordId,
            message: 'Import stopped before publication: '
                '$error',
          );
        }
      } catch (cleanupError) {
        final message = 'Import stopped before publication: '
            '$error\n'
            'Temporary workspace cleanup '
            'or journal finalization failed: '
            '$cleanupError';

        await _markNeedsAttention(
          recoveryRecordId,
          message,
        );

        throw _ImportRecoveryException(
          destination: target.path,
          recoveryRecordId: recoveryRecordId,
          message: message,
          destinationPublished: false,
          destinationVerified: false,
        );
      }

      rethrow;
    }
  }

  Future<int> _copyContents({
    required File source,
    required File destination,
    required OperationController controller,
    void Function(int bytes)? onBytes,
  }) async {
    await controller.checkpoint();

    await _ensureRegularFile(source);
    await _ensureRegularFile(destination);

    RandomAccessFile? input;
    RandomAccessFile? output;

    var copiedBytes = 0;

    try {
      input = await source.open(
        mode: FileMode.read,
      );

      output = await destination.open(
        mode: FileMode.write,
      );

      while (true) {
        await controller.checkpoint();

        final chunk = await input.read(_chunkSize);

        if (chunk.isEmpty) {
          break;
        }

        await controller.checkpoint();

        await output.writeFrom(chunk);

        copiedBytes += chunk.length;

        onBytes?.call(copiedBytes);
      }

      await output.flush();

      await output.close();
      output = null;

      await input.close();
      input = null;

      return copiedBytes;
    } finally {
      await _closeQuietly(input);
      await _closeQuietly(output);
    }
  }

  Future<void> _ensureTargetAbsent(
    File target,
  ) async {
    final type = await FileSystemEntity.type(
      target.path,
      followLinks: false,
    );

    if (type != FileSystemEntityType.notFound) {
      throw FileSystemException(
        'Import destination already exists.',
        target.path,
      );
    }
  }

  Future<void> _ensureRegularFile(
    File file,
  ) async {
    final type = await FileSystemEntity.type(
      file.path,
      followLinks: false,
    );

    if (type != FileSystemEntityType.file) {
      throw FileSystemException(
        'Expected a regular file.',
        file.path,
      );
    }

    final resolved = await file.resolveSymbolicLinks();

    if (!OperationPathUtils.samePath(
      resolved,
      file.path,
    )) {
      throw FileSystemException(
        'Unexpected symbolic link or '
        'redirected file path.',
        file.path,
      );
    }
  }

  Future<void> _ensureWorkspace({
    required Directory workspace,
    required String destinationPath,
  }) async {
    await FileImportService.validateImportDestination(
      destinationPath,
    );

    if (!OperationPathUtils.samePath(
      workspace.parent.path,
      destinationPath,
    )) {
      throw FileSystemException(
        'Invalid import workspace location.',
        workspace.path,
      );
    }

    final name = OperationPathUtils.basename(
      workspace.path,
    );

    if (!name.startsWith(
      '.smartvault_import_',
    )) {
      throw FileSystemException(
        'Invalid import workspace name.',
        workspace.path,
      );
    }

    final type = await FileSystemEntity.type(
      workspace.path,
      followLinks: false,
    );

    if (type != FileSystemEntityType.directory) {
      throw FileSystemException(
        'Import workspace is not a '
        'regular directory.',
        workspace.path,
      );
    }

    final resolved = await workspace.resolveSymbolicLinks();

    if (!OperationPathUtils.samePath(
      resolved,
      workspace.path,
    )) {
      throw FileSystemException(
        'Import workspace was redirected.',
        workspace.path,
      );
    }
  }

  Future<void> _cleanupWorkspace({
    required Directory? workspace,
    required File? stagedFile,
    required String destinationPath,
  }) async {
    if (workspace == null) {
      return;
    }

    await FileImportService.validateImportDestination(
      destinationPath,
    );

    final workspaceType = await FileSystemEntity.type(
      workspace.path,
      followLinks: false,
    );

    if (workspaceType == FileSystemEntityType.notFound) {
      return;
    }

    await _ensureWorkspace(
      workspace: workspace,
      destinationPath: destinationPath,
    );

    final entries = await workspace.list(followLinks: false).toList();

    for (final entry in entries) {
      if (stagedFile == null ||
          !OperationPathUtils.samePath(
            entry.path,
            stagedFile.path,
          )) {
        throw FileSystemException(
          'Unexpected workspace contents. '
          'Automatic cleanup was stopped.',
          workspace.path,
        );
      }
    }

    if (stagedFile != null) {
      final expectedPath = OperationPathUtils.join(
        workspace.path,
        'payload',
      );

      if (!OperationPathUtils.samePath(
        stagedFile.path,
        expectedPath,
      )) {
        throw FileSystemException(
          'Invalid staged file location.',
          stagedFile.path,
        );
      }

      final type = await FileSystemEntity.type(
        stagedFile.path,
        followLinks: false,
      );

      if (type == FileSystemEntityType.file) {
        await _ensureRegularFile(stagedFile);

        await stagedFile.delete();
      } else if (type != FileSystemEntityType.notFound) {
        throw FileSystemException(
          'Unexpected staged file type.',
          stagedFile.path,
        );
      }
    }

    // Never recursively delete a workspace.
    await workspace.delete();
  }

  Future<void> _markNeedsAttention(
    String? recoveryRecordId,
    String message,
  ) async {
    if (recoveryRecordId == null) {
      return;
    }

    try {
      await _journal.markNeedsAttention(
        recoveryRecordId,
        message: message,
      );
    } catch (_) {
      // Preserve the existing journal record.
      // The operation result will still
      // report that recovery is required.
    }
  }

  Future<void> _verifyFiles({
    required File source,
    required File destination,
    required OperationController controller,
  }) async {
    await controller.checkpoint();

    await _ensureRegularFile(source);
    await _ensureRegularFile(destination);

    final sourceBefore = await source.stat();

    final destinationBefore = await destination.stat();

    if (sourceBefore.type != FileSystemEntityType.file ||
        destinationBefore.type != FileSystemEntityType.file) {
      throw const OperationValidationException(
        'Import verification requires '
        'regular files.',
      );
    }

    if (sourceBefore.size != destinationBefore.size) {
      throw FileSystemException(
        'Imported file size verification failed.',
        destination.path,
      );
    }

    RandomAccessFile? sourceHandle;
    RandomAccessFile? destinationHandle;

    try {
      sourceHandle = await source.open(
        mode: FileMode.read,
      );

      destinationHandle = await destination.open(
        mode: FileMode.read,
      );

      var remaining = sourceBefore.size;

      while (remaining > 0) {
        await controller.checkpoint();

        final count = remaining < _chunkSize ? remaining : _chunkSize;

        final sourceBytes = await sourceHandle.read(count);

        final destinationBytes = await destinationHandle.read(count);

        if (sourceBytes.length != count || destinationBytes.length != count) {
          throw FileSystemException(
            'Unexpected end of file during '
            'import verification.',
            destination.path,
          );
        }

        for (var index = 0; index < count; index++) {
          if (sourceBytes[index] != destinationBytes[index]) {
            throw FileSystemException(
              'Imported file content '
              'verification failed.',
              destination.path,
            );
          }
        }

        remaining -= count;
      }

      await controller.checkpoint();

      final sourceExtra = await sourceHandle.read(1);

      final destinationExtra = await destinationHandle.read(1);

      if (sourceExtra.isNotEmpty || destinationExtra.isNotEmpty) {
        throw FileSystemException(
          'File size changed during verification.',
          destination.path,
        );
      }

      await _ensureRegularFile(source);
      await _ensureRegularFile(destination);

      _ensureUnchanged(
        sourceBefore,
        await source.stat(),
        source.path,
      );

      _ensureUnchanged(
        destinationBefore,
        await destination.stat(),
        destination.path,
      );
    } finally {
      await _closeQuietly(sourceHandle);
      await _closeQuietly(destinationHandle);
    }
  }

  void _ensureUnchanged(
    FileStat before,
    FileStat after,
    String path,
  ) {
    if (before.type != after.type ||
        before.size != after.size ||
        before.modified != after.modified ||
        before.changed != after.changed) {
      throw FileSystemException(
        'File changed during import.',
        path,
      );
    }
  }

  Future<bool> _canRetrySource(
    OperationItem item,
  ) async {
    try {
      await _ensureJournalAvailable();

      await FileImportService.validatePreparedItem(item);

      _ensureRecoverySafePath(item.source);

      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _closeQuietly(
    RandomAccessFile? handle,
  ) async {
    if (handle == null) {
      return;
    }

    try {
      await handle.close();
    } catch (_) {
      // Preserve the original operation error.
    }
  }
}

class _ImportExecutionState {
  int processedBytes = 0;
  int? totalBytes;

  int completedItems = 0;
  int skippedItems = 0;

  // Exact prepared source paths belonging to
  // successfully finalized imports.
  final Set<String> successfulSources = <String>{};

  final List<OperationFailure> failures = [];

  final List<OperationRecoveryItem> recoveryItems = [];
}

class _ImportRecoveryException implements Exception {
  final String destination;
  final String? recoveryRecordId;
  final String message;

  final bool destinationPublished;
  final bool destinationVerified;

  const _ImportRecoveryException({
    required this.destination,
    required this.message,
    required this.destinationPublished,
    required this.destinationVerified,
    this.recoveryRecordId,
  });

  @override
  String toString() => message;
}
