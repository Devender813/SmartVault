import 'dart:convert';
import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';

import '../operations/operation_models.dart';
import '../operations/operation_path_utils.dart';
import '../files/android_storage_category_service.dart';

OperationBackend get localBackend => Platform.isAndroid
    ? OperationBackend.androidSharedStorage
    : OperationBackend.windows;

class Location {
  Location(this.path);
  String path;
  final back = <String>[], forward = <String>[];
  void visit(String next) {
    if (path == next) return;
    back.add(path);
    forward.clear();
    path = next;
  }

  void step(bool previous) {
    final from = previous ? back : forward;
    if (from.isEmpty) return;
    (previous ? forward : back).add(path);
    path = from.removeLast();
  }
}

class Entry {
  final String path;
  final bool folder;
  final int size;
  final DateTime modified;
  final String name;
  Entry(this.path, this.folder, this.size, this.modified)
    : name = OperationPathUtils.basename(path);
  String get extension =>
      folder || !name.contains('.') ? '' : name.split('.').last.toLowerCase();
  OperationItem get item => OperationItem(
    source: path,
    name: name,
    isDirectory: folder,
    sizeBytes: folder ? null : size,
  );
  static Future<Entry> read(String path) async {
    final type = await FileSystemEntity.type(path, followLinks: false);
    if (type != FileSystemEntityType.directory &&
        type != FileSystemEntityType.file)
      throw const FileSystemException('Missing, inaccessible or linked item');
    final stat = await FileStat.stat(path);
    if (stat.type != type) throw const FileSystemException('Item changed');
    return Entry(
      path,
      type == FileSystemEntityType.directory,
      stat.size,
      stat.modified,
    );
  }
}

class FolderView {
  bool grid = false, hidden = false, descending = false, foldersFirst = true;
  int width = 154;
  String sort = 'Name';
  AndroidStorageCategory? category;
  FolderView();
  FolderView.load(List<String>? data) {
    if (data == null || data.length != 7) return;
    grid = data[0] == 'true';
    hidden = data[1] == 'true';
    descending = data[2] == 'true';
    foldersFirst = data[3] == 'true';
    width = (int.tryParse(data[4]) ?? 154).clamp(110, 260).toInt();
    sort = data[5];
    category = AndroidStorageCategory.values
        .where((e) => e.name == data[6])
        .firstOrNull;
  }
  List<String> get settings => [
    '$grid',
    '$hidden',
    '$descending',
    '$foldersFirst',
    '$width',
    sort,
    category?.name ?? '',
  ];
  List<Entry> apply(List<Entry> input, String query) {
    final word = query.toLowerCase();
    final result = input
        .where(
          (e) =>
              (hidden || !e.name.startsWith('.')) &&
              e.name.toLowerCase().contains(word) &&
              (category == null ||
                  e.folder ||
                  AndroidStorageCategoryService.categoryFor(e.name) ==
                      category),
        )
        .toList();
    result.sort((a, b) {
      if (foldersFirst && a.folder != b.folder) return a.folder ? -1 : 1;
      final diff = switch (sort) {
        'Size' => a.size.compareTo(b.size),
        'Modified' => a.modified.compareTo(b.modified),
        'Type' => a.extension.compareTo(b.extension),
        _ => 0,
      };
      final order = diff == 0
          ? a.name.toLowerCase().compareTo(b.name.toLowerCase())
          : diff;
      return descending ? -order : order;
    });
    return result;
  }
}

Set<String> inverse(Iterable<Entry> entries, Set<String> selected) => {
  for (final e in entries)
    if (!selected.contains(e.path)) e.path,
};

Future<({int bytes, int items})> measure(
  List<Entry> entries, {
  bool Function()? stop,
}) async {
  int bytes = 0, items = 0;
  for (final e in entries) {
    if (!e.folder) {
      bytes += e.size;
      items++;
      continue;
    }
    await for (final child in Directory(
      e.path,
    ).list(recursive: true, followLinks: false)) {
      if (stop?.call() == true) throw const FileSystemException('Cancelled');
      if (child is File) bytes += await child.length();
      if (child is! Link) items++;
    }
  }
  return (bytes: bytes, items: items);
}

class Bookmark {
  final String path, label;
  final bool pin;
  const Bookmark(this.path, this.label, {this.pin = false});
}

class Library {
  final SharedPreferences prefs;
  Library(this.prefs);
  List<Bookmark> get favorites {
    final list = <Bookmark>[];
    for (final raw
        in prefs.getStringList('workspace.favorites') ?? <String>[]) {
      final data = jsonDecode(raw) as List;
      list.add(
        Bookmark(data[0] as String, data[1] as String, pin: data[2] as bool),
      );
    }
    return list..sort(
      (a, b) => a.pin == b.pin
          ? a.label.compareTo(b.label)
          : a.pin
          ? -1
          : 1,
    );
  }

  Future<void> save(Bookmark item, {bool remove = false}) async {
    final updated = favorites
      ..removeWhere((e) => OperationPathUtils.samePath(e.path, item.path));
    if (!remove) updated.add(item);
    if (!await prefs.setStringList(
      'workspace.favorites',
      updated.map((e) => jsonEncode([e.path, e.label, e.pin])).toList(),
    ))
      throw StateError('Could not save favorites');
  }
}

class TrashRecord {
  final String original, slot;
  final DateTime date;
  TrashRecord(this.original, this.slot, this.date);
  String get payload =>
      OperationPathUtils.join(slot, OperationPathUtils.basename(original));
  String get key => 'trash.v1.$slot';
  Future<void> persist(SharedPreferences prefs) async {
    if (!await prefs.setString(
      key,
      jsonEncode([original, date.toIso8601String()]),
    ))
      throw StateError('Trash metadata unavailable');
  }

  static List<TrashRecord> all(SharedPreferences prefs) {
    final records = <TrashRecord>[];
    for (final key in prefs.getKeys().where((k) => k.startsWith('trash.v1.'))) {
      final data = jsonDecode(prefs.getString(key)!) as List;
      final slot = key.substring('trash.v1.'.length);
      final source = data.first as String;
      if (!OperationPathUtils.basename(slot).startsWith('.sv-trash-') ||
          !OperationPathUtils.samePath(
            Directory(slot).parent.path,
            File(source).parent.path,
          ))
        continue;
      records.add(
        TrashRecord(source, slot, DateTime.parse(data.last as String)),
      );
    }
    return records;
  }
}
