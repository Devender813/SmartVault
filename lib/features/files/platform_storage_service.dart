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

    final oneDrivePaths = <String?>[
      Platform.environment['OneDrive'],
      Platform.environment['OneDriveConsumer'],
      Platform.environment['OneDriveCommercial'],
    ].whereType<String>().where((path) => path.isNotEmpty).toList();

    final folderNames = [
      'Desktop',
      'Documents',
      'Downloads',
      'Pictures',
      'Videos',
      'Music',
    ];

    final descriptions = {
      'Desktop': 'Your desktop files',
      'Documents': 'Your documents and work',
      'Downloads': 'Your downloaded files',
      'Pictures': 'Your photos and images',
      'Videos': 'Your videos',
      'Music': 'Your music collection',
    };

    final locations = <StorageLocation>[];

    for (final name in folderNames) {
      final possiblePaths = <String>[
        '$userProfile${Platform.pathSeparator}$name',
        ...oneDrivePaths.map(
          (path) => '$path${Platform.pathSeparator}$name',
        ),
      ];

      String? existingPath;

      for (final path in possiblePaths) {
        if (await Directory(path).exists()) {
          existingPath = path;
          break;
        }
      }

      if (existingPath != null) {
        locations.add(
          StorageLocation(
            name: name,
            path: existingPath,
            description: descriptions[name]!,
          ),
        );
      }
    }

    return locations;
  }

  static Future<List<StorageLocation>> _getAndroidLocations() async {
    // Shared Android folders are accessed through the Storage Access Framework.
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
