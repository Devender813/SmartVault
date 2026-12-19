import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:basic_utils/basic_utils.dart' as x;
import 'package:crypto/crypto.dart';

const dropPort = 42681, controlLimit = 262144;
const idle = Duration(seconds: 90);
void requireDrop(bool ok, String message) {
  if (!ok) throw FormatException(message);
}

bool privateAddress(String host) {
  final a = InternetAddress.tryParse(host);
  if (a == null || a.type != InternetAddressType.IPv4 || a.address != host)
    return false;
  final b = a.rawAddress;
  return b[0] == 10 ||
      b[0] == 192 && b[1] == 168 ||
      b[0] == 172 && b[1] >= 16 && b[1] <= 31;
}

// Prefer Wi-Fi and hotspot adapters over mobile, VPN and virtual NICs.
int adapterRank(String name) {
  final n = name.toLowerCase();
  if (RegExp(r'vpn|virtual|vmware|wsl|vbox|vethernet|^tun|^rmnet|^ccmni|^pdp')
      .hasMatch(n))
    return 3;
  if (RegExp(r'^ap\d|^swlan|^softap|^wlan|wi-?fi|wireless').hasMatch(n))
    return 0;
  return 1;
}

String? routeFor(Iterable<String> local, String peer) {
  if (!privateAddress(peer)) return null;
  final matches = local
      .where(
        (a) =>
            privateAddress(a) &&
            a.substring(0, a.lastIndexOf('.')) ==
                peer.substring(0, peer.lastIndexOf('.')),
      )
      .toList();
  return matches.length == 1 ? matches.single : null;
}

String groupedKey(String key) =>
    RegExp('.{4}').allMatches(key).map((m) => m[0]).join(' ');
String cleanName(String s) =>
    s.replaceAll(RegExp(r'[^a-zA-Z0-9 _.-]'), '').trim();

class Peer {
  final String ip, name, platform;
  final DateTime seen;
  final bool busy, sharing;
  final String pin;
  const Peer(
    this.ip,
    this.name,
    this.platform,
    this.seen,
    this.busy,
    this.sharing,
    this.pin,
  );
}

class Nearby {
  final peers = <String, Peer>{};
  bool ingest(String ip, List<int> data, DateTime now) {
    if (!privateAddress(ip) || data.length > 256) return false;
    try {
      final m = jsonDecode(utf8.decode(data));
      if (m is! Map ||
          m['app'] != 'sv.drop.2' ||
          m['sharing'] is! bool ||
          m['pin'] is! String ||
          !RegExp(r'^[a-f0-9]{24}$').hasMatch(m['pin']) ||
          !['Android', 'Windows'].contains(m['os']) ||
          m['busy'] is! bool)
        return false;
      final name = m['name'] as String;
      if (name.isEmpty ||
          name.length > 36 ||
          cleanName(name) != name ||
          peers.length >= 64 && !peers.containsKey(ip))
        return false;
      peers[ip] = Peer(
        ip,
        name,
        m['os'],
        now,
        m['busy'],
        m['sharing'],
        m['pin'],
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  void expire(DateTime now) =>
      peers.removeWhere((_, p) => now.difference(p.seen).inSeconds >= 10);
}

String pinFor(List<int> der) => sha256.convert(der).toString().substring(0, 24);
bool matchesPin(String typed, List<int> der) =>
    typed.replaceAll(' ', '').toLowerCase() == pinFor(der);
String pairingCode() =>
    Random.secure().nextInt(100000000).toString().padLeft(8, '0');
void verifyCode(String actual, String expected) {
  requireDrop(
    RegExp(r'^\d{8}$').hasMatch(expected) && actual == expected,
    'Pairing rejected',
  );
}

typedef Identity = ({String key, String cert, String pin});
Identity makeIdentity() {
  final pair = x.CryptoUtils.generateRSAKeyPair(keySize: 2048);
  final key = pair.privateKey as x.RSAPrivateKey;
  final csr = x.X509Utils.generateRsaCsrPem(
    {'CN': 'SmartVault Drop'},
    key,
    pair.publicKey as x.RSAPublicKey,
  );
  final cert = x.X509Utils.generateSelfSignedCertificate(key, csr, 1);
  final der = base64Decode(
    cert.split('-----')[2].replaceAll(RegExp(r'\s'), ''),
  );
  return (
    key: x.CryptoUtils.encodeRSAPrivateKeyToPem(key),
    cert: cert,
    pin: pinFor(der),
  );
}

SecurityContext tlsContext(Identity id) =>
    SecurityContext(withTrustedRoots: false)
      ..useCertificateChainBytes(utf8.encode(id.cert))
      ..usePrivateKeyBytes(utf8.encode(id.key));

class DropCancel {
  bool cancelled = false;
  Socket? socket;
  void check() {
    if (cancelled) throw const FormatException('Cancelled');
  }

  void attach(Socket s) {
    if (cancelled) s.destroy();
    check();
    socket = s;
  }

  Completer<void>? _gate;
  Timer? _resume;
  bool get paused => _gate != null;
  void pause(void Function() update) {
    if (paused || cancelled) return;
    _gate = Completer<void>();
    _resume = Timer(const Duration(seconds: 45), () {
      resume();
      update();
    });
  }

  void resume() {
    _resume?.cancel();
    _gate?.complete();
    _gate = null;
  }

  Future<void> checkpoint() async {
    check();
    if (paused) await _gate!.future;
    check();
  }

  void cancel() {
    cancelled = true;
    resume();
    try {
      socket?.destroy();
    } catch (_) {}
  }
}

class Wire {
  final SecureSocket socket;
  final DropCancel cancel;
  late final StreamIterator<Uint8List> reader = StreamIterator(socket);
  Uint8List pending = Uint8List(0);
  Wire(this.socket, this.cancel) {
    cancel.attach(socket);
  }
  Future<Uint8List> read(int length) async {
    requireDrop(length >= 0 && length <= controlLimit, 'Invalid frame size');
    final data = Uint8List(length);
    int used = 0;
    while (used < length) {
      cancel.check();
      if (pending.isEmpty) {
        if (!await reader.moveNext().timeout(idle))
          throw const SocketException('Peer disconnected');
        pending = reader.current;
      }
      final n = min(length - used, pending.length);
      data.setRange(used, used + n, pending);
      pending = Uint8List.sublistView(pending, n);
      used += n;
    }
    return data;
  }

  Future<void> write(List<int> data) async {
    cancel.check();
    socket.add(data);
    await socket.flush().timeout(idle);
  }

  Future<void> send(String type, [Object? value]) async {
    final bytes = utf8.encode(jsonEncode([type, value]));
    requireDrop(bytes.length <= controlLimit, 'Request too large');
    await write([
      (bytes.length >> 24) & 255,
      (bytes.length >> 16) & 255,
      (bytes.length >> 8) & 255,
      bytes.length & 255,
      ...bytes,
    ]);
  }

  Future<dynamic> expect(String type) => _readMessage(type).timeout(idle);
  Future<dynamic> _readMessage(String type) async {
    final n = ByteData.sublistView(await read(4)).getUint32(0);
    requireDrop(
      n > 0 && n <= (type == "offer" ? controlLimit : 256),
      "Invalid control message length",
    );
    final msg = jsonDecode(utf8.decode(await read(n)));
    requireDrop(msg is List && msg.length == 2, 'Invalid request');
    if (msg[0] == 'decline') throw const FormatException('Declined');
    requireDrop(msg[0] == type, 'Unexpected transfer message');
    return msg[1];
  }

  Future<void> close() async {
    try {
      await socket.close().timeout(const Duration(seconds: 2));
    } catch (_) {
    } finally {
      socket.destroy();
    }
  }
}
