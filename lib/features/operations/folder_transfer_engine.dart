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

    final sourceType = await OperationPathUtils.ensureSafeEntity(
      source.path,
      backend,
    );

    if (sourceType != FileSystemEntityType.directory) {
      throw FileSystemException(
        'Source is not a folder.',
        source.path,
      );
    }

    // Validate the actual destination name instead
    // of assuming it matches the source folder.
    await OperationPathUtils.validateTransferTarget(
      source: source.path,
      destinationPath: destination.path,
      backend: backend,
    );

    final destinationParent = await OperationPathUtils.ensureDestination(
      destination.parent.path,
      backend,
    );

    await _ensureDestinationAvailable(
      destination.path,
    );

    await controller.checkpoint();

    final stagingDirectory = await destinationParent.createTemp(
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

      await OperationPathUtils.ensureDestination(
        stagingDirectory.path,
        backend,
      );

      await _ensureDestinationAvailable(
        stagedFolder.path,
      );

      await stagedFolder.create();

      state.createdPaths.add(stagedFolder.path);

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

      // Revalidate the final destination before
      // publishing the completed folder.
      await OperationPathUtils.validateTransferTarget(
        source: source.path,
        destinationPath: destination.path,
        backend: backend,
      );

      await OperationPathUtils.ensureDestination(
        stagedFolder.path,
        backend,
      );

      await controller.checkpoint();

      await _ensureDestinationAvailable(
        destination.path,
      );

      await stagedFolder.rename(
        destination.path,
      );

      state.published = true;

      return FolderTransferResult(
        transferredBytes: state.transferredBytes,
        copiedFiles: state.copiedFiles,
        createdFolders: state.createdFolders,
      );
    } finally {
      await _cleanupStagingDirectory(
        directory: stagingDirectory,
        backend: backend,
        state: state,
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

    final sourceType = await OperationPathUtils.ensureSafeEntity(
      source.path,
      backend,
    );

    if (sourceType != FileSystemEntityType.directory) {
      throw FileSystemException(
        'Source folder is no longer available.',
        source.path,
      );
    }

    await OperationPathUtils.ensureDestination(
      destination.path,
      backend,
    );

    await for (final entity in source.list(
      recursive: false,
      followLinks: false,
    )) {
      await controller.checkpoint();

      final type = await OperationPathUtils.ensureSafeEntity(
        entity.path,
        backend,
      );

      final name = OperationPathUtils.basename(
        entity.path,
      );

      OperationPathUtils.validateName(name);

      final destinationPath = OperationPathUtils.join(
        destination.path,
        name,
      );

      OperationPathUtils.validatePath(
        destinationPath,
        backend,
      );

      await OperationPathUtils.ensureDestination(
        destination.path,
        backend,
      );

      await _ensureDestinationAvailable(
        destinationPath,
      );

      if (type == FileSystemEntityType.directory) {
        final childDestination = Directory(
          destinationPath,
        );

        await childDestination.create();

        state.createdPaths.add(
          childDestination.path,
        );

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

      final copiedBytes = await FileTransferEngine.copyFile(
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

      state.createdPaths.add(
        destinationPath,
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

  static Future<void> _cleanupStagingDirectory({
    required Directory directory,
    required OperationBackend backend,
    required _FolderTransferState state,
  }) async {
    try {
      final type = await FileSystemEntity.type(
        directory.path,
        followLinks: false,
      );

      if (type == FileSystemEntityType.notFound) {
        return;
      }

      if (type != FileSystemEntityType.directory) {
        return;
      }

      await OperationPathUtils.ensureSafeEntity(
        directory.path,
        backend,
      );

      // If publication succeeded, only remove
      // the now-empty staging workspace.
      if (state.published) {
        await directory.delete();
        return;
      }

      // Clean up only paths created by this transfer.
      // Process children before their parent folders.
      for (final path in state.createdPaths.reversed) {
        if (!OperationPathUtils.isInside(
          path,
          directory.path,
        )) {
          continue;
        }

        try {
          await _removeCreatedEntity(
            path: path,
            backend: backend,
          );
        } catch (_) {
          // Preserve unexpected or inaccessible
          // contents instead of forcing deletion.
        }
      }

      // Non-recursive deletion prevents removal
      // of untracked files or folders.
      await directory.delete();
    } catch (_) {
      // Preserve remaining staging contents
      // for inspection and recovery.
    }
  }

  static Future<void> _removeCreatedEntity({
    required String path,
    required OperationBackend backend,
  }) async {
    final type = await FileSystemEntity.type(
      path,
      followLinks: false,
    );

    if (type == FileSystemEntityType.notFound) {
      return;
    }

    final safeType = await OperationPathUtils.ensureSafeEntity(
      path,
      backend,
    );

    if (safeType != type) {
      throw FileSystemException(
        'Staging item type changed.',
        path,
      );
    }

    if (type == FileSystemEntityType.directory) {
      await Directory(path).delete();
      return;
    }

    if (type == FileSystemEntityType.file) {
      await File(path).delete();
      return;
    }

    throw FileSystemException(
      'Unexpected staging item.',
      path,
    );
  }
}

class _FolderTransferState {
  int transferredBytes = 0;

  int copiedFiles = 0;

  int createdFolders = 0;

  bool published = false;

  final List<String> createdPaths = [];
}
