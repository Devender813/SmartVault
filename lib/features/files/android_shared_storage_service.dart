
import 'dart:io';

class AndroidStorageEntry {
  final String path;
  final String name;
  final bool isDirectory;
  final int size;
  final DateTime modified;

  const AndroidStorageEntry({
    required this.path,
    required this.name,
    required this.isDirectory,
    required this.size,
    required this.modified,
  });
}

class AndroidSharedStorageService {
  AndroidSharedStorageService._();

  static const String storageRoot = '/storage/emulated/0';

  static Directory get rootDirectory => Directory(storageRoot);

  static String _normalize(String path) {
    var normalized = path.replaceAll('\\', '/');

    while (normalized.length > 1 && normalized.endsWith('/')) {
      normalized = normalized.substring(0, normalized.length - 1);
    }

    return normalized;
  }

  static bool _isInsideStorage(String path) {
    final normalized = _normalize(path);
    final root = _normalize(storageRoot);

    return normalized == root || normalized.startsWith('$root/');
  }

  static void _ensureAllowedPath(String path) {
    final normalized = _normalize(path);

    if (path.trim().isEmpty ||
        path.contains('\u0000') ||
        !_isInsideStorage(normalized)) {
      throw FileSystemException(
        'Access outside shared internal storage is not allowed.',
        path,
      );
    }

    if (normalized != _normalize(storageRoot)) {
      final relative = normalized.substring(
        _normalize(storageRoot).length + 1,
      );

      for (final segment in relative.split('/')) {
        if (segment.isEmpty ||
            segment == '.' ||
            segment == '..') {
          throw FileSystemException(
            'Invalid storage path.',
            path,
          );
        }
      }
    }
  }

  static Future<FileSystemEntityType> _entityType(String path) {
    return FileSystemEntity.type(
      path,
      followLinks: false,
    );
  }

  /// Resolves the actual device storage root.
  ///
  /// Android may expose shared storage through a path that resolves
  /// to a different canonical mount location.
  static Future<String> _canonicalStorageRoot() async {
    try {
      final root = _normalize(storageRoot);
      final directory = Directory(root);

      if (!await directory.exists()) {
        throw FileSystemException(
          'Shared storage is unavailable.',
          root,
        );
      }

      return _normalize(
        await directory.resolveSymbolicLinks(),
      );
    } on FileSystemException {
      rethrow;
    } catch (error) {
      throw FileSystemException(
        'Could not resolve shared storage.',
        storageRoot,
        error,
      );
    }
  }

  static bool _isInsideCanonicalRoot(
    String path,
    String canonicalRoot,
  ) {
    final normalizedPath = _normalize(path);
    final normalizedRoot = _normalize(canonicalRoot);

    return normalizedPath == normalizedRoot ||
        normalizedPath.startsWith('$normalizedRoot/');
  }

  /// Validates an existing file or directory.
  ///
  /// Returns the normalized user-visible path, not the canonical
  /// mount path, so the rest of the app uses consistent paths.
  static Future<String> _resolveSafePath(
    String path, {
    bool allowDirectory = true,
    bool allowFile = true,
  }) async {
    _ensureAllowedPath(path);

    final normalized = _normalize(path);
    final root = _normalize(storageRoot);
    final canonicalRoot = await _canonicalStorageRoot();

    final relative = normalized == root
        ? ''
        : normalized.substring(root.length + 1);

    final segments = relative.isEmpty
        ? <String>[]
        : relative.split('/');

    var current = root;

    for (var i = 0; i < segments.length; i++) {
      current = _join(current, segments[i]);

      final type = await _entityType(current);

      if (type == FileSystemEntityType.link) {
        throw FileSystemException(
          'Symbolic links are not supported.',
          current,
        );
      }

      if (type == FileSystemEntityType.notFound) {
        throw FileSystemException(
          'Item not found.',
          current,
        );
      }

      final isLast = i == segments.length - 1;

      if (!isLast && type != FileSystemEntityType.directory) {
        throw FileSystemException(
          'A parent folder is invalid.',
          current,
        );
      }

      if (isLast &&
          type == FileSystemEntityType.directory &&
          !allowDirectory) {
        throw FileSystemException(
          'A file is required.',
          current,
        );
      }

      if (isLast &&
          type == FileSystemEntityType.file &&
          !allowFile) {
        throw FileSystemException(
          'A folder is required.',
          current,
        );
      }

      if (type != FileSystemEntityType.directory &&
          type != FileSystemEntityType.file) {
        throw FileSystemException(
          'Unsupported file system item.',
          current,
        );
      }
    }

    final canonicalPath = _normalize(
      await FileSystemEntity.resolveSymbolicLinks(normalized),
    );

    if (!_isInsideCanonicalRoot(
      canonicalPath,
      canonicalRoot,
    )) {
      throw FileSystemException(
        'Resolved path is outside shared storage.',
        path,
      );
    }

    return normalized;
  }

  static Future<String> _resolveDestinationFolder(
    String path,
  ) async {
    return _resolveSafePath(
      path,
      allowDirectory: true,
      allowFile: false,
    );
  }

  static Future<bool> isStorageAccessible() async {
    try {
      await _resolveSafePath(storageRoot);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Lists the direct contents of a folder.
  static Future<List<AndroidStorageEntry>> listFolder(
    String path,
  ) async {
    final safePath = await _resolveDestinationFolder(path);
    final entries = <AndroidStorageEntry>[];

    await for (final entity in Directory(safePath).list(
      recursive: false,
      followLinks: false,
    )) {
      try {
        final safeEntryPath = await _resolveSafePath(entity.path);
        final type = await _entityType(safeEntryPath);

        if (type != FileSystemEntityType.directory &&
            type != FileSystemEntityType.file) {
          continue;
        }

        final stat = await FileStat.stat(safeEntryPath);
        final isDirectory = type == FileSystemEntityType.directory;

        final name = safeEntryPath.split('/').last;

        entries.add(
          AndroidStorageEntry(
            path: safeEntryPath,
            name: name,
            isDirectory: isDirectory,
            size: isDirectory ? 0 : stat.size,
            modified: stat.modified,
          ),
        );
      } on FileSystemException {
        // Skip inaccessible or unsafe entries.
      }
    }

    entries.sort((a, b) {
      if (a.isDirectory != b.isDirectory) {
        return a.isDirectory ? -1 : 1;
      }

      return a.name.toLowerCase().compareTo(
            b.name.toLowerCase(),
          );
    });

    return entries;
  }

  /// Creates a folder inside an existing destination folder.
  static Future<Directory> createFolder({
    required String parentPath,
    required String folderName,
  }) async {
    final parent = await _resolveDestinationFolder(parentPath);
    final name = _validateName(folderName);
    final destination = _join(parent, name);

    if (await _entityType(destination) !=
        FileSystemEntityType.notFound) {
      throw FileSystemException(
        'An item with this name already exists.',
        destination,
      );
    }

    final folder = await Directory(destination).create();
    await _resolveSafePath(folder.path, allowFile: false);

    return folder;
  }

  /// Renames a file or folder without changing its parent.
  static Future<FileSystemEntity> rename({
    required String path,
    required String newName,
  }) async {
    final source = await _resolveSafePath(path);
    final root = _normalize(storageRoot);

    if (source == root) {
      throw FileSystemException(
        'The storage root cannot be renamed.',
        path,
      );
    }

    final name = _validateName(newName);
    final parent = await _resolveDestinationFolder(
      Directory(source).parent.path,
    );

    final destination = _join(parent, name);

    if (await _entityType(destination) !=
        FileSystemEntityType.notFound) {
      throw FileSystemException(
        'An item with this name already exists.',
        destination,
      );
    }

    final type = await _entityType(source);

    if (type == FileSystemEntityType.directory) {
      return Directory(source).rename(destination);
    }

    if (type == FileSystemEntityType.file) {
      return File(source).rename(destination);
    }

    throw FileSystemException(
      'Unsupported item type.',
      source,
    );
  }

  /// Deletes a file or folder.
  static Future<void> delete(String path) async {
    final safePath = await _resolveSafePath(path);

    if (safePath == _normalize(storageRoot)) {
      throw FileSystemException(
        'The storage root cannot be deleted.',
        path,
      );
    }

    final type = await _entityType(safePath);

    if (type == FileSystemEntityType.directory) {
      await Directory(safePath).delete(recursive: true);
    } else if (type == FileSystemEntityType.file) {
      await File(safePath).delete();
    } else {
      throw FileSystemException(
        'Unsupported item type.',
        safePath,
      );
    }
  }

  /// Copies one file into an existing destination folder.
  static Future<File> copyFile({
    required String sourcePath,
    required String destinationFolderPath,
  }) async {
    final source = await _resolveSafePath(
      sourcePath,
      allowDirectory: false,
      allowFile: true,
    );

    final destinationFolder =
        await _resolveDestinationFolder(destinationFolderPath);

    final name = source.split('/').last;
    final destination = _join(destinationFolder, name);

    if (await _entityType(destination) !=
        FileSystemEntityType.notFound) {
      throw FileSystemException(
        'An item with this name already exists.',
        destination,
      );
    }

    try {
      final copied = await File(source).copy(destination);

      await _resolveSafePath(
        copied.path,
        allowDirectory: false,
        allowFile: true,
      );

      return copied;
    } catch (_) {
      await _removePartialFile(destination);
      rethrow;
    }
  }

  /// Copies a folder and its contents.
  static Future<Directory> copyFolder({
    required String sourcePath,
    required String destinationFolderPath,
  }) async {
    final source = await _resolveSafePath(
      sourcePath,
      allowDirectory: true,
      allowFile: false,
    );

    final destinationFolder =
        await _resolveDestinationFolder(destinationFolderPath);

    if (_isSameOrChild(destinationFolder, source)) {
      throw FileSystemException(
        'A folder cannot be copied into itself.',
        destinationFolderPath,
      );
    }

    final name = source.split('/').last;
    final destinationPath = _join(destinationFolder, name);

    if (await _entityType(destinationPath) !=
        FileSystemEntityType.notFound) {
      throw FileSystemException(
        'An item with this name already exists.',
        destinationPath,
      );
    }

    final destination = Directory(destinationPath);

    try {
      await _copyDirectoryContents(
        Directory(source),
        destination,
      );

      return destination;
    } catch (_) {
      await _removePartialDirectory(destinationPath);
      rethrow;
    }
  }

  static Future<void> _copyDirectoryContents(
    Directory source,
    Directory destination,
  ) async {
    final safeSource = await _resolveSafePath(
      source.path,
      allowDirectory: true,
      allowFile: false,
    );

    if (await _entityType(destination.path) ==
        FileSystemEntityType.notFound) {
      await destination.create();
    }

    final safeDestination = await _resolveDestinationFolder(
      destination.path,
    );

    await for (final entity in Directory(safeSource).list(
      recursive: false,
      followLinks: false,
    )) {
      final safeEntity = await _resolveSafePath(entity.path);
      final type = await _entityType(safeEntity);
      final name = safeEntity.split('/').last;
      final target = _join(safeDestination, name);

      if (await _entityType(target) !=
          FileSystemEntityType.notFound) {
        throw FileSystemException(
          'An item with this name already exists.',
          target,
        );
      }

      if (type == FileSystemEntityType.directory) {
        await _copyDirectoryContents(
          Directory(safeEntity),
          Directory(target),
        );
      } else if (type == FileSystemEntityType.file) {
        try {
          final copied = await File(safeEntity).copy(target);

          await _resolveSafePath(
            copied.path,
            allowDirectory: false,
            allowFile: true,
          );
        } catch (_) {
          await _removePartialFile(target);
          rethrow;
        }
      } else {
        throw FileSystemException(
          'Unsupported item type.',
          safeEntity,
        );
      }
    }
  }

  /// Moves a file or folder into another folder.
  static Future<void> move({
    required String sourcePath,
    required String destinationFolderPath,
  }) async {
    final source = await _resolveSafePath(sourcePath);

    if (source == _normalize(storageRoot)) {
      throw FileSystemException(
        'The storage root cannot be moved.',
        sourcePath,
      );
    }

    final destinationFolder =
        await _resolveDestinationFolder(destinationFolderPath);

    if (_isSameOrChild(destinationFolder, source)) {
      throw FileSystemException(
        'An item cannot be moved into itself.',
        destinationFolderPath,
      );
    }

    final name = source.split('/').last;
    final target = _join(destinationFolder, name);

    if (await _entityType(target) !=
        FileSystemEntityType.notFound) {
      throw FileSystemException(
        'An item with this name already exists.',
        target,
      );
    }

    final type = await _entityType(source);

    try {
      if (type == FileSystemEntityType.directory) {
        await Directory(source).rename(target);
      } else if (type == FileSystemEntityType.file) {
        await File(source).rename(target);
      } else {
        throw FileSystemException(
          'Unsupported item type.',
          source,
        );
      }

      return;
    } on FileSystemException {
      // A rename can fail across filesystem boundaries.
      // Fall back to copy followed by source deletion.
    }

    if (type == FileSystemEntityType.directory) {
      await copyFolder(
        sourcePath: source,
        destinationFolderPath: destinationFolder,
      );

      try {
        await Directory(source).delete(recursive: true);
      } on FileSystemException catch (error) {
        // Keep the copied destination to avoid losing data.
        throw FileSystemException(
          'The folder was copied, but the original could not be removed. '
          'Both copies may now exist.',
          source,
          error,
        );
      }
    } else if (type == FileSystemEntityType.file) {
      await copyFile(
        sourcePath: source,
        destinationFolderPath: destinationFolder,
      );

      try {
        await File(source).delete();
      } on FileSystemException catch (error) {
        // Keep the copied destination to avoid losing data.
        throw FileSystemException(
          'The file was copied, but the original could not be removed. '
          'Both copies may now exist.',
          source,
          error,
        );
      }
    }
  }

  static bool _isSameOrChild(
    String candidate,
    String parent,
  ) {
    final normalizedCandidate = _normalize(candidate);
    final normalizedParent = _normalize(parent);

    return normalizedCandidate == normalizedParent ||
        normalizedCandidate.startsWith('$normalizedParent/');
  }

  static Future<void> _removePartialFile(String path) async {
    try {
      if (await _entityType(path) == FileSystemEntityType.file) {
        await File(path).delete();
      }
    } catch (_) {
      // Preserve the original operation error.
    }
  }

  static Future<void> _removePartialDirectory(String path) async {
    try {
      if (await _entityType(path) ==
          FileSystemEntityType.directory) {
        await Directory(path).delete(recursive: true);
      }
    } catch (_) {
      // Preserve the original operation error.
    }
  }

  static String _validateName(String name) {
    final value = name.trim();

    if (value.isEmpty ||
        value == '.' ||
        value == '..' ||
        value.contains('/') ||
        value.contains('\\') ||
        value.contains('\u0000')) {
      throw ArgumentError('Please enter a valid name.');
    }

    return value;
  }

  static String _join(String parent, String child) {
    if (parent.endsWith('/')) {
      return '$parent$child';
    }

    return '$parent/$child';
  }
}
