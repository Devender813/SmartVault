
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'features/dashboard/dashboard_screen.dart';
import 'features/files/android_storage_permission_gate.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SmartVaultApp());
}

class SmartVaultApp extends StatelessWidget {
  const SmartVaultApp({super.key});

  @override
  Widget build(BuildContext context) {
    final isAndroid =
        !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

    return MaterialApp(
      title: 'SmartVault',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFF101116),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF927CFF),
          surface: Color(0xFF1B1C24),
        ),
      ),
      home: isAndroid
          ? const AndroidStoragePermissionGate(
              child: DashboardScreen(),
            )
          : const DashboardScreen(),
    );
  }
}
