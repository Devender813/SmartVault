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
  static Future<List<SafDocumentFile>> listFolder(
    String uri,
  ) async {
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

  /// Finds all documents with a matching name.
  ///
  /// Multiple matches are possible with some
  /// Android document providers.
  static Future<List<SafDocumentFile>> findChildrenByName({
    required String parentUri,
    required String name,
    bool caseSensitive = false,
  }) async {
    _ensureAndroid();

    _validateUri(parentUri);

    _validateName(name);

    final entries = await listFolder(parentUri);

    final expectedName = caseSensitive ? name : name.toLowerCase();

    return List<SafDocumentFile>.unmodifiable(
      entries.where((entry) {
        final entryName = caseSensitive ? entry.name : entry.name.toLowerCase();

        return entryName == expectedName;
      }),
    );
  }

  /// Returns a matching child when the result
  /// is unambiguous.
  static Future<SafDocumentFile?> findChildByName({
    required String parentUri,
    required String name,
    bool caseSensitive = false,
  }) async {
    final matches = await findChildrenByName(
      parentUri: parentUri,
      name: name,
      caseSensitive: caseSensitive,
    );

    if (matches.isEmpty) {
      return null;
    }

    if (matches.length > 1) {
      throw StateError(
        'Multiple documents have the name "$name". '
        'The destination is ambiguous.',
      );
    }

    return matches.single;
  }

  /// Checks whether a destination name is available.
  static Future<bool> isNameAvailable({
    required String parentUri,
    required String name,
  }) async {
    final matches = await findChildrenByName(
      parentUri: parentUri,
      name: name,
    );

    return matches.isEmpty;
  }

  /// Generates a currently available name for
  /// Keep Both conflict resolution.
  ///
  /// This method does not reserve the name.
  static Future<String> findAvailableName({
    required String parentUri,
    required String originalName,
    required bool isDirectory,
    bool forceSuffix = false,
  }) async {
    _ensureAndroid();

    _validateUri(parentUri);

    _validateName(originalName);

    final entries = await listFolder(parentUri);

    final existingNames =
        entries.map((entry) => entry.name.toLowerCase()).toSet();

    if (!forceSuffix &&
        !existingNames.contains(
          originalName.toLowerCase(),
        )) {
      return originalName;
    }

    String baseName = originalName;

    String extension = '';

    if (!isDirectory) {
      final dot = originalName.lastIndexOf('.');

      if (dot > 0) {
        baseName = originalName.substring(
          0,
          dot,
        );

        extension = originalName.substring(dot);
      }
    }

    for (int index = 1; index <= 10000; index++) {
      final candidate = '$baseName ($index)$extension';

      _validateName(candidate);

      if (!existingNames.contains(
        candidate.toLowerCase(),
      )) {
        return candidate;
      }
    }

    throw StateError(
      'Unable to generate an available '
      'destination name.',
    );
  }

  /// Checks whether a folder can currently be listed.
  ///
  /// Successful listing does not guarantee that
  /// the provider grants write access.
  static Future<void> ensureAccessibleFolder(
    String uri,
  ) async {
    _ensureAndroid();

    _validateUri(uri);

    await listFolder(uri);
  }

  /// Copies a selected document to temporary
  /// local storage.
  static Future<String> copyFileToCache(
    String uri,
    String destinationPath,
  ) async {
    _ensureAndroid();

    await _saf.copyToLocalFile(
      uri,
      destinationPath,
    );

    return destinationPath;
  }

  static void _validateUri(String value) {
    if (value.trim().isEmpty || value.contains('\u0000')) {
      throw ArgumentError(
        'Invalid document URI.',
      );
    }

    final uri = Uri.tryParse(value);

    if (uri == null ||
        uri.scheme != 'content' ||
        uri.authority.isEmpty ||
        uri.pathSegments.isEmpty) {
      throw ArgumentError(
        'A valid Android content URI is required.',
      );
    }
  }

  static void _validateName(String name) {
    if (name.trim().isEmpty ||
        name == '.' ||
        name == '..' ||
        name.contains('/') ||
        name.contains('\\') ||
        name.contains('\u0000')) {
      throw ArgumentError(
        'Invalid file or folder name.',
      );
    }
  }

  static void _ensureAndroid() {
    if (!Platform.isAndroid) {
      throw UnsupportedError(
        'This operation is only supported on Android.',
      );
    }
  }
}
