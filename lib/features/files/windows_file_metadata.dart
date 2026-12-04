
import 'dart:io';

import 'package:flutter/material.dart';

class WindowsFileMetadata extends StatelessWidget {
  final FileSystemEntity entity;

  const WindowsFileMetadata({
    super.key,
    required this.entity,
  });

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';

    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }

    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }

    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  String _formatDate(DateTime date) {
    final local = date.toLocal();

    final day = local.day.toString().padLeft(2, '0');
    final month = local.month.toString().padLeft(2, '0');
    final year = local.year.toString();

    final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final minute = local.minute.toString().padLeft(2, '0');
    final period = local.hour >= 12 ? 'PM' : 'AM';

    return '$day/$month/$year · $hour:$minute $period';
  }

  @override
  Widget build(BuildContext context) {
    String size = '';
    String modified = 'Date unavailable';

    try {
      final stat = entity.statSync();

      modified = _formatDate(stat.modified);

      if (entity is File) {
        size = _formatSize(stat.size);
      }
    } catch (_) {
      // Metadata may be unavailable for protected files.
    }

    return Text(
      [
        if (size.isNotEmpty) size,
        modified,
      ].join('  •  '),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        color: Color(0xFFAAA8B8),
        fontSize: 11,
      ),
    );
  }
}
