import 'dart:io';
import 'dart:isolate';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../ui/vault_design.dart';
import '../workspace/workspace.dart';
import '../workspace/preview.dart';
import 'finder.dart';
import 'review.dart';
import 'analysis.dart';
import 'cleanup.dart';

class Candidates extends StatefulWidget {
  final Inventory data;
  final String tool;
  final SharedPreferences prefs;
  final VoidCallback history;
  final String? category, folder;
  const Candidates(this.data, this.tool, this.prefs, this.history,
      {super.key, this.category, this.folder});
  @override
  State<Candidates> createState() => _CandidatesState();
}

class _CandidatesState extends State<Candidates> {
  late final favorites = favoritePaths(widget.prefs);
  final selected = <String, ScanFile?>{}, excluded = <String>{};
  late String category = widget.category ?? 'All';
  int days = 90, threshold = 100000000, revision = 0;
  bool smallest = false, loading = true, busy = false;
  bool get empty => widget.tool == emptyFolders;
  List<ScanFile> files = [];
  List<String> dirs = [];
  @override
  void initState() {
    super.initState();
    refresh();
  }

  static Future<List<ScanFile>> filter(
          List<ScanFile> input,
          String tool,
          String category,
          String? folder,
          int days,
          int amount,
          bool ascending,
          DateTime date,
          Set<String> excluded) =>
      Isolate.run(() {
        final result = input
            .where((f) =>
                !excluded.contains(f.path) &&
                (folder == null || within(f.path, folder)) &&
                (category == 'All' || category == f.category) &&
                eligible(f, tool, date, days: days, size: amount))
            .toList();
        return ascending ? result.reversed.toList() : result;
      });
  Future<void> refresh() async {
    final id = ++revision;
    setState(() {
      loading = true;
      selected.clear();
    });
    try {
      if (empty) {
        dirs = widget.data.empty.where((p) => !excluded.contains(p)).toList();
      } else {
        final result = await filter(
            widget.data.files,
            widget.tool,
            category,
            widget.folder,
            days,
            threshold,
            smallest,
            widget.data.date,
            excluded);
        if (id == revision) files = result;
      }
    } catch (e) {
      if (mounted) inform(context, e);
    } finally {
      if (mounted && id == revision) setState(() => loading = false);
    }
  }

  Future<void> submit() async {
    setState(() => busy = true);
    try {
      final items = <ReviewItem>[];
      for (final pair in selected.entries.toList()) {
        if (!mounted || !busy) return;
        final f = pair.value;
        items.add(f == null
            ? ReviewItem.empty(pair.key)
            : await ReviewItem.prepare(f));
      }
      if (mounted && busy)
        await review(context, items, widget.prefs, widget.history);
    } catch (e) {
      if (mounted) inform(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tool = widget.tool;
    final count = empty ? dirs.length : files.length;
    return Scaffold(
        appBar: AppBar(title: Text(tool), actions: [
          if (!empty)
            IconButton(
                tooltip: smallest ? 'Smallest first' : 'Largest first',
                onPressed: busy
                    ? null
                    : () {
                        smallest = !smallest;
                        refresh();
                      },
                icon: const Icon(Icons.sort))
        ]),
        body: ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: loading ? 1 : count + 1,
            itemBuilder: (context, i) {
              if (i == 0)
                return GlassPanel(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Text(
                          reasons[tool] ??
                              widget.folder ??
                              'Review selected files',
                          style: Vault.caption),
                      if (!empty)
                        Wrap(spacing: 14, children: [
                          DropdownButton<String>(
                              value: category,
                              items: [
                                for (final k in ['All', ...categories])
                                  DropdownMenuItem(value: k, child: Text(k))
                              ],
                              onChanged: busy
                                  ? null
                                  : (v) {
                                      category = v!;
                                      refresh();
                                    }),
                          if (tool == old)
                            DropdownButton<int>(
                                value: days,
                                items: [
                                  for (final v in [30, 90, 180, 365])
                                    DropdownMenuItem(
                                        value: v, child: Text('$v days'))
                                ],
                                onChanged: busy
                                    ? null
                                    : (v) {
                                        days = v!;
                                        refresh();
                                      }),
                          if (tool == large)
                            PopupMenuButton<int>(
                                onSelected: (v) async {
                                  if (busy) return;
                                  if (v == 0) {
                                    final value = await askName(
                                        context, 'Minimum MB', '100');
                                    if (!mounted || value == null) return;
                                    v = int.tryParse(value) ?? 0;
                                    if (v < 1 || v > 9000000000) {
                                      inform(context,
                                          'Enter a positive whole number of MB.');
                                      return;
                                    }
                                  }
                                  threshold = v * 1000000;
                                  refresh();
                                },
                                itemBuilder: (_) => [
                                      for (final v in [100, 500, 1000, 0])
                                        PopupMenuItem(
                                            value: v,
                                            child: Text(v == 0
                                                ? 'Custom…'
                                                : v == 1000
                                                    ? '1 GB'
                                                    : '$v MB'))
                                    ],
                                child: Chip(
                                    label: Text(
                                        'Over ${threshold ~/ 1000000} MB ▾')))
                        ]),
                      if (loading)
                        const LinearProgressIndicator()
                      else
                        Text('$count results · ${excluded.length} excluded'),
                      const Text(
                          'Tap for details. Favorites and exact matches are locked here. Review matches in Duplicate Finder.',
                          style: Vault.caption),
                      Wrap(children: [
                        TextButton(
                            onPressed:
                                busy ? null : () => setState(selected.clear),
                            child: const Text('Deselect all')),
                        if (excluded.isNotEmpty)
                          TextButton(
                              onPressed: busy
                                  ? null
                                  : () {
                                      excluded.clear();
                                      refresh();
                                    },
                              child: const Text('Reset exclusions'))
                      ])
                    ]));
              final file = empty ? null : files[i - 1];
              final path = file?.path ?? dirs[i - 1];
              final locked = covered(path, favorites) ||
                  widget.data.breakdown.duplicatePaths.contains(path);
              return ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 3),
                  leading: locked
                      ? const Icon(Icons.lock_outline)
                      : Checkbox(
                          value: selected.containsKey(path),
                          onChanged: busy
                              ? null
                              : (v) => setState(() {
                                    if (v == true) {
                                      selected[path] = file;
                                    } else {
                                      selected.remove(path);
                                    }
                                  })),
                  title: Text(PathRules.basename(path)),
                  subtitle: Text(
                      '$path${file == null ? '' : '\n${fmt(file.size)} · ${stamp(file.entry.modified)}'}'),
                  onTap: file == null
                      ? () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => Workspace(initial: path)))
                      : () => preview(context, file.entry),
                  trailing: PopupMenuButton<String>(
                      enabled: !busy,
                      itemBuilder: (_) => [
                            for (final action in ['Open location', 'Exclude'])
                              PopupMenuItem(value: action, child: Text(action))
                          ],
                      onSelected: (action) {
                        if (action == 'Exclude') {
                          setState(() {
                            excluded.add(path);
                            selected.remove(path);
                            if (empty) {
                              dirs.remove(path);
                            } else {
                              files.remove(file);
                            }
                          });
                        } else {
                          Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (_) => Workspace(
                                      initial: File(path).parent.path)));
                        }
                      }));
            }),
        bottomNavigationBar: SafeArea(
            child: Padding(
                padding: const EdgeInsets.all(12),
                child: FilledButton(
                    onPressed: busy
                        ? () => setState(() => busy = false)
                        : selected.isEmpty
                            ? null
                            : submit,
                    child: Text(busy
                        ? 'Checking files · Cancel'
                        : 'Review ${selected.length} · ${fmt(selected.values.fold<int>(0, (n, f) => n + (f?.size ?? 0)))}')))));
  }
}
