
import 'dart:io';

import 'file_transfer_engine.dart';
import 'operation_controller.dart';
import 'operation_models.dart';
import 'operation_path_utils.dart';

typedef FolderTransferProgressCallback = void Function(
  int transferredBytes,
  String currentFile,
);

class FolderTransferResult {
  final int transferredBytes;
  final int copiedFiles;
  final int createdFolders;

  const FolderTransferResult({
    required this.transferredBytes,
    required this.copiedFiles,
    required this.createdFolders,
  });
}

class FolderTransferEngine {
  FolderTransferEngine._();

  static Future<FolderTransferResult> copyFolder({
    required Directory source,
    required Directory destination,
    required OperationBackend backend,
    required OperationController controller,
    required FolderTransferProgressCallback onProgress,
  }) async {
    await controller.checkpoint();

    final sourceType =
        await OperationPathUtils.ensureSafeEntity(
      source.path,
      backend,
    );

    if (sourceType != FileSystemEntityType.directory) {
      throw FileSystemException(
        'Source is not a folder.',
        source.path,
      );
    }

    OperationPathUtils.validatePath(
      destination.path,
      backend,
    );

    await OperationPathUtils.ensureDestination(
      destination.parent.path,
      backend,
    );

    await OperationPathUtils.validateTransferDestination(
      source: source.path,
      destinationFolder: destination.parent.path,
      backend: backend,
    );

    OperationPathUtils.validateName(
      OperationPathUtils.basename(destination.path),
    );

    if (OperationPathUtils.samePath(
          source.path,
          destination.path,
        ) ||
        OperationPathUtils.isInside(
          destination.path,
          source.path,
        )) {
      throw FileSystemException(
        'Cannot copy a folder into itself.',
        destination.path,
      );
    }

    await _ensureDestinationAvailable(
      destination.path,
    );

    final stagingDirectory =
        await destination.parent.createTemp(
      '.smartvault_folder_',
    );

    final stagedFolder = Directory(
      OperationPathUtils.join(
        stagingDirectory.path,
        'payload',
      ),
    );

    final state = _FolderTransferState();

    try {
      await controller.checkpoint();

      await stagedFolder.create();

      state.createdFolders++;

      await _copyContents(
        source: source,
        destination: stagedFolder,
        backend: backend,
        controller: controller,
        state: state,
        onProgress: onProgress,
      );

      await controller.checkpoint();

      await OperationPathUtils.ensureSafeEntity(
        source.path,
        backend,
      );

      await OperationPathUtils.ensureDestination(
        destination.parent.path,
        backend,
      );

      await _ensureDestinationAvailable(
        destination.path,
      );

      await controller.checkpoint();

      await stagedFolder.rename(destination.path);

      return FolderTransferResult(
        transferredBytes: state.transferredBytes,
        copiedFiles: state.copiedFiles,
        createdFolders: state.createdFolders,
      );
    } finally {
      await _cleanupStagingDirectory(
        stagingDirectory,
        backend,
      );
    }
  }

  static Future<void> _copyContents({
    required Directory source,
    required Directory destination,
    required OperationBackend backend,
    required OperationController controller,
    required _FolderTransferState state,
    required FolderTransferProgressCallback onProgress,
  }) async {
    await controller.checkpoint();

    final sourceType =
        await OperationPathUtils.ensureSafeEntity(
      source.path,
      backend,
    );

    if (sourceType != FileSystemEntityType.directory) {
      throw FileSystemException(
        'Source folder is no longer available.',
        source.path,
      );
    }

    await for (final entity in source.list(
      recursive: false,
      followLinks: false,
    )) {
      await controller.checkpoint();

      final type =
          await OperationPathUtils.ensureSafeEntity(
        entity.path,
        backend,
      );

      final name = OperationPathUtils.basename(
        entity.path,
      );

      OperationPathUtils.validateName(name);

      final destinationPath =
          OperationPathUtils.join(
        destination.path,
        name,
      );

      await _ensureDestinationAvailable(
        destinationPath,
      );

      if (type == FileSystemEntityType.directory) {
        final childDestination = Directory(
          destinationPath,
        );

        await childDestination.create();

        state.createdFolders++;

        await _copyContents(
          source: Directory(entity.path),
          destination: childDestination,
          backend: backend,
          controller: controller,
          state: state,
          onProgress: onProgress,
        );

        continue;
      }

      if (type != FileSystemEntityType.file) {
        throw FileSystemException(
          'Unsupported item inside source folder.',
          entity.path,
        );
      }

      final previousBytes = state.transferredBytes;

      onProgress(
        previousBytes,
        entity.path,
      );

      final copiedBytes =
          await FileTransferEngine.copyFile(
        source: File(entity.path),
        destination: File(destinationPath),
        controller: controller,
        onProgress: (fileBytes) {
          onProgress(
            previousBytes + fileBytes,
            entity.path,
          );
        },
      );

      state.transferredBytes += copiedBytes;
      state.copiedFiles++;

      onProgress(
        state.transferredBytes,
        entity.path,
      );
    }
  }

  static Future<void> _ensureDestinationAvailable(
    String path,
  ) async {
    final type = await FileSystemEntity.type(
      path,
      followLinks: false,
    );

    if (type != FileSystemEntityType.notFound) {
      throw FileSystemException(
        'Destination already exists.',
        path,
      );
    }
  }

  static Future<void> _cleanupStagingDirectory(
    Directory directory,
    OperationBackend backend,
  ) async {
    try {
      final type = await FileSystemEntity.type(
        directory.path,
        followLinks: false,
      );

      if (type != FileSystemEntityType.directory) {
        return;
      }

      await OperationPathUtils.ensureSafeEntity(
        directory.path,
        backend,
      );

      await _deleteStagedContents(
        directory,
        backend,
      );

      await directory.delete();
    } catch (_) {
      // Leave inaccessible or unexpected contents
      // for explicit recovery instead of forcing deletion.
    }
  }

  static Future<void> _deleteStagedContents(
    Directory directory,
    OperationBackend backend,
  ) async {
    await OperationPathUtils.ensureSafeEntity(
      directory.path,
      backend,
    );

    await for (final entity in directory.list(
      recursive: false,
      followLinks: false,
    )) {
      final type =
          await OperationPathUtils.ensureSafeEntity(
        entity.path,
        backend,
      );

      if (type == FileSystemEntityType.directory) {
        final child = Directory(entity.path);

        await _deleteStagedContents(
          child,
          backend,
        );

        await child.delete();
      } else if (type == FileSystemEntityType.file) {
        await File(entity.path).delete();
      } else {
        throw FileSystemException(
          'Unexpected staging directory contents.',
          entity.path,
        );
      }
    }
  }
}

class _FolderTransferState {
  int transferredBytes = 0;
  int copiedFiles = 0;
  int createdFolders = 0;
}
