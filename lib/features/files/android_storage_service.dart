
import 'dart:io';

import 'package:saf/saf.dart';

class AndroidStorageService {
  AndroidStorageService._();

  static final Saf _saf = Saf();

  static Future<String?> pickFolder() async {
    _ensureAndroid();

    final directory = await _saf.pickDirectory();
    return directory?.uri;
  }

  static Future<List<dynamic>> listFolder(String uri) async {
    _ensureAndroid();

    final entries = await _saf.list(uri);
    return List<dynamic>.from(entries);
  }

  static Future<List<dynamic>> getSavedPermissions() async {
    _ensureAndroid();

    final permissions = await _saf.persistedPermissions();
    return List<dynamic>.from(permissions);
  }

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
