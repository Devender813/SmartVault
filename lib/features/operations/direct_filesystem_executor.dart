import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../files/file_import_service.dart';

import 'file_transfer_engine.dart';
import 'operation_controller.dart';
import 'operation_executor.dart';
import 'operation_models.dart';
import 'operation_path_utils.dart';
import 'operation_recovery_journal.dart';
import 'operation_safety_service.dart';
import 'operation_transfer_transaction.dart';

class DirectFilesystemExecutor extends OperationExecutor {
  @override
  final OperationBackend backend;

  final OperationTransferTransaction _transaction =
      OperationTransferTransaction();

  final OperationRecoveryJournal _journal = OperationRecoveryJournal.instance;

  final Set<String> _internalProtectedPaths = {};

  // Runtime-only authorization for reviewed cleanup. Interrupted requests
  // are never replayed and do not carry these closures in history.
  static final cleanupChecks =
      Expando<Future<void> Function(OperationController)>();
  final bool allowFolderReplacement;
  DirectFilesystemExecutor({
    this.allowFolderReplacement = true,
    required this.backend,
  }) {
    if (backend != OperationBackend.windows &&
        backend != OperationBackend.androidSharedStorage) {
      throw ArgumentError(
        'Direct filesystem operations require '
        'Windows or Android Shared Storage.',
      );
    }
  }

  @override
  OperationCapabilities capabilitiesFor(
    OperationRequest request,
  ) {
    return OperationCapabilities(
      supportsByteProgress: request.isTransfer,
      supportsPause: request.isTransfer,
      supportsCancellation: true,
      supportsRecovery: false,
    );
  }

  Future<void> _initializeProtection() async {
    await _journal.initialize();

    _ensureJournalAvailable();

    final supportDirectory = await getApplicationSupportDirectory();

    final importStaging = await FileImportService.getStagingDirectory();

    final paths = <String>{
      importStaging.path,
      OperationPathUtils.join(
        supportDirectory.path,
        'operations',
      ),
      OperationPathUtils.join(
        supportDirectory.path,
        'operation_recovery',
      ),
    };

    final resolvedSupport = await supportDirectory.resolveSymbolicLinks();

    paths.add(
      OperationPathUtils.join(
        resolvedSupport,
        'import_staging',
      ),
    );

    paths.add(
      OperationPathUtils.join(
        resolvedSupport,
        'operations',
      ),
    );

    paths.add(
      OperationPathUtils.join(
        resolvedSupport,
        'operation_recovery',
      ),
    );

    paths.add(
      await importStaging.resolveSymbolicLinks(),
    );

    _internalProtectedPaths
      ..clear()
      ..addAll(paths);
  }

  void _ensureJournalAvailable() {
    if (!_journal.isInitialized || _journal.isWriteBlocked) {
      throw const OperationValidationException(
        'The recovery journal is unavailable. '
        'Filesystem changes are blocked.',
      );
    }
  }

  @override
  Future<void> validate(
    OperationRequest request,
  ) async {
    if (request.reviewedCleanup &&
        (request.items.length != 1 ||
            cleanupChecks[request] == null ||
            (request.type != OperationType.delete &&
                request.type != OperationType.move) ||
            (request.type == OperationType.move &&
                request.items.single.isDirectory))) {
      throw const OperationValidationException(
          'Cleanup approval expired. Rescan and review the item again.');
    }
    if (!supports(request)) {
      throw const OperationValidationException(
        'Incorrect operation backend.',
      );
    }

    if (request.items.isEmpty) {
      throw const OperationValidationException(
        'No items selected.',
      );
    }

    if ((request.type == OperationType.rename ||
            request.type == OperationType.createFolder) &&
        request.items.length != 1) {
      throw const OperationValidationException(
        'This operation requires exactly one item.',
      );
    }

    await _initializeProtection();

    if (request.isTransfer) {
      final destination = request.destination;

      if (destination == null) {
        throw const OperationValidationException(
          'No destination folder selected.',
        );
      }

      await OperationPathUtils.ensureDestination(
        destination,
        backend,
      );

      _ensureRecoverySafePath(
        destination,
        includeAncestors: false,
      );
    }

    if (request.type == OperationType.rename ||
        request.type == OperationType.createFolder) {
      final name = request.newName;

      if (name == null) {
        throw const OperationValidationException(
          'A name is required.',
        );
      }

      OperationPathUtils.validateName(name);
    }

    for (final item in request.items) {
      OperationPathUtils.validatePath(
        item.source,
        backend,
        allowRoot: request.type == OperationType.createFolder,
      );

      if (request.type == OperationType.createFolder) {
        final target = OperationPathUtils.join(
          item.source,
          request.newName!,
        );

        _ensureRecoverySafePath(target);
      } else {
        _ensureRecoverySafePath(item.source);
      }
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

    final state = _ExecutionState();
    final verifiedSources = <String>[];

    final speedMeter = TransferSpeedMeter();

    final items = OperationPathUtils.removeNestedSelections(
      request.items,
    );

    state.skippedItems = request.items.length - items.length;

    context.start();

    void report({
      String? currentItem,
      bool transferring = false,
    }) {
      context.reportProgress(
        processedBytes: state.processedBytes,
        totalBytes: state.totalBytes,
        completedItems: state.completedItems,
        failedItems: state.failures.length,
        skippedItems: state.skippedItems,
        recoveryRequiredItems: state.recoveryItems.length,
        bytesPerSecond: transferring && !controller.isPaused
            ? speedMeter.update(
                state.processedBytes,
              )
            : 0,
        currentItem: currentItem,
      );
    }

    OperationResult buildResult({
      bool cancelled = false,
    }) {
      return OperationResult(
        successfulItems: state.completedItems,
        successfulSources: verifiedSources,
        skippedItems: state.skippedItems,
        recoveryItems: state.recoveryItems,
        failures: state.failures,
        cancelled: cancelled,
      );
    }

    try {
      await context.checkpoint();

      await validate(request);

      if (request.isTransfer) {
        state.totalBytes = await _calculateTotalSize(
          items,
          controller,
        );
      }

      report();

      for (var index = 0; index < items.length; index++) {
        await context.checkpoint();

        final item = items[index];

        final previousBytes = state.processedBytes;

        report(
          currentItem: item.name,
        );

        speedMeter.reset();

        speedMeter.resume(previousBytes);

        try {
          final outcome = await _executeItem(
            item: item,
            context: context,
            onBytes: (bytes, currentFile) {
              state.processedBytes = previousBytes + bytes;

              report(
                currentItem: currentFile,
                transferring: true,
              );
            },
            onPhase: (phase) {
              if (phase == RecoveryPhase.staging) {
                speedMeter.resume(
                  state.processedBytes,
                );
              } else {
                speedMeter.pause();
              }

              report(
                currentItem: '${_phaseLabel(phase)}: '
                    '${item.name}',
              );
            },
          );

          switch (outcome.status) {
            case _ItemStatus.completed:
              state.completedItems++;
              if (request.isTransfer) verifiedSources.add(item.source);
              break;

            case _ItemStatus.skipped:
              state.skippedItems++;
              break;

            case _ItemStatus.requiresRecovery:
              state.recoveryItems.add(
                outcome.recoveryItem!,
              );
              break;
          }
        } on OperationCancelledException {
          final recovery = _pendingRecovery(
            item,
            request,
            'Transfer cancelled.',
          );

          if (recovery != null) {
            state.recoveryItems.add(recovery);
          }

          rethrow;
        } catch (error) {
          final recovery = _pendingRecovery(
            item,
            request,
            error.toString(),
          );

          if (recovery != null) {
            state.recoveryItems.add(recovery);
          } else {
            state.failures.add(
              OperationFailure(
                source: item.source,
                name: item.name,
                message: error.toString(),
                retryable: false,
              ),
            );
          }
        } finally {
          speedMeter.stop();
        }

        report();

        if (controller.isCancelled) {
          return buildResult(
            cancelled: true,
          );
        }

        // Stop the remaining batch if recovery
        // is required or journal writes failed.
        if (state.recoveryItems.isNotEmpty ||
            _journal.isWriteBlocked ||
            !_journal.isInitialized) {
          for (var remaining = index + 1;
              remaining < items.length;
              remaining++) {
            final pending = items[remaining];

            state.failures.add(
              OperationFailure(
                source: pending.source,
                name: pending.name,
                message: 'Not attempted because an '
                    'earlier operation requires '
                    'recovery or the recovery '
                    'journal is unavailable.',
                retryable: false,
              ),
            );
          }

          return buildResult();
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

  OperationRecoveryItem? _pendingRecovery(
    OperationItem item,
    OperationRequest request,
    String message,
  ) {
    if (!request.isTransfer) {
      return null;
    }

    for (final record in _journal.pendingRecords) {
      // Recovery attribution must still match
      // the exact operation and backend.
      if (record.operationId == request.id &&
          record.backend == backend &&
          OperationPathUtils.samePath(
            record.sourcePath,
            item.source,
          )) {
        return OperationRecoveryItem(
          source: item.source,
          name: item.name,
          destination: record.destinationPath,
          recoveryRecordId: record.id,
          message: message,
          destinationPublished: record.destinationPublished,
          // Historical verification does not
          // prove the current file is unchanged.
          destinationVerified: false,
          sourceRemoved: record.sourceRemoved,
        );
      }
    }

    return null;
  }

  bool _matchesProtectedPath(
    String path,
    String protectedPath, {
    required bool includeAncestors,
  }) {
    if (includeAncestors) {
      return OperationPathUtils.pathsOverlap(
        path,
        protectedPath,
      );
    }

    // A destination folder may contain protected
    // files without being protected in its entirety.
    // The actual target is checked separately.
    return OperationPathUtils.samePath(
          path,
          protectedPath,
        ) ||
        OperationPathUtils.isInside(
          path,
          protectedPath,
        );
  }

  void _ensureRecoverySafePath(
    String path, {
    bool includeAncestors = true,
  }) {
    _ensureJournalAvailable();

    if (_internalProtectedPaths.isEmpty) {
      throw const OperationValidationException(
        'Internal filesystem protection '
        'has not been initialized.',
      );
    }

    // Protect staging, history and recovery data,
    // including parent folders that could remove
    // these directories through recursive actions.
    for (final protectedPath in _internalProtectedPaths) {
      if (_matchesProtectedPath(
        path,
        protectedPath,
        includeAncestors: includeAncestors,
      )) {
        throw OperationSafetyException(
          'This location contains protected '
          'SmartVault internal data.',
          recoveryPath: protectedPath,
        );
      }
    }

    // Check every filesystem recovery backend.
    // SAF uses document URIs rather than normal
    // filesystem paths and is handled separately.
    for (final record in _journal.pendingRecords) {
      if (record.backend == OperationBackend.androidSaf) {
        continue;
      }

      final protectedPaths = <String?>[
        record.sourcePath,
        record.destinationPath,
        record.stagingPath,
        record.backupPath,
        record.workspacePath,
        record.sourceQuarantinePath,
        record.sourceWorkspacePath,
      ];

      for (final protectedPath in protectedPaths) {
        if (protectedPath == null) {
          continue;
        }

        if (protectedPath.trim().isEmpty) {
          throw const OperationValidationException(
            'A recovery record contains an '
            'invalid filesystem path.',
          );
        }

        if (_matchesProtectedPath(
          path,
          protectedPath,
          includeAncestors: includeAncestors,
        )) {
          throw OperationSafetyException(
            'This item is protected by an '
            'unresolved recovery record. '
            'Record: ${record.id}',
            recoveryPath: protectedPath,
          );
        }
      }
    }
  }

  Future<void> _ensureExistingPathProtected(
    String path, {
    bool includeAncestors = true,
  }) async {
    _ensureRecoverySafePath(
      path,
      includeAncestors: includeAncestors,
    );

    final type = await FileSystemEntity.type(
      path,
      followLinks: false,
    );

    String resolved;

    if (type == FileSystemEntityType.file) {
      resolved = await File(path).resolveSymbolicLinks();
    } else if (type == FileSystemEntityType.directory) {
      resolved = await Directory(path).resolveSymbolicLinks();
    } else {
      throw FileSystemException(
        'Protected path verification requires '
        'a regular file or directory.',
        path,
      );
    }

    _ensureRecoverySafePath(
      resolved,
      includeAncestors: includeAncestors,
    );
  }

  Future<void> _ensureTargetProtected(
    String path,
  ) async {
    _ensureRecoverySafePath(path);

    final parent = File(path).parent;

    await _ensureExistingPathProtected(
      parent.path,
      includeAncestors: false,
    );

    final resolvedParent = await parent.resolveSymbolicLinks();

    final resolvedTarget = OperationPathUtils.join(
      resolvedParent,
      OperationPathUtils.basename(path),
    );

    _ensureRecoverySafePath(
      resolvedTarget,
    );

    final type = await FileSystemEntity.type(
      path,
      followLinks: false,
    );

    if (type == FileSystemEntityType.file ||
        type == FileSystemEntityType.directory) {
      await _ensureExistingPathProtected(path);
    } else if (type != FileSystemEntityType.notFound) {
      throw FileSystemException(
        'Unsafe destination filesystem type.',
        path,
      );
    }
  }

  Future<int?> _calculateTotalSize(
    List<OperationItem> items,
    OperationController controller,
  ) async {
    int total = 0;

    for (final item in items) {
      await controller.checkpoint();

      try {
        final type = await OperationPathUtils.ensureSafeEntity(
          item.source,
          backend,
        );

        await _ensureExistingPathProtected(
          item.source,
        );

        final entity = type == FileSystemEntityType.directory
            ? Directory(item.source)
            : File(item.source);

        total += await FileTransferEngine.calculateSize(
          entity,
          controller: controller,
        );
      } on OperationCancelledException {
        rethrow;
      } catch (_) {
        return null;
      }
    }

    return total;
  }

  Future<_ItemOutcome> _executeItem({
    required OperationItem item,
    required OperationExecutionContext context,
    required TransactionProgressCallback onBytes,
    required TransactionPhaseCallback onPhase,
  }) async {
    await context.checkpoint();

    _ensureJournalAvailable();

    if (context.request.type != OperationType.createFolder) {
      _ensureRecoverySafePath(item.source);

      final type = await OperationPathUtils.ensureSafeEntity(
        item.source,
        backend,
      );

      await _ensureExistingPathProtected(
        item.source,
      );

      final isDirectory = type == FileSystemEntityType.directory;

      if (isDirectory != item.isDirectory) {
        throw const OperationValidationException(
          'The selected item type has changed.',
        );
      }
    }

    switch (context.request.type) {
      case OperationType.copy:
      case OperationType.move:
        return _transfer(
          item: item,
          context: context,
          onBytes: onBytes,
          onPhase: onPhase,
        );

      case OperationType.delete:
        await context.checkpoint();

        await _ensureExistingPathProtected(
          item.source,
        );

        _ensureRecoverySafePath(item.source);

        final guard = cleanupChecks[context.request];
        if (guard != null) {
          await guard(context.controller);
          context.controller.throwIfCancelled();
          _ensureRecoverySafePath(item.source);
          if (item.isDirectory) {
            // A newly added child must make this fail, never recurse.
            await Directory(item.source).delete(recursive: false);
          } else {
            await File(item.source).delete();
          }
          return const _ItemOutcome.completed();
        }
        await OperationSafetyService.deleteSafely(
          path: item.source,
          backend: backend,
          controller: context.controller,
        );

        return const _ItemOutcome.completed();

      case OperationType.rename:
        await _rename(
          item,
          context,
        );

        return const _ItemOutcome.completed();

      case OperationType.scan:
        throw StateError('Use the read-only scan executor');
      case OperationType.createFolder:
        await _createFolder(
          item,
          context,
        );

        return const _ItemOutcome.completed();
    }
  }

  Future<_ItemOutcome> _transfer({
    required OperationItem item,
    required OperationExecutionContext context,
    required TransactionProgressCallback onBytes,
    required TransactionPhaseCallback onPhase,
  }) async {
    final sourceType = await OperationPathUtils.ensureSafeEntity(
      item.source,
      backend,
    );

    await _ensureExistingPathProtected(
      item.source,
    );

    final isDirectory = sourceType == FileSystemEntityType.directory;

    if (item.isDirectory != isDirectory) {
      throw const OperationValidationException(
        'The selected item type has changed.',
      );
    }

    final destinationFolder = context.request.destination!;

    await OperationPathUtils.validateTransferFolder(
      source: item.source,
      destinationFolder: destinationFolder,
      backend: backend,
    );

    await _ensureExistingPathProtected(
      destinationFolder,
      includeAncestors: false,
    );

    final name = OperationPathUtils.basename(
      item.source,
    );

    String destinationPath = OperationPathUtils.join(
      destinationFolder,
      name,
    );

    final sameDestination = OperationPathUtils.samePath(
      item.source,
      destinationPath,
    );

    bool replaceExisting = false;

    final existingType = await FileSystemEntity.type(
      destinationPath,
      followLinks: false,
    );

    if (sameDestination || existingType != FileSystemEntityType.notFound) {
      final decision = await context.resolveConflict(
        source: item.source,
        destination: destinationPath,
        name: name,
        isDirectory: isDirectory,
      );

      switch (decision) {
        case OperationConflictPolicy.skip:
          return const _ItemOutcome.skipped();

        case OperationConflictPolicy.keepBoth:
          destinationPath = await OperationPathUtils.findAvailableName(
            destinationFolder: destinationFolder,
            originalName: name,
            isDirectory: isDirectory,
            excludedPath: item.source,
            forceSuffix: sameDestination,
          );

          break;

        case OperationConflictPolicy.replace:
          if (isDirectory && !allowFolderReplacement)
            throw const OperationValidationException(
                'Replacing an entire folder is disabled for ZIP output. Choose Keep both or Skip.');
          if (sameDestination) {
            throw const OperationValidationException(
              'An item cannot replace itself. '
              'Choose Keep Both or Skip.',
            );
          }

          if (existingType != sourceType) {
            throw const OperationValidationException(
              'Cannot replace an item with a '
              'different filesystem type.',
            );
          }

          if (OperationPathUtils.pathsOverlap(
            item.source,
            destinationPath,
          )) {
            throw const OperationValidationException(
              'Replacement would affect the source.',
            );
          }

          await _ensureTargetProtected(
            destinationPath,
          );

          replaceExisting = true;

          break;

        case OperationConflictPolicy.ask:
          throw StateError(
            'Conflict was not resolved.',
          );
      }
    }

    await context.checkpoint();

    // Validate the final target, including a
    // newly generated Keep Both destination.
    await OperationPathUtils.validateTransferTarget(
      source: item.source,
      destinationPath: destinationPath,
      backend: backend,
    );

    await _ensureExistingPathProtected(
      item.source,
    );

    await _ensureTargetProtected(
      destinationPath,
    );

    await context.checkpoint();

    // Recheck current recovery records after
    // any pause or conflict-resolution wait.
    _ensureRecoverySafePath(item.source);

    _ensureRecoverySafePath(destinationPath);

    final guard = cleanupChecks[context.request];
    if (guard != null) await guard(context.controller);
    final result = await _transaction.execute(
      beforeRemoval: guard,
      operationId: context.request.id,
      type: context.request.type,
      backend: backend,
      sourcePath: item.source,
      destinationPath: destinationPath,
      controller: context.controller,
      replaceExisting: replaceExisting,
      onProgress: onBytes,
      onPhase: onPhase,
    );

    if (result.requiresRecovery ||
        !result.destinationPublished ||
        !result.destinationVerified ||
        (context.request.type == OperationType.move && !result.sourceRemoved)) {
      return _ItemOutcome.requiresRecovery(
        OperationRecoveryItem(
          source: item.source,
          name: item.name,
          destination: result.destinationPath,
          recoveryRecordId: result.recoveryRecordId,
          message: result.warning ??
              'Transfer requires additional '
                  'finalization.',
          destinationPublished: result.destinationPublished,
          destinationVerified: result.destinationVerified,
          sourceRemoved: result.sourceRemoved,
        ),
      );
    }

    return const _ItemOutcome.completed();
  }

  Future<void> _rename(
    OperationItem item,
    OperationExecutionContext context,
  ) async {
    final type = await OperationPathUtils.ensureSafeEntity(
      item.source,
      backend,
    );

    await _ensureExistingPathProtected(
      item.source,
    );

    final newName = context.request.newName!;

    final parent = await OperationPathUtils.ensureDestination(
      Directory(item.source).parent.path,
      backend,
    );

    final destination = OperationPathUtils.join(
      parent.path,
      newName,
    );

    if (item.source == destination) {
      return;
    }

    if (OperationPathUtils.samePath(
      item.source,
      destination,
    )) {
      throw const OperationValidationException(
        'Case-only renaming requires a '
        'dedicated rename procedure.',
      );
    }

    OperationPathUtils.validatePath(
      destination,
      backend,
    );

    await _ensureTargetProtected(
      destination,
    );

    await context.checkpoint();

    final existing = await FileSystemEntity.type(
      destination,
      followLinks: false,
    );

    if (existing != FileSystemEntityType.notFound) {
      throw const OperationValidationException(
        'An item with this name already exists.',
      );
    }

    final currentType = await OperationPathUtils.ensureSafeEntity(
      item.source,
      backend,
    );

    if (currentType != type) {
      throw const OperationValidationException(
        'The source type changed before renaming.',
      );
    }

    await _ensureExistingPathProtected(
      item.source,
    );

    await _ensureTargetProtected(
      destination,
    );

    final finalDestinationType = await FileSystemEntity.type(
      destination,
      followLinks: false,
    );

    if (finalDestinationType != FileSystemEntityType.notFound) {
      throw const OperationValidationException(
        'The rename destination now exists.',
      );
    }

    context.throwIfCancelled();

    _ensureRecoverySafePath(item.source);

    _ensureRecoverySafePath(destination);

    if (type == FileSystemEntityType.directory) {
      await Directory(item.source).rename(
        destination,
      );
    } else {
      await File(item.source).rename(
        destination,
      );
    }
  }

  Future<void> _createFolder(
    OperationItem item,
    OperationExecutionContext context,
  ) async {
    final parent = await OperationPathUtils.ensureDestination(
      item.source,
      backend,
    );

    await _ensureExistingPathProtected(
      parent.path,
      includeAncestors: false,
    );

    final path = OperationPathUtils.join(
      parent.path,
      context.request.newName!,
    );

    OperationPathUtils.validatePath(
      path,
      backend,
    );

    await _ensureTargetProtected(path);

    await context.checkpoint();

    final existing = await FileSystemEntity.type(
      path,
      followLinks: false,
    );

    if (existing != FileSystemEntityType.notFound) {
      throw const OperationValidationException(
        'An item with this name already exists.',
      );
    }

    await _ensureTargetProtected(path);

    context.throwIfCancelled();

    _ensureRecoverySafePath(path);

    await Directory(path).create();
  }

  String _phaseLabel(RecoveryPhase phase) {
    switch (phase) {
      case RecoveryPhase.prepared:
        return 'Preparing';

      case RecoveryPhase.staging:
        return 'Transferring';

      case RecoveryPhase.staged:
        return 'Transfer staged';

      case RecoveryPhase.backupPending:
        return 'Preparing backup';

      case RecoveryPhase.backupCreated:
        return 'Backup created';

      case RecoveryPhase.publishing:
        return 'Publishing';

      case RecoveryPhase.published:
        return 'Destination published';

      case RecoveryPhase.verifying:
        return 'Verifying';

      case RecoveryPhase.verified:
        return 'Verified';

      case RecoveryPhase.sourceRemovalPending:
        return 'Preparing finalization';

      case RecoveryPhase.sourceRemoved:
        return 'Source removed';

      case RecoveryPhase.cleanupPending:
        return 'Finalizing';

      case RecoveryPhase.completed:
        return 'Completed';

      case RecoveryPhase.rolledBack:
        return 'Rolled back';

      case RecoveryPhase.needsAttention:
        return 'Recovery required';
    }
  }
}

enum _ItemStatus {
  completed,
  skipped,
  requiresRecovery,
}

class _ItemOutcome {
  final _ItemStatus status;

  final OperationRecoveryItem? recoveryItem;

  const _ItemOutcome.completed()
      : status = _ItemStatus.completed,
        recoveryItem = null;

  const _ItemOutcome.skipped()
      : status = _ItemStatus.skipped,
        recoveryItem = null;

  const _ItemOutcome.requiresRecovery(
    OperationRecoveryItem item,
  )   : status = _ItemStatus.requiresRecovery,
        recoveryItem = item;
}

class _ExecutionState {
  int processedBytes = 0;

  int? totalBytes;

  int completedItems = 0;

  int skippedItems = 0;

  final List<OperationFailure> failures = [];

  final List<OperationRecoveryItem> recoveryItems = [];
}
