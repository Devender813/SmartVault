
import 'dart:io';

import '../files/file_import_service.dart';

import 'file_transfer_engine.dart';
import 'operation_controller.dart';
import 'operation_executor.dart';
import 'operation_models.dart';
import 'operation_path_utils.dart';

class FileImportExecutor extends OperationExecutor {
  static const int _chunkSize = 1024 * 1024;

  @override
  OperationBackend get backend =>
      OperationBackend.fileImport;

  @override
  bool supports(OperationRequest request) {
    return request.backend == backend &&
        request.type == OperationType.copy;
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

  @override
  Future<void> validate(
    OperationRequest request,
  ) async {
    if (!Platform.isAndroid &&
        !Platform.isWindows) {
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

    if (destination == null ||
        destination.trim().isEmpty) {
      throw const OperationValidationException(
        'Import destination is missing.',
      );
    }

    if (request.conflictPolicy ==
        OperationConflictPolicy.replace) {
      throw const OperationValidationException(
        'Replacing existing imported files '
        'is not currently supported.',
      );
    }

    await FileImportService
        .validateImportDestination(destination);

    final sources = <String>{};

    for (final item in request.items) {
      if (item.isDirectory) {
        throw const OperationValidationException(
          'Folder imports are not supported.',
        );
      }

      final normalized =
          OperationPathUtils.normalize(
        item.source,
      );

      if (!sources.add(normalized)) {
        throw const OperationValidationException(
          'Duplicate prepared import source.',
        );
      }

      await FileImportService
          .validatePreparedItem(item);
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
        recoveryRequiredItems:
            state.recoveryItems.length,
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
      );
    }

    try {
      await context.checkpoint();

      final destinationPath =
          request.destination!;

      await FileImportService
          .validateImportDestination(
        destinationPath,
      );

      state.totalBytes =
          await _calculateTotalBytes(
        request.items,
        controller,
      );

      report();

      for (final item in request.items) {
        await context.checkpoint();

        final previousBytes =
            state.processedBytes;

        report(
          currentItem: item.name,
        );

        speedMeter.reset();

        speedMeter.resume(previousBytes);

        try {
          await FileImportService
              .validatePreparedItem(item);

          await FileImportService
              .validateImportDestination(
            destinationPath,
          );

          final target =
              await _resolveDestination(
            item: item,
            destinationPath: destinationPath,
            context: context,
          );

          if (target == null) {
            state.skippedItems++;

            continue;
          }

          await context.checkpoint();

          await _importSingleFile(
            item: item,
            target: target,
            destinationPath: destinationPath,
            controller: controller,
            onBytes: (bytes) {
              state.processedBytes =
                  previousBytes + bytes;

              final speed =
                  speedMeter.update(
                state.processedBytes,
              );

              report(
                currentItem: item.name,
                speed: controller.isPaused
                    ? 0
                    : speed,
              );
            },
            onVerifying: () {
              speedMeter.pause();

              report(
                currentItem:
                    'Verifying ${item.name}',
              );
            },
          );

          state.completedItems++;
        } on _ImportRecoveryException catch (error) {
          state.recoveryItems.add(
            OperationRecoveryItem(
              source: item.source,
              name: item.name,
              destination: error.destination,
              message: error.message,
              destinationPublished:
                  error.destinationPublished,
              destinationVerified:
                  error.destinationVerified,
              sourceRemoved: false,
            ),
          );
        } on OperationCancelledException {
          rethrow;
        } catch (error) {
          final retryable =
              await _canRetrySource(item);

          state.failures.add(
            OperationFailure(
              source: item.source,
              name: item.name,
              message: error.toString(),
              retryable: retryable,
            ),
          );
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
        await FileImportService
            .validatePreparedItem(item);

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
    OperationPathUtils.validateName(
      item.name,
    );

    final originalTarget = File(
      OperationPathUtils.join(
        destinationPath,
        item.name,
      ),
    );

    final existingType =
        await FileSystemEntity.type(
      originalTarget.path,
      followLinks: false,
    );

    if (existingType ==
        FileSystemEntityType.notFound) {
      return originalTarget;
    }

    final policy =
        await context.resolveConflict(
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
        final availablePath =
            await OperationPathUtils
                .findAvailableName(
          destinationFolder: destinationPath,
          originalName: item.name,
          isDirectory: false,
          forceSuffix: true,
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
    required OperationItem item,
    required File target,
    required String destinationPath,
    required OperationController controller,
    required void Function(int bytes) onBytes,
    required void Function() onVerifying,
  }) async {
    await controller.checkpoint();

    await FileImportService
        .validatePreparedItem(item);

    await FileImportService
        .validateImportDestination(
      destinationPath,
    );

    if (!OperationPathUtils.samePath(
      target.parent.path,
      destinationPath,
    )) {
      throw const OperationValidationException(
        'Invalid import target location.',
      );
    }

    OperationPathUtils.validateName(
      OperationPathUtils.basename(
        target.path,
      ),
    );

    final source = File(item.source);

    final sourceStat = await source.stat();

    if (sourceStat.type !=
        FileSystemEntityType.file) {
      throw const OperationValidationException(
        'Prepared import source is unavailable.',
      );
    }

    final targetType =
        await FileSystemEntity.type(
      target.path,
      followLinks: false,
    );

    if (targetType !=
        FileSystemEntityType.notFound) {
      throw FileSystemException(
        'Import destination already exists.',
        target.path,
      );
    }

    Directory? workspace;
    File? stagedFile;

    RandomAccessFile? input;
    RandomAccessFile? output;

    var targetCreated = false;
    var destinationVerified = false;

    var copiedBytes = 0;

    try {
      workspace =
          await Directory(destinationPath)
              .createTemp(
        '.smartvault_import_',
      );

      stagedFile = File(
        OperationPathUtils.join(
          workspace.path,
          'payload',
        ),
      );

      await stagedFile.create(
        exclusive: true,
      );

      input = await source.open(
        mode: FileMode.read,
      );

      output = await stagedFile.open(
        mode: FileMode.write,
      );

      while (true) {
        await controller.checkpoint();

        final chunk =
            await input.read(_chunkSize);

        if (chunk.isEmpty) {
          break;
        }

        await controller.checkpoint();

        await output.writeFrom(chunk);

        copiedBytes += chunk.length;

        onBytes(copiedBytes);
      }

      await output.flush();

      await output.close();
      output = null;

      await input.close();
      input = null;

      await controller.checkpoint();

      final sourceAfterCopy =
          await source.stat();

      _ensureUnchanged(
        sourceStat,
        sourceAfterCopy,
        source.path,
      );

      if (copiedBytes != sourceStat.size ||
          await stagedFile.length() !=
              sourceStat.size) {
        throw FileSystemException(
          'Import staging size mismatch.',
          stagedFile.path,
        );
      }

      onVerifying();

      await _verifyFiles(
        source: source,
        destination: stagedFile,
        controller: controller,
      );

      await controller.checkpoint();

      await FileImportService
          .validateImportDestination(
        destinationPath,
      );

      // Reserve the final filename exclusively.
      // Never overwrite an existing destination.
      await target.create(
        exclusive: true,
      );

      targetCreated = true;

      input = await stagedFile.open(
        mode: FileMode.read,
      );

      output = await target.open(
        mode: FileMode.write,
      );

      while (true) {
        await controller.checkpoint();

        final chunk =
            await input.read(_chunkSize);

        if (chunk.isEmpty) {
          break;
        }

        await controller.checkpoint();

        await output.writeFrom(chunk);
      }

      await output.flush();

      await output.close();
      output = null;

      await input.close();
      input = null;

      await controller.checkpoint();

      await _verifyFiles(
        source: source,
        destination: target,
        controller: controller,
      );

      final finalSourceStat =
          await source.stat();

      _ensureUnchanged(
        sourceStat,
        finalSourceStat,
        source.path,
      );

      destinationVerified = true;
    } catch (error) {
      await _closeQuietly(input);
      input = null;

      await _closeQuietly(output);
      output = null;

      if (targetCreated &&
          !destinationVerified) {
        try {
          await FileImportService
              .validateImportDestination(
            destinationPath,
          );

          final type =
              await FileSystemEntity.type(
            target.path,
            followLinks: false,
          );

          if (type ==
              FileSystemEntityType.file) {
            await target.delete();
          } else if (type !=
              FileSystemEntityType.notFound) {
            throw FileSystemException(
              'Import target changed unexpectedly.',
              target.path,
            );
          }
        } catch (cleanupError) {
          throw _ImportRecoveryException(
            destination: target.path,
            message:
                'Import did not finish safely: '
                '$error\n'
                'Incomplete destination cleanup '
                'failed: $cleanupError\n'
                'The prepared source has been '
                'retained.',
            destinationPublished: true,
            destinationVerified: false,
          );
        }
      }

      rethrow;
    } finally {
      await _closeQuietly(input);
      await _closeQuietly(output);

      if (stagedFile != null) {
        try {
          final type =
              await FileSystemEntity.type(
            stagedFile.path,
            followLinks: false,
          );

          if (type ==
              FileSystemEntityType.file) {
            await stagedFile.delete();
          }
        } catch (_) {
          // Retain unexpected temporary data
          // for later workspace cleanup.
        }
      }

      if (workspace != null) {
        try {
          await workspace.delete();
        } catch (_) {
          // Never recursively delete an
          // unexpected workspace.
        }
      }
    }
  }

  Future<void> _verifyFiles({
    required File source,
    required File destination,
    required OperationController controller,
  }) async {
    await controller.checkpoint();

    final sourceBefore =
        await source.stat();

    final destinationBefore =
        await destination.stat();

    if (sourceBefore.type !=
            FileSystemEntityType.file ||
        destinationBefore.type !=
            FileSystemEntityType.file) {
      throw const OperationValidationException(
        'Import verification requires '
        'regular files.',
      );
    }

    if (sourceBefore.size !=
        destinationBefore.size) {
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

      destinationHandle =
          await destination.open(
        mode: FileMode.read,
      );

      var remaining = sourceBefore.size;

      while (remaining > 0) {
        await controller.checkpoint();

        final count = remaining < _chunkSize
            ? remaining
            : _chunkSize;

        final sourceBytes =
            await sourceHandle.read(count);

        final destinationBytes =
            await destinationHandle.read(count);

        if (sourceBytes.length != count ||
            destinationBytes.length != count) {
          throw FileSystemException(
            'Unexpected end of file during '
            'import verification.',
            destination.path,
          );
        }

        for (var index = 0;
            index < count;
            index++) {
          if (sourceBytes[index] !=
              destinationBytes[index]) {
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

      final sourceExtra =
          await sourceHandle.read(1);

      final destinationExtra =
          await destinationHandle.read(1);

      if (sourceExtra.isNotEmpty ||
          destinationExtra.isNotEmpty) {
        throw FileSystemException(
          'File size changed during verification.',
          destination.path,
        );
      }

      final sourceAfter =
          await source.stat();

      final destinationAfter =
          await destination.stat();

      _ensureUnchanged(
        sourceBefore,
        sourceAfter,
        source.path,
      );

      _ensureUnchanged(
        destinationBefore,
        destinationAfter,
        destination.path,
      );
    } finally {
      await _closeQuietly(sourceHandle);

      await _closeQuietly(
        destinationHandle,
      );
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
      await FileImportService
          .validatePreparedItem(item);

      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _closeQuietly(
    RandomAccessFile? handle,
  ) async {
    if (handle == null) return;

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

  final List<OperationFailure> failures = [];

  final List<OperationRecoveryItem>
      recoveryItems = [];
}

class _ImportRecoveryException
    implements Exception {
  final String destination;
  final String message;

  final bool destinationPublished;
  final bool destinationVerified;

  const _ImportRecoveryException({
    required this.destination,
    required this.message,
    required this.destinationPublished,
    required this.destinationVerified,
  });

  @override
  String toString() => message;
}
