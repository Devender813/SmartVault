
import 'dart:io';

import 'android_shared_storage_service.dart';

class AndroidBulkActionResult {
  final int successful;
  final int failed;
  final List<String> errors;

  const AndroidBulkActionResult({
    required this.successful,
    required this.failed,
    required this.errors,
  });

  bool get hasErrors => failed > 0;

  String get message {
    if (failed == 0) {
      return '$successful items processed successfully.';
    }

    return '$successful succeeded, $failed failed.';
  }
}

class AndroidBulkFileActions {
  AndroidBulkFileActions._();

  static Future<AndroidBulkActionResult> delete(
    Iterable<String> paths,
  ) async {
    return _run(paths, (path) async {
      await AndroidSharedStorageService.delete(path);
    });
  }

  static Future<AndroidBulkActionResult> copy({
    required Iterable<String> paths,
    required String destinationFolderPath,
  }) async {
    return _run(paths, (path) async {
      final type = await FileSystemEntity.type(
        path,
        followLinks: false,
      );

      if (type == FileSystemEntityType.directory) {
        await AndroidSharedStorageService.copyFolder(
          sourcePath: path,
          destinationFolderPath: destinationFolderPath,
        );
      } else if (type == FileSystemEntityType.file) {
        await AndroidSharedStorageService.copyFile(
          sourcePath: path,
          destinationFolderPath: destinationFolderPath,
        );
      } else {
        throw FileSystemException(
          'Item cannot be accessed.',
          path,
        );
      }
    });
  }

  static Future<AndroidBulkActionResult> move({
    required Iterable<String> paths,
    required String destinationFolderPath,
  }) async {
    return _run(paths, (path) async {
      await AndroidSharedStorageService.move(
        sourcePath: path,
        destinationFolderPath: destinationFolderPath,
      );
    });
  }

  static Future<AndroidBulkActionResult> _run(
    Iterable<String> paths,
    Future<void> Function(String path) action,
  ) async {
    final items = _removeNestedSelections(paths);
    final errors = <String>[];
    var successful = 0;

    for (final path in items) {
      try {
        await action(path);
        successful++;
      } catch (error) {
        errors.add('$path: $error');
      }
    }

    return AndroidBulkActionResult(
      successful: successful,
      failed: errors.length,
      errors: List.unmodifiable(errors),
    );
  }

  static List<String> _removeNestedSelections(
    Iterable<String> paths,
  ) {
    final uniquePaths = paths
        .map(_normalize)
        .where((path) => path.isNotEmpty)
        .toSet()
        .toList()
      ..sort((a, b) => a.length.compareTo(b.length));

    final selectedParents = <String>[];
    final result = <String>[];

    for (final path in uniquePaths) {
      final isInsideSelectedParent = selectedParents.any(
        (parent) => path.startsWith('$parent/'),
      );

      if (isInsideSelectedParent) continue;

      result.add(path);
      selectedParents.add(path);
    }

    return result;
  }

  static String _normalize(String path) {
    final normalized = path.replaceAll('\\', '/');

    if (normalized.length > 1 && normalized.endsWith('/')) {
      return normalized.substring(0, normalized.length - 1);
    }

    return normalized;
  }
}
