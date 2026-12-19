import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../main.dart';
import '../../ui/file_glyph.dart';
import '../../ui/vault_design.dart';
import '../dashboard/dashboard_service.dart';
import '../files/android_storage_category_service.dart';
import '../files/android_storage_permission.dart';
import '../operations/operation_models.dart';
import '../search/search_engine.dart';
import '../drop/drop_page.dart';
import 'library.dart';
import 'preview.dart';
import 'workspace.dart';

class LocationSearch extends StatefulWidget {
  final String initial, query;
  const LocationSearch({super.key, this.initial = '', this.query = ''});
  @override
  State<LocationSearch> createState() => _SearchState();
}

class _SearchState extends State<LocationSearch> with WidgetsBindingObserver {
  final name = TextEditingController(),
      body = TextEditingController(),
      ext = TextEditingController(),
      low = TextEditingController(),
      high = TextEditingController();
  late String root = widget.initial;
  String order = 'Relevance',
      kind = 'Any',
      type = 'All',
      status = 'Enter a name or choose filters';
  DateTime? from, through;
  final results = <Entry>[], chosen = <String>{};
  bool grid = false, filters = false, running = false;
  Timer? timer;
  SearchRun? run;
  SharedPreferences? prefs;
  final recent = <String>[], saved = <String>[];
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    name.text = widget.query;
    restore();
    if (widget.query.isNotEmpty) update();
  }

  Future<void> restore() async {
    try {
      final p = await SharedPreferences.getInstance();
      if (!mounted) return;
      setState(() {
        prefs = p;
        for (final key in ['saved', 'recent']) {
          for (final raw in p.getStringList('search.9.$key') ?? <String>[]) {
            try {
              SearchSpec.decode(raw);
              (key == 'saved' ? saved : recent).add(raw);
            } catch (_) {}
          }
        }
      });
    } catch (_) {
      if (mounted) message('Search history unavailable');
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        (results.isNotEmpty || status.startsWith('Allow')))
      update();
  }

  void message(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    timer?.cancel();
    run?.cancel();
    for (final c in [name, body, ext, low, high]) {
      c.dispose();
    }
    super.dispose();
  }

  SearchSpec get query => SearchSpec(
    name: name.text.trim(),
    content: body.text.trim(),
    extension: ext.text.trim(),
    kind: kind,
    type: type,
    root: root,
    min: int.tryParse(low.text),
    max: int.tryParse(high.text),
    from: from,
    through: through,
  );

  // Only the last saved query gets a few directory hints. Always rescan them.
  static const hints = 'search.9.locations';
  void prioritize(SearchSpec q) {
    if (!saved.contains(q.encode()) || q.content.isNotEmpty) return;
    final folders = results
        .map((e) => File(e.path).parent.path)
        .toSet()
        .take(12);
    prefs?.setStringList(hints, [q.encode(), ...folders]);
  }

  void remember(bool save, {String? remove}) {
    final list = save ? saved : recent, key = save ? 'saved' : 'recent';
    final q = query;
    if (remove == null && q.empty) return;
    setState(() {
      list.remove(remove ?? q.encode());
      if (remove == null) list.insert(0, q.encode());
      if (list.length > 30) list.removeLast();
    });
    if (save) {
      if (remove != null ||
          !saved.contains(prefs?.getStringList(hints)?.firstOrNull))
        prefs?.remove(hints);
      if (remove == null) prioritize(q);
    }
    prefs?.setStringList('search.9.$key', list);
  }

  void apply(SearchSpec q) {
    name.text = q.name;
    body.text = q.content;
    ext.text = q.extension;
    low.text = q.min?.toString() ?? '';
    high.text = q.max?.toString() ?? '';
    type = q.type;
    kind = q.kind;
    root = q.root;
    from = q.from;
    through = q.through;
    filters =
        q.content.isNotEmpty ||
        q.extension.isNotEmpty ||
        q.type != 'All' ||
        q.kind != 'Any' ||
        q.min != null ||
        q.max != null ||
        from != null ||
        through != null;
    update();
  }

  void stop() {
    timer?.cancel();
    run?.cancel();
    run = null;
    running = false;
  }

  void update([String? _]) {
    stop();
    final q = query;
    setState(() {
      results.clear();
      chosen.clear();
      status = 'Enter a name or choose filters';
    });
    if ([
          low,
          high,
        ].any((c) => c.text.isNotEmpty && (int.tryParse(c.text) ?? -1) < 0) ||
        q.min != null && q.max != null && q.min! > q.max! ||
        from != null && through != null && from!.isAfter(through!)) {
      status = 'Check the size and date range';
      return;
    }
    if (q.empty) return;
    running = true;
    status = 'Preparing search…';
    timer = Timer(const Duration(milliseconds: 340), () => scan(q));
  }

  Future<void> scan(SearchSpec q) async {
    current = q;
    final job = SearchRun();
    run = job;
    try {
      if (Platform.isAndroid &&
          !await AndroidStoragePermission.hasAllFilesAccess()) {
        job.cancel();
        if (run == job)
          setState(() {
            running = false;
            status = 'Allow shared storage access in Settings';
          });
        return;
      }
      final roots = q.root.isNotEmpty
          ? [q.root]
          : Platform.isAndroid
          ? [PathGuard.androidStorageRoot]
          : [for (int i = 65; i <= 90; i++) '${String.fromCharCode(i)}:\\'];
      if (run != job) return;
      final locations = prefs?.getStringList(hints);
      final priority =
          locations != null &&
              locations.firstOrNull == q.encode() &&
              saved.contains(q.encode())
          ? locations
                .skip(1)
                .take(12)
                .where((p) => roots.any((r) => PathGuard.isInside(p, r)))
          : const <String>[];
      await for (final page in job.start(q, [...priority, ...roots])) {
        if (run != job) return;
        setState(() {
          results.addAll(page.hits);
          if (page.hits.isNotEmpty) sort();
          running = !page.done;
          if (page.done) prioritize(q);
          status =
              '${results.length == 2000 ? "First " : ""}${results.length} matches · ${page.scanned} checked · ${page.skipped} skipped';
        });
      }
    } catch (_) {
      if (run == job)
        setState(() {
          running = false;
          status = 'Search interrupted. Check folder access.';
        });
    }
  }

  void sort() => results.sort((a, b) => current.compare(a, b, order));
  late SearchSpec current;
  void select(Entry e) => setState(() {
    if (!chosen.add(e.path)) chosen.remove(e.path);
  });
  Future<void> act(String action, List<Entry> entries) async {
    try {
      remember(false);
      final target = (action == 'Copy' || action == 'Move')
          ? await destination(context, PathGuard.androidStorageRoot)
          : null;
      if ((action == 'Copy' || action == 'Move') && target == null) return;
      for (final e in entries) {
        await PathGuard.ensureSafeEntity(e.path, localBackend);
        final now = await Entry.read(e.path);
        if (e.folder != now.folder ||
            now.modified != e.modified ||
            now.size != e.size)
          throw const FileSystemException('Changed');
      }
      if (!mounted || entries.isEmpty) return;
      final e = entries.first;
      if (action == 'Drop') {
        await openDrop(context, entries.map((r) => r.path).toList());
      } else if (action == 'Open' && !e.folder) {
        await preview(context, e);
      } else if (target != null) {
        final manager = OperationManagerScope.read(context);
        manager.enqueue(
          OperationRequest(
            id: manager.generateId(),
            backend: localBackend,
            type: action == 'Copy' ? OperationType.copy : OperationType.move,
            items: PathGuard.removeNestedSelections(
              entries.map((a) => a.item).toList(),
            ),
            destination: target,
          ),
        );
        message('Queued in Operations');
      } else {
        await Navigator.push<void>(
          context,
          MaterialPageRoute(
            builder: (_) => Workspace(
              initial: action == 'Open' ? e.path : File(e.path).parent.path,
            ),
          ),
        );
      }
      if (mounted) update();
    } catch (_) {
      if (mounted) {
        update();
        message('Item changed or unavailable. Refreshing results.');
      }
    }
  }

  Future<void> date(bool start) async {
    final d = await showDatePicker(
      context: context,
      firstDate: DateTime(1900),
      lastDate: DateTime(2200),
      initialDate: (start ? from : through) ?? DateTime.now(),
    );
    if (d != null && mounted) {
      if (start) {
        from = d;
      } else {
        through = d;
      }
      update();
    }
  }

  Widget field(String label, TextEditingController c) => SizedBox(
    width: 160,
    child: TextField(
      controller: c,
      onChanged: update,
      decoration: InputDecoration(labelText: label, isDense: true),
    ),
  );
  Widget menu(String value, List<String> items, ValueChanged<String> set) =>
      DropdownButton<String>(
        value: value,
        items: [
          for (final s in items) DropdownMenuItem(value: s, child: Text(s)),
        ],
        onChanged: (s) {
          if (s != null) set(s);
        },
      );
  String day(DateTime? d) => d?.toIso8601String().split('T').first ?? '';
  Widget hit(Entry e) {
    final i = e.name.toLowerCase().indexOf(current.name.toLowerCase()),
        end = i + current.name.length;
    final title = i < 0 || end > e.name.length
        ? Text(e.name)
        : Text.rich(
            TextSpan(
              children: [
                TextSpan(text: e.name.substring(0, i)),
                TextSpan(
                  text: e.name.substring(i, end),
                  style: const TextStyle(
                    color: Vault.highlight,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                TextSpan(text: e.name.substring(end)),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          );
    return ListTile(
      selected: chosen.contains(e.path),
      selectedTileColor: Vault.selected,
      leading: chosen.isEmpty
          ? FileGlyph(e.name, folder: e.folder)
          : Checkbox(
              value: chosen.contains(e.path),
              onChanged: (_) => select(e),
            ),
      title: title,
      subtitle: Text(
        '${e.folder ? "Folder" : DashboardService.formatBytes(e.size)} · ${day(e.modified)}\n${e.path}',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      isThreeLine: true,
      onLongPress: () => select(e),
      onTap: () => chosen.isEmpty ? act('Open', [e]) : select(e),
      trailing: PopupMenuButton<String>(
        onSelected: (v) => v == 'Select' ? select(e) : act(v, [e]),
        itemBuilder: (_) => [
          for (final v in ['Select', 'Open location'])
            PopupMenuItem(value: v, child: Text(v)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final suggestions = [...saved, ...recent.where((r) => !saved.contains(r))]
        .where(
          (r) =>
              SearchSpec.decode(r).name
                  .toLowerCase()
                  .contains(name.text.toLowerCase()),
        );
    return Scaffold(
      appBar: AppBar(
        title: const Text('Advanced Search'),
        actions: [
          IconButton(
            tooltip: 'Save search',
            onPressed: prefs == null ? null : () => remember(true),
            icon: Icon(
              saved.contains(query.encode())
                  ? Icons.bookmark
                  : Icons.bookmark_border,
            ),
          ),
          IconButton(
            tooltip: 'Reset',
            onPressed: () => apply(SearchSpec(root: widget.initial)),
            icon: const Icon(Icons.restart_alt),
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: name,
                      autofocus: true,
                      onChanged: update,
                      onSubmitted: (_) => remember(false),
                      decoration: InputDecoration(
                        prefixIcon: const Icon(Icons.search),
                        hintText: 'File or folder name',
                        suffixIcon: IconButton(
                          tooltip: 'Filters',
                          onPressed: () => setState(() => filters = !filters),
                          icon: const Icon(Icons.tune),
                        ),
                      ),
                    ),
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        TextButton.icon(
                          onPressed: () async {
                            final p = await destination(
                              context,
                              root.isEmpty
                                  ? PathGuard.androidStorageRoot
                                  : root,
                            );
                            if (mounted && p != null) {
                              root = p;
                              update();
                            }
                          },
                          icon: const Icon(Icons.folder_open),
                          label: Text(
                            root.isEmpty
                                ? Platform.isAndroid
                                      ? 'Shared storage'
                                      : 'All drives'
                                : root,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (root.isNotEmpty)
                          IconButton(
                            tooltip: 'All locations',
                            onPressed: () {
                              root = '';
                              update();
                            },
                            icon: const Icon(Icons.clear),
                          ),
                        if (Platform.isAndroid && status.startsWith('Allow'))
                          TextButton(
                            onPressed: AndroidStoragePermission.openSettings,
                            child: const Text('Settings'),
                          ),
                        menu(
                          order,
                          ['Relevance', 'Name', 'Size', 'Date'],
                          (s) => setState(() {
                            order = s;
                            if (results.isNotEmpty) sort();
                          }),
                        ),
                        IconButton(
                          onPressed: () => setState(() => grid = !grid),
                          icon: Icon(
                            grid ? Icons.list : Icons.grid_view_outlined,
                          ),
                        ),
                        IconButton(
                          tooltip: running ? 'Stop search' : 'Refresh',
                          onPressed: running
                              ? () => setState(() {
                                  stop();
                                  status =
                                      'Stopped · ${results.length} results';
                                })
                              : update,
                          icon: Icon(
                            running
                                ? Icons.stop_circle_outlined
                                : Icons.refresh,
                          ),
                        ),
                      ],
                    ),
                    if (filters)
                      GlassPanel(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 14,
                              runSpacing: 8,
                              children: [
                                menu(kind, ['Any', 'Files', 'Folders'], (s) {
                                  kind = s;
                                  update();
                                }),
                                menu(
                                  type,
                                  [
                                    'All',
                                    ...AndroidStorageCategory.values.map(
                                      (v) => v.name,
                                    ),
                                  ],
                                  (s) {
                                    type = s;
                                    update();
                                  },
                                ),
                                field('Extensions · pdf, jpg', ext),
                                field('Min bytes', low),
                                field('Max bytes', high),
                                field('Contains text', body),
                                for (final start in [true, false])
                                  ActionChip(
                                    onPressed: () => date(start),
                                    label: Text(
                                      '${start ? "From" : "Through"} ${day(start ? from : through)}',
                                    ),
                                  ),
                              ],
                            ),
                            Text(
                              'Content · Up to 1 MiB · UTF-8 (${plainTypes.join(", ")}). Also DOCX and PPTX text. No PDF or OCR.',
                              style: Vault.caption,
                            ),
                          ],
                        ),
                      ),
                    if (suggestions.isNotEmpty)
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (final raw in suggestions.take(
                              query.empty ? 60 : 5,
                            ))
                              Builder(
                                builder: (_) {
                                  final q = SearchSpec.decode(raw);
                                  return InputChip(
                                    avatar: Icon(
                                      saved.contains(raw)
                                          ? Icons.bookmark
                                          : Icons.history,
                                      size: 16,
                                    ),
                                    label: Text(
                                      [
                                            q.name,
                                            q.content,
                                            q.extension,
                                            q.kind,
                                            q.type,
                                            q.root,
                                            day(q.from),
                                            day(q.through),
                                            q.min,
                                            q.max,
                                          ]
                                          .where(
                                            (v) =>
                                                v != null &&
                                                v != '' &&
                                                v != 'Any' &&
                                                v != 'All',
                                          )
                                          .join(' · '),
                                    ),
                                    onPressed: () => apply(q),
                                    onDeleted: () => remember(
                                      saved.contains(raw),
                                      remove: raw,
                                    ),
                                  );
                                },
                              ),
                          ],
                        ),
                      ),
                    if (running) const LinearProgressIndicator(),
                    Text(status, style: Vault.caption),
                    if (chosen.isNotEmpty)
                      Wrap(
                        children: [
                          TextButton(
                            onPressed: () => setState(chosen.clear),
                            child: Text('Clear (${chosen.length})'),
                          ),
                          for (final a in ['Copy', 'Move', 'Drop'])
                            TextButton(
                              onPressed: () => act(
                                a,
                                results
                                    .where((e) => chosen.contains(e.path))
                                    .toList(),
                              ),
                              child: Text(a),
                            ),
                        ],
                      ),
                  ],
                ),
              ),
              if (grid)
                SliverGrid.builder(
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 420,
                    mainAxisExtent: 108,
                  ),
                  itemCount: results.length,
                  itemBuilder: (_, i) => hit(results[i]),
                )
              else
                SliverList.builder(
                  itemCount: results.length,
                  itemBuilder: (_, i) => hit(results[i]),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
