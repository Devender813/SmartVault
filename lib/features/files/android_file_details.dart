import 'package:flutter/material.dart';

import '../../ui/vault_design.dart';
import 'package:saf/saf.dart';

class AndroidFileDetails {
  AndroidFileDetails._();

  static Future<void> show(
    BuildContext context,
    SafDocumentFile entry,
  ) async {
    final isFolder = entry.isDir;

    final modified = entry.lastModified > 0
        ? DateTime.fromMillisecondsSinceEpoch(
            entry.lastModified,
          ).toLocal()
        : null;

    final extension = entry.name.contains('.')
        ? entry.name.split('.').last.toUpperCase()
        : 'Unknown';

    await showModalBottomSheet<void>(
      sheetAnimationStyle: VaultMotion.style(context, VaultMotion.sheet),
      context: context,
      backgroundColor: Vault.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(24),
        ),
      ),
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 14, 22, 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                Row(
                  children: [
                    Icon(
                      isFolder
                          ? Icons.folder_rounded
                          : Icons.insert_drive_file_rounded,
                      color: Vault.highlight,
                      size: 30,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        entry.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                _detailRow(
                  'Type',
                  isFolder ? 'Folder' : extension,
                ),
                if (!isFolder)
                  _detailRow(
                    'Size',
                    _formatSize(entry.length),
                  ),
                _detailRow(
                  'Modified',
                  modified == null ? 'Unavailable' : _formatDate(modified),
                ),
                _detailRow(
                  'MIME type',
                  entry.mimeType ?? 'Unavailable',
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Vault.background,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.link_rounded,
                        color: Vault.highlight,
                        size: 17,
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: SelectableText(
                          entry.uri,
                          style: const TextStyle(
                            color: Vault.muted,
                            fontSize: 11,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Close'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  static Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 15),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 105,
            child: Text(
              label,
              style: const TextStyle(
                color: Vault.muted,
                fontSize: 12,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }

  static String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  static String _formatDate(DateTime date) {
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');

    return '$day/$month/${date.year} '
        '${date.hour.toString().padLeft(2, '0')}:'
        '${date.minute.toString().padLeft(2, '0')}';
  }
}
