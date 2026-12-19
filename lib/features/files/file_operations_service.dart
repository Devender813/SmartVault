import 'dart:io';

class FileOperationsService {
  FileOperationsService._();

  static Future<Directory> createFolder(
    Directory parent,
    String name,
  ) async {
    _validateName(name);
    _ensureDirectoryExists(parent);

    final folder = Directory(_join(parent.path, name));

    if (await _itemExists(folder.path)) {
      throw Exception('An item with this name already exists.');
    }

    return folder.create();
  }

  static Future<File> createFile(
    Directory parent,
    String name,
  ) async {
    _validateName(name);
    _ensureDirectoryExists(parent);

    final file = File(_join(parent.path, name));

    if (await _itemExists(file.path)) {
      throw Exception('An item with this name already exists.');
    }

    return file.create(exclusive: true);
  }

  static Future<FileSystemEntity> rename(
    FileSystemEntity entity,
    String newName,
  ) async {
    _validateName(newName);
    _ensureSupportedEntity(entity);

    if (!await entity.exists()) {
      throw Exception('Source item does not exist.');
    }

    final destination = _join(entity.parent.path, newName);

    if (_samePath(entity.path, destination)) {
      return entity;
    }

    if (await _itemExists(destination)) {
      throw Exception('An item with this name already exists.');
    }

    if (entity is File) {
      return entity.rename(destination);
    }

    if (entity is Directory) {
      return entity.rename(destination);
    }

    throw Exception('Unsupported file type.');
  }

  static Future<FileSystemEntity> copyEntity(
    FileSystemEntity source,
    Directory destination,
  ) async {
    _ensureSupportedEntity(source);
    await _ensureEntityExists(source);
    await _ensureDirectoryExists(destination);

    _validateDirectoryDestination(source, destination);

    final name = source.uri.pathSegments.last;
    final targetPath = _join(destination.path, name);

    if (await _itemExists(targetPath)) {
      throw Exception('An item with this name already exists.');
    }

    if (source is File) {
      return source.copy(targetPath);
    }

    if (source is Directory) {
      final target = Directory(targetPath);

      try {
        await _copyDirectory(source, target);
        return target;
      } catch (error) {
        // Remove an incomplete copy, but preserve the original.
        try {
          if (await target.exists()) {
            await target.delete(recursive: true);
          }
        } catch (_) {
          // Keep the original error.
        }

        rethrow;
      }
    }

    throw Exception('Unsupported file type.');
  }

  static Future<FileSystemEntity> moveEntity(
    FileSystemEntity source,
    Directory destination,
  ) async {
    _ensureSupportedEntity(source);
    await _ensureEntityExists(source);
    await _ensureDirectoryExists(destination);

    _validateDirectoryDestination(source, destination);

    final name = source.uri.pathSegments.last;
    final targetPath = _join(destination.path, name);

    if (await _itemExists(targetPath)) {
      throw Exception('An item with this name already exists.');
    }

    try {
      if (source is File) {
        return await source.rename(targetPath);
      }

      if (source is Directory) {
        return await source.rename(targetPath);
      }
    } on FileSystemException {
      // Rename may fail across different storage volumes.
      // Fall back to copy followed by deletion of the original.
    }

    final copied = await copyEntity(source, destination);

    try {
      await source.delete(recursive: true);
    } catch (error) {
      // IMPORTANT: Preserve the copied item if deleting the
      // original fails. The user can safely resolve both copies.
      throw Exception(
        'The item was copied, but the original could not be '
        'deleted. Both copies have been preserved. Error: $error',
      );
    }

    return copied;
  }

  static Future<void> _copyDirectory(
    Directory source,
    Directory destination,
  ) async {
    await destination.create();

    await for (final entity in source.list(followLinks: false)) {
      final name = entity.uri.pathSegments.last;
      final targetPath = _join(destination.path, name);

      if (entity is Link) {
        throw Exception(
          'Cannot copy symbolic links: ${entity.path}',
        );
      }

      if (entity is File) {
        await entity.copy(targetPath);
      } else if (entity is Directory) {
        await _copyDirectory(
          entity,
          Directory(targetPath),
        );
      } else {
        throw Exception(
          'Unsupported file system item: ${entity.path}',
        );
      }
    }
  }

  static Future<void> delete(
    FileSystemEntity entity,
  ) async {
    _ensureSupportedEntity(entity);
    await _ensureEntityExists(entity);

    await entity.delete(recursive: true);
  }

  static Future<void> _ensureDirectoryExists(
    Directory directory,
  ) async {
    if (!await directory.exists()) {
      throw Exception('Destination folder does not exist.');
    }
  }

  static Future<void> _ensureEntityExists(
    FileSystemEntity entity,
  ) async {
    if (!await entity.exists()) {
      throw Exception('Source item does not exist.');
    }
  }

  static void _ensureSupportedEntity(
    FileSystemEntity entity,
  ) {
    if (entity is Link) {
      throw Exception('Symbolic links are not supported.');
    }

    if (entity is! File && entity is! Directory) {
      throw Exception('Unsupported file type.');
    }
  }

  static Future<bool> _itemExists(String path) async {
    return await FileSystemEntity.type(
          path,
          followLinks: false,
        ) !=
        FileSystemEntityType.notFound;
  }

  static void _validateDirectoryDestination(
    FileSystemEntity source,
    Directory destination,
  ) {
    if (source is! Directory) {
      return;
    }

    final sourcePath = _normalizePath(source.path);
    final destinationPath = _normalizePath(destination.path);

    final childPrefix = sourcePath.endsWith('/') ? sourcePath : '$sourcePath/';

    if (sourcePath == destinationPath ||
        destinationPath.startsWith(childPrefix)) {
      throw Exception(
        'You cannot copy or move a folder into itself '
        'or its own subfolder.',
      );
    }
  }

  static bool _samePath(String first, String second) {
    return _normalizePath(first) == _normalizePath(second);
  }

  static String _normalizePath(String path) {
    var normalized = Directory(path).absolute.path.replaceAll('\\', '/');

    if (Platform.isWindows) {
      normalized = normalized.toLowerCase();
    }

    final isDriveRoot = RegExp(r'^[a-zA-Z]:/$').hasMatch(normalized);
    final minimumLength = isDriveRoot ? 3 : 1;

    while (normalized.length > minimumLength && normalized.endsWith('/')) {
      normalized = normalized.substring(
        0,
        normalized.length - 1,
      );
    }

    return normalized;
  }

  static String _join(String parent, String name) {
    return '$parent${Platform.pathSeparator}$name';
  }

  static void _validateName(String name) {
    final trimmed = name.trim();

    if (trimmed.isEmpty) {
      throw Exception('Name cannot be empty.');
    }

    if (trimmed == '.' || trimmed == '..') {
      throw Exception('Invalid name.');
    }

    if (name.contains('/') || name.contains('\\')) {
      throw Exception('Names cannot contain path separators.');
    }

    if (name.contains('\u0000')) {
      throw Exception('Invalid name.');
    }

    if (Platform.isWindows) {
      if (RegExp(r'[<>:"|?*\x00-\x1F]').hasMatch(name)) {
        throw Exception('Name contains invalid Windows characters.');
      }

      if (name.endsWith('.') || name.endsWith(' ')) {
        throw Exception(
          'Windows names cannot end with a dot or space.',
        );
      }

      final baseName = trimmed.split('.').first.toUpperCase();

      const reservedNames = {
        'CON',
        'PRN',
        'AUX',
        'NUL',
        'COM1',
        'COM2',
        'COM3',
        'COM4',
        'COM5',
        'COM6',
        'COM7',
        'COM8',
        'COM9',
        'LPT1',
        'LPT2',
        'LPT3',
        'LPT4',
        'LPT5',
        'LPT6',
        'LPT7',
        'LPT8',
        'LPT9',
      };

      if (reservedNames.contains(baseName)) {
        throw Exception('This is a reserved Windows file name.');
      }
    }
  }
}
