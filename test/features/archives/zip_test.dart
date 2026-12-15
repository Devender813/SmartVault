import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartvault/features/archives/zip_service.dart';
import 'package:smartvault/features/archives/zip_executor.dart';
import 'package:smartvault/features/operations/operation_controller.dart';
import 'package:smartvault/features/operations/operation_executor.dart';
import 'package:smartvault/features/operations/operation_manager.dart';
import 'package:smartvault/features/operations/operation_models.dart';
import 'package:smartvault/features/operations/operation_persistence.dart';
import 'package:smartvault/features/operations/operation_reconciliation_service.dart';
import 'package:smartvault/features/operations/operation_recovery_journal.dart';
import 'package:smartvault/features/workspace/library.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory base, source, stage, out;
  late File sample;
  String path(Directory dir, String name) => ZipPath.join(dir.path, name);
  setUp(() async {
    // Windows runners may expose TEMP through a short (8.3) path.
    // Resolve only the test root, before constructing any fixture paths.
    final temp = await Directory.systemTemp.createTemp('sv-zip-test-');
    base = Directory(await temp.resolveSymbolicLinks());
    source = await Directory(path(base, '资料')).create();
    await Directory(path(source, 'empty')).create();
    sample = await File(path(source, 'a.txt')).writeAsString('hello');
    stage = await Directory(path(base, 'stage')).create();
    out = await Directory(path(base, 'result')).create();
  });
  tearDown(() async {
    if (await base.exists()) await base.delete(recursive: true);
  });
  String create({String? password, int level = 6}) {
    ZipService.create(
      ZipPlan(
        [source.path],
        create: true,
        output: 'test.zip',
        level: level,
        password: password,
      ),
      stage,
    );
    return path(stage, 'test.zip');
  }

  test('preview extraction works without a progress listener', () async {
    final file = File(path(stage, 'preview.zip'));
    final archive = Archive()
      ..add(ArchiveFile.string('note.txt', 'hello'))
      ..add(ArchiveFile.string('other.txt', 'skip'));
    await file.writeAsBytes(ZipEncoder().encode(archive));
    final plan = ZipPlan([file.path], selection: {'note.txt'});
    ZipService.extract(plan, out, previewLimit: 5);
    expect(await File(path(out, 'note.txt')).readAsString(), 'hello');
    expect(await out.list().length, 1);

    final events = <(int, int, String)>[];
    final second = await base.createTemp('with-progress-');
    ZipService.extract(
      plan,
      second,
      previewLimit: 5,
      progress: (bytes, count, name) => events.add((bytes, count, name)),
    );
    expect(events, [(5, 1, 'note.txt')]);
    expect(await File(path(second, 'note.txt')).readAsString(), 'hello');
  });

  for (final level in [0, 1, 6, 9]) {
    test(
      'ZIP level $level preserves Unicode, content and empty folders',
      () async {
        final zip = create(level: level);
        final list = await ZipService.inspect(zip);
        expect(list.map((e) => e.name), contains('资料/a.txt'));
        ZipService.extract(ZipPlan([zip]), out);
        final folder = Directory(path(out, '资料'));
        expect(await Directory(path(folder, 'empty')).exists(), isTrue);
        expect(
          await File(path(folder, 'a.txt')).readAsBytes(),
          await sample.readAsBytes(),
        );
      },
    );
  }
  test('selective extraction and existing output protection', () async {
    final zip = create();
    final plan = ZipPlan([zip], selection: {'资料/a.txt'});
    ZipService.extract(plan, out);
    final folder = Directory(path(out, '资料'));
    expect(await Directory(path(folder, 'empty')).exists(), isFalse);
    expect(
      () => ZipService.extract(plan, out),
      throwsA(isA<FileSystemException>()),
    );
    expect(await File(path(folder, 'a.txt')).readAsString(), 'hello');
  });
  test('preview rechecks the member limit at extraction', () async {
    final zip = create();
    expect(
      () => ZipService.extract(
        ZipPlan([zip], selection: {'资料/a.txt'}),
        out,
        previewLimit: 4,
      ),
      throwsFormatException,
    );
    expect(await out.list().isEmpty, isTrue);
  });
  test('reject traversal, device names and unsafe depth', () {
    const limits = ZipLimits(depth: 2);
    for (final name in [
      '../outside',
      '/root',
      'C:/abs',
      'a\\b',
      'AUX.txt',
      'bad.',
      'a//b',
      'a/b/c',
    ]) {
      expect(() => limits.validate(name), throwsA(anything), reason: name);
    }
  });
  test(
    'reject damaged bytes, links and malicious names before publication',
    () async {
      final file = File(path(stage, 'bad.zip'));
      await file.writeAsBytes([1, 2, 3]);
      expect(
        () => ZipService.read(file.path, const ZipLimits()),
        throwsFormatException,
      );
      for (final bad in [
        ArchiveFile.string('../outside', 'data'),
        ArchiveFile.symlink('unsafe', '../out'),
      ]) {
        final archive = Archive()..add(bad);
        final data = ZipEncoder().encode(archive);
        if (bad.isSymbolicLink) {
          // Mark the central directory as a Unix link even on Windows writers.
          final at = ByteData.sublistView(Uint8List.fromList(data))
              .getUint32(data.length - 6, Endian.little);
          expect(at, greaterThan(0));
          data[at + 5] = 3;
          data[at + 41] = 0xa1;
        }
        await file.writeAsBytes(data);
        expect(
          () => ZipService.extract(ZipPlan([file.path]), out),
          throwsA(anything),
        );
        expect(await File(path(base, 'outside')).exists(), isFalse);
      }
    },
  );
  test('bounds extracted bytes, count and cancellation', () {
    final zip = create();
    for (final limit in [
      const ZipLimits(bytes: 4),
      const ZipLimits(count: 1),
    ]) {
      expect(
        () => ZipService.extract(ZipPlan([zip], limits: limit), out),
        throwsFormatException,
      );
    }
    expect(
      () => ZipService.extract(
        ZipPlan([zip]),
        out,
        check: () => throw const OperationCancelledException(),
      ),
      throwsA(isA<OperationCancelledException>()),
    );
  });
  test(
    'wrong password is rejected and retry succeeds in a clean directory',
    () async {
      final zip = create(password: 'test-only');
      expect(
        () => ZipService.extract(ZipPlan([zip], password: 'incorrect'), out),
        throwsA(isA<ArchiveException>()),
      );
      final retry = await base.createTemp('retry-');
      ZipService.extract(ZipPlan([zip], password: 'test-only'), retry);
      expect(
        await File(path(Directory(path(retry, '资料')), 'a.txt')).readAsString(),
        'hello',
      );
    },
  );
  test(
    'queued publication, keep both, staging cleanup and restart reconciliation',
    () async {
      const channel = MethodChannel('plugins.flutter.io/path_provider');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final app = await base.createTemp('app-');
      messenger.setMockMethodCallHandler(channel, (call) async => app.path);
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final persistence = OperationPersistence();
      final manager = OperationManager(
        persistence: persistence,
        registry: OperationExecutorRegistry()
          ..register(ZipExecutor(OperationBackend.zipCreate)),
      );
      await manager.initialize();
      final original = await File(path(out, 'data.zip')).writeAsString('keep');
      final id = await ZipExecutor.submit(
        manager,
        ZipPlan(
          [sample.path],
          create: true,
          output: 'data.zip',
          password: 'private-test-token',
        ),
        out.path,
        [(await Entry.read(sample.path)).item],
        OperationConflictPolicy.keepBoth,
      );
      for (
        int i = 0;
        i < 500 && manager.operationById(id)?.isTerminal != true;
        i++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      final snapshot = manager.operationById(id)!;
      expect(
        snapshot.status,
        OperationStatus.completed,
        reason: [
          if (snapshot.errorMessage != null) snapshot.errorMessage!,
          for (final failure
              in snapshot.result?.failures ?? <OperationFailure>[])
            failure.message,
        ].join('\n'),
      );
      await manager.flushPersistence();
      expect(await original.readAsString(), 'keep');
      expect(await out.list().length, 2);
      final saved = await OperationPersistence().load();
      expect(
        OperationReconciliationService.reconcile(
          operations: saved,
          journal: OperationRecoveryJournal.instance,
        ).issues,
        isEmpty,
      );
      final history = await File(
        path(Directory(path(app, 'operations')), 'operation_history.json'),
      ).readAsString();
      expect(history, isNot(contains('private-test-token')));
      manager.dispose();
      await persistence.save(saved);
    },
    skip: !Platform.isWindows,
  );
}
