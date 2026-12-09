
import 'dart:io';

import 'operation_executor.dart';
import 'operation_models.dart';

class OperationPathUtils {
  OperationPathUtils._();

  static const String androidStorageRoot =
      '/storage/emulated/0';

  static String normalize(String path) {
    var normalized = File(path)
        .absolute
        .path
        .replaceAll('\\', '/');

    while (normalized.length > 1 &&
        normalized.endsWith('/') &&
        !RegExp(r'^[A-Za-z]:/$').hasMatch(normalized)) {
      normalized = normalized.substring(
        0,
        normalized.length - 1,
      );
    }

    if (Platform.isWindows) {
      normalized = normalized.toLowerCase();
    }

    return normalized;
  }

  static bool samePath(String first, String second) {
    return normalize(first) == normalize(second);
  }

  static bool isInside(String path, String parent) {
    final normalizedPath = normalize(path);
    final normalizedParent = normalize(parent);

    final prefix = normalizedParent.endsWith('/')
        ? normalizedParent
        : '$normalizedParent/';

    return normalizedPath.startsWith(prefix) &&
        normalizedPath != normalizedParent;
  }

  static String join(String parent, String name) {
    validateName(name);

    final separator = Platform.pathSeparator;

    if (parent.endsWith(separator)) {
      return '$parent$name';
    }

    return '$parent$separator$name';
  }

  static String basename(String path) {
    var normalized = path.replaceAll('\\', '/');

    while (normalized.length > 1 &&
        normalized.endsWith('/')) {
      normalized = normalized.substring(
        0,
        normalized.length - 1,
      );
    }

    return normalized.split('/').last;
  }

  static void validateName(String name) {
    if (name.trim().isEmpty) {
      throw const OperationValidationException(
        'File or folder name cannot be empty.',
      );
    }

    if (name == '.' || name == '..') {
      throw const OperationValidationException(
        'Invalid file or folder name.',
      );
    }

    if (name.contains(RegExp(r'[<>:"/\\|?*\x00-\x1F]'))) {
      throw const OperationValidationException(
        'The name contains invalid characters.',
      );
    }

    if (name.endsWith('.') || name.endsWith(' ')) {
      throw const OperationValidationException(
        'Names cannot end with a period or space.',
      );
    }

    final reserved = RegExp(
      r'^(CON|PRN|AUX|NUL|COM[1-9¹²³]|LPT[1-9¹²³])$',
      caseSensitive: false,
    );

    final baseName = name.split('.').first.trimRight();

    if (reserved.hasMatch(baseName)) {
      throw const OperationValidationException(
        'This name is reserved by the operating system.',
      );
    }
  }

  static void validatePath(
    String path,
    OperationBackend backend, {
    bool allowRoot = false,
  }) {
    if (path.trim().isEmpty ||
        path.contains('\u0000')) {
      throw const OperationValidationException(
        'Invalid filesystem path.',
      );
    }

    if (backend == OperationBackend.androidSaf) {
      throw const OperationValidationException(
        'SAF locations require the SAF executor.',
      );
    }

    if (backend == OperationBackend.windows &&
        !Platform.isWindows) {
      throw const OperationValidationException(
        'Windows operations require Windows.',
      );
    }

    if (backend == OperationBackend.androidSharedStorage &&
        !Platform.isAndroid) {
      throw const OperationValidationException(
        'Android storage operations require Android.',
      );
    }

    final raw = path.replaceAll('\\', '/');

    if (raw.split('/').any(
      (segment) => segment == '.' || segment == '..',
    )) {
      throw const OperationValidationException(
        'Relative path segments are not allowed.',
      );
    }

    if (backend == OperationBackend.windows) {
      if (!RegExp(r'^[A-Za-z]:/').hasMatch(raw)) {
        throw const OperationValidationException(
          'An absolute Windows drive path is required.',
        );
      }

      if (raw.substring(2).contains(':')) {
        throw const OperationValidationException(
          'Alternate data stream paths are not allowed.',
        );
      }

      if (!allowRoot &&
          RegExp(r'^[A-Za-z]:/+$').hasMatch(raw)) {
        throw const OperationValidationException(
          'Drive roots cannot be modified.',
        );
      }
    }

    if (backend == OperationBackend.androidSharedStorage) {
      if (!path.startsWith('/') ||
          path.contains('\\')) {
        throw const OperationValidationException(
          'An absolute Android storage path is required.',
        );
      }

      final normalized = normalize(path);
      final root = normalize(androidStorageRoot);

      if (normalized == root) {
        if (!allowRoot) {
          throw const OperationValidationException(
            'The internal storage root cannot be modified.',
          );
        }

        return;
      }

      if (!isInside(normalized, root)) {
        throw const OperationValidationException(
          'Path is outside accessible internal storage.',
        );
      }
    }
  }

  static Future<FileSystemEntityType> ensureSafeEntity(
    String path,
    OperationBackend backend, {
    bool allowRoot = false,
  }) async {
    validatePath(
      path,
      backend,
      allowRoot: allowRoot,
    );

    final type = await FileSystemEntity.type(
      path,
      followLinks: false,
    );

    if (type == FileSystemEntityType.notFound) {
      throw FileSystemException(
        'The selected item no longer exists.',
        path,
      );
    }

    if (type != FileSystemEntityType.file &&
        type != FileSystemEntityType.directory) {
      throw FileSystemException(
        'Unsupported filesystem item.',
        path,
      );
    }

    final entity = type == FileSystemEntityType.directory
        ? Directory(path)
        : File(path);

    final resolved = await entity.resolveSymbolicLinks();

    if (backend == OperationBackend.androidSharedStorage) {
      final resolvedRoot = await Directory(
        androidStorageRoot,
      ).resolveSymbolicLinks();

      final normalizedPath = normalize(path);
      final normalizedRoot = normalize(androidStorageRoot);

      final suffix = normalizedPath.substring(
        normalizedRoot.length,
      );

      final expected = '${normalize(resolvedRoot)}$suffix';

      if (!samePath(resolved, expected)) {
        throw FileSystemException(
          'Redirected storage paths are not supported.',
          path,
        );
      }
    } else if (!samePath(path, resolved)) {
      throw FileSystemException(
        'Redirected filesystem paths are not supported.',
        path,
      );
    }

    return type;
  }

  static Future<Directory> ensureDestination(
    String path,
    OperationBackend backend,
  ) async {
    final type = await ensureSafeEntity(
      path,
      backend,
      allowRoot: true,
    );

    if (type != FileSystemEntityType.directory) {
      throw FileSystemException(
        'The destination is not a folder.',
        path,
      );
    }

    return Directory(path);
  }

  static Future<void> validateTransferDestination({
    required String source,
    required String destinationFolder,
    required OperationBackend backend,
  }) async {
    final sourceType = await ensureSafeEntity(
      source,
      backend,
    );

    final destination = await ensureDestination(
      destinationFolder,
      backend,
    );

    final sourceEntity =
        sourceType == FileSystemEntityType.directory
            ? Directory(source)
            : File(source);

    final resolvedSource =
        await sourceEntity.resolveSymbolicLinks();

    final resolvedDestination =
        await destination.resolveSymbolicLinks();

    if (sourceType == FileSystemEntityType.directory &&
        (samePath(resolvedSource, resolvedDestination) ||
            isInside(
              resolvedDestination,
              resolvedSource,
            ))) {
      throw const OperationValidationException(
        'A folder cannot be transferred into itself '
        'or one of its subfolders.',
      );
    }

    final target = join(
      destination.path,
      basename(source),
    );

    if (samePath(source, target)) {
      throw const OperationValidationException(
        'The source and destination are identical.',
      );
    }
  }

  static List<OperationItem> removeNestedSelections(
    Iterable<OperationItem> items,
  ) {
    final unique = <String, OperationItem>{};

    for (final item in items) {
      unique.putIfAbsent(
        normalize(item.source),
        () => item,
      );
    }

    final sorted = unique.values.toList()
      ..sort(
        (a, b) => normalize(a.source).length.compareTo(
          normalize(b.source).length,
        ),
      );

    final selected = <OperationItem>[];

    for (final item in sorted) {
      final nested = selected.any(
        (parent) =>
            parent.isDirectory &&
            isInside(item.source, parent.source),
      );

      if (!nested) {
        selected.add(item);
      }
    }

    return List.unmodifiable(selected);
  }

  static Future<String> findAvailableName({
    required String destinationFolder,
    required String originalName,
    required bool isDirectory,
  }) async {
    validateName(originalName);

    final originalPath = join(
      destinationFolder,
      originalName,
    );

    if (await FileSystemEntity.type(
          originalPath,
          followLinks: false,
        ) ==
        FileSystemEntityType.notFound) {
      return originalPath;
    }

    String baseName = originalName;
    String extension = '';

    if (!isDirectory) {
      final dot = originalName.lastIndexOf('.');

      if (dot > 0) {
        baseName = originalName.substring(0, dot);
        extension = originalName.substring(dot);
      }
    }

    for (int index = 1; index <= 10000; index++) {
      final candidate = join(
        destinationFolder,
        '$baseName ($index)$extension',
      );

      final type = await FileSystemEntity.type(
        candidate,
        followLinks: false,
      );

      if (type == FileSystemEntityType.notFound) {
        return candidate;
      }
    }

    throw const OperationValidationException(
      'Unable to generate an available destination name.',
    );
  }
}
