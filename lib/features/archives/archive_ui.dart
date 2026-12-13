import 'dart:io';
import 'dart:isolate';
import 'package:flutter/material.dart';
import '../optimization/preview_cache.dart';
import '../../main.dart';
import '../../ui/file_glyph.dart';
import '../../ui/vault_design.dart';
import '../dashboard/dashboard_service.dart';
import '../operations/operation_models.dart';
import '../workspace/library.dart';
import '../workspace/preview.dart';
import '../workspace/workspace.dart';
import 'zip_executor.dart';
import 'zip_service.dart';

String bytes(int n) => DashboardService.formatBytes(n);
void notice(BuildContext context, Object message) {
  if (context.mounted)
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('$message')));
}

Future<String?> passwordDialog(BuildContext context,
    {bool create = false}) async {
  var hidden = true, value = '', confirmation = '';
  String? error;
  return showDialog<String>(
      context: context,
      animationStyle: VaultMotion.style(context, VaultMotion.menu),
      builder: (c) => StatefulBuilder(
          builder: (c, update) => AlertDialog(
                  title: Text(create ? 'Protect ZIP' : 'Unlock ZIP'),
                  content: SingleChildScrollView(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                    TextField(
                        autocorrect: false,
                        enableSuggestions: false,
                        obscureText: hidden,
                        onChanged: (s) => value = s,
                        decoration: InputDecoration(
                            labelText: 'Password',
                            errorText: error,
                            suffixIcon: IconButton(
                                tooltip: hidden ? 'Show' : 'Hide',
                                icon: Icon(hidden
                                    ? Icons.visibility
                                    : Icons.visibility_off),
                                onPressed: () =>
                                    update(() => hidden = !hidden)))),
                    if (create)
                      TextField(
                          obscureText: hidden,
                          autocorrect: false,
                          enableSuggestions: false,
                          onChanged: (s) => confirmation = s,
                          decoration: const InputDecoration(
                              labelText: 'Confirm password')),
                  ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(c),
                        child: const Text('Cancel')),
                    FilledButton(
                        onPressed: () {
                          if (value.isEmpty ||
                              create && value != confirmation) {
                            update(() =>
                                error = 'Check the password and confirmation');
                            return;
                          }
                          Navigator.pop(c, value);
                        },
                        child: const Text('Continue'))
                  ])));
}

Future<void> archiveDialog(BuildContext context, List<Entry> sources,
    {List<ZipMember>? members,
    Set<String> selected = const {},
    bool batch = false}) async {
  final create = members == null && !batch;
  final first = sources.first;
  var folder = File(first.path).parent.path;
  var name = create
      ? 'Archive.zip'
      : first.name.replaceFirst(RegExp(r'\.zip$', caseSensitive: false), '');
  var wrap = !create;
  var protect = false, level = 6;
  var policy = OperationConflictPolicy.keepBoth;
  final relevant = members?.where((e) => e.included(selected)).toList() ?? [];
  final estimate = create ? measure(sources) : null;
  final ok = await showDialog<bool>(
      context: context,
      animationStyle: VaultMotion.style(context, VaultMotion.menu),
      builder: (c) => StatefulBuilder(
          builder: (c, update) => AlertDialog(
                  title: Text(create
                      ? 'Create ZIP'
                      : batch
                          ? 'Batch extraction'
                          : selected.isEmpty
                              ? 'Extract all'
                              : 'Extract selected'),
                  content: SingleChildScrollView(
                      child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        if (create)
                          FutureBuilder<({int bytes, int items})>(
                              future: estimate,
                              builder: (_, s) => Text(s.hasData
                                  ? 'Source · ${bytes(s.data!.bytes)}'
                                  : s.hasError
                                      ? 'Source size unavailable'
                                      : 'Calculating size…')),
                        if (!create && !batch)
                          Text(
                              '${relevant.length} entries · ${bytes(relevant.fold<int>(0, (n, e) => n + e.size))}'),
                        if (batch)
                          Text(
                              '${sources.length} ZIPs · One folder per archive'),
                        if (!create && !batch)
                          SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: const Text('Create a new folder'),
                              value: wrap,
                              onChanged: (v) => update(() => wrap = v)),
                        if (!batch && (create || wrap))
                          TextFormField(
                              initialValue: name,
                              onChanged: (v) => name = v,
                              decoration: InputDecoration(
                                  labelText:
                                      create ? 'ZIP filename' : 'Folder name')),
                        ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.folder_open),
                            title: Text(folder),
                            subtitle: const Text('Choose destination'),
                            onTap: () async {
                              final path = await destination(c, folder);
                              if (path != null && c.mounted)
                                update(() => folder = path);
                            }),
                        if (create) ...[
                          DropdownButton<int>(
                              isExpanded: true,
                              value: level,
                              items: [
                                for (final pair in {
                                  0: 'Store',
                                  1: 'Fast',
                                  6: 'Normal',
                                  9: 'Maximum'
                                }.entries)
                                  DropdownMenuItem(
                                      value: pair.key, child: Text(pair.value))
                              ],
                              onChanged: (v) => update(() => level = v!)),
                          SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: const Text('Password protection'),
                              value: protect,
                              onChanged: (v) => update(() => protect = v)),
                        ],
                        const Text('If a name exists', style: Vault.caption),
                        DropdownButton<OperationConflictPolicy>(
                            isExpanded: true,
                            value: policy,
                            items: [
                              for (final p in OperationConflictPolicy.values)
                                DropdownMenuItem(
                                    value: p,
                                    child: Text(switch (p) {
                                      OperationConflictPolicy.ask =>
                                        'Ask in Operations',
                                      OperationConflictPolicy.skip => 'Skip',
                                      OperationConflictPolicy.keepBoth =>
                                        'Keep both',
                                      OperationConflictPolicy.replace =>
                                        'Replace files only'
                                    }))
                            ],
                            onChanged: (v) => update(() => policy = v!)),
                        const Text(
                            'Existing folders can be skipped or kept alongside new folders.',
                            style: Vault.caption)
                      ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(c),
                        child: const Text('Cancel')),
                    FilledButton(
                        onPressed: () => Navigator.pop(c, true),
                        child: const Text('Continue'))
                  ])));
  if (ok != true || !context.mounted) return;
  final manager = OperationManagerScope.read(context);
  if (create) {
    if (!name.toLowerCase().endsWith('.zip')) name += '.zip';
    ZipPath.validateName(name);
    final password =
        protect ? await passwordDialog(context, create: true) : null;
    if (!context.mounted || protect && password == null) return;
    await ZipExecutor.submit(
        manager,
        ZipPlan(sources.map((e) => e.path).toList(),
            create: true, output: name, password: password, level: level),
        folder,
        sources.map((e) => e.item).toList(),
        policy);
    notice(context, 'ZIP creation queued in Operations');
    return;
  }
  for (final source in sources) {
    final catalog = members ?? await ZipService.inspect(source.path);
    if (!context.mounted) return;
    final chosen = catalog.where((e) => e.included(selected)).toList();
    if (chosen.isEmpty) throw StateError('No entries to extract');
    final locked = chosen.any((e) => e.encrypted);
    final password = locked ? await passwordDialog(context) : null;
    if (!context.mounted || locked && password == null) return;
    final output = batch
        ? source.name.substring(0, source.name.length - 4)
        : wrap
            ? name
            : null;
    if (output != null) ZipPath.validateName(output);
    final roots = <String, int>{};
    final folders = <String>{};
    for (final entry in chosen) {
      if (output != null || entry.directory || entry.name.contains('/'))
        folders.add(output ?? entry.name.split('/').first);
      roots.update(output ?? entry.name.split('/').first, (n) => n + entry.size,
          ifAbsent: () => entry.size);
    }
    final items = [
      for (final root in roots.entries)
        OperationItem(
            source: source.path,
            name: root.key,
            isDirectory: folders.contains(root.key),
            sizeBytes: root.value)
    ];
    await ZipExecutor.submit(
        manager,
        ZipPlan([source.path],
            password: password, selection: {...selected}, output: output),
        folder,
        items,
        policy);
    notice(context, 'Queued ${source.name} in Operations');
  }
}

class ArchiveBrowser extends StatefulWidget {
  final Entry source;
  const ArchiveBrowser(this.source, {super.key});
  @override
  State<ArchiveBrowser> createState() => _ArchiveBrowserState();
}

class _ArchiveBrowserState extends State<ArchiveBrowser> {
  late final catalog = inspectSource();
  Future<List<ZipMember>> inspectSource() async {
    final path = widget.source.path;
    await ZipPath.ensureSafeEntity(path, localBackend);
    return ZipService.inspect(path);
  }

  final selected = <String>{};
  String prefix = '', query = '';
  bool bySize = false, busy = false;
  Future<void> perform(Future<void> Function() work) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await work();
    } catch (e) {
      if (mounted) notice(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  static Future<void> unpackPreview(ZipPlan plan, String path) =>
      Isolate.run(() {
        String? owned;
        try {
          ZipService.extract(plan, Directory(path),
              previewLimit: 8 * 1024 * 1024,
              onCreated: (target) => owned = target);
        } catch (_) {
          final failed = owned;
          if (failed != null) {
            final file = File(failed);
            try {
              ZipService.ensureLocal(file.parent, Directory(path));
              if (FileSystemEntity.typeSync(failed, followLinks: false) ==
                  FileSystemEntityType.file) file.deleteSync();
            } on FileSystemException {/* Leave changed paths untouched. */}
          }
          rethrow;
        }
      });
  Future<void> view(ZipMember m) async {
    final ext = m.name.split('.').last.toLowerCase();
    if (!{...imageTypes, ...textTypes}.contains(ext) ||
        m.size > 8 * 1024 * 1024)
      throw StateError(
          'Preview supports images and text up to 8 MiB. Extract to open other files.');
    final password = m.encrypted ? await passwordDialog(context) : null;
    if (!mounted || m.encrypted && password == null) return;
    final temp = await PreviewCache.create();
    final path = m.name.split('/').fold<String>(temp.path, ZipPath.join);
    String? token;
    try {
      await ZipPath.ensureSafeEntity(widget.source.path, localBackend);
      await unpackPreview(
          ZipPlan([widget.source.path],
              password: password, selection: {m.name}),
          temp.path);
      final entry = await Entry.read(path);
      token = await PreviewCache.fingerprint(path);
      if (mounted) await preview(context, entry, temporary: true);
    } finally {
      if (token != null) {
        await PreviewCache.release(path, token);
      }
      // Do not adopt a path from an incomplete or failed extraction.
      var dir = File(path).parent;
      while (ZipPath.isInside(dir.path, temp.path) ||
          ZipPath.samePath(dir.path, temp.path)) {
        try {
          await dir.delete(recursive: false);
        } on FileSystemException {
          break;
        }
        if (ZipPath.samePath(dir.path, temp.path)) break;
        dir = dir.parent;
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: Text(widget.source.name)),
      body: FutureBuilder<List<ZipMember>>(
          future: catalog,
          builder: (context, s) {
            if (s.hasError)
              return Center(child: Text('Cannot inspect ZIP · ${s.error}'));
            if (!s.hasData)
              return const Center(child: CircularProgressIndicator());
            final members = s.data!;
            final nodes = <String, ZipMember>{};
            for (final m in members) {
              if (!m.name.startsWith(prefix) ||
                  !m.name.toLowerCase().contains(query.toLowerCase())) continue;
              final tail = m.name.substring(prefix.length);
              if (tail.isEmpty) continue;
              if (tail.contains('/') && query.isEmpty) {
                final dir = prefix + tail.split('/').first;
                nodes.putIfAbsent(dir, () => ZipMember(dir, true, false, 0, 0));
              } else {
                nodes[m.name] = m;
              }
            }
            final rows = nodes.values.toList()
              ..sort((a, b) =>
                  bySize ? b.size.compareTo(a.size) : a.name.compareTo(b.name));
            final parts = prefix.split('/')..removeLast();
            return Padding(
                padding: const EdgeInsets.all(12),
                child: Column(children: [
                  Text(
                      'ZIP · ${bytes(widget.source.size)} packed · ${bytes(members.fold<int>(0, (n, e) => n + e.size))} expanded',
                      style: Vault.caption),
                  Row(children: [
                    Expanded(
                        child: TextField(
                            decoration: const InputDecoration(
                                hintText: 'Search ZIP',
                                prefixIcon: Icon(Icons.search)),
                            onChanged: (v) => setState(() => query = v))),
                    IconButton(
                        tooltip: bySize ? 'Sort by name' : 'Sort by size',
                        icon: const Icon(Icons.sort),
                        onPressed: () => setState(() => bySize = !bySize))
                  ]),
                  SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(children: [
                        TextButton(
                            onPressed: () => setState(() => prefix = ''),
                            child: const Text('Root')),
                        for (int i = 0; i < parts.length; i++)
                          TextButton(
                              onPressed: () => setState(() =>
                                  prefix = '${parts.take(i + 1).join('/')}/'),
                              child: Text('› ${parts[i]}'))
                      ])),
                  if (busy) const LinearProgressIndicator(),
                  Expanded(
                      child: ListView.builder(
                          itemCount: rows.length,
                          itemBuilder: (_, i) {
                            final m = rows[i];
                            return ListTile(
                                leading: Checkbox(
                                    value: selected.contains(m.name),
                                    onChanged: (checked) => setState(() {
                                          if (checked == true) {
                                            selected.add(m.name);
                                          } else {
                                            selected.remove(m.name);
                                          }
                                        })),
                                title: Text(query.isEmpty
                                    ? m.name.split('/').last
                                    : m.name),
                                subtitle: Text(m.directory
                                    ? 'Folder'
                                    : '${bytes(m.packed)} → ${bytes(m.size)}${m.encrypted ? ' · Protected' : ''}'),
                                trailing:
                                    FileGlyph(m.name, folder: m.directory),
                                onTap: () {
                                  if (m.directory) {
                                    setState(() => prefix = '${m.name}/');
                                  } else {
                                    perform(() => view(m));
                                  }
                                },
                                onLongPress: () => showDialog<void>(
                                    context: context,
                                    builder: (c) =>
                                        AlertDialog(
                                            title:
                                                const Text('Entry properties'),
                                            content: SelectableText(
                                                '${m.name}\n${m.directory ? 'Folder' : '${bytes(m.size)} · Packed ${bytes(m.packed)}'}'),
                                            actions: [
                                              TextButton(
                                                  onPressed: () =>
                                                      Navigator.pop(c),
                                                  child: const Text('Close'))
                                            ])));
                          })),
                  Wrap(spacing: 8, children: [
                    TextButton(
                        onPressed: busy
                            ? null
                            : () => perform(() => archiveDialog(
                                context, [widget.source],
                                members: members)),
                        child: const Text('Extract all')),
                    FilledButton(
                        onPressed: busy || selected.isEmpty
                            ? null
                            : () => perform(() => archiveDialog(
                                context, [widget.source],
                                members: members, selected: selected)),
                        child: Text('Extract selected (${selected.length})'))
                  ])
                ]));
          }));
}

Future<void> fileTools(
    BuildContext context, Iterable<String> paths, String action) async {
  try {
    final entries = <Entry>[];
    for (final path in paths) {
      await ZipPath.ensureSafeEntity(path, localBackend);
      entries.add(await Entry.read(path));
    }
    if (!context.mounted || entries.isEmpty) return;
    if (action == 'compress') {
      await archiveDialog(context, entries);
    } else if (action == 'inspect') {
      await Navigator.push(context,
          MaterialPageRoute(builder: (_) => ArchiveBrowser(entries.single)));
    } else {
      await preview(context, entries.single);
    }
  } catch (e) {
    if (context.mounted) notice(context, e);
  }
}
