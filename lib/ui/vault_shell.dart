import '../features/drop/drop_page.dart';
import '../features/conversion/converter.dart';
import '../features/studio/studio.dart';
import '../features/optimization/storage_tools.dart';
import '../features/workspace/location_search.dart';
import '../features/workspace/workspace.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../features/dashboard/dashboard_screen.dart';
import '../features/files/android_shared_storage_screen.dart';
import '../features/files/android_shared_storage_service.dart';
import '../features/files/android_storage_screen.dart';
import '../features/files/file_import_screen.dart';
import '../features/files/windows_storage_screen.dart';
import '../features/operations/operation_center_screen.dart';
import '../main.dart';
import 'motion_preferences.dart';
import 'vault_design.dart';

import 'vault_page.dart';

class VaultShell extends StatefulWidget {
  const VaultShell({super.key});
  @override
  State<VaultShell> createState() => _VaultShellState();
}

class _VaultShellState extends State<VaultShell> {
  final _navigator = GlobalKey<NavigatorState>();
  late final _observer = _SectionObserver((page) {
    if (mounted && page != _selected) setState(() => _selected = page);
  });
  VaultPage _selected = VaultPage.home;

  void _navigate(VaultPage page) {
    final navigator = _navigator.currentState!;
    if (_observer.blocksNavigation) return;
    if (page == VaultPage.importFiles) {
      final manager = OperationManagerScope.read(context);
      if (!manager.isInitialized ||
          manager.isInitializing ||
          manager.isPersistenceBlocked ||
          !manager.isStartupRecoveryReconciled) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text(
              'Import is unavailable until startup checks finish.',
            ),
            action: SnackBarAction(
              label: 'Review',
              onPressed: () => _navigate(VaultPage.operations),
            ),
          ),
        );
        return;
      }
    }
    if (page == VaultPage.home) {
      navigator.popUntil((route) => route.isFirst);
    } else if (page == VaultPage.search ||
        page != _selected ||
        _observer.hasDetail) {
      navigator.pushNamedAndRemoveUntil(page.name, (route) => route.isFirst);
    }
  }

  Route<void> _route(RouteSettings settings) {
    final page = VaultPage.values.firstWhere(
      (item) => item.name == settings.name,
      orElse: () => VaultPage.home,
    );
    void selectTab(int index) => _navigate(
      [VaultPage.operations, VaultPage.history, VaultPage.recovery][index],
    );
    return MaterialPageRoute<void>(
      settings: settings,
      builder: (context) => switch (page) {
        VaultPage.drop => const DropPage(),
        VaultPage.converter => const FileConverter(),
        VaultPage.studio => const DocumentStudio(),
        VaultPage.duplicates || VaultPage.optimize => StorageTools(
          duplicates: page == VaultPage.duplicates,
          onNavigate: _navigate,
        ),
        VaultPage.archives => const Workspace(archives: true),
        VaultPage.workspace => const Workspace(),
        VaultPage.favorites => const Workspace(showFavorites: true),
        VaultPage.trash => const Workspace(showTrash: true),
        VaultPage.home => DashboardScreen(onNavigate: _navigate),
        VaultPage.files || VaultPage.pc =>
          Theme.of(context).platform == TargetPlatform.android
              ? const AndroidSharedStorageScreen()
              : const WindowsStorageScreen(),
        VaultPage.search => const LocationSearch(),
        VaultPage.drives => const WindowsStorageScreen(drivesOnly: true),
        VaultPage.documents =>
          Theme.of(context).platform == TargetPlatform.android
              ? AndroidSharedStorageScreen(
                  initialPath:
                      '${AndroidSharedStorageService.storageRoot}/Documents',
                )
              : const WindowsStorageScreen(initialLocationName: 'Documents'),
        VaultPage.operations => OperationCenterScreen(onTabChanged: selectTab),
        VaultPage.history => OperationCenterScreen(
          initialTab: 1,
          onTabChanged: selectTab,
        ),
        VaultPage.recovery => OperationCenterScreen(
          initialTab: 2,
          onTabChanged: selectTab,
        ),
        VaultPage.importFiles => const FileImportScreen(),
        VaultPage.settings => _Settings(onNavigate: _navigate),
        VaultPage.provider => const AndroidStorageScreen(),
        VaultPage.device => throw StateError('Device pairing is reserved.'),
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final content = NavigatorPopHandler<Object?>(
      onPopWithResult: (result) => _navigator.currentState?.maybePop(result),
      child: Navigator(
        key: _navigator,
        observers: [_observer],
        onGenerateRoute: _route,
      ),
    );
    final mobile = Theme.of(context).platform == TargetPlatform.android;
    final primary = [
      VaultPage.home,
      VaultPage.files,
      VaultPage.operations,
      VaultPage.settings,
    ];
    final mobilePage = switch (_selected) {
      VaultPage.drop ||
      VaultPage.converter ||
      VaultPage.studio ||
      VaultPage.duplicates ||
      VaultPage.optimize => VaultPage.home,
      VaultPage.workspace ||
      VaultPage.archives ||
      VaultPage.favorites ||
      VaultPage.trash ||
      VaultPage.documents ||
      VaultPage.provider ||
      VaultPage.search => VaultPage.files,
      VaultPage.recovery || VaultPage.history => VaultPage.operations,
      VaultPage.importFiles => VaultPage.settings,
      _ => _selected,
    };
    return CallbackShortcuts(
      bindings: {
        if (!mobile)
          const SingleActivator(LogicalKeyboardKey.keyK, control: true): () =>
              _navigate(VaultPage.search),
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          body: SafeArea(
            bottom: !mobile,
            child: LayoutBuilder(
              builder: (context, constraints) {
                if (mobile) return content;
                final compact = constraints.maxWidth < 900;
                return Row(
                  children: [
                    SizedBox(
                      width: compact ? 78 : 208,
                      child: _Sidebar(
                        compact: compact,
                        selected: _selected,
                        onNavigate: _navigate,
                      ),
                    ),
                    const VerticalDivider(width: 1),
                    Expanded(child: content),
                  ],
                );
              },
            ),
          ),
          bottomNavigationBar: mobile
              ? SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(8, 0, 8, 5),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: NavigationBar(
                        height: 68,
                        backgroundColor: Vault.surface,
                        indicatorColor: Vault.selected,
                        animationDuration: VaultMotion.of(
                          context,
                          VaultMotion.selection,
                        ),
                        selectedIndex: primary
                            .indexOf(mobilePage)
                            .clamp(0, 3)
                            .toInt(),
                        onDestinationSelected: (index) {
                          HapticFeedback.selectionClick();
                          _navigate(primary[index]);
                        },
                        destinations: [
                          for (final page in primary)
                            NavigationDestination(
                              icon: Icon(page.icon, color: Vault.muted),
                              selectedIcon: Icon(
                                page.icon,
                                color: Vault.highlight,
                              ),
                              label: page.label,
                            ),
                        ],
                      ),
                    ),
                  ),
                )
              : null,
        ),
      ),
    );
  }
}

class _SectionObserver extends NavigatorObserver {
  _SectionObserver(this.onChanged);
  final ValueChanged<VaultPage> onChanged;
  final _routes = <Route<dynamic>>[];
  bool get blocksNavigation =>
      _routes.isNotEmpty &&
      (_routes.last is PopupRoute ||
          _routes.any(
            (route) =>
                route.settings.name == VaultPage.importFiles.name &&
                route.popDisposition == RoutePopDisposition.doNotPop,
          ));
  bool get hasDetail =>
      _routes.isNotEmpty && _routes.last.settings.name == null;
  void _sync() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final name = _routes.reversed
          .map((r) => r.settings.name)
          .whereType<String>()
          .firstOrNull;
      onChanged(
        VaultPage.values.firstWhere(
          (p) => p.name == name,
          orElse: () => VaultPage.home,
        ),
      );
    });
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes.add(route);
    _sync();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes.remove(route);
    _sync();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes.remove(route);
    _sync();
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({
    required this.compact,
    required this.selected,
    required this.onNavigate,
  });
  final bool compact;
  final VaultPage selected;
  final ValueChanged<VaultPage> onNavigate;
  Widget _item(VaultPage page) {
    final reserved = page == VaultPage.device;
    return Tooltip(
      message: reserved ? 'Android Device · Planned' : page.label,
      child: VaultAction(
        selected: selected == page,
        onTap: reserved ? null : () => onNavigate(page),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          child: Row(
            mainAxisAlignment: compact
                ? MainAxisAlignment.center
                : MainAxisAlignment.start,
            children: [
              Icon(
                page.icon,
                size: 21,
                color: reserved ? Vault.muted : Vault.ink,
              ),
              if (!compact) ...[
                const SizedBox(width: 12),
                Flexible(
                  child: Text(
                    page.label,
                    style: TextStyle(
                      color: reserved ? Vault.muted : Vault.ink,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _group(String name) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Divider(height: 22),
      if (!compact)
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 0, 7),
          child: Text(name, style: Vault.caption),
        ),
    ],
  );
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(gradient: Vault.panelGradient),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(10, 16, 10, 8),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              mainAxisAlignment: compact
                  ? MainAxisAlignment.center
                  : MainAxisAlignment.start,
              children: [
                const Icon(Icons.folder_rounded, color: Vault.accent, size: 31),
                if (!compact) ...[
                  const SizedBox(width: 8),
                  const Flexible(
                    child: Text('SmartVault', style: Vault.heading),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
          Expanded(
            child: ListView(
              children: [
                for (final page in [
                  VaultPage.home,
                  VaultPage.files,
                  VaultPage.operations,
                  VaultPage.archives,
                  VaultPage.workspace,
                  VaultPage.favorites,
                  VaultPage.trash,
                  VaultPage.history,
                ])
                  _item(page),
                _group('Storage'),
                for (final page in [
                  VaultPage.pc,
                  VaultPage.drives,
                  VaultPage.device,
                ])
                  _item(page),
                _group('Tools'),
                _item(VaultPage.search),
                _item(VaultPage.drop),
                _item(VaultPage.converter),
                _item(VaultPage.studio),
                _item(VaultPage.optimize),
                _item(VaultPage.duplicates),
                _item(VaultPage.importFiles),
                _item(VaultPage.recovery),
              ],
            ),
          ),
          const Divider(),
          _item(VaultPage.settings),
        ],
      ),
    ),
  );
}

class _Settings extends StatefulWidget {
  const _Settings({required this.onNavigate});
  final ValueChanged<VaultPage> onNavigate;
  @override
  State<_Settings> createState() => _SettingsState();
}

class _SettingsState extends State<_Settings> {
  @override
  Widget build(BuildContext context) {
    final motion = MotionPreferences.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          GlassPanel(
            padding: EdgeInsets.zero,
            child: SwitchListTile(
              title: const Text('Reduce motion'),
              subtitle: const Text(
                'System accessibility preferences also apply.',
              ),
              value: motion.reduced,
              onChanged: (value) async {
                final saved = motion.setReduced(value);
                setState(() {});
                if (!await saved && context.mounted)
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Motion preference applies for this session.',
                      ),
                    ),
                  );
              },
            ),
          ),
          const SizedBox(height: 16),
          GlassPanel(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (final page in [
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
                  VaultPage.history,
                  VaultPage.recovery,
                  VaultPage.documents,
                  if (Theme.of(context).platform == TargetPlatform.android)
                    VaultPage.provider,
                ])
                  ListTile(
                    leading: Icon(page.icon, color: Vault.highlight),
                    title: Text(page.label),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => widget.onNavigate(page),
                  ),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('SmartVault  v0.4.0', style: Vault.caption),
          ),
        ],
      ),
    );
  }
}
