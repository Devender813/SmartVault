import 'dart:typed_data';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:image/image.dart' as im;
import 'package:path_provider/path_provider.dart';
import 'package:pdfrx/pdfrx.dart';

import '../studio/formats.dart';
import '../studio/office.dart';
import '../studio/document_job.dart';
import '../operations/operation_controller.dart';
import '../workspace/library.dart';
import 'model.dart';
import 'pictures.dart';
import 'media.dart';

Future<Entry> checkedInput(String path) async {
  if (Platform.isAndroid &&
      path.startsWith('${(await getTemporaryDirectory()).path}/')) {
    if (await File(path).resolveSymbolicLinks() != path)
      throw const FormatException('Linked cache entry.');
  } else {
    await CPath.ensureSafeEntity(path, localBackend);
  }
  final e = await Entry.read(path);
  if (e.folder || e.size > 2147483648 || e.size == 0)
    throw const FormatException('Use nonempty local files up to 2 GiB.');
  return e;
}

Future<Source> inspectSource(String path) async {
  final e = await checkedInput(path);
  final prefix = await File(path)
      .openRead(0, math.min(e.size, 4096))
      .fold<BytesBuilder>(BytesBuilder(), (b, v) => b..add(v));
  final hint = extension(path), kind = identify(prefix.takeBytes(), hint);
  if (!{
    ...pictures,
    ...texts,
    ...movies,
    ...sounds,
    'docx',
    'pptx',
    'pdf',
  }.contains(hint))
    throw const FormatException('Unsupported file type.');
  if (hint != kind)
    throw FormatException('File extension .$hint disagrees with $kind data.');
  if (pictures.contains(kind)) return Isolate.run(() => pictureInfo(e, kind));
  if (texts.contains(kind)) {
    await readText(path);
    return Source(e, kind, {
      'pdf',
      'docx',
      if (kind == 'md') 'txt',
    }, details: 'UTF-8');
  }
  if (kind == 'docx' || kind == 'pptx') {
    if (e.size > 24 * 1048576)
      throw const FormatException('Office package exceeds 24 MiB.');
    await readOffice(path, kind);
    return Source(e, kind, {'txt'}, details: 'Text extraction only');
  }
  if (kind == 'pdf') {
    final doc = await _open(path);
    try {
      return Source(
        e,
        kind,
        {'png', 'jpg', 'txt'},
        frames: doc.pages.length,
        details: '${doc.pages.length} pages',
      );
    } finally {
      await doc.dispose();
    }
  }
  return inspectMedia(e, kind);
}

Future<PdfDocument> _open(String path) async {
  if (await File(path).length() > 100 * 1048576)
    throw const FormatException('PDF exceeds 100 MiB.');
  await pdfrxFlutterInitialize();
  final doc = await PdfDocument.openFile(path);
  if (doc.isEncrypted || doc.pages.isEmpty || doc.pages.length > 1000) {
    await doc.dispose();
    throw const FormatException(
      'Choose an unprotected PDF with 1–1,000 pages.',
    );
  }
  return doc;
}

const Layout paper = (
  paper: 'A4',
  width: 210.0,
  height: 297.0,
  landscape: false,
  margin: 30,
  background: 'White',
  fit: 'Fit',
  quality: 'Balanced',
  size: 12,
  color: 'Black',
  align: 'Left',
  numbers: true,
  font: 'Noto Sans',
);
Future<Uint8List> _createPdf(String text, String? photo, ByteData font) =>
    Isolate.run(
      () => composePdf(
        paper,
        '',
        photo == null ? text : null,
        photo == null ? [] : [(path: photo, turns: 0, square: false)],
        font,
      ),
    );
Future<Uint8List> _encodePage(Uint8List bytes, int w, int h, Settings opts) =>
    Isolate.run(
      () => encodePicture(
        im.Image.fromBytes(
          width: w,
          height: h,
          bytes: bytes.buffer,
          bytesOffset: bytes.offsetInBytes,
          numChannels: 4,
          order: im.ChannelOrder.bgra,
        ),
        opts,
      ),
    );

Future<Uint8List> convertDocument(
  Conversion job,
  OperationController controller,
  void Function(String) tell,
) async {
  final s = job.source, o = job.options;
  String text = '';
  if (s.format == 'pdf') {
    final doc = await _open(s.path);
    try {
      if (o.target != 'txt') {
        final p = doc.pages[o.integer('page', 1) - 1];
        final scale = o.integer('dpi', 144) / 72;
        final w = (p.width * scale).round(), h = (p.height * scale).round();
        if (w < 1 || h < 1 || w * h > 12000000 || w > 16384 || h > 16384)
          throw const FormatException('Page too large. Reduce DPI.');
        final bitmap = await p.render(
          fullWidth: w.toDouble(),
          fullHeight: h.toDouble(),
          backgroundColor: 0xffffffff,
        );
        if (bitmap == null) throw const FormatException('Cannot render page.');
        try {
          return await _encodePage(
            Uint8List.fromList(bitmap.pixels),
            bitmap.width,
            bitmap.height,
            o,
          );
        } finally {
          bitmap.dispose();
        }
      }
      final buffer = StringBuffer();
      for (final p in doc.pages) {
        await controller.checkpoint();
        if (p.pageNumber == 1 || p.pageNumber % 5 == 0)
          tell('Reading page ${p.pageNumber} of ${doc.pages.length}');
        buffer.writeln((await p.loadText())?.fullText ?? '');
        if (buffer.length > 1048576)
          throw const FormatException('Text exceeds 1 MiB.');
      }
      text = buffer.toString();
    } finally {
      await doc.dispose();
    }
  } else if (texts.contains(s.format)) {
    text = await readText(s.path);
  } else if (!s.image) {
    final view = await readOffice(s.path, s.format);
    text =
        view.blocks
            ?.map(
              (b) => [
                b['title'],
                b['text'],
                b['right'],
              ].whereType<String>().join('\n'),
            )
            .join('\n\n') ??
        view.text;
  }
  if (!s.image && text.trim().isEmpty)
    throw const FormatException('No extractable text. OCR is unavailable.');
  if (o.target == 'txt') {
    final bytes = utf8.encode(text);
    if (bytes.length > 1048576)
      throw const FormatException('Text exceeds 1 MiB.');
    return bytes;
  }
  if (o.target == 'docx') {
    if (text.length > 30000)
      throw const FormatException('Use up to 30,000 characters.');
    return createOffice('docx', [
      {'text': text},
    ]);
  }
  return _createPdf(
    text,
    s.image ? s.path : null,
    await rootBundle.load('assets/studio/NotoSans-Regular.ttf'),
  );
}

class ConversionTask implements ConversionWork {
  final Conversion job;
  ConversionTask(this.job);
  Source get source => job.source;
  @override
  String get format => job.options.target;
  @override
  String get label => '${source.name} → ${format.toUpperCase()}';
  @override
  Future<void> validateSource() async {
    job.check();
    final now = await checkedInput(source.path);
    if (now.size != source.entry.size || now.modified != source.entry.modified)
      throw const FormatException('Source changed. Select it again.');
  }

  @override
  Future<void> write(
    File file,
    OperationController controller,
    void Function(String) progress,
  ) async {
    Future<void> checkStaging() async {
      await CPath.ensureSafeEntity(file.path, localBackend);
      if (await file.length() != 0)
        throw const FormatException('Staging file changed.');
    }

    await validateSource();
    await checkStaging();
    await controller.checkpoint();
    progress(label);
    if (source.video || source.audio) {
      await writeMedia(job, file, controller, progress);
      return;
    }
    final s = source, options = job.options;
    final bytes = s.image && format != 'pdf'
        ? await Isolate.run(() => renderPicture(s, options))
        : await convertDocument(job, controller, progress);
    if (bytes.length > 100 * 1048576)
      throw const FormatException('Converted file exceeds 100 MiB.');
    await controller.checkpoint();
    await checkStaging();
    await file.writeAsBytes(bytes, flush: true);
  }

  @override
  Future<void> verify(File file) async {
    final path = file.path, kind = format;
    if (await file.length() == 0) throw const FormatException('Empty output.');
    if ((source.audio || source.video) && kind != "png") {
      await verifyMedia(job, file);
      return;
    }
    if (pictures.contains(kind)) {
      if (await file.length() > 100 * 1048576)
        throw const FormatException('Image output exceeds 100 MiB.');
      final expected = source.image
          ? job.options.dimensions(source.width, source.height)
          : null;
      await Isolate.run(() => verifyPicture(path, kind, expected));
    } else {
      await verifyDocument(path);
    }
  }
}
