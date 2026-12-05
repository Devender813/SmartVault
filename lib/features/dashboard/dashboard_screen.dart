
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';

import 'dashboard_service.dart';
import '../files/file_import_screen.dart';
import '../files/platform_file_browser_screen.dart';
import '../files/android_shared_storage_screen.dart';
import '../files/android_shared_storage_service.dart';
import '../files/android_storage_overview_card.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late Future<DashboardData> dashboardFuture;

  @override
  void initState() {
    super.initState();
    _loadDashboard();
  }

  void _loadDashboard() {
    dashboardFuture = DashboardService.loadDashboardData();
  }

  Future<void> _refreshDashboard() async {
    setState(_loadDashboard);
    await dashboardFuture;
  }

  void _openFile(String path) async {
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
        SnackBar(content: Text('Unable to open file: $error')),
      );
    }
  }

  void _showComingSoon(String feature) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$feature is coming soon!')),
    );
  }

  void _openFileBrowser({bool documentsMode = false}) {
    Navigator.push(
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
    ).then((_) => _refreshDashboard());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF101116),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: const Color(0xFF927CFF),
        foregroundColor: Colors.white,
        onPressed: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => const FileImportScreen(),
            ),
          ).then((_) => _refreshDashboard());
        },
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
                padding: const EdgeInsets.fromLTRB(20, 24, 20, 110),
                sliver: SliverList(
                  delegate: SliverChildListDelegate([
                    _buildHeader(),
                    const SizedBox(height: 28),
                    _buildSectionTitle('Storage Overview'),
                    const SizedBox(height: 14),

                    if (Platform.isAndroid)
                      const AndroidStorageOverviewCard()
                    else
                      _buildStorageCard(),

                    const SizedBox(height: 30),
                    _buildSectionTitle('Quick Access'),
                    const SizedBox(height: 14),
                    _buildQuickAccess(),
                    const SizedBox(height: 30),
                    _buildSectionTitle('Recent Files'),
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
            color: const Color(0xFF927CFF).withValues(alpha: 0.15),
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

  Widget _buildStorageCard() {
    return FutureBuilder<DashboardData>(
      future: dashboardFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return _storageContainer(
            const Center(
              child: CircularProgressIndicator(
                color: Color(0xFF927CFF),
              ),
            ),
          );
        }

        if (snapshot.hasError) {
          return _storageContainer(
            const Text(
              'Unable to load storage information.',
              style: TextStyle(color: Colors.white70),
            ),
          );
        }

        final data = snapshot.data!;

        return _storageContainer(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(
                    Icons.folder_copy_rounded,
                    color: Color(0xFF927CFF),
                    size: 23,
                  ),
                  SizedBox(width: 9),
                  Text(
                    'SmartVault files',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Text(
                DashboardService.formatBytes(data.usedBytes),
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
                child: const LinearProgressIndicator(
                  value: 1,
                  minHeight: 6,
                  backgroundColor: Color(0xFF30313B),
                  valueColor: AlwaysStoppedAnimation(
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
          color: Colors.white.withValues(alpha: 0.05),
        ),
      ),
      child: child,
    );
  }

  Widget _buildQuickAccess() {
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 12,
      crossAxisSpacing: 12,
      childAspectRatio: 1.55,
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
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const FileImportScreen(),
              ),
            ).then((_) => _refreshDashboard());
          },
        ),
        _QuickAccessTile(
          icon: Icons.description_rounded,
          title: 'Documents',
          subtitle: 'Open your Documents folder',
          onTap: () => _openFileBrowser(documentsMode: true),
        ),
        _QuickAccessTile(
          icon: Icons.copy_all_rounded,
          title: 'Duplicates',
          subtitle: 'Find duplicate files',
          onTap: () => _showComingSoon('Duplicate Manager'),
        ),
      ],
    );
  }

  Widget _buildRecentFiles() {
    return FutureBuilder<DashboardData>(
      future: dashboardFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Padding(
            padding: EdgeInsets.all(24),
            child: Center(
              child: CircularProgressIndicator(
                color: Color(0xFF927CFF),
              ),
            ),
          );
        }

        if (snapshot.hasError) {
          return _emptyRecentFiles(
            'Could not load recent files.',
          );
        }

        final recentFiles = snapshot.data!.recentFiles;

        if (recentFiles.isEmpty) {
          return _emptyRecentFiles(
            'Your recent files will appear here.',
          );
        }

        return Column(
          children: recentFiles.map((file) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: _RecentFileTile(
                name: file.name,
                size: DashboardService.formatBytes(file.size),
                onTap: () => _openFile(file.path),
              ),
            );
          }).toList(),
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
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                subtitle,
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
