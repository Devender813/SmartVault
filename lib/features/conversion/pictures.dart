import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as im;

import '../workspace/library.dart';
import 'model.dart';

const imageOutputs = {'jpg', 'png', 'webp', 'bmp', 'gif', 'tiff', 'ico'};
im.Image decodePicture(Uint8List bytes, String kind, {int page = 1}) {
  if (bytes.length > 100 * 1048576 || identify(bytes, kind) != kind)
    throw const FormatException('Unexpected image signature.');
  final old = im.Decoder.defaultMaxPixels;
  im.Decoder.defaultMaxPixels = 16000000;
  try {
    final im.Decoder decoder = switch (kind) {
      'png' => im.PngDecoder(),
      'jpg' => im.JpegDecoder(),
      'bmp' => im.BmpDecoder(),
      'webp' => im.WebPDecoder(),
      'gif' => im.GifDecoder(),
      'tiff' => im.TiffDecoder(),
      'ico' => im.IcoDecoder(),
      _ => throw const FormatException('Unsupported image.'),
    };
    final info = decoder.startDecode(bytes);
    final count = math.max(1, decoder.numFrames());
    if (info == null ||
        (kind != 'ico' && (info.width < 1 || info.height < 1)) ||
        count > 250 ||
        info.width * info.height * count > 16000000 ||
        info.width > 16384 ||
        info.height > 16384 ||
        page < 1 ||
        page > count)
      throw const FormatException(
        'Invalid image or more than 16 MP across frames.',
      );
    if (count > 1 && !['gif', 'webp'].contains(kind))
      throw const FormatException(
        'Multi-page or multi-size images require a dedicated editor.',
      );
    final image = decoder.decode(bytes);
    if (image == null || image.numFrames != count)
      throw const FormatException('Cannot decode every image frame.');
    return image;
  } finally {
    im.Decoder.defaultMaxPixels = old;
  }
}

Source pictureInfo(Entry e, String kind) {
  if (e.size > 32 * 1048576)
    throw const FormatException('Use images up to 32 MiB.');
  final decoded = decodePicture(File(e.path).readAsBytesSync(), kind);
  final frame = im.bakeOrientation(decoded.frames.first);
  final count = decoded.numFrames;
  return Source(
    e,
    kind,
    {
      ...imageOutputs,
      if (count == 1 && ['png', 'jpg', 'webp', 'bmp'].contains(kind)) 'pdf',
    },
    width: frame.width,
    height: frame.height,
    frames: count,
    details:
        '${frame.width} × ${frame.height}${frame.hasAlpha ? " · alpha" : ""}${count > 1 ? " · $count frames, extract one only" : ""}',
  );
}

Uint8List encodePicture(im.Image frame, Settings options) {
  final kind = options.target;
  // Rebuild from pixels so EXIF, GPS, comments and embedded profiles cannot carry over.
  final rgb = frame.convert(
    format: im.Format.uint8,
    numChannels: 4,
    noAnimation: true,
  );
  final buffer = rgb.getBytes(order: im.ChannelOrder.rgba);
  var clean = im.Image.fromBytes(
    width: rgb.width,
    height: rgb.height,
    bytes: buffer.buffer,
    bytesOffset: buffer.offsetInBytes,
    numChannels: 4,
    order: im.ChannelOrder.rgba,
  );
  if (['jpg', 'bmp', 'gif'].contains(kind)) {
    final bg = options.str('background', 'White');
    final canvas = im.Image(width: clean.width, height: clean.height);
    canvas.clear(
      bg == 'Black'
          ? im.ColorRgb8(0, 0, 0)
          : bg == 'Navy'
          ? im.ColorRgb8(18, 30, 50)
          : im.ColorRgb8(255, 255, 255),
    );
    im.compositeImage(canvas, clean);
    clean = canvas;
  }
  return switch (kind) {
    'jpg' => im.encodeJpg(clean, quality: options.quality),
    'png' => im.encodePng(clean, level: options.integer('level', 6)),
    'webp' => im.encodeWebP(
      clean,
      lossless: options.flag('lossless'),
      quality: options.quality,
    ),
    'bmp' => im.encodeBmp(clean),
    'tiff' => im.encodeTiff(clean),
    'gif' => im.encodeGif(clean),
    'ico' => im.encodeIco(clean),
    _ => throw const FormatException('Unsupported image output.'),
  };
}

Uint8List renderPicture(Source source, Settings options) {
  options.validate(source);
  final page = options.integer('page', 1);
  final decoded = decodePicture(
    File(source.path).readAsBytesSync(),
    source.format,
    page: page,
  );
  if (decoded.numFrames != source.frames)
    throw const FormatException('Frame count changed.');
  var frame = im.bakeOrientation(
    decoded.frames[page - 1].convert(
      noAnimation: true,
      numChannels: 4,
      format: im.Format.uint8,
    ),
  );
  if (frame.width != source.width || frame.height != source.height)
    throw const FormatException('Image dimensions changed.');
  if (options.flag('square')) {
    final side = math.min(frame.width, frame.height);
    frame = im.copyCrop(
      frame,
      x: (frame.width - side) ~/ 2,
      y: (frame.height - side) ~/ 2,
      width: side,
      height: side,
    );
  }
  if (options.integer('turns') != 0)
    frame = im.copyRotate(frame, angle: 90 * options.integer('turns'));
  final (w, h) = options.dimensions(source.width, source.height);
  if (frame.width != w || frame.height != h)
    frame = im.copyResize(
      frame,
      width: w,
      height: h,
      interpolation: im.Interpolation.linear,
    );
  return encodePicture(frame, options);
}

void verifyPicture(String path, String kind, (int, int)? expected) {
  final image = decodePicture(File(path).readAsBytesSync(), kind);
  if (image.numFrames != 1 ||
      expected != null && (image.width, image.height) != expected)
    throw const FormatException('Incorrect output dimensions or frame count.');
}
