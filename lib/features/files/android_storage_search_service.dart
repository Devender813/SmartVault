
import 'dart:io';

import 'android_shared_storage_service.dart';

class AndroidStorageSearchService {
  AndroidStorageSearchService._();

  static const int defaultResultLimit = 500;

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

    if (searchTerm.isEmpty) return [];

    final root = AndroidSharedStorageService.storageRoot;
    final start = startPath ?? root;

    if (!_isInsideRoot(start, root)) {
      throw FileSystemException(
        'Search location is outside shared internal storage.',
        start,
      );
    }

    final directory = Directory(start);

    if (!await directory.exists()) {
      throw FileSystemException(
        'Search folder does not exist.',
        start,
      );
    }

    final results = <AndroidStorageEntry>[];
    final pending = <Directory>[directory];
    final visited = <String>{};

    while (pending.isNotEmpty &&
        results.length < resultLimit) {
      final current = pending.removeLast();

      try {
        final resolvedPath =
            await current.resolveSymbolicLinks();

        if (!_isInsideRoot(resolvedPath, root)) continue;
        if (!visited.add(resolvedPath)) continue;

        await for (final entity in current.list(
          recursive: false,
          followLinks: false,
        )) {
          if (results.length >= resultLimit) break;

          try {
            final type = await FileSystemEntity.type(
              entity.path,
              followLinks: false,
            );

            if (type == FileSystemEntityType.notFound ||
                type == FileSystemEntityType.link) {
              continue;
            }

            final name = entity.uri.pathSegments.isNotEmpty
                ? Uri.decodeComponent(
                    entity.uri.pathSegments.last,
                  )
                : entity.path;

            final isDirectory =
                type == FileSystemEntityType.directory;

            if (isDirectory) {
              if (!_excludedDirectories.contains(name)) {
                pending.add(Directory(entity.path));
              }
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
