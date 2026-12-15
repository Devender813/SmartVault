import 'dart:io';

enum AndroidStorageCategory {
  images,
  videos,
  audio,
  documents,
  archives,
  other,
}

class AndroidStorageCategoryStats {
  final AndroidStorageCategory category;
  final int fileCount;
  final int totalBytes;

  const AndroidStorageCategoryStats({
    required this.category,
    required this.fileCount,
    required this.totalBytes,
  });

  String get formattedSize => _formatBytes(totalBytes);

  static String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }

    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
    }

    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }
}

class AndroidStorageCategoryService {
  AndroidStorageCategoryService._();

  static const String _rootPath = '/storage/emulated/0';

  static const Set<String> _imageExtensions = {
    'jpg',
    'jpeg',
    'png',
    'gif',
    'webp',
    'bmp',
    'heic',
    'heif',
    'tiff',
    'svg',
  };

  static const Set<String> _videoExtensions = {
    'mp4',
    'mkv',
    'avi',
    'mov',
    'wmv',
    'flv',
    'webm',
    '3gp',
    'mpeg',
    'mpg',
  };

  static const Set<String> _audioExtensions = {
    'mp3',
    'wav',
    'aac',
    'flac',
    'ogg',
    'm4a',
    'wma',
    'opus',
    'mid',
    'midi',
  };

  static const Set<String> _documentExtensions = {
    'pdf',
    'doc',
    'docx',
    'xls',
    'xlsx',
    'ppt',
    'pptx',
    'txt',
    'rtf',
    'csv',
    'odt',
    'ods',
    'odp',
    'epub',
  };

  static const Set<String> _archiveExtensions = {
    'zip',
    'rar',
    '7z',
    'tar',
    'gz',
    'bz2',
    'xz',
    'tgz',
    'zst',
  };

  static AndroidStorageCategory categoryFor(String path) {
    final name = path.split(Platform.pathSeparator).last;
    final dotIndex = name.lastIndexOf('.');

    if (dotIndex < 0 || dotIndex == name.length - 1) {
      return AndroidStorageCategory.other;
    }

    final extension = name.substring(dotIndex + 1).toLowerCase();

    if (_imageExtensions.contains(extension)) {
      return AndroidStorageCategory.images;
    }

    if (_videoExtensions.contains(extension)) {
      return AndroidStorageCategory.videos;
    }

    if (_audioExtensions.contains(extension)) {
      return AndroidStorageCategory.audio;
    }

    if (_documentExtensions.contains(extension)) {
      return AndroidStorageCategory.documents;
    }

    if (_archiveExtensions.contains(extension)) {
      return AndroidStorageCategory.archives;
    }

    return AndroidStorageCategory.other;
  }

  static Future<List<AndroidStorageCategoryStats>> scanStorage({
    void Function(int scannedFiles)? onProgress,
    bool Function()? isCancelled,
  }) async {
    final counts = <AndroidStorageCategory, int>{};
    final sizes = <AndroidStorageCategory, int>{};

    for (final category in AndroidStorageCategory.values) {
      counts[category] = 0;
      sizes[category] = 0;
    }

    final root = Directory(_rootPath);

    if (!await root.exists()) {
      throw const FileSystemException(
        'Shared internal storage is unavailable.',
      );
    }

    final pendingDirectories = <Directory>[root];
    final visitedPaths = <String>{};
    int scannedFiles = 0;

    while (pendingDirectories.isNotEmpty && isCancelled?.call() != true) {
      final current = pendingDirectories.removeLast();

      try {
        final canonicalPath = await current.resolveSymbolicLinks();

        if (!visitedPaths.add(canonicalPath)) {
          continue;
        }

        await for (final entity in current.list(
          recursive: false,
          followLinks: false,
        )) {
          if (isCancelled?.call() == true) break;
          try {
            final type = await FileSystemEntity.type(
              entity.path,
              followLinks: false,
            );

            if (type == FileSystemEntityType.directory) {
              final name = entity.path
                  .split(Platform.pathSeparator)
                  .last
                  .toLowerCase();

              // Android/data and Android/obb are protected on
              // modern Android versions and are not scanned.
              if (name == 'data' || name == 'obb') {
                final parentName = Directory(entity.path).parent.path
                    .split(Platform.pathSeparator)
                    .last
                    .toLowerCase();

                if (parentName == 'android') {
                  continue;
                }
              }

              pendingDirectories.add(Directory(entity.path));
              continue;
            }

            if (type != FileSystemEntityType.file) {
              continue;
            }

            final file = File(entity.path);
            final fileSize = await file.length();
            final category = categoryFor(entity.path);

            counts[category] = (counts[category] ?? 0) + 1;
            sizes[category] = (sizes[category] ?? 0) + fileSize;

            scannedFiles++;

            if (scannedFiles % 100 == 0) {
              onProgress?.call(scannedFiles);
            }
          } on FileSystemException {
            // Skip files that become inaccessible during scanning.
            continue;
          } on OSError {
            continue;
          }
        }
      } on FileSystemException {
        // Skip inaccessible directories.
        continue;
      } on OSError {
        continue;
      }
    }

    onProgress?.call(scannedFiles);

    return AndroidStorageCategory.values
        .map((category) {
          return AndroidStorageCategoryStats(
            category: category,
            fileCount: counts[category] ?? 0,
            totalBytes: sizes[category] ?? 0,
          );
        })
        .toList(growable: false);
  }
}
