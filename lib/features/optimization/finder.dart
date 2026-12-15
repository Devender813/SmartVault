import 'dart:io';

import 'analysis.dart';

import 'package:crypto/crypto.dart';

import '../files/android_storage_category_service.dart';
import '../operations/operation_path_utils.dart';
import '../operations/operation_executor.dart';
import '../workspace/library.dart';

typedef PathRules = OperationPathUtils;
typedef Checkpoint = Future<void> Function();
const categories = [
  'Images',
  'Videos',
  'Audio',
  'Documents',
  'Archives',
  'Installers',
  'Other',
];
String categoryOf(String path) {
  final name = PathRules.basename(path);
  if ({
    'apk',
    'apks',
    'exe',
    'msi',
    'msix',
    'aab',
    'appx',
  }.contains(name.split('.').last.toLowerCase()))
    return 'Installers';
  final kind = AndroidStorageCategoryService.categoryFor(name).name;
  return kind[0].toUpperCase() + kind.substring(1);
}

bool within(String path, String root) =>
    PathRules.samePath(path, root) || PathRules.isInside(path, root);
bool covered(String path, Iterable<String> roots) =>
    roots.any((r) => within(path, r));
List<String> distinctRoots(Iterable<String> paths) {
  final result = <String>[];
  for (final p in paths) {
    if (covered(p, result)) continue;
    result.removeWhere((old) => PathRules.isInside(old, p));
    result.add(p);
  }
  return result;
}

bool protectedPath(String path) {
  final parts = PathRules.normalize(path).toLowerCase().split('/');
  const blocked = {
    'windows',
    'winnt',
    'system32',
    'program files',
    'program files (x86)',
    'programdata',
    'appdata',
    '.ssh',
    '.aws',
    '.gnupg',
    '.config',
    '.gradle',
    '.android',
    '.vscode',
    '.codex',
    '.idea',
    'node_modules',
    'msocache',
    'system32backup',
    'program files (arm)',
    'winreagent',
    'system volume information',
    r'$recycle.bin',
    'recovery',
    'config.msi',
    'perflogs',
    'windows.old',
    'android',
    'data_mirror',
    'lost.dir',
    'import_staging',
    'operation_recovery',
    '.git',
    '.dart_tool',
    'pagefile.sys',
    'hiberfil.sys',
    'swapfile.sys',
    'bootmgr',
    'boot',
    'efi',
    'ntuser.dat',
    'desktop.ini',
    'thumbs.db',
  };
  return parts.any(
    (s) =>
        blocked.contains(s) ||
        s.startsWith('.sv-') ||
        s.startsWith('.smartvault') ||
        s.startsWith('sv-preview-'),
  );
}

bool protectedFolder(String path) {
  final parent = Directory(path).parent.path;
  return protectedPath(path) ||
      PathRules.samePath(path, parent) ||
      PathRules.samePath(parent, Directory(parent).parent.path) ||
      PathRules.samePath(parent, PathRules.androidStorageRoot) ||
      {
        'desktop',
        'documents',
        'downloads',
        'download',
        'pictures',
        'music',
        'movies',
        'videos',
        'dcim',
        'camera',
        'users',
        'public',
        'notifications',
        'ringtones',
        'podcasts',
        'alarms',
        'audiobooks',
        'recordings',
      }.contains(PathRules.basename(path).toLowerCase());
}

class ScanOptions {
  final List<String> roots, excluded;
  final Set<String> kinds;
  final int minimum;
  final bool hidden;
  final String mode;
  ScanOptions(
    Iterable<String> paths, {
    this.mode = 'Selected folder',
    this.minimum = 0,
    this.hidden = false,
    Iterable<String> exclude = const [],
    Set<String> include = const {...categories},
  }) : roots = distinctRoots(paths),
       excluded = distinctRoots(exclude),
       kinds = Set.of(include);
  bool blocked(String path) =>
      protectedPath(path) ||
      covered(path, excluded) ||
      (!hidden &&
          PathRules.normalize(path).split('/').any((s) => s.startsWith('.')));
}

class ScanFile {
  final Entry entry;
  final String category;
  final DateTime changed;
  String? digest;
  String get path => entry.path;
  int get size => entry.size;
  ScanFile(this.entry, this.changed) : category = categoryOf(entry.path);
  static Future<ScanFile> inspect(String path) async {
    final stat = await FileStat.stat(path);
    if (stat.type != FileSystemEntityType.file)
      throw const FileSystemException('File unavailable');
    return ScanFile(Entry(path, false, stat.size, stat.modified), stat.changed);
  }

  Future<void> validate() async {
    await checkPath(path);
    final current = await FileStat.stat(path);
    if (current.type != FileSystemEntityType.file ||
        current.modified != entry.modified ||
        current.changed != changed ||
        current.size != size)
      throw FileSystemException('File changed since scan', path);
  }

  Future<String> hash(Checkpoint check, {void Function(int)? bytes}) async {
    await validate();
    int read = 0;
    final value = await sha256
        .bind(
          File(path).openRead().asyncMap((chunk) async {
            await check();
            read += chunk.length;
            if (read > size)
              throw const FileSystemException('File grew while reading');
            bytes?.call(chunk.length);
            return chunk;
          }),
        )
        .single;
    if (read != size) throw const FileSystemException('Short read');
    await validate();
    return value.toString();
  }
}

Future<void> checkPath(String path, {bool root = false}) async {
  if (protectedPath(path)) throw FileSystemException('Protected path', path);
  if (Platform.isWindows || Platform.isAndroid) {
    await PathRules.ensureSafeEntity(path, localBackend, allowRoot: root);
  } else if (!PathRules.samePath(
    await File(path).resolveSymbolicLinks(),
    path,
  )) {
    throw const FileSystemException('Redirected path');
  }
}

class MatchGroup {
  final String hash;
  final List<ScanFile> files;
  MatchGroup(this.hash, this.files);
  int get savings => files.first.size * (files.length - 1);
  ScanFile keep(String rule, Set<String> favorites, {String? preferred}) {
    final sorted = List.of(files);
    int rank(ScanFile f) => covered(f.path, favorites)
        ? 0
        : preferred != null && within(f.path, preferred)
        ? 1
        : 2;
    sorted.sort((a, b) {
      final priority = rank(a).compareTo(rank(b));
      if (priority != 0) return priority;
      final order = switch (rule) {
        'Oldest' => a.entry.modified.compareTo(b.entry.modified),
        'Newest' => b.entry.modified.compareTo(a.entry.modified),
        _ => a.path.length.compareTo(b.path.length),
      };
      return order != 0 ? order : a.path.compareTo(b.path);
    });
    return sorted.first;
  }
}

class ScanStats {
  int files = 0,
      folders = 0,
      skipped = 0,
      candidates = 0,
      groups = 0,
      savings = 0,
      hashed = 0,
      toHash = 0;
  String path = '', phase = 'Listing';
  Duration elapsed = Duration.zero, hashStarted = Duration.zero;
  double get speed {
    final ms = (elapsed - hashStarted).inMilliseconds;
    return phase == 'Verifying' && ms >= 1000 ? hashed * 1000 / ms : 0;
  }

  String get description =>
      '$phase · $files files · $folders folders · $skipped skipped';
}

class Inventory {
  final ScanOptions options;
  final stats = ScanStats();
  final breakdown = Breakdown();
  final files = <ScanFile>[];
  final groups = <MatchGroup>[];
  final empty = <String>[];
  final folders = <String, int>{};
  final DateTime date = DateTime.now();
  Inventory(this.options);
}

class DuplicateFinder {
  final Inventory data;
  final Checkpoint checkpoint;
  final Map<int, List<ScanFile>> buckets = {};
  DuplicateFinder(ScanOptions options, this.checkpoint)
    : data = Inventory(options);
  Future<Inventory> run() async {
    final opts = data.options, stats = data.stats;
    final pending = [...opts.roots];
    while (pending.isNotEmpty) {
      await checkpoint();
      final path = pending.removeLast();
      stats.path = path;
      if (opts.blocked(path)) {
        stats.skipped++;
        continue;
      }
      try {
        await checkPath(path, root: true);
        bool empty = true;
        await for (final entity in Directory(path).list(followLinks: false)) {
          await checkpoint();
          empty = false;
          final name = entity.path;
          if (entity is Link || opts.blocked(name)) {
            stats.skipped++;
            continue;
          }
          if (entity is Directory) {
            pending.add(name);
            continue;
          }
          if (entity is! File || !opts.kinds.contains(categoryOf(name)))
            continue;
          try {
            await checkPath(name);
            final file = await ScanFile.inspect(name);
            if (file.size < opts.minimum) continue;
            data.files.add(file);
            stats.files++;
            final list = buckets.putIfAbsent(file.size, () => []);
            list.add(file);
            if (list.length == 2) stats.candidates++;
          } on FileSystemException {
            stats.skipped++;
          } on OperationValidationException {
            stats.skipped++;
          }
        }
        stats.folders++;
        data.folders[path] = 0;
        if (empty && !opts.roots.contains(path) && !protectedFolder(path))
          data.empty.add(path);
      } on FileSystemException {
        stats.skipped++;
      } on OperationValidationException {
        stats.skipped++;
      }
    }
    if (stats.folders == 0)
      throw const FileSystemException(
        'No readable scan locations. Check permissions and exclusions.',
      );
    stats.phase = 'Verifying';
    stats.hashStarted = stats.elapsed;
    buckets.removeWhere((_, v) => v.length < 2);
    for (final pair in buckets.entries) {
      stats.toHash += pair.key * pair.value.length;
    }
    final aliases = <ScanFile>{};
    for (final bucket in buckets.values) {
      final matches = <String, List<ScanFile>>{};
      for (final file in bucket) {
        stats.path = file.path;
        await checkpoint();
        try {
          final digest = await file.hash(
            checkpoint,
            bytes: (n) => stats.hashed += n,
          );
          file.digest = digest;
          final copies = matches.putIfAbsent(digest, () => []);
          bool linked = false;
          for (final other in copies) {
            if (other.entry.modified != file.entry.modified) continue;
            await checkpoint();
            if (await FileSystemEntity.identical(file.path, other.path)) {
              linked = true;
              break;
            }
          }
          if (linked) {
            aliases.add(file);
            stats.skipped++;
            continue;
          }
          copies.add(file);
          if (copies.length == 2) stats.groups++;
          if (copies.length > 1) stats.savings += file.size;
        } on FileSystemException {
          stats.skipped++;
          aliases.add(file);
        } on OperationValidationException {
          stats.skipped++;
          aliases.add(file);
        }
      }
      for (final pair in matches.entries) {
        if (pair.value.length > 1)
          data.groups.add(MatchGroup(pair.key, pair.value));
      }
    }
    data.files.removeWhere(aliases.contains);
    stats.files = data.files.length;
    stats.phase = 'Summarizing';
    await data.breakdown.calculate(data, checkpoint);
    return data;
  }
}
