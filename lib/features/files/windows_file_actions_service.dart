import 'dart:io';

import 'file_operations_service.dart';
import 'file_picker_service.dart';

class WindowsFileActionsService {
  WindowsFileActionsService._();

  static const Set<String> _reservedNames = {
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

  static String _normalizePath(String path) {
    var normalized = Directory(path).absolute.path.replaceAll('\\', '/');

    while (normalized.length > 1 && normalized.endsWith('/')) {
      // Preserve Windows drive roots such as C:/
      if (RegExp(r'^[a-zA-Z]:/$').hasMatch(normalized)) {
        break;
      }

      normalized = normalized.substring(0, normalized.length - 1);
    }

    if (Platform.isWindows) {
      normalized = normalized.toLowerCase();
    }

    return normalized;
  }

  static String? _validateName(String name) {
    final value = name.trim();

    if (value.isEmpty || value == '.' || value == '..') {
      return 'File name cannot be empty or invalid.';
    }

    if (value.contains(RegExp(r'[<>:"/\\|?*]'))) {
      return 'File name contains invalid characters.';
    }

    if (value.endsWith('.') || value.endsWith(' ')) {
      return 'Windows names cannot end with a dot or space.';
    }

    final baseName = value.split('.').first.toUpperCase();

    if (_reservedNames.contains(baseName)) {
      return 'This name is reserved by Windows.';
    }

    return null;
  }

  static Future<void> _ensureEntityExists(
    FileSystemEntity entity,
  ) async {
    if (!await entity.exists()) {
      throw FileSystemException(
        'The selected item no longer exists.',
        entity.path,
      );
    }

    if (await FileSystemEntity.type(
          entity.path,
          followLinks: false,
        ) ==
        FileSystemEntityType.link) {
      throw FileSystemException(
        'Symbolic links are not supported for this operation.',
        entity.path,
      );
    }
  }

  static Future<Directory> _validateDestination(
    FileSystemEntity entity,
    String destinationPath,
  ) async {
    final destination = Directory(destinationPath);

    if (!await destination.exists()) {
      throw FileSystemException(
        'The selected destination folder does not exist.',
        destinationPath,
      );
    }

    final sourcePath = _normalizePath(entity.path);
    final targetPath = _normalizePath(destination.path);
    final parentPath = _normalizePath(entity.parent.path);

    if (targetPath == parentPath) {
      throw FileSystemException(
        'The destination is the same folder as the source location.',
        destinationPath,
      );
    }

    if (entity is Directory) {
      final sourcePrefix =
          sourcePath.endsWith('/') ? sourcePath : '$sourcePath/';

      if (targetPath == sourcePath || targetPath.startsWith(sourcePrefix)) {
        throw FileSystemException(
          'A folder cannot be copied or moved into itself or one of its subfolders.',
          destinationPath,
        );
      }
    }

    return destination;
  }

  static Future<void> rename(
    FileSystemEntity entity,
    String newName,
  ) async {
    await _ensureEntityExists(entity);

    final name = newName.trim();
    final validationError = _validateName(name);

    if (validationError != null) {
      throw ArgumentError(validationError);
    }

    if (name == '.' || name == '..') {
      throw ArgumentError('Invalid file name.');
    }

    await FileOperationsService.rename(entity, name);
  }

  static Future<void> delete(FileSystemEntity entity) async {
    await _ensureEntityExists(entity);
    await FileOperationsService.delete(entity);
  }

  static Future<bool> copy(FileSystemEntity entity) async {
    await _ensureEntityExists(entity);

    final destinationPath = await FilePickerService.pickDirectory();

    if (destinationPath == null) return false;

    final destination = await _validateDestination(
      entity,
      destinationPath,
    );

    await FileOperationsService.copyEntity(
      entity,
      destination,
    );

    return true;
  }

  static Future<bool> move(FileSystemEntity entity) async {
    await _ensureEntityExists(entity);

    final destinationPath = await FilePickerService.pickDirectory();

    if (destinationPath == null) return false;

    final destination = await _validateDestination(
      entity,
      destinationPath,
    );

    await FileOperationsService.moveEntity(
      entity,
      destination,
    );

    return true;
  }
}
