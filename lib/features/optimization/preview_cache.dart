import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../operations/operation_controller.dart';
import '../operations/operation_executor.dart';
import '../operations/operation_models.dart';
import 'finder.dart';
import '../operations/operation_recovery_journal.dart';
import '../workspace/library.dart';

// Only an exact file fingerprint recorded after a closed preview failed
// disposal is eligible. Never infer ownership from a filename prefix alone.
class PreviewCache extends OperationExecutor {
  static const prefix = 'preview.closed.v1.';
  static Future<Directory> create() async {
    final root = Directory(
      await (await getTemporaryDirectory()).resolveSymbolicLinks(),
    );
    return root.createTemp('sv-preview-');
  }

  static Future<String> fingerprint(String path) async {
    final root = await (await getTemporaryDirectory()).resolveSymbolicLinks();
    final file = File(path);
    if (!PathRules.isInside(path, root) ||
        !PathRules.samePath(await file.resolveSymbolicLinks(), path) ||
        await FileSystemEntity.type(path, followLinks: false) !=
            FileSystemEntityType.file)
      throw StateError('Invalid preview path');
    final relative = PathRules.normalize(path)
        .substring(PathRules.normalize(root).length)
        .split('/')
        .where((v) => v.isNotEmpty)
        .toList();
    if (relative.length < 2 ||
        !RegExp(r'^sv-preview-[a-zA-Z0-9_-]+$').hasMatch(relative.first) ||
        relative.any((v) => v == '.' || v == '..'))
      throw StateError('Not an owned preview');
    final stat = await file.stat();
    if (stat.size > 8388608) throw StateError('Oversized preview');
    final hash = await sha256.bind(file.openRead(0, stat.size)).single;
    return '${stat.size}:${stat.modified.microsecondsSinceEpoch}:$hash';
  }

  static Future<void> release(String path, String token) async {
    try {
      if (await fingerprint(path) != token) return;
      await File(path).delete();
    } on FileSystemException {
      if (await File(path).exists())
        await (await SharedPreferences.getInstance()).setString(
          '$prefix$path',
          token,
        );
    }
  }

  static Future<List<ScanFile>> available(SharedPreferences prefs) async {
    final files = <ScanFile>[];
    for (final key in prefs.getKeys().where((k) => k.startsWith(prefix))) {
      final path = key.substring(prefix.length);
      try {
        if (await fingerprint(path) == prefs.getString(key))
          files.add(await ScanFile.inspect(path));
      } catch (_) {
        continue;
      }
    }
    return files;
  }

  @override
  OperationBackend get backend => OperationBackend.previewCache;
  @override
  OperationCapabilities capabilitiesFor(OperationRequest request) =>
      const OperationCapabilities(supportsCancellation: true);
  @override
  Future<void> validate(OperationRequest request) async {
    if (!request.reviewedCleanup ||
        request.type != OperationType.delete ||
        request.items.length != 1 ||
        request.items.single.isDirectory)
      throw StateError('Only one closed preview is allowed');
  }

  @override
  Future<OperationResult> execute({
    required OperationRequest request,
    required OperationController controller,
    required OperationProgressCallback onProgress,
    required OperationConflictCallback onConflict,
  }) async {
    await validate(request);
    final path = request.items.single.source, key = '$prefix$path';
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString(key);
    if (token == null || await fingerprint(path) != token)
      throw StateError('Closed preview changed or unavailable');
    final journal = OperationRecoveryJournal.instance;
    if (!journal.isInitialized ||
        journal.isWriteBlocked ||
        covered(path, Library(prefs).favorites.map((b) => b.path)) ||
        journal.pendingRecords.any(
          (r) => covered(
            path,
            [
              r.sourcePath,
              r.destinationPath,
              r.stagingPath,
              r.workspacePath,
              r.backupPath,
              r.sourceQuarantinePath,
              r.sourceWorkspacePath,
            ].whereType<String>(),
          ),
        )) {
      throw StateError('This preview is protected');
    }
    if (controller.isCancelled) return OperationResult(cancelled: true);
    await File(path).delete();
    await prefs.remove(key);
    return OperationResult(successfulItems: 1);
  }
}
