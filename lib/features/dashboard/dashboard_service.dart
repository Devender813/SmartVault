import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../files/android_storage_category_service.dart';

class DashboardFile {
  final String name;
  final String path;
  final int size;
  final DateTime modifiedAt;

  const DashboardFile({
    required this.name,
    required this.path,
    required this.size,
    required this.modifiedAt,
  });
}

class DashboardData {
  final Map<AndroidStorageCategory, int> categoryBytes;
  final Map<AndroidStorageCategory, List<DashboardFile>> recentByCategory;
  final int totalFiles;
  final int usedBytes;
  final List<DashboardFile> recentFiles;

  const DashboardData({
    this.categoryBytes = const {},
    this.recentByCategory = const {},
    required this.totalFiles,
    required this.usedBytes,
    required this.recentFiles,
  });
}

class DashboardService {
  DashboardService._();

  static Future<DashboardData> loadDashboardData() async {
    return readDocuments(await getApplicationDocumentsDirectory());
  }

  static Future<DashboardData> readDocuments(Directory root) async {
    if (!await root.exists()) {
      return const DashboardData(totalFiles: 0, usedBytes: 0, recentFiles: []);
    }
    final recent = <DashboardFile>[];
    final byCategory = <AndroidStorageCategory, List<DashboardFile>>{};
    final sizes = <AndroidStorageCategory, int>{};
    int totalFiles = 0;
    int totalBytes = 0;
    await for (final entity
        in root
            .list(recursive: true, followLinks: false)
            .handleError(
              (Object error) {},
              test: (error) =>
                  error is FileSystemException && error.path != root.path,
            )) {
      if (entity is! File) continue;
      try {
        final stat = await entity.stat();
        if (stat.type != FileSystemEntityType.file) continue;
        final file = DashboardFile(
          name: entity.path.split(Platform.pathSeparator).last,
          path: entity.path,
          size: stat.size,
          modifiedAt: stat.modified,
        );
        final category = AndroidStorageCategoryService.categoryFor(file.name);
        sizes.update(
          category,
          (bytes) => bytes + stat.size,
          ifAbsent: () => stat.size,
        );
        _keepRecent(recent, file);
        _keepRecent(byCategory.putIfAbsent(category, () => []), file);
        totalFiles++;
        totalBytes += stat.size;
      } on FileSystemException {
        // A file can be renamed or removed during enumeration.
      }
    }
    return DashboardData(
      totalFiles: totalFiles,
      usedBytes: totalBytes,
      recentFiles: recent,
      categoryBytes: sizes,
      recentByCategory: byCategory,
    );
  }

  static void _keepRecent(List<DashboardFile> files, DashboardFile file) {
    const limit = 40;
    if (files.length == limit &&
        !file.modifiedAt.isAfter(files.last.modifiedAt))
      return;
    final index = files.indexWhere(
      (other) => file.modifiedAt.isAfter(other.modifiedAt),
    );
    files.insert(index < 0 ? files.length : index, file);
    if (files.length > limit) files.removeLast();
  }

  static String formatBytes(int bytes) {
    if (bytes < 1024) {
      return '$bytes B';
    }

    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }

    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }

    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }
}
