import 'dart:io';

import 'package:flutter/material.dart';

import 'android_storage_screen.dart';
import 'windows_storage_screen.dart';

class PlatformFileBrowserScreen extends StatelessWidget {
  final bool documentsMode;

  const PlatformFileBrowserScreen({
    super.key,
    this.documentsMode = false,
  });

  @override
  Widget build(BuildContext context) {
    if (Platform.isAndroid) {
      return AndroidStorageScreen(
        documentsMode: documentsMode,
      );
    }

    if (Platform.isWindows) {
      return WindowsStorageScreen(
        initialLocationName: documentsMode ? 'Documents' : null,
      );
    }

    return const Scaffold(
      body: Center(
        child: Text('This platform is not supported yet.'),
      ),
    );
  }
}
