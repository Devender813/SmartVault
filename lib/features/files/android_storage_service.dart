
import 'dart:io';

import 'package:saf/saf.dart';

class AndroidStorageService {
  AndroidStorageService._();

  static final Saf _saf = Saf();

  /// Ask the user to choose an Android folder.
  /// Android remembers the permission when the picker grants it.
  static Future<SafDocumentFile?> pickFolder({
    String? initialUri,
  }) async {
    if (!Platform.isAndroid) {
      throw UnsupportedError(
        'Android folder access is only available on Android.',
      );
    }

    return _saf.pickDirectory(
      initialUri: initialUri,
      writePermission: true,
      persistablePermission: true,
    );
  }

  /// Restore the most recently granted folder, if it still exists.
  static Future<SafDocumentFile?> restoreLastFolder() async {
    if (!Platform.isAndroid) {
      return null;
    }

    final permissions = await _saf.persistedPermissions();

    if (permissions.isEmpty) {
      return null;
    }

    permissions.sort(
      (a, b) => b.persistedTime.compareTo(a.persistedTime),
    );

    for (final permission in permissions) {
      if (!permission.read) {
        continue;
      }

      final folder = await _saf.stat(permission.uri);

      if (folder != null && folder.isDir) {
        return folder;
      }
    }

    return null;
  }

  /// List files and folders inside a previously granted folder.
  static Future<List<SafDocumentFile>> listFolder(
    String folderUri,
  ) async {
    if (!Platform.isAndroid) {
      throw UnsupportedError(
        'Android folder access is only available on Android.',
      );
    }

    final entries = await _saf.list(folderUri);

    entries.sort((a, b) {
      if (a.isDir && !b.isDir) return -1;
      if (!a.isDir && b.isDir) return 1;

      return a.name.toLowerCase().compareTo(
            b.name.toLowerCase(),
          );
    });

    return entries;
  }

  /// Check whether a previously granted folder is still accessible.
  static Future<bool> folderExists(String folderUri) async {
    if (!Platform.isAndroid) {
      return false;
    }

    return _saf.exists(folderUri);
  }

  /// Retrieve all folder permissions granted to SmartVault.
  static Future<List<SafPersistedPermission>> getGrantedFolders() async {
    if (!Platform.isAndroid) {
      return [];
    }

    return _saf.persistedPermissions();
  }

  /// Release access to a folder.
  static Future<void> releaseFolder(String folderUri) async {
    if (!Platform.isAndroid) {
      return;
    }

    await _saf.releasePersistedPermission(folderUri);
  }
}
