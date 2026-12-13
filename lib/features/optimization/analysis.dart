import 'dart:io';
import 'finder.dart';

const large = 'Large Files',
    old = 'Old Files',
    downloads = 'Downloads',
    installers = 'Installers',
    archives = 'Old archives',
    emptyFolders = 'Empty folders',
    matches = 'Exact duplicates';
const reasons = {
  matches: 'Matching size and full SHA-256. Review which copy to retain.',
  large: 'Over the selected size. Large files may be important.',
  old:
      'Last modified before the cutoff. This does not show when a file was last opened.',
  downloads: 'Files in Download or Downloads. Review before removal.',
  installers: 'Recognized installer extension. Keep installers you may need.',
  archives: 'Archive files last modified over 90 days ago.',
  emptyFolders:
      'No children were listed at scan time. Only empty directories can be removed.',
};
bool eligible(ScanFile f, String tool, DateTime now,
        {int size = 100000000, int days = 90}) =>
    switch (tool) {
      large => f.size > size,
      old => f.entry.modified.isBefore(now.subtract(Duration(days: days))),
      downloads => PathRules.normalize(f.path)
          .toLowerCase()
          .split('/')
          .any((part) => part == 'downloads' || part == 'download'),
      installers => f.category == 'Installers',
      archives => f.category == 'Archives' &&
          f.entry.modified.isBefore(now.subtract(const Duration(days: 90))),
      _ => true
    };

class Breakdown {
  final Map<String, int> totals = {}, counts = {}, sizes = {};
  final duplicatePaths = <String>{};
  final top = <ScanFile>[];
  final branches = <MapEntry<String, int>>[];
  final largestFolders = <MapEntry<String, int>>[];
  int total = 0, optional = 0, candidates = 0;
  Future<void> calculate(Inventory data, Checkpoint checkpoint) async {
    for (final g in data.groups) {
      for (final f in g.files) {
        duplicatePaths.add(f.path);
      }
    }
    final folders = data.folders;
    for (final f in data.files) {
      await checkpoint();
      total += f.size;
      totals.update(f.category, (n) => n + f.size, ifAbsent: () => f.size);
      final parent = File(f.path).parent.path;
      if (folders.containsKey(parent))
        folders[parent] = folders[parent]! + f.size;
      if (duplicatePaths.contains(f.path)) continue;
      bool counted = false;
      for (final tool in [large, old, downloads, installers, archives]) {
        if (!eligible(f, tool, data.date)) continue;
        counts.update(tool, (n) => n + 1, ifAbsent: () => 1);
        sizes.update(tool, (n) => n + f.size, ifAbsent: () => f.size);
        counted = true;
      }
      if (counted) {
        optional += f.size;
        candidates++;
      }
    }
    final children = folders.keys.toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    for (final key in children) {
      await checkpoint();
      final parent = Directory(key).parent.path;
      if (parent != key && folders.containsKey(parent))
        folders[parent] = folders[parent]! + folders[key]!;
    }
    final ranked = folders.entries
        .where((e) => e.value > 0 && !data.options.roots.contains(e.key))
        .toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    largestFolders.addAll(ranked.take(10));
    final roots = data.options.roots.toSet();
    branches.addAll(ranked
        .where((e) => roots.contains(Directory(e.key).parent.path))
        .take(8));
    data.files.sort((a, b) => b.size.compareTo(a.size));
    top.addAll(data.files.take(6));
  }
}
