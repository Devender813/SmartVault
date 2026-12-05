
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

  /// Checks whether the shared internal storage root is accessible.
  static Future<bool> isStorageAccessible() async {
    try {
      return await rootDirectory.exists();
    } on FileSystemException {
      return false;
    }
  }

  /// Lists files and folders inside a directory.
  static Future<List<AndroidStorageEntry>> listFolder(
    String path,
  ) async {
    final directory = Directory(path);

    if (!await directory.exists()) {
      throw FileSystemException(
        'This folder does not exist or cannot be accessed.',
        path,
      );
    }

    final entities = await directory.list(
      recursive: false,
      followLinks: false,
    );

    final entries = <AndroidStorageEntry>[];

    await for (final entity in entities) {
      try {
        final stat = await entity.stat();

        if (stat.type == FileSystemEntityType.notFound ||
            stat.type == FileSystemEntityType.link) {
          continue;
        }

        entries.add(
          AndroidStorageEntry(
            path: entity.path,
            name: entity.uri.pathSegments.isNotEmpty
                ? Uri.decodeComponent(
                    entity.uri.pathSegments.last,
                  )
                : entity.path,
            isDirectory:
                stat.type == FileSystemEntityType.directory,
            size: stat.type == FileSystemEntityType.file
                ? stat.size
                : 0,
            modified: stat.modified,
          ),
        );
      } on FileSystemException {
        // Skip individual entries that Android does not allow us to read.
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

  /// Creates a folder inside the specified directory.
  static Future<Directory> createFolder({
    required String parentPath,
    required String folderName,
  }) async {
    final name = _validateName(folderName);
    final folder = Directory(_join(parentPath, name));

    if (await folder.exists()) {
      throw FileSystemException('A folder with this name already exists.');
    }

    return folder.create();
  }

  /// Renames a file or folder.
  static Future<FileSystemEntity> rename({
    required String path,
    required String newName,
  }) async {
    final name = _validateName(newName);
    final entity = FileSystemEntity.typeSync(path);

    if (entity == FileSystemEntityType.notFound) {
      throw FileSystemException('Item not found.', path);
    }

    final destination = _join(
      File(path).parent.path,
      name,
    );

    if (await FileSystemEntity.type(destination) !=
        FileSystemEntityType.notFound) {
      throw FileSystemException('An item with this name already exists.');
    }

    if (entity == FileSystemEntityType.directory) {
      return Directory(path).rename(destination);
    }

    return File(path).rename(destination);
  }

  /// Deletes a file or folder.
  static Future<void> delete(String path) async {
    final type = await FileSystemEntity.type(path);

    if (type == FileSystemEntityType.directory) {
      await Directory(path).delete(recursive: true);
    } else if (type == FileSystemEntityType.file) {
      await File(path).delete();
    } else {
      throw FileSystemException('Item not found.', path);
    }
  }

  /// Copies a file to another directory.
  static Future<File> copyFile({
    required String sourcePath,
    required String destinationFolderPath,
  }) async {
    final source = File(sourcePath);
    final name = source.uri.pathSegments.last;
    final destination = File(
      _join(destinationFolderPath, name),
    );

    if (await destination.exists()) {
      throw FileSystemException('An item with this name already exists.');
    }

    return source.copy(destination.path);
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
