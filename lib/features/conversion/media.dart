import 'dart:typed_data';
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import '../operations/operation_controller.dart';
import '../workspace/library.dart';
import 'model.dart';
import 'wave.dart';

const _channel = MethodChannel('smartvault/media');
const encoders = {
  'mp3': 'libmp3lame',
  'flac': 'flac',
  'ogg': 'libvorbis',
  'opus': 'libopus',
  'm4a': 'aac',
  'aac': 'aac',
  'wav': 'pcm_s16le',
  'mp4': 'libx264',
  'webm': 'libvpx-vp9',
  'png': 'png',
};
const muxers = {
  'mp3': 'mp3',
  'flac': 'flac',
  'ogg': 'ogg',
  'opus': 'opus',
  'm4a': 'ipod',
  'aac': 'adts',
  'wav': 'wav',
  'mp4': 'mp4',
  'webm': 'webm',
  'png': 'image2',
};
const demuxers = {
  'mp3': 'mp3',
  'flac': 'flac',
  'ogg': 'ogg',
  'opus': 'ogg',
  'm4a': 'mov',
  'aac': 'aac',
  'wav': 'wav',
  'mp4': 'mov',
  'mov': 'mov',
  'webm': 'matroska',
  'mkv': 'matroska',
  'avi': 'avi',
  'png': 'png_pipe',
};

class DesktopMedia {
  static String? _bin;
  static bool get enabled => _bin != null;
  static Set<String> writable = {};
  static Set<String> readable = {};
  static Set<String> decoders = {};
  static String get location =>
      '${Platform.environment["ProgramFiles"]}\\FFmpeg\\bin';
  static Future<void> enable() async {
    if (!Platform.isWindows) throw const FormatException('Windows only.');
    for (final name in ['ffmpeg', 'ffprobe']) {
      final path = '$location\\$name.exe';
      await CPath.ensureSafeEntity(path, localBackend);
      final result = await Process.run(path, [
        '-version',
      ], runInShell: false).timeout(const Duration(seconds: 8));
      if (result.exitCode != 0 ||
          !result.stdout.toString().startsWith('$name version '))
        throw const FormatException('Cannot verify media tool version.');
    }
    Future<Set<String>> list(String arg) async {
      final result = await Process.run('$location\\ffmpeg.exe', [
        '-hide_banner',
        arg,
      ], runInShell: false).timeout(const Duration(seconds: 8));
      if (result.exitCode != 0)
        throw const FormatException('Media capability check failed.');
      return {
        for (final line in const LineSplitter().convert(
          result.stdout.toString(),
        ))
          if (line.trim().split(RegExp(r'\s+')).length >= 2)
            ...line.trim().split(RegExp(r'\s+'))[1].split(','),
      };
    }

    final codecs = await list('-encoders'), containers = await list('-muxers');
    readable = await list('-demuxers');
    decoders = await list('-decoders');
    writable = {
      for (final k in encoders.keys)
        if (codecs.contains(encoders[k]) &&
            containers.contains(muxers[k]) &&
            readable.contains(demuxers[k]))
          k,
    };
    _bin = location;
  }

  static List<String> input(String path, String kind) => [
    '-protocol_whitelist',
    'file',
    '-max_alloc',
    '268435456',
    '-f',
    demuxers[kind]!,
    if (demuxers[kind] == 'mov') ...[
      '-enable_drefs',
      '0',
      '-use_absolute_path',
      '0',
    ],
    '-i',
    path,
  ];
  static Future<String> run(
    String name,
    List<String> args, {
    OperationController? controller,
    void Function(String)? progress,
  }) async {
    if (!enabled)
      throw const FormatException(
        'Enable the trusted FFmpeg installation first.',
      );
    final path = '$_bin\\$name.exe';
    await CPath.ensureSafeEntity(path, localBackend);
    final process = await Process.start(
      path,
      args,
      runInShell: false,
      includeParentEnvironment: false,
      environment: {'SystemRoot': Platform.environment['SystemRoot'] ?? ''},
    );
    final result = StringBuffer();
    final err = process.stderr.drain<void>();
    final stdout = process.stdout
        .transform(const Utf8Decoder(allowMalformed: true))
        .transform(const LineSplitter())
        .forEach((line) {
          if (name == 'ffprobe') {
            if (result.length > 65536) {
              process.kill();
              return;
            }
            result.writeln(line);
          } else if (line.startsWith('out_time='))
            progress?.call('Encoded ${line.substring(9)}');
        });
    final timer = Timer.periodic(const Duration(milliseconds: 200), (_) {
      if (controller?.isCancelled == true) process.kill();
    });
    try {
      final code = await process.exitCode.timeout(
        Duration(seconds: name == 'ffprobe' ? 20 : 3600),
        onTimeout: () {
          process.kill();
          return process.exitCode;
        },
      );
      await Future.wait([err, stdout]);
      await controller?.checkpoint();
      if (code != 0)
        throw const FormatException(
          'The local backend rejected the stream or encoding options.',
        );
      return result.toString();
    } finally {
      timer.cancel();
    }
  }

  static Future<Map<String, dynamic>> probe(String path, String kind) async {
    final text = await run('ffprobe', [
      '-v',
      'error',
      '-show_entries',
      'stream=codec_name,codec_type,width,height,r_frame_rate,channels,sample_rate:format=duration',
      '-of',
      'json',
      ...input(path, kind),
    ]);
    final info = jsonDecode(text);
    final streams = (info['streams'] as List).cast<Map<String, dynamic>>();
    final video = streams.where((v) => v['codec_type'] == 'video').firstOrNull;
    final audio = streams.where((v) => v['codec_type'] == 'audio').firstOrNull;
    return {
      'width': video?['width'] ?? 0,
      'height': video?['height'] ?? 0,
      'video': video?['codec_name'],
      'audio': audio?['codec_name'],
      'fps': video?['r_frame_rate'] ?? '',
      'duration': double.tryParse('${info["format"]?["duration"]}') ?? 0.0,
    };
  }
}

Future<Map<String, dynamic>> probe(String path, String kind) async {
  if (Platform.isAndroid)
    return await _channel.invokeMapMethod<String, dynamic>('probe', {
          'path': path,
        }) ??
        {};
  if (!DesktopMedia.enabled || !DesktopMedia.readable.contains(demuxers[kind]))
    throw const FormatException(
      'Enable a compatible FFmpeg installation in File Converter.',
    );
  return DesktopMedia.probe(path, kind);
}

Future<Source> inspectMedia(Entry entry, String kind) async {
  if (kind == 'wav') {
    final info = await Wave.inspect(File(entry.path));
    return Source(
      entry,
      kind,
      {'wav', ...DesktopMedia.writable.where(sounds.contains)},
      seconds: info.seconds,
      details: 'PCM 16 · ${info.rate} Hz · ${info.channels} ch',
    );
  }
  final m = await probe(entry.path, kind);
  final w = m['width'] as int, h = m['height'] as int;
  final seconds = (m['duration'] as num).toDouble();
  final video = movies.contains(kind), audio = m['audio'] != null;
  if (seconds <= 0 ||
      !seconds.isFinite ||
      seconds > 86400 ||
      video && (w < 1 || h < 1 || w * h > 16777216 || w > 8192 || h > 8192) ||
      !video && !audio)
    throw const FormatException('Invalid stream or duration.');
  final expectedAudio = {
    'mp3': 'mp3',
    'ogg': 'vorbis',
    'opus': 'opus',
    'flac': 'flac',
    'm4a': 'aac',
    'aac': 'aac',
  };
  if (!video &&
      (m['video'] != null &&
              kind == 'm4a' &&
              !['png', 'mjpeg'].contains(m['video']) ||
          m['audio'] !=
              (Platform.isAndroid ? 'audio/mp4a-latm' : expectedAudio[kind]))) {
    throw const FormatException(
      'Audio stream does not match the selected format.',
    );
  }
  final targets = <String>{};
  if (Platform.isAndroid) {
    if (video &&
        m['video'] == 'video/avc' &&
        (!audio || m['audio'] == 'audio/mp4a-latm'))
      targets.add('mp4');
    if (m['audio'] == 'audio/mp4a-latm') targets.add('m4a');
  } else {
    final have = DesktopMedia.writable;
    if (video && !DesktopMedia.decoders.contains(m['video']) ||
        audio &&
            !DesktopMedia.decoders.contains(m['audio']) &&
            !(m['audio'] == 'mp3' &&
                DesktopMedia.decoders.contains('mp3float')))
      throw const FormatException('Required decoder missing from FFmpeg.');
    if (audio) targets.addAll(have.where(sounds.contains));
    if (video) {
      if (have.contains('mp4') && (!audio || have.contains('m4a')))
        targets.add('mp4');
      if (have.contains('webm') && (!audio || have.contains('opus')))
        targets.add('webm');
      if (have.contains('png')) targets.add('png');
    }
  }
  if (targets.isEmpty)
    throw const FormatException('No compatible local encoder.');
  return Source(
    entry,
    kind,
    targets,
    width: w,
    height: h,
    seconds: seconds,
    details:
        '${video ? "$w × $h · ${m["video"]} · ${m["fps"] ?? ""} fps · " : ""}${m["audio"] ?? "silent"}',
  );
}

List<String> encodeArguments(Conversion job, String path) {
  final s = job.source, o = job.options, k = o.target;
  final video = movies.contains(k);
  final args = [
    '-hide_banner',
    '-nostdin',
    '-v',
    'error',
    '-y',
    '-xerror',
    '-progress',
    'pipe:1',
    if (o.start > 0) ...['-ss', '${o.start}'],
    ...DesktopMedia.input(s.path, s.format),
    if (o.end > 0) ...['-t', '${o.end - o.start}'],
    '-map_metadata',
    '-1',
    '-map_chapters',
    '-1',
    '-sn',
    '-dn',
  ];
  if (video || k == 'png') {
    args.addAll(['-map', '0:v:0', '-c:v', encoders[k]!]);
    if (k == 'png') {
      args.addAll(['-frames:v', '1', '-update', '1', '-an']);
    } else {
      final (w, h) = o.dimensions(s.width, s.height);
      args.addAll([
        '-vf',
        'scale=${w ~/ 2 * 2}:${h ~/ 2 * 2}:force_original_aspect_ratio=decrease:force_divisible_by=2',
        '-pix_fmt',
        'yuv420p',
        '-b:v',
        '${o.integer("video", 3000)}k',
        if (o.integer('fps') != 0) ...['-r', '${o.integer("fps")}'],
      ]);
    }
  }
  if (video && o.flag('mute')) {
    args.add('-an');
  } else if (k != 'png') {
    final audio = video
        ? k == 'mp4'
              ? 'm4a'
              : 'opus'
        : k;
    args.addAll([
      '-map',
      video ? '0:a:0?' : '0:a:0',
      '-c:a',
      encoders[audio]!,
      if (!['wav', 'flac'].contains(audio)) ...[
        '-b:a',
        '${o.integer("kbps", 128)}k',
      ],
      if (o.integer('channels') != 0) ...['-ac', '${o.integer("channels")}'],
      if (o.integer('rate') != 0 && audio != 'opus') ...[
        '-ar',
        '${o.integer("rate")}',
      ],
    ]);
  }
  return [...args, '-fs', '2147483648', '-f', muxers[k]!, path];
}

Future<void> writeMedia(
  Conversion job,
  File out,
  OperationController c,
  void Function(String) progress,
) async {
  if (job.source.format == 'wav' && job.options.target == 'wav')
    return convertWave(job, out, c, progress);
  if (Platform.isAndroid) {
    final timer = Timer.periodic(const Duration(milliseconds: 200), (t) {
      if (c.isCancelled) {
        t.cancel();
        unawaited(_channel.invokeMethod<void>('cancel'));
      }
    });
    try {
      await _channel.invokeMethod<void>('copy', {
        'path': job.source.path,
        'out': out.path,
        'start': job.options.start,
        'end': job.options.end,
        'audioOnly': job.options.target == 'm4a',
        'mute': job.options.flag('mute'),
      });
    } on PlatformException {
      await c.checkpoint();
      throw const FormatException(
        'Cannot copy these tracks. Check format and trim points.',
      );
    } finally {
      timer.cancel();
    }
  } else {
    await DesktopMedia.run(
      'ffmpeg',
      encodeArguments(job, out.path),
      controller: c,
      progress: progress,
    );
  }
}

Future<void> verifyMedia(Conversion job, File out) async {
  final target = job.options.target;
  final sig = await out
      .openRead(0, 64)
      .fold<BytesBuilder>(BytesBuilder(), (b, v) => b..add(v));
  if (identify(sig.takeBytes(), target) != target)
    throw const FormatException('Wrong output container.');
  if (target == 'wav') {
    final wave = await Wave.inspect(out);
    final duration =
        (job.options.end == 0
            ? job.source.seconds
            : job.options.end.toDouble()) -
        job.options.start;
    if (wave.seconds < duration * 0.95 - 0.1)
      throw const FormatException('Incomplete WAV output.');
    return;
  }
  final m = await probe(out.path, target);
  const audioCodecs = {
    'mp3': 'mp3',
    'flac': 'flac',
    'ogg': 'vorbis',
    'opus': 'opus',
    'm4a': 'aac',
    'aac': 'aac',
    'mp4': 'aac',
    'webm': 'opus',
  };
  if (movies.contains(target) &&
      m['video'] !=
          (Platform.isAndroid
              ? 'video/avc'
              : target == 'mp4'
              ? 'h264'
              : 'vp9')) {
    throw const FormatException('Unexpected video codec.');
  }
  if (m['audio'] != null &&
      m['audio'] !=
          (Platform.isAndroid ? 'audio/mp4a-latm' : audioCodecs[target])) {
    throw const FormatException('Unexpected audio codec.');
  }
  final expected =
      (job.options.end == 0 ? job.source.seconds : job.options.end.toDouble()) -
      job.options.start;
  if (!(m['duration'] as num).isFinite ||
      (m['duration'] as num) < expected * 0.95 - 1)
    throw const FormatException('Incomplete media output.');
  if ((m['duration'] as num) <= 0 ||
      (movies.contains(target)
          ? m['video'] == null || job.options.flag('mute') && m['audio'] != null
          : m['audio'] == null))
    throw const FormatException('Missing expected media stream.');
}
