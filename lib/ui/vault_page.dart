import 'package:flutter/material.dart';

enum VaultPage {
  drop('SmartVault Drop', Icons.wifi_tethering_rounded),
  converter('File Converter', Icons.transform),
  studio('Document Studio', Icons.edit_document),
  optimize('Storage Analyzer', Icons.donut_large_rounded),
  duplicates('Duplicate Finder', Icons.file_copy_outlined),
  archives('Archive Manager', Icons.folder_zip_outlined),
  workspace('Workspace', Icons.tab),
  favorites('Favorites', Icons.star_outline),
  trash('Trash', Icons.delete_outline),
  home('Home', Icons.home_outlined),
  files('Files', Icons.folder_outlined),
  operations('Operations', Icons.swap_vert_rounded),
  history('History', Icons.history_rounded),
  pc('This PC', Icons.desktop_windows_outlined),
  drives('Drives', Icons.storage_rounded),
  device('Android Device', Icons.phone_android_rounded),
  importFiles('Import', Icons.download_rounded),
  recovery('Recovery', Icons.health_and_safety_outlined),
  settings('Settings', Icons.settings_outlined),
  search('Advanced Search', Icons.search),
  documents('Documents', Icons.description_outlined),
  provider('Choose a provider folder', Icons.folder_shared_outlined);

  const VaultPage(this.label, this.icon);
  final String label;
  final IconData icon;
}
