import '../conversion/converter.dart';
import '../studio/studio.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';

import '../../main.dart';
import '../../ui/file_glyph.dart';
import '../../ui/vault_design.dart';
import '../../ui/vault_page.dart';
import '../files/android_storage_category_service.dart';
import '../files/android_storage_overview_screen.dart';
import '../files/android_storage_stats_service.dart';
import '../operations/operation_manager.dart';
import 'dashboard_service.dart';
import 'operation_preview.dart';
import 'wave_art.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    super.key,
    required this.onNavigate,
    this.loadFiles = DashboardService.loadDashboardData,
  });
  final Future<DashboardData> Function() loadFiles;
  final ValueChanged<VaultPage> onNavigate;
  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late Future<DashboardData> dashboardFuture;
  OperationManager? _operationManager;

  final Set<String> _knownTerminalOperations = {};

  Timer? _operationRefreshTimer;
  bool _readingFiles = false;
  bool _refreshAfterRead = false;

  late Future<AndroidStorageStats?> _capacity;
  Timer? _greetingTimer;

  @override
  void initState() {
    super.initState();

    _loadDashboard();
    _scheduleGreeting();
  }

  void _scheduleGreeting() {
    final now = DateTime.now();
    final next = DateTime(now.year, now.month, now.day, now.hour + 1);
    _greetingTimer = Timer(next.difference(now), () {
      if (!mounted) return;
      setState(() {});
      _scheduleGreeting();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    final manager = OperationManagerScope.read(context);

    if (identical(manager, _operationManager)) {
      return;
    }

    _operationManager?.removeListener(_handleOperationChanges);

    _operationRefreshTimer?.cancel();

    _operationManager = manager;

    _knownTerminalOperations.clear();

    _knownTerminalOperations.addAll(
      manager.operations
          .where((operation) => operation.isTerminal)
          .map((operation) => operation.request.id),
    );

    manager.addListener(_handleOperationChanges);
  }

  @override
  void dispose() {
    _greetingTimer?.cancel();
    _operationRefreshTimer?.cancel();

    _operationManager?.removeListener(_handleOperationChanges);

    super.dispose();
  }

  // --------------------------------------------------
  // Dashboard refresh coordination.
  // --------------------------------------------------

  void _loadDashboard() {
    _readingFiles = true;
    dashboardFuture = widget.loadFiles().whenComplete(() {
      _readingFiles = false;
      if (_refreshAfterRead && mounted) {
        _refreshAfterRead = false;
        scheduleMicrotask(_refreshDashboard);
      }
    });
    _capacity = AndroidStorageStatsService.getStats()
        .then<AndroidStorageStats?>(
          (stats) => stats,
          onError: (Object error) => null,
        );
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

    _operationRefreshTimer = Timer(const Duration(milliseconds: 350), () {
      if (!mounted) return;

      unawaited(_refreshDashboard());
    });
  }

  Future<void> _refreshDashboard() async {
    if (!mounted) return;

    _operationRefreshTimer?.cancel();

    if (_readingFiles) {
      _refreshAfterRead = true;
    } else {
      setState(_loadDashboard);
    }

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
      if (studioSupports(path)) {
        if (mounted) await openStudio(context, paths: [path]);
        return;
      }
      final result = await OpenFilex.open(path);

      if (!mounted) return;

      if (result.type != ResultType.done) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              result.message.isEmpty ? 'Unable to open file.' : result.message,
            ),
          ),
        );
      }
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Unable to open file: $error')));
    }
  }

  void _openOverview([AndroidStorageCategory? category]) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AndroidStorageOverviewScreen(category: category),
      ),
    );
  }

  void _showRecent(
    List<DashboardFile> files, {
    AndroidStorageCategory? category,
  }) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => Scaffold(
          appBar: AppBar(title: Text(category?.label ?? 'Recent Files')),
          body: ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: files.length + 1,
            itemBuilder: (context, index) => index == 0
                ? Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      files.isEmpty
                          ? 'No matching files in SmartVault documents.'
                          : 'Recently modified in SmartVault documents',
                      style: Vault.caption,
                    ),
                  )
                : _fileRow(context, files[index - 1]),
          ),
        ),
      ),
    );
  }

  Widget _fileRow(BuildContext context, DashboardFile file) {
    final locale = MaterialLocalizations.of(context);
    final time = locale.formatTimeOfDay(
      TimeOfDay.fromDateTime(file.modifiedAt),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      leading: FileGlyph(file.name),
      title: Text(file.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        '${DashboardService.formatBytes(file.size)} · ${locale.formatShortDate(file.modifiedAt)}, $time',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Vault.caption,
      ),
      onTap: () => _openFile(file.path),
      trailing: PopupMenuButton<String>(
        tooltip: 'File actions',
        popUpAnimationStyle: VaultMotion.style(context, VaultMotion.menu),
        icon: const Icon(Icons.more_horiz, size: 20),
        onSelected: (action) {
          if (action == 'convert') {
            openConverter(context, paths: [file.path]);
            return;
          }
          if (action == 'open') {
            _openFile(file.path);
            return;
          }
          showDialog<void>(
            context: context,
            animationStyle: VaultMotion.style(context, VaultMotion.menu),
            builder: (context) => AlertDialog(
              title: Text(file.name),
              content: SingleChildScrollView(
                child: SelectableText(
                  '${file.path}\n\n${DashboardService.formatBytes(file.size)}\n${locale.formatFullDate(file.modifiedAt)} · $time',
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Close'),
                ),
              ],
            ),
          );
        },
        itemBuilder: (_) => [
          if (convertible(file.path))
            const PopupMenuItem(value: 'convert', child: Text('Convert file')),
          const PopupMenuItem(value: 'open', child: Text('Open')),
          PopupMenuItem(value: 'details', child: Text('Properties')),
        ],
      ),
    );
  }

  Widget _recent(AsyncSnapshot<DashboardData> snapshot) {
    final files = snapshot.data?.recentFiles;
    return GlassPanel(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(child: Text('Recent Files', style: Vault.heading)),
              TextButton(
                onPressed: files == null ? null : () => _showRecent(files),
                child: const Text('View All ›'),
              ),
            ],
          ),
          if (files != null && files.isNotEmpty)
            ...files.take(3).map((file) => _fileRow(context, file))
          else if (snapshot.connectionState == ConnectionState.waiting)
            const LinearProgressIndicator()
          else
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: Text(
                snapshot.hasError
                    ? 'Recent files could not be read.'
                    : 'No recent files in SmartVault documents.',
                style: Vault.caption,
              ),
            ),
        ],
      ),
    );
  }

  Widget _categories(AsyncSnapshot<DashboardData> snapshot, int columns) {
    final mobile = Theme.of(context).platform == TargetPlatform.android;
    final metrics = snapshot.data;
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 8.0;
        final width = ((constraints.maxWidth - gap * (columns - 1)) / columns)
            .floorToDouble();
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final category in AndroidStorageCategory.values)
              SizedBox(
                width: width,
                child: Tooltip(
                  message: mobile
                      ? '${category.label} in internal storage'
                      : '${category.label} in SmartVault documents',
                  child: GlassPanel(
                    padding: EdgeInsets.zero,
                    child: VaultAction(
                      onTap: mobile
                          ? () => _openOverview(category)
                          : metrics == null
                          ? null
                          : () => _showRecent(
                              metrics.recentByCategory[category] ?? [],
                              category: category,
                            ),
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          vertical: mobile ? 10 : 16,
                          horizontal: 2,
                        ),
                        child: Column(
                          children: [
                            VaultGlyph(
                              category.icon,
                              color: category.color,
                              size: mobile ? 27 : 34,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              category.label,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                              ),
                            ),
                            if (!mobile) ...[
                              const SizedBox(height: 4),
                              Text(
                                metrics == null
                                    ? '—'
                                    : DashboardService.formatBytes(
                                        metrics.categoryBytes[category] ?? 0,
                                      ),
                                style: Vault.caption,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _storage(bool mobile) => FutureBuilder<AndroidStorageStats?>(
    future: _capacity,
    builder: (context, snapshot) {
      final stats = snapshot.data;
      final volume = stats?.volume;
      return GlassPanel(
        frosted: true,
        padding: EdgeInsets.zero,
        child: VaultAction(
          onTap: mobile
              ? () => _openOverview()
              : () => widget.onNavigate(VaultPage.pc),
          child: Padding(
            padding: EdgeInsets.all(mobile ? 14 : 22),
            child: Row(
              children: [
                Icon(
                  mobile ? Icons.phone_android_rounded : Icons.storage_rounded,
                  size: mobile ? 30 : 42,
                  color: Vault.highlight,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        mobile
                            ? 'Internal Storage'
                            : volume == null
                            ? 'This PC'
                            : 'This PC ($volume)',
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        stats != null
                            ? '${stats.formattedUsed} of ${stats.formattedTotal} used'
                            : snapshot.connectionState == ConnectionState.done
                            ? 'Storage information unavailable'
                            : 'Reading storage…',
                        style: Vault.caption,
                      ),
                      if (stats != null && stats.totalBytes > 0) ...[
                        const SizedBox(height: 10),
                        VaultProgress(stats.usagePercentage / 100),
                      ],
                    ],
                  ),
                ),
                if (stats != null && stats.totalBytes > 0) ...[
                  const SizedBox(width: 10),
                  Text(
                    '${stats.usagePercentage.round()}%',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ],
                const Icon(Icons.chevron_right, size: 18, color: Vault.muted),
              ],
            ),
          ),
        ),
      );
    },
  );

  Widget _search() => Tooltip(
    message: 'Advanced Search',
    child: GlassPanel(
      padding: EdgeInsets.zero,
      child: VaultAction(
        onTap: () => widget.onNavigate(VaultPage.search),
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.search, size: 18),
              SizedBox(width: 8),
              Flexible(
                child: Text('Search files and folders…', style: Vault.caption),
              ),
              SizedBox(width: 12),
              Text('Ctrl + K', style: Vault.caption),
            ],
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final mobile = Theme.of(context).platform == TargetPlatform.android;
    final hour = DateTime.now().hour;
    final greeting = hour < 12
        ? 'Good Morning'
        : hour < 18
        ? 'Good Afternoon'
        : 'Good Evening';
    return Scaffold(
      appBar: mobile
          ? AppBar(
              title: const Text('SmartVault'),
              actions: [
                PopupMenuButton<VaultPage>(
                  popUpAnimationStyle: VaultMotion.style(
                    context,
                    VaultMotion.menu,
                  ),
                  tooltip: 'More tools',
                  onSelected: widget.onNavigate,
                  itemBuilder: (_) =>
                      [
                            VaultPage.drop,
                            VaultPage.converter,
                            VaultPage.studio,
                            VaultPage.optimize,
                            VaultPage.duplicates,
                            VaultPage.archives,
                            VaultPage.workspace,
                            VaultPage.favorites,
                            VaultPage.trash,
                            VaultPage.importFiles,
                            VaultPage.documents,
                            VaultPage.history,
                            VaultPage.recovery,
                          ]
                          .map(
                            (page) => PopupMenuItem(
                              value: page,
                              child: Text(page.label),
                            ),
                          )
                          .toList(),
                ),
              ],
            )
          : null,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final wide = !mobile && constraints.maxWidth >= 720;
          final header = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                greeting,
                style: TextStyle(
                  fontSize: mobile ? 25 : 32,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -1,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Your files, organized with SmartVault.',
                style: Vault.caption,
              ),
            ],
          );
          final preview = OperationPreview(
            hideWhenIdle: mobile,
            onOpen: () => widget.onNavigate(VaultPage.operations),
          );
          return RefreshIndicator(
            onRefresh: _refreshDashboard,
            child: FutureBuilder<DashboardData>(
              future: dashboardFuture,
              builder: (context, snapshot) => ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.all(
                  mobile
                      ? 12
                      : constraints.maxWidth < 500
                      ? 12
                      : 26,
                ),
                children: [
                  if (wide)
                    Row(
                      children: [
                        Expanded(child: header),
                        const SizedBox(width: 12),
                        Flexible(
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: _search(),
                          ),
                        ),
                      ],
                    )
                  else
                    header,
                  if (!wide && !mobile) ...[
                    const SizedBox(height: 12),
                    _search(),
                  ],
                  SizedBox(height: mobile ? 14 : 24),
                  if (wide)
                    LayoutBuilder(
                      builder: (context, box) {
                        final artWidth = box.maxWidth * 0.27;
                        return Stack(
                          children: [
                            Padding(
                              padding: EdgeInsets.only(right: artWidth + 14),
                              child: _storage(mobile),
                            ),
                            Positioned(
                              top: 0,
                              bottom: 0,
                              right: 0,
                              width: artWidth,
                              child: const WaveArt(),
                            ),
                          ],
                        );
                      },
                    )
                  else
                    _storage(mobile),
                  SizedBox(height: mobile ? 12 : 18),
                  if (!mobile)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 8),
                      child: Text('Files in Documents', style: Vault.caption),
                    ),
                  _categories(snapshot, wide ? 6 : 3),
                  SizedBox(height: mobile ? 14 : 20),
                  if (wide)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: _recent(snapshot)),
                        const SizedBox(width: 16),
                        Expanded(child: preview),
                      ],
                    )
                  else ...[
                    _recent(snapshot),
                    const SizedBox(height: 14),
                    preview,
                  ],
                  if (!mobile)
                    Align(
                      alignment: Alignment.centerRight,
                      child: IconButton(
                        tooltip: 'Refresh dashboard',
                        onPressed: _refreshDashboard,
                        icon: const Icon(Icons.refresh, size: 18),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
