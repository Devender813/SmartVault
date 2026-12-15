part of 'studio.dart';

typedef StudioPage = ({int file, int page, int turns});
Future<Uint8List> assemblePages(
  List<PdfDocument> docs,
  List<StudioPage> pages,
) async {
  final out = await PdfDocument.createNew(
    sourceName: 'assembly-${DateTime.now().microsecondsSinceEpoch}',
  );
  try {
    out.pages = [
      for (final p in pages)
        docs[p.file].pages[p.page].rotatedBy(PdfPageRotation.values[p.turns]),
    ];
    return await out.encodePdf();
  } finally {
    await out.dispose();
  }
}

Future<Uint8List> _jpeg(Uint8List data, int w, int h, int q) =>
    Isolate.run(() => pageJpeg(data, w, h, q));
Future<Uint8List> _renderSheets(
  List<Sheet> pages,
  Stamp? stamp,
  ByteData font,
) => Isolate.run(() => flattened(pages, stamp, font));

class _Pages extends StatefulWidget {
  const _Pages(this.action, this.folder, this.paths);
  final String action;
  final String? folder;
  final List<String> paths;
  @override
  State<_Pages> createState() => _PagesState();
}

class _PagesState extends State<_Pages> {
  final docs = <PdfDocument>[],
      sources = <Entry>[],
      undo = <List<StudioPage>>[],
      redo = <List<StudioPage>>[];
  final selected = <int>{};
  List<StudioPage> leaves = [];
  final range = TextEditingController(),
      mark = TextEditingController(text: 'Draft');
  String mode = 'Each page',
      level = 'Medium',
      position = 'Center',
      color = 'Blue';
  int size = 36, degrees = 30, opacity = 35;
  Uint8List? image;
  bool busy = false, stop = false, dirty = false;
  String progress = '';
  String get action => widget.action;
  bool get split => action == 'Split PDF' || action == 'Extract pages';
  bool get watermark => action == 'Watermark';
  bool get flat => watermark || action == 'Compress PDF';
  @override
  void initState() {
    super.initState();
    if (action == 'Extract pages') mode = 'Selection';
    load(widget.paths);
  }

  @override
  void dispose() {
    for (final doc in docs) {
      unawaited(doc.dispose());
    }
    range.dispose();
    mark.dispose();
    super.dispose();
  }

  void replace(List<StudioPage> next) {
    if (next.length > 1000) {
      _message(context, 'Limit edits to 1,000 pages.');
      return;
    }
    setState(() {
      if (undo.length >= 30) undo.removeAt(0);
      dirty = true;
      undo.add(leaves);
      redo.clear();
      leaves = next;
      selected.clear();
    });
  }

  Future<void> load(List<String> paths) async {
    if (paths.isEmpty) return;
    setState(() {
      busy = true;
      progress = 'Opening PDFs';
    });
    final start = docs.length;
    try {
      await pdfrxFlutterInitialize();
      if (paths.length + start > 24)
        throw const FormatException('Use up to 24 PDFs.');
      var total = sources.fold<int>(0, (n, e) => n + e.size);
      final next = [...leaves];
      for (final path in paths) {
        final entry = await _input(path);
        total += entry.size;
        if (total > 120 * 1048576)
          throw const FormatException('Use up to 120 MB of PDF sources.');
        final doc = await PdfDocument.openFile(path);
        if (!mounted) {
          await doc.dispose();
          return;
        }
        docs.add(doc);
        sources.add(entry);
        if (doc.isEncrypted || doc.pages.isEmpty)
          throw const FormatException(
            'Only unprotected, nonempty PDFs can be changed.',
          );
        if (doc.pages.length + next.length > 1000)
          throw const FormatException('Use at most 1,000 pages.');
        for (var i = 0; i < doc.pages.length; i++) {
          next.add((file: docs.length - 1, page: i, turns: 0));
        }
      }
      if (start == 0) {
        leaves = next;
      } else {
        replace(next);
      }
    } catch (e) {
      while (docs.length > start) {
        sources.removeLast();
        await docs.removeLast().dispose();
      }
      if (mounted)
        _message(
          context,
          e is FormatException ? e : 'Cannot open this PDF. Check for damage or password protection.',
        );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> insert() async {
    final files = await _pick(context, ['pdf'], many: !flat && !split);
    if (mounted) await load(files);
  }

  List<List<StudioPage>> groups() {
    if (leaves.isEmpty) throw const FormatException('Choose a PDF first.');
    if (!split) return [leaves];
    final plan = splitPlan(mode, range.text, leaves.length);
    if (plan.length > 100 ||
        plan.any((g) => g.isEmpty) ||
        plan.fold<int>(0, (n, g) => n + g.length) > 1000)
      throw const FormatException(
        'Use 1–100 nonempty files with at most 1,000 pages total.',
      );
    return [
      for (final group in plan) [for (final i in group) leaves[i]],
    ];
  }

  String get summary {
    try {
      final result = groups();
      return '${result.length} output(s) · ${result.map((g) => g.length).take(10).join(", ")} pages${result.length > 10 ? "…" : ""}';
    } on FormatException catch (e) {
      return e.message;
    }
  }

  Future<Uint8List> render() async {
    if (watermark &&
        image == null &&
        (mark.text.trim().isEmpty || mark.text.length > 80))
      throw const FormatException('Use a watermark of 1–80 characters.');
    final stamp = watermark
        ? (
            text: image == null ? mark.text : '',
            image: image,
            size: size,
            color: color,
            opacity: opacity,
            degrees: degrees,
            position: position,
            pages: pageRange(range.text, leaves.length),
          )
        : null;
    final pages = <Sheet>[];
    var pixels = 0;
    for (final p in leaves) {
      if (!mounted || stop) throw const FormatException('Preview cancelled.');
      setState(
        () => progress = 'Rendering ${pages.length + 1} of ${leaves.length}',
      );
      final page = docs[p.file].pages[p.page];
      final long = math.max(page.width, page.height);
      final scale = math.min(
        2.0,
        (watermark
                ? 1800
                : {'Low': 2000, 'Medium': 1450, 'High': 950}[level]!) /
            long,
      );
      final w = (page.width * scale).round(), h = (page.height * scale).round();
      pixels += w * h;
      if (w < 1 || h < 1 || pixels > 70000000 || long > 14400)
        throw const FormatException(
          'Split this PDF into smaller batches before rendering.',
        );
      final bitmap = await page.render(
        fullWidth: w.toDouble(),
        fullHeight: h.toDouble(),
        backgroundColor: 0xffffffff,
      );
      if (bitmap == null)
        throw const FormatException('Could not render every page.');
      try {
        final jpg = await _jpeg(
          bitmap.pixels,
          bitmap.width,
          bitmap.height,
          watermark ? 94 : {'Low': 92, 'Medium': 78, 'High': 58}[level]!,
        );
        pages.add((width: page.width, height: page.height, jpg: jpg));
      } finally {
        bitmap.dispose();
      }
    }
    return _renderSheets(pages, stamp, await _font());
  }

  Future<void> save() async {
    setState(() {
      busy = true;
      stop = false;
      progress = 'Preparing output';
    });
    try {
      final plan = groups();
      if (action == 'Merge PDF' && leaves.map((p) => p.file).toSet().length < 2)
        throw const FormatException('Insert at least two PDFs.');
      Uint8List? bytes;
      if (flat) {
        bytes = await render();
        if (!mounted ||
            stop ||
            !await _proof(
              context,
              bytes,
              warning:
                  'Original ${_size(sources.first.size)} → ${_size(bytes.length)}. ${watermark ? 'Watermark' : '$level compression'} · ${((1 - bytes.length / sources.first.size) * 100).toStringAsFixed(1)}% reduction. Pages become JPEG images. Search, selection, links, signatures and interactive forms will be lost.',
            ))
          return;
      }
      if (mounted)
        if (await _export(
          context,
          widget.folder,
          action,
          'pdf',
          sources.map((e) => e.path).toList(),
          plan.length,
          (i) async => bytes ?? await assemblePages(docs, plan[i]),
          pageCounts: plan.map((p) => p.length).toList(),
        ))
          dirty = false;
    } catch (e) {
      if (mounted) _message(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void rotate(int n) => replace([
    for (final (i, p) in leaves.indexed)
      if (selected.contains(i))
        (file: p.file, page: p.page, turns: (p.turns + n) % 4)
      else
        p,
  ]);
  void history(List<List<StudioPage>> from, List<List<StudioPage>> to) =>
      setState(() {
        dirty = true;
        to.add(leaves);
        leaves = from.removeLast();
        selected.clear();
      });
  Future<void> chooseRange() async {
    final input = await askName(context, 'Pages such as 1, 3-5', '');
    if (input == null || !mounted) return;
    try {
      final chosen = pageRange(input, leaves.length);
      setState(() {
        selected.clear();
        selected.addAll(chosen);
      });
    } catch (e) {
      _message(context, e);
    }
  }

  Future<void> sourceOrder() async {
    final order = leaves.map((e) => e.file).toSet().toList();
    final subset = {
      for (final id in order) id: leaves.where((p) => p.file == id).toList(),
    };
    final apply = await showModalBottomSheet<bool>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, update) => SafeArea(
          child: Column(
            children: [
              const Text('Drag to group and reorder files'),
              Expanded(
                child: ReorderableListView.builder(
                  itemCount: order.length,
                  onReorder: (i, j) => update(() {
                    order.insert(i < j ? j - 1 : j, order.removeAt(i));
                  }),
                  itemBuilder: (c, i) {
                    final id = order[i], source = sources[id];
                    final total = docs[id].pages.length;
                    return ListTile(
                      key: ValueKey(id),
                      title: Text(source.name),
                      subtitle: Text('${subset[id]!.length} of $total pages'),
                      leading: _button(
                        'Preview',
                        Icons.preview,
                        () => openStudio(d, paths: [source.path]),
                      ),
                      onTap: () async {
                        final input = await askName(
                          d,
                          'Include original pages e.g. 1,3-5',
                          '',
                        );
                        if (input == null || !d.mounted) return;
                        try {
                          final indices = pageRange(input, total);
                          update(
                            () => subset[id] = [
                              for (final p in indices)
                                (file: id, page: p, turns: 0),
                            ],
                          );
                        } catch (e) {
                          _message(d, e);
                        }
                      },
                    );
                  },
                ),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(d, true),
                child: const Text('Apply file order and ranges'),
              ),
            ],
          ),
        ),
      ),
    );
    if (mounted && apply == true)
      replace([for (final id in order) ...subset[id]!]);
  }

  Widget controls() => Wrap(
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      _button('Insert PDF', Icons.add, insert),
      if (action == 'Merge PDF')
        _button('Source order and preview', Icons.view_list, sourceOrder),
      _button('Select range', Icons.format_list_numbered, chooseRange),
      _button(
        'All or none',
        Icons.select_all,
        () => setState(() {
          if (selected.isEmpty) {
            selected.addAll(List.generate(leaves.length, (i) => i));
          } else {
            selected.clear();
          }
        }),
      ),
      _button(
        'Left',
        Icons.rotate_left,
        selected.isEmpty ? null : () => rotate(-1),
      ),
      _button(
        'Right',
        Icons.rotate_right,
        selected.isEmpty ? null : () => rotate(1),
      ),
      _button(
        'Duplicate',
        Icons.copy,
        selected.isEmpty
            ? null
            : () => replace([
                for (final (i, p) in leaves.indexed) ...[
                  p,
                  if (selected.contains(i)) p,
                ],
              ]),
      ),
      _button(
        'Remove',
        Icons.delete_outline,
        selected.isEmpty
            ? null
            : () => replace([
                for (final (i, p) in leaves.indexed)
                  if (!selected.contains(i)) p,
              ]),
      ),
      _button(
        'Undo',
        Icons.undo,
        undo.isEmpty ? null : () => history(undo, redo),
      ),
      _button(
        'Redo',
        Icons.redo,
        redo.isEmpty ? null : () => history(redo, undo),
      ),
    ],
  );
  Widget options() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (split) ...[
        _choice(
          'Split',
          mode,
          ['Each page', 'Interval', 'Ranges', 'Odd', 'Even', 'Selection'],
          (v) => setState(() {
            mode = v;
            range.clear();
          }),
        ),
        if (['Ranges', 'Interval', 'Selection'].contains(mode))
          TextField(
            controller: range,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: mode == 'Interval'
                  ? 'Pages per output'
                  : mode == 'Ranges'
                  ? 'Output groups e.g. 1-3;4,6-7'
                  : 'Pages e.g. 1,3-5 (empty for all)',
            ),
          ),
      ],
      if (watermark) ...[
        if (image == null) _field('Watermark', mark),
        TextButton(
          onPressed: () async {
            if (image != null) {
              setState(() => image = null);
              return;
            }
            final paths = await _pick(context, studioImages);
            if (paths.isEmpty) return;
            try {
              final e = await _input(paths.first, mb: 8);
              final data = await File(e.path).readAsBytes();
              if (mounted) setState(() => image = data);
            } catch (e) {
              if (mounted) _message(context, e);
            }
          },
          child: Text(image == null ? 'Choose image instead' : 'Remove image'),
        ),
        _field('Pages (empty for all)', range),
        Wrap(
          children: [
            _choice('Size', size, [
              16,
              24,
              36,
              48,
              64,
            ], (v) => setState(() => size = v)),
            _choice('Opacity %', opacity, [
              15,
              35,
              50,
              75,
              100,
            ], (v) => setState(() => opacity = v)),
            _choice('Angle', degrees, [
              0,
              30,
              45,
              90,
            ], (v) => setState(() => degrees = v)),
            _choice('Position', position, [
              'Top',
              'Center',
              'Bottom',
            ], (v) => setState(() => position = v)),
            if (image == null)
              _choice(
                'Color',
                color,
                ink.keys,
                (v) => setState(() => color = v),
              ),
          ],
        ),
      ],
      if (flat) ...[
        if (!watermark)
          _choice('Compression', level, [
            'Low',
            'Medium',
            'High',
          ], (v) => setState(() => level = v)),
        const Text(
          'Image-only export. Text and interactive content will be flattened. File size can increase.',
        ),
      ] else if (!split)
        controls(),
      Text(summary),
    ],
  );
  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy && !dirty,
    onPopInvokedWithResult: (did, result) async {
      if (!did &&
          !busy &&
          await _confirm(
            context,
            'Discard page edits?',
            'The original files will remain unchanged.',
            'Discard',
          ) &&
          mounted)
        Navigator.pop(context);
    },
    child: Scaffold(
      appBar: AppBar(title: Text(action)),
      body: SafeArea(
        child: Column(
          children: [
            if (busy) ...[
              const LinearProgressIndicator(),
              Text(progress),
              if (flat)
                TextButton(
                  onPressed: () => stop = true,
                  child: const Text('Cancel rendering'),
                ),
            ] else if (leaves.isEmpty)
              TextButton(onPressed: insert, child: const Text('Choose PDF'))
            else ...[
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * .37,
                ),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: options(),
                ),
              ),
              Expanded(
                child: ReorderableListView.builder(
                  buildDefaultDragHandles: false,
                  itemCount: leaves.length,
                  onReorder: (i, j) {
                    if (flat || split) return;
                    final next = [...leaves];
                    next.insert(i < j ? j - 1 : j, next.removeAt(i));
                    replace(next);
                  },
                  itemBuilder: (c, i) {
                    final p = leaves[i];
                    final doc = docs[p.file];
                    return ListTile(
                      key: ValueKey(i),
                      selected: selected.contains(i),
                      leading: SizedBox(
                        width: 52,
                        child: RotatedBox(
                          quarterTurns: p.turns,
                          child: PdfPageView(
                            document: doc,
                            pageNumber: p.page + 1,
                            maximumDpi: 42,
                          ),
                        ),
                      ),
                      title: Text(
                        '${i + 1} · ${sources[p.file].name}',
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        'Page ${p.page + 1} of ${doc.pages.length} · ${p.turns * 90}°',
                      ),
                      onTap: flat || split
                          ? null
                          : () => setState(() {
                              if (!selected.add(i)) selected.remove(i);
                            }),
                      trailing: flat || split
                          ? null
                          : ReorderableDragStartListener(
                              index: i,
                              child: const Icon(Icons.drag_handle),
                            ),
                    );
                  },
                ),
              ),
              FilledButton(
                onPressed: save,
                child: Text(flat ? 'Render preview' : 'Save as'),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}
