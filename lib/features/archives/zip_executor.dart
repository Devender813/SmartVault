import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive_io.dart';

import '../operations/direct_filesystem_executor.dart';
import '../operations/operation_controller.dart';
import '../operations/operation_executor.dart';
import '../operations/operation_manager.dart';
import '../operations/operation_models.dart';
import '../workspace/library.dart';
import 'zip_service.dart';

class ZipExecutor extends OperationExecutor {
  @override
  final OperationBackend backend;
  ZipExecutor(this.backend);
  // The plan, including any password, lives only until execution or cancellation.
  static final _plans = Expando<ZipPlan>();
  static Future<String> submit(
    OperationManager manager,
    ZipPlan plan,
    String destination,
    List<OperationItem> items,
    OperationConflictPolicy policy,
  ) async {
    await ZipPath.ensureDestination(destination, localBackend);
    if (plan.output != null) ZipPath.validateName(plan.output!);
    final id = manager.generateId();
    await _validateSources(plan, destination, id);
    if (items.isEmpty) throw StateError('No items selected');
    for (final item in items) {
      ZipPath.validateName(item.name);
    }
    final work = await Directory(destination).createTemp('.sv-zip-$id-');
    final targets = plan.create
        ? [
            OperationItem(
              source: ZipPath.join(work.path, plan.output!),
              name: plan.output!,
              isDirectory: false,
              sizeBytes: items.any((e) => e.sizeBytes == null)
                  ? null
                  : items.fold<int>(0, (n, e) => n + e.sizeBytes!),
            ),
          ]
        : [
            for (final e in items)
              OperationItem(
                source: ZipPath.join(work.path, e.name),
                name: e.name,
                isDirectory: e.isDirectory,
                sizeBytes: e.sizeBytes,
              ),
          ];
    final request = OperationRequest(
      id: id,
      type: OperationType.copy,
      backend: plan.create
          ? OperationBackend.zipCreate
          : OperationBackend.zipExtract,
      items: targets,
      destination: destination,
      newName: plan.output,
      conflictPolicy: policy,
    );
    _plans[request] = plan;
    void release() {
      final current = manager.operationById(id);
      if (current?.isTerminal == true || _plans[request] == null) {
        manager.removeListener(release);
        if (_plans[request] != null) {
          _plans[request] = null;
          unawaited(removeEmpty(work));
        }
      }
    }

    manager.addListener(release);
    try {
      return manager.enqueue(request);
    } catch (_) {
      manager.removeListener(release);
      _plans[request] = null;
      await removeEmpty(work);
      rethrow;
    }
  }

  static Future<void> removeEmpty(Directory work) async {
    try {
      await work.delete();
    } on FileSystemException {
      /* Keep non-empty or inaccessible staging for inspection. */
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
    if (plan == null ||
        request.destination == null ||
        plan.sources.isEmpty ||
        plan.create != (backend == OperationBackend.zipCreate))
      throw StateError('Reopen the ZIP dialog to start a new operation.');
    await _validateSources(plan, request.destination!, request.id);
  }

  static Future<void> _validateSources(
    ZipPlan plan,
    String destination,
    String id,
  ) async {
    await ZipPath.ensureDestination(destination, localBackend);
    final items = <OperationItem>[];
    for (final path in plan.sources) {
      if (ZipPath.samePath(destination, path) ||
          ZipPath.isInside(destination, path))
        throw StateError('Choose a destination outside the selected folder.');
      await ZipPath.ensureSafeEntity(path, localBackend);
      items.add((await Entry.read(path)).item);
    }
    await DirectFilesystemExecutor(backend: localBackend).validate(
      OperationRequest(
        id: id,
        type: OperationType.copy,
        backend: localBackend,
        items: items,
        destination: destination,
      ),
    );
    if (plan.output != null) ZipPath.validateName(plan.output!);
  }

  static Future<void> _process(
    ZipPlan plan,
    String work,
    String stage,
    SendPort port,
  ) => Isolate.run(() {
    final stop = File(ZipPath.join(work, '.sv-stop'));
    void check() {
      if (stop.existsSync()) throw const OperationCancelledException();
    }

    final clock = Stopwatch()..start();
    void progress(int bytes, int count, String name) {
      if (clock.elapsedMilliseconds >= 120 || count == 1) {
        port.send((bytes, count, name));
        clock.reset();
      }
    }

    if (plan.create) {
      ZipService.create(
        plan,
        Directory(stage),
        check: check,
        progress: progress,
      );
    } else {
      ZipService.extract(
        plan,
        Directory(stage),
        check: check,
        progress: progress,
      );
    }
  });
  @override
  Future<OperationResult> execute({
    required OperationRequest request,
    required OperationController controller,
    required OperationProgressCallback onProgress,
    required OperationConflictCallback onConflict,
  }) async {
    final plan = _plans[request]!;
    _plans[request] = null;
    final destination = request.destination!;
    final work = File(request.items.first.source).parent;
    await ZipPath.ensureDestination(work.path, localBackend);
    if (!await work.list(followLinks: false).isEmpty)
      throw StateError('Staging folder changed before execution.');
    bool retain = false;
    try {
      await ZipPath.ensureDestination(work.path, localBackend);
      final stage = plan.output != null && !plan.create
          ? await Directory(ZipPath.join(work.path, plan.output!)).create()
          : work;
      final events = ReceivePort();
      final watch = Stopwatch()..start();
      final total = request.items.fold<int>(
        0,
        (n, item) => n + (item.sizeBytes ?? 0),
      );
      events.listen((event) {
        final (bytes, count, name) = event as (int, int, String);
        onProgress(
          OperationProgress(
            processedBytes: bytes,
            totalBytes: total > 0 ? total : null,
            bytesPerSecond: bytes * 1000 / (watch.elapsedMilliseconds + 1),
            totalItems: request.totalItems,
            currentItem: '$count processed · $name',
            elapsed: watch.elapsed,
          ),
        );
      });
      final timer = Timer.periodic(const Duration(milliseconds: 200), (timer) {
        if (controller.isCancelled) {
          timer.cancel();
          try {
            File(ZipPath.join(work.path, '.sv-stop'))
                .createSync(exclusive: true);
          } on FileSystemException {
            /* The controller also guards publication. */
          }
        }
      });
      try {
        await controller.checkpoint();
        await _process(plan, work.path, stage.path, events.sendPort);
      } on ArchivePasswordException {
        throw StateError(
          'Incorrect ZIP password. Reopen the archive and retry.',
        );
      } on ArchiveMacException {
        throw StateError(
          'ZIP authentication failed. Check the password and file integrity.',
        );
      } finally {
        timer.cancel();
        events.close();
      }
      await controller.checkpoint();
      final outputs = <OperationItem>[];
      await for (final entity in work.list(followLinks: false)) {
        final item = await Entry.read(entity.path);
        final target = ZipPath.join(destination, item.name);
        if (plan.sources.any((source) => ZipPath.pathsOverlap(target, source)))
          throw StateError(
            'Output would overwrite a source. Choose a new name or folder.',
          );
        if (item.folder &&
            await Directory(target).exists() &&
            request.conflictPolicy == OperationConflictPolicy.replace)
          throw StateError(
            'Folder replacement is blocked. Choose Keep both or Skip.',
          );
        outputs.add(item.item);
      }
      if (outputs.length != request.totalItems ||
          outputs.any(
            (output) => !request.items.any(
              (e) =>
                  e.source == output.source &&
                  e.isDirectory == output.isDirectory,
            ),
          ))
        throw StateError('ZIP contents changed. Inspect the archive again.');
      final publish = OperationRequest(
        id: request.id,
        backend: localBackend,
        type: OperationType.copy,
        items: outputs,
        destination: destination,
        conflictPolicy: request.conflictPolicy,
      );
      final direct = DirectFilesystemExecutor(
        backend: localBackend,
        allowFolderReplacement: false,
      );
      await controller.checkpoint();
      retain = true;
      final result = await direct.execute(
        request: publish,
        controller: controller,
        onProgress: (p) => onProgress(
          OperationProgress(
            totalItems: request.totalItems,
            processedBytes: p.processedBytes,
            totalBytes: p.totalBytes,
            bytesPerSecond: p.bytesPerSecond,
            elapsed: watch.elapsed,
            currentItem: 'Publishing · ${p.currentItem ?? ''}',
            completedItems: plan.create ? 0 : p.completedItems,
          ),
        ),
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
              message: error.toString(),
            ),
        ],
      );
    } finally {
      if (!retain &&
          await FileSystemEntity.type(work.path, followLinks: false) ==
              FileSystemEntityType.directory) {
        await ZipPath.ensureDestination(work.path, localBackend);
        await work.delete(recursive: true);
      }
    }
  }
}
