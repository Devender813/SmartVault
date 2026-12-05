
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:open_filex/open_filex.dart';

import 'android_shared_storage_service.dart';

class AndroidFileDetailsScreen extends StatelessWidget {
  final AndroidStorageEntry entry;

  const AndroidFileDetailsScreen({
    super.key,
    required this.entry,
  });

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';

    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(2)} KB';
    }

    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
    }

    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  String get _extension {
    if (entry.isDirectory || !entry.name.contains('.')) {
      return 'None';
    }

    return entry.name.split('.').last.toUpperCase();
  }

  String get _modifiedDate {
    final date = entry.modified.toLocal();

    if (date.millisecondsSinceEpoch == 0) {
      return 'Unavailable';
    }

    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    final year = date.year;

    final hour = date.hour.toString().padLeft(2, '0');
    final minute = date.minute.toString().padLeft(2, '0');

    return '$day/$month/$year at $hour:$minute';
  }

  IconData get _icon {
    if (entry.isDirectory) return Icons.folder_rounded;

    switch (_extension.toLowerCase()) {
      case 'pdf':
        return Icons.picture_as_pdf_rounded;
      case 'jpg':
      case 'jpeg':
      case 'png':
      case 'webp':
      case 'gif':
        return Icons.image_rounded;
      case 'mp4':
      case 'mkv':
      case 'mov':
      case 'avi':
        return Icons.movie_rounded;
      case 'mp3':
      case 'wav':
      case 'flac':
        return Icons.audio_file_rounded;
      case 'zip':
      case 'rar':
      case '7z':
      case 'tar':
      case 'gz':
        return Icons.archive_rounded;
      default:
        return Icons.insert_drive_file_rounded;
    }
  }

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 13),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 112,
            child: Text(
              label,
              style: const TextStyle(
                color: Colors.white54,
                fontSize: 13,
              ),
            ),
          ),
          Expanded(
            child: SelectableText(
              value,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _copyPath(BuildContext context) async {
    await Clipboard.setData(
      ClipboardData(text: entry.path),
    );

    if (!context.mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Path copied to clipboard'),
      ),
    );
  }

  Future<void> _openFile(BuildContext context) async {
    try {
      final result = await OpenFilex.open(entry.path);

      if (!context.mounted) return;

      if (result.type != ResultType.done) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              result.message.isEmpty
                  ? 'Could not open this file.'
                  : result.message,
            ),
          ),
        );
      }
    } catch (error) {
      if (!context.mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not open file: $error'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF101116),
      appBar: AppBar(
        backgroundColor: const Color(0xFF101116),
        title: const Text('Details'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const SizedBox(height: 18),
          Center(
            child: Container(
              width: 92,
              height: 92,
              decoration: BoxDecoration(
                color: const Color(0xFF927CFF).withValues(alpha: 0.13),
                borderRadius: BorderRadius.circular(24),
              ),
              child: Icon(
                _icon,
                color: const Color(0xFFAA96FF),
                size: 48,
              ),
            ),
          ),
          const SizedBox(height: 18),
          Text(
            entry.name,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 19,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            entry.isDirectory ? 'Folder' : 'File',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white54,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 30),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: const Color(0xFF1B1C24),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              children: [
                _detailRow('Name', entry.name),
                const Divider(color: Colors.white12),
                _detailRow(
                  'Type',
                  entry.isDirectory ? 'Folder' : 'File',
                ),
                if (!entry.isDirectory) ...[
                  const Divider(color: Colors.white12),
                  _detailRow('Extension', _extension),
                  const Divider(color: Colors.white12),
                  _detailRow('Size', _formatSize(entry.size)),
                ],
                const Divider(color: Colors.white12),
                _detailRow('Modified', _modifiedDate),
                const Divider(color: Colors.white12),
                _detailRow('Location', entry.path),
              ],
            ),
          ),
          const SizedBox(height: 20),
          if (!entry.isDirectory)
            FilledButton.icon(
              onPressed: () => _openFile(context),
              icon: const Icon(Icons.open_in_new_rounded),
              label: const Text('Open file'),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF927CFF),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 15),
              ),
            ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => _copyPath(context),
            icon: const Icon(Icons.copy_rounded),
            label: const Text('Copy full path'),
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFFAA96FF),
              side: const BorderSide(
                color: Color(0xFF927CFF),
              ),
              padding: const EdgeInsets.symmetric(vertical: 15),
            ),
          ),
        ],
      ),
    );
  }
}
