import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../ui/vault_design.dart';
import '../workspace/preview.dart';
import 'finder.dart';
import 'review.dart';

int differenceHash(ByteData pixels) {
  int luminance(int i) =>
      pixels.getUint8(i * 4) * 299 +
      pixels.getUint8(i * 4 + 1) * 587 +
      pixels.getUint8(i * 4 + 2) * 114;
  int value = 0;
  for (int y = 0; y < 8; y++) {
    for (int x = 0; x < 8; x++) {
      final j = y * 9 + x;
      value = (value << 1) | (luminance(j) > luminance(j + 1) ? 1 : 0);
    }
  }
  return value;
}

int distance(int a, int b) {
  int bits = 0;
  for (int n = a ^ b; n != 0; n = n >>> 1) {
    bits += n & 1;
  }
  return bits;
}

Future<int?> signature(ScanFile file) async {
  await file.validate();
  final buffer = await ui.ImmutableBuffer.fromFilePath(file.path);
  try {
    final descriptor = await ui.ImageDescriptor.encoded(buffer);
    try {
      if (descriptor.width * descriptor.height > 24000000) return null;
      final codec = await descriptor.instantiateCodec(
        targetWidth: 9,
        targetHeight: 8,
      );
      try {
        final frame = await codec.getNextFrame();
        try {
          if (frame.image.width != 9 || frame.image.height != 8) return null;
          final bytes = await frame.image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          );
          return bytes == null ? null : differenceHash(bytes);
        } finally {
          frame.image.dispose();
        }
      } finally {
        codec.dispose();
      }
    } finally {
      descriptor.dispose();
    }
  } finally {
    buffer.dispose();
  }
}

class SimilarPhotos extends StatefulWidget {
  final Inventory data;
  const SimilarPhotos(this.data, {super.key});
  @override
  State<SimilarPhotos> createState() => _SimilarPhotosState();
}

class _SimilarPhotosState extends State<SimilarPhotos> {
  final pairs = <(ScanFile, ScanFile, int)>[];
  int checked = 0, skipped = 0;
  bool stopped = false, done = false;
  @override
  void initState() {
    super.initState();
    compare();
  }

  Future<void> compare() async {
    final seen = <(ScanFile, int)>[];
    final digests = <String>{};
    for (final file in widget.data.files) {
      if (!mounted ||
          stopped ||
          checked + skipped >= 200 ||
          pairs.length >= 100)
        break;
      if (!imageTypes.contains(file.entry.extension) || file.size > 12000000)
        continue;
      if (file.digest != null && !digests.add(file.digest!)) continue;
      try {
        final hash = await signature(file);
        if (!mounted || stopped) break;
        if (hash == null) {
          skipped++;
          continue;
        }
        for (final (other, otherHash) in seen) {
          final diff = distance(hash, otherHash);
          if (diff <= 6) pairs.add((other, file, diff));
          if (pairs.length >= 100) break;
        }
        seen.add((file, hash));
        checked++;
      } catch (_) {
        skipped++;
      }
      if (mounted) setState(() {});
    }
    if (mounted) setState(() => done = true);
  }

  Widget photo(ScanFile file) => Expanded(
    child: InkWell(
      onTap: () => preview(context, file.entry),
      child: Column(
        children: [
          SizedBox(
            height: 116,
            child: Image.file(
              File(file.path),
              cacheWidth: 320,
              fit: BoxFit.contain,
              errorBuilder: (_, __, ___) => const Icon(Icons.broken_image),
            ),
          ),
          Text(file.entry.name, maxLines: 1, overflow: TextOverflow.ellipsis),
          Text(fmt(file.size), style: Vault.caption),
        ],
      ),
    ),
  );
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Similar photos')),
    body: ListView.builder(
      padding: const EdgeInsets.all(14),
      itemCount: pairs.length + 1,
      itemBuilder: (_, i) {
        if (i == 0)
          return GlassPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Visual suggestions only. A 64-bit gradient comparison can miss crops and rotations or match unrelated images. Tap to inspect. No cleanup actions here.',
                ),
                const Text(
                  'Up to 200 images under 12 MB and 24 MP · first 100 pairs',
                  style: Vault.caption,
                ),
                Text(
                  '$checked checked · $skipped skipped · ${pairs.length} suggestions',
                ),
                if (!done) ...[
                  const LinearProgressIndicator(),
                  TextButton(
                    onPressed: () => setState(() => stopped = true),
                    child: const Text('Stop'),
                  ),
                ],
              ],
            ),
          );
        final (a, b, diff) = pairs[i - 1];
        return Padding(
          padding: const EdgeInsets.only(top: 10),
          child: GlassPanel(
            child: Column(
              children: [
                Text(
                  '${64 - diff}/64 gradient bits match',
                  style: Vault.caption,
                ),
                Row(children: [photo(a), const SizedBox(width: 12), photo(b)]),
              ],
            ),
          ),
        );
      },
    ),
  );
}
