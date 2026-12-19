import 'dart:io';

import 'operation_controller.dart';
import 'operation_models.dart';
import 'operation_path_utils.dart';

typedef VerificationProgressCallback = void Function(
  int verifiedBytes,
  String currentItem,
);

class OperationVerificationException implements Exception {
  final String message;
  final String? path;

  const OperationVerificationException(
    this.message, {
    this.path,
  });

  @override
  String toString() {
    if (path == null) return message;

    return '$message Path: $path';
  }
}

class OperationVerificationResult {
  final int verifiedBytes;
  final int verifiedFiles;
  final int verifiedFolders;

  const OperationVerificationResult({
    required this.verifiedBytes,
    required this.verifiedFiles,
    required this.verifiedFolders,
  });
}

class OperationVerificationService {
  OperationVerificationService._();

  static const int chunkSize = 1024 * 1024;

  static Future<OperationVerificationResult> verify({
    required String sourcePath,
    required String destinationPath,
    required OperationBackend backend,
    required OperationController controller,
    VerificationProgressCallback? onProgress,
  }) async {
    await controller.checkpoint();

    if (OperationPathUtils.samePath(
      sourcePath,
      destinationPath,
    )) {
      throw const OperationVerificationException(
        'Source and destination cannot be identical.',
      );
    }

    final state = _VerificationState();

    await _verifyEntity(
      sourcePath: sourcePath,
      destinationPath: destinationPath,
      backend: backend,
      controller: controller,
      state: state,
      onProgress: onProgress,
    );

    await controller.checkpoint();

    return OperationVerificationResult(
      verifiedBytes: state.verifiedBytes,
      verifiedFiles: state.verifiedFiles,
      verifiedFolders: state.verifiedFolders,
    );
  }

  static Future<void> _verifyEntity({
    required String sourcePath,
    required String destinationPath,
    required OperationBackend backend,
    required OperationController controller,
    required _VerificationState state,
    VerificationProgressCallback? onProgress,
  }) async {
    await controller.checkpoint();

    final sourceType = await OperationPathUtils.ensureSafeEntity(
      sourcePath,
      backend,
    );

    final destinationType = await OperationPathUtils.ensureSafeEntity(
      destinationPath,
      backend,
    );

    if (sourceType != destinationType) {
      throw OperationVerificationException(
        'Source and destination types do not match.',
        path: destinationPath,
      );
    }

    if (sourceType == FileSystemEntityType.file) {
      await _verifyFile(
        source: File(sourcePath),
        destination: File(destinationPath),
        controller: controller,
        state: state,
        onProgress: onProgress,
      );

      return;
    }

    if (sourceType == FileSystemEntityType.directory) {
      await _verifyFolder(
        source: Directory(sourcePath),
        destination: Directory(destinationPath),
        backend: backend,
        controller: controller,
        state: state,
        onProgress: onProgress,
      );

      return;
    }

    throw OperationVerificationException(
      'Unsupported filesystem entity.',
      path: sourcePath,
    );
  }

  static Future<void> _verifyFile({
    required File source,
    required File destination,
    required OperationController controller,
    required _VerificationState state,
    VerificationProgressCallback? onProgress,
  }) async {
    await controller.checkpoint();

    final sourceBefore = await source.stat();
    final destinationBefore = await destination.stat();

    if (sourceBefore.type != FileSystemEntityType.file ||
        destinationBefore.type != FileSystemEntityType.file) {
      throw OperationVerificationException(
        'A file is no longer available.',
        path: source.path,
      );
    }

    if (sourceBefore.size != destinationBefore.size) {
      throw OperationVerificationException(
        'File sizes do not match.',
        path: destination.path,
      );
    }

    RandomAccessFile? sourceHandle;
    RandomAccessFile? destinationHandle;

    int comparedBytes = 0;

    try {
      sourceHandle = await source.open(
        mode: FileMode.read,
      );

      destinationHandle = await destination.open(
        mode: FileMode.read,
      );

      while (comparedBytes < sourceBefore.size) {
        await controller.checkpoint();

        final remaining = sourceBefore.size - comparedBytes;

        final requestedBytes = remaining < chunkSize ? remaining : chunkSize;

        final sourceBytes = await sourceHandle.read(
          requestedBytes,
        );

        final destinationBytes = await destinationHandle.read(
          requestedBytes,
        );

        if (sourceBytes.length != requestedBytes ||
            destinationBytes.length != requestedBytes) {
          throw OperationVerificationException(
            'Unexpected end of file during verification.',
            path: destination.path,
          );
        }

        for (int index = 0; index < sourceBytes.length; index++) {
          if (sourceBytes[index] != destinationBytes[index]) {
            throw OperationVerificationException(
              'File contents do not match.',
              path: destination.path,
            );
          }
        }

        comparedBytes += sourceBytes.length;
        state.verifiedBytes += sourceBytes.length;

        onProgress?.call(
          state.verifiedBytes,
          source.path,
        );
      }

      final sourceExtra = await sourceHandle.read(1);
      final destinationExtra = await destinationHandle.read(1);

      if (sourceExtra.isNotEmpty || destinationExtra.isNotEmpty) {
        throw OperationVerificationException(
          'File size changed during verification.',
          path: source.path,
        );
      }

      await controller.checkpoint();

      final sourceAfter = await source.stat();
      final destinationAfter = await destination.stat();

      _ensureUnchanged(
        before: sourceBefore,
        after: sourceAfter,
        path: source.path,
      );

      _ensureUnchanged(
        before: destinationBefore,
        after: destinationAfter,
        path: destination.path,
      );

      state.verifiedFiles++;
    } finally {
      if (sourceHandle != null) {
        try {
          await sourceHandle.close();
        } catch (_) {
          // Continue closing the destination handle.
        }
      }

      if (destinationHandle != null) {
        try {
          await destinationHandle.close();
        } catch (_) {
          // No file contents are modified here.
        }
      }
    }
  }

  static Future<void> _verifyFolder({
    required Directory source,
    required Directory destination,
    required OperationBackend backend,
    required OperationController controller,
    required _VerificationState state,
    VerificationProgressCallback? onProgress,
  }) async {
    await controller.checkpoint();

    final sourceBefore = await source.stat();
    final destinationBefore = await destination.stat();

    final sourceEntries = await _readDirectory(
      directory: source,
      backend: backend,
      controller: controller,
    );

    final destinationEntries = await _readDirectory(
      directory: destination,
      backend: backend,
      controller: controller,
    );

    _ensureMatchingEntries(
      sourceEntries,
      destinationEntries,
      destination.path,
    );

    for (final entry in sourceEntries.entries) {
      await controller.checkpoint();

      final destinationEntry = destinationEntries[entry.key]!;

      await _verifyEntity(
        sourcePath: entry.value.path,
        destinationPath: destinationEntry.path,
        backend: backend,
        controller: controller,
        state: state,
        onProgress: onProgress,
      );
    }

    final sourceAfterEntries = await _readDirectory(
      directory: source,
      backend: backend,
      controller: controller,
    );

    final destinationAfterEntries = await _readDirectory(
      directory: destination,
      backend: backend,
      controller: controller,
    );

    _ensureMatchingEntries(
      sourceEntries,
      sourceAfterEntries,
      source.path,
    );

    _ensureMatchingEntries(
      destinationEntries,
      destinationAfterEntries,
      destination.path,
    );

    _ensureUnchanged(
      before: sourceBefore,
      after: await source.stat(),
      path: source.path,
    );

    _ensureUnchanged(
      before: destinationBefore,
      after: await destination.stat(),
      path: destination.path,
    );

    state.verifiedFolders++;
  }

  static Future<Map<String, _VerificationEntry>> _readDirectory({
    required Directory directory,
    required OperationBackend backend,
    required OperationController controller,
  }) async {
    await controller.checkpoint();

    final type = await OperationPathUtils.ensureSafeEntity(
      directory.path,
      backend,
    );

    if (type != FileSystemEntityType.directory) {
      throw OperationVerificationException(
        'Expected a directory.',
        path: directory.path,
      );
    }

    final entries = <String, _VerificationEntry>{};

    await for (final entity in directory.list(
      recursive: false,
      followLinks: false,
    )) {
      await controller.checkpoint();

      final entityType = await OperationPathUtils.ensureSafeEntity(
        entity.path,
        backend,
      );

      final name = OperationPathUtils.basename(
        entity.path,
      );

      final key = Platform.isWindows ? name.toLowerCase() : name;

      if (entries.containsKey(key)) {
        throw OperationVerificationException(
          'Duplicate directory entry detected.',
          path: entity.path,
        );
      }

      entries[key] = _VerificationEntry(
        path: entity.path,
        type: entityType,
      );
    }

    return entries;
  }

  static void _ensureMatchingEntries(
    Map<String, _VerificationEntry> expected,
    Map<String, _VerificationEntry> actual,
    String path,
  ) {
    if (expected.length != actual.length) {
      throw OperationVerificationException(
        'Directory item counts do not match.',
        path: path,
      );
    }

    for (final entry in expected.entries) {
      final matching = actual[entry.key];

      if (matching == null || matching.type != entry.value.type) {
        throw OperationVerificationException(
          'Directory contents do not match.',
          path: path,
        );
      }
    }
  }

  static void _ensureUnchanged({
    required FileStat before,
    required FileStat after,
    required String path,
  }) {
    if (before.type != after.type ||
        before.size != after.size ||
        before.modified != after.modified ||
        before.changed != after.changed) {
      throw OperationVerificationException(
        'The item changed during verification.',
        path: path,
      );
    }
  }
}

class _VerificationEntry {
  final String path;
  final FileSystemEntityType type;

  const _VerificationEntry({
    required this.path,
    required this.type,
  });
}

class _VerificationState {
  int verifiedBytes = 0;
  int verifiedFiles = 0;
  int verifiedFolders = 0;
}
