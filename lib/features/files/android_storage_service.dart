
import 'dart:io';

import 'package:saf/saf.dart';

class AndroidStorageService {
  AndroidStorageService._();

  static final Saf _saf = Saf();

  /// Opens Android's folder picker and returns the selected folder URI.
  static Future<String?> pickFolder() async {
    if (!Platform.isAndroid) {
      throw UnsupportedError(
        'Android folder access is only available on Android.',
      );
    }

    final selectedDirectory = await _saf.pickDirectory();

    return selectedDirectory?.uri;
  }

  /// Lists the files and folders inside a previously selected folder.
  static Future<List<dynamic>> listFolder(String uri) async {
    if (!Platform.isAndroid) {
      throw UnsupportedError(
        'Android folder access is only available on Android.',
      );
    }

    return await _saf.list(uri);
  }

  /// Retrieves folder permissions previously granted by the user.
  static Future<List<dynamic>> getSavedPermissions() async {
    if (!Platform.isAndroid) {
      return [];
    }

    return await _saf.persistedPermissions();
  }
}
