import 'dart:convert';
import 'dart:isolate';

import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../operations/operation_controller.dart';
import '../operations/operation_executor.dart';
import '../operations/operation_manager.dart';
import '../operations/operation_models.dart';
import '../operations/operation_recovery_journal.dart';
import 'finder.dart';

class ScanJob extends OperationExecutor {
  static const historyKey = 'optimization.history.1';
  static String? id;
  static ScanOptions? options;
  static Inventory? result;
  static ScanStats? live;
  static String? warning;

  static bool active(OperationManager manager) =>
      id != null && manager.operationById(id!)?.isTerminal == false;
  static String submit(OperationManager manager, ScanOptions plan) {
    if (active(manager) || plan.roots.isEmpty || plan.kinds.isEmpty)
      throw StateError(
        'Choose accessible folders and categories or wait for the current scan.',
      );
    final key = manager.generateId();
    final request = OperationRequest(
      id: key,
      type: OperationType.scan,
      backend: OperationBackend.storageScan,
      items: [
        for (final path in plan.roots)
          OperationItem(source: path, name: path, isDirectory: true),
      ],
    );
    options = plan;
    id = key;
    live = ScanStats();
    warning = null;
    result = null;
    return manager.enqueue(request);
  }

  @override
  OperationBackend get backend => OperationBackend.storageScan;
  @override
  OperationCapabilities capabilitiesFor(OperationRequest request) =>
      const OperationCapabilities(
        supportsCancellation: true,
        supportsPause: true,
        supportsByteProgress: true,
      );
  @override
  Future<void> validate(OperationRequest request) async {
    if (request.id != id ||
        options == null ||
        request.type != OperationType.scan)
      throw StateError('Start a new scan');
  }

  static Future<Inventory> worker(ScanOptions plan, SendPort send) =>
      Isolate.run(() async {
        final clock = Stopwatch()..start();
        final tick = Stopwatch()..start();
        late DuplicateFinder engine;
        Future<void> pulse({bool force = false}) async {
          if (!force && tick.elapsedMilliseconds < 150) return;
          clock.stop();
          final port = ReceivePort();
          try {
            engine.data.stats.elapsed = clock.elapsed;
            send.send((engine.data.stats, port.sendPort));
            if (await port.first != true)
              throw const OperationCancelledException();
          } finally {
            port.close();
          }
          tick.reset();
          clock.start();
        }

        engine = DuplicateFinder(plan, () => pulse());
        final inventory = await engine.run();
        await pulse(force: true);
        return inventory;
      });

  static Future<void> remember(ScanOptions plan, String status) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final rows = prefs.getStringList(historyKey) ?? [];
      final stats = live!;
      final saved = await prefs.setStringList(historyKey, [
        jsonEncode({
          'date': DateTime.now().toIso8601String(),
          'paths': plan.roots,
          'status': status,
          'files': stats.files,
          'groups': stats.groups,
          'potential': stats.savings,
          'reclaimed': null,
        }),
        ...rows.take(29),
      ]);
      if (!saved) warning = "Scan summary could not be saved.";
    } catch (_) {
      warning = 'Scan summary could not be saved.';
    }
  }

  @override
  Future<OperationResult> execute({
    required OperationRequest request,
    required OperationController controller,
    required OperationProgressCallback onProgress,
    required OperationConflictCallback onConflict,
  }) async {
    final plan = options!;
    final events = ReceivePort();
    String status = 'Failed';
    events.listen((message) async {
      final (stats, reply) = message as (ScanStats, SendPort);
      bool proceed = false;
      try {
        live = stats;
        onProgress(
          OperationProgress(
            totalItems: request.totalItems,
            currentItem: '${stats.description} · ${stats.path}',
            elapsed: stats.elapsed,
            processedBytes: stats.hashed,
            bytesPerSecond: stats.speed,
            totalBytes: stats.toHash > 0 ? stats.toHash : null,
          ),
        );
        await controller.checkpoint();
        proceed = true;
      } on OperationCancelledException {
        proceed = false;
      } finally {
        reply.send(proceed);
      }
    });
    try {
      final journal = OperationRecoveryJournal.instance;
      final blocked = [
        ...plan.excluded,
        (await getApplicationSupportDirectory()).path,
        for (final r in journal.pendingRecords)
          ...[
            r.sourcePath,
            r.destinationPath,
            r.stagingPath,
            r.workspacePath,
            r.backupPath,
            r.sourceQuarantinePath,
            r.sourceWorkspacePath,
          ].whereType<String>(),
      ];
      final safe = ScanOptions(
        plan.roots,
        mode: plan.mode,
        minimum: plan.minimum,
        include: plan.kinds,
        hidden: plan.hidden,
        exclude: blocked,
      );
      final inventory = await worker(safe, events.sendPort);
      await controller.checkpoint();
      result = inventory;
      live = inventory.stats;
      status = inventory.stats.skipped == 0
          ? 'Completed'
          : 'Completed with exclusions';
      final failures = [
        for (final i in request.items)
          if (!inventory.folders.containsKey(i.source))
            OperationFailure(
              source: i.source,
              name: i.name,
              message: 'Location unavailable or excluded',
            ),
      ];
      return OperationResult(
        successfulItems: request.totalItems - failures.length,
        failures: failures,
      );
    } on OperationCancelledException {
      status = 'Cancelled';
      return OperationResult(cancelled: true);
    } catch (e) {
      warning = e.toString();
      return OperationResult(
        failures: [
          for (final i in request.items)
            OperationFailure(
              source: i.source,
              name: i.name,
              message: e.toString(),
            ),
        ],
      );
    } finally {
      events.close();
      await remember(plan, status);
    }
  }
}
