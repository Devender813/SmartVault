import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smartvault/features/workspace/library.dart';

void main() {
  test('favorites survive reload and support label, pin and removal', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final library = Library(prefs);
    await library.save(const Bookmark('one', 'File'));
    await library.save(const Bookmark('one', 'Updated', pin: true));
    await prefs.reload();
    final b = Library(prefs).favorites.single;
    expect(b.pin, isTrue);
    expect(b.label, 'Updated');
    await library.save(b, remove: true);
    expect(library.favorites, isEmpty);
  });
  test('tabs keep separate history and discard stale forward paths', () {
    final a = Location('a')
          ..visit('b')
          ..step(true),
        b = Location('c');
    expect(a.path, 'a');
    a.step(false);
    expect(a.path, 'b');
    a.step(true);
    a.visit('d');
    expect(a.forward, isEmpty);
    expect(b.path, 'c');
  });
  test('sorting, filters, inversion and saved options', () {
    final date = DateTime.utc(2024);
    final list = [
      Entry('a', false, 2, date),
      Entry('b', false, 4, date),
      Entry('.x', false, 6, date),
      Entry('z', true, 0, date),
    ];
    final view = FolderView()
      ..sort = 'Size'
      ..descending = true;
    final shown = FolderView.load(view.settings).apply(list, '');
    expect(shown.map((e) => e.name), ['z', 'b', 'a']);
    expect(inverse(shown, {'b'}), {'a', 'z'});
    expect(view.apply(list, 'B').single.name, 'b');
  });
  test('folder properties and recoverable location survive reload', () async {
    final root = await Directory.systemTemp.createTemp('sv-test-');
    addTearDown(() => root.delete(recursive: true));
    final file = await File('${root.path}/sample.txt').writeAsString('abc');
    expect((await measure([await Entry.read(root.path)])).bytes, 3);
    final slot = await root.createTemp('.sv-trash-');
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final row = TrashRecord(file.path, slot.path, DateTime.now());
    await row.persist(prefs);
    await file.rename(row.payload);
    await prefs.reload();
    final saved = TrashRecord.all(prefs).single;
    await File(saved.payload).rename(saved.original);
    expect(await file.readAsString(), 'abc');
  });
}
