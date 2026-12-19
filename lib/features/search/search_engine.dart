import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import '../workspace/library.dart';
import '../studio/office.dart';
import '../operations/operation_path_utils.dart';
import '../files/android_storage_category_service.dart';

typedef PathGuard = OperationPathUtils;
const plainTypes = {
  'txt',
  'md',
  'csv',
  'json',
  'xml',
  'log',
  'yaml',
  'yml',
  'ini',
  'dart',
  'tsv',
  'srt',
};
bool privatePath(String path) {
  final p = path.replaceAll('\\', '/').toLowerCase();
  // Avoid scanning another Windows account when running with elevated access.
  if (Platform.isWindows && RegExp(r'^[a-z]:/users/[^/]+').hasMatch(p)) {
    final profile = Platform.environment['USERPROFILE'];
    if (profile != null &&
        !PathGuard.samePath(path, profile) &&
        !PathGuard.isInside(path, profile) &&
        !RegExp(r'^[a-z]:/users/public(/|$)').hasMatch(p))
      return true;
  }
  return p
          .split('/')
          .any(
            (n) =>
                n.startsWith('.') ||
                const {
                  'windows',
                  'program files',
                  'program files (x86)',
                  'programdata',
                  'appdata',
                  'system volume information',
                  r'$recycle.bin',
                  'recovery',
                  'config.msi',
                }.contains(n),
          ) ||
      RegExp(r'/android/(data|obb|sandbox)(/|$)').hasMatch(p);
}

class SearchSpec {
  final String name, content, extension, type, kind, root;
  final int? min, max;
  final DateTime? from, through;
  const SearchSpec({
    this.name = '',
    this.content = '',
    this.extension = '',
    this.type = 'All',
    this.kind = 'Any',
    this.root = '',
    this.min,
    this.max,
    this.from,
    this.through,
  });
  bool get empty =>
      name.isEmpty &&
      content.isEmpty &&
      extension.isEmpty &&
      type == 'All' &&
      kind == 'Any' &&
      min == null &&
      max == null &&
      from == null &&
      through == null;
  String encode() => jsonEncode([
    name,
    content,
    extension,
    type,
    kind,
    root,
    min,
    max,
    from?.toIso8601String(),
    through?.toIso8601String(),
  ]);
  static SearchSpec decode(String raw) {
    final a = jsonDecode(raw) as List;
    return SearchSpec(
      name: a[0],
      content: a[1],
      extension: a[2],
      type: a[3],
      kind: a[4],
      root: a[5],
      min: a[6],
      max: a[7],
      from: DateTime.tryParse('${a[8]}'),
      through: DateTime.tryParse('${a[9]}'),
    );
  }

  bool matches(Entry e) {
    if (!e.name.toLowerCase().contains(name.toLowerCase()) ||
        kind == 'Files' && e.folder ||
        kind == 'Folders' && !e.folder)
      return false;
    if (from != null && e.modified.isBefore(from!) ||
        through != null &&
            !e.modified.isBefore(
              DateTime(through!.year, through!.month, through!.day + 1),
            ))
      return false;
    if (e.folder)
      return extension.isEmpty &&
          type == 'All' &&
          content.isEmpty &&
          min == null &&
          max == null;
    return (extension.isEmpty ||
            extension
                .toLowerCase()
                .split(RegExp(r'[\s,]+'))
                .map((s) => s.replaceFirst(RegExp(r'^\.'), ''))
                .contains(e.extension)) &&
        (type == 'All' ||
            AndroidStorageCategoryService.categoryFor(e.path).name == type) &&
        (min == null || e.size >= min!) &&
        (max == null || e.size <= max!) &&
        (content.isEmpty ||
            (plainTypes.contains(e.extension) ||
                    const {'docx', 'pptx'}.contains(e.extension)) &&
                e.size <= 1048576);
  }

  int rank(Entry e) {
    final a = e.name.toLowerCase(), b = name.toLowerCase();
    return a == b
        ? 0
        : a.startsWith(b)
        ? 1
        : 2;
  }

  int compare(Entry a, Entry b, String order) {
    final v = switch (order) {
      'Date' => b.modified.compareTo(a.modified),
      'Size' => b.size.compareTo(a.size),
      'Relevance' => rank(a).compareTo(rank(b)),
      _ => 0,
    };
    return v != 0 ? v : a.name.toLowerCase().compareTo(b.name.toLowerCase());
  }
}

String officeText(Entry e) {
  final view = inspectOffice(e.path, e.extension);
  final text =
      view.blocks
          ?.expand(
            (b) => [b['text'], b['title'], b['right']].whereType<String>(),
          )
          .join('\n') ??
      view.text;
  if (text.length > 1048576)
    throw const FormatException('Office text too large');
  return text;
}

typedef SearchPage = ({List<Entry> hits, int scanned, int skipped, bool done});

class SearchRun {
  final _port = ReceivePort();
  Isolate? _worker;
  bool stopped = false;
  void cancel() {
    stopped = true;
    _worker?.kill(priority: Isolate.immediate);
    _port.close();
  }

  Stream<SearchPage> start(SearchSpec spec, List<String> roots) async* {
    if (stopped) return;
    try {
      _worker = await Isolate.spawn(
        _search,
        (spec, roots, _port.sendPort),
        onError: _port.sendPort,
        onExit: _port.sendPort,
      );
      if (stopped) return;
      await for (final m in _port) {
        if (stopped) return;
        if (m is! SearchPage)
          throw const FileSystemException('Search stopped unexpectedly');
        yield m;
        if (m.done) return;
      }
    } finally {
      cancel();
    }
  }
}

Future<void> _search((SearchSpec, List<String>, SendPort) args) async {
  final (q, roots, send) = args;
  final pending = roots.reversed.map(Directory.new).toList(), seen = <String>{};
  final hits = <Entry>[];
  int scanned = 0, skipped = 0, total = 0;
  final watch = Stopwatch()..start();
  void publish(bool done) {
    send.send((
      hits: List<Entry>.of(hits),
      scanned: scanned,
      skipped: skipped,
      done: done,
    ));
    hits.clear();
    watch.reset();
  }

  while (pending.isNotEmpty && total < 2000) {
    final dir = pending.removeLast();
    try {
      if (privatePath(dir.path) || !seen.add(PathGuard.normalize(dir.path)))
        continue;
      await PathGuard.ensureSafeEntity(dir.path, localBackend, allowRoot: true);
      await for (final item in dir.list(followLinks: false)) {
        scanned++;
        if (watch.elapsedMilliseconds > 180) publish(false);
        if (item is Link || privatePath(item.path)) continue;
        if (item is Directory) pending.add(item);
        if (!PathGuard.basename(item.path)
            .toLowerCase()
            .contains(q.name.toLowerCase()))
          continue;
        try {
          final e = await Entry.read(item.path);
          if (!q.matches(e)) continue;
          if (q.content.isNotEmpty) {
            await PathGuard.ensureSafeEntity(e.path, localBackend);
            final t = !plainTypes.contains(e.extension)
                ? officeText(e)
                : await File(e.path)
                      .openRead(0, e.size)
                      .transform(utf8.decoder)
                      .join();
            if (t.contains('\x00') ||
                !t.toLowerCase().contains(q.content.toLowerCase()))
              continue;
          }
          hits.add(e);
          total++;
          if (hits.length >= 80) publish(false);
          if (total == 2000) break;
        } catch (_) {
          skipped++;
        }
      }
    } catch (_) {
      skipped++;
    }
  }
  publish(true);
}
