import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import '../operations/operation_controller.dart';
import 'model.dart';

class Wave {
  final int rate, channels, offset, frames;
  const Wave(this.rate, this.channels, this.offset, this.frames);
  double get seconds => frames / rate;
  static Future<Wave> inspect(File file) async {
    final f = await file.open();
    try {
      final size = await f.length();
      final header = await f.read(12);
      if (header.length != 12 ||
          identify(header, 'wav') != 'wav' ||
          ByteData.sublistView(header).getUint32(4, Endian.little) + 8 > size)
        throw const FormatException('Invalid WAV header.');
      int rate = 0, channels = 0;
      for (var i = 0; i < 256; i++) {
        final chunk = await f.read(8);
        if (chunk.length < 8) break;
        final tag = String.fromCharCodes(chunk, 0, 4),
            length = ByteData.sublistView(chunk).getUint32(4, Endian.little),
            pos = await f.position();
        if (pos + length > size) throw const FormatException('Truncated WAV.');
        if (tag == 'fmt ' && length >= 16) {
          final fmt = ByteData.sublistView(await f.read(16));
          channels = fmt.getUint16(2, Endian.little);
          rate = fmt.getUint32(4, Endian.little);
          if (fmt.getUint16(0, Endian.little) != 1 ||
              fmt.getUint16(14, Endian.little) != 16 ||
              channels < 1 ||
              channels > 2 ||
              rate < 8000 ||
              rate > 192000 ||
              fmt.getUint16(12, Endian.little) != 2 * channels ||
              fmt.getUint32(8, Endian.little) != rate * channels * 2)
            throw const FormatException(
              'Requires 16-bit PCM WAV, mono or stereo.',
            );
        }
        if (tag == 'data' &&
            rate > 0 &&
            length > 0 &&
            length % (channels * 2) == 0)
          return Wave(rate, channels, pos, length ~/ (channels * 2));
        await f.setPosition(pos + length + length % 2);
      }
      throw const FormatException('Missing WAV data.');
    } finally {
      await f.close();
    }
  }
}

Uint8List waveHeader(int rate, int channels, int frames) {
  final size = frames * channels * 2;
  final bytes = Uint8List(44);
  void ascii(int i, String v) => bytes.setAll(i, v.codeUnits);
  ascii(0, 'RIFF');
  ascii(8, 'WAVEfmt ');
  ascii(36, 'data');
  ByteData.sublistView(bytes)
    ..setUint32(4, size + 36, Endian.little)
    ..setUint32(16, 16, Endian.little)
    ..setUint16(20, 1, Endian.little)
    ..setUint16(22, channels, Endian.little)
    ..setUint32(24, rate, Endian.little)
    ..setUint32(28, rate * channels * 2, Endian.little)
    ..setUint16(32, channels * 2, Endian.little)
    ..setUint16(34, 16, Endian.little)
    ..setUint32(40, size, Endian.little);
  return bytes;
}

Future<void> convertWave(
  Conversion job,
  File out,
  OperationController controller,
  void Function(String) report,
) async {
  final src = File(job.source.path), o = job.options;
  final info = await Wave.inspect(src);
  final channels = o.integer('channels') == 0
      ? info.channels
      : o.integer('channels');
  final rate = o.integer('rate') == 0 ? info.rate : o.integer('rate');
  final start = info.rate * o.start,
      last = o.end == 0
          ? info.frames
          : math.min(info.frames, info.rate * o.end);
  final frames = (last - start) * rate ~/ info.rate;
  if (frames <= 0 || frames * channels * 2 > 2000000000)
    throw const FormatException('Invalid or oversized WAV result.');
  final input = await src.open();
  try {
    final dest = await out.open(mode: FileMode.write);
    try {
      await dest.writeFrom(waveHeader(rate, channels, frames));
      final watch = Stopwatch()..start();
      for (int base = 0; base < frames; base += 4096) {
        await controller.checkpoint();
        final n = math.min(4096, frames - base);
        final first = start + base * info.rate ~/ rate;
        final end = math.min(
          last,
          start + ((base + n) * info.rate ~/ rate) + 2,
        );
        await input.setPosition(info.offset + first * info.channels * 2);
        final buf = ByteData.sublistView(
          await input.read((end - first) * info.channels * 2),
        );
        final result = ByteData(n * channels * 2);
        int sample(int i, int c) =>
            buf.getInt16(((i - first) * info.channels + c) * 2, Endian.little);
        for (int i = 0; i < n; i++) {
          final t = start + (base + i) * info.rate / rate;
          final left = t.floor(), right = math.min(left + 1, last - 1);
          double read(int c) =>
              sample(left, c) * (1 - (t - left)) +
              sample(right, c) * (t - left);
          for (int c = 0; c < channels; c++) {
            final value = channels == 1 && info.channels == 2
                ? (read(0) + read(1)) / 2
                : read(c % info.channels);
            result.setInt16(
              (i * channels + c) * 2,
              value.round().clamp(-32768, 32767).toInt(),
              Endian.little,
            );
          }
        }
        await dest.writeFrom(result.buffer.asUint8List());
        if (watch.elapsedMilliseconds >= 250) {
          report('${base + n} / $frames PCM frames');
          watch.reset();
        }
      }
      await dest.flush();
    } finally {
      await dest.close();
    }
  } finally {
    await input.close();
  }
}
