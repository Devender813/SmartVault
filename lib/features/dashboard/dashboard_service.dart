
import 'dart:io';

import 'package:path_provider/path_provider.dart';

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
  final int totalFiles;
  final int usedBytes;
  final List<DashboardFile> recentFiles;

  const DashboardData({
    required this.totalFiles,
    required this.usedBytes,
    required this.recentFiles,
  });
}

class DashboardService {
  DashboardService._();

  static Future<DashboardData> loadDashboardData() async {
    final root = await getApplicationDocumentsDirectory();

    final allFiles = <DashboardFile>[];
    var totalBytes = 0;

    if (!await root.exists()) {
      return const DashboardData(
        totalFiles: 0,
        usedBytes: 0,
        recentFiles: [],
      );
    }

    await for (final entity
        in root.list(recursive: true, followLinks: false)) {
      if (entity is! File) continue;

      try {
        final stat = await entity.stat();

        final normalizedPath =
            entity.path.replaceAll('\\', '/');
        final name = normalizedPath.split('/').last;

        final dashboardFile = DashboardFile(
          name: name,
          path: entity.path,
          size: stat.size,
          modifiedAt: stat.modified,
        );

        allFiles.add(dashboardFile);
        totalBytes += stat.size;
      } catch (_) {
        // Skip files that cannot be accessed.
      }
    }

    allFiles.sort(
      (a, b) => b.modifiedAt.compareTo(a.modifiedAt),
    );

    return DashboardData(
      totalFiles: allFiles.length,
      usedBytes: totalBytes,
      recentFiles: allFiles.take(5).toList(),
    );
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
