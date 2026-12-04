
import 'dart:io';

import 'package:saf/saf.dart';

class AndroidStorageService {
  AndroidStorageService._();

  static final Saf _saf = Saf();

  /// Returns previously approved folders.
  static Future<List<SafPersistedPermission>> getSavedPermissions() async {
    _ensureAndroid();
    return _saf.persistedPermissions();
  }

  /// Opens the Android folder picker.
  static Future<SafDocumentFile?> pickFolder() async {
    _ensureAndroid();
    return _saf.pickDirectory(
      writePermission: true,
      persistablePermission: true,
    );
  }

  /// Lists a folder's contents.
  static Future<List<SafDocumentFile>> listFolder(String uri) async {
    _ensureAndroid();

    final entries = await _saf.list(uri);

    entries.sort((a, b) {
      if (a.isDir != b.isDir) {
        return a.isDir ? -1 : 1;
      }

      return a.name.toLowerCase().compareTo(
            b.name.toLowerCase(),
          );
    });

    return entries;
  }

  /// Copies a selected document to temporary local storage.
  static Future<String> copyFileToCache(
    String uri,
    String destinationPath,
  ) async {
    _ensureAndroid();

    await _saf.copyToLocalFile(uri, destinationPath);
    return destinationPath;
  }

  static void _ensureAndroid() {
    if (!Platform.isAndroid) {
      throw UnsupportedError(
        'This operation is only supported on Android.',
      );
    }
  }
}
