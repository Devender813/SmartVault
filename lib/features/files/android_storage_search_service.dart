import 'dart:io';

import 'android_shared_storage_service.dart';

class AndroidStorageSearchService {
  AndroidStorageSearchService._();

  static const int defaultResultLimit = 500;
  static const int maximumResultLimit = 2000;

  static const Set<String> _excludedDirectories = {
    'android',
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

    final safeLimit =
        resultLimit > maximumResultLimit ? maximumResultLimit : resultLimit;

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

    final startDirectory = Directory(start);

    if (!await startDirectory.exists()) {
      throw FileSystemException(
        'Search location does not exist.',
        start,
      );
    }

    final results = <AndroidStorageEntry>[];
    final pending = <String>[start];
    final visited = <String>{};

    while (pending.isNotEmpty && results.length < safeLimit) {
      final currentPath = pending.removeLast();

      if (!visited.add(currentPath)) {
        continue;
      }

      List<AndroidStorageEntry> entries;

      try {
        entries = await AndroidSharedStorageService.listFolder(
          currentPath,
        );
      } on FileSystemException {
        // Skip inaccessible folders.
        continue;
      }

      for (final entry in entries) {
        if (results.length >= safeLimit) {
          break;
        }

        final entryName = entry.name.toLowerCase();

        if (entry.isDirectory) {
          if (!_excludedDirectories.contains(entryName)) {
            pending.add(entry.path);
          }
        }

        if (entryName.contains(searchTerm)) {
          results.add(entry);
        }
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
    var normalized = path.replaceAll('\\', '/');

    while (normalized.length > 1 && normalized.endsWith('/')) {
      normalized = normalized.substring(
        0,
        normalized.length - 1,
      );
    }

    return normalized;
  }
}
