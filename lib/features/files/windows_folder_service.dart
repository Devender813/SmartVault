
import 'dart:io';

class WindowsFolderService {
  WindowsFolderService._();

  static Future<Directory> createFolder({
    required Directory parent,
    required String name,
  }) async {
    final folderName = name.trim();

    if (folderName.isEmpty) {
      throw ArgumentError('Folder name cannot be empty.');
    }

    if (folderName == '.' || folderName == '..') {
      throw ArgumentError('Invalid folder name.');
    }

    if (folderName.contains(RegExp(r'[<>:"/\\|?*]'))) {
      throw ArgumentError('Folder name contains invalid characters.');
    }

    final newFolder = Directory(
      '${parent.path}${Platform.pathSeparator}$folderName',
    );

    if (await newFolder.exists()) {
      throw FileSystemException(
        'A folder with this name already exists.',
        newFolder.path,
      );
    }

    return newFolder.create();
  }
}
