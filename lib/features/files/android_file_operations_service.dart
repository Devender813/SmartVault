import 'dart:io';

import 'package:saf/saf.dart';

class AndroidFileOperationsService {
  AndroidFileOperationsService._();

  static final Saf _saf = Saf();

  static void _ensureAndroid() {
    if (!Platform.isAndroid) {
      throw UnsupportedError(
        'These file operations are only supported on Android.',
      );
    }
  }

  static String _validateName(String name) {
    final trimmed = name.trim();

    if (trimmed.isEmpty) {
      throw ArgumentError('Name cannot be empty.');
    }

    if (trimmed == '.' ||
        trimmed == '..' ||
        trimmed.contains('/') ||
        trimmed.contains('\\')) {
      throw ArgumentError('Please enter a valid name.');
    }

    return trimmed;
  }

  static Future<SafDocumentFile> rename({
    required String uri,
    required String newName,
  }) async {
    _ensureAndroid();
    final name = _validateName(newName);
    return _saf.rename(uri, name);
  }

  static Future<void> delete({
    required String uri,
  }) async {
    _ensureAndroid();
    await _saf.delete(uri);
  }

  static Future<SafDocumentFile> createFolder({
    required String parentUri,
    required String folderName,
  }) async {
    _ensureAndroid();
    final name = _validateName(folderName);
    return _saf.mkdirp(parentUri, [name]);
  }

  static Future<SafDocumentFile> copy({
    required String sourceUri,
    required String destinationFolderUri,
  }) async {
    _ensureAndroid();
    return _saf.copyTo(sourceUri, destinationFolderUri);
  }

  static Future<SafDocumentFile> move({
    required String sourceUri,
    required String destinationFolderUri,
  }) async {
    _ensureAndroid();
    return _saf.moveTo(sourceUri, destinationFolderUri);
  }

  static Future<int> deleteMultiple(
    Iterable<String> uris,
  ) async {
    _ensureAndroid();

    var deletedCount = 0;
    final failures = <String>[];

    for (final uri in uris.toList()) {
      try {
        await _saf.delete(uri);
        deletedCount++;
      } catch (_) {
        failures.add(uri);
      }
    }

    if (failures.isNotEmpty) {
      throw Exception(
        '$deletedCount items deleted; '
        '${failures.length} could not be deleted.',
      );
    }

    return deletedCount;
  }

  static Future<int> copyMultiple({
    required Iterable<String> sourceUris,
    required String destinationFolderUri,
  }) async {
    _ensureAndroid();

    var copiedCount = 0;
    final failures = <String>[];

    for (final uri in sourceUris.toList()) {
      try {
        await _saf.copyTo(uri, destinationFolderUri);
        copiedCount++;
      } catch (_) {
        failures.add(uri);
      }
    }

    if (failures.isNotEmpty) {
      throw Exception(
        '$copiedCount items copied; '
        '${failures.length} could not be copied.',
      );
    }

    return copiedCount;
  }

  static Future<int> moveMultiple({
    required Iterable<String> sourceUris,
    required String destinationFolderUri,
  }) async {
    _ensureAndroid();

    var movedCount = 0;
    final failures = <String>[];

    for (final uri in sourceUris.toList()) {
      try {
        await _saf.moveTo(uri, destinationFolderUri);
        movedCount++;
      } catch (_) {
        failures.add(uri);
      }
    }

    if (failures.isNotEmpty) {
      throw Exception(
        '$movedCount items moved; '
        '${failures.length} could not be moved.',
      );
    }

    return movedCount;
  }
}
