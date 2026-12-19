import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as im;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

Future<String> readText(String path) async {
  final file = File(path);
  if (await file.length() > 1048576)
    throw const FormatException('The editor supports UTF-8 up to 1 MB.');
  final b = await file.readAsBytes();
  if (b.contains(0))
    throw const FormatException('Binary or UTF-16 text is unsupported.');
  try {
    return utf8.decode(b);
  } on FormatException {
    throw const FormatException('Open a UTF-8 text file.');
  }
}

List<int> pageRange(String value, int count) {
  if (count < 1 || count > 1000)
    throw const FormatException('Use 1 to 1,000 pages.');
  if (value.trim().isEmpty) return List.generate(count, (i) => i);
  final result = <int>[];
  for (final token in value.split(',')) {
    final m = RegExp(r'^(\d+)(?:\s*-\s*(\d+))?$').firstMatch(token.trim());
    if (m == null)
      throw const FormatException('Use pages or ranges such as 1, 3-5.');
    final start = int.tryParse(m[1]!) ?? 0,
        end = int.tryParse(m[2] ?? m[1]!) ?? 0;
    if (start < 1 ||
        end < start ||
        end > count ||
        result.length + end - start + 1 > 1000)
      throw FormatException('Invalid range for $count pages.');
    for (var i = start; i <= end; i++) {
      result.add(i - 1);
    }
  }
  return result;
}

List<List<int>> splitPlan(String mode, String input, int count) {
  final all = pageRange('', count);
  if (mode == 'Odd' || mode == 'Even')
    return [all.where((i) => i.isEven == (mode == 'Odd')).toList()];
  if (mode == 'Ranges') {
    final groups = input.split(';');
    if (groups.length > 100 || groups.any((s) => s.trim().isEmpty))
      throw const FormatException('Separate output groups with semicolons.');
    return groups.map((s) => pageRange(s, count)).toList();
  }
  if (mode == 'Selection') return [pageRange(input, count)];
  final step = mode == 'Each page' ? 1 : int.tryParse(input) ?? 0;
  if (step < 1 || step > count)
    throw const FormatException('Choose a positive interval within this PDF.');
  return [
    for (int i = 0; i < count; i += step)
      all.sublist(i, math.min(count, i + step)),
  ];
}

const paperSizes = {
  'A3': PdfPageFormat.a3,
  'A4': PdfPageFormat.a4,
  'A5': PdfPageFormat.a5,
  'Letter': PdfPageFormat.letter,
  'Legal': PdfPageFormat.legal,
};
const ink = {
  'Black': 0xff172031,
  'Blue': 0xff235bb9,
  'Red': 0xffb73542,
  'White': 0xffffffff,
  'Cream': 0xfffff8e8,
};
typedef Photo = ({String path, int turns, bool square});
typedef Sheet = ({double width, double height, Uint8List jpg});
typedef Stamp = ({
  String text,
  Uint8List? image,
  int size,
  String color,
  int opacity,
  int degrees,
  String position,
  List<int> pages,
});
typedef Layout = ({
  String paper,
  double width,
  double height,
  bool landscape,
  int margin,
  String background,
  String fit,
  String quality,
  int size,
  String color,
  String align,
  bool numbers,
  String font,
});
pw.Font safeFont(ByteData bytes, String value, String family) {
  if (family != 'Noto Sans') {
    if (value.runes.any((r) => r > 126))
      throw const FormatException('Choose Noto Sans for non-ASCII text.');
    return family == 'Times' ? pw.Font.times() : pw.Font.courier();
  }
  final map = TtfParser(bytes).charToGlyphIndexMap;
  for (final r in value.runes) {
    if (r != 10 && r != 13 && (map[r] ?? 0) == 0)
      throw FormatException(
        'The selected font lacks U+${r.toRadixString(16)}. Change the text before export.',
      );
  }
  return pw.Font.ttf(bytes);
}

im.Image decodePhoto(Uint8List bytes) {
  final decoder = im.findDecoderForData(bytes);
  if (decoder == null ||
      decoder is! im.JpegDecoder &&
          decoder is! im.PngDecoder &&
          decoder is! im.WebPDecoder &&
          decoder is! im.BmpDecoder)
    throw const FormatException('Unsupported image.');
  final info = decoder.startDecode(bytes);
  if (info == null ||
      info.width * info.height > 16000000 ||
      decoder.numFrames() > 1)
    throw const FormatException('Use still images up to 16 megapixels.');
  final frame = decoder.decodeFrame(0);
  if (frame == null) throw const FormatException('Image could not be decoded.');
  return im.bakeOrientation(frame);
}

Future<Uint8List> composePdf(
  Layout l,
  String title,
  String? body,
  List<Photo> photos,
  ByteData fontData,
) async {
  final doc = pw.Document(title: title, creator: 'SmartVault');
  final bg = PdfColor.fromInt(ink[l.background]!);
  pw.PageTheme theme([int? w, int? h]) {
    final paper =
        paperSizes[l.paper] ??
        (l.paper == 'Original'
            ? PdfPageFormat(
                w!.toDouble() + 2 * l.margin,
                h!.toDouble() + 2 * l.margin,
              )
            : PdfPageFormat(
                l.width * PdfPageFormat.mm,
                l.height * PdfPageFormat.mm,
              ));
    if (paper.width > 14400 ||
        paper.height > 14400 ||
        math.min(paper.width, paper.height) <= l.margin * 2 + 60)
      throw const FormatException('Check paper dimensions and margins.');
    return pw.PageTheme(
      pageFormat: l.paper == 'Original'
          ? paper
          : l.landscape
          ? paper.landscape
          : paper.portrait,
      margin: pw.EdgeInsets.all(l.margin.toDouble()),
      buildBackground: (_) =>
          pw.FullPage(ignoreMargins: true, child: pw.Container(color: bg)),
    );
  }

  if (photos.isNotEmpty) {
    var pixels = 0;
    for (final photo in photos) {
      var frame = decodePhoto(await File(photo.path).readAsBytes());
      pixels += frame.width * frame.height;
      if (pixels > 80000000)
        throw const FormatException('Reduce the batch below 80 megapixels.');
      if (photo.turns != 0)
        frame = im.copyRotate(frame, angle: 90 * photo.turns);
      if (photo.square) {
        final side = math.min(frame.width, frame.height);
        frame = im.copyCrop(
          frame,
          x: (frame.width - side) ~/ 2,
          y: (frame.height - side) ~/ 2,
          width: side,
          height: side,
        );
      }
      final page = theme(frame.width, frame.height);
      final maxSide = {
        'High': 3600,
        'Balanced': 2200,
        'Small': 1200,
      }[l.quality]!;
      if (math.max(frame.width, frame.height) > maxSide)
        frame = frame.width > frame.height
            ? im.copyResize(frame, width: maxSide)
            : im.copyResize(frame, height: maxSide);
      final image = pw.MemoryImage(
        frame.hasAlpha
            ? im.encodePng(frame)
            : im.encodeJpg(
                frame,
                quality: {'High': 95, 'Balanced': 84, 'Small': 65}[l.quality]!,
              ),
      );
      doc.addPage(
        pw.Page(
          pageTheme: page,
          build: (_) => pw.Center(
            child: pw.ClipRect(
              child: pw.Image(
                image,
                fit: l.fit == 'Fill'
                    ? pw.BoxFit.cover
                    : l.fit == 'Center'
                    ? pw.BoxFit.scaleDown
                    : pw.BoxFit.contain,
              ),
            ),
          ),
        ),
      );
    }
  } else if (body != null) {
    if (title.length > 200)
      throw const FormatException(
        'Use up to 200 characters for the PDF title.',
      );
    if (body.length > 50000 || body.split('\n').length > 2000)
      throw const FormatException(
        'Text PDFs support 50,000 characters and 2,000 lines.',
      );
    final text = body
        .replaceAll('\t', '    ')
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n');
    final font = safeFont(fontData, title + text, l.font);
    final style = pw.TextStyle(
      font: font,
      fontSize: l.size.toDouble(),
      color: PdfColor.fromInt(ink[l.color]!),
    );
    final align = {
      'Left': pw.TextAlign.left,
      'Right': pw.TextAlign.right,
      'Center': pw.TextAlign.center,
      'Justify': pw.TextAlign.justify,
    }[l.align]!;
    doc.addPage(
      pw.MultiPage(
        pageTheme: theme(),
        maxPages: 300,
        footer: l.numbers
            ? (c) => pw.Center(child: pw.Text('${c.pageNumber}', style: style))
            : null,
        build: (_) => [
          if (title.isNotEmpty)
            pw.Text(
              title,
              style: style.copyWith(fontSize: l.size + 6.0),
              textAlign: align,
            ),
          pw.Text(
            text,
            style: style,
            textAlign: align,
            overflow: pw.TextOverflow.span,
          ),
        ],
      ),
    );
  } else {
    doc.addPage(pw.Page(pageTheme: theme(), build: (_) => pw.SizedBox()));
  }
  return doc.save();
}

Uint8List pageJpeg(Uint8List data, int w, int h, int quality) => im.encodeJpg(
  im.Image.fromBytes(
    width: w,
    height: h,
    bytes: data.buffer,
    bytesOffset: data.offsetInBytes,
    order: im.ChannelOrder.bgra,
    numChannels: 4,
  ),
  quality: quality,
);
Future<Uint8List> flattened(
  List<Sheet> pages,
  Stamp? stamp,
  ByteData bytes,
) async {
  final doc = pw.Document(creator: 'SmartVault');
  final font = stamp == null ? null : safeFont(bytes, stamp.text, 'Noto Sans');
  final markBytes = stamp?.image;
  final mark = markBytes == null
      ? null
      : pw.MemoryImage(im.encodePng(decodePhoto(markBytes)));
  for (final (i, s) in pages.indexed) {
    final base = pw.MemoryImage(s.jpg);
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat(s.width, s.height, marginAll: 0),
        build: (_) => pw.Stack(
          children: [
            pw.Image(
              base,
              width: s.width,
              height: s.height,
              fit: pw.BoxFit.fill,
            ),
            if (stamp != null && stamp.pages.contains(i))
              pw.Positioned.fill(
                child: pw.Padding(
                  padding: const pw.EdgeInsets.all(22),
                  child: pw.Align(
                    alignment: stamp.position == 'Top'
                        ? pw.Alignment.topCenter
                        : stamp.position == 'Bottom'
                        ? pw.Alignment.bottomCenter
                        : pw.Alignment.center,
                    child: pw.Opacity(
                      opacity: stamp.opacity / 100,
                      child: pw.Transform.rotate(
                        angle: stamp.degrees * math.pi / 180,
                        child: mark != null
                            ? pw.Image(mark, width: stamp.size * 3.0)
                            : pw.Text(
                                stamp.text,
                                style: pw.TextStyle(
                                  font: font,
                                  fontSize: stamp.size.toDouble(),
                                  color: PdfColor.fromInt(ink[stamp.color]!),
                                ),
                              ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
  return doc.save();
}

Map<String, dynamic> officeImage(Uint8List bytes) {
  final frame = decodePhoto(bytes);
  final small = im.copyResize(frame, width: math.min(frame.width, 1200));
  if (small.height / small.width > 4)
    throw const FormatException('Crop this tall image before inserting it.');
  return {
    'image': base64.encode(im.encodeJpg(small, quality: 86)),
    'height': math.min(4700000, (5400000 * small.height / small.width).round()),
  };
}
