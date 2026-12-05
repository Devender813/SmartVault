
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
    final normalized = path.replaceAll('\\', '/');

    if (normalized.length > 1 && normalized.endsWith('/')) {
      return normalized.substring(0, normalized.length - 1);
    }

    return normalized;
  }

  static bool _isInsideStorage(String path) {
    final normalized = _normalize(path);
    final root = _normalize(storageRoot);

    return normalized == root ||
        normalized.startsWith('$root/');
  }

  static void _ensureAllowedPath(String path) {
    if (!_isInsideStorage(path)) {
      throw FileSystemException(
        'Access outside shared internal storage is not allowed.',
        path,
      );
    }
  }

  static Future<FileSystemEntityType> _entityType(
    String path,
  ) {
    return FileSystemEntity.type(
      path,
      followLinks: false,
    );
  }

  static Future<void> _ensureRealEntity(
    String path, {
    bool allowDirectory = true,
    bool allowFile = true,
  }) async {
    _ensureAllowedPath(path);

    final type = await _entityType(path);

    if (type == FileSystemEntityType.link) {
      throw FileSystemException(
        'Symbolic links are not supported.',
        path,
      );
    }

    if (type == FileSystemEntityType.notFound) {
      throw FileSystemException('Item not found.', path);
    }

    if (type == FileSystemEntityType.directory && !allowDirectory) {
      throw FileSystemException('A file is required.', path);
    }

    if (type == FileSystemEntityType.file && !allowFile) {
      throw FileSystemException('A folder is required.', path);
    }

    if (type != FileSystemEntityType.directory &&
        type != FileSystemEntityType.file) {
      throw FileSystemException(
        'Unsupported file system item.',
        path,
      );
    }
  }

  static Future<void> _ensureDestinationFolder(
    String path,
  ) async {
    _ensureAllowedPath(path);

    final type = await _entityType(path);

    if (type != FileSystemEntityType.directory) {
      throw FileSystemException(
        'Destination folder does not exist or cannot be accessed.',
        path,
      );
    }
  }

  static Future<bool> isStorageAccessible() async {
    try {
      return await rootDirectory.exists();
    } on FileSystemException {
      return false;
    }
  }

  static Future<List<AndroidStorageEntry>> listFolder(
    String path,
  ) async {
    await _ensureRealEntity(
      path,
      allowDirectory: true,
      allowFile: false,
    );

    final directory = Directory(path);
    final entries = <AndroidStorageEntry>[];

    await for (final entity in directory.list(
      recursive: false,
      followLinks: false,
    )) {
      try {
        final type = await _entityType(entity.path);

        if (type == FileSystemEntityType.notFound ||
            type == FileSystemEntityType.link) {
          continue;
        }

        if (type != FileSystemEntityType.directory &&
            type != FileSystemEntityType.file) {
          continue;
        }

        final stat = await entity.stat();
        final isDirectory = type == FileSystemEntityType.directory;

        final segments = entity.path
            .replaceAll('\\', '/')
            .split('/');

        entries.add(
          AndroidStorageEntry(
            path: entity.path,
            name: Uri.decodeComponent(segments.last),
            isDirectory: isDirectory,
            size: isDirectory ? 0 : stat.size,
            modified: stat.modified,
          ),
        );
      } on FileSystemException {
        // Skip entries that cannot be accessed.
      } on FormatException {
        // Skip entries with invalid encoded names.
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

  static Future<Directory> createFolder({
    required String parentPath,
    required String folderName,
  }) async {
    await _ensureDestinationFolder(parentPath);

    final name = _validateName(folderName);
    final folder = Directory(_join(parentPath, name));

    if (await _entityType(folder.path) !=
        FileSystemEntityType.notFound) {
      throw FileSystemException(
        'An item with this name already exists.',
        folder.path,
      );
    }

    return folder.create();
  }

  static Future<FileSystemEntity> rename({
    required String path,
    required String newName,
  }) async {
    await _ensureRealEntity(path);

    if (_normalize(path) == _normalize(storageRoot)) {
      throw FileSystemException(
        'The storage root cannot be renamed.',
        path,
      );
    }

    final name = _validateName(newName);
    final destination = _join(
      Directory(path).parent.path,
      name,
    );

    _ensureAllowedPath(destination);

    if (await _entityType(destination) !=
        FileSystemEntityType.notFound) {
      throw FileSystemException(
        'An item with this name already exists.',
        destination,
      );
    }

    final type = await _entityType(path);

    if (type == FileSystemEntityType.directory) {
      return Directory(path).rename(destination);
    }

    return File(path).rename(destination);
  }

  static Future<void> delete(String path) async {
    if (_normalize(path) == _normalize(storageRoot)) {
      throw FileSystemException(
        'The storage root cannot be deleted.',
        path,
      );
    }

    await _ensureRealEntity(path);

    final type = await _entityType(path);

    if (type == FileSystemEntityType.directory) {
      await Directory(path).delete(recursive: true);
    } else {
      await File(path).delete();
    }
  }

  static Future<File> copyFile({
    required String sourcePath,
    required String destinationFolderPath,
  }) async {
    await _ensureRealEntity(
      sourcePath,
      allowDirectory: false,
      allowFile: true,
    );

    await _ensureDestinationFolder(destinationFolderPath);

    final source = File(sourcePath);
    final name = sourcePath.replaceAll('\\', '/').split('/').last;

    final destinationPath = _join(
      destinationFolderPath,
      name,
    );

    if (await _entityType(destinationPath) !=
        FileSystemEntityType.notFound) {
      throw FileSystemException(
        'An item with this name already exists.',
        destinationPath,
      );
    }

    try {
      return await source.copy(destinationPath);
    } catch (_) {
      // Remove a partial destination without touching the source.
      try {
        if (await _entityType(destinationPath) ==
            FileSystemEntityType.file) {
          await File(destinationPath).delete();
        }
      } catch (_) {
        // Preserve the original copy error.
      }

      rethrow;
    }
  }

  static Future<Directory> copyFolder({
    required String sourcePath,
    required String destinationFolderPath,
  }) async {
    await _ensureRealEntity(
      sourcePath,
      allowDirectory: true,
      allowFile: false,
    );

    await _ensureDestinationFolder(destinationFolderPath);

    final sourceNormalized = _normalize(sourcePath);
    final destinationNormalized =
        _normalize(destinationFolderPath);

    if (destinationNormalized == sourceNormalized ||
        destinationNormalized.startsWith('$sourceNormalized/')) {
      throw FileSystemException(
        'A folder cannot be copied into itself.',
        destinationFolderPath,
      );
    }

    final folderName =
        sourcePath.replaceAll('\\', '/').split('/').last;

    final destination = Directory(
      _join(destinationFolderPath, folderName),
    );

    if (await _entityType(destination.path) !=
        FileSystemEntityType.notFound) {
      throw FileSystemException(
        'An item with this name already exists.',
        destination.path,
      );
    }

    try {
      await _copyDirectoryContents(
        Directory(sourcePath),
        destination,
      );

      return destination;
    } catch (_) {
      // Remove incomplete destination; source remains untouched.
      try {
        if (await _entityType(destination.path) ==
            FileSystemEntityType.directory) {
          await destination.delete(recursive: true);
        }
      } catch (_) {
        // Preserve the original copy error.
      }

      rethrow;
    }
  }

  static Future<void> _copyDirectoryContents(
    Directory source,
    Directory destination,
  ) async {
    await destination.create();

    await for (final entity in source.list(
      recursive: false,
      followLinks: false,
    )) {
      final type = await _entityType(entity.path);

      if (type == FileSystemEntityType.link ||
          type == FileSystemEntityType.notFound) {
        continue;
      }

      final name = entity.path
          .replaceAll('\\', '/')
          .split('/')
          .last;

      final targetPath = _join(destination.path, name);

      if (await _entityType(targetPath) !=
          FileSystemEntityType.notFound) {
        throw FileSystemException(
          'An item with this name already exists.',
          targetPath,
        );
      }

      if (type == FileSystemEntityType.directory) {
        await _copyDirectoryContents(
          Directory(entity.path),
          Directory(targetPath),
        );
      } else if (type == FileSystemEntityType.file) {
        try {
          await File(entity.path).copy(targetPath);
        } catch (_) {
          try {
            if (await _entityType(targetPath) ==
                FileSystemEntityType.file) {
              await File(targetPath).delete();
            }
          } catch (_) {
            // Preserve the original copy error.
          }

          rethrow;
        }
      }
    }
  }

  static Future<void> move({
    required String sourcePath,
    required String destinationFolderPath,
  }) async {
    if (_normalize(sourcePath) == _normalize(storageRoot)) {
      throw FileSystemException(
        'The storage root cannot be moved.',
        sourcePath,
      );
    }

    await _ensureRealEntity(sourcePath);
    await _ensureDestinationFolder(destinationFolderPath);

    final sourceNormalized = _normalize(sourcePath);
    final destinationNormalized =
        _normalize(destinationFolderPath);

    if (destinationNormalized == sourceNormalized ||
        destinationNormalized.startsWith('$sourceNormalized/')) {
      throw FileSystemException(
        'An item cannot be moved into itself.',
        destinationFolderPath,
      );
    }

    final name = sourcePath.replaceAll('\\', '/').split('/').last;
    final targetPath = _join(destinationFolderPath, name);

    if (await _entityType(targetPath) !=
        FileSystemEntityType.notFound) {
      throw FileSystemException(
        'An item with this name already exists.',
        targetPath,
      );
    }

    final type = await _entityType(sourcePath);

    try {
      if (type == FileSystemEntityType.directory) {
        await Directory(sourcePath).rename(targetPath);
      } else {
        await File(sourcePath).rename(targetPath);
      }
    } on FileSystemException {
      // Cross-location rename fallback.
      // Copy must finish before the original is deleted.
      if (type == FileSystemEntityType.directory) {
        await copyFolder(
          sourcePath: sourcePath,
          destinationFolderPath: destinationFolderPath,
        );

        await Directory(sourcePath).delete(recursive: true);
      } else {
        await copyFile(
          sourcePath: sourcePath,
          destinationFolderPath: destinationFolderPath,
        );

        await File(sourcePath).delete();
      }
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
