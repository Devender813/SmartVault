
import 'package:flutter/material.dart';

import '../files/file_import_screen.dart';
import '../files/file_explorer_screen.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  void _openFileExplorer(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => const FileExplorerScreen(),
      ),
    );
  }

  void _openFileImport(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => const FileImportScreen(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF101116),
      appBar: AppBar(
        backgroundColor: const Color(0xFF101116),
        elevation: 0,
        title: const Row(
          children: [
            Icon(
              Icons.shield_rounded,
              color: Color(0xFF927CFF),
              size: 28,
            ),
            SizedBox(width: 10),
            Text(
              'SmartVault',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 21,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            onPressed: () {},
            icon: const Icon(
              Icons.notifications_none_rounded,
              color: Colors.white70,
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openFileImport(context),
        backgroundColor: const Color(0xFF927CFF),
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Import Files'),
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth >= 700;

            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 100),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: 1100,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Your digital space.',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 27,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Manage everything in one secure place.',
                        style: TextStyle(
                          color: Colors.white54,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 26),

                      // Storage overview
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(22),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(22),
                          gradient: const LinearGradient(
                            colors: [
                              Color(0xFF302750),
                              Color(0xFF1B1C24),
                            ],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Row(
                              children: [
                                Icon(
                                  Icons.cloud_outlined,
                                  color: Color(0xFFB7A8FF),
                                  size: 25,
                                ),
                                SizedBox(width: 10),
                                Text(
                                  'Storage Overview',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 17,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 24),
                            const Row(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  '87 GB',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 32,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                SizedBox(width: 8),
                                Padding(
                                  padding: EdgeInsets.only(bottom: 5),
                                  child: Text(
                                    'of 128 GB used',
                                    style: TextStyle(
                                      color: Colors.white60,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(20),
                              child: const LinearProgressIndicator(
                                value: 87 / 128,
                                minHeight: 9,
                                backgroundColor: Color(0xFF454052),
                                valueColor:
                                    AlwaysStoppedAnimation<Color>(
                                  Color(0xFFAA96FF),
                                ),
                              ),
                            ),
                            const SizedBox(height: 14),
                            const Row(
                              mainAxisAlignment:
                                  MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  '87 GB Used',
                                  style: TextStyle(
                                    color: Colors.white70,
                                    fontSize: 12,
                                  ),
                                ),
                                Text(
                                  '41 GB Free',
                                  style: TextStyle(
                                    color: Colors.white70,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 30),

                      // Quick Access
                      const Text(
                        'Quick Access',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 16),

                      LayoutBuilder(
                        builder: (context, tileConstraints) {
                          final columns = tileConstraints.maxWidth >= 850
                              ? 4
                              : tileConstraints.maxWidth >= 500
                                  ? 3
                                  : 2;

                          final spacing = 12.0;
                          final tileWidth =
                              (tileConstraints.maxWidth -
                                  (spacing * (columns - 1))) /
                                  columns;

                          return Wrap(
                            spacing: spacing,
                            runSpacing: spacing,
                            children: [
                              _QuickAccessTile(
                                width: tileWidth,
                                title: 'File Explorer',
                                subtitle: 'Browse files',
                                icon: Icons.folder_open_rounded,
                                onTap: () => _openFileExplorer(context),
                              ),
                              _QuickAccessTile(
                                width: tileWidth,
                                title: 'Import Files',
                                subtitle: 'Add your files',
                                icon: Icons.cloud_upload_outlined,
                                onTap: () => _openFileImport(context),
                              ),
                              _QuickAccessTile(
                                width: tileWidth,
                                title: 'Documents',
                                subtitle: 'Your documents',
                                icon: Icons.description_outlined,
                                onTap: () => _openFileExplorer(context),
                              ),
                              _QuickAccessTile(
                                width: tileWidth,
                                title: 'Archives',
                                subtitle: 'ZIP and more',
                                icon: Icons.archive_outlined,
                                onTap: () => _openFileExplorer(context),
                              ),
                              _QuickAccessTile(
                                width: tileWidth,
                                title: 'Duplicates',
                                subtitle: 'Find duplicates',
                                icon: Icons.copy_all_rounded,
                                onTap: () {},
                              ),
                              _QuickAccessTile(
                                width: tileWidth,
                                title: 'Storage',
                                subtitle: 'Storage analysis',
                                icon: Icons.pie_chart_outline_rounded,
                                onTap: () {},
                              ),
                            ],
                          );
                        },
                      ),

                      const SizedBox(height: 30),

                      // Recent files
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Recent Files',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          TextButton(
                            onPressed: () => _openFileExplorer(context),
                            child: const Text(
                              'View All',
                              style: TextStyle(
                                color: Color(0xFFAA96FF),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),

                      const _RecentFileTile(
                        name: 'Welcome to SmartVault',
                        type: 'Getting started',
                        icon: Icons.description_outlined,
                      ),
                      const SizedBox(height: 10),
                      const _RecentFileTile(
                        name: 'Your files will appear here',
                        type: 'Recent files',
                        icon: Icons.folder_outlined,
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _QuickAccessTile extends StatelessWidget {
  final double width;
  final String title;
  final String subtitle;
  final IconData icon;
  final VoidCallback onTap;

  const _QuickAccessTile({
    required this.width,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Material(
        color: const Color(0xFF1B1C24),
        borderRadius: BorderRadius.circular(17),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(17),
          child: Padding(
            padding: const EdgeInsets.all(15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  icon,
                  color: const Color(0xFFAA96FF),
                  size: 27,
                ),
                const SizedBox(height: 17),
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
                const SizedBox(height: 5),
                Text(
                  subtitle,
                  maxLines: 1,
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
      ),
    );
  }
}

class _RecentFileTile extends StatelessWidget {
  final String name;
  final String type;
  final IconData icon;

  const _RecentFileTile({
    required this.name,
    required this.type,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: const Color(0xFF1B1C24),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(
            icon,
            color: const Color(0xFF927CFF),
            size: 27,
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  type,
                  style: const TextStyle(
                    color: Colors.white54,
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
}
