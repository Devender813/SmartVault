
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

  /// Renames a file or folder.
  static Future<SafDocumentFile> rename({
    required String uri,
    required String newName,
  }) async {
    _ensureAndroid();

    final name = _validateName(newName);
    return _saf.rename(uri, name);
  }

  /// Deletes a file or folder.
  /// Deleting a folder also deletes its contents.
  static Future<void> delete({
    required String uri,
  }) async {
    _ensureAndroid();
    await _saf.delete(uri);
  }

  /// Creates a new folder inside the selected directory.
  static Future<SafDocumentFile> createFolder({
    required String parentUri,
    required String folderName,
  }) async {
    _ensureAndroid();

    final name = _validateName(folderName);

    return _saf.mkdirp(
      parentUri,
      [name],
    );
  }

  /// Copies a file or folder into another directory.
  static Future<SafDocumentFile> copy({
    required String sourceUri,
    required String destinationFolderUri,
  }) async {
    _ensureAndroid();

    return _saf.copyTo(
      sourceUri,
      destinationFolderUri,
    );
  }

  /// Moves a file or folder into another directory.
  static Future<SafDocumentFile> move({
    required String sourceUri,
    required String destinationFolderUri,
  }) async {
    _ensureAndroid();

    return _saf.moveTo(
      sourceUri,
      destinationFolderUri,
    );
  }
}
