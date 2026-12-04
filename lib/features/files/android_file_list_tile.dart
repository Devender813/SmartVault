
import 'package:flutter/material.dart';
import 'package:saf/saf.dart';

import 'android_file_action_menu.dart';
import 'android_file_metadata.dart';

class AndroidFileListTile extends StatelessWidget {
  final SafDocumentFile entry;
  final VoidCallback onTap;
  final VoidCallback? onChanged;
  final VoidCallback? onLongPress;
  final bool selected;

  const AndroidFileListTile({
    super.key,
    required this.entry,
    required this.onTap,
    this.onChanged,
    this.onLongPress,
    this.selected = false,
  });

  IconData _fileIcon() {
    if (entry.isDir) return Icons.folder_rounded;

    final extension = entry.name.contains('.')
        ? entry.name.split('.').last.toLowerCase()
        : '';

    switch (extension) {
      case 'pdf':
        return Icons.picture_as_pdf_rounded;
      case 'jpg':
      case 'jpeg':
      case 'png':
      case 'gif':
      case 'webp':
        return Icons.image_rounded;
      case 'mp4':
      case 'mkv':
      case 'mov':
        return Icons.movie_rounded;
      case 'mp3':
      case 'wav':
      case 'flac':
        return Icons.audio_file_rounded;
      case 'doc':
      case 'docx':
        return Icons.description_rounded;
      case 'xls':
      case 'xlsx':
        return Icons.table_chart_rounded;
      case 'ppt':
      case 'pptx':
        return Icons.slideshow_rounded;
      case 'zip':
      case 'rar':
      case '7z':
      case 'tar':
        return Icons.archive_rounded;
      case 'txt':
      case 'md':
        return Icons.text_snippet_rounded;
      case 'apk':
        return Icons.android_rounded;
      default:
        return Icons.insert_drive_file_rounded;
    }
  }

  Color _iconColor() {
    if (entry.isDir) return const Color(0xFFAA96FF);

    final extension = entry.name.contains('.')
        ? entry.name.split('.').last.toLowerCase()
        : '';

    switch (extension) {
      case 'pdf':
        return Colors.redAccent;
      case 'jpg':
      case 'jpeg':
      case 'png':
      case 'gif':
      case 'webp':
        return Colors.lightBlueAccent;
      case 'mp4':
      case 'mkv':
      case 'mov':
        return Colors.pinkAccent;
      case 'mp3':
      case 'wav':
      case 'flac':
        return Colors.orangeAccent;
      case 'doc':
      case 'docx':
        return Colors.blueAccent;
      case 'xls':
      case 'xlsx':
        return Colors.greenAccent;
      default:
        return const Color(0xFFAAA8B8);
    }
  }

  @override
  Widget build(BuildContext context) {
    final iconColor = _iconColor();

    return Container(
      margin: const EdgeInsets.symmetric(
        horizontal: 16,
        vertical: 4,
      ),
      decoration: BoxDecoration(
        color: selected
            ? const Color(0xFF927CFF).withValues(alpha: 0.16)
            : Colors.white.withValues(alpha: 0.035),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: selected
              ? const Color(0xFF927CFF).withValues(alpha: 0.65)
              : Colors.white.withValues(alpha: 0.045),
        ),
      ),
      child: ListTile(
        selected: selected,
        onTap: onTap,
        onLongPress: onLongPress,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 4,
        ),
        leading: Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                _fileIcon(),
                color: iconColor,
                size: 22,
              ),
            ),
            if (selected)
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: const Color(0xFF927CFF),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.check_rounded,
                  color: Colors.white,
                  size: 23,
                ),
              ),
          ],
        ),
        title: Text(
          entry.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 5),
          child: AndroidFileMetadata(entry: entry),
        ),
        trailing: selected
            ? const Icon(
                Icons.check_circle_rounded,
                color: Color(0xFFAA96FF),
              )
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    entry.isDir
                        ? Icons.chevron_right_rounded
                        : Icons.open_in_new_rounded,
                    color: Colors.white38,
                    size: 19,
                  ),
                  AndroidFileActionMenu(
                    entry: entry,
                    onChanged: onChanged ?? () {},
                  ),
                ],
              ),
      ),
    );
  }
}
