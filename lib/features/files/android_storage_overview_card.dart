import 'package:flutter/material.dart';

import '../../ui/vault_design.dart';

import 'android_storage_stats_service.dart';
import 'android_storage_overview_screen.dart';

class AndroidStorageOverviewCard extends StatefulWidget {
  const AndroidStorageOverviewCard({super.key});

  @override
  State<AndroidStorageOverviewCard> createState() =>
      _AndroidStorageOverviewCardState();
}

class _AndroidStorageOverviewCardState
    extends State<AndroidStorageOverviewCard> {
  AndroidStorageStats? _stats;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadStats();
  }

  Future<void> _loadStats() async {
    try {
      final stats = await AndroidStorageStatsService.getStats();

      if (!mounted) return;

      setState(() {
        _stats = stats;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _loading = false;
      });
    }
  }

  void _openOverview() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const AndroidStorageOverviewScreen(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final stats = _stats;

    return Material(
      color: Vault.surface,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: _openOverview,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white10),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.storage_outlined,
                    color: Vault.highlight,
                    size: 23,
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Internal storage',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const Icon(
                    Icons.arrow_forward_ios,
                    size: 15,
                    color: Vault.muted,
                  ),
                ],
              ),
              const SizedBox(height: 20),
              if (_loading)
                const LinearProgressIndicator()
              else if (stats == null)
                const Text(
                  'Storage information unavailable',
                  style: TextStyle(color: Vault.muted),
                )
              else ...[
                Text(
                  '${stats.usagePercentage.toStringAsFixed(1)}% used',
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '${stats.formattedAvailable} available of '
                  '${stats.formattedTotal}',
                  style: const TextStyle(
                    color: Vault.muted,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 15),
                ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: LinearProgressIndicator(
                    value: stats.usagePercentage / 100,
                    minHeight: 9,
                    backgroundColor: Colors.white12,
                    valueColor: const AlwaysStoppedAnimation(
                      Vault.highlight,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              const Text(
                'View storage details',
                style: TextStyle(
                  color: Vault.highlight,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
