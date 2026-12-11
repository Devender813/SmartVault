import 'dart:io';

import 'package:path_provider/path_provider.dart';

class FileExplorerService {
  FileExplorerService._();

  static Future<Directory> getRootDirectory() async {
    return await getApplicationDocumentsDirectory();
  }

  static Future<List<FileSystemEntity>> listDirectory(
    Directory directory,
  ) async {
    if (!await directory.exists()) {
      throw Exception('This folder does not exist.');
    }

    final entities = await directory.list(followLinks: false).toList();

    entities.sort((a, b) {
      final aIsDirectory = a is Directory;
      final bIsDirectory = b is Directory;

      if (aIsDirectory && !bIsDirectory) return -1;
      if (!aIsDirectory && bIsDirectory) return 1;

      return _getName(a.path).toLowerCase().compareTo(
            _getName(b.path).toLowerCase(),
          );
    });

    return entities;
  }

  static String getName(String path) {
    return _getName(path);
  }

  static String _getName(String path) {
    final normalizedPath = path.replaceAll('\\', '/');
    final parts = normalizedPath.split('/');
    return parts.isEmpty ? path : parts.last;
  }

  static Future<int> getFileSize(File file) async {
    return await file.length();
  }
}
