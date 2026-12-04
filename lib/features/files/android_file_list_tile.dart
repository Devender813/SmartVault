
import 'package:flutter/material.dart';
import 'package:saf/saf.dart';

import 'android_file_action_menu.dart';
import 'android_file_metadata.dart';

class AndroidFileListTile extends StatelessWidget {
  final SafDocumentFile entry;
  final VoidCallback onTap;

  const AndroidFileListTile({
    super.key,
    required this.entry,
    required this.onTap,
  });

  IconData _getIcon() {
    if (entry.isDir) {
      return Icons.folder_rounded;
    }

    final extension = entry.name.contains('.')
        ? entry.name.split('.').last.toLowerCase()
        : '';

    if (['jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp']
        .contains(extension)) {
      return Icons.image_rounded;
    }

    if (['mp4', 'mkv', 'mov', 'avi']
        .contains(extension)) {
      return Icons.video_file_rounded;
    }

    if (['mp3', 'wav', 'flac', 'aac']
        .contains(extension)) {
      return Icons.audio_file_rounded;
    }

    if (extension == 'pdf') {
      return Icons.picture_as_pdf_rounded;
    }

    if (['doc', 'docx', 'txt', 'rtf']
        .contains(extension)) {
      return Icons.description_rounded;
    }

    if (['zip', 'rar', '7z', 'tar', 'gz']
        .contains(extension)) {
      return Icons.folder_zip_rounded;
    }

    return Icons.insert_drive_file_rounded;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(
        horizontal: 12,
        vertical: 4,
      ),
      decoration: BoxDecoration(
        color: const Color(0xFF1B1C24),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.035),
        ),
      ),
      child: ListTile(
        onTap: onTap,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 3,
        ),
        leading: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: const Color(0xFF927CFF)
                .withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(11),
          ),
          child: Icon(
            _getIcon(),
            color: entry.isDir
                ? const Color(0xFFAA96FF)
                : const Color(0xFFB9B6C8),
            size: 23,
          ),
        ),
        title: Text(
          entry.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 5),
          child: AndroidFileMetadata(entry: entry),
        ),
        trailing: AndroidFileActionMenu(entry: entry),
      ),
    );
  }
}
