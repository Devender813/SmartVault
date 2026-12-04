
import 'dart:io';

import 'package:saf/saf.dart';

class AndroidStorageService {
  AndroidStorageService._();

  static final Saf _saf = Saf();

  /// Opens Android's folder picker.
  static Future<SafDocumentFile?> pickFolder() async {
    _ensureAndroid();
    return _saf.pickDirectory();
  }

  /// Lists the contents of a selected folder.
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

  /// Gets folder permissions saved by Android.
  static Future<List<SafPersistedPermission>> getSavedPermissions() async {
    _ensureAndroid();
    return _saf.persistedPermissions();
  }

  /// Copies an Android document into app cache so it can be
  /// opened by external applications that require a local path.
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
