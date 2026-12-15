import 'package:flutter/material.dart';

import '../../ui/vault_design.dart';
import 'package:saf/saf.dart';

class AndroidFileMetadata extends StatelessWidget {
  final SafDocumentFile entry;

  const AndroidFileMetadata({
    super.key,
    required this.entry,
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

  String _formatDate(int timestamp) {
    if (timestamp <= 0) return 'Date unavailable';

    final date = DateTime.fromMillisecondsSinceEpoch(timestamp);

    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    final year = date.year;

    return '$day/$month/$year';
  }

  @override
  Widget build(BuildContext context) {
    final details = <String>[];

    if (!entry.isDir) {
      details.add(_formatSize(entry.length));
    }

    details.add(_formatDate(entry.lastModified));

    return Text(
      details.join('  •  '),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        color: Vault.muted,
        fontSize: 11,
      ),
    );
  }
}
