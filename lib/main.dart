
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'features/dashboard/dashboard_screen.dart';
import 'features/files/android_storage_permission_gate.dart';

import 'features/operations/android_saf_executor.dart';
import 'features/operations/direct_filesystem_executor.dart';
import 'features/operations/file_import_executor.dart';
import 'features/operations/operation_executor.dart';
import 'features/operations/operation_manager.dart';
import 'features/operations/operation_models.dart';
import 'features/operations/operation_recovery_journal.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  runApp(const SmartVaultApp());
}

class SmartVaultApp extends StatefulWidget {
  const SmartVaultApp({super.key});

  @override
  State<SmartVaultApp> createState() =>
      _SmartVaultAppState();
}

class _SmartVaultAppState extends State<SmartVaultApp>
    with WidgetsBindingObserver {
  late final OperationManager _operationManager;

  late final Future<void> _initialization;

  String? _initializationError;

  bool get _isAndroid =>
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android;

  bool get _isWindows =>
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.windows;

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addObserver(this);

    final registry = OperationExecutorRegistry();

    if (_isWindows) {
      registry.register(
        DirectFilesystemExecutor(
          backend: OperationBackend.windows,
        ),
      );
    }

    if (_isAndroid) {
      registry.register(
        DirectFilesystemExecutor(
          backend:
              OperationBackend.androidSharedStorage,
        ),
      );

      registry.register(
        AndroidSafExecutor(),
      );
    }

    // Register the dedicated import backend
    // on both supported platforms.
    if (_isAndroid || _isWindows) {
      registry.register(
        FileImportExecutor(),
      );
    }

    _operationManager = OperationManager(
      registry: registry,
    );

    _initialization = _initializeOperations();
  }

  Future<void> _initializeOperations() async {
    final errors = <String>[];

    try {
      if (_isAndroid || _isWindows) {
        await OperationRecoveryJournal.instance
            .initialize();
      }
    } catch (error) {
      errors.add(
        'Recovery journal: $error',
      );
    }

    try {
      await _operationManager.initialize();

      if (_operationManager.isPersistenceBlocked) {
        errors.add(
          'Operation history could not be loaded.',
        );
      }
    } catch (error) {
      errors.add(
        'Operation Manager: $error',
      );
    }

    if (errors.isNotEmpty) {
      _initializationError = errors.join('\n');
    }
  }

  @override
  void didChangeAppLifecycleState(
    AppLifecycleState state,
  ) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      if (_operationManager.isInitialized) {
        unawaited(_flushOperations());
      }
    }
  }

  Future<void> _flushOperations() async {
    try {
      await _operationManager.flushPersistence();
    } catch (_) {
      // Persistence failures remain available
      // through the Operation Manager.
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);

    _operationManager.dispose();

    super.dispose();
  }

  ThemeData _buildTheme() {
    return ThemeData(
      brightness: Brightness.dark,
      useMaterial3: true,
      scaffoldBackgroundColor:
          const Color(0xFF101116),
      colorScheme: const ColorScheme.dark(
        primary: Color(0xFF927CFF),
        secondary: Color(0xFFAA96FF),
        surface: Color(0xFF1B1C24),
        onSurface: Color(0xFFF5F5F7),
        error: Color(0xFFFF7474),
      ),
      progressIndicatorTheme:
          const ProgressIndicatorThemeData(
        color: Color(0xFF927CFF),
        linearTrackColor: Color(0xFF292A35),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor:
            const Color(0xFF292A35),
        contentTextStyle: const TextStyle(
          color: Color(0xFFF5F5F7),
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius:
              BorderRadius.circular(12),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: Color(0xFF292A35),
        thickness: 1,
      ),
    );
  }

  Widget _buildDashboard() {
    final dashboard = _isAndroid
        ? const AndroidStoragePermissionGate(
            child: DashboardScreen(),
          )
        : const DashboardScreen();

    final error = _initializationError;

    if (error == null) {
      return dashboard;
    }

    return _OperationStartupWarning(
      message: error,
      child: dashboard,
    );
  }

  @override
  Widget build(BuildContext context) {
    return OperationManagerScope(
      manager: _operationManager,
      child: MaterialApp(
        title: 'SmartVault',
        debugShowCheckedModeBanner: false,
        theme: _buildTheme(),
        home: FutureBuilder<void>(
          future: _initialization,
          builder: (context, snapshot) {
            if (snapshot.connectionState !=
                ConnectionState.done) {
              return const _SmartVaultStartupScreen();
            }

            return _buildDashboard();
          },
        ),
      ),
    );
  }
}

/// Provides application-wide access to the
/// same Operation Manager instance.
///
/// The manager remains alive while users
/// navigate between screens.
class OperationManagerScope
    extends InheritedNotifier<OperationManager> {
  const OperationManagerScope({
    super.key,
    required OperationManager manager,
    required super.child,
  }) : super(notifier: manager);

  static OperationManager of(
    BuildContext context,
  ) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<
            OperationManagerScope>();

    if (scope == null || scope.notifier == null) {
      throw StateError(
        'OperationManagerScope was not found.',
      );
    }

    return scope.notifier!;
  }

  static OperationManager read(
    BuildContext context,
  ) {
    final scope = context
        .getInheritedWidgetOfExactType<
            OperationManagerScope>();

    if (scope == null || scope.notifier == null) {
      throw StateError(
        'OperationManagerScope was not found.',
      );
    }

    return scope.notifier!;
  }

  static OperationManager? maybeOf(
    BuildContext context,
  ) {
    return context
        .dependOnInheritedWidgetOfExactType<
            OperationManagerScope>()
        ?.notifier;
  }
}

class _SmartVaultStartupScreen
    extends StatelessWidget {
  const _SmartVaultStartupScreen();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: Color(0xFF101116),
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.folder_special_rounded,
                  color: Color(0xFFAA96FF),
                  size: 76,
                ),
                SizedBox(height: 24),
                Text(
                  'SmartVault',
                  style: TextStyle(
                    color: Color(0xFFF5F5F7),
                    fontSize: 30,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.8,
                  ),
                ),
                SizedBox(height: 8),
                Text(
                  'Your Files. Your Space. Your Control.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Color(0xFF9B9CA8),
                    fontSize: 13,
                  ),
                ),
                SizedBox(height: 36),
                SizedBox(
                  width: 160,
                  child: LinearProgressIndicator(
                    minHeight: 3,
                  ),
                ),
                SizedBox(height: 16),
                Text(
                  'Preparing SmartVault...',
                  style: TextStyle(
                    color: Color(0xFF9B9CA8),
                    fontSize: 12,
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

class _OperationStartupWarning
    extends StatefulWidget {
  final String message;

  final Widget child;

  const _OperationStartupWarning({
    required this.message,
    required this.child,
  });

  @override
  State<_OperationStartupWarning> createState() =>
      _OperationStartupWarningState();
}

class _OperationStartupWarningState
    extends State<_OperationStartupWarning> {
  bool _dismissed = false;

  void _showDetails() {
    showDialog<void>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text(
            'Operation Manager warning',
          ),
          content: SingleChildScrollView(
            child: SelectableText(
              widget.message,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
              },
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_dismissed) {
      return widget.child;
    }

    return Column(
      children: [
        Material(
          color: const Color(0xFF302820),
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                16,
                8,
                8,
                8,
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.warning_amber_rounded,
                    color: Color(0xFFFFC078),
                    size: 22,
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Some file operations may '
                      'be unavailable.',
                      style: TextStyle(
                        color: Color(0xFFF5F5F7),
                        fontSize: 12,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _showDetails,
                    child: const Text('Details'),
                  ),
                  IconButton(
                    tooltip: 'Dismiss warning',
                    onPressed: () {
                      setState(() {
                        _dismissed = true;
                      });
                    },
                    icon: const Icon(
                      Icons.close_rounded,
                      size: 18,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Expanded(
          child: widget.child,
        ),
      ],
    );
  }
}
