import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';
import 'package:crypto/crypto.dart';
import 'package:xml/xml.dart';

import '../archives/zip_service.dart';
import 'formats.dart';

typedef Block = Map<String, dynamic>;
typedef OfficeView = ({List<Block>? blocks, String text});
const _ns = 'http://schemas.openxmlformats.org';
const _rel = '$_ns/officeDocument/2006/relationships';
const _draw = '$_ns/drawingml/2006/main';
const _ppt = '$_ns/presentationml/2006/main';
const _head = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>';
const layouts = [
  'Title',
  'Title and content',
  'Two columns',
  'Image and text',
  'Blank',
];
const _custom = 'customXml/item1.xml';
String _xml(String s) {
  if (RegExp(r'[\x00-\x08\x0b\x0c\x0e-\x1f\ufffe\uffff]').hasMatch(s))
    throw const FormatException('Remove unsupported control characters.');
  return const HtmlEscape(HtmlEscapeMode.element).convert(s);
}

String _rgb(String? name) =>
    (ink[name] ?? ink['Black']!).toRadixString(16).substring(2).toUpperCase();
String _rels(List<(String, String)> entries) =>
    '<Relationships xmlns="$_ns/package/2006/relationships">${[for (final (i, p) in entries.indexed) '<Relationship Id="rId${i + 1}" Type="$_rel/${p.$1}" Target="${p.$2}"/>'].join()}</Relationships>';
String _tree(String content) =>
    '<p:spTree><p:nvGrpSpPr><p:cNvPr id="1" name="Group"/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr><p:grpSpPr/>$content</p:spTree>';
const _names = 'xmlns:p="$_ppt" xmlns:a="$_draw" xmlns:r="$_rel"';
String _shape(
  int id,
  String text,
  int x,
  int y,
  int w,
  int h,
  int size,
  String color,
) {
  final lines = text
      .split('\n')
      .map(
        (s) =>
            '<a:p><a:r><a:rPr sz="${size * 100}"><a:solidFill><a:srgbClr val="$color"/></a:solidFill></a:rPr><a:t>${_xml(s)}</a:t></a:r></a:p>',
      )
      .join();
  return '<p:sp><p:nvSpPr><p:cNvPr id="$id" name="Text $id"/><p:cNvSpPr txBox="1"/><p:nvPr/></p:nvSpPr><p:spPr><a:xfrm><a:off x="$x" y="$y"/><a:ext cx="$w" cy="$h"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom><a:noFill/></p:spPr><p:txBody><a:bodyPr><a:normAutofit/></a:bodyPr><a:lstStyle/>$lines</p:txBody></p:sp>';
}

String _slide(Block b) {
  final color = _rgb(b['color']),
      bg = _rgb(b['bg'] ?? 'White'),
      layout = b['layout'];
  final two = layout == 'Two columns', photo = b['image'] != null;
  final shapes = [
    _shape(
      2,
      b['title'] ?? '',
      400000,
      layout == 'Title' ? 1650000 : 300000,
      11300000,
      1250000,
      38,
      color,
    ),
    _shape(
      3,
      b['text'] ?? '',
      400000,
      layout == 'Title' ? 3100000 : 1700000,
      two || photo ? 5300000 : 11300000,
      layout == 'Title' ? 3000000 : 4700000,
      b['size'] ?? 24,
      color,
    ),
    if (two)
      _shape(
        4,
        b['right'] ?? '',
        6100000,
        1700000,
        5500000,
        4700000,
        b['size'] ?? 24,
        color,
      ),
    if (photo)
      '<p:pic><p:nvPicPr><p:cNvPr id="5" name="Picture"/><p:cNvPicPr/><p:nvPr/></p:nvPicPr><p:blipFill><a:blip r:embed="rId2"/><a:stretch><a:fillRect/></a:stretch></p:blipFill><p:spPr><a:xfrm><a:off x="6100000" y="1700000"/><a:ext cx="5400000" cy="${b["height"]}"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></p:spPr></p:pic>',
  ].join();
  return '<p:sld $_names><p:cSld><p:bg><p:bgPr><a:solidFill><a:srgbClr val="$bg"/></a:solidFill></p:bgPr></p:bg>${_tree(shapes)}</p:cSld><p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr></p:sld>';
}

String _theme() {
  const colors = {
    'dk1': '172031',
    'lt1': 'FFFFFF',
    'dk2': '203050',
    'lt2': 'F0F4FA',
    'accent1': '3479CA',
    'accent2': '1B704C',
    'accent3': 'C04834',
    'accent4': '7846AA',
    'accent5': '327986',
    'accent6': 'C48434',
    'hlink': '225BC1',
    'folHlink': '603091',
  };
  const fill = '<a:solidFill><a:schemeClr val="phClr"/></a:solidFill>';
  const face =
      '<a:latin typeface="Arial"/><a:ea typeface=""/><a:cs typeface=""/>';
  return '<a:theme xmlns:a="$_draw" name="Studio"><a:themeElements><a:clrScheme name="Studio">${colors.entries.map((e) => '<a:${e.key}><a:srgbClr val="${e.value}"/></a:${e.key}>').join()}</a:clrScheme><a:fontScheme name="Studio"><a:majorFont>$face</a:majorFont><a:minorFont>$face</a:minorFont></a:fontScheme><a:fmtScheme name="Studio"><a:fillStyleLst>$fill$fill$fill</a:fillStyleLst><a:lnStyleLst>${'<a:ln w="12700">$fill</a:ln>' * 3}</a:lnStyleLst><a:effectStyleLst>${'<a:effectStyle><a:effectLst/></a:effectStyle>' * 3}</a:effectStyleLst><a:bgFillStyleLst>$fill$fill$fill</a:bgFillStyleLst></a:fmtScheme></a:themeElements></a:theme>';
}

String _paragraph(Block b, int n, int imageId) {
  if (b['table'] == true) {
    final rows = (b['text'] as String)
        .trim()
        .split('\n')
        .map((row) => row.split('|'))
        .toList();
    final cols = rows.first.length;
    if (cols < 2 ||
        cols > 6 ||
        rows.length > 40 ||
        rows.any((r) => r.length != cols))
      throw const FormatException(
        'Use up to 40 rows with 2–6 cells per row. Separate cells with |.',
      );
    final width = 8500 ~/ cols;
    final grid = '<w:gridCol w:w="$width"/>' * cols;
    final lines = ['top', 'left', 'bottom', 'right', 'insideH', 'insideV']
        .map((edge) => '<w:$edge w:val="single" w:sz="4" w:color="ABC1DA"/>')
        .join();
    final body = rows
        .map(
          (r) =>
              '<w:tr>${r.map((cell) => '<w:tc><w:tcPr><w:tcW w:w="$width" w:type="dxa"/></w:tcPr><w:p><w:r><w:t xml:space="preserve">${_xml(cell.trim())}</w:t></w:r></w:p></w:tc>').join()}</w:tr>',
        )
        .join();
    return '<w:tbl><w:tblPr><w:tblW w:w="8500" w:type="dxa"/><w:tblBorders>$lines</w:tblBorders></w:tblPr><w:tblGrid>$grid</w:tblGrid>$body</w:tbl><w:p/>';
  }
  final heading = b['heading'] == true;
  final align = {'Center': 'center', 'Right': 'right'}[b['align']] ?? 'left';
  final prefix = b['list'] == 'Bullets'
      ? '• '
      : b['list'] == 'Numbers'
      ? '$n. '
      : '';
  final size = (b['size'] ?? 14) * 2;
  final style =
      '<w:rPr>${heading || b["bold"] == true ? "<w:b/>" : ""}${b["italic"] == true ? "<w:i/>" : ""}<w:color w:val="${_rgb(b["color"])}"/><w:sz w:val="$size"/>${b["underline"] == true ? '<w:u w:val="single"/>' : ""}</w:rPr>';
  final value = _xml('$prefix${b["text"] ?? ""}')
      .replaceAll('\n', '</w:t><w:br/><w:t xml:space="preserve">');
  final h = b['height'];
  final picture = imageId == 0
      ? ''
      : '<w:r><w:br/><w:drawing><wp:inline><wp:extent cx="5400000" cy="$h"/><wp:docPr id="$imageId" name="Image $imageId"/><a:graphic><a:graphicData uri="$_ns/drawingml/2006/picture"><pic:pic><pic:nvPicPr><pic:cNvPr id="$imageId" name="Picture"/><pic:cNvPicPr/></pic:nvPicPr><pic:blipFill><a:blip r:embed="rId$imageId"/><a:stretch><a:fillRect/></a:stretch></pic:blipFill><pic:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="5400000" cy="$h"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></pic:spPr></pic:pic></a:graphicData></a:graphic></wp:inline></w:drawing></w:r>';
  return '<w:p><w:pPr>${b["break"] == true ? "<w:pageBreakBefore/>" : ""}<w:spacing w:after="${(b["spacing"] ?? 8) * 20}"/><w:jc w:val="$align"/>${heading ? '<w:outlineLvl w:val="0"/>' : ""}</w:pPr><w:r>$style<w:t xml:space="preserve">$value</w:t></w:r>$picture</w:p>';
}

Map<String, Uint8List> _parts(String ext, List<Block> blocks) {
  if (blocks.isEmpty ||
      blocks.length > 100 ||
      jsonEncode(blocks).length > 8000000)
    throw const FormatException(
      'Use 1–100 sections and less than 8 MB of draft data.',
    );
  final files = <String, Uint8List>{}, types = <String, String>{};
  void put(String path, String xml, [String? type]) {
    files[path] = utf8.encode('$_head$xml');
    if (type != null) types[path] = type;
  }

  final word = ext == 'docx';
  put(
    '_rels/.rels',
    _rels([
      ('officeDocument', word ? 'word/document.xml' : 'ppt/presentation.xml'),
    ]),
  );
  put(
    _custom,
    '<studio xmlns="urn:smartvault:studio:1">${base64.encode(utf8.encode(jsonEncode(blocks)))}</studio>',
  );
  for (final (i, b) in blocks.indexed) {
    if ([
          'title',
          'right',
          'text',
        ].any((key) => b[key] != null && b[key] is! String) ||
        !ink.containsKey(b['color'] ?? 'Black') ||
        !ink.containsKey(b['bg'] ?? 'White') ||
        ![0, 4, 8, 12, 16].contains(b['spacing'] ?? 8) ||
        !['Left', 'Center', 'Right'].contains(b['align'] ?? 'Left') ||
        !['None', 'Bullets', 'Numbers'].contains(b['list'] ?? 'None') ||
        (b['table'] == true && b['image'] != null) ||
        (b['layout'] == 'Two columns' && b['image'] != null)) {
      throw const FormatException('Invalid paragraph or slide settings.');
    }
    if (b['image'] != null) {
      if (b['height'] is! int || b['height'] < 1 || b['height'] > 4700000)
        throw const FormatException('Invalid image height.');
      files['${word ? "word" : "ppt"}/media/photo$i.jpg'] = base64.decode(
        b['image'],
      );
    }
    if (b['size'] != null && b['size'] is! int ||
        b['spacing'] != null && b['spacing'] is! int)
      throw const FormatException('Invalid formatting.');
  }
  if (word) {
    final rels = [('customXml', '../$_custom')];
    final body = StringBuffer();
    var number = 0;
    for (final (i, b) in blocks.indexed) {
      if (b['image'] != null) rels.add(('image', 'media/photo$i.jpg'));
      number = b['list'] == 'Numbers' ? number + 1 : 0;
      body.write(_paragraph(b, number, b['image'] == null ? 0 : rels.length));
    }
    put('word/_rels/document.xml.rels', _rels(rels));
    put(
      'word/document.xml',
      '<w:document xmlns:w="$_ns/wordprocessingml/2006/main" xmlns:r="$_rel" xmlns:wp="$_ns/drawingml/2006/wordprocessingDrawing" xmlns:a="$_draw" xmlns:pic="$_ns/drawingml/2006/picture"><w:body>$body<w:sectPr><w:pgSz w:w="11906" w:h="16838"/></w:sectPr></w:body></w:document>',
      'wordprocessingml.document.main',
    );
  } else {
    final rels = [('slideMaster', 'slideMasters/slideMaster1.xml')];
    final ids = StringBuffer();
    for (final (i, b) in blocks.indexed) {
      final name = 'slides/slide${i + 1}.xml';
      rels.add(('slide', name));
      ids.write('<p:sldId id="${256 + i}" r:id="rId${i + 2}"/>');
      put('ppt/$name', _slide(b), 'presentationml.slide');
      put(
        'ppt/slides/_rels/slide${i + 1}.xml.rels',
        _rels([
          ('slideLayout', '../slideLayouts/slideLayout1.xml'),
          if (b['image'] != null) ('image', '../media/photo$i.jpg'),
        ]),
      );
    }
    rels.add(('customXml', '../$_custom'));
    put('ppt/_rels/presentation.xml.rels', _rels(rels));
    put(
      'ppt/presentation.xml',
      '<p:presentation $_names><p:sldMasterIdLst><p:sldMasterId id="2147483648" r:id="rId1"/></p:sldMasterIdLst><p:sldIdLst>$ids</p:sldIdLst><p:sldSz cx="12192000" cy="6858000"/><p:notesSz cx="6858000" cy="9144000"/></p:presentation>',
      'presentationml.presentation.main',
    );
    put(
      'ppt/slideMasters/slideMaster1.xml',
      '<p:sldMaster $_names><p:cSld>${_tree("")}</p:cSld><p:clrMap bg1="lt1" tx1="dk1" bg2="lt2" tx2="dk2" accent1="accent1" accent2="accent2" accent3="accent3" accent4="accent4" accent5="accent5" accent6="accent6" hlink="hlink" folHlink="folHlink"/><p:sldLayoutIdLst><p:sldLayoutId id="2147483649" r:id="rId1"/></p:sldLayoutIdLst></p:sldMaster>',
      'presentationml.slideMaster',
    );
    put(
      'ppt/slideMasters/_rels/slideMaster1.xml.rels',
      _rels([
        ('slideLayout', '../slideLayouts/slideLayout1.xml'),
        ('theme', '../theme/theme1.xml'),
      ]),
    );
    put(
      'ppt/slideLayouts/slideLayout1.xml',
      '<p:sldLayout $_names type="blank"><p:cSld name="Blank">${_tree("")}</p:cSld><p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr></p:sldLayout>',
      'presentationml.slideLayout',
    );
    put(
      'ppt/slideLayouts/_rels/slideLayout1.xml.rels',
      _rels([('slideMaster', '../slideMasters/slideMaster1.xml')]),
    );
    put('ppt/theme/theme1.xml', _theme(), 'theme');
  }
  put(
    '[Content_Types].xml',
    '<Types xmlns="$_ns/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Default Extension="jpg" ContentType="image/jpeg"/>${types.entries.map((e) => '<Override PartName="/${e.key}" ContentType="application/vnd.openxmlformats-officedocument.${e.value}+xml"/>').join()}</Types>',
  );
  return files;
}

Uint8List buildOffice(String ext, List<Block> blocks) {
  if (!['docx', 'pptx'].contains(ext))
    throw const FormatException('Unsupported Office format.');
  final archive = Archive();
  _parts(
    ext,
    blocks,
  ).forEach((key, value) => archive.addFile(ArchiveFile.bytes(key, value)));
  return ZipEncoder().encodeBytes(archive);
}

XmlDocument _parse(Uint8List bytes) {
  final source = utf8.decode(bytes);
  if (source.contains('<!') || '<'.allMatches(source).length > 80000)
    throw const FormatException(
      'Unsupported XML declarations or excessive document structure.',
    );
  return XmlDocument.parse(source);
}

OfficeView inspectOffice(String path, String ext) {
  final files = <String, Uint8List>{};
  ZipService.read(
    path,
    const ZipLimits(bytes: 24 * 1048576, count: 800),
    visit: (m, file) {
      if (m.directory) return;
      if (m.encrypted ||
          m.size > 12 * 1048576 ||
          m.name.toLowerCase().endsWith('.bin'))
        throw const FormatException(
          'Encrypted, embedded or oversized Office content is unsupported.',
        );
      final buffer = OutputMemoryStream();
      file.decompress(buffer);
      if (buffer.length != m.size)
        throw const FormatException('Invalid Office package size.');
      files[m.name] = buffer.getBytes();
    },
  );
  final main = ext == 'docx' ? 'word/document.xml' : 'ppt/presentation.xml';
  if (!files.containsKey(main) ||
      !files.containsKey('[Content_Types].xml') ||
      !files.containsKey('_rels/.rels'))
    throw const FormatException('Invalid Office document.');
  final doc = _parse(files[main]!);
  if (doc.rootElement.localName !=
      (ext == 'docx' ? 'document' : 'presentation'))
    throw const FormatException('Wrong Office format.');
  if (files.containsKey(_custom)) {
    try {
      final model = _parse(files[_custom]!).rootElement;
      if (model.localName == 'studio') {
        final data = jsonDecode(utf8.decode(base64.decode(model.innerText)));
        final blocks = (data as List).cast<Block>().toList();
        final expected = _parts(ext, blocks);
        if (expected.length == files.length &&
            expected.entries.every(
              (e) =>
                  files.containsKey(e.key) &&
                  sha256.convert(e.value) == sha256.convert(files[e.key]!),
            )) {
          for (final b in blocks) {
            if (b['image'] != null) decodePhoto(base64.decode(b['image']));
            if (b['size'] != null &&
                    ![
                      10,
                      12,
                      14,
                      16,
                      18,
                      20,
                      24,
                      28,
                      32,
                      36,
                      40,
                      48,
                    ].contains(b['size']) ||
                b['layout'] != null && !layouts.contains(b['layout']))
              throw const FormatException('Unknown style');
          }
          return (blocks: blocks, text: '');
        }
      }
    } catch (_) {
      /* Modified or unsupported content stays read-only. */
    }
  }
  String extract(XmlDocument d) => d.descendantElements
      .where((e) => e.localName == 't')
      .map((e) => e.innerText)
      .join(' ');
  if (ext == 'docx') return (blocks: null, text: extract(doc));
  final slides =
      files.keys
          .where((p) => RegExp(r'^ppt/slides/slide\d+\.xml$').hasMatch(p))
          .toList()
        ..sort(
          (a, b) => a.length == b.length
              ? a.compareTo(b)
              : a.length.compareTo(b.length),
        );
  return (
    blocks: null,
    text: slides.map((p) => '$p\n${extract(_parse(files[p]!))}').join('\n\n'),
  );
}

Future<OfficeView> readOffice(String path, String ext) =>
    Isolate.run(() => inspectOffice(path, ext));
Future<Uint8List> createOffice(String ext, List<Block> data) =>
    Isolate.run(() => buildOffice(ext, data));
