
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';

import '../operations/operation_models.dart';
import '../operations/operation_path_utils.dart';

class PreparedImportBatch {
  final String workspacePath;
  final String destinationPath;
  final List<OperationItem> items;

  PreparedImportBatch({
    required this.workspacePath,
    required this.destinationPath,
    required List<OperationItem> items,
  }) : items = List.unmodifiable(items);

  int get totalItems => items.length;

  int get totalBytes => items.fold<int>(
        0,
        (total, item) =>
            total + (item.sizeBytes ?? 0),
      );

  bool get isEmpty => items.isEmpty;
}

class ImportPreparationException implements Exception {
  final String message;

  const ImportPreparationException(
    this.message,
  );

  @override
  String toString() => message;
}

typedef ImportPreparationProgress = void Function(
  int completedItems,
  int totalItems,
  String currentFile,
);

class FileImportService {
  FileImportService._();

  static const String _importFolderName =
      'Imported Files';

  static const String _stagingFolderName =
      'import_staging';

  static const String _workspacePrefix =
      'batch_';

  static Future<Directory> getImportDirectory() async {
    final appDirectory =
        await getApplicationDocumentsDirectory();

    final importDirectory = Directory(
      OperationPathUtils.join(
        appDirectory.path,
        _importFolderName,
      ),
    );

    return _ensureDirectory(importDirectory);
  }

  static Future<Directory> getStagingDirectory() async {
    final supportDirectory =
        await getApplicationSupportDirectory();

    final stagingDirectory = Directory(
      OperationPathUtils.join(
        supportDirectory.path,
        _stagingFolderName,
      ),
    );

    return _ensureDirectory(stagingDirectory);
  }

  static Future<Directory> _ensureDirectory(
    Directory directory,
  ) async {
    final type = await FileSystemEntity.type(
      directory.path,
      followLinks: false,
    );

    if (type == FileSystemEntityType.notFound) {
      await directory.create(recursive: true);
    } else if (type !=
        FileSystemEntityType.directory) {
      throw ImportPreparationException(
        'Invalid directory: ${directory.path}',
      );
    }

    final verifiedType =
        await FileSystemEntity.type(
      directory.path,
      followLinks: false,
    );

    if (verifiedType !=
        FileSystemEntityType.directory) {
      throw ImportPreparationException(
        'Unable to access directory: '
        '${directory.path}',
      );
    }

    return directory;
  }

  static Future<PreparedImportBatch> prepareFiles(
    List<PlatformFile> selectedFiles, {
    ImportPreparationProgress? onProgress,
    bool Function()? isCancelled,
  }) async {
    if (selectedFiles.isEmpty) {
      throw const ImportPreparationException(
        'No files were selected.',
      );
    }

    final files =
        List<PlatformFile>.of(selectedFiles);

    for (final file in files) {
      OperationPathUtils.validateName(
        file.name,
      );
    }

    final destination =
        await getImportDirectory();

    final stagingDirectory =
        await getStagingDirectory();

    final workspace =
        await stagingDirectory.createTemp(
      _workspacePrefix,
    );

    final items = <OperationItem>[];

    try {
      for (var index = 0;
          index < files.length;
          index++) {
        _checkCancellation(isCancelled);

        final selectedFile = files[index];

        onProgress?.call(
          index,
          files.length,
          selectedFile.name,
        );

        // Each file receives a separate directory.
        // Duplicate original names remain supported.
        final itemDirectory = Directory(
          OperationPathUtils.join(
            workspace.path,
            'item_$index',
          ),
        );

        await itemDirectory.create();

        final stagedFile = File(
          OperationPathUtils.join(
            itemDirectory.path,
            selectedFile.name,
          ),
        );

        final writtenBytes =
            await _prepareSingleFile(
          selectedFile: selectedFile,
          destination: stagedFile,
          isCancelled: isCancelled,
        );

        _checkCancellation(isCancelled);

        items.add(
          OperationItem(
            source: stagedFile.path,
            name: selectedFile.name,
            isDirectory: false,
            sizeBytes: writtenBytes,
          ),
        );

        onProgress?.call(
          index + 1,
          files.length,
          selectedFile.name,
        );
      }

      _checkCancellation(isCancelled);

      return PreparedImportBatch(
        workspacePath: workspace.path,
        destinationPath: destination.path,
        items: items,
      );
    } catch (error) {
      try {
        await discardPreparedBatch(
          workspace.path,
        );
      } catch (cleanupError) {
        throw ImportPreparationException(
          'Import preparation failed: $error\n'
          'Temporary files could not be removed: '
          '$cleanupError',
        );
      }

      rethrow;
    }
  }

  static Future<int> _prepareSingleFile({
    required PlatformFile selectedFile,
    required File destination,
    bool Function()? isCancelled,
  }) async {
    _checkCancellation(isCancelled);

    final sourcePath = selectedFile.path;

    Stream<List<int>>? sourceStream;

    File? localSource;
    FileStat? initialSourceStat;

    if (sourcePath != null &&
        sourcePath.isNotEmpty) {
      final sourceType =
          await FileSystemEntity.type(
        sourcePath,
        followLinks: false,
      );

      if (sourceType ==
          FileSystemEntityType.file) {
        localSource = File(sourcePath);

        initialSourceStat =
            await localSource.stat();

        sourceStream = localSource.openRead();
      }
    }

    sourceStream ??= selectedFile.readStream;

    final bytes = selectedFile.bytes;

    if (sourceStream == null && bytes != null) {
      sourceStream = Stream<List<int>>.value(
        bytes,
      );
    }

    if (sourceStream == null) {
      throw ImportPreparationException(
        'Cannot read ${selectedFile.name}. '
        'Please select the file again.',
      );
    }

    final existingType =
        await FileSystemEntity.type(
      destination.path,
      followLinks: false,
    );

    if (existingType !=
        FileSystemEntityType.notFound) {
      throw const ImportPreparationException(
        'Import staging destination already exists.',
      );
    }

    RandomAccessFile? output;

    var writtenBytes = 0;

    try {
      await destination.create(
        exclusive: true,
      );

      output = await destination.open(
        mode: FileMode.write,
      );

      await for (final chunk in sourceStream) {
        _checkCancellation(isCancelled);

        if (chunk.isEmpty) continue;

        await output.writeFrom(chunk);

        writtenBytes += chunk.length;
      }

      _checkCancellation(isCancelled);

      await output.flush();
      await output.close();

      output = null;

      final stagedLength =
          await destination.length();

      if (stagedLength != writtenBytes) {
        throw ImportPreparationException(
          'Incomplete staging copy for '
          '${selectedFile.name}.',
        );
      }

      if (selectedFile.size >= 0 &&
          selectedFile.size != writtenBytes) {
        throw ImportPreparationException(
          'File size changed while preparing '
          '${selectedFile.name}. '
          'Please select it again.',
        );
      }

      if (localSource != null &&
          initialSourceStat != null) {
        final finalSourceStat =
            await localSource.stat();

        if (finalSourceStat.type !=
                FileSystemEntityType.file ||
            finalSourceStat.size !=
                initialSourceStat.size ||
            finalSourceStat.modified !=
                initialSourceStat.modified ||
            finalSourceStat.changed !=
                initialSourceStat.changed ||
            initialSourceStat.size !=
                writtenBytes) {
          throw ImportPreparationException(
            '${selectedFile.name} changed '
            'during import preparation.',
          );
        }
      }

      return writtenBytes;
    } finally {
      if (output != null) {
        try {
          await output.close();
        } catch (_) {
          // Batch cleanup handles incomplete files.
        }
      }
    }
  }

  static void _checkCancellation(
    bool Function()? isCancelled,
  ) {
    if (isCancelled?.call() == true) {
      throw const ImportPreparationException(
        'Import preparation cancelled.',
      );
    }
  }

  static Future<void> validatePreparedItem(
    OperationItem item,
  ) async {
    if (item.isDirectory) {
      throw const ImportPreparationException(
        'Folder imports are not supported.',
      );
    }

    OperationPathUtils.validateName(
      item.name,
    );

    final stagingDirectory =
        await getStagingDirectory();

    final stagingRoot =
        await stagingDirectory
            .resolveSymbolicLinks();

    final source = File(item.source);

    final type = await FileSystemEntity.type(
      source.path,
      followLinks: false,
    );

    if (type != FileSystemEntityType.file) {
      throw ImportPreparationException(
        'Prepared source is unavailable: '
        '${item.name}',
      );
    }

    final resolvedSource =
        await source.resolveSymbolicLinks();

    if (!OperationPathUtils.isInside(
      resolvedSource,
      stagingRoot,
    )) {
      throw const ImportPreparationException(
        'Import source is outside the staging area.',
      );
    }

    final itemDirectory = source.parent;

    final workspace = itemDirectory.parent;

    await _validateWorkspace(workspace.path);

    final directoryType =
        await FileSystemEntity.type(
      itemDirectory.path,
      followLinks: false,
    );

    if (directoryType !=
        FileSystemEntityType.directory) {
      throw const ImportPreparationException(
        'Invalid import item directory.',
      );
    }

    final expectedPath =
        OperationPathUtils.join(
      itemDirectory.path,
      item.name,
    );

    if (!OperationPathUtils.samePath(
      source.path,
      expectedPath,
    )) {
      throw const ImportPreparationException(
        'Prepared file name does not match.',
      );
    }

    final actualSize = await source.length();

    if (item.sizeBytes != null &&
        actualSize != item.sizeBytes) {
      throw ImportPreparationException(
        'Prepared file size changed: '
        '${item.name}',
      );
    }
  }

  static Future<void> validateImportDestination(
    String destinationPath,
  ) async {
    final expected =
        await getImportDirectory();

    if (!OperationPathUtils.samePath(
      expected.path,
      destinationPath,
    )) {
      throw const ImportPreparationException(
        'Invalid SmartVault import destination.',
      );
    }

    final directory = Directory(
      destinationPath,
    );

    final type = await FileSystemEntity.type(
      directory.path,
      followLinks: false,
    );

    if (type !=
        FileSystemEntityType.directory) {
      throw const ImportPreparationException(
        'Import destination is unavailable.',
      );
    }

    final expectedResolved =
        await expected.resolveSymbolicLinks();

    final actualResolved =
        await directory.resolveSymbolicLinks();

    if (!OperationPathUtils.samePath(
      expectedResolved,
      actualResolved,
    )) {
      throw const ImportPreparationException(
        'Import destination could not be verified.',
      );
    }
  }

  static Future<Directory> _validateWorkspace(
    String workspacePath,
  ) async {
    final stagingDirectory =
        await getStagingDirectory();

    final workspace = Directory(
      workspacePath,
    );

    if (!OperationPathUtils.samePath(
      workspace.parent.path,
      stagingDirectory.path,
    )) {
      throw const ImportPreparationException(
        'Invalid import workspace location.',
      );
    }

    final name = OperationPathUtils.basename(
      workspace.path,
    );

    if (!name.startsWith(_workspacePrefix)) {
      throw const ImportPreparationException(
        'Invalid import workspace name.',
      );
    }

    final type = await FileSystemEntity.type(
      workspace.path,
      followLinks: false,
    );

    if (type !=
        FileSystemEntityType.directory) {
      throw const ImportPreparationException(
        'Import workspace is unavailable.',
      );
    }

    final resolvedRoot =
        await stagingDirectory
            .resolveSymbolicLinks();

    final resolvedWorkspace =
        await workspace.resolveSymbolicLinks();

    final expectedWorkspace =
        OperationPathUtils.join(
      resolvedRoot,
      name,
    );

    if (!OperationPathUtils.samePath(
      resolvedWorkspace,
      expectedWorkspace,
    )) {
      throw const ImportPreparationException(
        'Unsafe import workspace location.',
      );
    }

    return workspace;
  }

  static Future<void> discardPreparedBatch(
    String workspacePath,
  ) async {
    final workspace =
        await _validateWorkspace(
      workspacePath,
    );

    // Only remove files belonging to a validated
    // import workspace. Never follow symbolic links.
    await _validateCleanupTree(workspace);

    await _deleteWorkspaceTree(workspace);
  }

  static Future<void> _validateCleanupTree(
    Directory directory,
  ) async {
    await for (final entity in directory.list(
      followLinks: false,
    )) {
      final type =
          await FileSystemEntity.type(
        entity.path,
        followLinks: false,
      );

      if (type ==
          FileSystemEntityType.directory) {
        await _validateCleanupTree(
          Directory(entity.path),
        );
      } else if (type !=
          FileSystemEntityType.file) {
        throw ImportPreparationException(
          'Unexpected item in import workspace: '
          '${entity.path}',
        );
      }
    }
  }

  static Future<void> _deleteWorkspaceTree(
    Directory directory,
  ) async {
    final directoryType =
        await FileSystemEntity.type(
      directory.path,
      followLinks: false,
    );

    if (directoryType !=
        FileSystemEntityType.directory) {
      throw const ImportPreparationException(
        'Import workspace changed during cleanup.',
      );
    }

    await for (final entity in directory.list(
      followLinks: false,
    )) {
      final type =
          await FileSystemEntity.type(
        entity.path,
        followLinks: false,
      );

      if (type ==
          FileSystemEntityType.directory) {
        await _deleteWorkspaceTree(
          Directory(entity.path),
        );
      } else if (type ==
          FileSystemEntityType.file) {
        await File(entity.path).delete();
      } else {
        throw ImportPreparationException(
          'Unsafe item encountered during cleanup: '
          '${entity.path}',
        );
      }
    }

    await directory.delete();
  }

  // Legacy compatibility method.
  // The existing import screen continues to work
  // until it is connected to Operation Manager.
  static Future<List<File>> importFiles(
    List<PlatformFile> selectedFiles,
  ) async {
    if (selectedFiles.isEmpty) {
      return [];
    }

    final destination =
        await getImportDirectory();

    final importedFiles = <File>[];

    for (final selectedFile in selectedFiles) {
      OperationPathUtils.validateName(
        selectedFile.name,
      );

      final target =
          await _createUniqueTarget(
        destination,
        selectedFile.name,
      );

      var targetCreated = false;

      try {
        final sourcePath = selectedFile.path;

        Stream<List<int>>? stream;

        if (sourcePath != null &&
            sourcePath.isNotEmpty) {
          final sourceType =
              await FileSystemEntity.type(
            sourcePath,
            followLinks: false,
          );

          if (sourceType ==
              FileSystemEntityType.file) {
            stream = File(sourcePath).openRead();
          }
        }

        stream ??= selectedFile.readStream;

        final bytes = selectedFile.bytes;

        if (stream == null && bytes != null) {
          stream = Stream<List<int>>.value(
            bytes,
          );
        }

        if (stream == null) {
          throw ImportPreparationException(
            'Cannot read ${selectedFile.name}. '
            'Please select the file again.',
          );
        }

        await target.create(
          exclusive: true,
        );

        targetCreated = true;

        final output = await target.open(
          mode: FileMode.write,
        );

        var writtenBytes = 0;

        try {
          await for (final chunk in stream) {
            await output.writeFrom(chunk);

            writtenBytes += chunk.length;
          }

          await output.flush();
        } finally {
          await output.close();
        }

        if (await target.length() !=
            writtenBytes) {
          throw const ImportPreparationException(
            'Imported file size verification failed.',
          );
        }

        if (selectedFile.size >= 0 &&
            selectedFile.size != writtenBytes) {
          throw const ImportPreparationException(
            'Imported file size does not match '
            'the selected file.',
          );
        }

        importedFiles.add(target);
      } catch (error) {
        if (targetCreated) {
          try {
            final type =
                await FileSystemEntity.type(
              target.path,
              followLinks: false,
            );

            if (type ==
                FileSystemEntityType.file) {
              await target.delete();
            }
          } catch (cleanupError) {
            throw ImportPreparationException(
              'Could not import '
              '${selectedFile.name}: $error\n'
              'Incomplete file cleanup failed: '
              '$cleanupError',
            );
          }
        }

        throw ImportPreparationException(
          'Could not import '
          '${selectedFile.name}: $error',
        );
      }
    }

    return importedFiles;
  }

  static Future<File> _createUniqueTarget(
    Directory destination,
    String originalName,
  ) async {
    OperationPathUtils.validateName(
      originalName,
    );

    final extensionIndex =
        originalName.lastIndexOf('.');

    final hasExtension =
        extensionIndex > 0 &&
        extensionIndex <
            originalName.length - 1;

    final baseName = hasExtension
        ? originalName.substring(
            0,
            extensionIndex,
          )
        : originalName;

    final extension = hasExtension
        ? originalName.substring(
            extensionIndex,
          )
        : '';

    for (var counter = 0;
        counter <= 10000;
        counter++) {
      final targetName = counter == 0
          ? originalName
          : '$baseName ($counter)$extension';

      final target = File(
        OperationPathUtils.join(
          destination.path,
          targetName,
        ),
      );

      final type =
          await FileSystemEntity.type(
        target.path,
        followLinks: false,
      );

      if (type ==
          FileSystemEntityType.notFound) {
        return target;
      }
    }

    throw ImportPreparationException(
      'Could not find an available name for '
      '$originalName.',
    );
  }
}
