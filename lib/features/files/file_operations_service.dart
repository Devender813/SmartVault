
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

    final parent = entity.parent;
    final destination = '${parent.path}'
        '${Platform.pathSeparator}$newName';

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

  static Future<File> copyFile(
    File source,
    Directory destination,
  ) async {
    if (!await source.exists()) {
      throw Exception('Source file does not exist.');
    }

    if (!await destination.exists()) {
      throw Exception('Destination folder does not exist.');
    }

    final target = File(
      '${destination.path}${Platform.pathSeparator}'
      '${source.uri.pathSegments.last}',
    );

    if (await target.exists()) {
      throw Exception('A file with this name already exists.');
    }

    return await source.copy(target.path);
  }

  static Future<File> moveFile(
    File source,
    Directory destination,
  ) async {
    if (!await source.exists()) {
      throw Exception('Source file does not exist.');
    }

    if (!await destination.exists()) {
      throw Exception('Destination folder does not exist.');
    }

    final target = File(
      '${destination.path}${Platform.pathSeparator}'
      '${source.uri.pathSegments.last}',
    );

    if (await target.exists()) {
      throw Exception('A file with this name already exists.');
    }

    return await source.rename(target.path);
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
