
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
    _ensureAllowedPath(path);

    final directory = Directory(path);

    if (!await directory.exists()) {
      throw FileSystemException(
        'This folder does not exist or cannot be accessed.',
        path,
      );
    }

    final entries = <AndroidStorageEntry>[];

    await for (final entity in directory.list(
      recursive: false,
      followLinks: false,
    )) {
      try {
        final stat = await entity.stat();

        if (stat.type == FileSystemEntityType.notFound ||
            stat.type == FileSystemEntityType.link) {
          continue;
        }

        final isDirectory =
            stat.type == FileSystemEntityType.directory;

        entries.add(
          AndroidStorageEntry(
            path: entity.path,
            name: entity.uri.pathSegments.isNotEmpty
                ? Uri.decodeComponent(entity.uri.pathSegments.last)
                : entity.path,
            isDirectory: isDirectory,
            size: isDirectory ? 0 : stat.size,
            modified: stat.modified,
          ),
        );
      } on FileSystemException {
        // Skip entries Android does not allow us to read.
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
    _ensureAllowedPath(parentPath);

    final name = _validateName(folderName);
    final folder = Directory(_join(parentPath, name));

    if (await FileSystemEntity.type(folder.path) !=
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
    _ensureAllowedPath(path);

    final name = _validateName(newName);
    final type = await FileSystemEntity.type(path);

    if (type == FileSystemEntityType.notFound ||
        type == FileSystemEntityType.link) {
      throw FileSystemException('Item not found.', path);
    }

    if (_normalize(path) == _normalize(storageRoot)) {
      throw FileSystemException(
        'The storage root cannot be renamed.',
        path,
      );
    }

    final destination = _join(
      Directory(path).parent.path,
      name,
    );

    if (await FileSystemEntity.type(destination) !=
        FileSystemEntityType.notFound) {
      throw FileSystemException(
        'An item with this name already exists.',
        destination,
      );
    }

    if (type == FileSystemEntityType.directory) {
      return Directory(path).rename(destination);
    }

    return File(path).rename(destination);
  }

  static Future<void> delete(String path) async {
    _ensureAllowedPath(path);

    if (_normalize(path) == _normalize(storageRoot)) {
      throw FileSystemException(
        'The storage root cannot be deleted.',
        path,
      );
    }

    final type = await FileSystemEntity.type(path);

    if (type == FileSystemEntityType.directory) {
      await Directory(path).delete(recursive: true);
    } else if (type == FileSystemEntityType.file) {
      await File(path).delete();
    } else {
      throw FileSystemException('Item not found.', path);
    }
  }

  static Future<File> copyFile({
    required String sourcePath,
    required String destinationFolderPath,
  }) async {
    _ensureAllowedPath(sourcePath);
    _ensureAllowedPath(destinationFolderPath);

    final source = File(sourcePath);

    if (!await source.exists()) {
      throw FileSystemException('Source file not found.', sourcePath);
    }

    final name = source.uri.pathSegments.last;
    final destinationPath = _join(
      destinationFolderPath,
      name,
    );

    if (await FileSystemEntity.type(destinationPath) !=
        FileSystemEntityType.notFound) {
      throw FileSystemException(
        'An item with this name already exists.',
        destinationPath,
      );
    }

    return source.copy(destinationPath);
  }

  static Future<Directory> copyFolder({
    required String sourcePath,
    required String destinationFolderPath,
  }) async {
    _ensureAllowedPath(sourcePath);
    _ensureAllowedPath(destinationFolderPath);

    final source = Directory(sourcePath);

    if (!await source.exists()) {
      throw FileSystemException('Source folder not found.', sourcePath);
    }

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

    final folderName = source.uri.pathSegments.last;
    final destination = Directory(
      _join(destinationFolderPath, folderName),
    );

    if (await FileSystemEntity.type(destination.path) !=
        FileSystemEntityType.notFound) {
      throw FileSystemException(
        'An item with this name already exists.',
        destination.path,
      );
    }

    await _copyDirectoryContents(source, destination);

    return destination;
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
      final type = await FileSystemEntity.type(entity.path);

      if (type == FileSystemEntityType.link ||
          type == FileSystemEntityType.notFound) {
        continue;
      }

      final name = entity.uri.pathSegments.last;
      final targetPath = _join(destination.path, name);

      if (type == FileSystemEntityType.directory) {
        await _copyDirectoryContents(
          Directory(entity.path),
          Directory(targetPath),
        );
      } else if (type == FileSystemEntityType.file) {
        await File(entity.path).copy(targetPath);
      }
    }
  }

  static Future<void> move({
    required String sourcePath,
    required String destinationFolderPath,
  }) async {
    _ensureAllowedPath(sourcePath);
    _ensureAllowedPath(destinationFolderPath);

    if (_normalize(sourcePath) == _normalize(storageRoot)) {
      throw FileSystemException(
        'The storage root cannot be moved.',
        sourcePath,
      );
    }

    final type = await FileSystemEntity.type(sourcePath);

    if (type == FileSystemEntityType.notFound ||
        type == FileSystemEntityType.link) {
      throw FileSystemException('Source item not found.', sourcePath);
    }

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

    if (await FileSystemEntity.type(targetPath) !=
        FileSystemEntityType.notFound) {
      throw FileSystemException(
        'An item with this name already exists.',
        targetPath,
      );
    }

    try {
      if (type == FileSystemEntityType.directory) {
        await Directory(sourcePath).rename(targetPath);
      } else {
        await File(sourcePath).rename(targetPath);
      }
    } on FileSystemException {
      // Rename can fail across storage boundaries.
      // Use copy followed by deletion as a fallback.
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
        value.contains('\\')) {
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
