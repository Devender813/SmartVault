import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';

import '../../main.dart';

import 'dashboard_service.dart';

import '../files/file_import_screen.dart';
import '../files/platform_file_browser_screen.dart';
import '../files/android_shared_storage_screen.dart';
import '../files/android_shared_storage_service.dart';
import '../files/android_storage_overview_card.dart';

import '../operations/operation_center_screen.dart';
import '../operations/operation_manager.dart';
import '../operations/operation_models.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() =>
      _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late Future<DashboardData> dashboardFuture;

  OperationManager? _operationManager;

  final Set<String> _knownTerminalOperations = {};

  Timer? _operationRefreshTimer;

  int _storageRefreshVersion = 0;

  @override
  void initState() {
    super.initState();

    _loadDashboard();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    final manager = OperationManagerScope.maybeOf(context);

    if (identical(manager, _operationManager)) {
      return;
    }

    _operationManager?.removeListener(
      _handleOperationChanges,
    );

    _operationRefreshTimer?.cancel();

    _operationManager = manager;

    _knownTerminalOperations.clear();

    if (manager != null) {
      _knownTerminalOperations.addAll(
        manager.operations
            .where((operation) => operation.isTerminal)
            .map((operation) => operation.request.id),
      );

      manager.addListener(_handleOperationChanges);
    }
  }

  @override
  void dispose() {
    _operationRefreshTimer?.cancel();

    _operationManager?.removeListener(
      _handleOperationChanges,
    );

    super.dispose();
  }

  // --------------------------------------------------
  // Dashboard refresh coordination.
  // --------------------------------------------------

  void _loadDashboard() {
    dashboardFuture = DashboardService.loadDashboardData();
  }

  void _handleOperationChanges() {
    if (!mounted) return;

    final manager = _operationManager;

    if (manager == null || !manager.isInitialized) {
      return;
    }

    bool requiresRefresh = false;

    final currentTerminalIds = <String>{};

    for (final operation in manager.operations) {
      if (!operation.isTerminal) {
        continue;
      }

      final id = operation.request.id;

      currentTerminalIds.add(id);

      if (!_knownTerminalOperations.contains(id)) {
        requiresRefresh = true;
      }
    }

    _knownTerminalOperations
      ..clear()
      ..addAll(currentTerminalIds);

    if (!requiresRefresh) {
      return;
    }

    _operationRefreshTimer?.cancel();

    _operationRefreshTimer = Timer(
      const Duration(milliseconds: 350),
      () {
        if (!mounted) return;

        unawaited(_refreshDashboard());
      },
    );
  }

  Future<void> _refreshDashboard() async {
    if (!mounted) return;

    _operationRefreshTimer?.cancel();

    setState(() {
      _storageRefreshVersion++;
      _loadDashboard();
    });

    final refreshFuture = dashboardFuture;

    try {
      await refreshFuture;
    } catch (_) {
      // FutureBuilder displays dashboard loading errors.
    }
  }

  // --------------------------------------------------
  // File and screen navigation.
  // --------------------------------------------------

  Future<void> _openFile(String path) async {
    try {
      final result = await OpenFilex.open(path);

      if (!mounted) return;

      if (result.type != ResultType.done) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              result.message.isEmpty
                  ? 'Unable to open file.'
                  : result.message,
            ),
          ),
        );
      }
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Unable to open file: $error',
          ),
        ),
      );
    }
  }

  void _showComingSoon(String feature) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '$feature is coming soon!',
        ),
      ),
    );
  }

  Future<void> _openFileBrowser({
    bool documentsMode = false,
  }) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) {
          if (Platform.isAndroid) {
            return AndroidSharedStorageScreen(
              initialPath: documentsMode
                  ? '${AndroidSharedStorageService.storageRoot}/Documents'
                  : null,
            );
          }

          return PlatformFileBrowserScreen(
            documentsMode: documentsMode,
          );
        },
      ),
    );

    if (!mounted) return;

    await _refreshDashboard();
  }

  Future<void> _openImportScreen() async {
    final manager = _operationManager;

    if (manager != null &&
        (!manager.isInitialized ||
            manager.isInitializing ||
            manager.isPersistenceBlocked ||
            !manager.isStartupRecoveryReconciled)) {
      _showOperationUnavailable();
      return;
    }

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const FileImportScreen(),
      ),
    );

    if (!mounted) return;

    await _refreshDashboard();
  }

  Future<void> _openOperationCenter() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const OperationCenterScreen(),
      ),
    );

    if (!mounted) return;

    await _refreshDashboard();
  }

  void _showOperationUnavailable() {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Text(
            'File operations are currently unavailable. '
            'Review Operation Center for details.',
          ),
          action: SnackBarAction(
            label: 'Review',
            onPressed: () {
              if (!mounted) return;

              unawaited(_openOperationCenter());
            },
          ),
        ),
      );
  }

  // --------------------------------------------------
  // Dashboard layout.
  // --------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF101116),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: const Color(0xFF927CFF),
        foregroundColor: Colors.white,
        onPressed: _openImportScreen,
        icon: const Icon(Icons.add),
        label: const Text('Import Files'),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          color: const Color(0xFF927CFF),
          onRefresh: _refreshDashboard,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(
                  20,
                  24,
                  20,
                  110,
                ),
                sliver: SliverList(
                  delegate: SliverChildListDelegate([
                    _buildHeader(),
                    const SizedBox(height: 28),
                    _buildSectionTitle(
                      'Storage Overview',
                    ),
                    const SizedBox(height: 14),
                    if (Platform.isAndroid)
                      AndroidStorageOverviewCard(
                        key: ValueKey(
                          _storageRefreshVersion,
                        ),
                      )
                    else
                      _buildStorageCard(),
                    const SizedBox(height: 30),
                    _buildSectionTitle(
                      'File Operations',
                    ),
                    const SizedBox(height: 14),
                    _DashboardOperationCard(
                      onTap: _openOperationCenter,
                    ),
                    const SizedBox(height: 30),
                    _buildSectionTitle(
                      'Quick Access',
                    ),
                    const SizedBox(height: 14),
                    _buildQuickAccess(),
                    const SizedBox(height: 30),
                    _buildSectionTitle(
                      'Recent Files',
                    ),
                    const SizedBox(height: 14),
                    _buildRecentFiles(),
                  ]),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Row(
      children: [
        Container(
          height: 48,
          width: 48,
          decoration: BoxDecoration(
            color: const Color(0xFF927CFF).withValues(
              alpha: 0.15,
            ),
            borderRadius: BorderRadius.circular(15),
          ),
          child: const Icon(
            Icons.shield_rounded,
            color: Color(0xFF927CFF),
            size: 28,
          ),
        ),
        const SizedBox(width: 13),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'SmartVault',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 23,
                  fontWeight: FontWeight.bold,
                ),
              ),
              SizedBox(height: 3),
              Text(
                'Your files. Your control.',
                style: TextStyle(
                  color: Colors.white54,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
        _OperationHeaderButton(
          onTap: _openOperationCenter,
        ),
        IconButton(
          onPressed: _refreshDashboard,
          icon: const Icon(
            Icons.refresh_rounded,
            color: Colors.white70,
          ),
          tooltip: 'Refresh dashboard',
        ),
      ],
    );
  }

  Widget _buildSectionTitle(String title) {
    return Text(
      title,
      style: const TextStyle(
        color: Colors.white,
        fontSize: 18,
        fontWeight: FontWeight.w600,
      ),
    );
  }

  // --------------------------------------------------
  // Storage overview.
  // --------------------------------------------------

  Widget _buildStorageCard() {
    return FutureBuilder<DashboardData>(
      future: dashboardFuture,
      builder: (context, snapshot) {
        final isRefreshing =
            snapshot.connectionState ==
                ConnectionState.waiting;

        if (isRefreshing && !snapshot.hasData) {
          return _storageContainer(
            const Center(
              child: CircularProgressIndicator(
                color: Color(0xFF927CFF),
              ),
            ),
          );
        }

        if (snapshot.hasError || !snapshot.hasData) {
          return _storageContainer(
            const Text(
              'Unable to load storage information.',
              style: TextStyle(
                color: Colors.white70,
              ),
            ),
          );
        }

        final data = snapshot.data!;

        return _storageContainer(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.folder_copy_rounded,
                    color: Color(0xFF927CFF),
                    size: 23,
                  ),
                  const SizedBox(width: 9),
                  const Expanded(
                    child: Text(
                      'SmartVault files',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  if (isRefreshing)
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Color(0xFF927CFF),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 18),
              Text(
                DashboardService.formatBytes(
                  data.usedBytes,
                ),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 30,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 7),
              Text(
                '${data.totalFiles} files stored in SmartVault',
                style: const TextStyle(
                  color: Colors.white54,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 18),
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: LinearProgressIndicator(
                  value: isRefreshing ? null : 1.0,
                  minHeight: 6,
                  backgroundColor: const Color(0xFF30313B),
                  valueColor: const AlwaysStoppedAnimation(
                    Color(0xFF927CFF),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'Showing usage of SmartVault app files only',
                style: TextStyle(
                  color: Colors.white38,
                  fontSize: 11,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _storageContainer(Widget child) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF1B1C24),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: Colors.white.withValues(
            alpha: 0.05,
          ),
        ),
      ),
      child: child,
    );
  }

  // --------------------------------------------------
  // Quick access.
  // --------------------------------------------------

  Widget _buildQuickAccess() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 1000
            ? 4
            : constraints.maxWidth >= 650
                ? 3
                : 2;

        return GridView.count(
          crossAxisCount: columns,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          mainAxisExtent: 132,
          children: [
            _QuickAccessTile(
              icon: Icons.folder_rounded,
              title: 'File Explorer',
              subtitle: 'Browse your files',
              onTap: () => _openFileBrowser(),
            ),
            _QuickAccessTile(
              icon: Icons.upload_file_rounded,
              title: 'Import Files',
              subtitle: 'Add new files',
              onTap: _openImportScreen,
            ),
            _QuickAccessTile(
              icon: Icons.description_rounded,
              title: 'Documents',
              subtitle: 'Open your Documents folder',
              onTap: () => _openFileBrowser(
                documentsMode: true,
              ),
            ),
            _QuickAccessTile(
              icon: Icons.copy_all_rounded,
              title: 'Duplicates',
              subtitle: 'Find duplicate files',
              onTap: () => _showComingSoon(
                'Duplicate Manager',
              ),
            ),
          ],
        );
      },
    );
  }

  // --------------------------------------------------
  // Recent files.
  // --------------------------------------------------

  Widget _buildRecentFiles() {
    return FutureBuilder<DashboardData>(
      future: dashboardFuture,
      builder: (context, snapshot) {
        final isRefreshing =
            snapshot.connectionState ==
                ConnectionState.waiting;

        if (isRefreshing && !snapshot.hasData) {
          return const Padding(
            padding: EdgeInsets.all(24),
            child: Center(
              child: CircularProgressIndicator(
                color: Color(0xFF927CFF),
              ),
            ),
          );
        }

        if (snapshot.hasError || !snapshot.hasData) {
          return _emptyRecentFiles(
            'Could not load recent files.',
          );
        }

        final recentFiles = snapshot.data!.recentFiles;

        if (recentFiles.isEmpty) {
          return Column(
            children: [
              if (isRefreshing)
                const Padding(
                  padding: EdgeInsets.only(bottom: 10),
                  child: LinearProgressIndicator(
                    minHeight: 2,
                    color: Color(0xFF927CFF),
                  ),
                ),
              _emptyRecentFiles(
                'Your recent files will appear here.',
              ),
            ],
          );
        }

        return Column(
          children: [
            if (isRefreshing)
              const Padding(
                padding: EdgeInsets.only(bottom: 10),
                child: LinearProgressIndicator(
                  minHeight: 2,
                  color: Color(0xFF927CFF),
                ),
              ),
            ...recentFiles.map((file) {
              return Padding(
                padding: const EdgeInsets.only(
                  bottom: 9,
                ),
                child: _RecentFileTile(
                  name: file.name,
                  size: DashboardService.formatBytes(
                    file.size,
                  ),
                  onTap: () => _openFile(file.path),
                ),
              );
            }),
          ],
        );
      },
    );
  }

  Widget _emptyRecentFiles(String message) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: const Color(0xFF1B1C24),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: const TextStyle(
          color: Colors.white54,
          fontSize: 13,
        ),
      ),
    );
  }
}

// --------------------------------------------------
// Operation Center header shortcut.
// --------------------------------------------------

class _OperationHeaderButton extends StatelessWidget {
  final VoidCallback onTap;

  const _OperationHeaderButton({
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final manager = OperationManagerScope.maybeOf(
      context,
    );

    if (manager == null) {
      return const SizedBox.shrink();
    }

    final count = manager.activeOperations.length;

    final needsAttention =
        manager.attentionRequiredCount > 0 ||
        manager.activeOperations.any(
          (operation) =>
              operation.status ==
              OperationStatus.waitingForConflict,
        ) ||
        manager.persistenceError != null ||
        manager.isPersistenceBlocked ||
        manager.hasStartupRecoveryIssues ||
        manager.orphanedRecoveryRecords.isNotEmpty;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        IconButton(
          onPressed: onTap,
          tooltip: needsAttention
              ? 'Operation Center — attention required'
              : 'Operation Center',
          icon: Icon(
            Icons.swap_horiz_rounded,
            color: needsAttention
                ? const Color(0xFFFFC078)
                : const Color(0xFFAA96FF),
            size: 26,
          ),
        ),
        if (count > 0 || needsAttention)
          Positioned(
            top: 3,
            right: 3,
            child: IgnorePointer(
              child: Container(
                constraints: const BoxConstraints(
                  minWidth: 17,
                  minHeight: 17,
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 4,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: needsAttention
                      ? const Color(0xFFFFC078)
                      : const Color(0xFF927CFF),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: const Color(0xFF101116),
                    width: 1.5,
                  ),
                ),
                child: Text(
                  needsAttention
                      ? '!'
                      : count > 99
                          ? '99+'
                          : '$count',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Color(0xFF101116),
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

// --------------------------------------------------
// Live dashboard operation card.
// --------------------------------------------------

class _DashboardOperationCard extends StatelessWidget {
  final VoidCallback onTap;

  const _DashboardOperationCard({
    required this.onTap,
  });

  static const _accent = Color(0xFFAA96FF);
  static const _muted = Color(0xFF9B9CA8);
  static const _warning = Color(0xFFFFC078);
  static const _success = Color(0xFF69D6A0);
  static const _blue = Color(0xFF78B8FF);
  static const _error = Color(0xFFFF7474);

  @override
  Widget build(BuildContext context) {
    final manager = OperationManagerScope.maybeOf(
      context,
    );

    if (manager == null) {
      return const SizedBox.shrink();
    }

    final active = manager.activeOperation;

    final activeCount = manager.activeOperations
        .where(
          (operation) =>
              operation.status != OperationStatus.queued,
        )
        .length;

    final queuedCount = manager.queuedCount;

    final attentionCount =
        manager.attentionRequiredCount;

    final orphanCount =
        manager.orphanedRecoveryRecords.length;

    final hasConflict =
        active?.status ==
            OperationStatus.waitingForConflict;

    final hasPersistenceError =
        manager.persistenceError != null ||
        manager.isPersistenceBlocked;

    final hasStartupIssues =
        manager.hasStartupRecoveryIssues ||
        orphanCount > 0;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xFF252039),
            Color(0xFF1B1C24),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: hasStartupIssues || hasPersistenceError
              ? _warning.withValues(alpha: 0.25)
              : _accent.withValues(alpha: 0.14),
        ),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: _accent.withValues(
                          alpha: 0.13,
                        ),
                        borderRadius:
                            BorderRadius.circular(13),
                      ),
                      child: const Icon(
                        Icons.swap_horiz_rounded,
                        color: _accent,
                        size: 26,
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment:
                            CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Operation Center',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          SizedBox(height: 4),
                          Text(
                            'Transfers, queue and history',
                            style: TextStyle(
                              color: _muted,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right_rounded,
                      color: _accent,
                      size: 24,
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                Row(
                  children: [
                    Expanded(
                      child: _buildCounter(
                        label: 'Active',
                        count: activeCount,
                        color: _accent,
                      ),
                    ),
                    _buildCounterDivider(),
                    Expanded(
                      child: _buildCounter(
                        label: 'Queued',
                        count: queuedCount,
                        color: _blue,
                      ),
                    ),
                    _buildCounterDivider(),
                    Expanded(
                      child: _buildCounter(
                        label: 'Attention',
                        count: attentionCount + orphanCount,
                        color: _warning,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                if (manager.isInitializing ||
                    !manager.isInitialized)
                  _buildInitializingState()
                else if (active != null)
                  _buildActiveOperation(active)
                else
                  _buildIdleState(
                    queuedCount: queuedCount,
                    isBlocked: hasPersistenceError ||
                        hasStartupIssues ||
                        !manager.isStartupRecoveryReconciled,
                    needsAttention: attentionCount > 0,
                  ),
                if (hasConflict)
                  _buildAlert(
                    icon: Icons.warning_amber_rounded,
                    message: 'A transfer needs your decision. '
                        'Open Operation Center to continue.',
                  ),
                if (attentionCount > 0)
                  _buildAlert(
                    icon: Icons.warning_amber_rounded,
                    message: '$attentionCount '
                        '${attentionCount == 1 ? 'operation needs' : 'operations need'}'
                        ' inspection.',
                  ),
                if (hasStartupIssues)
                  _buildAlert(
                    icon: Icons.shield_outlined,
                    message: 'Startup recovery detected '
                        '${manager.startupRecoveryIssues.length} '
                        'issue(s). Review the recovery '
                        'information in Operation Center.',
                  ),
                if (orphanCount > 0)
                  _buildAlert(
                    icon: Icons.folder_special_outlined,
                    message: '$orphanCount unmatched recovery '
                        'record(s) have been retained.',
                  ),
                if (hasPersistenceError)
                  _buildAlert(
                    icon: Icons.error_outline_rounded,
                    message: 'Operation history storage '
                        'requires attention. New operations '
                        'may be restricted.',
                  ),
                const SizedBox(height: 16),
                const Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text(
                      'View operations',
                      style: TextStyle(
                        color: _accent,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    SizedBox(width: 5),
                    Icon(
                      Icons.arrow_forward_rounded,
                      color: _accent,
                      size: 15,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCounter({
    required String label,
    required int count,
    required Color color,
  }) {
    return Column(
      children: [
        Text(
          '$count',
          style: TextStyle(
            color: color,
            fontSize: 26,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: _muted,
            fontSize: 11,
          ),
        ),
      ],
    );
  }

  Widget _buildCounterDivider() {
    return Container(
      width: 1,
      height: 36,
      color: Colors.white.withValues(
        alpha: 0.07,
      ),
    );
  }

  Widget _buildInitializingState() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: Colors.black.withValues(
          alpha: 0.15,
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      child: const Row(
        children: [
          SizedBox(
            width: 19,
            height: 19,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: _accent,
            ),
          ),
          SizedBox(width: 12),
          Expanded(
            child: Text(
              'Restoring operations and checking recovery...',
              style: TextStyle(
                color: _muted,
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildIdleState({
    required int queuedCount,
    required bool isBlocked,
    required bool needsAttention,
  }) {
    final hasQueued = queuedCount > 0;

    final warning = isBlocked || needsAttention;

    final icon = warning
        ? Icons.warning_amber_rounded
        : hasQueued
            ? Icons.schedule_rounded
            : Icons.check_circle_outline_rounded;

    final color = warning
        ? _warning
        : hasQueued
            ? _blue
            : _success;

    final title = isBlocked
        ? 'Operations currently restricted'
        : needsAttention
            ? 'Inspection required'
            : hasQueued
                ? 'Operations queued'
                : 'No active operations';

    final description = isBlocked
        ? 'Review startup recovery and storage warnings.'
        : needsAttention
            ? 'Review the affected operations.'
            : hasQueued
                ? 'Waiting for execution.'
                : 'Your file transfers will appear here.';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: Colors.black.withValues(
          alpha: 0.15,
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(
            icon,
            color: color,
            size: 21,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment:
                  CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  description,
                  style: const TextStyle(
                    color: _muted,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActiveOperation(
    OperationSnapshot operation,
  ) {
    final request = operation.request;
    final progress = operation.progress;

    final progressValue =
        progress.byteProgress ?? progress.itemProgress;

    final statusColor = _statusColor(
      operation.status,
    );

    final isImport =
        request.backend == OperationBackend.fileImport;

    final isPreparing =
        operation.status == OperationStatus.preparing;

    final isRunning =
        operation.status == OperationStatus.running;

    final isFinalizing =
        request.isTransfer &&
        isRunning &&
        progress.byteProgress == 1.0 &&
        progress.processedItems < progress.totalItems;

    final indeterminate =
        isPreparing ||
        isFinalizing ||
        (isRunning && progressValue == null);

    final showLiveMetrics =
        operation.capabilities.supportsByteProgress &&
        request.isTransfer &&
        isRunning &&
        !isFinalizing;

    final operationTitle = isImport
        ? 'Import files'
        : request.title;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.black.withValues(
          alpha: 0.18,
        ),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(
          color: Colors.white.withValues(
            alpha: 0.04,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isImport
                    ? Icons.file_download_outlined
                    : _operationIcon(request.type),
                color: _accent,
                size: 19,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  operationTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  operation.statusLabel,
                  textAlign: TextAlign.end,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: statusColor,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          if (request.isRetry) ...[
            const SizedBox(height: 9),
            _buildMetric(
              Icons.refresh_rounded,
              'Retry attempt ${request.retryAttempt}',
            ),
          ],
          if (progress.currentItem != null) ...[
            const SizedBox(height: 9),
            Text(
              progress.currentItem!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: _muted,
                fontSize: 11,
              ),
            ),
          ],
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              minHeight: 6,
              value: indeterminate
                  ? null
                  : progressValue ?? 0.0,
              backgroundColor:
                  const Color(0xFF30313B),
              valueColor: AlwaysStoppedAnimation<Color>(
                statusColor,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  isFinalizing
                      ? 'Finalizing and verifying...'
                      : _progressLabel(progress),
                  style: const TextStyle(
                    color: _muted,
                    fontSize: 11,
                  ),
                ),
              ),
              if (!indeterminate &&
                  progressValue != null)
                Text(
                  '${(progressValue * 100).toStringAsFixed(0)}%',
                  style: TextStyle(
                    color: statusColor,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
            ],
          ),
          if (operation.capabilities.supportsByteProgress &&
              request.isTransfer) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                if (showLiveMetrics &&
                    progress.bytesPerSecond > 0 &&
                    progress.bytesPerSecond.isFinite)
                  _buildMetric(
                    Icons.speed_rounded,
                    '${DashboardService.formatBytes(progress.bytesPerSecond.round())}/s',
                  ),
                if (showLiveMetrics &&
                    progress.estimatedRemaining != null)
                  _buildMetric(
                    Icons.schedule_rounded,
                    '${_formatDuration(progress.estimatedRemaining!)} left',
                  ),
                _buildMetric(
                  Icons.timer_outlined,
                  '${_formatDuration(progress.elapsed)} elapsed',
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMetric(
    IconData icon,
    String label,
  ) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          icon,
          color: _muted,
          size: 14,
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(
            color: _muted,
            fontSize: 11,
          ),
        ),
      ],
    );
  }

  Widget _buildAlert({
    required IconData icon,
    required String message,
  }) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _warning.withValues(
          alpha: 0.09,
        ),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            icon,
            color: _warning,
            size: 18,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: _warning,
                fontSize: 11,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _progressLabel(
    OperationProgress progress,
  ) {
    if (progress.totalBytes != null &&
        progress.totalBytes! > 0) {
      return '${DashboardService.formatBytes(progress.processedBytes)}'
          ' / '
          '${DashboardService.formatBytes(progress.totalBytes!)}';
    }

    return '${progress.processedItems}'
        ' / ${progress.totalItems} items processed';
  }

  String _formatDuration(
    Duration duration,
  ) {
    final hours = duration.inHours;

    final minutes =
        duration.inMinutes.remainder(60);

    final seconds =
        duration.inSeconds.remainder(60);

    if (hours > 0) {
      return '${hours}h ${minutes}m';
    }

    if (minutes > 0) {
      return '${minutes}m ${seconds}s';
    }

    return '${seconds}s';
  }

  IconData _operationIcon(
    OperationType type,
  ) {
    return switch (type) {
      OperationType.copy =>
        Icons.copy_rounded,
      OperationType.move =>
        Icons.drive_file_move_outline,
      OperationType.delete =>
        Icons.delete_outline_rounded,
      OperationType.rename =>
        Icons.edit_outlined,
      OperationType.createFolder =>
        Icons.create_new_folder_outlined,
    };
  }

  Color _statusColor(
    OperationStatus status,
  ) {
    return switch (status) {
      OperationStatus.completed =>
        _success,
      OperationStatus.failed =>
        _error,
      OperationStatus.paused ||
      OperationStatus.waitingForConflict ||
      OperationStatus.partiallyCompleted ||
      OperationStatus.interrupted ||
      OperationStatus.requiresRecovery =>
        _warning,
      OperationStatus.cancelled ||
      OperationStatus.cancelling =>
        _muted,
      OperationStatus.queued =>
        _blue,
      OperationStatus.preparing ||
      OperationStatus.running =>
        _accent,
    };
  }
}

// --------------------------------------------------
// Quick access tile.
// --------------------------------------------------

class _QuickAccessTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _QuickAccessTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFF1B1C24),
      borderRadius: BorderRadius.circular(17),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(17),
        child: Padding(
          padding: const EdgeInsets.all(15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                color: const Color(0xFF927CFF),
                size: 25,
              ),
              const SizedBox(height: 10),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white54,
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// --------------------------------------------------
// Recent file tile.
// --------------------------------------------------

class _RecentFileTile extends StatelessWidget {
  final String name;
  final String size;
  final VoidCallback onTap;

  const _RecentFileTile({
    required this.name,
    required this.size,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFF1B1C24),
      borderRadius: BorderRadius.circular(14),
      child: ListTile(
        onTap: onTap,
        leading: const Icon(
          Icons.insert_drive_file_rounded,
          color: Color(0xFF927CFF),
          size: 27,
        ),
        title: Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
        ),
        subtitle: Text(
          size,
          style: const TextStyle(
            color: Colors.white54,
            fontSize: 11,
          ),
        ),
        trailing: const Icon(
          Icons.chevron_right,
          color: Colors.white38,
        ),
      ),
    );
  }
}
