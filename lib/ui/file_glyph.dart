import 'package:flutter/material.dart';

import '../features/files/android_storage_category_service.dart';
import 'vault_design.dart';

extension CategoryAppearance on AndroidStorageCategory {
  String get label => switch (this) {
        AndroidStorageCategory.images => 'Images',
        AndroidStorageCategory.videos => 'Videos',
        AndroidStorageCategory.audio => 'Audio',
        AndroidStorageCategory.documents => 'Documents',
        AndroidStorageCategory.archives => 'Archives',
        AndroidStorageCategory.other => 'Other',
      };
  IconData get icon => switch (this) {
        AndroidStorageCategory.images => Icons.image_rounded,
        AndroidStorageCategory.videos => Icons.play_arrow_rounded,
        AndroidStorageCategory.audio => Icons.music_note_rounded,
        AndroidStorageCategory.documents => Icons.description_rounded,
        AndroidStorageCategory.archives => Icons.folder_zip_rounded,
        AndroidStorageCategory.other => Icons.apps_rounded,
      };
  Color get color => switch (this) {
        AndroidStorageCategory.images => const Color(0xFF457CEE),
        AndroidStorageCategory.videos => const Color(0xFFB44F5C),
        AndroidStorageCategory.audio => const Color(0xFF39965A),
        AndroidStorageCategory.documents => const Color(0xFF558CE4),
        AndroidStorageCategory.archives => const Color(0xFFB88B40),
        AndroidStorageCategory.other => const Color(0xFF637286),
      };
}

class FileGlyph extends StatelessWidget {
  const FileGlyph(this.name, {super.key, this.folder = false, this.size = 32});
  final String name;
  final bool folder;
  final double size;
  @override
  Widget build(BuildContext context) {
    if (folder)
      return Icon(Icons.folder_rounded, size: size, color: Vault.highlight);
    if (name.toLowerCase().endsWith('.pdf'))
      return VaultGlyph(Icons.picture_as_pdf_rounded,
          color: Vault.danger, size: size);
    final category = AndroidStorageCategoryService.categoryFor(name);
    return VaultGlyph(
        category == AndroidStorageCategory.other
            ? Icons.insert_drive_file_rounded
            : category.icon,
        color: category.color,
        size: size);
  }
}
