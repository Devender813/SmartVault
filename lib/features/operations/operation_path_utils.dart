import 'dart:io';

import 'operation_executor.dart';
import 'operation_models.dart';

class OperationPathUtils {
  OperationPathUtils._();

  static const String androidStorageRoot = '/storage/emulated/0';

  static String normalize(String path) {
    var normalized = File(path).absolute.path.replaceAll('\\', '/');

    normalized = normalized.replaceAll(
      RegExp(r'/+'),
      '/',
    );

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

  static bool samePath(
    String first,
    String second,
  ) {
    return normalize(first) == normalize(second);
  }

  static bool isInside(
    String path,
    String parent,
  ) {
    final normalizedPath = normalize(path);

    final normalizedParent = normalize(parent);

    final prefix = normalizedParent.endsWith('/')
        ? normalizedParent
        : '$normalizedParent/';

    return normalizedPath.startsWith(prefix) &&
        normalizedPath != normalizedParent;
  }

  static bool pathsOverlap(
    String first,
    String second,
  ) {
    return samePath(first, second) ||
        isInside(first, second) ||
        isInside(second, first);
  }

  static String join(
    String parent,
    String name,
  ) {
    validateName(name);

    final separator = Platform.pathSeparator;

    if (parent.endsWith(separator) || parent.endsWith('/')) {
      return '$parent$name';
    }

    return '$parent$separator$name';
  }

  static String basename(String path) {
    var normalized = path.replaceAll('\\', '/');

    while (normalized.length > 1 && normalized.endsWith('/')) {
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

    if (name.contains(
      RegExp(r'[<>:"/\\|?*\x00-\x1F]'),
    )) {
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
    if (path.trim().isEmpty || path.contains('\u0000')) {
      throw const OperationValidationException(
        'Invalid filesystem path.',
      );
    }

    if (backend == OperationBackend.androidSaf) {
      throw const OperationValidationException(
        'SAF locations require the SAF executor.',
      );
    }

    if (backend == OperationBackend.windows && !Platform.isWindows) {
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

      if (!allowRoot && RegExp(r'^[A-Za-z]:/+$').hasMatch(raw)) {
        throw const OperationValidationException(
          'Drive roots cannot be modified.',
        );
      }

      final segments = raw.substring(3).split('/');

      for (final segment in segments) {
        if (segment.isEmpty) {
          continue;
        }

        validateName(segment);
      }
    }

    if (backend == OperationBackend.androidSharedStorage) {
      if (!path.startsWith('/') || path.contains('\\')) {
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

    final entity =
        type == FileSystemEntityType.directory ? Directory(path) : File(path);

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

  // Validates the destination folder independently
  // of the final destination item name.
  //
  // This allows the conflict resolver to generate
  // a different name for same-folder copies.
  static Future<void> validateTransferFolder({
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

    final sourceEntity = sourceType == FileSystemEntityType.directory
        ? Directory(source)
        : File(source);

    final resolvedSource = await sourceEntity.resolveSymbolicLinks();

    final resolvedDestination = await destination.resolveSymbolicLinks();

    if (sourceType == FileSystemEntityType.directory &&
        (samePath(
              resolvedSource,
              resolvedDestination,
            ) ||
            isInside(
              resolvedDestination,
              resolvedSource,
            ))) {
      throw const OperationValidationException(
        'A folder cannot be transferred into itself '
        'or one of its subfolders.',
      );
    }
  }

  // Validates the actual final destination.
  //
  // Existing callers retain their original behavior
  // unless they provide a different destinationName.
  static Future<void> validateTransferDestination({
    required String source,
    required String destinationFolder,
    required OperationBackend backend,
    String? destinationName,
  }) async {
    await validateTransferFolder(
      source: source,
      destinationFolder: destinationFolder,
      backend: backend,
    );

    final name = destinationName ?? basename(source);

    validateName(name);

    final target = join(
      destinationFolder,
      name,
    );

    validatePath(
      target,
      backend,
    );

    if (samePath(source, target)) {
      throw const OperationValidationException(
        'The source and destination are identical. '
        'Choose a different name or use Keep Both.',
      );
    }

    if (isInside(target, source)) {
      throw const OperationValidationException(
        'The destination is inside the source.',
      );
    }

    if (isInside(source, target)) {
      throw const OperationValidationException(
        'The destination contains the source. '
        'Replacing it could destroy the original item.',
      );
    }

    final existingType = await FileSystemEntity.type(
      target,
      followLinks: false,
    );

    if (existingType != FileSystemEntityType.notFound) {
      await ensureSafeEntity(
        target,
        backend,
      );

      final sourceType = await ensureSafeEntity(
        source,
        backend,
      );

      final sourceEntity = sourceType == FileSystemEntityType.directory
          ? Directory(source)
          : File(source);

      final targetEntity = existingType == FileSystemEntityType.directory
          ? Directory(target)
          : File(target);

      final resolvedSource = await sourceEntity.resolveSymbolicLinks();

      final resolvedTarget = await targetEntity.resolveSymbolicLinks();

      if (pathsOverlap(
        resolvedSource,
        resolvedTarget,
      )) {
        throw const OperationValidationException(
          'The resolved source and destination overlap.',
        );
      }
    }
  }

  static Future<void> validateTransferTarget({
    required String source,
    required String destinationPath,
    required OperationBackend backend,
  }) async {
    validatePath(
      destinationPath,
      backend,
    );

    await validateTransferDestination(
      source: source,
      destinationFolder: Directory(destinationPath).parent.path,
      destinationName: basename(destinationPath),
      backend: backend,
    );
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
            isInside(
              item.source,
              parent.source,
            ),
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
    String? excludedPath,
    bool forceSuffix = false,
  }) async {
    validateName(originalName);

    Future<bool> isAvailable(String path) async {
      if (excludedPath != null && samePath(path, excludedPath)) {
        return false;
      }

      final type = await FileSystemEntity.type(
        path,
        followLinks: false,
      );

      return type == FileSystemEntityType.notFound;
    }

    final originalPath = join(
      destinationFolder,
      originalName,
    );

    if (!forceSuffix && await isAvailable(originalPath)) {
      return originalPath;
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
      final candidate = join(
        destinationFolder,
        '$baseName ($index)$extension',
      );

      if (await isAvailable(candidate)) {
        return candidate;
      }
    }

    throw const OperationValidationException(
      'Unable to generate an available destination name.',
    );
  }
}
