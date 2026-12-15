import 'cleanup.dart';
import 'preview_cache.dart';
import 'similar.dart';

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../main.dart';
import '../../ui/vault_design.dart';
import '../../ui/vault_page.dart';
import '../files/android_storage_stats_service.dart';
import '../workspace/preview.dart';
import 'analysis.dart';
import 'candidates.dart';
import 'finder.dart';
import 'options.dart';
import 'review.dart';
import 'scan_job.dart';

class StorageTools extends StatefulWidget {
  final bool duplicates;
  final ValueChanged<VaultPage> onNavigate;
  const StorageTools({
    super.key,
    required this.duplicates,
    required this.onNavigate,
  });
  @override
  State<StorageTools> createState() => _StorageToolsState();
}

class _StorageToolsState extends State<StorageTools> {
  late Future<AndroidStorageStats> capacity =
      AndroidStorageStatsService.getStats();
  SharedPreferences? prefs;
  String? error;
  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then(
      (p) {
        if (mounted) setState(() => prefs = p);
      },
      onError: (Object e) {
        if (mounted) setState(() => error = e.toString());
      },
    );
  }

  void history() => widget.onNavigate(VaultPage.history);
  void open(Widget screen) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  void refresh() {
    if (!widget.duplicates)
      setState(() => capacity = AndroidStorageStatsService.getStats());
    else
      setState(() {});
  }

  Future<void> start({bool again = false}) async {
    final manager = OperationManagerScope.read(context);
    if (ScanJob.active(manager)) return;
    final plan = again
        ? ScanJob.options
        : await Navigator.push<ScanOptions>(
            context,
            MaterialPageRoute(builder: (_) => const ScanSetup()),
          );
    if (!mounted || plan == null) return;
    try {
      ScanJob.submit(manager, plan);
      refresh();
    } catch (e) {
      inform(context, e);
    }
  }

  Widget disk() => FutureBuilder<AndroidStorageStats>(
    future: capacity,
    builder: (context, s) {
      final disk = s.data;
      if (disk == null)
        return s.hasError
            ? const Text('Device capacity unavailable', style: Vault.caption)
            : const LinearProgressIndicator();
      return GlassPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(disk.volume ?? 'Internal storage', style: Vault.heading),
            Text(
              '${fmt(disk.usedBytes)} used of ${fmt(disk.totalBytes)} · ${fmt(disk.availableBytes)} available',
            ),
            const SizedBox(height: 12),
            VaultProgress(disk.usagePercentage / 100),
            const SizedBox(height: 8),
            const Text(
              'Reported by the system for this volume. Scans cover only the locations and categories you choose.',
              style: Vault.caption,
            ),
          ],
        ),
      );
    },
  );
  Widget tile(String name, String detail, IconData icon, VoidCallback tap) =>
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(icon, color: Vault.highlight),
        title: Text(name),
        subtitle: Text(detail),
        trailing: const Icon(Icons.chevron_right),
        onTap: tap,
      );
  void browse(Inventory d, String tool, {String? kind, String? folder}) => open(
    Candidates(d, tool, prefs!, history, category: kind, folder: folder),
  );
  void groups(Inventory d) => open(DuplicateList(d, prefs!, history));
  void cleanup(Inventory d) {
    final b = d.breakdown;
    open(
      Scaffold(
        appBar: AppBar(title: const Text('Smart Cleanup')),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            GlassPanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${fmt(d.stats.savings)} duplicate potential',
                    style: Vault.heading,
                  ),
                  tile(
                    matches,
                    '${d.groups.length} groups · ${reasons[matches]}',
                    Icons.file_copy_outlined,
                    () => groups(d),
                  ),
                  const Divider(),
                  Text(
                    '${b.candidates} other files · ${fmt(b.optional)}',
                    style: Vault.heading,
                  ),
                  const Text(
                    'Optional review only. Totals count each path once. Lists can overlap and include locked items.',
                    style: Vault.caption,
                  ),
                  for (final t in [large, old, downloads, installers, archives])
                    tile(
                      t,
                      '${b.counts[t] ?? 0} candidates · ${fmt(b.sizes[t] ?? 0)}\n${reasons[t]}',
                      Icons.folder_open,
                      () => browse(d, t),
                    ),
                  tile(
                    'Closed ZIP previews',
                    'Review previously locked preview files',
                    Icons.preview_outlined,
                    () async {
                      final items = await PreviewCache.available(prefs!);
                      if (!mounted) return;
                      if (items.isEmpty) {
                        inform(context, 'No eligible closed preview files.');
                        return;
                      }
                      await review(
                        context,
                        items.map(ReviewItem.preview).toList(),
                        prefs!,
                        history,
                      );
                    },
                  ),
                  tile(
                    'Clear image memory',
                    'Release cached thumbnails in this app. No disk files are removed.',
                    Icons.memory,
                    () async {
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (c) => AlertDialog(
                          title: const Text('Clear cached images from memory?'),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(c),
                              child: const Text('Cancel'),
                            ),
                            FilledButton(
                              onPressed: () => Navigator.pop(c, true),
                              child: const Text('Clear'),
                            ),
                          ],
                        ),
                      );
                      if (ok == true && mounted) {
                        PaintingBinding.instance.imageCache.clear();
                        inform(context, 'Image memory cache cleared.');
                      }
                    },
                  ),
                  tile(
                    emptyFolders,
                    '${d.empty.length} folders · ${reasons[emptyFolders]}',
                    Icons.folder_off_outlined,
                    () => browse(d, emptyFolders),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final manager = OperationManagerScope.of(context);
    final job = ScanJob.id == null ? null : manager.operationById(ScanJob.id!);
    final running = ScanJob.active(manager);
    final data = ScanJob.result;
    final stats = ScanJob.live;
    final b = data?.breakdown;
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.f5): refresh},
      child: Focus(
        autofocus: true,
        child: Scaffold(
          appBar: AppBar(
            title: Text(
              widget.duplicates ? 'Duplicate Finder' : 'Storage Analyzer',
            ),
            actions: [
              IconButton(
                tooltip: 'Refresh capacity',
                onPressed: refresh,
                icon: const Icon(Icons.refresh),
              ),
              IconButton(
                tooltip: 'Scan history',
                onPressed: prefs == null
                    ? null
                    : () => open(ScanHistory(prefs!)),
                icon: const Icon(Icons.history),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (!widget.duplicates) ...[disk(), const SizedBox(height: 14)],
              GlassPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      running
                          ? job!.statusLabel
                          : data != null
                          ? '${fmt(b!.total)} scanned'
                          : widget.duplicates
                          ? 'Find exact copies'
                          : 'Explore your storage',
                      style: Vault.heading,
                    ),
                    if (data == null && !running)
                      const Text(
                        'Choose folders to analyze. Only files of equal size need full SHA-256 verification. No files are removed during a scan.',
                      ),
                    if (error != null) Text(error!),
                    if (ScanJob.warning != null) Text(ScanJob.warning!),
                    if (job != null && !running && data == null)
                      Text(job.errorMessage ?? job.statusLabel),
                    if (stats != null) ...[
                      Text(
                        '${stats.files} files · ${stats.folders} folders · ${stats.skipped} excluded or unreadable · ${stats.elapsed.inSeconds}s active',
                      ),
                      Text(
                        '${stats.candidates} size groups · ${stats.groups} verified · ${fmt(stats.savings)} potential',
                        style: Vault.caption,
                      ),
                      if (running && job != null) ...[
                        Text(
                          '${stats.phase} · ${stats.path}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (job.progress.estimatedRemaining != null)
                          Text(
                            'Hashing · about ${job.progress.estimatedRemaining!.inSeconds}s remaining',
                            style: Vault.caption,
                          ),
                        if (stats.toHash > 0 && stats.phase == 'Verifying')
                          VaultProgress(
                            stats.hashed / stats.toHash,
                            duration: VaultMotion.selection,
                          )
                        else
                          const LinearProgressIndicator(),
                        Wrap(
                          children: [
                            if (job.canPause)
                              TextButton(
                                onPressed: () => manager.pause(job.request.id),
                                child: const Text('Pause'),
                              ),
                            if (job.canResume)
                              TextButton(
                                onPressed: () => manager.resume(job.request.id),
                                child: const Text('Resume'),
                              ),
                            if (job.canCancel)
                              TextButton(
                                onPressed: () => manager.cancel(job.request.id),
                                child: const Text('Cancel'),
                              ),
                          ],
                        ),
                      ],
                    ],
                    if (data != null)
                      Text(
                        '${stamp(data.date)} · ${data.options.mode} · Rescan after cleanup',
                        style: Vault.caption,
                      ),
                    if (!running)
                      Wrap(
                        spacing: 10,
                        children: [
                          FilledButton.icon(
                            onPressed: prefs == null ? null : () => start(),
                            icon: const Icon(Icons.manage_search),
                            label: const Text('New scan'),
                          ),
                          if (ScanJob.options != null)
                            OutlinedButton(
                              onPressed: () => start(again: true),
                              child: const Text('Rescan'),
                            ),
                        ],
                      ),
                  ],
                ),
              ),
              if (data != null && b != null && prefs != null) ...[
                const SizedBox(height: 14),
                GlassPanel(
                  child: Column(
                    children: [
                      tile(
                        'Duplicate Finder',
                        '${data.groups.length} verified groups · ${fmt(data.stats.savings)} potential',
                        Icons.file_copy_outlined,
                        () => groups(data),
                      ),
                      tile(
                        'Similar photos',
                        'Experimental visual comparison · Review only',
                        Icons.compare_outlined,
                        () => open(SimilarPhotos(data)),
                      ),
                      tile(
                        'Smart Cleanup',
                        '${b.candidates} optional files · Review suggestions',
                        Icons.cleaning_services_outlined,
                        () => cleanup(data),
                      ),
                      tile(
                        large,
                        'Over 100 MB or a custom size',
                        Icons.storage_rounded,
                        () => browse(data, large),
                      ),
                      tile(
                        old,
                        'Filter by modification date',
                        Icons.calendar_today_outlined,
                        () => browse(data, old),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                GlassPanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Scanned files', style: Vault.heading),
                      if (b.total > 0)
                        Center(
                          child: SizedBox.square(
                            dimension: 156,
                            child: TweenAnimationBuilder<double>(
                              duration: VaultMotion.of(
                                context,
                                VaultMotion.storage,
                              ),
                              tween: Tween(begin: 0, end: 1),
                              builder: (_, v, child) => CustomPaint(
                                painter: _Ring(b, v),
                                child: child,
                              ),
                              child: Center(child: Text(fmt(b.total))),
                            ),
                          ),
                        ),
                      for (int i = 0; i < categories.length; i++)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          onTap: () =>
                              browse(data, 'Category', kind: categories[i]),
                          title: Text(categories[i]),
                          subtitle: VaultProgress(
                            b.total == 0
                                ? 0
                                : (b.totals[categories[i]] ?? 0) / b.total,
                            color: _colors[i],
                          ),
                          trailing: Text(fmt(b.totals[categories[i]] ?? 0)),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                GlassPanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Scan locations', style: Vault.heading),
                      for (final p in data.options.roots)
                        tile(
                          p,
                          data.folders.containsKey(p)
                              ? fmt(data.folders[p]!)
                              : 'Unavailable',
                          Icons.drive_folder_upload_outlined,
                          () => browse(data, 'Folder', folder: p),
                        ),
                      const Divider(),
                      if (b.branches.isNotEmpty) ...[
                        const Text(
                          'Top subfolders by size',
                          style: Vault.heading,
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          height: 164,
                          child: folderMap(
                            b.branches,
                            (path) => browse(data, 'Folder', folder: path),
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                      const Text('Largest folders', style: Vault.heading),
                      const Text(
                        'Parent folders include their descendants.',
                        style: Vault.caption,
                      ),
                      for (final e in b.largestFolders)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(e.key),
                          trailing: Text(fmt(e.value)),
                          subtitle: VaultProgress(e.value / b.total),
                          onTap: () => browse(data, 'Folder', folder: e.key),
                        ),
                      const Divider(),
                      const Text('Largest files', style: Vault.heading),
                      for (final f in b.top)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: thumbnail(f),
                          title: Text(f.entry.name),
                          subtitle: Text(
                            f.path,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: Text(fmt(f.size)),
                          onTap: () => preview(context, f.entry),
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

const _colors = [
  Vault.accent,
  Color(0xffaf93ff),
  Color(0xff44c299),
  Color(0xff69c9ed),
  Vault.warning,
  Color(0xffea8095),
  Vault.muted,
];

class _Ring extends CustomPainter {
  final Breakdown data;
  final double fraction;
  _Ring(this.data, this.fraction);
  @override
  void paint(Canvas canvas, Size size) {
    double start = -math.pi / 2;
    for (int i = 0; i < categories.length; i++) {
      final span =
          2 *
          math.pi *
          (data.totals[categories[i]] ?? 0) /
          data.total *
          fraction;
      canvas.drawArc(
        (Offset.zero & size).deflate(13),
        start,
        span,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 18
          ..color = _colors[i],
      );
      start += span;
    }
  }

  @override
  bool shouldRepaint(_Ring oldDelegate) =>
      oldDelegate.data != data || oldDelegate.fraction != fraction;
}

Widget folderMap(
  List<MapEntry<String, int>> nodes,
  ValueChanged<String> open, {
  int offset = 0,
}) {
  if (nodes.length == 1) {
    final node = nodes.first;
    return Tooltip(
      message: '${node.key} · ${fmt(node.value)}',
      child: Material(
        color: _colors[offset % _colors.length].withValues(alpha: .3),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: const BorderSide(color: Vault.background),
        ),
        child: InkWell(
          onTap: () => open(node.key),
          child: Center(
            child: Text(
              PathRules.basename(node.key),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ),
    );
  }
  final total = nodes.fold<int>(0, (s, n) => s + n.value);
  int mid = 0, sum = 0;
  while (mid < nodes.length - 1 && sum * 2 < total) {
    sum += nodes[mid++].value;
  }
  final flex = (sum * 10000 / total).round().clamp(1, 9999).toInt();
  return LayoutBuilder(
    builder: (_, box) => Flex(
      direction: box.maxWidth >= box.maxHeight
          ? Axis.horizontal
          : Axis.vertical,
      children: [
        Expanded(
          flex: flex,
          child: folderMap(nodes.sublist(0, mid), open, offset: offset),
        ),
        Expanded(
          flex: 10000 - flex,
          child: folderMap(nodes.sublist(mid), open, offset: offset + mid),
        ),
      ],
    ),
  );
}
