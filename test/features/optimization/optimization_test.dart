import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smartvault/features/optimization/analysis.dart';
import 'package:smartvault/features/optimization/similar.dart';
import 'package:smartvault/features/optimization/scan_job.dart';
import 'package:smartvault/features/operations/direct_filesystem_executor.dart';
import 'package:smartvault/features/operations/operation_executor.dart';
import 'package:smartvault/features/operations/operation_manager.dart';
import 'package:smartvault/features/operations/operation_persistence.dart';
import 'package:smartvault/features/workspace/library.dart';

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:smartvault/features/optimization/finder.dart';
import 'package:smartvault/features/optimization/cleanup.dart';
import 'package:smartvault/features/operations/operation_controller.dart';
import 'package:smartvault/features/operations/operation_models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  Future<File> add(String name, String contents) async {
    final f = File('${root.path}/$name');
    await f.parent.create(recursive: true);
    await f.writeAsString(contents);
    return File(await f.resolveSymbolicLinks());
  }

  Future<Inventory> scan() =>
      DuplicateFinder(ScanOptions([root.path]), () async {}).run();
  OperationController controls() => OperationController(
    capabilities: const OperationCapabilities(supportsCancellation: true),
  );
  setUp(() async {
    final temp = await Directory.current.createTemp('sv-opt-test-');
    root = Directory(await temp.resolveSymbolicLinks());
  });
  tearDown(() async {
    await root.delete(recursive: true);
  });
  test('full hashes distinguish same size and name, Unicode, zero bytes and overlapping roots', () async {
    await add('a/same.txt', 'abc');
    await add('b/same.txt', 'xyz');
    await add('資料.dat', 'abc');
    await add('zero', '');
    await add('again', '');
    final data = await DuplicateFinder(
      ScanOptions([root.path, PathRules.join(root.path, 'a'), root.path]),
      () async {},
    ).run();
    expect(data.files.length, 5);
    expect(data.groups.length, 2);
    expect(data.stats.savings, 3);
    expect(
      data.groups.firstWhere((g) => g.savings == 3).hash,
      'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
    );
  });
  test(
    'favorite and retained copies protected, changed content blocks cleanup',
    () async {
      final a = await add('longer_name.txt', 'same');
      await add('b', 'same');
      final group = (await scan()).groups.single;
      expect(group.keep('Shortest path', {}).entry.name, 'b');
      final keeper = group.keep('Shortest path', {a.path});
      expect(keeper.path, a.path);
      final target = group.files.firstWhere((f) => f != keeper);
      final item = await ReviewItem.prepare(target, keeper: keeper);
      await item.verify(controls(), {});
      await expectLater(
        item.verify(controls(), {target.path}),
        throwsStateError,
      );
      await expectLater(
        ReviewItem.prepare(target, keeper: target),
        throwsStateError,
      );
      final c = controls()..cancel();
      await expectLater(
        item.verify(c, {}),
        throwsA(isA<OperationCancelledException>()),
      );
      await a.writeAsString('edit');
      await expectLater(item.verify(controls(), {}), throwsA(anything));
      expect(await File(target.path).readAsString(), 'same');
    },
  );
  test('streamed comparison and protected folders', () async {
    final bytes = List<int>.filled(2 * 1024 * 1024, 42);
    for (final p in [
      'a.bin',
      'b.bin',
      'Windows/system.bin',
      '.sv-trash-test/z',
    ]) {
      await (await add(p, '')).writeAsBytes(bytes);
    }
    final data = await scan();
    expect(data.stats.hashed, bytes.length * 2);
    expect(data.groups.single.files.length, 2);
    expect(protectedPath(PathRules.join(root.path, 'import_staging')), isTrue);
  });
  test('skip missing roots and redirected subtrees', () async {
    await add('sub/file', 'abc');
    try {
      await Link(PathRules.join(root.path, 'loop')).create(root.path);
    } on FileSystemException {
      /* Windows may prohibit creating links. */
    }
    final result = await DuplicateFinder(
      ScanOptions([root.path, '${root.path}-missing']),
      () async {},
    ).run();
    expect(result.files.length, 1);
    expect(result.stats.skipped, greaterThan(0));
  });
  test(
    'storage totals, overlapping suggestions and metadata cutoffs',
    () async {
      final exe = await add('Downloads/setup.exe', '123456');
      await exe.setLastModified(
        DateTime.now().subtract(const Duration(days: 120)),
      );
      await add('photo.jpg', '123');
      await add('private/out.pdf', 'abcd');
      await add('.dot', 'secret');
      final result = await DuplicateFinder(
        ScanOptions(
          [root.path],
          exclude: [PathRules.join(root.path, 'private')],
        ),
        () async {},
      ).run();
      final report = result.breakdown;
      expect(report.total, 9);
      expect(report.totals, {'Images': 3, 'Installers': 6});
      expect(result.folders[root.path], 9);
      expect(report.candidates, 1);
      expect(report.optional, 6);
      expect(report.counts[old], 1);
      expect(report.counts[installers], 1);
      expect(report.counts[downloads], 1);
      final f = report.top.first;
      expect(eligible(f, large, result.date, size: 6), isFalse);
      expect(eligible(f, large, result.date, size: 5), isTrue);
      expect(eligible(f, old, result.date, days: 180), isFalse);
    },
  );
  test(
    'a newly populated folder can never pass an empty-folder review',
    () async {
      final folder = await root.createTemp('empty-');
      final data = await scan();
      final row = ReviewItem.empty(data.empty.single);
      await row.verify(controls(), {});
      final child = await File(PathRules.join(folder.path, 'new'))
          .writeAsString('keep');
      await expectLater(row.verify(controls(), {}), throwsStateError);
      expect(await child.readAsString(), 'keep');
    },
  );
  test(
    'hash cancellation prevents publication of incomplete scan results',
    () async {
      await add('a', 'xx');
      await add('b', 'xx');
      final cancel = controls();
      late DuplicateFinder finder;
      finder = DuplicateFinder(ScanOptions([root.path]), () async {
        if (finder.data.stats.phase == 'Verifying') cancel.cancel();
        await cancel.checkpoint();
      });
      await expectLater(
        finder.run(),
        throwsA(isA<OperationCancelledException>()),
      );
      expect(finder.data.groups, isEmpty);
    },
  );
  test(
    'historical cleanup cannot run without fresh runtime approval',
    () async {
      final file = await add('guarded.txt', 'keep');
      final request = OperationRequest(
        id: 'stale',
        type: OperationType.delete,
        backend: OperationBackend.windows,
        reviewedCleanup: true,
        items: [
          OperationItem(
            source: file.path,
            name: 'guarded.txt',
            isDirectory: false,
          ),
        ],
      );
      await expectLater(
        DirectFilesystemExecutor(backend: OperationBackend.windows)
            .validate(request),
        throwsA(isA<OperationValidationException>()),
      );
      expect(await file.readAsString(), 'keep');
    },
  );
  test('dHash counts differences including the highest bit', () {
    final pixels = ByteData(9 * 8 * 4);
    final first = differenceHash(pixels);
    pixels.setUint8(0, 255);
    expect(distance(first, differenceHash(pixels)), 1);
    expect(distance(0, -1), 64);
  });
  test('hard-link aliases are counted once when supported', () async {
    final source = await add('original', 'linked');
    final alias = PathRules.join(root.path, 'alias');
    final created = await Process.run(
      Platform.isWindows ? 'fsutil.exe' : 'ln',
      Platform.isWindows
          ? ['hardlink', 'create', alias, source.path]
          : [source.path, alias],
    );
    if (created.exitCode != 0 ||
        !await FileSystemEntity.identical(alias, source.path)) {
      markTestSkipped('Hard-link identity unavailable on this filesystem');
      return;
    }
    final result = await scan();
    expect(result.groups, isEmpty);
    expect(result.breakdown.total, 6);
  }, skip: !Platform.isWindows && !Platform.isLinux && !Platform.isMacOS);
  test(
    'queued scan, guarded Trash move and history distinguish logical bytes',
    () async {
      const channel = MethodChannel('plugins.flutter.io/path_provider');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final app = await root.createTemp('support-');
      messenger.setMockMethodCallHandler(channel, (call) async => app.path);
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final persistence = OperationPersistence();
      final manager = OperationManager(
        persistence: persistence,
        registry: OperationExecutorRegistry()
          ..register(ScanJob())
          ..register(
            DirectFilesystemExecutor(backend: OperationBackend.windows),
          ),
      );
      await manager.initialize();
      Future<void> complete(String id) async {
        for (
          int i = 0;
          i < 700 && manager.operationById(id)?.isTerminal != true;
          i++
        ) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
        final job = manager.operationById(id)!;
        expect(
          job.status,
          OperationStatus.completed,
          reason:
              job.errorMessage ??
              job.result?.failures.map((e) => e.message).join(', '),
        );
      }

      await add('one.txt', 'keep');
      await add('two.txt', 'keep');
      await complete(ScanJob.submit(manager, ScanOptions([root.path])));
      final group = ScanJob.result!.groups.single;
      final keeper = group.files.first;
      final target = group.files.last;
      final item = await ReviewItem.prepare(target, keeper: keeper);
      final batch = CleanupBatch(true);
      await batch.enqueue(manager, [item], prefs);
      expect(batch.errors, isEmpty);
      await complete(batch.jobs.keys.single);
      expect(batch.moved(manager), 4);
      expect(await File(keeper.path).readAsString(), 'keep');
      expect(
        await File(TrashRecord.all(prefs).single.payload).readAsString(),
        'keep',
      );
      expect(await File(target.path).exists(), isFalse);
      final row = jsonDecode(prefs.getStringList(ScanJob.historyKey)!.single);
      expect(row['reclaimed'], isNull);
      expect(row['potential'], 4);
      await manager.flushPersistence();
      final saved = manager.operations.toList();
      manager.dispose();
      await persistence.save(saved);
    },
    skip: !Platform.isWindows,
  );
}
