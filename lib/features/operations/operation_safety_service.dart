import 'dart:io';

import 'operation_controller.dart';
import 'operation_models.dart';
import 'operation_path_utils.dart';

class OperationSafetyException implements Exception {
  final String message;
  final String? recoveryPath;

  const OperationSafetyException(
    this.message, {
    this.recoveryPath,
  });

  @override
  String toString() {
    if (recoveryPath == null) {
      return message;
    }

    return '$message Recovery location: $recoveryPath';
  }
}

class OperationDestinationBackup {
  final String originalPath;
  final String backupPath;
  final String workspacePath;
  final bool isDirectory;
  final OperationBackend backend;

  bool _closed = false;

  OperationDestinationBackup({
    required this.originalPath,
    required this.backupPath,
    required this.workspacePath,
    required this.isDirectory,
    required this.backend,
  });

  bool get isClosed => _closed;

  Future<void> restore() async {
    if (_closed) return;

    final originalType = await FileSystemEntity.type(
      originalPath,
      followLinks: false,
    );

    if (originalType != FileSystemEntityType.notFound) {
      throw OperationSafetyException(
        'Cannot restore the original item because '
        'the destination is occupied.',
        recoveryPath: backupPath,
      );
    }

    await OperationPathUtils.ensureDestination(
      Directory(originalPath).parent.path,
      backend,
    );

    final backupType = await OperationPathUtils.ensureSafeEntity(
      backupPath,
      backend,
    );

    final expectedType = isDirectory
        ? FileSystemEntityType.directory
        : FileSystemEntityType.file;

    if (backupType != expectedType) {
      throw OperationSafetyException(
        'The backup item has changed.',
        recoveryPath: backupPath,
      );
    }

    try {
      if (isDirectory) {
        await Directory(backupPath).rename(
          originalPath,
        );
      } else {
        await File(backupPath).rename(
          originalPath,
        );
      }

      _closed = true;

      await _removeEmptyWorkspace();
    } catch (error) {
      throw OperationSafetyException(
        'Unable to restore the original item: $error',
        recoveryPath: backupPath,
      );
    }
  }

  Future<void> discard() async {
    if (_closed) return;

    final destinationType = await OperationPathUtils.ensureSafeEntity(
      originalPath,
      backend,
    );

    final expectedType = isDirectory
        ? FileSystemEntityType.directory
        : FileSystemEntityType.file;

    if (destinationType != expectedType) {
      throw OperationSafetyException(
        'Replacement could not be verified. '
        'The original backup has been retained.',
        recoveryPath: backupPath,
      );
    }

    try {
      await OperationSafetyService.deleteSafely(
        path: backupPath,
        backend: backend,
      );

      _closed = true;

      await _removeEmptyWorkspace();
    } catch (error) {
      throw OperationSafetyException(
        'Replacement exists, but backup cleanup '
        'could not be completed: $error',
        recoveryPath: backupPath,
      );
    }
  }

  Future<void> _removeEmptyWorkspace() async {
    try {
      await OperationPathUtils.ensureSafeEntity(
        workspacePath,
        backend,
      );

      await Directory(workspacePath).delete();
    } catch (_) {
      // Never force-delete unexpected workspace contents.
    }
  }
}

class OperationSafetyService {
  OperationSafetyService._();

  static Future<OperationDestinationBackup> backupDestination({
    required String destinationPath,
    required OperationBackend backend,
    required OperationController controller,
  }) async {
    await controller.checkpoint();

    final type = await OperationPathUtils.ensureSafeEntity(
      destinationPath,
      backend,
    );

    final parent = Directory(destinationPath).parent;

    await OperationPathUtils.ensureDestination(
      parent.path,
      backend,
    );

    final workspace = await parent.createTemp(
      '.smartvault_backup_',
    );

    final backupPath = OperationPathUtils.join(
      workspace.path,
      'original',
    );

    final isDirectory = type == FileSystemEntityType.directory;

    try {
      await controller.checkpoint();

      final currentType = await OperationPathUtils.ensureSafeEntity(
        destinationPath,
        backend,
      );

      if (currentType != type) {
        throw const OperationSafetyException(
          'Destination changed before replacement.',
        );
      }

      if (isDirectory) {
        await Directory(destinationPath).rename(
          backupPath,
        );
      } else {
        await File(destinationPath).rename(
          backupPath,
        );
      }

      return OperationDestinationBackup(
        originalPath: destinationPath,
        backupPath: backupPath,
        workspacePath: workspace.path,
        isDirectory: isDirectory,
        backend: backend,
      );
    } catch (_) {
      try {
        await workspace.delete();
      } catch (_) {
        // Preserve any existing backup contents.
      }

      rethrow;
    }
  }

  static Future<void> validateTree({
    required String path,
    required OperationBackend backend,
    OperationController? controller,
  }) async {
    if (controller != null) {
      await controller.checkpoint();
    }

    final type = await OperationPathUtils.ensureSafeEntity(
      path,
      backend,
    );

    if (type == FileSystemEntityType.file) {
      return;
    }

    await for (final child in Directory(path).list(
      recursive: false,
      followLinks: false,
    )) {
      await validateTree(
        path: child.path,
        backend: backend,
        controller: controller,
      );
    }
  }

  static Future<void> deleteSafely({
    required String path,
    required OperationBackend backend,
    OperationController? controller,
  }) async {
    // Validate the entire tree before deleting anything.
    await validateTree(
      path: path,
      backend: backend,
      controller: controller,
    );

    if (controller != null) {
      await controller.checkpoint();
    }

    // Once deletion starts, finish the current item
    // rather than deliberately leaving it half-deleted.
    await _deleteValidatedTree(
      path: path,
      backend: backend,
    );
  }

  static Future<void> _deleteValidatedTree({
    required String path,
    required OperationBackend backend,
  }) async {
    final type = await OperationPathUtils.ensureSafeEntity(
      path,
      backend,
    );

    if (type == FileSystemEntityType.file) {
      await File(path).delete();

      return;
    }

    final directory = Directory(path);

    await for (final child in directory.list(
      recursive: false,
      followLinks: false,
    )) {
      await _deleteValidatedTree(
        path: child.path,
        backend: backend,
      );
    }

    await directory.delete();
  }

  static Future<bool> tryDirectMove({
    required String sourcePath,
    required String destinationPath,
    required OperationBackend backend,
    required OperationController controller,
  }) async {
    await controller.checkpoint();

    final sourceType = await OperationPathUtils.ensureSafeEntity(
      sourcePath,
      backend,
    );

    OperationPathUtils.validatePath(
      destinationPath,
      backend,
    );

    OperationPathUtils.validateName(
      OperationPathUtils.basename(destinationPath),
    );

    await OperationPathUtils.validateTransferDestination(
      source: sourcePath,
      destinationFolder: Directory(destinationPath).parent.path,
      backend: backend,
    );

    if (OperationPathUtils.samePath(
          sourcePath,
          destinationPath,
        ) ||
        OperationPathUtils.isInside(
          destinationPath,
          sourcePath,
        )) {
      throw const OperationSafetyException(
        'Invalid move destination.',
      );
    }

    await validateTree(
      path: sourcePath,
      backend: backend,
      controller: controller,
    );

    await controller.checkpoint();

    final destinationType = await FileSystemEntity.type(
      destinationPath,
      followLinks: false,
    );

    if (destinationType != FileSystemEntityType.notFound) {
      throw const OperationSafetyException(
        'Move destination already exists.',
      );
    }

    try {
      if (sourceType == FileSystemEntityType.directory) {
        await Directory(sourcePath).rename(
          destinationPath,
        );
      } else {
        await File(sourcePath).rename(
          destinationPath,
        );
      }

      return true;
    } on FileSystemException {
      final remainingSourceType = await FileSystemEntity.type(
        sourcePath,
        followLinks: false,
      );

      final remainingDestinationType = await FileSystemEntity.type(
        destinationPath,
        followLinks: false,
      );

      if (remainingSourceType == sourceType &&
          remainingDestinationType == FileSystemEntityType.notFound) {
        // The executor may attempt a verified
        // copy-based move instead.
        return false;
      }

      throw const OperationSafetyException(
        'Move state is uncertain. Review the source '
        'and destination before retrying.',
      );
    }
  }
}
