
import 'package:flutter/services.dart';

class AndroidStoragePermission {
  AndroidStoragePermission._();

  static const MethodChannel _channel =
      MethodChannel('smartvault/storage');

  /// Checks whether Android All files access is enabled.
  static Future<bool> hasAllFilesAccess() async {
    try {
      final result = await _channel.invokeMethod<bool>(
        'hasAllFilesAccess',
      );

      return result ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Opens Android Settings to grant All files access.
  static Future<bool> openSettings() async {
    try {
      final result = await _channel.invokeMethod<bool>(
        'openAllFilesAccessSettings',
      );

      return result ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}
