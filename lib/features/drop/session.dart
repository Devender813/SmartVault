import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../files/android_storage_stats_service.dart';
import '../operations/operation_manager.dart';
import '../search/search_engine.dart';
import '../workspace/library.dart';
import 'protocol.dart';
import 'transfer.dart';

const platformDrop = MethodChannel('smartvault/storage');
const historyKey = 'drop.history.1';

class DropSession extends ChangeNotifier {
  final OperationManager manager;
  DropSession(this.manager);
  final nearby = Nearby();
  final attempts = <DateTime>[];
  bool admit() {
    final now = DateTime.now();
    attempts.removeWhere((t) => now.difference(t).inSeconds >= 30);
    if (attempts.length >= 6) return false;
    attempts.add(now);
    return true;
  }

  final alias = 'SmartVault ${1000 + Random.secure().nextInt(9000)}';
  final List<String> addresses = [], history = [];
  String? local, folder, peer, output;
  String status = 'Offline', hint = '', code = '', prompt = '';
  bool busy = false,
      starting = false,
      receiving = false,
      complete = false,
      disposed = false,
      committing = false;

  bool get visible => server != null;
  RawDatagramSocket? udp, beacon;
  ServerSocket? server;

  String pin = '';
  List<DropItem> shared = [];
  bool get sharing => shared.isNotEmpty;
  String peerPlatform = '';
  bool lastPull = false;
  String? preferred;
  String? hotspotName, hotspotPassword;
  bool creatingHotspot = false;
  Future<void> hotspot() async {
    if (creatingHotspot || busy || starting) return;
    off();
    final request = generation;
    preferred = null;
    local = null;
    creatingHotspot = true;
    changed();
    try {
      if (hotspotName != null) {
        await stopHotspot();
        return;
      }
      if (await platformDrop.invokeMethod<bool>('dropNearby') != true)
        throw const FormatException(
          'Allow Nearby devices or use your phone hotspot in Settings.',
        );
      final prior = await NetworkInterface.list(type: InternetAddressType.IPv4);
      if (disposed || generation != request) return;
      final previous = prior
          .expand((i) => i.addresses)
          .map((a) => a.address)
          .toSet();
      final details = await platformDrop.invokeMapMethod<String, String>(
        'dropHotspot',
      );
      if (disposed || generation != request) {
        await stopHotspot();
        return;
      }
      if (details == null)
        throw const FormatException(
          'Hotspot unavailable. Try your phone hotspot in Settings.',
        );
      hotspotName = details['name'];
      hotspotPassword = details['password'];
      changed();
      for (int n = 0; n < 12 && !disposed; n++) {
        final ips = await NetworkInterface.list(type: InternetAddressType.IPv4);
        final fresh = ips
            .expand((i) => i.addresses)
            .map((a) => a.address)
            .where((a) => privateAddress(a) && !previous.contains(a))
            .firstOrNull;
        if (fresh != null) {
          local = fresh;
          break;
        }
        await Future<void>.delayed(const Duration(milliseconds: 300));
      }
      if (request == generation) await network();
    } on PlatformException catch (e) {
      say(e.message ?? 'Use the system hotspot and reconnect.');
    } catch (e) {
      say(failure(e));
    } finally {
      creatingHotspot = false;
      changed();
    }
  }

  Future<void> stopHotspot() async {
    hotspotName = null;
    hotspotPassword = null;
    try {
      await platformDrop.invokeMethod<void>('stopDropHotspot');
    } catch (_) {}
    changed();
  }

  Timer? pulse;
  int generation = 0, done = 0, total = 0;
  final clock = Stopwatch(), refresh = Stopwatch();
  double get speed => done * 1000 / max(1, clock.elapsedMilliseconds);
  DropCancel? token;
  List<DropItem> offer = [];
  Completer<String>? answer;
  SharedPreferences? prefs;
  void changed() {
    if (!disposed) notifyListeners();
  }

  void say(String s) {
    complete = false;
    status = s;
    changed();
  }

  Future<void> load() async {
    try {
      prefs = await SharedPreferences.getInstance();
      history.addAll(prefs!.getStringList(historyKey) ?? []);
      changed();
    } catch (_) {}
  }

  void clear() {
    history.clear();
    prefs?.remove(historyKey);
    changed();
  }

  Future<void> network() async {
    if (starting || enabled || disposed) return;
    final g = ++generation;
    starting = true;
    hint = '';
    say('Looking for local networks…');
    try {
      if (Platform.isAndroid &&
          await platformDrop.invokeMethod<bool>('dropNetwork') != true)
        throw const FormatException('Allow local network access and retry');
      final interfaces = (await NetworkInterface.list(
        type: InternetAddressType.IPv4,
      )).toList();
      if (g != generation) return;
      interfaces.sort(
        (a, b) => adapterRank(a.name).compareTo(adapterRank(b.name)),
      );
      addresses
        ..clear()
        ..addAll(
          interfaces
              .expand((e) => e.addresses)
              .map((a) => a.address)
              .where(privateAddress)
              .toSet(),
        );
      requireDrop(
        addresses.isNotEmpty,
        'Connect to a private Wi-Fi or Ethernet network',
      );
      if (!addresses.contains(preferred)) preferred = null;
      if (!addresses.contains(local)) local = addresses.first;
      if (preferred == null && hotspotName == null) local = addresses.first;
      try {
        final socket = await RawDatagramSocket.bind(
          InternetAddress.anyIPv4,
          dropPort,
          reuseAddress: false,
        );
        if (g != generation) {
          socket.close();
          return;
        }
        udp = socket;
        socket.listen(
          (event) {
            if (event != RawSocketEvent.read || g != generation) return;
            final d = socket.receive();
            if (d != null && !addresses.contains(d.address.address)) {
              final now = DateTime.now();
              if (visible &&
                  (routeFor(addresses, d.address.address) ?? local) == local &&
                  d.port == dropPort &&
                  privateAddress(d.address.address) &&
                  d.data.length == query.length &&
                  String.fromCharCodes(d.data) == query &&
                  now.difference(lastReply).inMilliseconds > 350) {
                lastReply = now;
                try {
                  socket.send(packet(), d.address, d.port);
                } catch (_) {}
              } else {
                nearby.ingest(d.address.address, d.data, now);
              }
            }
          },
          onError: (_) {
            hint = 'Discovery unavailable. Use the other device’s IP.';
            changed();
          },
        );
      } catch (_) {
        hint = 'Discovery unavailable. Use the other device’s IP.';
      }
      if (g != generation) return;
      pulse = Timer.periodic(const Duration(seconds: 2), (tick) {
        if (tick.tick % 3 == 0) unawaited(checkNetwork(g));
        nearby.expire(DateTime.now());
        advertise();
        changed();
      });
      say('Ready to send');
    } catch (e) {
      if (g == generation) say(failure(e));
    } finally {
      if (g == generation) {
        starting = false;
        changed();
      }
    }
  }

  bool get enabled => pulse != null;

  Future<void> checkNetwork(int g) async {
    try {
      if (hotspotName != null &&
          await platformDrop.invokeMethod<bool>('dropHotspotActive') != true &&
          g == generation) {
        hotspotName = null;
        hotspotPassword = null;
        off();
        say('Android stopped the hotspot. Start it again.');
        return;
      }
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
      );
      if (g == generation &&
          !interfaces
              .expand((e) => e.addresses)
              .any((a) => a.address == local)) {
        off();
        say('Network disconnected. Reconnect to retry.');
      }
    } catch (_) {
      if (g == generation) {
        off();
        say('Network unavailable. Reconnect to retry.');
      }
    }
  }

  DateTime lastReply = DateTime.fromMillisecondsSinceEpoch(0);
  static const query = 'sv.drop.2?';
  List<int> packet() => utf8.encode(
    jsonEncode({
      'app': 'sv.drop.2',
      'pin': pin,
      'sharing': sharing,
      'name': alias,
      'os': Platform.isAndroid ? 'Android' : 'Windows',
      'busy': busy,
    }),
  );
  void advertise() {
    if (!visible || beacon == null) return;
    try {
      beacon!.send(packet(), InternetAddress('255.255.255.255'), dropPort);
    } catch (_) {
      hint = 'Broadcast unavailable. Use the other device’s IP.';
    }
  }

  void off() {
    generation++;
    starting = false;
    if (!committing) cancel();
    pulse?.cancel();
    pulse = null;
    udp?.close();
    udp = null;
    nearby.peers.clear();
    hide();
    hint = '';
    say('Offline');
  }

  void hide() {
    server?.close();
    server = null;
    beacon?.close();
    beacon = null;
    pin = '';
    shared = [];
    changed();
  }

  Future<void> listen([List<String> paths = const []]) async {
    if (disposed || starting || busy) return;
    if (!enabled) await network();
    if (!enabled || disposed || starting || busy) return;
    hide();
    final g = generation;
    starting = true;
    say(paths.isEmpty ? 'Preparing to receive…' : 'Checking files…');
    try {
      if (paths.isEmpty) {
        requireDrop(folder != null, 'Choose a receiving folder first');
        await PathGuard.ensureDestination(folder!, localBackend);
        requireDrop(!privatePath(folder!), 'Choose a public folder');
      } else {
        final selected = await prepareOffer(paths, DropCancel());
        if (g != generation) return;
        shared = selected;
      }
      final id = await Isolate.run(makeIdentity);
      if (g != generation) return;
      final ctx = tlsContext(id);
      final s = await ServerSocket.bind(
        InternetAddress(local!),
        dropPort,
        backlog: 3,
      );
      if (g != generation) {
        await s.close();
        return;
      }
      server = s;
      pin = id.pin;
      s.listen(
        (client) {
          final address = client.remoteAddress.address;
          if (server != s ||
              busy ||
              starting ||
              !privateAddress(address) ||
              addresses.contains(address) ||
              !available() ||
              !admit()) {
            client.destroy();
            return;
          }
          final list = shared;
          final key = pin;
          peerPlatform = '';
          lastPull = false;
          unawaited(
            run(address, list.isEmpty, (t) async {
              t.attach(client);
              final secure = await SecureSocket.secureServer(
                client,
                ctx,
              ).timeout(const Duration(seconds: 10));
              await exchange(Wire(secure, t), key, true, list);
            }),
          );
        },
        onError: (_) {
          if (server == s) {
            hide();
            say('Disconnected. Enable receiving again.');
          }
        },
      );
      try {
        final b = await RawDatagramSocket.bind(InternetAddress(local!), 0);
        if (g != generation || server != s) {
          b.close();
          return;
        }
        beacon = b;
        b.broadcastEnabled = true;
        b.listen(
          (_) {
            b.receive();
          },
          onError: (_) {
            hint = 'Use manual IP';
          },
        );
        advertise();
      } catch (_) {
        hint = 'Broadcast unavailable. Use manual IP.';
      }
      if (g == generation)
        say(
          sharing
              ? 'Ready · tap this device on the receiver'
              : 'Ready to receive',
        );
    } catch (e) {
      if (g == generation) {
        hide();
        say(failure(e));
      }
    } finally {
      if (g == generation) {
        starting = false;
        changed();
      }
    }
  }

  bool available() =>
      manager.isInitialized &&
      manager.isStartupRecoveryReconciled &&
      !manager.isPersistenceBlocked &&
      !manager.hasRecoveryRequiredOperations &&
      !manager.isProcessing &&
      manager.queuedOperations.isEmpty;
  String failure(Object e) {
    if (e is FormatException) return e.message;
    if (e is TimeoutException)
      return 'Timed out. Keep both devices open and retry.';
    if (e is HandshakeException)
      return 'TLS pairing failed. Check the other screen and reconnect.';
    if (e is SocketException) {
      if (!receiving && Platform.isAndroid)
        return 'Connection failed. Tap Share nearby here, then select this phone on Windows.';
      return 'Disconnected. Check the network and try the other device’s IP.';
    }
    if (e is FileSystemException)
      return 'File access failed. Check free space and permissions.';
    return 'Transfer unavailable. Check the folder and connection.';
  }

  void reply(String value) {
    final a = answer;
    if (a != null && !a.isCompleted) a.complete(value);
  }

  Future<String> ask(String question) async {
    token!.check();
    prompt = question;
    answer = Completer<String>();
    changed();
    try {
      return await answer!.future.timeout(const Duration(seconds: 75));
    } finally {
      prompt = '';
      answer = null;
      changed();
    }
  }

  void togglePause() {
    final t = token;
    if (t == null || status != 'Sending' || receiving) return;
    if (t.paused) {
      t.resume();
    } else {
      t.pause(changed);
    }
    changed();
  }

  void cancel() {
    if (!busy || committing) return;
    token?.cancel();
    reply('');
  }

  void update(int bytes) {
    done += bytes;
    if (refresh.elapsedMilliseconds >= 150) {
      refresh.reset();
      changed();
    }
  }

  void begin(String label) {
    clock
      ..reset()
      ..start();
    refresh
      ..reset()
      ..start();
    say(label);
  }

  Future<void> run(
    String ip,
    bool inbound,
    Future<void> Function(DropCancel) action,
  ) async {
    if (busy) return;
    final t = DropCancel();
    token = t;
    busy = true;
    receiving = inbound;
    peer = ip;
    done = total = 0;
    complete = false;
    output = null;
    offer = [];
    code = '';
    clock
      ..stop()
      ..reset();
    say('Connecting · $ip');
    advertise();
    try {
      await action(t);
      hide();
      complete = true;
      status = inbound ? 'Received and verified' : 'Sent and verified';
    } catch (e) {
      status = t.cancelled ? 'Cancelled' : failure(e);
      if (committing && !inbound)
        status = 'Confirmation lost. Check the receiver before retrying.';
    } finally {
      clock.stop();
      t.cancel();
      token = null;
      busy = false;
      committing = false;
      code = '';
      prompt = '';
      if (!inbound || offer.isNotEmpty) {
        history.insert(
          0,
          '${DateTime.now().toLocal().toString().split(".").first} · ${inbound ? "From" : "To"} $ip\n$status · $done bytes${output == null ? "" : "\n$output"}',
        );
        if (history.length > 50) history.removeLast();
        prefs?.setStringList(historyKey, List.of(history));
        if (Platform.isAndroid && !disposed)
          unawaited(
            platformDrop
                .invokeMethod<void>(
                  'dropNotice',
                  complete ? 'Transfer complete' : 'Transfer stopped',
                )
                .catchError((Object _) {}),
          );
      }
      offer = [];
      advertise();
      changed();
    }
  }

  Future<void> connect(
    String ip,
    List<String> paths, {
    bool pull = false,
    Peer? device,
  }) async {
    if (busy || starting || disposed) return;
    if (!enabled) await network();
    if (!enabled || busy || disposed) return;
    if (!privateAddress(ip) || addresses.contains(ip)) {
      say('Enter another device’s private IPv4 address');
      return;
    }
    if (!available()) {
      say('Finish Operations and recovery first');
      return;
    }
    if (pull && folder == null) {
      say('Choose a receiving folder first');
      return;
    }
    if (!pull && paths.isEmpty) {
      say('Choose files or a folder first');
      return;
    }
    if (device == null && udp != null && nearby.peers[ip] == null) {
      final g = generation;
      try {
        udp!.send(utf8.encode(query), InternetAddress(ip), dropPort);
        await Future<void>.delayed(const Duration(milliseconds: 600));
      } catch (_) {}
      if (g != generation || busy || starting || disposed) return;
    }
    final remote = device ?? nearby.peers[ip];
    if (remote != null && remote.sharing != pull) {
      say('Check which device is sharing files.');
      return;
    }
    peerPlatform = remote?.platform ?? '';
    lastPull = pull;
    await run(ip, pull, (t) async {
      final files = pull ? <DropItem>[] : await prepareOffer(paths, t);
      offer = files;
      total = totalBytes(files);
      if (pull) await PathGuard.ensureDestination(folder!, localBackend);
      var key = remote?.pin ?? '';
      if (key.isEmpty) {
        say('Manual connection · $ip');
        key = (await ask('manual')).replaceAll(' ', '').toLowerCase();
        if (key.isEmpty) throw const FormatException('Cancelled');
      }
      requireDrop(
        RegExp(r'^[0-9a-f]{24}$').hasMatch(key),
        'Invalid device key',
      );
      t.check();
      final source = preferred ?? routeFor(addresses, ip);
      final raw = await Socket.connect(
        InternetAddress(ip),
        dropPort,
        sourceAddress: source == null ? null : InternetAddress(source),
        timeout: const Duration(seconds: 10),
      );
      t.attach(raw);
      final secure = await SecureSocket.secure(
        raw,
        host: ip,
        context: SecurityContext(withTrustedRoots: false),
        onBadCertificate: (c) => matchesPin(key, c.der),
      ).timeout(const Duration(seconds: 10));
      t.attach(secure);
      requireDrop(
        secure.peerCertificate != null &&
            matchesPin(key, secure.peerCertificate!.der),
        'Device key changed. Refresh nearby devices.',
      );
      await exchange(Wire(secure, t), key, false, files);
    });
  }

  Future<void> exchange(
    Wire wire,
    String fingerprint,
    bool host,
    List<DropItem> files,
  ) async {
    final t = wire.cancel;
    try {
      final os = Platform.isAndroid ? 'Android' : 'Windows';
      String digits;
      if (host) {
        final hello = await wire
            .expect('sv-drop-2')
            .timeout(const Duration(seconds: 10));
        requireDrop(
          hello is List &&
              hello.length == 3 &&
              hello[0] == !receiving &&
              ['Windows', 'Android'].contains(hello[1]) &&
              hello[2] is String,
          'Incompatible transfer. Update both devices.',
        );
        digits = hello[2] as String;
        requireDrop(
          RegExp(r'^\d{8}$').hasMatch(digits),
          'Invalid pairing code',
        );
        peerPlatform = hello[1] as String;
        await wire.send('device', os);
      } else {
        digits = pairingCode();
        await wire.send('sv-drop-2', [receiving, os, digits]);
        final other = await wire.expect('device');
        requireDrop(['Windows', 'Android'].contains(other), 'Unknown device');
        peerPlatform = other as String;
      }
      code = '${groupedKey(digits)}\n${groupedKey(fingerprint)}';
      offer = files;
      total = totalBytes(files);
      say('Compare both screens');
      if (await ask('match') != 'yes') {
        await wire.send('decline');
        throw const FormatException('Declined');
      }
      await wire.send('confirmed');
      say('Waiting for the other device');
      await wire.expect('confirmed');
      code = '';
      requireDrop(available(), 'Finish Operations before sharing');
      if (receiving) {
        offer = parseOffer(await wire.expect('offer'));
        total = totalBytes(offer);
        requireDrop(available(), 'Finish Operations before receiving');

        AndroidStorageStats? stats;
        try {
          stats = await AndroidStorageStatsService.getStats();
        } catch (_) {
          /* Other Windows volumes rely on write errors. */
        }
        if (stats != null &&
            (Platform.isAndroid ||
                stats.volume != null &&
                    folder!.toLowerCase().startsWith(
                      stats.volume!.toLowerCase(),
                    ))) {
          requireDrop(
            stats.availableBytes > total + 1048576,
            'Insufficient free space',
          );
        }
        say('Review incoming transfer');
        if (await ask('accept') != 'yes') {
          await wire.send('decline');
          throw const FormatException('Declined');
        }
        requireDrop(available(), 'Finish Operations before receiving');
        begin('Receiving');
        output = await receiveFiles(
          offer,
          folder!,
          wire,
          update,
          committing: () {
            committing = true;
            say('Saving verified files');
          },
        );
        try {
          await wire.send('complete');
        } catch (_) {
          hint = 'Saved locally. Sender may not have confirmation.';
        }
      } else {
        say('Waiting for receiver approval');
        await wire.send('offer', offer.map((e) => e.row).toList());
        await wire.expect('accept');
        begin('Sending');
        await sendFiles(offer, wire, update);
        t.resume();
        say('Verifying on receiver');
        await wire.send('finish');
        while (true) {
          final verified = await wire.expect('verified');
          if (verified == true) break;
          requireDrop(verified == false, 'Invalid verification response');
        }
        t.check();
        committing = true;
        say('Waiting for confirmation');
        await wire.send('commit');
        await wire.expect('complete');
      }
    } finally {
      await wire.close();
    }
  }

  @override
  void dispose() {
    disposed = true;
    off();
    if (hotspotName != null || creatingHotspot) unawaited(stopHotspot());
    super.dispose();
  }
}
