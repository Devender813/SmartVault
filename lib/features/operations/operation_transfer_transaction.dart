import 'dart:io';

import 'file_transfer_engine.dart';
import 'folder_transfer_engine.dart';
import 'operation_controller.dart';
import 'operation_models.dart';
import 'operation_path_utils.dart';
import 'operation_recovery_journal.dart';
import 'operation_safety_service.dart';
import 'operation_verification_service.dart';

typedef TransactionProgressCallback = void Function(
  int processedBytes,
  String currentItem,
);

typedef TransactionPhaseCallback = void Function(
  RecoveryPhase phase,
);

class TransferTransactionResult {
  final String destinationPath;
  final int transferredBytes;

  final bool sourceRemoved;
  final bool replacementPublished;

  final bool destinationPublished;
  final bool destinationVerified;

  final bool requiresRecovery;

  final String? recoveryRecordId;
  final String? warning;

  const TransferTransactionResult({
    required this.destinationPath,
    required this.transferredBytes,
    required this.sourceRemoved,
    required this.replacementPublished,
    required this.requiresRecovery,
    this.destinationPublished = false,
    this.destinationVerified = false,
    this.recoveryRecordId,
    this.warning,
  });
}

class OperationTransferTransaction {
  final OperationRecoveryJournal journal;

  OperationTransferTransaction({
    OperationRecoveryJournal? journal,
  }) : journal = journal ?? OperationRecoveryJournal.instance;

  Future<TransferTransactionResult> execute({
    required String operationId,
    required OperationType type,
    required OperationBackend backend,
    required String sourcePath,
    required String destinationPath,
    required OperationController controller,
    required TransactionProgressCallback onProgress,
    TransactionPhaseCallback? onPhase,
    bool replaceExisting = false,
  }) async {
    if (type != OperationType.copy && type != OperationType.move) {
      throw ArgumentError(
        'Only copy and move transactions are supported.',
      );
    }

    await controller.checkpoint();

    await journal.initialize();

    final sourceType = await OperationPathUtils.ensureSafeEntity(
      sourcePath,
      backend,
    );

    final isDirectory = sourceType == FileSystemEntityType.directory;

    OperationPathUtils.validatePath(
      destinationPath,
      backend,
    );

    OperationPathUtils.validateName(
      OperationPathUtils.basename(destinationPath),
    );

    final destinationParent = await OperationPathUtils.ensureDestination(
      Directory(destinationPath).parent.path,
      backend,
    );

    final sourceParent = await OperationPathUtils.ensureDestination(
      Directory(sourcePath).parent.path,
      backend,
    );

    _ensureNoOverlap(
      sourcePath,
      destinationPath,
    );

    _ensureNoPendingRecovery(
      backend: backend,
      sourcePath: sourcePath,
      destinationPath: destinationPath,
    );

    final existingType = await FileSystemEntity.type(
      destinationPath,
      followLinks: false,
    );

    final hasExistingDestination =
        existingType != FileSystemEntityType.notFound;

    FileStat? originalDestinationStat;

    if (hasExistingDestination) {
      if (!replaceExisting) {
        throw const OperationSafetyException(
          'Destination already exists.',
        );
      }

      if (existingType != sourceType) {
        throw const OperationSafetyException(
          'Source and destination types do not match.',
        );
      }

      await OperationSafetyService.validateTree(
        path: destinationPath,
        backend: backend,
        controller: controller,
      );

      originalDestinationStat = await FileStat.stat(destinationPath);
    }

    await controller.checkpoint();

    final workspace = await destinationParent.createTemp(
      '.smartvault_transaction_',
    );

    final stagingPath = OperationPathUtils.join(
      workspace.path,
      'payload',
    );

    final backupPath = OperationPathUtils.join(
      workspace.path,
      'original',
    );

    OperationRecoveryRecord record;

    try {
      record = await journal.begin(
        operationId: operationId,
        type: type,
        backend: backend,
        sourcePath: sourcePath,
        destinationPath: destinationPath,
        isDirectory: isDirectory,
        stagingPath: stagingPath,
        backupPath: hasExistingDestination ? backupPath : null,
        workspacePath: workspace.path,
      );
    } catch (_) {
      await _removeEmptyWorkspace(workspace);
      rethrow;
    }

    Directory? sourceWorkspace;
    String? quarantinePath;

    bool backupCreated = false;
    bool backupCleanupStarted = false;
    bool backupRemoved = false;

    bool published = false;
    bool destinationVerified = false;

    bool sourceQuarantined = false;
    bool sourceRemovalStarted = false;
    bool sourceRemoved = false;

    int transferredBytes = 0;

    Future<void> setPhase(
      RecoveryPhase phase, {
      String? message,
    }) async {
      record = await journal.update(
        id: record.id,
        phase: phase,
        message: message,
      );

      onPhase?.call(phase);
    }

    TransferTransactionResult recoveryResult(
      String warning,
    ) {
      return TransferTransactionResult(
        destinationPath: destinationPath,
        transferredBytes: transferredBytes,
        sourceRemoved: sourceRemoved,
        replacementPublished: published && hasExistingDestination,
        destinationPublished: published,
        destinationVerified: destinationVerified,
        requiresRecovery: true,
        recoveryRecordId: record.id,
        warning: warning,
      );
    }

    try {
      onPhase?.call(RecoveryPhase.prepared);

      await setPhase(RecoveryPhase.staging);

      await controller.checkpoint();

      if (isDirectory) {
        final result = await FolderTransferEngine.copyFolder(
          source: Directory(sourcePath),
          destination: Directory(stagingPath),
          backend: backend,
          controller: controller,
          onProgress: (bytes, currentItem) {
            transferredBytes = bytes;

            onProgress(
              bytes,
              currentItem,
            );
          },
        );

        transferredBytes = result.transferredBytes;
      } else {
        transferredBytes = await FileTransferEngine.copyFile(
          source: File(sourcePath),
          destination: File(stagingPath),
          controller: controller,
          onProgress: (bytes) {
            transferredBytes = bytes;

            onProgress(
              bytes,
              OperationPathUtils.basename(sourcePath),
            );
          },
        );
      }

      await setPhase(RecoveryPhase.staged);

      // Verify the staged copy before modifying
      // any existing destination.
      await setPhase(RecoveryPhase.verifying);

      await OperationVerificationService.verify(
        sourcePath: sourcePath,
        destinationPath: stagingPath,
        backend: backend,
        controller: controller,
      );

      await controller.checkpoint();

      await OperationPathUtils.ensureDestination(
        destinationParent.path,
        backend,
      );

      if (hasExistingDestination) {
        await setPhase(
          RecoveryPhase.backupPending,
        );

        await controller.checkpoint();

        final currentType = await OperationPathUtils.ensureSafeEntity(
          destinationPath,
          backend,
        );

        if (currentType != existingType) {
          throw const OperationSafetyException(
            'Destination type changed during transfer.',
          );
        }

        final currentStat = await FileStat.stat(destinationPath);

        if (!_sameStat(
          originalDestinationStat!,
          currentStat,
        )) {
          throw const OperationSafetyException(
            'Destination changed during transfer.',
          );
        }

        await OperationSafetyService.validateTree(
          path: destinationPath,
          backend: backend,
          controller: controller,
        );

        await _ensureMissing(backupPath);

        await _renameEntity(
          sourcePath: destinationPath,
          destinationPath: backupPath,
          isDirectory: isDirectory,
        );

        backupCreated = true;

        await setPhase(
          RecoveryPhase.backupCreated,
        );
      }

      await setPhase(RecoveryPhase.publishing);

      await controller.checkpoint();

      await OperationPathUtils.ensureSafeEntity(
        stagingPath,
        backend,
      );

      await _ensureMissing(destinationPath);

      await _renameEntity(
        sourcePath: stagingPath,
        destinationPath: destinationPath,
        isDirectory: isDirectory,
      );

      published = true;

      record = await journal.markDestinationPublished(
        record.id,
      );

      onPhase?.call(RecoveryPhase.published);

      await setPhase(RecoveryPhase.verifying);

      await OperationVerificationService.verify(
        sourcePath: sourcePath,
        destinationPath: destinationPath,
        backend: backend,
        controller: controller,
      );

      destinationVerified = true;

      record = await journal.markDestinationVerified(
        record.id,
      );

      onPhase?.call(RecoveryPhase.verified);

      await controller.checkpoint();

      // Move finalization.
      //
      // Keep the original source until the published
      // destination has been verified successfully.
      if (type == OperationType.move) {
        await OperationPathUtils.ensureDestination(
          sourceParent.path,
          backend,
        );

        sourceWorkspace = await sourceParent.createTemp(
          '.smartvault_source_',
        );

        quarantinePath = OperationPathUtils.join(
          sourceWorkspace.path,
          'source',
        );

        // Persist the quarantine location before
        // renaming the original source.
        record = await journal.prepareSourceRemoval(
          id: record.id,
          quarantinePath: quarantinePath,
          sourceWorkspacePath: sourceWorkspace.path,
        );

        onPhase?.call(
          RecoveryPhase.sourceRemovalPending,
        );

        await controller.checkpoint();

        final currentSourceType = await OperationPathUtils.ensureSafeEntity(
          sourcePath,
          backend,
        );

        if (currentSourceType != sourceType) {
          throw const OperationSafetyException(
            'Source type changed before finalization.',
          );
        }

        await _ensureMissing(quarantinePath);

        await _renameEntity(
          sourcePath: sourcePath,
          destinationPath: quarantinePath,
          isDirectory: isDirectory,
        );

        sourceQuarantined = true;

        record = await journal.markSourceQuarantined(
          record.id,
        );

        // Verify the quarantined original against
        // the actual published destination.
        destinationVerified = false;

        await OperationVerificationService.verify(
          sourcePath: quarantinePath,
          destinationPath: destinationPath,
          backend: backend,
          controller: controller,
        );

        destinationVerified = true;

        await controller.checkpoint();

        await OperationSafetyService.validateTree(
          path: quarantinePath,
          backend: backend,
          controller: controller,
        );

        await controller.checkpoint();

        final sourceBefore = await FileStat.stat(quarantinePath);

        final destinationBefore = await FileStat.stat(destinationPath);

        // Record destructive intent before
        // removing any quarantined data.
        record = await journal.markSourceRemovalStarted(
          record.id,
        );

        sourceRemovalStarted = true;

        await OperationPathUtils.ensureSafeEntity(
          quarantinePath,
          backend,
        );

        await OperationPathUtils.ensureSafeEntity(
          destinationPath,
          backend,
        );

        final sourceAfter = await FileStat.stat(quarantinePath);

        final destinationAfter = await FileStat.stat(destinationPath);

        if (!_sameStat(
              sourceBefore,
              sourceAfter,
            ) ||
            !_sameStat(
              destinationBefore,
              destinationAfter,
            )) {
          destinationVerified = false;

          throw const OperationSafetyException(
            'Source or destination changed before '
            'permanent source removal.',
          );
        }

        // Recheck contents immediately before
        // destructive finalization.
        await OperationVerificationService.verify(
          sourcePath: quarantinePath,
          destinationPath: destinationPath,
          backend: backend,
          controller: controller,
        );

        await controller.checkpoint();

        // Once deletion begins, finish the current
        // deletion attempt without cooperative pause.
        await OperationSafetyService.deleteSafely(
          path: quarantinePath,
          backend: backend,
        );

        await _ensureMissing(quarantinePath);

        sourceRemoved = true;

        record = await journal.markSourceRemoved(
          record.id,
        );

        onPhase?.call(
          RecoveryPhase.sourceRemoved,
        );

        final sourceWorkspaceRemoved = await _removeEmptyWorkspace(
          sourceWorkspace,
        );

        if (!sourceWorkspaceRemoved) {
          throw OperationSafetyException(
            'Source removed, but quarantine workspace '
            'cleanup requires inspection.',
            recoveryPath: sourceWorkspace.path,
          );
        }
      }

      await setPhase(
        RecoveryPhase.cleanupPending,
      );

      // Replacement finalization.
      //
      // Retain the previous destination until the
      // replacement has been verified and any move
      // source finalization has completed.
      if (backupCreated) {
        await controller.checkpoint();

        final currentDestinationType =
            await OperationPathUtils.ensureSafeEntity(
          destinationPath,
          backend,
        );

        if (currentDestinationType != sourceType) {
          destinationVerified = false;

          throw const OperationSafetyException(
            'Published destination type changed.',
          );
        }

        if (type == OperationType.copy) {
          destinationVerified = false;

          await OperationVerificationService.verify(
            sourcePath: sourcePath,
            destinationPath: destinationPath,
            backend: backend,
            controller: controller,
          );

          destinationVerified = true;
        }

        if (!destinationVerified) {
          throw const OperationSafetyException(
            'Destination verification is required '
            'before backup cleanup.',
          );
        }

        if (type == OperationType.move && !sourceRemoved) {
          throw const OperationSafetyException(
            'Move finalization is incomplete.',
          );
        }

        await OperationSafetyService.validateTree(
          path: backupPath,
          backend: backend,
          controller: controller,
        );

        await controller.checkpoint();

        // A moved source is no longer available
        // for comparison. Preserve the old
        // destination for explicit recovery review.
        if (type == OperationType.move) {
          final warning = 'Move completed. Previous destination '
              'backup retained at $backupPath '
              'for recovery review.';

          await setPhase(
            RecoveryPhase.needsAttention,
            message: warning,
          );

          return recoveryResult(warning);
        }

        record = await journal.markBackupCleanupStarted(
          record.id,
        );

        backupCleanupStarted = true;

        destinationVerified = false;

        await OperationVerificationService.verify(
          sourcePath: sourcePath,
          destinationPath: destinationPath,
          backend: backend,
          controller: controller,
        );

        destinationVerified = true;

        await controller.checkpoint();

        await OperationSafetyService.deleteSafely(
          path: backupPath,
          backend: backend,
        );

        await _ensureMissing(backupPath);

        backupRemoved = true;

        record = await journal.markBackupRemoved(
          record.id,
        );
      }

      final workspaceRemoved = await _removeEmptyWorkspace(workspace);

      if (!workspaceRemoved) {
        throw OperationSafetyException(
          'Transfer completed, but temporary workspace '
          'cleanup requires inspection.',
          recoveryPath: workspace.path,
        );
      }

      await journal.complete(record.id);

      onPhase?.call(RecoveryPhase.completed);

      return TransferTransactionResult(
        destinationPath: destinationPath,
        transferredBytes: transferredBytes,
        sourceRemoved: sourceRemoved,
        replacementPublished: hasExistingDestination,
        destinationPublished: published,
        destinationVerified: destinationVerified,
        requiresRecovery: false,
      );
    } catch (error) {
      String recoveryMessage = error.toString();

      // Restore a quarantined source only if
      // destructive removal has not started.
      if (sourceQuarantined &&
          !sourceRemovalStarted &&
          quarantinePath != null) {
        try {
          await _restoreEntity(
            storedPath: quarantinePath,
            originalPath: sourcePath,
            backend: backend,
            isDirectory: isDirectory,
          );

          sourceQuarantined = false;

          recoveryMessage += ' Original source restored.';

          if (sourceWorkspace != null) {
            await _removeEmptyWorkspace(
              sourceWorkspace,
            );
          }
        } catch (restoreError) {
          recoveryMessage += ' Source restoration failed: '
              '$restoreError';
        }
      }

      // Restore the previous destination only
      // when no replacement has been published.
      if (!published && backupCreated && !backupCleanupStarted) {
        try {
          await _restoreEntity(
            storedPath: backupPath,
            originalPath: destinationPath,
            backend: backend,
            isDirectory: isDirectory,
          );

          backupCreated = false;

          recoveryMessage += ' Original destination restored.';
        } catch (restoreError) {
          recoveryMessage += ' Backup restoration failed: '
              '$restoreError';
        }
      }

      if (published) {
        recoveryMessage += ' Published destination retained.';
      }

      if (sourceQuarantined && !sourceRemoved) {
        recoveryMessage += ' Quarantined source retained at '
            '$quarantinePath.';
      }

      if (sourceRemovalStarted && !sourceRemoved) {
        recoveryMessage += ' Source removal may be incomplete.';
      }

      if (backupCreated && !backupRemoved) {
        recoveryMessage += ' Original backup requires inspection '
            'at $backupPath.';
      }

      if (backupCleanupStarted && !backupRemoved) {
        recoveryMessage += ' Backup cleanup may be incomplete.';
      }

      if (sourceWorkspace != null && !sourceQuarantined) {
        await _removeEmptyWorkspace(
          sourceWorkspace,
        );
      }

      try {
        record = await journal.update(
          id: record.id,
          phase: RecoveryPhase.needsAttention,
          message: recoveryMessage,
        );

        onPhase?.call(
          RecoveryPhase.needsAttention,
        );
      } catch (journalError) {
        recoveryMessage += ' Recovery journal update failed: '
            '$journalError';
      }

      // Preserve the recovery record even when
      // cancellation interrupted finalization.
      return recoveryResult(
        recoveryMessage,
      );
    }
  }

  void _ensureNoOverlap(
    String sourcePath,
    String destinationPath,
  ) {
    if (OperationPathUtils.samePath(
          sourcePath,
          destinationPath,
        ) ||
        OperationPathUtils.isInside(
          destinationPath,
          sourcePath,
        ) ||
        OperationPathUtils.isInside(
          sourcePath,
          destinationPath,
        )) {
      throw const OperationSafetyException(
        'Source and destination overlap.',
      );
    }
  }

  void _ensureNoPendingRecovery({
    required OperationBackend backend,
    required String sourcePath,
    required String destinationPath,
  }) {
    for (final record in journal.pendingRecords) {
      if (record.backend != backend) {
        continue;
      }

      final protectedPaths = <String>[
        record.sourcePath,
        record.destinationPath,
        if (record.stagingPath != null) record.stagingPath!,
        if (record.backupPath != null) record.backupPath!,
        if (record.workspacePath != null) record.workspacePath!,
        if (record.sourceQuarantinePath != null) record.sourceQuarantinePath!,
        if (record.sourceWorkspacePath != null) record.sourceWorkspacePath!,
      ];

      for (final protectedPath in protectedPaths) {
        if (_pathsOverlap(
              sourcePath,
              protectedPath,
            ) ||
            _pathsOverlap(
              destinationPath,
              protectedPath,
            )) {
          throw OperationSafetyException(
            'An unresolved recovery record protects '
            'this source or destination. '
            'Recovery record: ${record.id}',
            recoveryPath: protectedPath,
          );
        }
      }
    }
  }

  bool _pathsOverlap(
    String first,
    String second,
  ) {
    return OperationPathUtils.samePath(
          first,
          second,
        ) ||
        OperationPathUtils.isInside(
          first,
          second,
        ) ||
        OperationPathUtils.isInside(
          second,
          first,
        );
  }

  bool _sameStat(
    FileStat first,
    FileStat second,
  ) {
    return first.type == second.type &&
        first.size == second.size &&
        first.modified == second.modified &&
        first.changed == second.changed;
  }

  Future<void> _restoreEntity({
    required String storedPath,
    required String originalPath,
    required OperationBackend backend,
    required bool isDirectory,
  }) async {
    final type = await OperationPathUtils.ensureSafeEntity(
      storedPath,
      backend,
    );

    final expectedType = isDirectory
        ? FileSystemEntityType.directory
        : FileSystemEntityType.file;

    if (type != expectedType) {
      throw const OperationSafetyException(
        'Stored recovery item type has changed.',
      );
    }

    await OperationPathUtils.ensureDestination(
      Directory(originalPath).parent.path,
      backend,
    );

    await _ensureMissing(originalPath);

    await _renameEntity(
      sourcePath: storedPath,
      destinationPath: originalPath,
      isDirectory: isDirectory,
    );
  }

  Future<void> _renameEntity({
    required String sourcePath,
    required String destinationPath,
    required bool isDirectory,
  }) async {
    if (isDirectory) {
      await Directory(sourcePath).rename(
        destinationPath,
      );
    } else {
      await File(sourcePath).rename(
        destinationPath,
      );
    }
  }

  Future<void> _ensureMissing(
    String path,
  ) async {
    final type = await FileSystemEntity.type(
      path,
      followLinks: false,
    );

    if (type != FileSystemEntityType.notFound) {
      throw OperationSafetyException(
        'Destination is occupied.',
        recoveryPath: path,
      );
    }
  }

  Future<bool> _removeEmptyWorkspace(
    Directory workspace,
  ) async {
    try {
      final type = await FileSystemEntity.type(
        workspace.path,
        followLinks: false,
      );

      if (type == FileSystemEntityType.notFound) {
        return true;
      }

      if (type != FileSystemEntityType.directory) {
        return false;
      }

      await workspace.delete();

      return true;
    } catch (_) {
      return false;
    }
  }
}
