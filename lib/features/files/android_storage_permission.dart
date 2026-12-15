import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class AndroidStoragePermission {
  AndroidStoragePermission._();

  static const MethodChannel _channel = MethodChannel('smartvault/storage');

  static bool get isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Checks whether Android All files access is enabled.
  static Future<bool> hasAllFilesAccess() async {
    if (!isAndroid) return false;

    try {
      final result = await _channel.invokeMethod<bool>(
        'hasAllFilesAccess',
      );

      return result ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Opens Android Settings to grant All files access.
  static Future<bool> openSettings() async {
    if (!isAndroid) return false;

    try {
      final result = await _channel.invokeMethod<bool>(
        'openAllFilesAccessSettings',
      );

      return result ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Checks permission again after returning from Android Settings.
  static Future<bool> refreshPermission() async {
    return hasAllFilesAccess();
  }
}
