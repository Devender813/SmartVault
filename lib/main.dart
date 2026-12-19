import 'features/studio/document_job.dart';
import 'features/optimization/preview_cache.dart';
import 'features/optimization/scan_job.dart';
import 'features/archives/zip_executor.dart';
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'ui/vault_design.dart';
import 'ui/vault_shell.dart';
import 'ui/motion_preferences.dart';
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
  State<SmartVaultApp> createState() => _SmartVaultAppState();
}

class _SmartVaultAppState extends State<SmartVaultApp>
    with WidgetsBindingObserver {
  late final OperationManager _operationManager;

  late final Future<void> _initialization;

  String? _initializationError;

  bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  bool get _isWindows =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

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
          backend: OperationBackend.androidSharedStorage,
        ),
      );

      registry.register(
        AndroidSafExecutor(),
      );
    }

    // Register the dedicated import backend
    // on both supported platforms.
    if (_isAndroid || _isWindows) {
      registry.register(ScanJob());
      registry.register(PreviewCache());
      registry.register(DocumentExecutor());
      registry.register(DocumentExecutor(OperationBackend.conversion));
      registry.register(ZipExecutor(OperationBackend.zipCreate));
      registry.register(ZipExecutor(OperationBackend.zipExtract));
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
        await OperationRecoveryJournal.instance.initialize();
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
    final scan = ScanJob.id;
    if (_isAndroid &&
        scan != null &&
        state == AppLifecycleState.paused &&
        _operationManager.operationById(scan)?.canPause == true) {
      _operationManager.pause(scan);
    }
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

  Widget _buildDashboard() {
    final dashboard = _isAndroid
        ? const AndroidStoragePermissionGate(
            child: VaultShell(),
          )
        : const VaultShell();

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
        theme: Vault.theme(defaultTargetPlatform),
        builder: (context, child) => MotionPreferences(child: child!),
        home: FutureBuilder<void>(
          future: _initialization,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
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
class OperationManagerScope extends InheritedNotifier<OperationManager> {
  const OperationManagerScope({
    super.key,
    required OperationManager manager,
    required super.child,
  }) : super(notifier: manager);

  static OperationManager of(
    BuildContext context,
  ) {
    final scope =
        context.dependOnInheritedWidgetOfExactType<OperationManagerScope>();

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
    final scope =
        context.getInheritedWidgetOfExactType<OperationManagerScope>();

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
        .dependOnInheritedWidgetOfExactType<OperationManagerScope>()
        ?.notifier;
  }
}

class _SmartVaultStartupScreen extends StatelessWidget {
  const _SmartVaultStartupScreen();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: Vault.background,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.folder_special_rounded,
                  color: Vault.highlight,
                  size: 76,
                ),
                SizedBox(height: 24),
                Text(
                  'SmartVault',
                  style: TextStyle(
                    color: Vault.ink,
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
                    color: Vault.muted,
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
                    color: Vault.muted,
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

class _OperationStartupWarning extends StatefulWidget {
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

class _OperationStartupWarningState extends State<_OperationStartupWarning> {
  bool _dismissed = false;

  void _showDetails() {
    showDialog<void>(
      context: context,
      useRootNavigator: false,
      animationStyle: VaultMotion.style(context, VaultMotion.menu),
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
          color: Vault.cautionSurface,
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
                    color: Vault.warning,
                    size: 22,
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Some file operations may '
                      'be unavailable.',
                      style: TextStyle(
                        color: Vault.ink,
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
