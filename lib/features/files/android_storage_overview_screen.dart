
import 'package:flutter/material.dart';

import 'android_storage_stats_service.dart';
import 'android_storage_category_service.dart';

class AndroidStorageOverviewScreen extends StatefulWidget {
  const AndroidStorageOverviewScreen({super.key});

  @override
  State<AndroidStorageOverviewScreen> createState() =>
      _AndroidStorageOverviewScreenState();
}

class _AndroidStorageOverviewScreenState
    extends State<AndroidStorageOverviewScreen> {
  AndroidStorageStats? _storageStats;
  List<AndroidStorageCategoryStats> _categories = [];

  bool _loading = true;
  bool _scanning = false;
  String? _error;
  int _scannedFiles = 0;

  @override
  void initState() {
    super.initState();
    _loadStorage();
  }

  Future<void> _loadStorage() async {
    if (!mounted) return;

    setState(() {
      _loading = true;
      _scanning = false;
      _error = null;
      _scannedFiles = 0;
    });

    try {
      final stats = await AndroidStorageStatsService.getStats();

      if (!mounted) return;

      setState(() {
        _storageStats = stats;
        _loading = false;
        _scanning = true;
      });

      final categories =
          await AndroidStorageCategoryService.scanStorage(
        onProgress: (count) {
          if (!mounted) return;

          setState(() {
            _scannedFiles = count;
          });
        },
      );

      if (!mounted) return;

      setState(() {
        _categories = categories;
        _scanning = false;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _loading = false;
        _scanning = false;
        _error = error.toString();
      });
    }
  }

  String _categoryName(AndroidStorageCategory category) {
    switch (category) {
      case AndroidStorageCategory.images:
        return 'Images';
      case AndroidStorageCategory.videos:
        return 'Videos';
      case AndroidStorageCategory.audio:
        return 'Audio';
      case AndroidStorageCategory.documents:
        return 'Documents';
      case AndroidStorageCategory.archives:
        return 'Archives';
      case AndroidStorageCategory.other:
        return 'Other files';
    }
  }

  IconData _categoryIcon(AndroidStorageCategory category) {
    switch (category) {
      case AndroidStorageCategory.images:
        return Icons.image_outlined;
      case AndroidStorageCategory.videos:
        return Icons.video_library_outlined;
      case AndroidStorageCategory.audio:
        return Icons.audio_file_outlined;
      case AndroidStorageCategory.documents:
        return Icons.description_outlined;
      case AndroidStorageCategory.archives:
        return Icons.archive_outlined;
      case AndroidStorageCategory.other:
        return Icons.insert_drive_file_outlined;
    }
  }

  Color _categoryColor(AndroidStorageCategory category) {
    switch (category) {
      case AndroidStorageCategory.images:
        return const Color(0xFF64B5F6);
      case AndroidStorageCategory.videos:
        return const Color(0xFFE57373);
      case AndroidStorageCategory.audio:
        return const Color(0xFFBA8CFF);
      case AndroidStorageCategory.documents:
        return const Color(0xFF81C784);
      case AndroidStorageCategory.archives:
        return const Color(0xFFFFB74D);
      case AndroidStorageCategory.other:
        return const Color(0xFF90A4AE);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Storage Overview'),
        actions: [
          IconButton(
            tooltip: 'Refresh storage',
            onPressed: _loading ? null : _loadStorage,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? _buildError()
              : _buildContent(),
    );
  }

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.storage_outlined,
              size: 52,
              color: Colors.white54,
            ),
            const SizedBox(height: 16),
            const Text(
              'Unable to load storage information',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white60),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _loadStorage,
              icon: const Icon(Icons.refresh),
              label: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContent() {
    final stats = _storageStats!;

    return RefreshIndicator(
      onRefresh: _loadStorage,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          _buildMainStorageCard(stats),
          const SizedBox(height: 28),
          const Text(
            'Storage categories',
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Breakdown of files SmartVault can access.',
            style: TextStyle(color: Colors.white60),
          ),
          const SizedBox(height: 16),
          if (_scanning) _buildScanningIndicator(),
          if (!_scanning && _categories.isEmpty)
            const Text(
              'No accessible files were found.',
              style: TextStyle(color: Colors.white60),
            ),
          ..._categories.map(_buildCategoryTile),
          const SizedBox(height: 20),
          const Text(
            'Storage figures come from Android. Category totals are '
            'calculated from accessible files and may not equal total '
            'device storage usage.',
            style: TextStyle(
              color: Colors.white38,
              fontSize: 12,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMainStorageCard(AndroidStorageStats stats) {
    final percentage = stats.usagePercentage / 100;

    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(
          colors: [
            Color(0xFF29243F),
            Color(0xFF191923),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.phone_android,
                color: Color(0xFFB6A5FF),
              ),
              SizedBox(width: 10),
              Text(
                'Internal storage',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Text(
            '${stats.usagePercentage.toStringAsFixed(1)}%',
            style: const TextStyle(
              fontSize: 38,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${stats.formattedUsed} used of ${stats.formattedTotal}',
            style: const TextStyle(color: Colors.white60),
          ),
          const SizedBox(height: 20),
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: LinearProgressIndicator(
              value: percentage,
              minHeight: 10,
              backgroundColor: Colors.white12,
              valueColor: const AlwaysStoppedAnimation(
                Color(0xFFAA91FF),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _storageValue(
                'Used',
                stats.formattedUsed,
                Colors.deepPurpleAccent,
              ),
              _storageValue(
                'Available',
                stats.formattedAvailable,
                Colors.lightGreenAccent,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _storageValue(String label, String value, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 7),
            Text(
              label,
              style: const TextStyle(color: Colors.white60),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          value,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Widget _buildScanningIndicator() {
    return Container(
      padding: const EdgeInsets.all(14),
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.05),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          const SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Scanning files... $_scannedFiles files found',
              style: const TextStyle(color: Colors.white70),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryTile(AndroidStorageCategoryStats item) {
    final color = _categoryColor(item.category);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: const Color(0xFF1B1C24),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white10),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: color.withOpacity(0.13),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(
              _categoryIcon(item.category),
              color: color,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _categoryName(item.category),
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${item.fileCount} files',
                  style: const TextStyle(
                    color: Colors.white54,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          Text(
            item.formattedSize,
            style: const TextStyle(
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
