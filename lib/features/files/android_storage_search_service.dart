
import 'dart:io';

import 'android_shared_storage_service.dart';

class AndroidStorageSearchService {
  AndroidStorageSearchService._();

  static const int defaultResultLimit = 500;
  static const int maximumResultLimit = 2000;

  static const Set<String> _excludedDirectories = {
    'Android',
    '.thumbnails',
    '.trash',
  };

  static Future<List<AndroidStorageEntry>> search({
    required String query,
    String? startPath,
    int resultLimit = defaultResultLimit,
  }) async {
    final searchTerm = query.trim().toLowerCase();

    if (searchTerm.isEmpty || resultLimit <= 0) {
      return [];
    }

    final safeLimit = resultLimit > maximumResultLimit
        ? maximumResultLimit
        : resultLimit;

    final root = _normalize(
      AndroidSharedStorageService.storageRoot,
    );

    final start = _normalize(startPath ?? root);

    if (!_isInsideRoot(start, root)) {
      throw FileSystemException(
        'Search location is outside shared internal storage.',
        start,
      );
    }

    final startType = await FileSystemEntity.type(
      start,
      followLinks: false,
    );

    if (startType == FileSystemEntityType.link) {
      throw FileSystemException(
        'Cannot search through a symbolic link.',
        start,
      );
    }

    if (startType != FileSystemEntityType.directory) {
      throw FileSystemException(
        'Search folder does not exist or cannot be accessed.',
        start,
      );
    }

    final resolvedRoot = await _resolvePath(root);
    final resolvedStart = await _resolvePath(start);

    if (resolvedRoot == null ||
        resolvedStart == null ||
        !_isInsideRoot(resolvedStart, resolvedRoot)) {
      throw FileSystemException(
        'Search location is not within shared internal storage.',
        start,
      );
    }

    final results = <AndroidStorageEntry>[];
    final pending = <Directory>[Directory(start)];
    final visited = <String>{};

    while (pending.isNotEmpty &&
        results.length < safeLimit) {
      final current = pending.removeLast();

      try {
        final currentType = await FileSystemEntity.type(
          current.path,
          followLinks: false,
        );

        if (currentType != FileSystemEntityType.directory) {
          continue;
        }

        final resolvedPath = await _resolvePath(current.path);

        if (resolvedPath == null ||
            !_isInsideRoot(resolvedPath, resolvedRoot) ||
            !visited.add(resolvedPath)) {
          continue;
        }

        await for (final entity in current.list(
          recursive: false,
          followLinks: false,
        )) {
          if (results.length >= safeLimit) break;

          try {
            final type = await FileSystemEntity.type(
              entity.path,
              followLinks: false,
            );

            if (type == FileSystemEntityType.notFound ||
                type == FileSystemEntityType.link) {
              continue;
            }

            if (type != FileSystemEntityType.file &&
                type != FileSystemEntityType.directory) {
              continue;
            }

            final name = _getName(entity.path);
            final isDirectory =
                type == FileSystemEntityType.directory;

            if (isDirectory &&
                !_excludedDirectories.contains(
                  name.toLowerCase(),
                )) {
              pending.add(Directory(entity.path));
            }

            if (!name.toLowerCase().contains(searchTerm)) {
              continue;
            }

            final stat = await entity.stat();

            results.add(
              AndroidStorageEntry(
                path: entity.path,
                name: name,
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
      } on FileSystemException {
        // Skip inaccessible folders.
      }
    }

    results.sort((a, b) {
      if (a.isDirectory != b.isDirectory) {
        return a.isDirectory ? -1 : 1;
      }

      return a.name.toLowerCase().compareTo(
            b.name.toLowerCase(),
          );
    });

    return results;
  }

  static Future<String?> _resolvePath(String path) async {
    try {
      return _normalize(
        await Directory(path).resolveSymbolicLinks(),
      );
    } on FileSystemException {
      return null;
    }
  }

  static String _getName(String path) {
    final normalized = path.replaceAll('\\', '/');
    final segments = normalized.split('/');
    final lastSegment = segments.isEmpty ? path : segments.last;

    try {
      return Uri.decodeComponent(lastSegment);
    } on FormatException {
      return lastSegment;
    }
  }

  static bool _isInsideRoot(String path, String root) {
    final normalizedPath = _normalize(path);
    final normalizedRoot = _normalize(root);

    return normalizedPath == normalizedRoot ||
        normalizedPath.startsWith('$normalizedRoot/');
  }

  static String _normalize(String path) {
    final normalized = path.replaceAll('\\', '/');

    if (normalized.length > 1 &&
        normalized.endsWith('/')) {
      return normalized.substring(0, normalized.length - 1);
    }

    return normalized;
  }
}
