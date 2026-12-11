import 'dart:io';

class WindowsFolderService {
  WindowsFolderService._();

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

  static String _validateFolderName(String name) {
    final folderName = name.trim();

    if (folderName.isEmpty) {
      throw ArgumentError('Folder name cannot be empty.');
    }

    if (folderName == '.' || folderName == '..') {
      throw ArgumentError('Invalid folder name.');
    }

    if (folderName.contains(RegExp(r'[<>:"/\\|?*]'))) {
      throw ArgumentError(
        'Folder name contains invalid characters.',
      );
    }

    if (folderName.endsWith('.') || folderName.endsWith(' ')) {
      throw ArgumentError(
        'Folder names cannot end with a dot or space.',
      );
    }

    final baseName = folderName.split('.').first.toUpperCase();

    if (_reservedNames.contains(baseName)) {
      throw ArgumentError(
        'This folder name is reserved by Windows.',
      );
    }

    return folderName;
  }

  static Future<Directory> createFolder({
    required Directory parent,
    required String name,
  }) async {
    final folderName = _validateFolderName(name);

    if (!await parent.exists()) {
      throw FileSystemException(
        'The parent folder does not exist.',
        parent.path,
      );
    }

    final newFolder = Directory(
      '${parent.path}${Platform.pathSeparator}$folderName',
    );

    final existingType = await FileSystemEntity.type(
      newFolder.path,
      followLinks: false,
    );

    if (existingType != FileSystemEntityType.notFound) {
      throw FileSystemException(
        'An item with this name already exists.',
        newFolder.path,
      );
    }

    return newFolder.create();
  }
}
