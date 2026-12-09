
import 'dart:io';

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

    await OperationRecoveryJournal.instance.initialize();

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

    final items =
        OperationPathUtils.removeNestedSelections(
      request.items,
    );

    state.skippedItems =
        request.items.length - items.length;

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
        recoveryRequiredItems:
            state.recoveryItems.length,
        bytesPerSecond:
            transferring && !controller.isPaused
                ? speedMeter.update(
                    state.processedBytes,
                  )
                : 0,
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

      report();

      for (final item in items) {
        await context.checkpoint();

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
              state.processedBytes =
                  previousBytes + bytes;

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
                currentItem:
                    '${_phaseLabel(phase)}: ${item.name}',
              );
            },
          );

          switch (outcome.status) {
            case _ItemStatus.completed:
              state.completedItems++;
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
          return OperationResult(
            successfulItems: state.completedItems,
            skippedItems: state.skippedItems,
            recoveryItems: state.recoveryItems,
            failures: state.failures,
            cancelled: true,
          );
        }
      }

      return OperationResult(
        successfulItems: state.completedItems,
        skippedItems: state.skippedItems,
        recoveryItems: state.recoveryItems,
        failures: state.failures,
      );
    } on OperationCancelledException {
      return OperationResult(
        successfulItems: state.completedItems,
        skippedItems: state.skippedItems,
        recoveryItems: state.recoveryItems,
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
        recoveryRequiredItems:
            state.recoveryItems.length,
      );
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

    for (final record
        in OperationRecoveryJournal.instance.pendingRecords) {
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
          destinationPublished:
              record.destinationPublished,
          // Persisted verification is historical.
          // Do not claim that the destination is
          // currently verified after an exception.
          destinationVerified: false,
          sourceRemoved: record.sourceRemoved,
        );
      }
    }

    return null;
  }

  void _ensureRecoverySafePath(
    String path,
  ) {
    final journal =
        OperationRecoveryJournal.instance;

    if (!journal.isInitialized ||
        journal.isWriteBlocked) {
      throw const OperationValidationException(
        'The recovery journal is unavailable. '
        'Filesystem changes are blocked.',
      );
    }

    for (final record in journal.pendingRecords) {
      if (record.backend != backend) {
        continue;
      }

      final protectedPaths = <String>[
        record.sourcePath,
        record.destinationPath,
        if (record.stagingPath != null)
          record.stagingPath!,
        if (record.backupPath != null)
          record.backupPath!,
        if (record.workspacePath != null)
          record.workspacePath!,
        if (record.sourceQuarantinePath != null)
          record.sourceQuarantinePath!,
        if (record.sourceWorkspacePath != null)
          record.sourceWorkspacePath!,
      ];

      for (final protectedPath in protectedPaths) {
        if (OperationPathUtils.pathsOverlap(
          path,
          protectedPath,
        )) {
          throw OperationSafetyException(
            'This item is protected by an unresolved '
            'recovery record. '
            'Record: ${record.id}',
            recoveryPath: protectedPath,
          );
        }
      }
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

    if (context.request.type !=
        OperationType.createFolder) {
      _ensureRecoverySafePath(item.source);

      final type =
          await OperationPathUtils.ensureSafeEntity(
        item.source,
        backend,
      );

      final isDirectory =
          type == FileSystemEntityType.directory;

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

    // Validate the folder before resolving the
    // final destination name.
    await OperationPathUtils.validateTransferFolder(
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

    final sameDestination =
        OperationPathUtils.samePath(
      item.source,
      destinationPath,
    );

    bool replaceExisting = false;

    final existingType = await FileSystemEntity.type(
      destinationPath,
      followLinks: false,
    );

    if (sameDestination ||
        existingType != FileSystemEntityType.notFound) {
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
          destinationPath =
              await OperationPathUtils.findAvailableName(
            destinationFolder: destinationFolder,
            originalName: name,
            isDirectory: isDirectory,
            excludedPath: item.source,
            forceSuffix: sameDestination,
          );

          break;

        case OperationConflictPolicy.replace:
          if (sameDestination) {
            throw const OperationValidationException(
              'An item cannot replace itself. '
              'Choose Keep Both or Skip.',
            );
          }

          if (existingType != sourceType) {
            throw const OperationValidationException(
              'Cannot replace an item with a different '
              'filesystem type.',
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

          replaceExisting = true;

          break;

        case OperationConflictPolicy.ask:
          throw StateError(
            'Conflict was not resolved.',
          );
      }
    }

    await context.checkpoint();

    // Validate the actual destination after
    // Keep Both or replacement resolution.
    await OperationPathUtils.validateTransferTarget(
      source: item.source,
      destinationPath: destinationPath,
      backend: backend,
    );

    _ensureRecoverySafePath(item.source);

    _ensureRecoverySafePath(destinationPath);

    await context.checkpoint();

    final result = await _transaction.execute(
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
        (context.request.type == OperationType.move &&
            !result.sourceRemoved)) {
      return _ItemOutcome.requiresRecovery(
        OperationRecoveryItem(
          source: item.source,
          name: item.name,
          destination: result.destinationPath,
          recoveryRecordId: result.recoveryRecordId,
          message: result.warning ??
              'Transfer requires additional finalization.',
          destinationPublished:
              result.destinationPublished,
          destinationVerified:
              result.destinationVerified,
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
    final type =
        await OperationPathUtils.ensureSafeEntity(
      item.source,
      backend,
    );

    final newName = context.request.newName!;

    final parent =
        await OperationPathUtils.ensureDestination(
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
        'Case-only renaming requires a dedicated '
        'rename procedure.',
      );
    }

    OperationPathUtils.validatePath(
      destination,
      backend,
    );

    _ensureRecoverySafePath(item.source);

    _ensureRecoverySafePath(destination);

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

    final currentType =
        await OperationPathUtils.ensureSafeEntity(
      item.source,
      backend,
    );

    if (currentType != type) {
      throw const OperationValidationException(
        'The source type changed before renaming.',
      );
    }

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

    OperationPathUtils.validatePath(
      path,
      backend,
    );

    _ensureRecoverySafePath(path);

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
