import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';

import '../workspace/library.dart';
import '../search/search_engine.dart';
import 'protocol.dart';

const maxEntries = 2000, maxBytes = 64 * 1024 * 1024 * 1024;

class DropItem {
  final String name;
  final int size;
  final Entry? source;
  const DropItem(this.name, this.size, [this.source]);
  bool get folder => size == -1;
  List<Object> get row => [name, size];
}

List<DropItem> parseOffer(Object? raw) {
  if (raw is! List || raw.isEmpty || raw.length > maxEntries)
    throw const FormatException('Choose 1–2,000 items including folders');
  final seen = <String, bool>{}, items = <DropItem>[];
  int sum = 0;
  for (final row in raw) {
    if (row is! List || row.length != 2 || row[0] is! String || row[1] is! int)
      throw const FormatException('Invalid file list');
    final name = row[0] as String,
        size = row[1] as int,
        parts = name.split('/');
    requireDrop(
      name.length <= 1024 &&
          parts.length <= 32 &&
          size >= -1 &&
          size <= maxBytes,
      'Invalid path or file size',
    );
    for (final p in parts) {
      requireDrop(
        p.isNotEmpty &&
            p.length <= 200 &&
            !p.startsWith('.') &&
            !RegExp(r'[\u007f-\u009f\u202a-\u202e\u2066-\u2069]').hasMatch(p),
        'Unsafe or hidden name',
      );
      try {
        PathGuard.validateName(p);
      } catch (_) {
        throw const FormatException('Name is not portable to Windows');
      }
    }
    final key = name.toLowerCase();
    requireDrop(!seen.containsKey(key), 'Duplicate file or folder name');
    if (parts.length > 1)
      requireDrop(
        seen[name.substring(0, name.lastIndexOf('/'))] == true,
        'Missing parent folder',
      );
    seen[key] = size == -1;
    if (size >= 0) sum += size;
    requireDrop(sum <= maxBytes, 'Transfer exceeds 64 GiB');
    items.add(DropItem(name, size));
  }
  return items;
}

int totalBytes(List<DropItem> list) =>
    list.fold<int>(0, (v, e) => e.folder ? v : v + e.size);
Future<Entry> readSource(String path) async {
  if (Platform.isAndroid &&
      !PathGuard.isInside(path, PathGuard.androidStorageRoot)) {
    final root = await (await getTemporaryDirectory()).resolveSymbolicLinks();
    final file = File(path);
    final canonical = await file.resolveSymbolicLinks();
    requireDrop(
      PathGuard.isInside(canonical, root) &&
          await FileSystemEntity.type(path, followLinks: false) ==
              FileSystemEntityType.file,
      'Select a local file using the Android picker.',
    );
    return Entry.read(canonical);
  } else {
    requireDrop(!privatePath(path), 'Hidden or protected location');
    await PathGuard.ensureSafeEntity(path, localBackend);
  }
  return Entry.read(path);
}

Future<List<DropItem>> prepareOffer(
  List<String> paths,
  DropCancel cancel,
) async {
  final result = <DropItem>[];
  Future<void> visit(String path, String relative, int depth) async {
    cancel.check();
    requireDrop(
      depth <= 32 && result.length < maxEntries,
      'Folder is too deep or contains too many items',
    );
    final e = await readSource(path);
    result.add(DropItem(relative, e.folder ? -1 : e.size, e));
    if (e.folder) {
      await for (final child in Directory(path).list(followLinks: false)) {
        if (child is Link || privatePath(child.path))
          throw const FormatException(
            'Remove links, private or hidden items from the selection',
          );
        await visit(
          child.path,
          '$relative/${PathGuard.basename(child.path)}',
          depth + 1,
        );
      }
    }
  }

  for (final path in paths) {
    await visit(path, PathGuard.basename(path), 1);
  }
  final rows = result.map((v) => v.row).toList();
  parseOffer(rows);
  requireDrop(
    utf8.encode(jsonEncode(rows)).length < controlLimit - 32,
    'File list too large',
  );
  return result;
}

void verifyHash(String actual, Object? expected) => requireDrop(
  actual == expected && RegExp(r'^[a-f0-9]{64}$').hasMatch(actual),
  'SHA-256 verification failed',
);

class _DigestSink implements Sink<Digest> {
  String? value;
  @override
  void add(Digest data) {
    value = data.toString();
  }

  @override
  void close() {}
}

class Inbox {
  final Directory work;
  final files = <String, String>{};
  final dirs = <Directory>[];
  Inbox._(this.work);
  static Future<Inbox> create(String root) async {
    requireDrop(!privatePath(root), 'Choose a public receiving folder');
    await PathGuard.ensureDestination(root, localBackend);
    final d = await Directory(root).createTemp('.sv-drop-');
    return Inbox._(d);
  }

  Future<String> pathFor(DropItem item) async {
    final path = item.name.split('/').fold<String>(work.path, PathGuard.join);
    requireDrop(
      !Platform.isWindows || path.length < 207,
      'Choose a shorter receiving path',
    );
    await PathGuard.ensureDestination(File(path).parent.path, localBackend);
    requireDrop(
      await FileSystemEntity.type(path, followLinks: false) ==
          FileSystemEntityType.notFound,
      'Filename conflict',
    );
    return path;
  }

  Future<void> receive(
    DropItem item,
    Wire wire,
    void Function(int) progress,
  ) async {
    final path = await pathFor(item);
    if (item.folder) {
      dirs.add(await Directory(path).create());
      return;
    }
    final file = await File(path).create(exclusive: true);
    final sink = _DigestSink(), hash = sha256.startChunkedConversion(sink);
    try {
      await PathGuard.ensureSafeEntity(path, localBackend);
      final handle = await file.open(mode: FileMode.append);
      try {
        requireDrop(await handle.length() == 0, 'Staging file changed');
        int left = item.size;
        while (left > 0) {
          final data = await wire.read(min(65536, left));
          wire.cancel.check();
          await handle.writeFrom(data);
          hash.add(data);
          left -= data.length;
          progress(data.length);
        }
        await handle.flush();
      } finally {
        await handle.close();
      }
    } finally {
      hash.close();
      files[path] = sink.value!;
    }
    verifyHash(files[path]!, await wire.expect('sha256'));
  }

  Future<String> publish(
    DropCancel cancel, {
    Wire? wire,
    void Function()? committing,
  }) async {
    final watch = Stopwatch()..start();
    await PathGuard.ensureDestination(work.path, localBackend);
    for (final entry in files.entries) {
      cancel.check();
      await PathGuard.ensureSafeEntity(entry.key, localBackend);
      final digest = await sha256
          .bind(
            File(entry.key).openRead().asyncMap((data) async {
              cancel.check();
              if (wire != null && watch.elapsed.inSeconds >= 8) {
                await wire.send('verified', false);
                watch.reset();
              }
              return data;
            }),
          )
          .single;
      verifyHash(digest.toString(), entry.value);
    }
    final known = {...files.keys, ...dirs.map((e) => e.path)};
    for (final dir in [work, ...dirs]) {
      await PathGuard.ensureDestination(dir.path, localBackend);
      await for (final entity in dir.list(followLinks: false)) {
        cancel.check();
        requireDrop(
          entity is! Link && known.remove(entity.path),
          'Staging directory changed',
        );
      }
    }
    requireDrop(known.isEmpty, 'Missing received file');
    final random = Random.secure();
    final suffix = List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    final target = PathGuard.join(work.parent.path, 'SmartVault Drop $suffix');
    requireDrop(
      await FileSystemEntity.type(target, followLinks: false) ==
          FileSystemEntityType.notFound,
      'Receiving folder conflict',
    );
    cancel.check();
    if (wire != null) {
      await wire.send('verified', true);
      await wire.expect('commit').timeout(const Duration(seconds: 15));
      cancel.check();
      committing?.call();
    }
    await PathGuard.ensureDestination(work.path, localBackend);
    requireDrop(
      await FileSystemEntity.type(target, followLinks: false) ==
          FileSystemEntityType.notFound,
      'Receiving folder conflict',
    );
    return (await work.rename(target)).path;
  }

  Future<void> cleanup() async {
    for (final entry in files.entries) {
      try {
        await PathGuard.ensureSafeEntity(entry.key, localBackend);
        final f = File(entry.key);
        if ((await sha256.bind(f.openRead()).single).toString() == entry.value)
          await f.delete();
      } catch (_) {}
    }
    for (final d in [...dirs.reversed, work]) {
      try {
        await PathGuard.ensureDestination(d.path, localBackend);
        if (await d.list(followLinks: false).isEmpty) await d.delete();
      } catch (_) {}
    }
  }
}

Future<void> sendFiles(
  List<DropItem> items,
  Wire wire,
  void Function(int) progress,
) async {
  for (final item in items) {
    wire.cancel.check();
    if (item.folder) continue;
    final source = item.source!;
    Future<void> check() async {
      final e = await readSource(source.path);
      requireDrop(
        !e.folder && e.modified == source.modified && e.size == item.size,
        'Source changed. Select again.',
      );
    }

    await check();
    int sent = 0;
    final sink = _DigestSink(), hash = sha256.startChunkedConversion(sink);
    await for (final chunk in File(source.path).openRead(0, item.size)) {
      await wire.cancel.checkpoint();
      await wire.write(chunk);
      hash.add(chunk);
      sent += chunk.length;
      progress(chunk.length);
    }
    hash.close();
    requireDrop(sent == item.size, 'Source shortened');
    await check();
    await wire.send('sha256', sink.value);
    await wire.expect('stored');
  }
}

Future<String> receiveFiles(
  List<DropItem> items,
  String folder,
  Wire wire,
  void Function(int) progress, {
  void Function()? committing,
}) async {
  final box = await Inbox.create(folder);
  bool published = false;
  try {
    await wire.send('accept');
    for (final item in items) {
      wire.cancel.check();
      await box.receive(item, wire, progress);
      if (!item.folder) await wire.send('stored');
    }
    await wire.expect('finish');
    final result = await box.publish(
      wire.cancel,
      wire: wire,
      committing: committing,
    );
    published = true;
    return result;
  } finally {
    if (!published) await box.cleanup();
  }
}
