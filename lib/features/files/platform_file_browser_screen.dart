
import 'dart:io';

import 'package:flutter/material.dart';

import 'android_storage_screen.dart';
import 'file_explorer_screen.dart';

class PlatformFileBrowserScreen extends StatelessWidget {
  const PlatformFileBrowserScreen({super.key});

  @override
  Widget build(BuildContext context) {
    if (Platform.isAndroid) {
      return const AndroidStorageScreen();
    }

    return const FileExplorerScreen();
  }
}
