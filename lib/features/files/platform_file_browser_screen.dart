
import 'dart:io';

import 'package:flutter/material.dart';

import 'android_storage_screen.dart';
import 'windows_storage_screen.dart';

class PlatformFileBrowserScreen extends StatelessWidget {
  const PlatformFileBrowserScreen({super.key});

  @override
  Widget build(BuildContext context) {
    if (Platform.isAndroid) {
      return const AndroidStorageScreen();
    }

    if (Platform.isWindows) {
      return const WindowsStorageScreen();
    }

    return const Scaffold(
      body: Center(
        child: Text('This platform is not supported yet.'),
      ),
    );
  }
}
