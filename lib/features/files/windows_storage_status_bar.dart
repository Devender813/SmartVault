
import 'package:flutter/material.dart';

class WindowsStorageStatusBar extends StatelessWidget {
  final int totalItems;
  final int folderCount;
  final int fileCount;
  final String sortLabel;

  const WindowsStorageStatusBar({
    super.key,
    required this.totalItems,
    required this.folderCount,
    required this.fileCount,
    required this.sortLabel,
  });

  @override
  Widget build(BuildContext context) {
    const muted = Color(0xFFAAA8B8);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: 18,
        vertical: 12,
      ),
      decoration: BoxDecoration(
        color: const Color(0xFF1B1C24),
        border: Border(
          top: BorderSide(
            color: Colors.white.withValues(alpha: 0.07),
          ),
        ),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 18,
        runSpacing: 8,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.folder_copy_outlined,
                color: Color(0xFFAA96FF),
                size: 15,
              ),
              const SizedBox(width: 7),
              Text(
                '$totalItems items',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.folder_rounded,
                color: Color(0xFFAA96FF),
                size: 14,
              ),
              const SizedBox(width: 5),
              Text(
                '$folderCount folders',
                style: const TextStyle(
                  color: muted,
                  fontSize: 11,
                ),
              ),
              const SizedBox(width: 12),
              const Icon(
                Icons.insert_drive_file_outlined,
                color: muted,
                size: 14,
              ),
              const SizedBox(width: 5),
              Text(
                '$fileCount files',
                style: const TextStyle(
                  color: muted,
                  fontSize: 11,
                ),
              ),
            ],
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.sort_rounded,
                color: muted,
                size: 14,
              ),
              const SizedBox(width: 5),
              Text(
                sortLabel,
                style: const TextStyle(
                  color: muted,
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
