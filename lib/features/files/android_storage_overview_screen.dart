import 'package:flutter/material.dart';

import '../../ui/vault_design.dart';

import '../../ui/file_glyph.dart';
import 'android_storage_stats_service.dart';
import 'android_storage_category_service.dart';

class AndroidStorageOverviewScreen extends StatefulWidget {
  const AndroidStorageOverviewScreen({super.key, this.category});
  final AndroidStorageCategory? category;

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
    if (!mounted || _scanning) return;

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

      final categories = await AndroidStorageCategoryService.scanStorage(
        isCancelled: () => !mounted,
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Storage Overview'),
        actions: [
          IconButton(
            tooltip: 'Refresh storage',
            onPressed: _loading || _scanning ? null : _loadStorage,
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
              color: Vault.muted,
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
              style: const TextStyle(color: Vault.muted),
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
          Text(
            widget.category == null
                ? 'Storage categories'
                : widget.category!.label,
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Breakdown of files SmartVault can access.',
            style: TextStyle(color: Vault.muted),
          ),
          const SizedBox(height: 16),
          if (_scanning) _buildScanningIndicator(),
          if (!_scanning && _categories.isEmpty)
            const Text(
              'No accessible files were found.',
              style: TextStyle(color: Vault.muted),
            ),
          ..._categories
              .where((item) =>
                  widget.category == null || item.category == widget.category)
              .map(_buildCategoryTile),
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
            Vault.selected,
            Vault.surface,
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
                color: Vault.highlight,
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
            style: const TextStyle(color: Vault.muted),
          ),
          const SizedBox(height: 20),
          VaultProgress(percentage),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _storageValue(
                'Used',
                stats.formattedUsed,
                Vault.accent,
              ),
              _storageValue(
                'Available',
                stats.formattedAvailable,
                Vault.success,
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
              style: const TextStyle(color: Vault.muted),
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
        color: Colors.white.withValues(alpha: 0.05),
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
    final color = item.category.color;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        gradient: Vault.panelGradient,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white10),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.13),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(
              item.category.icon,
              color: color,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.category.label,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${item.fileCount} files',
                  style: const TextStyle(
                    color: Vault.muted,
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
