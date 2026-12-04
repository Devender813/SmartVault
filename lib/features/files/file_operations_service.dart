
import 'dart:io';

class FileOperationsService {
  FileOperationsService._();

  static Future<Directory> createFolder(
    Directory parent,
    String name,
  ) async {
    _validateName(name);

    final folder = Directory(
      '${parent.path}${Platform.pathSeparator}$name',
    );

    if (await folder.exists()) {
      throw Exception('A folder with this name already exists.');
    }

    return await folder.create();
  }

  static Future<File> createFile(
    Directory parent,
    String name,
  ) async {
    _validateName(name);

    final file = File(
      '${parent.path}${Platform.pathSeparator}$name',
    );

    if (await file.exists()) {
      throw Exception('A file with this name already exists.');
    }

    return await file.create();
  }

  static Future<FileSystemEntity> rename(
    FileSystemEntity entity,
    String newName,
  ) async {
    _validateName(newName);

    final destination =
        '${entity.parent.path}${Platform.pathSeparator}$newName';

    if (await FileSystemEntity.type(destination) !=
        FileSystemEntityType.notFound) {
      throw Exception('An item with this name already exists.');
    }

    if (entity is File) {
      return await entity.rename(destination);
    }

    if (entity is Directory) {
      return await entity.rename(destination);
    }

    throw Exception('Unsupported file type.');
  }

  static Future<FileSystemEntity> copyEntity(
    FileSystemEntity source,
    Directory destination,
  ) async {
    if (!await source.exists()) {
      throw Exception('Source item does not exist.');
    }

    if (!await destination.exists()) {
      throw Exception('Destination folder does not exist.');
    }

    final name = source.uri.pathSegments.last;
    final targetPath =
        '${destination.path}${Platform.pathSeparator}$name';

    if (await FileSystemEntity.type(targetPath) !=
        FileSystemEntityType.notFound) {
      throw Exception('An item with this name already exists.');
    }

    if (source is File) {
      return await source.copy(targetPath);
    }

    if (source is Directory) {
      final target = Directory(targetPath);
      await _copyDirectory(source, target);
      return target;
    }

    throw Exception('Unsupported file type.');
  }

  static Future<FileSystemEntity> moveEntity(
    FileSystemEntity source,
    Directory destination,
  ) async {
    if (!await source.exists()) {
      throw Exception('Source item does not exist.');
    }

    if (!await destination.exists()) {
      throw Exception('Destination folder does not exist.');
    }

    final sourcePath = _normalizePath(source.path);
    final destinationPath = _normalizePath(destination.path);

    if (sourcePath == destinationPath ||
        destinationPath.startsWith('$sourcePath/')) {
      throw Exception(
        'You cannot move a folder into itself or its own subfolder.',
      );
    }

    final name = source.uri.pathSegments.last;
    final targetPath =
        '${destination.path}${Platform.pathSeparator}$name';

    if (await FileSystemEntity.type(targetPath) !=
        FileSystemEntityType.notFound) {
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
      // Cross-volume moves may not support rename.
      // Fall back to copy followed by deletion.
    }

    final copied = await copyEntity(source, destination);

    try {
      await source.delete(recursive: true);
    } catch (error) {
      // Avoid silently leaving two copies after a failed move.
      try {
        await copied.delete(recursive: true);
      } catch (_) {}

      throw Exception('Could not remove the original item: $error');
    }

    return copied;
  }

  static Future<void> _copyDirectory(
    Directory source,
    Directory destination,
  ) async {
    await destination.create(recursive: true);

    await for (final entity in source.list(followLinks: false)) {
      final name = entity.uri.pathSegments.last;
      final targetPath =
          '${destination.path}${Platform.pathSeparator}$name';

      if (entity is File) {
        await entity.copy(targetPath);
      } else if (entity is Directory) {
        await _copyDirectory(
          entity,
          Directory(targetPath),
        );
      } else if (entity is Link) {
        throw Exception(
          'Cannot copy symbolic links: ${entity.path}',
        );
      }
    }
  }

  static String _normalizePath(String path) {
    return path
        .replaceAll('\\', '/')
        .replaceAll(RegExp(r'/+$'), '')
        .toLowerCase();
  }

  static Future<void> delete(
    FileSystemEntity entity,
  ) async {
    if (!await entity.exists()) {
      throw Exception('This item no longer exists.');
    }

    await entity.delete(recursive: true);
  }

  static void _validateName(String name) {
    final trimmed = name.trim();

    if (trimmed.isEmpty) {
      throw Exception('Name cannot be empty.');
    }

    if (trimmed == '.' || trimmed == '..') {
      throw Exception('Invalid name.');
    }

    if (trimmed.contains('/') || trimmed.contains('\\')) {
      throw Exception('Names cannot contain path separators.');
    }

    if (trimmed.contains('\u0000')) {
      throw Exception('Invalid name.');
    }
  }
}
