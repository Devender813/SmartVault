
import 'dart:io';

import 'package:path_provider/path_provider.dart';

class StorageLocation {
  final String name;
  final String path;
  final String description;

  const StorageLocation({
    required this.name,
    required this.path,
    required this.description,
  });

  Directory get directory => Directory(path);
}

class PlatformStorageService {
  PlatformStorageService._();

  static Future<List<StorageLocation>> getQuickAccessLocations() async {
    if (Platform.isWindows) {
      return _getWindowsLocations();
    }

    if (Platform.isAndroid) {
      return _getAndroidLocations();
    }

    return _getAppLocations();
  }

  static Future<List<StorageLocation>> _getWindowsLocations() async {
    final userProfile = Platform.environment['USERPROFILE'];

    if (userProfile == null || userProfile.isEmpty) {
      return _getAppLocations();
    }

    final folders = <StorageLocation>[
      StorageLocation(
        name: 'Desktop',
        path: '$userProfile${Platform.pathSeparator}Desktop',
        description: 'Your desktop files',
      ),
      StorageLocation(
        name: 'Documents',
        path: '$userProfile${Platform.pathSeparator}Documents',
        description: 'Your documents',
      ),
      StorageLocation(
        name: 'Downloads',
        path: '$userProfile${Platform.pathSeparator}Downloads',
        description: 'Downloaded files',
      ),
      StorageLocation(
        name: 'Pictures',
        path: '$userProfile${Platform.pathSeparator}Pictures',
        description: 'Your pictures',
      ),
      StorageLocation(
        name: 'Videos',
        path: '$userProfile${Platform.pathSeparator}Videos',
        description: 'Your videos',
      ),
      StorageLocation(
        name: 'Music',
        path: '$userProfile${Platform.pathSeparator}Music',
        description: 'Your music',
      ),
    ];

    final availableFolders = <StorageLocation>[];

    for (final folder in folders) {
      if (await folder.directory.exists()) {
        availableFolders.add(folder);
      }
    }

    return availableFolders;
  }

  static Future<List<StorageLocation>> _getAndroidLocations() async {
    // Android shared folders require Storage Access Framework access.
    // They will be connected through the Android folder picker.
    return _getAppLocations();
  }

  static Future<List<StorageLocation>> _getAppLocations() async {
    final documents = await getApplicationDocumentsDirectory();

    return [
      StorageLocation(
        name: 'SmartVault Files',
        path: documents.path,
        description: 'Files stored inside SmartVault',
      ),
    ];
  }
}
