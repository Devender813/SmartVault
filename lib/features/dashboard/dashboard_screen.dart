import '../files/file_explorer_screen.dart';
import 'package:flutter/material.dart';
import '../files/file_import_screen.dart';

const Color backgroundColor = Color(0xFF101116);
const Color cardColor = Color(0xFF1B1C24);
const Color accentColor = Color(0xFF927CFF);
const Color secondaryTextColor = Color(0xFF9293A1);

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        backgroundColor: backgroundColor,
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.shield_rounded, color: accentColor),
            SizedBox(width: 10),
            Text(
              'SmartVault',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ],
        ),
        actions: [
          IconButton(
            onPressed: () {},
            icon: const Icon(Icons.search_rounded),
            tooltip: 'Search',
          ),
          IconButton(
            onPressed: () {},
            icon: const Icon(Icons.notifications_none_rounded),
            tooltip: 'Notifications',
          ),
          const SizedBox(width: 8),
        ],
      ),

      // Open the file import screen
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (context) => const FileImportScreen(),
            ),
          );
        },
        backgroundColor: accentColor,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Import Files'),
      ),

      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1200),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildHeader(),
                  const SizedBox(height: 24),
                  _buildStorageCard(),
                  const SizedBox(height: 28),
                  _buildSectionTitle('Quick Access'),
                  const SizedBox(height: 14),
                  _buildQuickAccess(),
                  const SizedBox(height: 28),
                  _buildSectionTitle('Recent Files'),
                  const SizedBox(height: 14),
                  _buildRecentFiles(),
                  const SizedBox(height: 90),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Welcome back 👋',
          style: TextStyle(
            color: Colors.white,
            fontSize: 26,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Your files, organized in one place.',
          style: TextStyle(color: secondaryTextColor, fontSize: 14),
        ),
      ],
    );
  }

  Widget _buildStorageCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.06),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.storage_rounded,
                color: accentColor,
                size: 22,
              ),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Storage Overview',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Icon(Icons.more_horiz_rounded, color: secondaryTextColor),
            ],
          ),
          const SizedBox(height: 22),
          const Text(
            '87 GB used',
            style: TextStyle(
              color: Colors.white,
              fontSize: 28,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            'of 128 GB available storage',
            style: TextStyle(color: secondaryTextColor, fontSize: 13),
          ),
          const SizedBox(height: 18),
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: const LinearProgressIndicator(
              value: 87 / 128,
              minHeight: 9,
              backgroundColor: Color(0xFF30313B),
              valueColor: AlwaysStoppedAnimation<Color>(accentColor),
            ),
          ),
          const SizedBox(height: 18),
          const Wrap(
            spacing: 22,
            runSpacing: 12,
            children: [
              _StorageLegend(
                color: accentColor,
                label: 'Used',
                amount: '87 GB',
              ),
              _StorageLegend(
                color: Color(0xFF454653),
                label: 'Free',
                amount: '41 GB',
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Text(
      title,
      style: const TextStyle(
        color: Colors.white,
        fontSize: 19,
        fontWeight: FontWeight.bold,
      ),
    );
  }

  Widget _buildQuickAccess() {
    final items = [
      _QuickItem('All Files', Icons.folder_rounded, accentColor),
      _QuickItem('Images', Icons.image_rounded, Colors.orangeAccent),
      _QuickItem('Videos', Icons.video_library_rounded, Colors.pinkAccent),
      _QuickItem('Documents', Icons.description_rounded, Colors.lightBlue),
      _QuickItem('Archives', Icons.archive_rounded, Colors.greenAccent),
      _QuickItem('Downloads', Icons.download_rounded, Colors.amber),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 800 ? 3 : 2;
        final itemWidth =
            (constraints.maxWidth - (14 * (columns - 1))) / columns;

        return Wrap(
          spacing: 14,
          runSpacing: 14,
          children: items.map((item) {
            return SizedBox(
              width: itemWidth,
              child: _QuickAccessCard(item: item),
            );
          }).toList(),
        );
      },
    );
  }

  Widget _buildRecentFiles() {
    final files = [
      _FileItem(
        'Project_Report.pdf',
        'PDF Document • 2.4 MB',
        Icons.picture_as_pdf_rounded,
        Colors.redAccent,
      ),
      _FileItem(
        'Vacation_Photo.jpg',
        'Image • 4.8 MB',
        Icons.image_rounded,
        Colors.orangeAccent,
      ),
      _FileItem(
        'Presentation.pptx',
        'PowerPoint • 8.1 MB',
        Icons.slideshow_rounded,
        Colors.deepOrangeAccent,
      ),
      _FileItem(
        'Backup_Archive.zip',
        'ZIP Archive • 1.2 GB',
        Icons.archive_rounded,
        Colors.greenAccent,
      ),
    ];

    return Container(
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        children: files.asMap().entries.map((entry) {
          final index = entry.key;
          final file = entry.value;

          return Column(
            children: [
              ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 5,
                ),
                leading: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: file.color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(file.icon, color: file.color),
                ),
                title: Text(
                  file.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                subtitle: Text(
                  file.details,
                  style: TextStyle(
                    color: secondaryTextColor,
                    fontSize: 12,
                  ),
                ),
                trailing: Icon(
                  Icons.more_vert_rounded,
                  color: secondaryTextColor,
                ),
              ),
              if (index != files.length - 1)
                Divider(
                  height: 1,
                  indent: 72,
                  color: Colors.white.withValues(alpha: 0.05),
                ),
            ],
          );
        }).toList(),
      ),
    );
  }
}

class _StorageLegend extends StatelessWidget {
  const _StorageLegend({
    required this.color,
    required this.label,
    required this.amount,
  });

  final Color color;
  final String label;
  final String amount;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 7),
        Text(
          '$label  $amount',
          style: TextStyle(
            color: secondaryTextColor,
            fontSize: 12,
          ),
        ),
      ],
    );
  }
}

class _QuickItem {
  const _QuickItem(this.title, this.icon, this.color);

  final String title;
  final IconData icon;
  final Color color;
}

class _QuickAccessCard extends StatelessWidget {
  const _QuickAccessCard({required this.item});

  final _QuickItem item;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(item.icon, color: item.color, size: 25),
          const SizedBox(height: 12),
          Text(
            item.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _FileItem {
  const _FileItem(
    this.name,
    this.details,
    this.icon,
    this.color,
  );

  final String name;
  final String details;
  final IconData icon;
  final Color color;
}
