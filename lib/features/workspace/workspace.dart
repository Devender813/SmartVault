import '../drop/drop_page.dart';
import 'location_search.dart';
import '../conversion/converter.dart';
import '../studio/studio.dart' show studioSupports, studioImages, openStudio;
import 'package:desktop_drop/desktop_drop.dart';
import '../archives/archive_ui.dart';
import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../main.dart';
import '../../ui/file_glyph.dart';
import '../../ui/vault_design.dart';
import '../dashboard/dashboard_service.dart';
import '../files/android_folder_picker_dialog.dart';
import '../files/android_storage_category_service.dart';
import '../files/file_picker_service.dart';
import '../operations/operation_models.dart';
import '../operations/operation_path_utils.dart';
import 'library.dart';
import 'preview.dart';

typedef Paths = OperationPathUtils;

Future<String?> destination(
        BuildContext context, String path) =>
    Platform.isAndroid
        ? AndroidFolderPickerDialog.show(context,
            initialPath: path, startFromRoot: false)
        : FilePickerService.pickDirectory();

Future<String?> askName(
    BuildContext context, String title, String initial) async {
  var value = initial;
  return showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
              title: Text(title),
              content: TextFormField(
                  initialValue: initial,
                  autofocus: true,
                  onChanged: (v) => value = v),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(c),
                    child: const Text('Cancel')),
                FilledButton(
                    onPressed: () => Navigator.pop(c, value.trim()),
                    child: const Text('Save'))
              ]));
}

class Workspace extends StatefulWidget {
  final bool archives;
  final String? initial;
  final bool showFavorites, showTrash;
  const Workspace(
      {super.key,
      this.initial,
      this.archives = false,
      this.showFavorites = false,
      this.showTrash = false});
  @override
  State<Workspace> createState() => _WorkspaceState();
}

class _WorkspaceState extends State<Workspace> {
  final tabs = <Location>[];
  final keys = <Location, GlobalKey<_PaneState>>{};
  late Library library;
  int active = 0;
  int? second;
  double split = .5;
  List<Entry> clipboard = [];
  bool cut = false;
  String? error;
  @override
  void initState() {
    super.initState();
    run(start);
  }

  void message(Object value) {
    if (mounted)
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('$value')));
  }

  Future<void> run(Future<void> Function() job) async {
    try {
      await job();
    } catch (e) {
      message(e);
      if (mounted && tabs.isEmpty) setState(() => error = '$e');
    }
  }

  Future<void> start() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    library = Library(prefs);
    final root = Platform.isAndroid
        ? Paths.androidStorageRoot
        : Platform.environment['USERPROFILE'] ?? Directory.current.path;
    final restored = prefs.getStringList('workspace.tabs') ?? [];
    for (final path in restored.take(10)) {
      try {
        await Paths.ensureDestination(path, localBackend);
        tabs.add(Location(path));
      } catch (_) {
        continue;
      }
    }
    if (!mounted) return;
    if (widget.initial != null)
      tabs.removeWhere((e) => Paths.samePath(e.path, widget.initial!));
    if (widget.initial != null || tabs.isEmpty)
      tabs.insert(0, Location(widget.initial ?? root));
    if (tabs.length > 10) tabs.removeLast();
    active = widget.initial == null
        ? (prefs.getInt('workspace.active') ?? 0)
            .clamp(0, tabs.length - 1)
            .toInt()
        : 0;
    setState(() {});
    if (widget.showFavorites || widget.showTrash)
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) run(widget.showTrash ? trashList : favorites);
      });
  }

  void save() {
    library.prefs
        .setStringList('workspace.tabs', tabs.map((e) => e.path).toList());
    library.prefs.setInt('workspace.active', active);
  }

  void refreshTabs() {
    setState(() {});
    save();
  }

  void select(int i) {
    setState(() {
      if (i == second) {
        second = active;
      }
      active = i;
    });
    save();
  }

  void add(String path) {
    if (tabs.length >= 10) {
      message('Close a tab first.');
      return;
    }
    tabs.add(Location(path));
    select(tabs.length - 1);
  }

  void close(int i) {
    if (tabs.length == 1) {
      Navigator.maybePop(context);
      return;
    }
    final current = tabs[active];
    keys.remove(tabs.removeAt(i));
    second = null;
    select(tabs.contains(current) ? tabs.indexOf(current) : 0);
  }

  void enqueue(List<Entry> entries, OperationType type,
      {String? target,
      String? name,
      OperationConflictPolicy policy = OperationConflictPolicy.ask}) {
    if (entries.isEmpty || !mounted) return;
    final manager = OperationManagerScope.read(context);
    manager.enqueue(OperationRequest(
        id: manager.generateId(),
        backend: localBackend,
        type: type,
        items: entries.map((e) => e.item).toList(),
        destination: target,
        newName: name,
        conflictPolicy: policy));
    message('Queued in Operations');
  }

  Future<bool> confirm(String title, String body) async =>
      await showDialog<bool>(
          context: context,
          builder: (c) =>
              AlertDialog(title: Text(title), content: Text(body), actions: [
                TextButton(
                    onPressed: () => Navigator.pop(c),
                    child: const Text('Cancel')),
                FilledButton(
                    onPressed: () => Navigator.pop(c, true),
                    child: const Text('Confirm'))
              ])) ==
      true;
  Future<void> drop(List<Entry> entries, String path) async {
    final choice = await showDialog<OperationType>(
        context: context,
        builder: (c) =>
            SimpleDialog(title: Text('Transfer to $path'), children: [
              for (final type in [OperationType.copy, OperationType.move])
                SimpleDialogOption(
                    onPressed: () => Navigator.pop(c, type),
                    child: Text(
                        type == OperationType.copy ? 'Copy here' : 'Move here'))
            ]));
    if (choice != null) enqueue(entries, choice, target: path);
  }

  Future<void> bookmark(Entry e) async {
    final label = await askName(context, 'Favorite label', e.name);
    if (label != null && label.isNotEmpty) {
      await library.save(Bookmark(e.path, label));
      message('Saved to Favorites');
    }
  }

  Future<void> favorites() async {
    final chosen = await showDialog<Bookmark>(
        animationStyle: VaultMotion.style(context, VaultMotion.menu),
        context: context,
        builder: (c) => StatefulBuilder(builder: (c, refresh) {
              final list = library.favorites;
              return AlertDialog(
                  title: const Text('Favorites'),
                  content: SizedBox(
                      width: 480,
                      height: list.isEmpty ? null : 380,
                      child: list.isEmpty
                          ? const Text('Add a favorite from a file menu.')
                          : ListView(shrinkWrap: true, children: [
                              for (final b in list)
                                ListTile(
                                    leading: Icon(b.pin
                                        ? Icons.push_pin
                                        : Icons.star_outline),
                                    title: Text(b.label),
                                    subtitle: Text(b.path,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis),
                                    onTap: () => Navigator.pop(c, b),
                                    trailing: PopupMenuButton<String>(
                                        itemBuilder: (_) => [
                                              for (final name in [
                                                if (convertible(b.path))
                                                  'Convert file',
                                                'Rename',
                                                b.pin ? 'Unpin' : 'Pin',
                                                'Remove'
                                              ])
                                                PopupMenuItem(
                                                    value: name,
                                                    child: Text(name))
                                            ],
                                        onSelected: (action) => run(() async {
                                              if (action == 'Convert file') {
                                                await openConverter(c,
                                                    paths: [b.path]);
                                                return;
                                              }
                                              final label = action == 'Rename'
                                                  ? await askName(c,
                                                      'Favorite label', b.label)
                                                  : b.label;
                                              if (label == null ||
                                                  label.isEmpty) return;
                                              await library.save(
                                                  Bookmark(b.path, label,
                                                      pin: action == 'Rename'
                                                          ? b.pin
                                                          : !b.pin),
                                                  remove: action == 'Remove');
                                              if (c.mounted) refresh(() {});
                                            })))
                            ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(c),
                        child: const Text('Close'))
                  ]);
            }));
    if (chosen == null) return;
    await Paths.ensureSafeEntity(chosen.path, localBackend, allowRoot: true);
    final entry = await Entry.read(chosen.path);
    if (!mounted) return;
    if (entry.folder) {
      add(entry.path);
    } else {
      await preview(context, entry);
    }
  }

  Future<void> trash(List<Entry> entries) async {
    if (!await confirm('Move to SmartVault Trash?',
        '${entries.length} items will be stored in separate folders on this drive. They still use disk space.'))
      return;
    for (final e in entries) {
      if (!mounted) return;
      await Paths.ensureSafeEntity(e.path, localBackend);
      final slot = await File(e.path).parent.createTemp('.sv-trash-');
      final record = TrashRecord(e.path, slot.path, DateTime.now());
      await record.persist(library.prefs);
      enqueue([e], OperationType.move,
          target: slot.path, policy: OperationConflictPolicy.skip);
    }
  }

  Future<void> trashList() async {
    final records = <TrashRecord, Entry>{};
    for (final row in TrashRecord.all(library.prefs)) {
      try {
        await Paths.ensureDestination(row.slot, localBackend);
        records[row] = await Entry.read(row.payload);
      } catch (_) {
        continue;
      }
    }
    if (!mounted) return;
    final selected = <TrashRecord>{};
    final action = await showDialog<String>(
        context: context,
        builder: (c) => StatefulBuilder(
            builder: (c, update) => AlertDialog(
                    title: const Text('SmartVault Trash'),
                    content: SizedBox(
                        width: 520,
                        height: records.isEmpty ? null : 380,
                        child: records.isEmpty
                            ? const Text('No accessible items in Trash.')
                            : ListView(shrinkWrap: true, children: [
                                for (final r in records.keys)
                                  CheckboxListTile(
                                      value: selected.contains(r),
                                      title: Text(r.original),
                                      subtitle: Text('${r.date}'),
                                      onChanged: (v) => update(() {
                                            if (v == true) {
                                              selected.add(r);
                                            } else {
                                              selected.remove(r);
                                            }
                                          }))
                              ])),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(c),
                          child: const Text('Close')),
                      for (final a in [
                        'Restore',
                        'Delete permanently',
                        'Empty Trash'
                      ])
                        TextButton(
                            onPressed: (a == 'Empty Trash'
                                    ? records.isEmpty
                                    : selected.isEmpty)
                                ? null
                                : () => Navigator.pop(c, a),
                            child: Text(a))
                    ])));
    if (action == null || !mounted) return;
    if (action == 'Empty Trash') selected.addAll(records.keys);
    if (action != 'Restore' &&
        !await confirm('Permanently delete ${selected.length} items?',
            'This cannot be undone.')) return;
    for (final row in selected) {
      if (action == 'Restore') {
        enqueue([records[row]!], OperationType.move,
            target: File(row.original).parent.path,
            policy: OperationConflictPolicy.keepBoth);
      } else {
        enqueue([records[row]!], OperationType.delete);
      }
    }
  }

  Location? hovered;
  Widget pane(int i) {
    final tab = tabs[i];
    final body = TweenAnimationBuilder<double>(
        key: ObjectKey(tab),
        tween: Tween(begin: 0.0, end: 1.0),
        duration: VaultMotion.of(context, VaultMotion.page),
        builder: (_, value, child) => Opacity(opacity: value, child: child),
        child: Listener(
            onPointerDown: (_) {
              if (active != i) select(i);
            },
            child: DecoratedBox(
                decoration: BoxDecoration(
                    border: Border.all(
                        color: i == active ? Vault.accent : Vault.border),
                    borderRadius: BorderRadius.circular(14)),
                child: _Pane(
                    key: keys.putIfAbsent(tab, () => GlobalKey<_PaneState>()),
                    host: this,
                    tab: tab))));
    if (!Platform.isWindows) return body;
    return DropTarget(
        enable: ModalRoute.isCurrentOf(context) == true,
        onDragEntered: (_) => setState(() => hovered = tab),
        onDragExited: (_) => setState(() => hovered = null),
        onDragDone: (details) {
          setState(() => hovered = null);
          final target = tab.path;
          run(() async {
            final entries = <Entry>[];
            for (final file in details.files) {
              await Paths.ensureSafeEntity(file.path, localBackend);
              entries.add(await Entry.read(file.path));
            }
            if (mounted &&
                entries.isNotEmpty &&
                await confirm('Copy from Windows Explorer?',
                    'Copy ${entries.length} items to $target?'))
              enqueue(entries, OperationType.copy, target: target);
          });
        },
        child: DragTarget<List<Entry>>(
            onAcceptWithDetails: (d) => run(() => drop(d.data, tab.path)),
            builder: (_, items, __) => Stack(fit: StackFit.expand, children: [
                  body,
                  if (hovered == tab || items.isNotEmpty)
                    IgnorePointer(
                        child: Container(
                            color: Vault.accent.withValues(alpha: .18),
                            alignment: Alignment.center,
                            child: Chip(
                                label: Text(hovered == tab
                                    ? 'Copy here'
                                    : 'Choose copy or move'))))
                ])));
  }

  @override
  Widget build(BuildContext context) {
    if (tabs.isEmpty)
      return Center(
          child:
              error == null ? const CircularProgressIndicator() : Text(error!));
    final desktop = Platform.isWindows;
    final dual = MediaQuery.sizeOf(context).width > 1000 && desktop;
    final right = dual ? second : null;
    final left = right == null
        ? active
        : active < right
            ? active
            : right;
    final other = right == null
        ? null
        : active < right
            ? right
            : active;
    final selected = tabs[active];
    return Focus(
        autofocus: true,
        onKeyEvent: (_, event) {
          if (ModalRoute.isCurrentOf(context) != true ||
              !desktop ||
              event is! KeyDownEvent ||
              FocusManager.instance.primaryFocus?.context
                      ?.findAncestorWidgetOfExactType<EditableText>() !=
                  null) return KeyEventResult.ignored;
          final keyboard = HardwareKeyboard.instance;
          final k = event.logicalKey;
          if (keyboard.isControlPressed && k == LogicalKeyboardKey.keyT) {
            add(selected.path);
          } else if (keyboard.isControlPressed &&
              k == LogicalKeyboardKey.keyW) {
            close(active);
          } else {
            return keys[selected]?.currentState?.shortcut(k, keyboard) ??
                KeyEventResult.ignored;
          }
          return KeyEventResult.handled;
        },
        child: Scaffold(
            appBar: AppBar(
                title: Text(widget.archives ? 'Archive Manager' : 'Workspace'),
                actions: [
                  IconButton(
                      tooltip: 'Favorites',
                      onPressed: () => run(favorites),
                      icon: const Icon(Icons.star_outline)),
                  IconButton(
                      tooltip: 'Trash',
                      onPressed: () => run(trashList),
                      icon: const Icon(Icons.delete_outline)),
                  if (dual)
                    IconButton(
                        tooltip: 'Toggle split view',
                        icon: const Icon(Icons.vertical_split),
                        onPressed: () => setState(() {
                              if (second != null) {
                                second = null;
                                return;
                              }
                              if (tabs.length == 1)
                                tabs.add(Location(selected.path));
                              second = (active + 1) % tabs.length;
                            })),
                  IconButton(
                      tooltip: 'New tab',
                      onPressed: () => add(selected.path),
                      icon: const Icon(Icons.add)),
                ]),
            body: Column(children: [
              SizedBox(
                  height: 50,
                  child: ListView(scrollDirection: Axis.horizontal, children: [
                    for (int i = 0; i < tabs.length; i++)
                      DragTarget<List<Entry>>(
                          onAcceptWithDetails: (d) =>
                              run(() => drop(d.data, tabs[i].path)),
                          builder: (_, hover, __) => AnimatedContainer(
                              duration:
                                  VaultMotion.of(context, VaultMotion.page),
                              margin: const EdgeInsets.all(3),
                              decoration: BoxDecoration(
                                  color: hover.isNotEmpty || active == i
                                      ? Vault.selected
                                      : Vault.surface,
                                  borderRadius: BorderRadius.circular(12)),
                              child: Row(children: [
                                TextButton(
                                    onPressed: () => select(i),
                                    child: Text(Paths.basename(tabs[i].path))),
                                IconButton(
                                    onPressed: () => close(i),
                                    tooltip: 'Close tab',
                                    icon: const Icon(Icons.close, size: 16))
                              ])))
                  ])),
              Expanded(
                  child: LayoutBuilder(
                      builder: (_, box) => Row(children: [
                            Expanded(
                                flex: other == null ? 1 : (split * 100).round(),
                                child: pane(left)),
                            if (other != null) ...[
                              MouseRegion(
                                  cursor: SystemMouseCursors.resizeColumn,
                                  child: GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onHorizontalDragUpdate: (d) => setState(
                                          () => split = (split +
                                                  d.delta.dx / box.maxWidth)
                                              .clamp(.35, .65)
                                              .toDouble()),
                                      child: const SizedBox(
                                          width: 12,
                                          height: double.infinity,
                                          child: Center(
                                              child: SizedBox(
                                                  width: 3,
                                                  height: 44,
                                                  child: ColoredBox(
                                                      color: Vault.muted)))))),
                              Expanded(
                                  flex: ((1 - split) * 100).round(),
                                  child: pane(other))
                            ]
                          ])))
            ])));
  }
}

class _Pane extends StatefulWidget {
  final Location tab;
  final _WorkspaceState host;
  const _Pane({super.key, required this.tab, required this.host});
  @override
  State<_Pane> createState() => _PaneState();
}

class _PaneState extends State<_Pane> {
  _WorkspaceState get host => widget.host;
  Location get tab => widget.tab;
  final search = TextEditingController();
  final focus = FocusNode();
  Timer? debounce;
  int generation = 0, revision = 0;
  bool loading = true;
  String? error, anchor;
  FolderView view = FolderView();
  List<Entry> entries = [], visible = [];
  Set<String> selected = {};
  List<Entry> get chosen =>
      visible.where((e) => selected.contains(e.path)).toList();
  Future<({int bytes, int items})>? size;
  String get pref =>
      host.widget.archives ? 'archiveView.${tab.path}' : 'view.${tab.path}';
  late final manager = OperationManagerScope.read(context);
  late int finished;
  @override
  void initState() {
    super.initState();
    finished = manager.operations.where((e) => e.isTerminal).length;
    manager.addListener(changed);
    load();
  }

  void changed() {
    if (manager.operations.where((e) => e.isTerminal).length != finished) {
      finished = manager.operations.where((e) => e.isTerminal).length;
      load();
    }
  }

  @override
  void dispose() {
    generation++;
    revision++;
    manager.removeListener(changed);
    debounce?.cancel();
    search.dispose();
    focus.dispose();
    super.dispose();
  }

  Future<void> load() async {
    final id = ++generation;
    final path = tab.path;
    debounce?.cancel();
    search.clear();
    view = FolderView.load(host.library.prefs.getStringList(pref));
    setState(() {
      loading = true;
      error = null;
      revision++;
      selected.clear();
      anchor = null;
      entries = [];
      visible = [];
    });
    try {
      final dir = await Paths.ensureDestination(path, localBackend);
      final result = <Entry>[];
      await for (final child in dir.list(followLinks: false)) {
        if (id != generation) return;
        if (host.widget.archives &&
            child is File &&
            !child.path.toLowerCase().endsWith(".zip")) continue;
        if (child is Link || Paths.basename(child.path).startsWith('.sv-'))
          continue;
        try {
          result.add(await Entry.read(child.path));
        } on FileSystemException {
          continue;
        }
      }
      if (id != generation) return;
      entries = result;
      await filter();
    } catch (e) {
      if (mounted && id == generation)
        setState(() {
          loading = false;
          error = '$e';
        });
    }
  }

  Future<void> filter() async {
    final id = ++revision, folder = generation;
    final list = entries, settings = view, query = search.text;
    final result = list.length > 800
        ? await sortAway(list, settings, query)
        : settings.apply(list, query);
    if (!mounted || id != revision || folder != generation) return;
    setState(() {
      visible = result;
      loading = false;
      selected.clear();
      anchor = null;
    });
  }

  static Future<List<Entry>> sortAway(
          List<Entry> entries, FolderView view, String query) =>
      Isolate.run(() => view.apply(entries, query));
  void change(String path) {
    tab.visit(path);
    host.refreshTabs();
    load();
  }

  void step(bool back) {
    tab.step(back);
    host.refreshTabs();
    load();
  }

  void choose(Set<String> next) {
    final id = ++revision;
    setState(() {
      selected = next;
      size = measure(chosen, stop: () => !mounted || revision != id);
      size!.ignore();
    });
  }

  void tap(Entry e) {
    final keyboard = HardwareKeyboard.instance;
    if (keyboard.isShiftPressed && anchor != null) {
      final a = visible.indexWhere((item) => item.path == anchor),
          b = visible.indexOf(e);
      if (a >= 0) {
        choose({
          if (keyboard.isControlPressed) ...selected,
          for (int i = a < b ? a : b; i <= (a > b ? a : b); i++) visible[i].path
        });
        return;
      }
    }
    if (keyboard.isControlPressed || selected.isNotEmpty) {
      toggle(e);
      return;
    }
    if (e.folder) {
      change(e.path);
    } else {
      if (e.extension == 'zip') {
        openZip(e);
      } else {
        host.run(() => studioSupports(e.path)
            ? openStudio(context, paths: [e.path], folder: tab.path)
            : preview(context, e));
      }
    }
  }

  void openZip(Entry e) {
    Navigator.push(
        context, MaterialPageRoute(builder: (_) => ArchiveBrowser(e)));
  }

  void toggle(Entry e) {
    anchor = e.path;
    final next = {...selected};
    if (!next.add(e.path)) next.remove(e.path);
    choose(next);
  }

  void act(String label, [Entry? one]) => host.run(() async {
        final items = one == null ? chosen : [one];
        final first = items.firstOrNull;
        if (label == 'SmartVault Drop') {
          await openDrop(context, items.map((e) => e.path).toList());
          return;
        }
        if (convertActions(items).contains(label)) {
          await openConverter(context,
              paths: items.map((e) => e.path).toList(),
              folder: tab.path,
              tool: label);
          await load();
          return;
        }
        switch (label) {
          case 'All':
            choose(visible.map((e) => e.path).toSet());
          case 'Invert':
            choose(inverse(visible, selected));
          case 'Clear':
            choose({});
          case 'Refresh':
            await load();
          case 'New document':
          case 'Document Studio':
          case 'Merge PDFs':
          case 'Images to PDF':
            await openStudio(context,
                folder: tab.path,
                paths: label == 'New document'
                    ? []
                    : items.map((e) => e.path).toList());
            break;
          case 'Folder':
            final name = await askName(context, 'New folder', '');
            if (name != null && name.isNotEmpty)
              host.enqueue(
                  [await Entry.read(tab.path)], OperationType.createFolder,
                  name: name);
          case 'Paste':
            if (host.clipboard.isNotEmpty) {
              host.enqueue(host.clipboard,
                  host.cut ? OperationType.move : OperationType.copy,
                  target: tab.path);
              if (host.cut) host.clipboard = [];
            }
          case 'Copy':
          case 'Cut':
            if (items.isNotEmpty) {
              host.clipboard = items;
              host.cut = label == 'Cut';
              host.message('$label · ${items.length} selected');
            }
          case 'Copy to…':
          case 'Move to…':
            final target = await destination(context, tab.path);
            if (target != null)
              host.enqueue(items,
                  label == 'Copy to…' ? OperationType.copy : OperationType.move,
                  target: target);
          case 'Other pane':
            final other = host.second;
            if (other != null) await host.drop(items, host.tabs[other].path);
          case 'Create ZIP':
            await archiveDialog(context, items);
          case 'Browse ZIP':
            openZip(items.single);
          case 'Extract ZIPs':
            await archiveDialog(context, items, batch: true);
          case 'Trash':
            if (items.isNotEmpty) await host.trash(items);
          case 'Favorite':
            if (first != null) await host.bookmark(first);
          case 'Preview & properties':
            if (first != null) await preview(context, first);
          case 'New tab':
            if (first != null) host.add(first.path);
          case 'Rename':
            if (items.length == 1) {
              final name = await askName(context, 'Rename', items.single.name);
              if (name != null && name.isNotEmpty)
                host.enqueue(items, OperationType.rename, name: name);
            }
          default:
            if (label == 'Grid') {
              view.grid = !view.grid;
            } else if (label == 'Hidden') {
              view.hidden = !view.hidden;
            } else if (label == 'Descending') {
              view.descending = !view.descending;
            } else if (label == 'Folders first') {
              view.foldersFirst = !view.foldersFirst;
            } else if (label == 'Grid size') {
              view.width = view.width >= 210 ? 114 : view.width + 48;
            } else if (label.startsWith('Show ')) {
              view.category = AndroidStorageCategory.values
                  .where((e) => e.label == label.substring(5))
                  .firstOrNull;
            } else {
              view.sort = label;
            }
            host.library.prefs.setStringList(pref, view.settings);
            await filter();
        }
      });
  KeyEventResult shortcut(LogicalKeyboardKey k, HardwareKeyboard keyboard) {
    if (focus.hasFocus) return KeyEventResult.ignored;
    if (keyboard.isAltPressed &&
        (k == LogicalKeyboardKey.arrowLeft ||
            k == LogicalKeyboardKey.arrowRight)) {
      step(k == LogicalKeyboardKey.arrowLeft);
      return KeyEventResult.handled;
    }
    if (keyboard.isControlPressed && k == LogicalKeyboardKey.keyF) {
      focus.requestFocus();
      return KeyEventResult.handled;
    }
    final command = keyboard.isControlPressed
        ? {
            LogicalKeyboardKey.keyA: 'All',
            LogicalKeyboardKey.keyC: 'Copy',
            LogicalKeyboardKey.keyX: 'Cut',
            LogicalKeyboardKey.keyV: 'Paste',
            if (keyboard.isShiftPressed) LogicalKeyboardKey.keyN: 'Folder'
          }[k]
        : {
            LogicalKeyboardKey.f2: 'Rename',
            LogicalKeyboardKey.f5: 'Refresh',
            LogicalKeyboardKey.delete: 'Trash'
          }[k];
    if (command == null) return KeyEventResult.ignored;
    act(command);
    return KeyEventResult.handled;
  }

  List<String> actions(Entry? e) => [
        if (e != null || chosen.isNotEmpty) 'SmartVault Drop',
        ...convertActions(e == null ? chosen : [e]),
        if (e != null && !e.folder && studioSupports(e.path)) 'Document Studio',
        if (e == null &&
            chosen.isNotEmpty &&
            chosen.every((f) => f.extension == 'pdf'))
          'Merge PDFs',
        if ((e == null ? chosen : [e])
            .every((f) => studioImages.contains(f.extension)))
          'Images to PDF',
        if (e != null) ...[
          if (e.folder) 'New tab',
          if (e.extension == 'zip') 'Browse ZIP',
          'Preview & properties',
          'Favorite',
          'Rename'
        ],
        'Create ZIP',
        if ((e == null ? chosen : [e])
            .every((item) => !item.folder && item.extension == 'zip'))
          'Extract ZIPs',
        'Copy',
        'Cut',
        'Copy to…',
        'Move to…',
        if (host.second != null) 'Other pane',
        'Trash'
      ];
  Widget menu(List<String> names, [Entry? e]) => PopupMenuButton<String>(
      tooltip: e == null ? 'Workspace actions' : 'Item actions',
      popUpAnimationStyle: VaultMotion.style(context, VaultMotion.menu),
      onSelected: (name) => act(name, e),
      itemBuilder: (_) => [
            for (final name in names)
              CheckedPopupMenuItem(
                  value: name,
                  checked: [
                    view.sort,
                    if (view.hidden) 'Hidden',
                    if (view.grid) 'Grid',
                    if (view.descending) 'Descending',
                    if (view.foldersFirst) 'Folders first',
                    'Show ${view.category?.label ?? 'all'}'
                  ].contains(name),
                  child: Text(name))
          ]);
  Widget tile(Entry e) {
    final marked = selected.contains(e.path);
    final icon = FileGlyph(e.name, folder: e.folder);
    final art =
        !e.folder && imageTypes.contains(e.extension) && e.size < 8000000
            ? Image.file(File(e.path),
                width: 42,
                height: 42,
                cacheWidth: 84,
                cacheHeight: 84,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => icon)
            : icon;
    final title = Text(e.name, maxLines: 1, overflow: TextOverflow.ellipsis);
    final child = AnimatedContainer(
        duration: VaultMotion.of(context, VaultMotion.selection),
        margin: const EdgeInsets.all(3),
        decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            color: marked ? Vault.selected : Vault.surface),
        child: InkWell(
            onTap: () => tap(e),
            onLongPress: () {
              HapticFeedback.selectionClick();
              toggle(e);
            },
            child: view.grid
                ? Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [art, title, menu(actions(e), e)])
                : Row(children: [
                    Checkbox(value: marked, onChanged: (_) => toggle(e)),
                    art,
                    const SizedBox(width: 8),
                    Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                          title,
                          Text(
                              e.folder
                                  ? 'Folder'
                                  : DashboardService.formatBytes(e.size),
                              style: Vault.caption)
                        ])),
                    menu(actions(e), e)
                  ])));
    if (!Platform.isWindows) return child;
    final drag = Draggable<List<Entry>>(
        data: marked ? chosen : [e],
        feedback: Material(
            child: Chip(
                label: Text(marked ? '${selected.length} items' : e.name))),
        child: child);
    if (!e.folder) return drag;
    return DragTarget<List<Entry>>(
        onAcceptWithDetails: (d) => host.run(() => host.drop(d.data, e.path)),
        builder: (_, hover, __) => ColoredBox(
            color: hover.isEmpty ? Colors.transparent : Vault.highlight,
            child: drag));
  }

  @override
  Widget build(BuildContext context) {
    final crumbs = <String>[tab.path];
    while (Directory(crumbs.last).parent.path != crumbs.last &&
        (!Platform.isAndroid || crumbs.last != Paths.androidStorageRoot)) {
      crumbs.add(Directory(crumbs.last).parent.path);
    }
    return Padding(
        padding: const EdgeInsets.all(6),
        child: Column(children: [
          Row(children: [
            IconButton(
                tooltip: 'Back',
                onPressed: tab.back.isEmpty ? null : () => step(true),
                icon: const Icon(Icons.arrow_back)),
            IconButton(
                tooltip: 'Forward',
                onPressed: tab.forward.isEmpty ? null : () => step(false),
                icon: const Icon(Icons.arrow_forward)),
            IconButton(
                tooltip: 'Parent',
                onPressed: crumbs.length < 2 ? null : () => change(crumbs[1]),
                icon: const Icon(Icons.arrow_upward)),
            Expanded(
                child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    reverse: true,
                    child: Row(children: [
                      for (final p in crumbs.reversed)
                        TextButton(
                            onPressed: () => change(p),
                            child: Text('${Paths.basename(p)} ›'))
                    ]))),
            menu([
              'Refresh',
              'New document',
              'Folder',
              'Paste',
              'All',
              'Invert',
              'Grid',
              'Grid size',
              'Hidden',
              'Folders first',
              'Descending',
              'Name',
              'Size',
              'Type',
              'Modified',
              'Show all',
              for (final cat in AndroidStorageCategory.values)
                'Show ${cat.label}'
            ])
          ]),
          TextField(
              controller: search,
              focusNode: focus,
              enabled: !loading,
              decoration: InputDecoration(
                  isDense: true,
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: IconButton(
                      tooltip: 'Advanced Search in this folder',
                      icon: const Icon(Icons.manage_search),
                      onPressed: () => Navigator.push<void>(
                          context,
                          MaterialPageRoute(
                              builder: (_) => LocationSearch(
                                  initial: tab.path, query: search.text)))),
                  hintText: 'Search this folder'),
              onChanged: (_) {
                debounce?.cancel();
                debounce = Timer(const Duration(milliseconds: 220), filter);
              }),
          if (selected.isNotEmpty)
            Row(children: [
              IconButton(
                  onPressed: () => choose({}), icon: const Icon(Icons.close)),
              Expanded(
                  child: FutureBuilder<({int bytes, int items})>(
                      future: size,
                      builder: (_, s) => Text(
                          '${selected.length} selected · ${s.hasError ? 'Size unavailable' : s.hasData ? DashboardService.formatBytes(s.data!.bytes) : 'Calculating…'}'))),
              menu([
                'All',
                'Invert',
                ...actions(selected.length == 1 ? chosen.first : null)
              ])
            ]),
          Expanded(
              child: loading
                  ? const Center(child: CircularProgressIndicator())
                  : error != null
                      ? Center(child: Text(error!))
                      : visible.isEmpty
                          ? const Center(child: Text('No matching items'))
                          : view.grid
                              ? GridView.builder(
                                  gridDelegate:
                                      SliverGridDelegateWithMaxCrossAxisExtent(
                                          maxCrossAxisExtent:
                                              view.width.toDouble(),
                                          mainAxisExtent: 142),
                                  itemCount: visible.length,
                                  itemBuilder: (_, i) => tile(visible[i]))
                              : ListView.builder(
                                  itemExtent: 68,
                                  itemCount: visible.length,
                                  itemBuilder: (_, i) => tile(visible[i])))
        ]));
  }
}
