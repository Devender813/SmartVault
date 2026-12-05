
import 'package:flutter/material.dart';

import 'android_storage_permission.dart';

class AndroidStoragePermissionGate extends StatefulWidget {
  final Widget child;

  const AndroidStoragePermissionGate({
    super.key,
    required this.child,
  });

  @override
  State<AndroidStoragePermissionGate> createState() =>
      _AndroidStoragePermissionGateState();
}

class _AndroidStoragePermissionGateState
    extends State<AndroidStoragePermissionGate>
    with WidgetsBindingObserver {
  bool _checking = true;
  bool _granted = false;
  bool _openingSettings = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkPermission();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkPermission();
    }
  }

  Future<void> _checkPermission() async {
    final granted =
        await AndroidStoragePermission.hasAllFilesAccess();

    if (!mounted) return;

    setState(() {
      _granted = granted;
      _checking = false;
    });
  }

  Future<void> _openSettings() async {
    setState(() {
      _openingSettings = true;
    });

    await AndroidStoragePermission.openSettings();

    if (!mounted) return;

    setState(() {
      _openingSettings = false;
    });

    await _checkPermission();
  }

  @override
  Widget build(BuildContext context) {
    if (_checking) {
      return const Scaffold(
        backgroundColor: Color(0xFF101116),
        body: Center(
          child: CircularProgressIndicator(
            color: Color(0xFFAA96FF),
          ),
        ),
      );
    }

    if (_granted) {
      return widget.child;
    }

    return Scaffold(
      backgroundColor: const Color(0xFF101116),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 88,
                  height: 88,
                  decoration: BoxDecoration(
                    color: const Color(0xFFAA96FF)
                        .withValues(alpha: 0.13),
                    borderRadius: BorderRadius.circular(26),
                  ),
                  child: const Icon(
                    Icons.folder_special_rounded,
                    color: Color(0xFFAA96FF),
                    size: 44,
                  ),
                ),
                const SizedBox(height: 28),
                const Text(
                  'Storage access required',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  'SmartVault needs All files access to browse '
                  'and manage your shared internal storage. '
                  'You can enable this permission in Android Settings.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 14,
                    height: 1.6,
                  ),
                ),
                const SizedBox(height: 28),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed:
                        _openingSettings ? null : _openSettings,
                    icon: const Icon(Icons.settings_rounded),
                    label: Text(
                      _openingSettings
                          ? 'Opening settings...'
                          : 'Grant storage access',
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF927CFF),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        vertical: 16,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextButton(
                  onPressed: _checkPermission,
                  child: const Text(
                    'I have enabled permission — check again',
                    style: TextStyle(
                      color: Color(0xFFAA96FF),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
