import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as im;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smartvault/features/conversion/batch.dart';
import 'package:smartvault/features/conversion/engine.dart';
import 'package:smartvault/features/conversion/media.dart';
import 'package:smartvault/features/conversion/model.dart';
import 'package:smartvault/features/conversion/pictures.dart';
import 'package:smartvault/features/conversion/wave.dart';
import 'package:smartvault/features/operations/operation_controller.dart';
import 'package:smartvault/features/operations/operation_executor.dart';
import 'package:smartvault/features/operations/operation_manager.dart';
import 'package:smartvault/features/operations/operation_models.dart';
import 'package:smartvault/features/operations/operation_persistence.dart';
import 'package:smartvault/features/studio/document_job.dart';
import 'package:smartvault/features/studio/office.dart';
import 'package:smartvault/features/workspace/library.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  String path(String name) => CPath.join(root.path, name);
  OperationController controller() => OperationController(
    capabilities: const OperationCapabilities(supportsCancellation: true),
  );
  Future<Source> photo(String name) async {
    final frame = im.Image(width: 48, height: 32, numChannels: 4)
      ..clear(im.ColorRgba8(245, 20, 90, 128));
    final f = await File(path(name)).writeAsBytes(im.encodePng(frame));
    return pictureInfo(await Entry.read(f.path), 'png');
  }

  setUp(() async {
    final dir = await Directory.current.createTemp('sv-conversion-test-');
    root = Directory(await dir.resolveSymbolicLinks());
  });
  tearDown(() async {
    await root.delete(recursive: true);
  });
  test('magic takes precedence over the name and rejects invalid input', () {
    final bytes = im.encodePng(im.Image(width: 8, height: 8));
    expect(identify(bytes, 'jpg'), 'png');
    expect(() => decodePicture(bytes, 'jpg'), throwsFormatException);
    expect(() => identify(Uint8List(12), 'png'), throwsFormatException);
    expect(
      () => decodePicture(Uint8List.fromList(bytes.take(10).toList()), 'png'),
      throwsA(anything),
    );
    expect(extension('café.JPEG'), 'jpg');
  });
  test('names are validated and preserve Unicode', () {
    expect(
      outputName('旅行.2026.png', 'jpg', 4, '{n}-{name}-web'),
      '004-旅行.2026-web.jpg',
    );
    for (final pattern in ['../x', 'a:b', 'CON', '.sv-hidden', '']) {
      expect(
        () => outputName('image.png', 'jpg', 1, pattern),
        throwsA(anything),
      );
    }
  });
  test('presets, limits, rotation and compatible targets', () async {
    final source = await photo('pic.png');
    final options = Settings({
      'target': 'png',
      'turns': 1,
      'size': 'Percent',
      'percent': 50,
    });
    final animated = Source(
      source.entry,
      'gif',
      {'png'},
      width: 48,
      height: 32,
      frames: 3,
    );
    expect(
      () => Settings({'target': 'png', 'page': 4}).validate(animated),
      throwsFormatException,
    );
    expect(options.dimensions(48, 32), (16, 24));
    expect(Settings({'size': '4K'}).dimensions(48, 32), (48, 32));
    expect(
      () => Settings({'target': 'mp3'}).validate(source),
      throwsFormatException,
    );
    expect(
      () => Settings({'target': 'jpg', 'quality': 101}).validate(source),
      throwsFormatException,
    );
    expect(
      () => Conversion(source, options, source.path).check(),
      throwsFormatException,
    );
    expect(
      commonTargets([
        source,
        Source(source.entry, 'txt', {'docx', 'pdf'}),
      ]),
      {'pdf'},
    );
  });
  for (final target in imageOutputs) {
    test(
      '$target output reopens at the requested size and preserves input',
      () async {
        final source = await photo('写真.png');
        final original = await File(source.path).readAsBytes();
        final options = Settings({
          'target': target,
          'size': 'Percent',
          'percent': 50,
          'turns': 1,
          'lossless': true,
        });
        final bytes = renderPicture(source, options);
        expect(identify(bytes, target), target);
        final decoded = decodePicture(bytes, target);
        expect((decoded.width, decoded.height), (16, 24));
        if (target == 'png' || target == 'webp')
          expect(decoded.getPixel(4, 4).a, 128);
        if (target == 'jpg')
          expect(im.decodeJpg(bytes)!.getPixel(4, 4).g, greaterThan(80));
        expect(await File(source.path).readAsBytes(), original);
      },
    );
  }
  test(
    'EXIF orientation is baked before resizing and metadata is stripped',
    () async {
      final frame = im.Image(width: 24, height: 12);
      frame.exif.imageIfd.orientation = 6;
      final input = await File(path('camera.jpg'))
          .writeAsBytes(im.encodeJpg(frame));
      final source = pictureInfo(await Entry.read(input.path), 'jpg');
      expect((source.width, source.height), (12, 24));
      final out = im.decodePng(
        renderPicture(source, Settings({'target': 'png'})),
      )!;
      expect((out.width, out.height), (12, 24));
      expect(out.exif.imageIfd.hasOrientation, isFalse);
    },
  );
  test(
    'WAV processing verifies PCM format, channel count and sample rate',
    () async {
      final bytes = Uint8List.fromList([
        ...waveHeader(16000, 2, 32000),
        ...Uint8List(128000),
      ]);
      final file = await File(path('stereo.wav')).writeAsBytes(bytes);
      final source = await inspectMedia(await Entry.read(file.path), 'wav');
      expect(source.seconds, 2);
      final out = File(path('mono.wav'));
      final job = Conversion(
        source,
        Settings({'target': 'wav', 'start': 1, 'rate': 8000, 'channels': 1}),
        out.path,
      );
      await convertWave(job, out, controller(), (_) {});
      final info = await Wave.inspect(out);
      expect((info.rate, info.frames, info.channels), (8000, 8000, 1));
      expect(await out.length(), 16044);
      await expectLater(
        convertWave(
          job,
          File(path('stop.wav')),
          controller()..cancel(),
          (_) {},
        ),
        throwsA(isA<OperationCancelledException>()),
      );
      await file.writeAsBytes(bytes.take(32).toList());
      await expectLater(Wave.inspect(file), throwsFormatException);
    },
  );
  test(
    'video argument boundaries, protocol restriction and no shell options',
    () {
      final source = Source(
        Entry(path('sample & notes.mp4'), false, 100, DateTime(2026)),
        'mp4',
        {'mp4', 'webm'},
        width: 1920,
        height: 1080,
        seconds: 20,
      );
      final job = Conversion(
        source,
        Settings({
          'target': 'webm',
          'size': '720p',
          'mute': true,
          'start': 2,
          'end': 8,
        }),
        path('clip.webm'),
      )..check();
      final args = encodeArguments(job, job.output);
      expect(args[args.indexOf('-i') + 1], source.path);
      expect(args[args.indexOf('-protocol_whitelist') + 1], 'file');
      expect(args, contains('libvpx-vp9'));
      expect(args, contains('-an'));
      expect(args, contains('6'));
      expect(args.last, job.output);
      expect(
        () => Settings({'target': 'mp4', 'end': 21}).validate(source),
        throwsFormatException,
      );
    },
  );
  test('text makes a real DOCX with an editable Unicode block', () async {
    final f = await File(path('note.txt')).writeAsString('Olá 世界');
    final source = Source(await Entry.read(f.path), 'txt', {'docx'});
    final job = Conversion(
      source,
      Settings({'target': 'docx'}),
      path('doc.docx'),
    );
    final bytes = await convertDocument(job, controller(), (_) {});
    await File(job.output).writeAsBytes(bytes);
    expect(inspectOffice(job.output, 'docx').blocks!.single['text'], 'Olá 世界');
  });
  test('custom presets and history details persist independently of the operation log', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final options = Settings({'target': 'jpg', 'quality': 72});
    await savePresets(prefs, {'Web': options});
    final source = await photo('note.png');
    await rememberConversion(
      prefs,
      'id',
      Conversion(source, options, path('small.jpg')),
    );
    await prefs.reload();
    expect(presets(prefs)['Web']!.quality, 72);
    expect(receipts(prefs).single.input, source.path);
    expect(receipts(prefs).single.id, 'id');
    await savePresets(prefs, {});
    expect(presets(prefs), isEmpty);
  });
  test(
    'Windows batch keeps both, skips existing outputs and protects all inputs',
    () async {
      final a = await photo('first.png'), b = await photo('second.png');
      final options = Settings({'target': 'png'});
      final plan = await planBatch(
        [a, b],
        options,
        root.path,
        'first',
        Collision.keepBoth,
      );
      expect(plan.jobs.map((j) => j.output).toSet().length, 2);
      expect(plan.jobs.any((j) => CPath.samePath(j.output, a.path)), isFalse);
      expect(
        (await planBatch(
          [a, b],
          options,
          root.path,
          '{name}',
          Collision.skip,
        )).skipped.length,
        2,
      );
      await expectLater(
        planBatch([a, b], options, root.path, 'second', Collision.replace),
        throwsFormatException,
      );
    },
    skip: !Platform.isWindows,
  );
  test('Windows queue preserves a successful file when the next export fails its disk check', () async {
    const provider = MethodChannel('plugins.flutter.io/path_provider'),
        storage = MethodChannel('smartvault/storage');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final support = await root.createTemp('support-'),
        output = await root.createTemp('out-');
    var available = 100000000;
    messenger.setMockMethodCallHandler(provider, (_) async => support.path);
    messenger.setMockMethodCallHandler(
      storage,
      (_) async => {
        'volume': output.path.substring(0, 2),
        'availableBytes': available,
        'usedBytes': 0,
        'totalBytes': 100000000,
      },
    );
    final persistence = OperationPersistence();
    final manager = OperationManager(
      persistence: persistence,
      registry: OperationExecutorRegistry()
        ..register(DocumentExecutor(OperationBackend.conversion)),
    );
    try {
      await manager.initialize();
      expect(
        manager.isPersistenceBlocked,
        isFalse,
        reason: manager.persistenceError,
      );
      final source = await photo('image.png');
      final options = Settings({'target': 'jpg'});
      final ok = CPath.join(output.path, 'ok.jpg'),
          bad = CPath.join(output.path, 'existing.jpg');
      final existing = await File(bad).writeAsString('keep');
      Future<OperationSnapshot> finish(String id) async {
        for (
          var i = 0;
          i < 600 && manager.operationById(id)?.isTerminal != true;
          i++
        ) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
        return manager.operationById(id)!;
      }

      final first = await finish(
        await enqueueConversion(manager, Conversion(source, options, ok)),
      );
      expect(
        first.status,
        OperationStatus.completed,
        reason:
            first.errorMessage ?? first.result?.failures.firstOrNull?.message,
      );
      available = 0;
      final second = await finish(
        await enqueueConversion(
          manager,
          Conversion(source, options, bad, replace: await Entry.read(bad)),
        ),
      );
      expect(second.status, OperationStatus.failed);
      expect(second.result?.failures.single.message, contains('space'));
      expect(await existing.readAsString(), 'keep');
      expect(File(source.path).existsSync(), isTrue);
      expect(im.decodeJpg(await File(ok).readAsBytes()), isNotNull);
      expect(
        await output.list().any((e) => e.path.contains('.sv-convert-')),
        isFalse,
      );
    } finally {
      await manager.flushPersistence();
      manager.dispose();
      await persistence.load();
      messenger.setMockMethodCallHandler(provider, null);
      messenger.setMockMethodCallHandler(storage, null);
    }
  }, skip: !Platform.isWindows);
}
