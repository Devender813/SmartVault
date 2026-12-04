
import 'package:flutter/material.dart';

import 'dashboard_service.dart';
import '../files/file_import_screen.dart';
import '../files/platform_file_browser_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late Future<DashboardData> _dashboardFuture;

  static const Color background = Color(0xFF101116);
  static const Color surface = Color(0xFF1B1C24);
  static const Color surfaceLight = Color(0xFF242530);
  static const Color accent = Color(0xFF927CFF);
  static const Color muted = Color(0xFF9293A3);

  @override
  void initState() {
    super.initState();
    _loadDashboard();
  }

  void _loadDashboard() {
    _dashboardFuture = DashboardService.loadDashboardData();
  }

  Future<void> _refresh() async {
    setState(_loadDashboard);
    await _dashboardFuture;
  }

  void _openFileBrowser() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const PlatformFileBrowserScreen(),
      ),
    );
  }

  void _openImport() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const FileImportScreen(),
      ),
    );
  }

  void _openDuplicates() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Duplicate Manager is coming soon.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: background,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth >= 850;

            return Row(
              children: [
                if (isWide) _buildSidebar(),
                Expanded(
                  child: _buildMainContent(isWide),
                ),
              ],
            );
          },
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openImport,
        backgroundColor: accent,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Import files'),
      ),
    );
  }

  Widget _buildSidebar() {
    return Container(
      width: 245,
      decoration: const BoxDecoration(
        color: Color(0xFF15161D),
        border: Border(
          right: BorderSide(color: Color(0xFF292A35)),
        ),
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: 20,
        vertical: 28,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Icon(
                  Icons.shield_rounded,
                  color: accent,
                  size: 25,
                ),
              ),
              const SizedBox(width: 12),
              const Text(
                'SmartVault',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 48),
          _sidebarItem(
            Icons.dashboard_rounded,
            'Dashboard',
            selected: true,
            onTap: () {},
          ),
          _sidebarItem(
            Icons.folder_rounded,
            'File Explorer',
            onTap: _openFileBrowser,
          ),
          _sidebarItem(
            Icons.upload_file_rounded,
            'Import Files',
            onTap: _openImport,
          ),
          _sidebarItem(
            Icons.copy_all_rounded,
            'Duplicates',
            onTap: _openDuplicates,
          ),
          const Spacer(),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(15),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.lock_rounded,
                  color: accent,
                  size: 22,
                ),
                SizedBox(height: 10),
                Text(
                  'Your files, your control.',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                SizedBox(height: 5),
                Text(
                  'SmartVault keeps your files organized.',
                  style: TextStyle(
                    color: muted,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sidebarItem(
    IconData icon,
    String title, {
    bool selected = false,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: selected
            ? accent.withValues(alpha: 0.15)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: 13,
              vertical: 13,
            ),
            child: Row(
              children: [
                Icon(
                  icon,
                  color: selected ? accent : muted,
                  size: 20,
                ),
                const SizedBox(width: 13),
                Text(
                  title,
                  style: TextStyle(
                    color: selected ? Colors.white : muted,
                    fontWeight:
                        selected ? FontWeight.w600 : FontWeight.normal,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMainContent(bool isWide) {
    return RefreshIndicator(
      color: accent,
      onRefresh: _refresh,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              isWide ? 34 : 20,
              26,
              isWide ? 34 : 20,
              110,
            ),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                _buildHeader(isWide),
                const SizedBox(height: 30),
                _buildWelcomeCard(),
                const SizedBox(height: 25),
                _buildStorageSection(),
                const SizedBox(height: 32),
                _buildSectionHeading(
                  'Quick Access',
                  'Your frequently used locations',
                ),
                const SizedBox(height: 16),
                _buildQuickAccessGrid(isWide),
                const SizedBox(height: 32),
                _buildRecentFilesSection(),
              ]),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(bool isWide) {
    return Row(
      children: [
        if (!isWide) ...[
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.shield_rounded,
              color: accent,
            ),
          ),
          const SizedBox(width: 12),
        ],
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Dashboard',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 26,
                  fontWeight: FontWeight.bold,
                ),
              ),
              SizedBox(height: 4),
              Text(
                'Manage everything in one place.',
                style: TextStyle(
                  color: muted,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(13),
          ),
          child: const Icon(
            Icons.person_outline_rounded,
            color: Colors.white70,
          ),
        ),
      ],
    );
  }

  Widget _buildWelcomeCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xFF30275A),
            Color(0xFF201D35),
            Color(0xFF1B1C24),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: accent.withValues(alpha: 0.25),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'WELCOME TO SMARTVAULT',
                  style: TextStyle(
                    color: Color(0xFFC5B9FF),
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.8,
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Everything organized.\nAll in one place.',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 23,
                    height: 1.25,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: _openFileBrowser,
                  style: FilledButton.styleFrom(
                    backgroundColor: accent,
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(
                    Icons.folder_open_rounded,
                    size: 17,
                  ),
                  label: const Text('Explore files'),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          const Icon(
            Icons.cloud_done_rounded,
            size: 75,
            color: Color(0xFFB6A7FF),
          ),
        ],
      ),
    );
  }

  Widget _buildStorageSection() {
    return FutureBuilder<DashboardData>(
      future: _dashboardFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return _buildStorageLoading();
        }

        if (snapshot.hasError) {
          return _buildStorageError();
        }

        final data = snapshot.data;

        if (data == null) {
          return _buildStorageError();
        }

        return Container(
          padding: const EdgeInsets.all(21),
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(19),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.05),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'SmartVault Storage',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: _refresh,
                    icon: const Icon(
                      Icons.refresh_rounded,
                      color: muted,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  _statItem(
                    Icons.insert_drive_file_rounded,
                    '${data.totalFiles}',
                    'Total files',
                  ),
                  const SizedBox(width: 35),
                  _statItem(
                    Icons.storage_rounded,
                    DashboardService.formatBytes(data.usedBytes),
                    'Space used',
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: surfaceLight,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Row(
                  children: [
                    Icon(
                      Icons.info_outline_rounded,
                      size: 16,
                      color: accent,
                    ),
                    SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        'Showing SmartVault app files only, not total device storage.',
                        style: TextStyle(
                          color: muted,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildStorageLoading() {
    return Container(
      height: 150,
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(19),
      ),
      child: const Center(
        child: CircularProgressIndicator(color: accent),
      ),
    );
  }

  Widget _buildStorageError() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(19),
      ),
      child: const Row(
        children: [
          Icon(Icons.error_outline, color: Colors.orangeAccent),
          SizedBox(width: 12),
          Expanded(
            child: Text(
              'Unable to load storage information.',
              style: TextStyle(color: muted),
            ),
          ),
        ],
      ),
    );
  }

  Widget _statItem(
    IconData icon,
    String value,
    String label,
  ) {
    return Expanded(
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.13),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: accent, size: 21),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  label,
                  style: const TextStyle(
                    color: muted,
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

  Widget _buildSectionHeading(
    String title,
    String subtitle,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 19,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          subtitle,
          style: const TextStyle(
            color: muted,
            fontSize: 12,
          ),
        ),
      ],
    );
  }

  Widget _buildQuickAccessGrid(bool isWide) {
    final items = [
      _QuickAccessItem(
        icon: Icons.folder_open_rounded,
        title: 'File Explorer',
        subtitle: 'Browse your files',
        color: const Color(0xFFAA96FF),
        onTap: _openFileBrowser,
      ),
      _QuickAccessItem(
        icon: Icons.description_rounded,
        title: 'Documents',
        subtitle: 'Open your folders',
        color: const Color(0xFF6DB8FF),
        onTap: _openFileBrowser,
      ),
      _QuickAccessItem(
        icon: Icons.file_upload_rounded,
        title: 'Import Files',
        subtitle: 'Add new files',
        color: const Color(0xFF69D6B1),
        onTap: _openImport,
      ),
      _QuickAccessItem(
        icon: Icons.copy_all_rounded,
        title: 'Duplicates',
        subtitle: 'Find repeated files',
        color: const Color(0xFFFFB66D),
        onTap: _openDuplicates,
      ),
    ];

    final columns = isWide ? 4 : 2;

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: items.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: isWide ? 1.35 : 1.25,
      ),
      itemBuilder: (context, index) {
        return _buildQuickAccessCard(items[index]);
      },
    );
  }

  Widget _buildQuickAccessCard(_QuickAccessItem item) {
    return Material(
      color: surface,
      borderRadius: BorderRadius.circular(17),
      child: InkWell(
        borderRadius: BorderRadius.circular(17),
        onTap: item.onTap,
        child: Padding(
          padding: const EdgeInsets.all(15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                width: 39,
                height: 39,
                decoration: BoxDecoration(
                  color: item.color.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  item.icon,
                  color: item.color,
                  size: 21,
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    item.subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: muted,
                      fontSize: 10,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRecentFilesSection() {
    return FutureBuilder<DashboardData>(
      future: _dashboardFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: CircularProgressIndicator(color: accent),
            ),
          );
        }

        if (!snapshot.hasData ||
            snapshot.data!.recentFiles.isEmpty) {
          return _buildEmptyRecentFiles();
        }

        final files = snapshot.data!.recentFiles;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Recent Files',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 19,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: _openFileBrowser,
                  child: const Text(
                    'View all',
                    style: TextStyle(color: accent),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ...files.map(_buildRecentFileTile),
          ],
        );
      },
    );
  }

  Widget _buildRecentFileTile(DashboardFile file) {
    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(14),
      ),
      child: ListTile(
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(11),
          ),
          child: const Icon(
            Icons.insert_drive_file_rounded,
            color: accent,
          ),
        ),
        title: Text(
          file.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
        ),
        subtitle: Text(
          DashboardService.formatBytes(file.size),
          style: const TextStyle(
            color: muted,
            fontSize: 11,
          ),
        ),
        trailing: const Icon(
          Icons.chevron_right,
          color: muted,
        ),
        onTap: _openFileBrowser,
      ),
    );
  }

  Widget _buildEmptyRecentFiles() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(25),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(17),
      ),
      child: const Column(
        children: [
          Icon(
            Icons.folder_off_rounded,
            color: muted,
            size: 38,
          ),
          SizedBox(height: 10),
          Text(
            'No recent files yet',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w600,
            ),
          ),
          SizedBox(height: 5),
          Text(
            'Import files to see them here.',
            style: TextStyle(
              color: muted,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickAccessItem {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final VoidCallback onTap;

  const _QuickAccessItem({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.onTap,
  });
}
