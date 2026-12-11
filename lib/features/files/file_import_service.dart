import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';

import '../operations/operation_models.dart';
import '../operations/operation_path_utils.dart';
import '../operations/operation_recovery_journal.dart';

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
        (total, item) => total + (item.sizeBytes ?? 0),
      );

  bool get isEmpty => items.isEmpty;
}

class ImportPreparationException implements Exception {
  final String message;

  const ImportPreparationException(this.message);

  @override
  String toString() => message;
}

class ImportCleanupFailure {
  final String path;
  final String message;

  const ImportCleanupFailure({
    required this.path,
    required this.message,
  });
}

class ImportCleanupResult {
  final int removedFiles;
  final int missingFiles;
  final int protectedFiles;
  final int removedDirectories;
  final int releasedBytes;

  final List<ImportCleanupFailure> failures;

  ImportCleanupResult({
    this.removedFiles = 0,
    this.missingFiles = 0,
    this.protectedFiles = 0,
    this.removedDirectories = 0,
    this.releasedBytes = 0,
    List<ImportCleanupFailure> failures = const [],
  }) : failures = List.unmodifiable(failures);

  bool get hasErrors => failures.isNotEmpty;

  bool get hasProtectedFiles => protectedFiles > 0;

  bool get isSuccessful => !hasErrors;

  int get processedFiles => removedFiles + missingFiles + protectedFiles;
}

typedef ImportPreparationProgress = void Function(
  int completedItems,
  int totalItems,
  String currentFile,
);

typedef ImportProtectedPathsProvider = Iterable<String> Function();

class FileImportService {
  FileImportService._();

  static const String _importFolderName = 'Imported Files';

  static const String _stagingFolderName = 'import_staging';

  static const String _workspacePrefix = 'batch_';

  static final OperationRecoveryJournal _journal =
      OperationRecoveryJournal.instance;

  static bool _cleanupRunning = false;

  static bool get isCleanupRunning => _cleanupRunning;

  static Future<Directory> getImportDirectory() async {
    final appDirectory = await getApplicationDocumentsDirectory();

    final importDirectory = Directory(
      OperationPathUtils.join(
        appDirectory.path,
        _importFolderName,
      ),
    );

    return _ensureDirectory(importDirectory);
  }

  static Future<Directory> getStagingDirectory() async {
    final supportDirectory = await getApplicationSupportDirectory();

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
    } else if (type != FileSystemEntityType.directory) {
      throw ImportPreparationException(
        'Invalid directory: ${directory.path}',
      );
    }

    final verifiedType = await FileSystemEntity.type(
      directory.path,
      followLinks: false,
    );

    if (verifiedType != FileSystemEntityType.directory) {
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

    final files = List<PlatformFile>.of(selectedFiles);

    for (final file in files) {
      OperationPathUtils.validateName(
        file.name,
      );
    }

    final destination = await getImportDirectory();

    final stagingDirectory = await getStagingDirectory();

    final workspace = await stagingDirectory.createTemp(
      _workspacePrefix,
    );

    final items = <OperationItem>[];

    try {
      for (var index = 0; index < files.length; index++) {
        _checkCancellation(isCancelled);

        final selectedFile = files[index];

        onProgress?.call(
          index,
          files.length,
          selectedFile.name,
        );

        // Separate directories allow files
        // with duplicate original names.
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

        final writtenBytes = await _prepareSingleFile(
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

    if (sourcePath != null && sourcePath.isNotEmpty) {
      final sourceType = await FileSystemEntity.type(
        sourcePath,
        followLinks: false,
      );

      if (sourceType == FileSystemEntityType.file) {
        localSource = File(sourcePath);

        initialSourceStat = await localSource.stat();

        sourceStream = localSource.openRead();
      }
    }

    sourceStream ??= selectedFile.readStream;

    final bytes = selectedFile.bytes;

    if (sourceStream == null && bytes != null) {
      sourceStream = Stream<List<int>>.value(bytes);
    }

    if (sourceStream == null) {
      throw ImportPreparationException(
        'Cannot read ${selectedFile.name}. '
        'Please select the file again.',
      );
    }

    final existingType = await FileSystemEntity.type(
      destination.path,
      followLinks: false,
    );

    if (existingType != FileSystemEntityType.notFound) {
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

      final stagedLength = await destination.length();

      if (stagedLength != writtenBytes) {
        throw ImportPreparationException(
          'Incomplete staging copy for '
          '${selectedFile.name}.',
        );
      }

      if (selectedFile.size >= 0 && selectedFile.size != writtenBytes) {
        throw ImportPreparationException(
          'File size changed while preparing '
          '${selectedFile.name}. '
          'Please select it again.',
        );
      }

      if (localSource != null && initialSourceStat != null) {
        final finalSourceStat = await localSource.stat();

        if (finalSourceStat.type != FileSystemEntityType.file ||
            finalSourceStat.size != initialSourceStat.size ||
            finalSourceStat.modified != initialSourceStat.modified ||
            finalSourceStat.changed != initialSourceStat.changed ||
            initialSourceStat.size != writtenBytes) {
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

    final stagingDirectory = await getStagingDirectory();

    final stagingRoot = await stagingDirectory.resolveSymbolicLinks();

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

    final resolvedSource = await source.resolveSymbolicLinks();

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

    final directoryType = await FileSystemEntity.type(
      itemDirectory.path,
      followLinks: false,
    );

    if (directoryType != FileSystemEntityType.directory) {
      throw const ImportPreparationException(
        'Invalid import item directory.',
      );
    }

    final itemDirectoryName = OperationPathUtils.basename(
      itemDirectory.path,
    );

    if (!RegExp(r'^item_[0-9]+$').hasMatch(itemDirectoryName)) {
      throw const ImportPreparationException(
        'Invalid prepared item directory name.',
      );
    }

    final expectedPath = OperationPathUtils.join(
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

    final resolvedWorkspace = await workspace.resolveSymbolicLinks();

    final expectedResolvedDirectory = OperationPathUtils.join(
      resolvedWorkspace,
      itemDirectoryName,
    );

    final resolvedItemDirectory = await itemDirectory.resolveSymbolicLinks();

    if (!OperationPathUtils.samePath(
      resolvedItemDirectory,
      expectedResolvedDirectory,
    )) {
      throw const ImportPreparationException(
        'Prepared item directory was redirected.',
      );
    }

    final expectedResolvedSource = OperationPathUtils.join(
      resolvedItemDirectory,
      item.name,
    );

    if (!OperationPathUtils.samePath(
      resolvedSource,
      expectedResolvedSource,
    )) {
      throw const ImportPreparationException(
        'Prepared source was redirected.',
      );
    }

    final actualSize = await source.length();

    if (item.sizeBytes != null && actualSize != item.sizeBytes) {
      throw ImportPreparationException(
        'Prepared file size changed: '
        '${item.name}',
      );
    }
  }

  static Future<void> validateImportDestination(
    String destinationPath,
  ) async {
    final expected = await getImportDirectory();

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

    if (type != FileSystemEntityType.directory) {
      throw const ImportPreparationException(
        'Import destination is unavailable.',
      );
    }

    final expectedResolved = await expected.resolveSymbolicLinks();

    final actualResolved = await directory.resolveSymbolicLinks();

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
    final stagingDirectory = await getStagingDirectory();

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

    if (!name.startsWith(_workspacePrefix) ||
        name.length <= _workspacePrefix.length) {
      throw const ImportPreparationException(
        'Invalid import workspace name.',
      );
    }

    final type = await FileSystemEntity.type(
      workspace.path,
      followLinks: false,
    );

    if (type != FileSystemEntityType.directory) {
      throw const ImportPreparationException(
        'Import workspace is unavailable.',
      );
    }

    final resolvedRoot = await stagingDirectory.resolveSymbolicLinks();

    final resolvedWorkspace = await workspace.resolveSymbolicLinks();

    final expectedWorkspace = OperationPathUtils.join(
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

  // --------------------------------------------------
  // Selective prepared-source cleanup.
  //
  // The caller must serialize cleanup with operation
  // execution, queue changes, retries and history
  // changes.
  //
  // Do not call this method for unsubmitted batches.
  // --------------------------------------------------

  static Future<ImportCleanupResult> cleanupPreparedItems({
    required Iterable<OperationItem> candidates,
    required ImportProtectedPathsProvider protectedPathsProvider,
  }) async {
    if (_cleanupRunning) {
      throw const ImportPreparationException(
        'Import cleanup is already running.',
      );
    }

    _cleanupRunning = true;

    var removedFiles = 0;
    var missingFiles = 0;
    var protectedFiles = 0;
    var removedDirectories = 0;
    var releasedBytes = 0;

    final failures = <ImportCleanupFailure>[];

    try {
      await _ensureCleanupJournalAvailable();

      final items = List<OperationItem>.of(candidates);

      final seen = <String>{};

      for (final item in items) {
        try {
          final normalized = OperationPathUtils.normalize(
            item.source,
          );

          if (!seen.add(normalized)) {
            continue;
          }

          await _ensureCleanupJournalAvailable();

          final source = File(item.source);

          final itemDirectory = source.parent;

          final workspace = itemDirectory.parent;

          await _validateCleanupCandidate(item);

          if (_isCleanupProtected(
            source.path,
            protectedPathsProvider,
          )) {
            protectedFiles++;
            continue;
          }

          final type = await FileSystemEntity.type(
            source.path,
            followLinks: false,
          );

          if (type == FileSystemEntityType.notFound) {
            missingFiles++;
          } else {
            if (type != FileSystemEntityType.file) {
              throw const ImportPreparationException(
                'Cleanup candidate is not '
                'a regular file.',
              );
            }

            await validatePreparedItem(item);

            final initialStat = await source.stat();

            if (initialStat.type != FileSystemEntityType.file) {
              throw const ImportPreparationException(
                'Prepared source changed '
                'during cleanup.',
              );
            }

            await _validateCleanupCandidate(item);

            await validatePreparedItem(item);

            final finalStat = await source.stat();

            if (initialStat.type != finalStat.type ||
                initialStat.size != finalStat.size ||
                initialStat.modified != finalStat.modified ||
                initialStat.changed != finalStat.changed) {
              throw const ImportPreparationException(
                'Prepared source changed '
                'during cleanup.',
              );
            }

            await _ensureCleanupJournalAvailable();

            // Recheck protection immediately
            // before requesting deletion.
            if (_isCleanupProtected(
              source.path,
              protectedPathsProvider,
            )) {
              protectedFiles++;
              continue;
            }

            await source.delete();

            removedFiles++;

            releasedBytes += finalStat.size;
          }

          // Remove directories only when empty.
          // Never recursively delete a submitted
          // import workspace.
          final removedItemDirectory = await _removeEmptyCleanupDirectory(
            directory: itemDirectory,
            workspace: workspace,
            isWorkspace: false,
            protectedPathsProvider: protectedPathsProvider,
          );

          if (removedItemDirectory) {
            removedDirectories++;
          }

          final removedWorkspace = await _removeEmptyCleanupDirectory(
            directory: workspace,
            workspace: workspace,
            isWorkspace: true,
            protectedPathsProvider: protectedPathsProvider,
          );

          if (removedWorkspace) {
            removedDirectories++;
          }
        } catch (error) {
          failures.add(
            ImportCleanupFailure(
              path: item.source,
              message: error.toString(),
            ),
          );

          // Stop when persistent recovery
          // information cannot be trusted.
          if (!_journal.isInitialized || _journal.isWriteBlocked) {
            break;
          }
        }
      }

      return ImportCleanupResult(
        removedFiles: removedFiles,
        missingFiles: missingFiles,
        protectedFiles: protectedFiles,
        removedDirectories: removedDirectories,
        releasedBytes: releasedBytes,
        failures: failures,
      );
    } finally {
      _cleanupRunning = false;
    }
  }

  static Future<void> _ensureCleanupJournalAvailable() async {
    await _journal.initialize();

    if (!_journal.isInitialized || _journal.isWriteBlocked) {
      throw const ImportPreparationException(
        'Import cleanup is unavailable because '
        'the recovery journal cannot be trusted.',
      );
    }
  }

  static bool _isCleanupProtected(
    String path,
    ImportProtectedPathsProvider protectedPathsProvider,
  ) {
    if (!_journal.isInitialized || _journal.isWriteBlocked) {
      throw const ImportPreparationException(
        'Recovery journal became unavailable '
        'during import cleanup.',
      );
    }

    final protectedPaths = <String>[
      ...protectedPathsProvider(),
    ];

    for (final record in _journal.pendingRecords) {
      if (record.backend == OperationBackend.androidSaf) {
        continue;
      }

      final recordPaths = <String?>[
        record.sourcePath,
        record.destinationPath,
        record.stagingPath,
        record.workspacePath,
        record.backupPath,
        record.sourceQuarantinePath,
        record.sourceWorkspacePath,
      ];

      for (final recordPath in recordPaths) {
        if (recordPath != null && recordPath.trim().isNotEmpty) {
          protectedPaths.add(recordPath);
        }
      }
    }

    for (final protectedPath in protectedPaths) {
      if (protectedPath.trim().isEmpty) {
        throw const ImportPreparationException(
          'Invalid protected path supplied '
          'during import cleanup.',
        );
      }

      if (OperationPathUtils.pathsOverlap(
        path,
        protectedPath,
      )) {
        return true;
      }
    }

    return false;
  }

  static Future<void> _validateCleanupCandidate(
    OperationItem item,
  ) async {
    if (item.isDirectory) {
      throw const ImportPreparationException(
        'Only prepared files can be cleaned.',
      );
    }

    OperationPathUtils.validateName(item.name);

    final stagingDirectory = await getStagingDirectory();

    final source = File(item.source);

    final itemDirectory = source.parent;

    final workspace = itemDirectory.parent;

    final workspaceName = OperationPathUtils.basename(
      workspace.path,
    );

    final itemDirectoryName = OperationPathUtils.basename(
      itemDirectory.path,
    );

    if (!OperationPathUtils.samePath(
      workspace.parent.path,
      stagingDirectory.path,
    )) {
      throw const ImportPreparationException(
        'Cleanup candidate is outside '
        'the import staging area.',
      );
    }

    if (!workspaceName.startsWith(_workspacePrefix) ||
        workspaceName.length <= _workspacePrefix.length) {
      throw const ImportPreparationException(
        'Invalid cleanup workspace name.',
      );
    }

    if (!RegExp(r'^item_[0-9]+$').hasMatch(itemDirectoryName)) {
      throw const ImportPreparationException(
        'Invalid cleanup item directory.',
      );
    }

    final expectedSource = OperationPathUtils.join(
      itemDirectory.path,
      item.name,
    );

    if (!OperationPathUtils.samePath(
      source.path,
      expectedSource,
    )) {
      throw const ImportPreparationException(
        'Cleanup source name does not match.',
      );
    }

    final normalizedSource = source.path.replaceAll('\\', '/');

    final segments = normalizedSource.split('/');

    if (segments.any(
      (segment) => segment == '.' || segment == '..',
    )) {
      throw const ImportPreparationException(
        'Relative path segments are not '
        'allowed during cleanup.',
      );
    }

    final resolvedRoot = await stagingDirectory.resolveSymbolicLinks();

    // Fail closed if the staging root or
    // its ancestors have been redirected.
    if (!OperationPathUtils.samePath(
      resolvedRoot,
      stagingDirectory.path,
    )) {
      throw const ImportPreparationException(
        'Import staging root was redirected.',
      );
    }

    final importDirectory = await getImportDirectory();

    final resolvedImportDirectory =
        await importDirectory.resolveSymbolicLinks();

    if (OperationPathUtils.pathsOverlap(
      resolvedRoot,
      resolvedImportDirectory,
    )) {
      throw const ImportPreparationException(
        'Import staging and destination '
        'directories overlap.',
      );
    }

    final workspaceType = await FileSystemEntity.type(
      workspace.path,
      followLinks: false,
    );

    if (workspaceType == FileSystemEntityType.notFound) {
      return;
    }

    await _validateWorkspace(workspace.path);

    final itemDirectoryType = await FileSystemEntity.type(
      itemDirectory.path,
      followLinks: false,
    );

    if (itemDirectoryType == FileSystemEntityType.notFound) {
      return;
    }

    if (itemDirectoryType != FileSystemEntityType.directory) {
      throw const ImportPreparationException(
        'Unsafe cleanup item directory.',
      );
    }

    final resolvedItemDirectory = await itemDirectory.resolveSymbolicLinks();

    if (!OperationPathUtils.samePath(
      resolvedItemDirectory,
      itemDirectory.path,
    )) {
      throw const ImportPreparationException(
        'Cleanup item directory was redirected.',
      );
    }

    final sourceType = await FileSystemEntity.type(
      source.path,
      followLinks: false,
    );

    if (sourceType == FileSystemEntityType.notFound) {
      return;
    }

    if (sourceType != FileSystemEntityType.file) {
      throw const ImportPreparationException(
        'Unsafe cleanup source type.',
      );
    }

    final resolvedSource = await source.resolveSymbolicLinks();

    if (!OperationPathUtils.samePath(
      resolvedSource,
      source.path,
    )) {
      throw const ImportPreparationException(
        'Cleanup source was redirected.',
      );
    }

    if (!OperationPathUtils.isInside(
      resolvedSource,
      resolvedRoot,
    )) {
      throw const ImportPreparationException(
        'Cleanup source is outside staging.',
      );
    }
  }

  static Future<bool> _removeEmptyCleanupDirectory({
    required Directory directory,
    required Directory workspace,
    required bool isWorkspace,
    required ImportProtectedPathsProvider protectedPathsProvider,
  }) async {
    await _ensureCleanupJournalAvailable();

    final stagingDirectory = await getStagingDirectory();

    final resolvedRoot = await stagingDirectory.resolveSymbolicLinks();

    if (!OperationPathUtils.samePath(
      resolvedRoot,
      stagingDirectory.path,
    )) {
      throw const ImportPreparationException(
        'Import staging root was redirected.',
      );
    }

    if (_isCleanupProtected(
      directory.path,
      protectedPathsProvider,
    )) {
      return false;
    }

    final type = await FileSystemEntity.type(
      directory.path,
      followLinks: false,
    );

    if (type == FileSystemEntityType.notFound) {
      return false;
    }

    if (type != FileSystemEntityType.directory) {
      throw const ImportPreparationException(
        'Unexpected cleanup directory type.',
      );
    }

    await _validateWorkspace(workspace.path);

    if (isWorkspace) {
      if (!OperationPathUtils.samePath(
        directory.path,
        workspace.path,
      )) {
        throw const ImportPreparationException(
          'Invalid cleanup workspace.',
        );
      }
    } else {
      if (!OperationPathUtils.samePath(
        directory.parent.path,
        workspace.path,
      )) {
        throw const ImportPreparationException(
          'Invalid cleanup directory location.',
        );
      }

      final name = OperationPathUtils.basename(
        directory.path,
      );

      if (!RegExp(r'^item_[0-9]+$').hasMatch(name)) {
        throw const ImportPreparationException(
          'Invalid cleanup directory name.',
        );
      }
    }

    final resolved = await directory.resolveSymbolicLinks();

    if (!OperationPathUtils.samePath(
      resolved,
      directory.path,
    )) {
      throw const ImportPreparationException(
        'Cleanup directory was redirected.',
      );
    }

    if (!OperationPathUtils.isInside(
      resolved,
      resolvedRoot,
    )) {
      throw const ImportPreparationException(
        'Cleanup directory is outside staging.',
      );
    }

    // Corrected: Stream.isEmpty is the supported
    // Dart API for checking whether a directory
    // listing contains any entries.
    final hasEntries = !(await directory.list(followLinks: false).isEmpty);

    if (hasEntries) {
      return false;
    }

    await _ensureCleanupJournalAvailable();

    if (_isCleanupProtected(
      directory.path,
      protectedPathsProvider,
    )) {
      return false;
    }

    // Non-recursive deletion fails if another
    // file has appeared inside the directory.
    await directory.delete(
      recursive: false,
    );

    return true;
  }

  // --------------------------------------------------
  // Unsubmitted batch cleanup.
  //
  // Only use for a batch that has never been accepted
  // by Operation Manager.
  // --------------------------------------------------

  static Future<void> discardPreparedBatch(
    String workspacePath,
  ) async {
    final workspace = await _validateWorkspace(
      workspacePath,
    );

    await _validateCleanupTree(workspace);

    await _deleteWorkspaceTree(workspace);
  }

  static Future<void> _validateCleanupTree(
    Directory directory,
  ) async {
    await for (final entity in directory.list(
      followLinks: false,
    )) {
      final type = await FileSystemEntity.type(
        entity.path,
        followLinks: false,
      );

      if (type == FileSystemEntityType.directory) {
        await _validateCleanupTree(
          Directory(entity.path),
        );
      } else if (type != FileSystemEntityType.file) {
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
    final directoryType = await FileSystemEntity.type(
      directory.path,
      followLinks: false,
    );

    if (directoryType != FileSystemEntityType.directory) {
      throw const ImportPreparationException(
        'Import workspace changed during cleanup.',
      );
    }

    await for (final entity in directory.list(
      followLinks: false,
    )) {
      final type = await FileSystemEntity.type(
        entity.path,
        followLinks: false,
      );

      if (type == FileSystemEntityType.directory) {
        await _deleteWorkspaceTree(
          Directory(entity.path),
        );
      } else if (type == FileSystemEntityType.file) {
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

  // --------------------------------------------------
  // Legacy compatibility method.
  //
  // Retained until all remaining references have
  // been reviewed.
  // --------------------------------------------------

  static Future<List<File>> importFiles(
    List<PlatformFile> selectedFiles,
  ) async {
    if (selectedFiles.isEmpty) {
      return [];
    }

    final destination = await getImportDirectory();

    final importedFiles = <File>[];

    for (final selectedFile in selectedFiles) {
      OperationPathUtils.validateName(
        selectedFile.name,
      );

      final target = await _createUniqueTarget(
        destination,
        selectedFile.name,
      );

      var targetCreated = false;

      try {
        final sourcePath = selectedFile.path;

        Stream<List<int>>? stream;

        if (sourcePath != null && sourcePath.isNotEmpty) {
          final sourceType = await FileSystemEntity.type(
            sourcePath,
            followLinks: false,
          );

          if (sourceType == FileSystemEntityType.file) {
            stream = File(sourcePath).openRead();
          }
        }

        stream ??= selectedFile.readStream;

        final bytes = selectedFile.bytes;

        if (stream == null && bytes != null) {
          stream = Stream<List<int>>.value(bytes);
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

        if (await target.length() != writtenBytes) {
          throw const ImportPreparationException(
            'Imported file size verification failed.',
          );
        }

        if (selectedFile.size >= 0 && selectedFile.size != writtenBytes) {
          throw const ImportPreparationException(
            'Imported file size does not match '
            'the selected file.',
          );
        }

        importedFiles.add(target);
      } catch (error) {
        if (targetCreated) {
          try {
            final type = await FileSystemEntity.type(
              target.path,
              followLinks: false,
            );

            if (type == FileSystemEntityType.file) {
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

    final extensionIndex = originalName.lastIndexOf('.');

    final hasExtension =
        extensionIndex > 0 && extensionIndex < originalName.length - 1;

    final baseName = hasExtension
        ? originalName.substring(
            0,
            extensionIndex,
          )
        : originalName;

    final extension =
        hasExtension ? originalName.substring(extensionIndex) : '';

    for (var counter = 0; counter <= 10000; counter++) {
      final targetName =
          counter == 0 ? originalName : '$baseName ($counter)$extension';

      final target = File(
        OperationPathUtils.join(
          destination.path,
          targetName,
        ),
      );

      final type = await FileSystemEntity.type(
        target.path,
        followLinks: false,
      );

      if (type == FileSystemEntityType.notFound) {
        return target;
      }
    }

    throw ImportPreparationException(
      'Could not find an available name for '
      '$originalName.',
    );
  }
}
