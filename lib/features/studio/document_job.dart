import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:pdfrx/pdfrx.dart';

import '../files/android_storage_stats_service.dart';
import '../operations/direct_filesystem_executor.dart';
import '../operations/operation_controller.dart';
import '../operations/operation_executor.dart';
import '../operations/operation_manager.dart';
import '../operations/operation_models.dart';
import '../operations/operation_path_utils.dart';
import '../workspace/library.dart';
import 'formats.dart';
import 'office.dart';

typedef Producer = Future<Uint8List> Function(int index);
typedef _Path = OperationPathUtils;

abstract interface class ConversionWork {
  String get format;
  String get label;
  Future<void> validateSource();
  Future<void> write(
    File file,
    OperationController controller,
    void Function(String) progress,
  );
  Future<void> verify(File file);
}

class DocumentPlan {
  final List<String> targets, sources;
  final Producer? generate;
  final ConversionWork? conversion;
  final List<int>? pageCounts;
  final Entry? replace;
  DocumentPlan(
    this.targets,
    this.sources,
    this.generate, {
    this.pageCounts,
    this.replace,
    this.conversion,
  });
  Future<void> check() async {
    final task = conversion;
    if (task != null) {
      if (targets.length != 1 || sources.isEmpty)
        throw const FormatException('Invalid conversion plan.');
      await task.validateSource();
    }
    if (targets.isEmpty ||
        targets.length > 100 ||
        targets.map(_Path.normalize).toSet().length != targets.length)
      throw const FormatException('Invalid output list.');
    final folder = File(targets.first).parent.path;
    await _Path.ensureDestination(folder, localBackend);
    for (final path in targets) {
      _Path.validateName(_Path.basename(path));
      if (!_Path.samePath(folder, File(path).parent.path) ||
          sources.any((source) => _Path.samePath(source, path)) ||
          !(task == null ? ['pdf', 'txt', 'docx', 'pptx'] : [task.format])
              .contains(path.split('.').last.toLowerCase()))
        throw const FormatException(
          'Choose a new output name and a supported extension.',
        );
      if (replace != null) {
        if (targets.length != 1 || !_Path.samePath(path, replace!.path))
          throw const FormatException(
            'Replacement authorization does not match.',
          );
        await _Path.ensureSafeEntity(path, localBackend);
        final now = await Entry.read(path);
        if (now.folder ||
            now.modified != replace!.modified ||
            now.size != replace!.size)
          throw const FormatException('The destination changed. Save again.');
      } else if (await FileSystemEntity.type(path, followLinks: false) !=
          FileSystemEntityType.notFound) {
        throw const FormatException(
          'A file appeared at the destination. Save again.',
        );
      }
    }
  }
}

Future<void> verifyDocument(String path, {int? pages}) async {
  final ext = path.split('.').last.toLowerCase();
  if (ext == 'pdf') {
    await pdfrxFlutterInitialize();
    final doc = await PdfDocument.openFile(path);
    try {
      if (doc.isEncrypted ||
          doc.pages.isEmpty ||
          pages != null && doc.pages.length != pages)
        throw const FormatException('Unexpected PDF page count.');
    } finally {
      await doc.dispose();
    }
  } else if (ext == 'txt') {
    await readText(path);
  } else if ((await readOffice(path, ext)).blocks == null) {
    throw const FormatException('Office package validation failed.');
  }
}

class DocumentExecutor extends OperationExecutor {
  @override
  final OperationBackend backend;
  DocumentExecutor([this.backend = OperationBackend.document]);
  static final _plans = Expando<DocumentPlan>();
  // Consume the digest stream through its done event before reopening or
  // deleting the file. Windows can still have the last read handle open.
  static Future<Digest> _digest(File file) =>
      sha256.bind(file.openRead()).single;

  static Future<void> _empty(Directory work) async {
    try {
      await work.delete();
    } on FileSystemException {
      /* Preserve unexpected contents. */
    }
  }

  static Future<void> _clean(
    Directory work,
    List<File> owned,
    Map<String, Digest> digests,
  ) async {
    for (var attempt = 0; attempt < 4; attempt++) {
      try {
        await _Path.ensureDestination(work.path, localBackend);
        for (final file in owned) {
          final type = await FileSystemEntity.type(
            file.path,
            followLinks: false,
          );
          if (type != FileSystemEntityType.file) continue;
          await _Path.ensureSafeEntity(file.path, localBackend);
          final expected = digests[file.path];
          if (expected != null && await _digest(file) == expected) {
            await file.delete();
          }
        }
        // Never remove unexpected or modified entries.
        if (await work.list(followLinks: false).isEmpty) await work.delete();
        return;
      } on FileSystemException catch (error) {
        if (!Platform.isWindows ||
            !const {5, 32, 33, 145}.contains(error.osError?.errorCode) ||
            attempt == 3)
          return;
        await Future<void>.delayed(Duration(milliseconds: 25 << attempt));
      } on OperationValidationException {
        return;
      }
    }
  }

  static Future<String> submit(
    OperationManager manager,
    DocumentPlan plan,
  ) async {
    await plan.check();
    final folder = File(plan.targets.first).parent.path,
        id = manager.generateId();
    final converting = plan.conversion != null;
    final work = await Directory(folder)
        .createTemp(converting ? '.sv-convert-$id-' : '.sv-doc-$id-');
    final request = OperationRequest(
      id: id,
      backend: converting
          ? OperationBackend.conversion
          : OperationBackend.document,
      type: OperationType.copy,
      destination: folder,
      conflictPolicy: plan.replace == null
          ? OperationConflictPolicy.skip
          : OperationConflictPolicy.replace,
      items: [
        for (final path in plan.targets)
          OperationItem(
            source: _Path.join(work.path, _Path.basename(path)),
            name: _Path.basename(path),
            isDirectory: false,
          ),
      ],
    );
    _plans[request] = plan;
    void release() {
      if (manager.operationById(id)?.isTerminal == true ||
          _plans[request] == null) {
        manager.removeListener(release);
        if (_plans[request] != null) {
          _plans[request] = null;
          unawaited(_empty(work));
        }
      }
    }

    manager.addListener(release);
    try {
      return manager.enqueue(request);
    } catch (_) {
      manager.removeListener(release);
      _plans[request] = null;
      await _empty(work);
      rethrow;
    }
  }

  @override
  OperationCapabilities capabilitiesFor(OperationRequest request) =>
      const OperationCapabilities(
        supportsByteProgress: true,
        supportsCancellation: true,
      );
  @override
  Future<void> validate(OperationRequest request) async {
    final plan = _plans[request];
    if (plan == null)
      throw StateError('Reopen Document Studio to export again.');
    await plan.check();
    if (plan.conversion != null) {
      await DirectFilesystemExecutor(
        backend: localBackend,
        allowFolderReplacement: false,
      ).validate(
        OperationRequest(
          id: request.id,
          type: OperationType.copy,
          backend: localBackend,
          items: request.items,
          destination: request.destination,
        ),
      );
    }
  }

  @override
  Future<OperationResult> execute({
    required OperationRequest request,
    required OperationController controller,
    required OperationProgressCallback onProgress,
    required OperationConflictCallback onConflict,
  }) async {
    final plan = _plans[request]!;
    _plans[request] = null;
    final work = File(request.items.first.source).parent;
    final digests = <String, Digest>{};
    final owned = <File>[], outputs = <OperationItem>[];
    final watch = Stopwatch()..start();
    var retain = false, staged = 0;
    try {
      await _Path.ensureDestination(work.path, localBackend);
      if (!await work.list(followLinks: false).isEmpty)
        throw const FormatException('Staging directory changed.');
      AndroidStorageStats? disk;
      try {
        disk = await AndroidStorageStatsService.getStats();
      } catch (_) {
        /* The filesystem will enforce available space. */
      }
      for (final (i, item) in request.items.indexed) {
        await controller.checkpoint();
        onProgress(
          OperationProgress(
            totalItems: request.totalItems,
            currentItem:
                'Preparing ${i + 1} of ${request.totalItems} · ${item.name}',
            elapsed: watch.elapsed,
          ),
        );
        final task = plan.conversion;
        if (task != null) {
          final file = await File(item.source).create(exclusive: true);
          owned.add(file);
          try {
            await task.write(
              file,
              controller,
              (note) => onProgress(
                OperationProgress(
                  totalItems: 1,
                  currentItem: note,
                  elapsed: watch.elapsed,
                ),
              ),
            );
            await controller.checkpoint();
            await _Path.ensureSafeEntity(file.path, localBackend);
            final length = await file.length();
            if (length > 2147483648)
              throw const FormatException('Output exceeds 2 GiB.');
            if (disk != null &&
                (Platform.isAndroid ||
                    disk.volume != null &&
                        work.path.toLowerCase().startsWith(
                          disk.volume!.toLowerCase(),
                        )) &&
                disk.availableBytes < length * 2 + 1048576)
              throw const FormatException('Insufficient space to publish.');
            digests[file.path] = await _digest(file);
            await task.verify(file);
            outputs.add((await Entry.read(file.path)).item);
          } finally {
            if (!digests.containsKey(file.path) &&
                await FileSystemEntity.type(file.path, followLinks: false) ==
                    FileSystemEntityType.file) {
              await _Path.ensureSafeEntity(file.path, localBackend);
              digests[file.path] = await _digest(file);
            }
          }
          continue;
        }
        final bytes = await plan.generate!(i);
        await controller.checkpoint();
        staged += bytes.length;
        if (staged > 300 * 1048576 || bytes.length > 100 * 1048576)
          throw const FormatException(
            'Export exceeds the document size limit.',
          );
        if (disk != null &&
            (Platform.isAndroid ||
                disk.volume != null &&
                    work.path.toLowerCase().startsWith(
                      disk.volume!.toLowerCase(),
                    )) &&
            disk.availableBytes < staged * 2 + 1048576)
          throw const FormatException(
            'Insufficient free space for a verified copy.',
          );
        await _Path.ensureDestination(work.path, localBackend);
        final file = await File(item.source).create(exclusive: true);
        owned.add(file);
        final expected = sha256.convert(bytes);
        digests[file.path] = expected;
        await file.writeAsBytes(bytes, flush: true);
        await _Path.ensureSafeEntity(file.path, localBackend);
        if (await file.length() != bytes.length ||
            await _digest(file) != expected)
          throw const FormatException('The staged bytes did not match.');
        await verifyDocument(file.path, pages: plan.pageCounts?[i]);
        outputs.add((await Entry.read(file.path)).item);
      }
      await controller.checkpoint();
      for (final file in owned) {
        await controller.checkpoint();
        await _Path.ensureSafeEntity(file.path, localBackend);
        if (await _digest(file) != digests[file.path])
          throw const FormatException(
            'Staged document changed before publication.',
          );
      }
      await plan.check();
      final publish = OperationRequest(
        id: request.id,
        type: OperationType.copy,
        backend: localBackend,
        items: outputs,
        destination: request.destination,
        conflictPolicy: request.conflictPolicy,
      );
      retain = true;
      final result =
          await DirectFilesystemExecutor(
            backend: localBackend,
            allowFolderReplacement: false,
          ).execute(
            request: publish,
            controller: controller,
            onProgress: onProgress,
            onConflict: onConflict,
          );
      retain = result.requiresRecovery;
      return result;
    } on OperationCancelledException {
      return OperationResult(cancelled: true);
    } catch (error) {
      if (retain) rethrow;
      return OperationResult(
        failures: [
          for (final item in request.items)
            OperationFailure(
              source: item.source,
              name: item.name,
              message: error is FormatException
                  ? error.message
                  : plan.conversion != null
                  ? 'Conversion failed. Check the file, target format and free space.'
                  : 'Document generation or verification failed. Check storage and permissions.',
            ),
        ],
      );
    } finally {
      if (!retain) await _clean(work, owned, digests);
    }
  }
}

// Require every document permission defined by the applicable standard handler.
bool permitsUnprotectedCopy(PdfPermissions? value) {
  if (value == null ||
      value.securityHandlerRevision < 2 ||
      value.securityHandlerRevision > 6)
    return false;
  final requiredBits = value.securityHandlerRevision == 2 ? 0x3c : 0xf3c;
  return value.permissions & requiredBits == requiredBits;
}
