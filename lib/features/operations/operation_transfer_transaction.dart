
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
  final bool requiresRecovery;
  final String? recoveryRecordId;
  final String? warning;

  const TransferTransactionResult({
    required this.destinationPath,
    required this.transferredBytes,
    required this.sourceRemoved,
    required this.replacementPublished,
    required this.requiresRecovery,
    this.recoveryRecordId,
    this.warning,
  });
}

class OperationTransferTransaction {
  final OperationRecoveryJournal journal;

  OperationTransferTransaction({
    OperationRecoveryJournal? journal,
  }) : journal =
            journal ?? OperationRecoveryJournal.instance;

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
    if (type != OperationType.copy &&
        type != OperationType.move) {
      throw ArgumentError(
        'Only copy and move transactions are supported.',
      );
    }

    await controller.checkpoint();

    await journal.initialize();

    final sourceType =
        await OperationPathUtils.ensureSafeEntity(
      sourcePath,
      backend,
    );

    final isDirectory =
        sourceType == FileSystemEntityType.directory;

    OperationPathUtils.validatePath(
      destinationPath,
      backend,
    );

    OperationPathUtils.validateName(
      OperationPathUtils.basename(destinationPath),
    );

    final destinationParent =
        await OperationPathUtils.ensureDestination(
      Directory(destinationPath).parent.path,
      backend,
    );

    await OperationPathUtils.validateTransferDestination(
      source: sourcePath,
      destinationFolder: destinationParent.path,
      backend: backend,
    );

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

    final existingType =
        await FileSystemEntity.type(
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

      originalDestinationStat =
          await FileStat.stat(destinationPath);
    }

    await controller.checkpoint();

    final workspace =
        await destinationParent.createTemp(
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
        backupPath: hasExistingDestination
            ? backupPath
            : null,
        workspacePath: workspace.path,
      );
    } catch (_) {
      await _removeEmptyWorkspace(workspace);
      rethrow;
    }

    bool backupCreated = false;
    bool published = false;
    bool sourceRemoved = false;
    bool sourceRemovalStarted = false;
    bool destinationVerified = false;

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
        replacementPublished:
            published && hasExistingDestination,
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
        final result =
            await FolderTransferEngine.copyFolder(
          source: Directory(sourcePath),
          destination: Directory(stagingPath),
          backend: backend,
          controller: controller,
          onProgress: onProgress,
        );

        transferredBytes = result.transferredBytes;
      } else {
        transferredBytes =
            await FileTransferEngine.copyFile(
          source: File(sourcePath),
          destination: File(stagingPath),
          controller: controller,
          onProgress: (bytes) {
            onProgress(
              bytes,
              OperationPathUtils.basename(sourcePath),
            );
          },
        );
      }

      await setPhase(RecoveryPhase.staged);

      await setPhase(RecoveryPhase.verifying);

      await OperationVerificationService.verify(
        sourcePath: sourcePath,
        destinationPath: stagingPath,
        backend: backend,
        controller: controller,
      );

      await setPhase(RecoveryPhase.verified);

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

        final currentType =
            await OperationPathUtils.ensureSafeEntity(
          destinationPath,
          backend,
        );

        if (currentType != existingType) {
          throw const OperationSafetyException(
            'Destination type changed during transfer.',
          );
        }

        final currentStat =
            await FileStat.stat(destinationPath);

        if (!_sameStat(
          originalDestinationStat!,
          currentStat,
        )) {
          throw const OperationSafetyException(
            'Destination changed during transfer.',
          );
        }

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

      await _ensureMissing(destinationPath);

      await _renameEntity(
        sourcePath: stagingPath,
        destinationPath: destinationPath,
        isDirectory: isDirectory,
      );

      published = true;

      await setPhase(RecoveryPhase.published);

      await setPhase(RecoveryPhase.verifying);

      await OperationVerificationService.verify(
        sourcePath: sourcePath,
        destinationPath: destinationPath,
        backend: backend,
        controller: controller,
      );

      destinationVerified = true;

      await setPhase(RecoveryPhase.verified);

      await controller.checkpoint();

      if (type == OperationType.move) {
        // Directory contents can change independently
        // of the root directory metadata. Do not
        // automatically remove a copied directory.
        if (isDirectory) {
          const warning =
              'Folder transfer verified. Original '
              'folder retained for safe finalization.';

          await setPhase(
            RecoveryPhase.needsAttention,
            message: warning,
          );

          return recoveryResult(warning);
        }

        final sourceBefore =
            await FileStat.stat(sourcePath);

        final destinationBefore =
            await FileStat.stat(destinationPath);

        await setPhase(
          RecoveryPhase.sourceRemovalPending,
        );

        await OperationVerificationService.verify(
          sourcePath: sourcePath,
          destinationPath: destinationPath,
          backend: backend,
          controller: controller,
        );

        await controller.checkpoint();

        await OperationPathUtils.ensureSafeEntity(
          sourcePath,
          backend,
        );

        await OperationPathUtils.ensureSafeEntity(
          destinationPath,
          backend,
        );

        final sourceAfter =
            await FileStat.stat(sourcePath);

        final destinationAfter =
            await FileStat.stat(destinationPath);

        if (!_sameStat(
              sourceBefore,
              sourceAfter,
            ) ||
            !_sameStat(
              destinationBefore,
              destinationAfter,
            )) {
          throw const OperationSafetyException(
            'Source or destination changed before '
            'move finalization.',
          );
        }

        // Dart IO cannot atomically verify file
        // identity and delete a path.
        // Preserve the source until a platform-safe
        // finalization primitive is available.
        const warning =
            'File transfer verified. Original source '
            'retained for safe finalization.';

        await setPhase(
          RecoveryPhase.needsAttention,
          message: warning,
        );

        return recoveryResult(warning);
      }

      await setPhase(
        RecoveryPhase.cleanupPending,
      );

      if (backupCreated) {
        // Do not automatically destroy the original
        // destination while publication safety is
        // still dependent on Dart rename semantics.
        final warning =
            'Replacement verified. Original destination '
            'backup retained at $backupPath.';

        await setPhase(
          RecoveryPhase.needsAttention,
          message: warning,
        );

        return recoveryResult(warning);
      }

      final workspaceRemoved =
          await _removeEmptyWorkspace(workspace);

      if (!workspaceRemoved) {
        const warning =
            'Transfer verified, but temporary workspace '
            'cleanup requires inspection.';

        await setPhase(
          RecoveryPhase.needsAttention,
          message: warning,
        );

        return recoveryResult(warning);
      }

      await journal.complete(record.id);

      onPhase?.call(RecoveryPhase.completed);

      return TransferTransactionResult(
        destinationPath: destinationPath,
        transferredBytes: transferredBytes,
        sourceRemoved: sourceRemoved,
        replacementPublished:
            hasExistingDestination,
        requiresRecovery: false,
      );
    } catch (error) {
      String recoveryMessage = error.toString();

      if (!published &&
          backupCreated &&
          !sourceRemovalStarted) {
        try {
          await _restoreBackup(
            backupPath: backupPath,
            destinationPath: destinationPath,
            backend: backend,
            isDirectory: isDirectory,
          );

          backupCreated = false;

          recoveryMessage +=
              ' Original destination restored.';
        } catch (restoreError) {
          recoveryMessage +=
              ' Backup restoration failed: '
              '$restoreError';
        }
      }

      if (published) {
        recoveryMessage +=
            ' Published destination retained.';
      }

      if (sourceRemovalStarted && !sourceRemoved) {
        recoveryMessage +=
            ' Source removal state requires inspection.';
      }

      if (backupCreated) {
        recoveryMessage +=
            ' Original backup retained at $backupPath.';
      }

      try {
        await journal.markNeedsAttention(
          record.id,
          message: recoveryMessage,
        );
      } catch (journalError) {
        recoveryMessage +=
            ' Recovery journal update failed: '
            '$journalError';
      }

      if (published && destinationVerified) {
        return recoveryResult(recoveryMessage);
      }

      if (error is OperationCancelledException &&
          !published &&
          !backupCreated &&
          !sourceRemovalStarted) {
        rethrow;
      }

      throw OperationSafetyException(
        recoveryMessage,
        recoveryPath: workspace.path,
      );
    }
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

  Future<void> _restoreBackup({
    required String backupPath,
    required String destinationPath,
    required OperationBackend backend,
    required bool isDirectory,
  }) async {
    final type =
        await OperationPathUtils.ensureSafeEntity(
      backupPath,
      backend,
    );

    final expectedType = isDirectory
        ? FileSystemEntityType.directory
        : FileSystemEntityType.file;

    if (type != expectedType) {
      throw const OperationSafetyException(
        'Backup type has changed.',
      );
    }

    await OperationPathUtils.ensureDestination(
      Directory(destinationPath).parent.path,
      backend,
    );

    await _ensureMissing(destinationPath);

    await _renameEntity(
      sourcePath: backupPath,
      destinationPath: destinationPath,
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
