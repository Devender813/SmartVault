import 'dart:io';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../main.dart';
import '../../ui/vault_design.dart';
import '../../ui/file_glyph.dart';
import '../dashboard/dashboard_service.dart';
import '../operations/operation_models.dart';
import '../workspace/preview.dart';
import '../workspace/workspace.dart';
import 'finder.dart';
import 'cleanup.dart';
import '../files/android_storage_stats_service.dart';

String fmt(int n) => DashboardService.formatBytes(n);
String stamp(DateTime date) => date.toLocal().toString().split('.').first;
void inform(BuildContext context, Object message) {
  if (context.mounted)
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message.toString())));
}

Widget thumbnail(ScanFile file) {
  final glyph = FileGlyph(file.entry.name);
  return imageTypes.contains(file.entry.extension) && file.size < 8000000
      ? ClipRRect(
          borderRadius: BorderRadius.circular(9),
          child: Image.file(File(file.path),
              width: 40,
              height: 40,
              cacheWidth: 96,
              cacheHeight: 96,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => glyph))
      : glyph;
}

class DuplicateList extends StatefulWidget {
  final Inventory data;
  final SharedPreferences prefs;
  final VoidCallback history;
  const DuplicateList(this.data, this.prefs, this.history, {super.key});
  @override
  State<DuplicateList> createState() => _DuplicateListState();
}

class _DuplicateListState extends State<DuplicateList> {
  final picks = <String, ScanFile>{};
  final retained = <String, ScanFile>{};
  late final sorted = [...widget.data.groups]
    ..sort((a, b) => b.savings.compareTo(a.savings));
  late final favorites = favoritePaths(widget.prefs);
  String order = 'Savings', rule = 'Shortest path';
  String? preferred;
  ScanFile keeper(MatchGroup group) => retained.putIfAbsent(
      group.hash, () => group.keep(rule, favorites, preferred: preferred));
  void recommend() => setState(() {
        picks.clear();
        for (final g in sorted) {
          final keep = keeper(g);
          for (final f in g.files) {
            if (f != keep && !covered(f.path, favorites)) picks[f.path] = f;
          }
        }
      });
  @override
  Widget build(BuildContext context) {
    final counts = <String, int>{};
    for (final g in sorted) {
      for (final f in g.files) {
        counts.update(f.category, (v) => v + 1, ifAbsent: () => 1);
      }
    }
    return Scaffold(
        appBar: AppBar(title: const Text('Duplicate Finder')),
        body: ListView.builder(
            padding: const EdgeInsets.all(14),
            itemCount: sorted.length + 1,
            itemBuilder: (context, i) {
              if (i == 0)
                return GlassPanel(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Text('${fmt(widget.data.stats.savings)} potential',
                          style: Vault.heading),
                      Text(
                          '${sorted.length} exact groups · ${counts.values.fold<int>(0, (a, b) => a + b)} matching files'),
                      Text(
                          counts.entries
                              .map((e) => '${e.key} ${e.value}')
                              .join('  ·  '),
                          style: Vault.caption),
                      const Text(
                          'SHA-256 matches. Favorites are protected. Dates do not establish which file is the original.',
                          style: Vault.caption),
                      Wrap(
                          spacing: 14,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            DropdownButton<String>(
                                value: order,
                                items: [
                                  for (final v in [
                                    'Savings',
                                    'File size',
                                    'Copies',
                                    'Modified',
                                    'Category'
                                  ])
                                    DropdownMenuItem(
                                        value: v, child: Text('Sort · $v'))
                                ],
                                onChanged: (v) => setState(() {
                                      order = v!;
                                      sorted.sort((a, b) => switch (order) {
                                            'Copies' => b.files.length
                                                .compareTo(a.files.length),
                                            'File size' => b.files.first.size
                                                .compareTo(a.files.first.size),
                                            'Modified' => b
                                                .files.first.entry.modified
                                                .compareTo(a.files.first.entry
                                                    .modified),
                                            'Category' => a.files.first.category
                                                .compareTo(
                                                    b.files.first.category),
                                            _ => b.savings.compareTo(a.savings)
                                          });
                                    })),
                            DropdownButton<String>(
                                value: rule,
                                items: [
                                  for (final v in [
                                    'Oldest',
                                    'Newest',
                                    'Shortest path',
                                    'Preferred folder'
                                  ])
                                    DropdownMenuItem(
                                        value: v, child: Text('Keep · $v'))
                                ],
                                onChanged: (v) async {
                                  final folder = v == 'Preferred folder'
                                      ? await destination(context,
                                          widget.data.options.roots.first)
                                      : null;
                                  if (!mounted ||
                                      v == 'Preferred folder' && folder == null)
                                    return;
                                  setState(() {
                                    rule = v!;
                                    preferred = folder;
                                    retained.clear();
                                    picks.clear();
                                  });
                                }),
                            OutlinedButton(
                                onPressed: recommend,
                                child: const Text('Select redundant copies')),
                            TextButton(
                                onPressed: () => setState(picks.clear),
                                child: const Text('Clear'))
                          ]),
                      if (preferred != null)
                        Text(preferred!, style: Vault.caption)
                    ]));
              final g = sorted[i - 1], keep = keeper(g);
              return Padding(
                  key: ValueKey(g.hash),
                  padding: const EdgeInsets.only(top: 10),
                  child: GlassPanel(
                      padding: EdgeInsets.zero,
                      child: ExpansionTile(
                          expansionAnimationStyle:
                              VaultMotion.style(context, VaultMotion.menu),
                          leading: thumbnail(keep),
                          title: Text(keep.entry.name,
                              maxLines: 1, overflow: TextOverflow.ellipsis),
                          subtitle: Text(
                              '${g.files.length} copies · ${fmt(g.savings)} potential'),
                          children: [
                            SizedBox(
                                height: (g.files.length * 148.0)
                                    .clamp(150, 440)
                                    .toDouble(),
                                child: ListView.builder(
                                    itemCount: g.files.length,
                                    itemBuilder: (context, j) {
                                      final f = g.files[j];
                                      final locked = covered(f.path, favorites);
                                      return ListTile(
                                          leading: Checkbox(
                                              value: picks.containsKey(f.path),
                                              onChanged: locked || f == keep
                                                  ? null
                                                  : (v) => setState(() {
                                                        if (v == true) {
                                                          picks[f.path] = f;
                                                        } else {
                                                          picks.remove(f.path);
                                                        }
                                                      })),
                                          title: Text(f.entry.name),
                                          subtitle: Text(
                                              '${f.path}\n${fmt(f.size)} · ${stamp(f.entry.modified)}${locked ? ' · Favorite' : ''}'),
                                          onTap: () =>
                                              preview(context, f.entry),
                                          trailing: TextButton(
                                              onPressed: f == keep
                                                  ? null
                                                  : () => setState(() {
                                                        retained[g.hash] = f;
                                                        picks.remove(f.path);
                                                      }),
                                              child: Text(f == keep
                                                  ? 'Kept'
                                                  : 'Keep')));
                                    }))
                          ])));
            }),
        bottomNavigationBar: SafeArea(
            child: Padding(
                padding: const EdgeInsets.all(12),
                child: FilledButton(
                    onPressed: picks.isEmpty
                        ? null
                        : () async {
                            final items = [
                              for (final f in picks.values)
                                await ReviewItem.prepare(f,
                                    keeper: retained[f.digest]!)
                            ];
                            if (context.mounted)
                              await review(
                                  context, items, widget.prefs, widget.history);
                          },
                    child: Text(
                        'Review ${picks.length} · ${fmt(picks.values.fold<int>(0, (n, f) => n + f.size))}')))));
  }
}

Future<void> review(BuildContext context, List<ReviewItem> items,
    SharedPreferences prefs, VoidCallback history) async {
  if (items.isEmpty) return;
  final canTrash = items.every((e) => !e.folder && !e.cache);
  bool trash = canTrash;
  final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => StatefulBuilder(
          builder: (c, update) => AlertDialog(
                  title: Text('Review ${items.length} items'),
                  content: SizedBox(
                      width: 510,
                      height: 410,
                      child: Column(children: [
                        Text(
                            '${fmt(items.fold<int>(0, (n, f) => n + f.size))} selected'),
                        Expanded(
                            child: ListView.builder(
                                itemCount: items.length,
                                itemBuilder: (_, i) {
                                  final item = items[i];
                                  return ListTile(
                                      contentPadding: EdgeInsets.zero,
                                      title: Text(item.path),
                                      subtitle: Text(
                                          '${fmt(item.size)}${item.keeper == null ? '' : '\nKeep ${item.keeper!.path}'}'));
                                })),
                        if (canTrash)
                          SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: const Text('SmartVault Trash'),
                              value: trash,
                              onChanged: (v) => update(() => trash = v)),
                        Text(
                            trash
                                ? 'Trash uses space beside the originals. Keep the parent folder intact.'
                                : 'Permanent deletion cannot be undone.',
                            style: TextStyle(
                                color: trash ? Vault.muted : Vault.danger))
                      ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(c),
                        child: const Text('Cancel')),
                    FilledButton(
                        onPressed: () => Navigator.pop(c, true),
                        child: Text(
                            trash ? 'Move to Trash' : 'Delete permanently'))
                  ])));
  if (confirmed != true || !context.mounted) return;
  final manager = OperationManagerScope.read(context);
  final batch = CleanupBatch(trash);
  final submitted = batch.enqueue(manager, items, prefs);
  await Navigator.push(
      context,
      MaterialPageRoute(
          builder: (_) => BatchStatus(batch, history, submitted)));
}

class BatchStatus extends StatefulWidget {
  final CleanupBatch batch;
  final VoidCallback history;
  final Future<void> pending;
  const BatchStatus(this.batch, this.history, this.pending, {super.key});
  @override
  State<BatchStatus> createState() => _BatchStatusState();
}

class _BatchStatusState extends State<BatchStatus> {
  Future<AndroidStorageStats>? remaining;
  @override
  Widget build(BuildContext context) {
    final manager = OperationManagerScope.of(context), batch = widget.batch;
    return Scaffold(
        appBar: AppBar(title: const Text('Cleanup results')),
        body: FutureBuilder<void>(
            future: widget.pending,
            builder: (_, state) {
              if (state.hasError) return Center(child: Text('${state.error}'));
              if (state.connectionState != ConnectionState.done)
                return Center(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const CircularProgressIndicator(),
                  TextButton(
                      onPressed: () => batch.cancel(manager),
                      child: const Text('Cancel remaining'))
                ]));
              final jobs = batch.jobs.keys
                  .map(manager.operationById)
                  .whereType<OperationSnapshot>()
                  .toList();
              final done = jobs.every((j) => j.isTerminal);
              final passed = jobs
                  .where((j) => j.status == OperationStatus.completed)
                  .length;
              final skipped = batch.unsent +
                  jobs
                      .where((j) =>
                          j.status == OperationStatus.cancelled ||
                          j.result?.hasSkippedItems == true)
                      .length;
              final failed = jobs.where((j) => j.isTerminal).length -
                  passed -
                  skipped +
                  batch.errors.length +
                  batch.unsent;
              return ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: jobs.length + 1,
                  itemBuilder: (context, i) {
                    if (i == 0)
                      return GlassPanel(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                            AnimatedSwitcher(
                                duration: VaultMotion.of(
                                    context, VaultMotion.complete),
                                child: Text(
                                    done ? 'Review complete' : 'Processing…',
                                    key: ValueKey(done),
                                    style: Vault.heading)),
                            if (!done) const LinearProgressIndicator(),
                            if (done)
                              FutureBuilder<AndroidStorageStats>(
                                  future: remaining ??=
                                      AndroidStorageStatsService.getStats(),
                                  builder: (_, s) {
                                    final volume = s.data;
                                    return Text(volume == null
                                        ? 'Capacity unavailable'
                                        : '${volume.volume ?? "Internal storage"} · ${fmt(volume.usedBytes)} used · ${fmt(volume.availableBytes)} available');
                                  }),
                            Text(
                                '$passed successful · $skipped skipped or cancelled · $failed failed or need attention'),
                            if (batch.trash)
                              Text(
                                  '${fmt(batch.moved(manager))} moved to Trash'),
                            const Text(
                                'Physical space reclaimed is unmeasured. Refresh Storage Analyzer to see current capacity.',
                                style: Vault.caption),
                            if (jobs.length != batch.jobs.length)
                              const Text('Some history is unavailable.'),
                            for (final error in batch.errors) Text(error),
                            if (!done)
                              TextButton(
                                  onPressed: () {
                                    for (final j in jobs) {
                                      if (j.canCancel)
                                        manager.cancel(j.request.id);
                                    }
                                  },
                                  child: const Text('Cancel remaining')),
                            TextButton(
                                onPressed: widget.history,
                                child: const Text('Operation history'))
                          ]));
                    final job = jobs[i - 1];
                    return ListTile(
                        title: Text(job.request.items.single.source),
                        subtitle: Text([
                          job.statusLabel,
                          if (job.errorMessage != null) job.errorMessage!,
                          for (final f
                              in job.result?.failures ?? <OperationFailure>[])
                            f.message
                        ].join('\n')));
                  });
            }));
  }
}
