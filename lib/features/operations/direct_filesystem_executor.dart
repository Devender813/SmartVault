
import 'dart:io';

import 'file_transfer_engine.dart';
import 'folder_transfer_engine.dart';
import 'operation_controller.dart';
import 'operation_executor.dart';
import 'operation_models.dart';
import 'operation_path_utils.dart';
import 'operation_safety_service.dart';

class DirectFilesystemExecutor extends OperationExecutor {
  @override
  final OperationBackend backend;

  DirectFilesystemExecutor({
    required this.backend,
  }) {
    if (backend == OperationBackend.androidSaf) {
      throw ArgumentError(
        'SAF requires a separate operation executor.',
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

  @override
  Future<void> validate(
    OperationRequest request,
  ) async {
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
        allowRoot:
            request.type == OperationType.createFolder,
      );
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

    final speedMeter = TransferSpeedMeter();

    final items = OperationPathUtils.removeNestedSelections(
      request.items,
    );

    state.skippedItems =
        request.items.length - items.length;

    context.start();

    void report({String? currentItem}) {
      context.reportProgress(
        processedBytes: state.processedBytes,
        totalBytes: state.totalBytes,
        completedItems: state.completedItems,
        failedItems: state.failures.length,
        skippedItems: state.skippedItems,
        bytesPerSecond: controller.isPaused
            ? 0
            : speedMeter.update(state.processedBytes),
        currentItem: currentItem,
      );
    }

    try {
      if (request.isTransfer) {
        state.totalBytes = await _calculateTotalSize(
          items,
          controller,
        );
      }

      speedMeter.start();

      report();

      for (final item in items) {
        await context.checkpoint();

        final previousBytes = state.processedBytes;

        report(currentItem: item.name);

        try {
          final completed = await _executeItem(
            item: item,
            context: context,
            onBytes: (bytes, currentFile) {
              state.processedBytes =
                  previousBytes + bytes;

              report(currentItem: currentFile);
            },
          );

          if (completed) {
            state.completedItems++;
          } else {
            state.skippedItems++;
          }
        } on OperationCancelledException {
          rethrow;
        } catch (error) {
          state.failures.add(
            OperationFailure(
              source: item.source,
              name: item.name,
              message: error.toString(),
              // Retry eligibility requires additional
              // verification of filesystem state.
              retryable: false,
            ),
          );
        }

        report();
      }

      return OperationResult(
        successfulItems: state.completedItems,
        skippedItems: state.skippedItems,
        failures: state.failures,
      );
    } on OperationCancelledException {
      return OperationResult(
        successfulItems: state.completedItems,
        skippedItems: state.skippedItems,
        failures: state.failures,
        cancelled: true,
      );
    } finally {
      speedMeter.stop();
      context.stop();

      context.reportProgress(
        processedBytes: state.processedBytes,
        totalBytes: state.totalBytes,
        completedItems: state.completedItems,
        failedItems: state.failures.length,
        skippedItems: state.skippedItems,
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
        final type =
            await OperationPathUtils.ensureSafeEntity(
          item.source,
          backend,
        );

        final entity =
            type == FileSystemEntityType.directory
                ? Directory(item.source)
                : File(item.source);

        total += await FileTransferEngine.calculateSize(
          entity,
          controller: controller,
        );
      } on OperationCancelledException {
        rethrow;
      } catch (_) {
        // Use indeterminate byte progress if the total
        // cannot be calculated reliably.
        return null;
      }
    }

    return total;
  }

  Future<bool> _executeItem({
    required OperationItem item,
    required OperationExecutionContext context,
    required void Function(
      int bytes,
      String currentFile,
    ) onBytes,
  }) async {
    await context.checkpoint();

    switch (context.request.type) {
      case OperationType.copy:
        return _transfer(
          item: item,
          context: context,
          move: false,
          onBytes: onBytes,
        );

      case OperationType.move:
        return _transfer(
          item: item,
          context: context,
          move: true,
          onBytes: onBytes,
        );

      case OperationType.delete:
        await OperationSafetyService.deleteSafely(
          path: item.source,
          backend: backend,
          controller: context.controller,
        );

        return true;

      case OperationType.rename:
        await _rename(
          item,
          context,
        );

        return true;

      case OperationType.createFolder:
        await _createFolder(
          item,
          context,
        );

        return true;
    }
  }

  Future<bool> _transfer({
    required OperationItem item,
    required OperationExecutionContext context,
    required bool move,
    required void Function(
      int bytes,
      String currentFile,
    ) onBytes,
  }) async {
    final sourceType =
        await OperationPathUtils.ensureSafeEntity(
      item.source,
      backend,
    );

    final isDirectory =
        sourceType == FileSystemEntityType.directory;

    if (item.isDirectory != isDirectory) {
      throw const OperationValidationException(
        'The selected item type has changed.',
      );
    }

    final destinationFolder =
        context.request.destination!;

    await OperationPathUtils.validateTransferDestination(
      source: item.source,
      destinationFolder: destinationFolder,
      backend: backend,
    );

    final name = OperationPathUtils.basename(
      item.source,
    );

    String destinationPath = OperationPathUtils.join(
      destinationFolder,
      name,
    );

    OperationDestinationBackup? backup;

    final existingType = await FileSystemEntity.type(
      destinationPath,
      followLinks: false,
    );

    if (existingType != FileSystemEntityType.notFound) {
      final decision = await context.resolveConflict(
        source: item.source,
        destination: destinationPath,
        name: name,
        isDirectory: isDirectory,
      );

      switch (decision) {
        case OperationConflictPolicy.skip:
          return false;

        case OperationConflictPolicy.keepBoth:
          destinationPath =
              await OperationPathUtils.findAvailableName(
            destinationFolder: destinationFolder,
            originalName: name,
            isDirectory: isDirectory,
          );

          break;

        case OperationConflictPolicy.replace:
          if (existingType != sourceType) {
            throw const OperationValidationException(
              'Cannot replace an item with a different '
              'filesystem type.',
            );
          }

          if (OperationPathUtils.isInside(
            item.source,
            destinationPath,
          )) {
            throw const OperationValidationException(
              'Replacement would affect the source.',
            );
          }

          backup =
              await OperationSafetyService.backupDestination(
            destinationPath: destinationPath,
            backend: backend,
            controller: context.controller,
          );

          break;

        case OperationConflictPolicy.ask:
          throw StateError(
            'Conflict was not resolved.',
          );
      }
    }

    bool published = false;

    try {
      await context.checkpoint();

      if (move) {
        final entity = isDirectory
            ? Directory(item.source)
            : File(item.source);

        final size = await FileTransferEngine.calculateSize(
          entity,
          controller: context.controller,
        );

        final moved =
            await OperationSafetyService.tryDirectMove(
          sourcePath: item.source,
          destinationPath: destinationPath,
          backend: backend,
          controller: context.controller,
        );

        if (moved) {
          published = true;

          onBytes(size, name);
        } else {
          // Do not delete the original after a
          // copy-based move until full verification
          // and recovery journaling are implemented.
          throw const OperationSafetyException(
            'A verified cross-volume move is required. '
            'The source has been preserved.',
          );
        }
      } else if (isDirectory) {
        final result =
            await FolderTransferEngine.copyFolder(
          source: Directory(item.source),
          destination: Directory(destinationPath),
          backend: backend,
          controller: context.controller,
          onProgress: onBytes,
        );

        published = true;

        onBytes(
          result.transferredBytes,
          name,
        );
      } else {
        final bytes = await FileTransferEngine.copyFile(
          source: File(item.source),
          destination: File(destinationPath),
          controller: context.controller,
          onProgress: (bytes) {
            onBytes(bytes, name);
          },
        );

        published = true;

        onBytes(bytes, name);
      }

      if (backup != null) {
        // Retain the original until stronger
        // replacement verification is implemented.
        throw OperationSafetyException(
          'Replacement published. Original backup '
          'retained for verification.',
          recoveryPath: backup.backupPath,
        );
      }

      return true;
    } catch (error) {
      if (!published &&
          backup != null &&
          !backup.isClosed) {
        try {
          await backup.restore();
        } catch (restoreError) {
          throw OperationSafetyException(
            'Operation failed: $error. '
            'Backup restoration failed: $restoreError',
            recoveryPath: backup.backupPath,
          );
        }
      }

      rethrow;
    }
  }

  Future<void> _rename(
    OperationItem item,
    OperationExecutionContext context,
  ) async {
    final type =
        await OperationPathUtils.ensureSafeEntity(
      item.source,
      backend,
    );

    final newName = context.request.newName!;

    final destination = OperationPathUtils.join(
      Directory(item.source).parent.path,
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
        'Case-only renaming requires a dedicated '
        'rename procedure.',
      );
    }

    final existing = await FileSystemEntity.type(
      destination,
      followLinks: false,
    );

    if (existing != FileSystemEntityType.notFound) {
      throw const OperationValidationException(
        'An item with this name already exists.',
      );
    }

    await context.checkpoint();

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
    final parent =
        await OperationPathUtils.ensureDestination(
      item.source,
      backend,
    );

    final path = OperationPathUtils.join(
      parent.path,
      context.request.newName!,
    );

    final existing = await FileSystemEntity.type(
      path,
      followLinks: false,
    );

    if (existing != FileSystemEntityType.notFound) {
      throw const OperationValidationException(
        'An item with this name already exists.',
      );
    }

    await context.checkpoint();

    await Directory(path).create();
  }
}

class _ExecutionState {
  int processedBytes = 0;

  int? totalBytes;

  int completedItems = 0;
  int skippedItems = 0;

  final List<OperationFailure> failures = [];
}
