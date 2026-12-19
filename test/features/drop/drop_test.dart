import 'package:smartvault/features/drop/phone_transfer.dart';
import 'package:flutter/material.dart';
import 'package:smartvault/features/drop/radar.dart';
import 'package:smartvault/features/drop/session.dart';
import 'package:smartvault/features/operations/operation_manager.dart';

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartvault/features/drop/protocol.dart';
import 'package:smartvault/features/drop/transfer.dart';
import 'package:smartvault/features/search/search_engine.dart';

class _Manager extends Fake implements OperationManager {}

class _Endpoint extends DropSession {
  _Endpoint() : super(_Manager());
  final prompts = <String>[];
  String? comparison;
  @override
  bool available() => true;
  @override
  Future<String> ask(String question) async {
    prompts.add(question);
    if (question == 'match') comparison = code;
    return 'yes';
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final receiving in [false, true]) {
    testWidgets(
      'phone animation follows ${receiving ? "incoming" : "outgoing"} bytes and waits for verification',
      (tester) async {
        final s = _Endpoint()
          ..receiving = receiving
          ..busy = true
          ..total = 1000
          ..done = 420
          ..peerPlatform = 'Android'
          ..token = DropCancel();
        s.begin(receiving ? 'Receiving' : 'Sending');
        addTearDown(s.dispose);
        var dismissed = false;
        Future<void> show({bool reduced = false}) => tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: MediaQuery(
                data: MediaQueryData(
                  size: const Size(320, 560),
                  disableAnimations: reduced,
                ),
                child: SizedBox(
                  width: 320,
                  child: SingleChildScrollView(
                    child: ListenableBuilder(
                      listenable: s,
                      builder: (_, child) => PhoneTransfer(
                        s,
                        onDone: () {
                          dismissed = true;
                        },
                        onOpen: () {},
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await show();
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.text('42%'), findsOneWidget);
        expect(
          find.byIcon(receiving ? Icons.south_rounded : Icons.north_rounded),
          findsOneWidget,
        );
        if (!receiving) {
          await tester.tap(find.text('Pause'));
          await tester.pumpAndSettle();
          expect(find.text('Paused'), findsOneWidget);
          await tester.tap(find.text('Resume'));
          await tester.pump();
        }
        s.update(580);
        s.changed();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text('Verifying files'), findsOneWidget);
        expect(find.text('Done'), findsNothing);
        await show(reduced: true);
        await tester.pumpAndSettle();
        expect(find.text('100%'), findsOneWidget);
        s.clock.stop();
        s.busy = false;
        s.complete = true;
        if (receiving) s.output = 'received';
        s.changed();
        await tester.pumpAndSettle();
        expect(
          find.text(receiving ? 'Received and verified' : 'Sent and verified'),
          findsOneWidget,
        );
        expect(
          find.text('Open folder'),
          receiving ? findsOneWidget : findsNothing,
        );
        await tester.tap(find.text('Done'));
        expect(dismissed, isTrue);
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets('instant phone transfer settles on a verified result', (
    tester,
  ) async {
    final s = _Endpoint()
      ..complete = true
      ..receiving = true;
    addTearDown(s.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: PhoneTransfer(s, onDone: () {}, onOpen: () {}),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 310));
    await tester.pumpAndSettle();
    expect(find.text('Received and verified'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'reduced motion radar selects the advertised phone without an endless animation',
    (tester) async {
      final s = _Endpoint();
      addTearDown(s.dispose);
      final phone = Peer(
        '192.168.1.2',
        'SmartVault 1234',
        'Android',
        DateTime.now(),
        false,
        true,
        pinFor([1]),
      );
      s.nearby.peers[phone.ip] = phone;
      Peer? picked;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MediaQuery(
              data: const MediaQueryData(disableAnimations: true),
              child: SizedBox(
                width: 300,
                child: DropRadar(s, (p) => picked = p),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.phone_android_rounded), findsOneWidget);
      await tester.tap(find.byIcon(Icons.phone_android_rounded));
      expect(picked, phone);
    },
  );
  test(
    'prefer hotspot or Wi-Fi routes and leave ambiguous interfaces to the OS',
    () {
      expect(adapterRank('Wi-Fi'), lessThan(adapterRank('vEthernet (WSL)')));
      expect(adapterRank('wlan0'), lessThan(adapterRank('rmnet_data0')));
      expect(
        routeFor(['10.1.1.2', '192.168.43.17'], '192.168.43.1'),
        '192.168.43.17',
      );
      expect(routeFor(['192.168.1.1', '192.168.1.2'], '192.168.1.3'), isNull);
    },
  );
  test('phone sender advertisements require a valid session fingerprint', () {
    final d = Nearby(), now = DateTime(2026);
    final m = {
      'app': 'sv.drop.2',
      'os': 'Android',
      'name': 'Phone',
      'busy': false,
      'sharing': true,
      'pin': 'bad',
    };
    bool ingest() => d.ingest('192.168.43.1', utf8.encode(jsonEncode(m)), now);
    expect(ingest(), isFalse);
    m['pin'] = pinFor([9, 5, 1]);
    expect(ingest(), isTrue);
    final p = d.peers.values.single;
    expect(p.sharing, isTrue);
    expect(p.platform, 'Android');
    expect(matchesPin(groupedKey(p.pin), [9, 5, 1]), isTrue);
  });
  test('discovery only accepts valid local advertisements and expires stale devices', () {
    final d = Nearby(), now = DateTime(2026);
    final data = utf8.encode(
      jsonEncode({
        'app': 'sv.drop.2',
        'sharing': false,
        'pin': pinFor([1, 2, 3]),
        'os': 'Windows',
        'name': 'Desktop',
        'busy': false,
      }),
    );
    expect(d.ingest('203.0.113.1', data, now), isFalse);
    expect(d.ingest('192.168.1.5', [1, 2], now), isFalse);
    expect(d.ingest('192.168.1.5', data, now), isTrue);
    d.expire(now.add(const Duration(seconds: 9)));
    expect(d.peers.length, 1);
    d.expire(now.add(const Duration(seconds: 10)));
    expect(d.peers, isEmpty);
  });
  test('untrusted peer key and wrong sender proof fail closed', () {
    final pin = pinFor([1, 2, 3]);
    expect(matchesPin(pin, [1, 2, 4]), isFalse);
    expect(matchesPin(pin, [1, 2, 3]), isTrue);
    expect(() => verifyCode('12345678', '87654321'), throwsFormatException);
    expect(() => verifyCode('', ''), throwsFormatException);
    final code = pairingCode();
    verifyCode(code, code);
  });
  test(
    'manifest guards traversal, collision, size and directory structure',
    () {
      for (final path in [
        '../a',
        '/a',
        r'folder\evil',
        'C:secret',
        'CON.txt',
        'name.',
        'name ',
        'a/b',
        '.hidden',
        'a\u202Etxt',
      ]) {
        expect(
          () => parseOffer([
            [path, 1],
          ]),
          throwsFormatException,
          reason: path,
        );
      }
      for (final rows in [
        [],
        [
          ['file', -2],
        ],
        [
          ['a', 1],
          ['A', 0],
        ],
        [
          ['a', 0],
          ['a/b', 1],
        ],
        [
          ['a', maxBytes],
          ['x', 1],
        ],
        List.generate(maxEntries + 1, (i) => ['file$i', 0]),
      ]) {
        expect(() => parseOffer(rows), throwsFormatException);
      }
      expect(
        totalBytes(
          parseOffer([
            ['旅行', -1],
            ['旅行/photo.jpg', 100],
            ['empty', 0],
          ]),
        ),
        100,
      );
    },
  );
  test('detects altered payloads and rejects cancelled transfers', () {
    final digest = sha256.convert([1]).toString();
    verifyHash(digest, digest);
    expect(
      () => verifyHash(digest, sha256.convert([2]).toString()),
      throwsFormatException,
    );
    expect((DropCancel()..cancel()).check, throwsFormatException);
  });
  test(
    'live pause resumes and cancellation releases a waiting sender',
    () async {
      final t = DropCancel()..pause(() {});
      expect(t.paused, isTrue);
      final wait = t.checkpoint();
      t.resume();
      await wait;
      t.pause(() {});
      final stopped = expectLater(t.checkpoint(), throwsFormatException);
      t.cancel();
      await stopped;
    },
  );
  group('Windows transfer staging', () {
    late Directory root;
    String path(String n) => PathGuard.join(root.path, n);
    setUp(() async {
      final tmp = await Directory.current.createTemp('sv-drop-test-');
      root = Directory(await tmp.resolveSymbolicLinks());
    });
    tearDown(() async {
      await root.delete(recursive: true);
    });
    test(
      'cleanup preserves files replaced externally and unrelated entries',
      () async {
        final box = await Inbox.create(root.path);
        final f = await File(PathGuard.join(box.work.path, 'partial'))
            .writeAsString('original');
        box.files[f.path] = sha256.convert(utf8.encode('original')).toString();
        final other = await File(PathGuard.join(box.work.path, 'other'))
            .writeAsString('keep');
        await f.writeAsString('changed');
        await expectLater(box.publish(DropCancel()), throwsFormatException);
        await box.cleanup();
        expect(await f.readAsString(), 'changed');
        expect(await other.readAsString(), 'keep');
      },
    );
    test(
      'cancelled staging never publishes and removes unchanged owned bytes',
      () async {
        final box = await Inbox.create(root.path);
        final f = await File(PathGuard.join(box.work.path, 'partial'))
            .writeAsBytes([1, 2]);
        box.files[f.path] = sha256.convert([1, 2]).toString();
        await expectLater(
          box.publish(DropCancel()..cancel()),
          throwsFormatException,
        );
        await box.cleanup();
        expect(await root.list().isEmpty, isTrue);
      },
    );
    test('real loopback TLS streams a folder, rejects unexpected frames and cleans a disconnected upload', () async {
      final id = makeIdentity(), ctx = tlsContext(id);
      Future<(Wire, Wire)> pair() async {
        final server = await SecureServerSocket.bind(
          InternetAddress.loopbackIPv4,
          0,
          ctx,
        );
        final sockets = await Future.wait([
          server.first,
          SecureSocket.connect(
            InternetAddress.loopbackIPv4,
            server.port,
            context: SecurityContext(withTrustedRoots: false),
            onBadCertificate: (c) => matchesPin(id.pin, c.der),
          ),
        ]);
        await server.close();
        return (Wire(sockets[0], DropCancel()), Wire(sockets[1], DropCancel()));
      }

      final rejected = await SecureServerSocket.bind(
        InternetAddress.loopbackIPv4,
        0,
        ctx,
      );
      final sub = rejected.listen((s) => s.destroy(), onError: (Object _) {});
      try {
        await expectLater(
          SecureSocket.connect(
            InternetAddress.loopbackIPv4,
            rejected.port,
            context: SecurityContext(withTrustedRoots: false),
            onBadCertificate: (cert) => matchesPin('wrong', cert.der),
            timeout: const Duration(seconds: 8),
          ),
          throwsA(isA<HandshakeException>()),
        );
      } finally {
        await sub.cancel();
        await rejected.close();
      }
      final folder = await Directory(path('docs')).create();
      final source = await File(PathGuard.join(folder.path, 'hello.txt'))
          .writeAsBytes(List.filled(150000, 65));
      final offer = await prepareOffer([folder.path], DropCancel());
      // Exercise both directions without depending on an inbound Windows listener.
      for (final pull in [true, false]) {
        final (host, client) = await pair();
        final sender = _Endpoint(),
            receiver = _Endpoint()
              ..receiving = true
              ..folder = root.path;
        try {
          await Future.wait([
            sender.exchange(pull ? host : client, id.pin, pull, offer),
            receiver.exchange(pull ? client : host, id.pin, !pull, []),
          ]);
          expect(sender.prompts, ['match']);
          expect(receiver.prompts, ['match', 'accept']);
          expect(sender.comparison, contains(groupedKey(id.pin)));
          expect(sender.comparison, receiver.comparison);
          final received = File(
            PathGuard.join(
              PathGuard.join(receiver.output!, 'docs'),
              'hello.txt',
            ),
          );
          expect(await received.readAsBytes(), await source.readAsBytes());
        } finally {
          sender.dispose();
          receiver.dispose();
          host.cancel.cancel();
          client.cancel.cancel();
        }
      }
      final (rx, tx) = await pair();
      try {
        final received = receiveFiles(
          parseOffer(offer.map((e) => e.row).toList()),
          root.path,
          rx,
          (_) {},
        );
        await tx.expect('accept');
        await sendFiles(offer, tx, (_) {});
        await tx.send('finish');
        expect(await tx.expect('verified'), true);
        await tx.send('commit');
        final output = await received;
        expect(
          await File(
            PathGuard.join(PathGuard.join(output, 'docs'), 'hello.txt'),
          ).readAsBytes(),
          await source.readAsBytes(),
        );
        await tx.send('bad');
        await expectLater(rx.expect('offer'), throwsFormatException);
      } finally {
        rx.cancel.cancel();
        tx.cancel.cancel();
      }
      final (r, s) = await pair();
      final interrupted = expectLater(
        receiveFiles([const DropItem('broken', 100)], root.path, r, (_) {}),
        throwsA(anything),
      );
      try {
        await s.expect('accept');
        await s.write([1, 2]);
        s.cancel.cancel();
        await interrupted;
        expect(
          await root.list().any((e) => e.path.contains('.sv-drop-')),
          isFalse,
        );
        expect(await source.exists(), isTrue);
      } finally {
        r.cancel.cancel();
        s.cancel.cancel();
      }
    }, timeout: const Timeout(Duration(minutes: 2)));
  }, skip: !Platform.isWindows);
}
