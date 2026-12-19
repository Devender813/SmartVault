import 'package:smartvault/features/studio/office.dart';

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:smartvault/features/search/search_engine.dart';
import 'package:smartvault/features/workspace/library.dart';

void main() {
  final photo = Entry('Summer.PnG', false, 1024, DateTime(2026, 3, 1, 23, 59));
  final folder = Entry('Summer', true, 0, photo.modified);
  test('combined case-insensitive filters, bounds and saved criteria', () {
    final q = SearchSpec(
      name: 'MMer',
      extension: '.jpg, PNG',
      type: 'images',
      kind: 'Files',
      min: 1024,
      max: 1024,
      from: DateTime(2026, 3),
      through: DateTime(2026, 3),
      root: 'selected',
    );
    final saved = SearchSpec.decode(q.encode());
    expect(saved.root, q.root);
    expect(saved.matches(photo), isTrue);
    expect(saved.matches(folder), isFalse);
    expect(const SearchSpec(max: 1023).matches(photo), isFalse);
    expect(SearchSpec(from: DateTime(2026, 3, 2)).matches(photo), isFalse);
    expect(const SearchSpec(kind: 'Folders').matches(folder), isTrue);
    expect(
      const SearchSpec(name: 'summer').compare(folder, photo, 'Relevance'),
      lessThan(0),
    );
  });
  test('content filters reject oversized, binary and PDF inputs', () {
    const q = SearchSpec(content: 'hello');
    for (final s in ['test.pdf', 'test.bin']) {
      expect(q.matches(Entry(s, false, 10, photo.modified)), isFalse);
    }
    expect(
      q.matches(Entry('test.txt', false, 1048577, photo.modified)),
      isFalse,
    );
    expect(q.matches(Entry('test.MD', false, 1048576, photo.modified)), isTrue);
    expect(privatePath('/storage/emulated/0/Android/data/app'), isTrue);
    expect(privatePath(r'C:\Users\me\AppData\Local'), isTrue);
    expect(privatePath('/a/.sv-drop-tmp/a'), isTrue);
  });
  test('cancelled runs emit nothing', () async {
    final run = SearchRun()..cancel();
    expect(
      await run.start(const SearchSpec(name: 'x'), [
        Directory.current.path,
      ]).toList(),
      isEmpty,
    );
  });
  test('worker skips inaccessible paths, handles malformed input and refreshes deleted files', () async {
    final dir = await Directory.current.createTemp('sv-search-');
    addTearDown(() => dir.delete(recursive: true));
    final path = await dir.resolveSymbolicLinks();
    final good = await File(PathGuard.join(path, 'Agenda.md'))
        .writeAsString('Needle');
    await File(PathGuard.join(path, 'broken.txt')).writeAsBytes([255, 254]);
    final doc = await File(PathGuard.join(path, 'note.docx')).writeAsBytes(
      buildOffice('docx', [
        {'text': 'Quarterly memo'},
      ]),
    );
    expect(officeText(await Entry.read(doc.path)), contains('Quarterly memo'));
    final hidden = await dir.createTemp('.hidden');
    await File(PathGuard.join(hidden.path, 'private.txt'))
        .writeAsString('needle');
    Future<List<SearchPage>> scan() => SearchRun().start(
      const SearchSpec(content: 'nEeDle'),
      [path, PathGuard.join(path, 'missing')],
    ).toList();
    final pages = await scan();
    expect(pages.last.done, isTrue);
    expect(pages.last.skipped, greaterThanOrEqualTo(2));
    expect(pages.expand((p) => p.hits).single.name, 'Agenda.md');
    final task = SearchRun();
    for (int i = 0; i < 85; i++) {
      await File(PathGuard.join(path, 'batch-$i.txt')).create();
    }
    int events = 0;
    await for (final page in task.start(const SearchSpec(name: 'batch-'), [
      path,
    ])) {
      expect(page.done, isFalse, reason: 'Cancel while the scan is active.');
      events++;
      task.cancel();
    }
    expect(events, 1);
    await good.delete();
    expect((await scan()).expand((p) => p.hits), isEmpty);
  }, skip: !Platform.isWindows);
}
