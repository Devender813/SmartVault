import 'package:shared_preferences/shared_preferences.dart';

class AndroidFolderPreferences {
  AndroidFolderPreferences._();

  static const String _documentsUriKey = 'android_documents_folder_uri';

  static const String _documentsNameKey = 'android_documents_folder_name';

  static Future<void> saveDocumentsFolder({
    required String uri,
    required String name,
  }) async {
    final preferences = await SharedPreferences.getInstance();

    await preferences.setString(_documentsUriKey, uri);
    await preferences.setString(_documentsNameKey, name);
  }

  static Future<String?> getDocumentsFolderUri() async {
    final preferences = await SharedPreferences.getInstance();
    return preferences.getString(_documentsUriKey);
  }

  static Future<String?> getDocumentsFolderName() async {
    final preferences = await SharedPreferences.getInstance();
    return preferences.getString(_documentsNameKey);
  }

  static Future<void> clearDocumentsFolder() async {
    final preferences = await SharedPreferences.getInstance();

    await preferences.remove(_documentsUriKey);
    await preferences.remove(_documentsNameKey);
  }
}
