import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import '../operations/operation_path_utils.dart';
import '../workspace/library.dart';

typedef CPath = OperationPathUtils;
const pictures = {'jpg', 'png', 'webp', 'bmp', 'gif', 'tiff', 'ico'};
const texts = {'txt', 'md'};
const sounds = {'wav', 'mp3', 'ogg', 'opus', 'flac', 'm4a', 'aac'};
const movies = {'mp4', 'mov', 'mkv', 'webm', 'avi'};
const resolutions = {
  '4K': 3840,
  '1440p': 2560,
  '1080p': 1920,
  '720p': 1280,
  '480p': 854,
  'Thumbnail': 256,
};
const aliases = {'jpeg': 'jpg', 'tif': 'tiff', 'markdown': 'md'};
String extension(String path) {
  final ext = CPath.basename(path).split('.').last.toLowerCase();
  return aliases[ext] ?? ext;
}

String stem(String path) {
  final name = CPath.basename(path);
  final i = name.lastIndexOf('.');
  return i > 0 ? name.substring(0, i) : name;
}

String identify(Uint8List bytes, String hint) {
  bool at(String value, [int offset = 0]) =>
      bytes.length >= offset + value.length &&
      String.fromCharCodes(bytes, offset, offset + value.length) == value;
  if (at('\xff\xd8\xff')) return 'jpg';
  if (at('\x89PNG\r\n\x1a\n')) return 'png';
  if (at('BM')) return 'bmp';
  if (at('GIF87a') || at('GIF89a')) return 'gif';
  if (at('II*\x00') || at('MM\x00*')) return 'tiff';
  if (at('\x00\x00\x01\x00')) return 'ico';
  if (at('RIFF')) {
    if (at('WEBP', 8)) return 'webp';
    if (at('WAVE', 8)) return 'wav';
    if (at('AVI ', 8)) return 'avi';
  }
  if (at('%PDF-')) return 'pdf';
  if (at('PK\x03\x04') && ['pptx', 'docx'].contains(hint)) return hint;
  if (at('ftyp', 4)) {
    if (['heic', 'avif', 'mif1', 'heix', 'avis'].any((v) => at(v, 8)))
      return 'unsupported';
    if (at('qt  ', 8)) return 'mov';
    return at('M4A ', 8) || hint == 'm4a' ? 'm4a' : 'mp4';
  }
  if (at('\x1a\x45\xdf\xa3'))
    return String.fromCharCodes(bytes).contains('webm') ? 'webm' : 'mkv';
  if (at('fLaC')) return 'flac';
  if (at('OggS'))
    return String.fromCharCodes(bytes).contains('OpusHead') ? 'opus' : 'ogg';
  if (at('ID3')) return hint == 'aac' ? 'aac' : 'mp3';
  if (bytes.length >= 2 && bytes[0] == 255 && (bytes[1] & 224) == 224)
    return bytes[1] & 6 == 0 ? 'aac' : 'mp3';
  if (texts.contains(hint) && !bytes.contains(0)) return hint;
  throw const FormatException('Unknown signature or unsupported input.');
}

class Source {
  final Entry entry;
  final String format, details;
  final int width, height, frames;
  final Set<String> targets;
  final double seconds;
  const Source(
    this.entry,
    this.format,
    this.targets, {
    this.details = '',
    this.width = 0,
    this.height = 0,
    this.frames = 1,
    this.seconds = 0,
  });
  String get path => entry.path;
  String get name => entry.name;
  bool get image => pictures.contains(format);
  bool get video => movies.contains(format);
  bool get audio => sounds.contains(format);
}

class Settings {
  final Map<String, dynamic> values;
  Settings([Map<String, dynamic> options = const {}])
    : values = Map.unmodifiable(options);
  String str(String key, [String fallback = '']) =>
      values[key] as String? ?? fallback;
  int integer(String key, [int fallback = 0]) =>
      values[key] as int? ?? fallback;
  bool flag(String key) => values[key] == true;
  String get target => str('target', 'jpg');
  int get quality => integer('quality', 85);
  String get size => str('size', 'Original');
  int get start => integer('start');
  int get end => integer('end');
  Settings withValue(String key, Object value) =>
      Settings({...values, key: value});
  String encode() => jsonEncode(values);
  factory Settings.decode(String s) =>
      Settings(jsonDecode(s) as Map<String, dynamic>);
  (int, int) dimensions(int w, int h) {
    if (w <= 0 || h <= 0) throw const FormatException('Invalid dimensions.');
    if (flag('square')) {
      w = h = math.min(w, h);
    }
    if (integer('turns').isOdd) {
      (w, h) = (h, w);
    }
    double ratio = 1;
    if (size == 'Custom') {
      final x = integer('width'), y = integer('height');
      if (x < 1 || y < 1 || x > 8192 || y > 8192)
        throw const FormatException('Use dimensions between 1 and 8192.');
      if (flag('stretch')) {
        if (!flag('upscale') && (x > w || y > h))
          throw const FormatException(
            'Enable enlargement or reduce the dimensions.',
          );
        return (x, y);
      }
      ratio = math.min(x / w, y / h);
    } else if (size == 'Percent') {
      ratio = integer('percent', 50) / 100;
    } else if (resolutions.containsKey(size)) {
      final longest = resolutions[size]!;
      final shortest = size == 'Thumbnail'
          ? longest
          : (longest * 9 / 16).round();
      ratio = math.min(longest / math.max(w, h), shortest / math.min(w, h));
    } else if (size != 'Original') {
      throw const FormatException('Unknown size preset.');
    }
    if (!flag('upscale')) ratio = math.min(ratio, 1.0);
    return (math.max(1, (w * ratio).round()), math.max(1, (h * ratio).round()));
  }

  void validate(Source s) {
    if (!s.targets.contains(target))
      throw const FormatException('Unavailable output for this source.');
    if (![72, 96, 144, 200, 300].contains(integer('dpi', 144)) ||
        quality < 1 ||
        quality > 100 ||
        integer('level', 6) < 0 ||
        integer('level', 6) > 9 ||
        integer('turns') < 0 ||
        integer('turns') > 3 ||
        integer('percent', 50) < 1 ||
        integer('percent', 50) > 200)
      throw const FormatException('Invalid image settings.');
    if (s.image && target != 'pdf' ||
        s.video && ['mp4', 'webm'].contains(target)) {
      final (w, h) = dimensions(s.width, s.height);
      if (s.video && (w < 2 || h < 2))
        throw const FormatException(
          'Video dimensions must be at least 2 pixels.',
        );
      if (w * h > 16000000 || w > 16384 || h > 16384)
        throw const FormatException('Output exceeds 16 megapixels.');
      if (target == 'ico' && (w > 256 || h > 256))
        throw const FormatException(
          'Choose Thumbnail for ICO (up to 256 pixels).',
        );
    }
    if (s.format == 'pdf' || s.frames > 1) {
      if (integer('page', 1) < 1 || integer('page', 1) > s.frames)
        throw const FormatException('Page or frame out of range.');
    }
    if (start < 0 ||
        end < 0 ||
        end > 86400 ||
        start > 86400 ||
        end > 0 && end <= start ||
        s.seconds > 0 && (start >= s.seconds || end > s.seconds + 0.01))
      throw const FormatException('Check trim points in seconds.');
    if (![0, 1, 2].contains(integer('channels')) ||
        ![
          0,
          8000,
          16000,
          22050,
          32000,
          44100,
          48000,
        ].contains(integer('rate')) ||
        ![64, 96, 128, 192, 256, 320].contains(integer('kbps', 128)) ||
        ![0, 24, 25, 30, 50, 60].contains(integer('fps')) ||
        integer('video', 3000) < 100 ||
        integer('video', 3000) > 50000)
      throw const FormatException('Invalid media settings.');
  }
}

String outputName(String path, String format, int index, String pattern) {
  final name = pattern
      .replaceAll('{n}', index.toString().padLeft(3, '0'))
      .replaceAll('{name}', stem(path));
  if (name.trim().isEmpty ||
      name.length > 180 ||
      name.toLowerCase().startsWith('.sv-'))
    throw const FormatException('Choose a valid output name.');
  final value = '$name.$format';
  CPath.validateName(value);
  return value;
}

Set<String> commonTargets(Iterable<Source> inputs) => inputs.isEmpty
    ? <String>{}
    : inputs.map((s) => s.targets).reduce((a, b) => a.intersection(b));

class Conversion {
  final Source source;
  final Settings options;
  final String output;
  final Entry? replace;
  const Conversion(this.source, this.options, this.output, {this.replace});
  void check() {
    options.validate(source);
    CPath.validateName(CPath.basename(output));
    if (CPath.samePath(output, source.path) ||
        extension(output) != options.target)
      throw const FormatException(
        'Use a different output path with the correct extension.',
      );
  }
}
