import 'dart:convert';
import 'dart:io';
import 'package:shared_preferences/shared_preferences.dart';
import '../operations/operation_manager.dart';

import '../studio/document_job.dart';
import '../workspace/library.dart';
import 'engine.dart';
import 'model.dart';

enum Collision { keepBoth, skip, replace }

typedef Batch = ({List<Conversion> jobs, List<String> skipped});
Future<Batch> planBatch(List<Source> files, Settings options, String folder,
    String pattern, Collision policy,
    {Set<String> protected = const {}, bool beside = false}) async {
  if (!beside) await CPath.ensureDestination(folder, localBackend);
  if (files.isEmpty || files.length > 50)
    throw const FormatException('Choose 1–50 files.');
  final reserved = <String>{
    ...protected.map(CPath.normalize),
    ...files.map((s) => CPath.normalize(s.path))
  };
  final jobs = <Conversion>[], skipped = <String>[];
  for (final (i, s) in files.indexed) {
    options.validate(s);
    final dir = beside ? File(s.path).parent.path : folder;
    if (beside) await CPath.ensureDestination(dir, localBackend);
    final name = outputName(s.path, options.target, i + 1, pattern);
    var path = CPath.join(dir, name);
    Entry? old;
    var suffix = 1;
    var skip = false;
    while (true) {
      final taken = reserved.contains(CPath.normalize(path));
      final type = await FileSystemEntity.type(path, followLinks: false);
      if (!taken && type == FileSystemEntityType.notFound) break;
      if (policy == Collision.skip) {
        skip = true;
        skipped.add(s.name);
        break;
      }
      if (policy == Collision.replace && suffix == 1) {
        if (taken || type != FileSystemEntityType.file)
          throw const FormatException(
              'Cannot replace a source, duplicate output, directory or link. Use Keep both.');
        await CPath.ensureSafeEntity(path, localBackend);
        old = await Entry.read(path);
        break;
      }
      if (suffix > 1000)
        throw const FormatException('Too many name conflicts.');
      path = CPath.join(dir, '${stem(name)} (${suffix++}).${options.target}');
    }
    if (skip) continue;
    reserved.add(CPath.normalize(path));
    jobs.add(Conversion(s, options, path, replace: old)..check());
  }
  return (jobs: jobs, skipped: skipped);
}

const historyKey = 'converter.history.1', presetKey = 'converter.presets.1';

class Receipt {
  final String id, input, output, format;
  final int bytes;
  final Settings options;
  Receipt(
      this.id, this.input, this.output, this.format, this.bytes, this.options);
  String encode() =>
      jsonEncode([id, input, output, format, bytes, options.values]);
  factory Receipt.decode(String raw) {
    final a = jsonDecode(raw) as List;
    return Receipt(a[0], a[1], a[2], a[3], a[4], Settings(a[5]));
  }
}

List<Receipt> receipts(SharedPreferences prefs) {
  final list = <Receipt>[];
  for (final row in prefs.getStringList(historyKey) ?? <String>[]) {
    try {
      list.add(Receipt.decode(row));
    } catch (_) {
      continue;
    }
  }
  return list;
}

Future<String> enqueueConversion(
    OperationManager manager, Conversion job) async {
  final task = ConversionTask(job);
  return DocumentExecutor.submit(
      manager,
      DocumentPlan([job.output], [job.source.path], null,
          conversion: task, replace: job.replace));
}

Future<void> rememberConversion(
    SharedPreferences prefs, String id, Conversion job) async {
  final row = Receipt(id, job.source.path, job.output, job.source.format,
      job.source.entry.size, job.options);
  final existing = prefs.getStringList(historyKey) ?? <String>[];
  if (!await prefs
      .setStringList(historyKey, [row.encode(), ...existing.take(99)]))
    throw const FormatException('Could not save conversion details.');
}

Map<String, Settings> presets(SharedPreferences prefs) {
  final items = <String, Settings>{};
  for (final str in prefs.getStringList(presetKey) ?? <String>[]) {
    try {
      final a = jsonDecode(str) as List;
      items[a.first] = Settings(a.last);
    } catch (_) {
      continue;
    }
  }
  return items;
}

Future<void> savePresets(
    SharedPreferences prefs, Map<String, Settings> items) async {
  if (items.length > 40 || items.keys.any((k) => k.isEmpty || k.length > 48))
    throw const FormatException(
        'Use up to 40 presets with 1–48 character names.');
  if (!await prefs.setStringList(presetKey, [
    for (final e in items.entries) jsonEncode([e.key, e.value.values])
  ])) throw const FormatException('Preset storage unavailable.');
}

Map<String, Settings> recommended(Set<String> available) => {
      if (available.contains('jpg')) ...{
        'High quality JPEG': Settings({'target': 'jpg', 'quality': 95}),
        'Small JPEG':
            Settings({'target': 'jpg', 'quality': 67, 'size': '720p'}),
        'Social square': Settings({
          'target': 'jpg',
          'square': true,
          'size': 'Custom',
          'width': 1080,
          'height': 1080
        }),
        '1080p image': Settings({'target': 'jpg', 'size': '1080p'})
      },
      if (available.contains('webp'))
        'Balanced WebP': Settings({'target': 'webp', 'quality': 82}),
      if (available.contains('png'))
        'PNG': Settings({'target': 'png', 'level': 8}),
      if (available.contains('wav'))
        'Mono 16 kHz':
            Settings({'target': 'wav', 'rate': 16000, 'channels': 1}),
      if (available.contains('mp3'))
        for (final n in [128, 256])
          'MP3 $n kbps': Settings({'target': 'mp3', 'kbps': n}),
      if (available.contains('flac'))
        'Lossless FLAC': Settings({'target': 'flac'}),
      if (available.contains('m4a')) 'AAC audio': Settings({'target': 'm4a'}),
      if (available.contains('mp4') && Platform.isWindows)
        for (final s in ['1080p', '720p', '480p'])
          'MP4 $s': Settings({
            'target': 'mp4',
            'size': s,
            'video': s == '1080p'
                ? 5000
                : s == '720p'
                    ? 2400
                    : 900
          })
    };
