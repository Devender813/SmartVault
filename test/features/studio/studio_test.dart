import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as im;
import 'package:pdfrx/pdfrx.dart';
import 'package:smartvault/features/operations/operation_executor.dart';
import 'package:smartvault/features/operations/operation_manager.dart';
import 'package:smartvault/features/operations/operation_models.dart';
import 'package:smartvault/features/operations/operation_path_utils.dart';
import 'package:smartvault/features/operations/operation_persistence.dart';
import 'package:smartvault/features/studio/document_job.dart';
import 'package:smartvault/features/studio/formats.dart';
import 'package:smartvault/features/studio/office.dart';
import 'package:smartvault/features/studio/studio.dart' show assemblePages;
import 'package:smartvault/features/workspace/library.dart';
import 'package:xml/xml.dart';

const Layout options = (
  paper: 'A4',
  width: 210.0,
  height: 297.0,
  landscape: false,
  margin: 24,
  background: 'White',
  fit: 'Fit',
  quality: 'Balanced',
  size: 12,
  color: 'Black',
  align: 'Left',
  numbers: true,
  font: 'Noto Sans',
);
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  String path(String name) => OperationPathUtils.join(root.path, name);
  setUp(() async {
    final dir = await Directory.systemTemp.createTemp('sv-studio-test-');
    root = Directory(await dir.resolveSymbolicLinks());
  });
  tearDown(() async {
    await root.delete(recursive: true);
  });
  test(
    'validates ordered ranges, intervals, parity and custom output boundaries',
    () {
      expect(pageRange('3,1-2', 3), [2, 0, 1]);
      expect(splitPlan('Ranges', '1-2;4,3', 4), [
        [0, 1],
        [3, 2],
      ]);
      expect(splitPlan('Interval', '2', 3), [
        [0, 1],
        [2],
      ]);
      expect(splitPlan('Each page', '', 3).length, 3);
      expect(splitPlan('Odd', '', 3).single, [0, 2]);
      expect(splitPlan('Even', '', 3).single, [1]);
      for (final value in [
        '0',
        '4',
        '2-1',
        '3,',
        'x',
        '-1',
        '1-99999999999999999999',
      ]) {
        expect(() => pageRange(value, 3), throwsFormatException);
      }
      expect(() => splitPlan('Interval', '0', 3), throwsFormatException);
      expect(() => pageRange('', 1001), throwsFormatException);
    },
  );
  test('UTF-8 edit, malformed input, invalid names and large files', () async {
    final f = await File(path('note.txt')).writeAsString('Café 東京');
    final text = await readText(f.path);
    await f.writeAsString(text.replaceFirst('Café', 'Résumé'));
    expect(await readText(f.path), 'Résumé 東京');
    await f.writeAsBytes([0xff, 0xfe, 0, 1]);
    await expectLater(readText(f.path), throwsFormatException);
    await f.writeAsBytes(Uint8List(1048577));
    await expectLater(readText(f.path), throwsFormatException);
    for (final name in ['../file.txt', 'CON.txt', 'a:b', 'file.']) {
      expect(() => OperationPathUtils.validateName(name), throwsA(anything));
    }
  });
  for (final ext in ['docx', 'pptx']) {
    test(
      '$ext has editable Unicode XML, relationships, images and a round trip',
      () async {
        final sample = officeImage(
          im.encodePng(im.Image(width: 96, height: 60)),
        );
        final blocks = <Block>[
          {'title': 'Slide', 'text': 'Café <&> 東京', 'bold': true, ...sample},
          {'text': 'Next', 'layout': 'Two columns', 'right': 'Second'},
        ];
        final bytes = buildOffice(ext, blocks);
        final f = await File(path('example.$ext')).writeAsBytes(bytes);
        final archive = ZipDecoder().decodeBytes(bytes, verify: true);
        for (final part in archive) {
          if (part.name.endsWith('.xml') || part.name.endsWith('.rels')) {
            expect(
              XmlDocument.parse(utf8.decode(part.content))
                  .rootElement
                  .localName,
              isNotEmpty,
            );
          }
        }
        final main = archive.findFile(
          ext == 'docx' ? 'word/document.xml' : 'ppt/slides/slide1.xml',
        )!;
        expect(
          XmlDocument.parse(utf8.decode(main.content)).rootElement.innerText,
          contains('Café <&> 東京'),
        );
        expect(inspectOffice(f.path, ext).blocks, equals(blocks));
        final changed = Archive();
        for (final part in archive) {
          changed.add(
            part.name == main.name
                ? ArchiveFile.string(
                    main.name,
                    utf8.decode(part.content).replaceFirst('Café', 'Edited'),
                  )
                : ArchiveFile.bytes(part.name, part.content),
          );
        }
        await f.writeAsBytes(ZipEncoder().encodeBytes(changed));
        final view = inspectOffice(f.path, ext);
        expect(view.blocks, isNull);
        expect(view.text, contains('Edited'));
        await f.writeAsBytes([1, 2, 3]);
        expect(() => inspectOffice(f.path, ext), throwsA(anything));
      },
    );
  }
  test('refuses unsafe Office XML before rendering', () async {
    final archive = Archive()
      ..add(ArchiveFile.string('_rels/.rels', '<r/>'))
      ..add(ArchiveFile.string('[Content_Types].xml', '<Types/>'))
      ..add(
        ArchiveFile.string(
          'word/document.xml',
          '<!DOCTYPE document [<!ENTITY t "test">]><document>&t;</document>',
        ),
      );
    final f = await File(path('bad.docx'))
        .writeAsBytes(ZipEncoder().encodeBytes(archive));
    expect(() => inspectOffice(f.path, 'docx'), throwsFormatException);
  });
  test(
    'only full document permissions permit an authorized unprotected copy',
    () {
      expect(permitsUnprotectedCopy(null), isFalse);
      expect(permitsUnprotectedCopy(const PdfPermissions(16, 4)), isFalse);
      expect(permitsUnprotectedCopy(const PdfPermissions(0xf3c, 6)), isTrue);
      expect(permitsUnprotectedCopy(const PdfPermissions(0xf3c, 7)), isFalse);
    },
  );
  test('Word table validates column count and writes table XML', () {
    expect(
      () => buildOffice('docx', [
        {'text': 'One', 'table': true},
      ]),
      throwsFormatException,
    );
    final archive = ZipDecoder().decodeBytes(
      buildOffice('docx', [
        {'text': 'A|B', 'table': true},
      ]),
    );
    expect(
      utf8.decode(archive.findFile('word/document.xml')!.content),
      contains('<w:tbl>'),
    );
  });
  test('rejects replacing the source itself', () async {
    final file = await File(path('source.txt')).writeAsString('hello');
    final source = await Entry.read(file.path);
    await expectLater(
      DocumentPlan(
        [file.path],
        [file.path],
        (i) async => Uint8List(0),
        replace: source,
      ).check(),
      throwsFormatException,
    );
    expect(await file.readAsString(), 'hello');
  }, skip: !Platform.isWindows);

  group('Windows document queue', () {
    late Directory suite;
    late Directory app;
    late Directory output;
    late OperationManager manager;
    String target(String name) => OperationPathUtils.join(output.path, name);

    // OperationRecoveryJournal.instance outlives individual tests. Its records
    // and the history used for restart reconciliation must have the same lifetime.
    setUpAll(() async {
      final temp = await Directory.current.createTemp('sv-studio-queue-');
      suite = Directory(await temp.resolveSymbolicLinks());
      app = await suite.createTemp('support-');
    });
    tearDownAll(() async {
      await suite.delete(recursive: true);
    });

    setUp(() async {
      const provider = MethodChannel('plugins.flutter.io/path_provider');
      const storage = MethodChannel('smartvault/storage');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      output = await suite.createTemp('output-');
      messenger.setMockMethodCallHandler(provider, (call) async => app.path);
      messenger.setMockMethodCallHandler(
        storage,
        (call) async => <String, dynamic>{
          'volume': output.path.substring(0, 2),
          'availableBytes': 100000000,
          'totalBytes': 110000000,
          'usedBytes': 10000000,
        },
      );
      final persistence = OperationPersistence();
      manager = OperationManager(
        persistence: persistence,
        registry: OperationExecutorRegistry()..register(DocumentExecutor()),
      );
      addTearDown(() async {
        try {
          await manager.flushPersistence();
          final expectedIds = manager.operations
              .map((s) => s.request.id)
              .toList();
          manager.dispose();
          // dispose schedules one more write. load on this same instance waits
          // for the write chain before the mocked support path disappears.
          final saved = await persistence.load();
          expect(
            saved.map((s) => s.request.id),
            unorderedEquals(expectedIds),
            reason: 'The final queue history did not round-trip.',
          );
        } finally {
          messenger.setMockMethodCallHandler(provider, null);
          messenger.setMockMethodCallHandler(storage, null);
        }
      });
      await manager.initialize();
      expect(
        manager.isPersistenceBlocked,
        isFalse,
        reason: manager.persistenceError,
      );
    });

    String describeJob(String id) {
      final state = manager.operationById(id);
      return [
        'Job $id: ${state?.status.name}, ${state?.progress.currentItem}',
        if (state?.errorMessage case final String message) message,
        if (manager.persistenceError != null) manager.persistenceError!,
        for (final f in state?.result?.failures ?? <OperationFailure>[])
          f.message,
        for (final r
            in state?.result?.recoveryItems ?? <OperationRecoveryItem>[])
          r.message,
      ].join('\n');
    }

    Future<OperationSnapshot> finish(
      String id,
      OperationStatus expected,
    ) async {
      final done = Completer<OperationSnapshot>();
      void check() {
        final state = manager.operationById(id);
        if (state != null && state.isTerminal && !done.isCompleted)
          done.complete(state);
      }

      manager.addListener(check);
      try {
        check();
        final state = await done.future.timeout(
          const Duration(seconds: 15),
          onTimeout: () => fail(describeJob(id)),
        );
        expect(state.status, expected, reason: describeJob(id));
        final leftovers = await output
            .list(followLinks: false)
            .where(
              (e) => OperationPathUtils.basename(e.path).startsWith('.sv-doc-'),
            )
            .map((e) => e.path)
            .toList();
        expect(leftovers, isEmpty, reason: describeJob(id));
        return state;
      } finally {
        manager.removeListener(check);
      }
    }

    test('publishes verified text and cleans staging', () async {
      final path = target('sample.txt');
      final id = await DocumentExecutor.submit(
        manager,
        DocumentPlan([path], [], (i) async => utf8.encode('hello')),
      );
      await finish(id, OperationStatus.completed);
      expect(await File(path).readAsString(), 'hello');
    });

    test(
      'invalid UTF-8 fails verification, preserves target and cleans staging',
      () async {
        final file = await File(target('existing.txt')).writeAsString('hello');
        final source = await Entry.read(file.path);
        final id = await DocumentExecutor.submit(
          manager,
          DocumentPlan(
            [file.path],
            [],
            (i) async => Uint8List.fromList([255]),
            replace: source,
          ),
        );
        final state = await finish(id, OperationStatus.failed);
        expect(
          state.result?.failures.single.message,
          contains('UTF-8'),
          reason: describeJob(id),
        );
        expect(await file.readAsString(), 'hello');
      },
    );

    Future<void> cancelDuringGeneration() async {
      final begin = Completer<void>(), resume = Completer<void>();
      final path = target('cancel.txt');
      final id = await DocumentExecutor.submit(
        manager,
        DocumentPlan([path], [], (i) async {
          begin.complete();
          await resume.future;
          return utf8.encode('cancel');
        }),
      );
      try {
        await begin.future.timeout(
          const Duration(seconds: 8),
          onTimeout: () => fail(describeJob(id)),
        );
        expect(manager.cancel(id), isTrue, reason: describeJob(id));
      } finally {
        resume.complete();
      }
      await finish(id, OperationStatus.cancelled);
      expect(await File(path).exists(), isFalse);
    }

    test(
      'cancels during generation without publishing or leaving staging',
      cancelDuringGeneration,
    );

    test(
      'one queue survives publication, invalid replacement and cancellation',
      () async {
        final path = target('original.txt');
        final first = await DocumentExecutor.submit(
          manager,
          DocumentPlan([path], [], (i) async => utf8.encode('hello')),
        );
        await finish(first, OperationStatus.completed);
        final original = await Entry.read(path);
        final bad = await DocumentExecutor.submit(
          manager,
          DocumentPlan(
            [path],
            [],
            (i) async => Uint8List.fromList([255]),
            replace: original,
          ),
        );
        await finish(bad, OperationStatus.failed);
        await cancelDuringGeneration();
        expect(await File(path).readAsString(), 'hello');
        await manager.flushPersistence();
        expect(manager.persistenceError, isNull);
      },
    );
  }, skip: !Platform.isWindows);
  group('Native reader', () {
    late ByteData font;
    setUpAll(() async {
      await pdfrxInitialize();
      font = ByteData.sublistView(
        await File('assets/studio/NotoSans-Regular.ttf').readAsBytes(),
      );
    });
    test(
      'blank, selectable text, image, merge, reorder, duplicate and rotation',
      () async {
        final file = await File(path('photo.png'))
            .writeAsBytes(im.encodePng(im.Image(width: 200, height: 100)));
        final before = await file.readAsBytes();
        final docs = <PdfDocument>[];
        try {
          for (final bytes in [
            await composePdf(options, '', null, [], font),
            await composePdf(options, 'Title', 'Café', [], font),
            await composePdf(options, '', null, [
              (path: file.path, turns: 1, square: true),
            ], font),
          ]) {
            final doc = await PdfDocument.openData(
              bytes,
              sourceName: 'sample-${docs.length}',
            );
            docs.add(doc);
            expect(doc.pages.length, 1);
          }
          expect(await file.readAsBytes(), before);
          final bytes = await assemblePages(docs, [
            (file: 2, page: 0, turns: 1),
            (file: 0, page: 0, turns: 0),
            (file: 1, page: 0, turns: 0),
            (file: 1, page: 0, turns: 0),
          ]);
          final merged = await PdfDocument.openData(
            bytes,
            sourceName: 'merged',
          );
          docs.add(merged);
          expect(merged.pages.length, 4);
          expect(
            merged.pages.first.width,
            greaterThan(merged.pages.first.height),
          );
          expect(merged.pages.last.width, lessThan(merged.pages.last.height));
        } finally {
          for (final doc in docs.reversed) {
            await doc.dispose();
          }
        }
      },
    );
    test(
      'JPEG compression and watermark output reopen with original dimensions',
      () async {
        final pixels = Uint8List.fromList(List.filled(100 * 120 * 4, 255));
        final page = (
          width: 100.0,
          height: 120.0,
          jpg: pageJpeg(pixels, 100, 120, 75),
        );
        for (final stamp in <Stamp?>[
          null,
          (
            text: 'Test',
            image: null,
            size: 16,
            color: 'Blue',
            opacity: 50,
            degrees: 0,
            position: 'Center',
            pages: [0],
          ),
        ]) {
          final bytes = await flattened([page], stamp, font);
          final doc = await PdfDocument.openData(
            bytes,
            sourceName: 'proof-${stamp != null}',
          );
          try {
            expect(doc.pages.single.width, closeTo(100, 0.1));
          } finally {
            await doc.dispose();
          }
        }
      },
    );
    test('password retry, cancellation and damaged PDF', () async {
      const fixture = 'test/features/studio/fixtures/encrypted.pdf';
      var attempts = 0;
      final doc = await PdfDocument.openFile(
        fixture,
        passwordProvider: () => ++attempts == 1
            ? 'wrong'
            : attempts == 2
            ? 'user'
            : null,
      );
      try {
        expect(attempts, 2);
        expect(doc.isEncrypted, isTrue);
      } finally {
        await doc.dispose();
      }
      await expectLater(
        PdfDocument.openFile(fixture, passwordProvider: () => null),
        throwsA(isA<PdfPasswordException>()),
      );
      await expectLater(
        PdfDocument.openData(Uint8List(4), sourceName: 'invalid'),
        throwsA(anything),
      );
    });
  }, skip: !Platform.isWindows);
}
