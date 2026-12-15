part of 'studio.dart';

Future<ByteData> _font() =>
    rootBundle.load('assets/studio/NotoSans-Regular.ttf');
Future<Uint8List> _makePdf(Layout layout, String title, String? body,
        List<Photo> photos, ByteData font) =>
    Isolate.run(() => composePdf(layout, title, body, photos, font));
Future<bool> _proof(BuildContext c, Uint8List data, {String? warning}) async {
  await pdfrxFlutterInitialize();
  final doc = await PdfDocument.openData(data,
      sourceName: 'studio-${DateTime.now().microsecondsSinceEpoch}');
  try {
    if (!c.mounted) return false;
    return await _push<bool>(
            c,
            Scaffold(
                appBar:
                    AppBar(title: Text('Preview · ${doc.pages.length} pages')),
                body: SafeArea(
                    child: Column(children: [
                  Expanded(
                      child: PdfViewer(
                          PdfDocumentRefDirect(doc, autoDispose: false))),
                  if (warning != null)
                    Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(warning)),
                  FilledButton(
                      onPressed: () => Navigator.pop(c, true),
                      child: Text(
                          '${warning == null ? "Save as" : "Accept flattened copy"} · ${_size(data.length)}'))
                ])))) ??
        false;
  } finally {
    await doc.dispose();
  }
}

class _Composer extends StatefulWidget {
  const _Composer(this.action, this.folder, this.files);
  final String action;
  final String? folder;
  final List<String> files;
  @override
  State<_Composer> createState() => _ComposerState();
}

class _ComposerState extends State<_Composer> {
  final title = TextEditingController(),
      body = TextEditingController(),
      width = TextEditingController(text: '210'),
      height = TextEditingController(text: '297');
  final photos = <Photo>[];
  bool get images => widget.action == 'Images to PDF';
  bool get text => widget.action == 'Text to PDF';
  bool landscape = false, numbers = false, busy = false, dirty = false;
  int margin = 24, size = 12;
  String paper = 'A4',
      bg = 'White',
      quality = 'Balanced',
      fit = 'Fit',
      color = 'Black',
      align = 'Left',
      font = 'Noto Sans';
  @override
  void initState() {
    super.initState();
    body.addListener(markDirty);
    title.addListener(markDirty);
    if (widget.files.isNotEmpty) add(widget.files);
  }

  void markDirty() {
    if (!dirty && mounted) setState(() => dirty = true);
  }

  @override
  void dispose() {
    for (final t in [title, body, width, height]) {
      t.dispose();
    }
    super.dispose();
  }

  Future<void> add(List<String> paths) async {
    try {
      final list = <Photo>[];
      for (final path in paths) {
        if (!studioImages.contains(_ext(path)))
          throw const FormatException('Choose JPEG, PNG, WebP or BMP images.');
        await _input(path, mb: 24);
        list.add((path: path, turns: 0, square: false));
      }
      if (photos.length + list.length > 40)
        throw const FormatException('Use up to 40 images.');
      if (mounted)
        setState(() {
          photos.addAll(list);
          dirty = true;
        });
    } catch (e) {
      if (mounted) _message(context, e);
    }
  }

  Future<void> preview() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      if (images && photos.isEmpty)
        throw const FormatException('Add an image first.');
      if (text && body.text.trim().isEmpty)
        throw const FormatException('Enter some text first.');
      final l = (
        paper: paper,
        width: double.tryParse(width.text) ?? 0.0,
        height: double.tryParse(height.text) ?? 0.0,
        landscape: landscape,
        margin: margin,
        background: bg,
        fit: fit,
        quality: quality,
        size: size,
        color: color,
        align: align,
        numbers: numbers,
        font: font
      );
      if (paper == 'Custom' &&
          (!l.width.isFinite ||
              !l.height.isFinite ||
              l.width < 80 ||
              l.height < 80 ||
              l.width > 1000 ||
              l.height > 1000))
        throw const FormatException('Use dimensions from 80 to 1,000 mm.');
      for (final p in photos) {
        await _input(p.path, mb: 24);
      }
      final bytes = await _makePdf(
          l, title.text, text ? body.text : null, photos, await _font());
      if (!mounted || !await _proof(context, bytes) || !mounted) return;
      if (await _export(
          context,
          widget.folder,
          'Document',
          'pdf',
          photos.map((e) => e.path).toList(),
          1,
          (_) async => bytes)) dirty = false;
    } catch (e) {
      if (mounted) _message(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> importText() async {
    try {
      final files = await _pick(context, ['txt']);
      if (files.isEmpty) return;
      final value = await readText(files.first);
      if (mounted &&
          (body.text.isEmpty ||
              await _confirm(context, 'Replace text?',
                  'The current text will be replaced.', 'Import')) &&
          mounted) setState(() => body.text = value);
    } catch (e) {
      if (mounted) _message(context, e);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
      canPop: !busy && !dirty,
      onPopInvokedWithResult: (did, result) async {
        if (!did &&
            !busy &&
            await _confirm(context, 'Discard PDF draft?',
                'Unsaved edits will be lost.', 'Discard') &&
            mounted) Navigator.pop(context);
      },
      child: Scaffold(
          appBar: AppBar(title: Text(widget.action)),
          body: SafeArea(
              child: AbsorbPointer(
                  absorbing: busy,
                  child: DropTarget(
                      enable: images && !busy,
                      onDragDone: (detail) =>
                          add(detail.files.map((f) => f.path).toList()),
                      child: ListView(
                          padding: const EdgeInsets.all(16),
                          children: [
                            if (images) ...[
                              OutlinedButton.icon(
                                  onPressed: () async {
                                    final paths = await _pick(
                                        context, studioImages,
                                        many: true);
                                    if (mounted) await add(paths);
                                  },
                                  icon: const Icon(
                                      Icons.add_photo_alternate_outlined),
                                  label: Text(Platform.isWindows
                                      ? 'Choose or drop images'
                                      : 'Choose images')),
                              ReorderableListView.builder(
                                  shrinkWrap: true,
                                  physics: const NeverScrollableScrollPhysics(),
                                  itemCount: photos.length,
                                  onReorder: (a, b) => setState(() =>
                                      photos.insert(a < b ? b - 1 : b,
                                          photos.removeAt(a))),
                                  itemBuilder: (c, i) {
                                    final p = photos[i];
                                    return ListTile(
                                        key: ValueKey(i),
                                        leading: RotatedBox(
                                            quarterTurns: p.turns,
                                            child: Image.file(File(p.path),
                                                width: 48,
                                                height: 48,
                                                cacheWidth: 120,
                                                fit: p.square
                                                    ? BoxFit.cover
                                                    : BoxFit.contain,
                                                errorBuilder: (_, a, b) =>
                                                    const Icon(
                                                        Icons.broken_image))),
                                        title: Text(Paths.basename(p.path),
                                            overflow: TextOverflow.ellipsis),
                                        subtitle: Wrap(children: [
                                          _button(
                                              'Rotate',
                                              Icons.rotate_right,
                                              () => setState(() => photos[i] = (
                                                    path: p.path,
                                                    turns: (p.turns + 1) % 4,
                                                    square: p.square
                                                  ))),
                                          _button(
                                              p.square
                                                  ? 'Restore full image'
                                                  : 'Crop center square',
                                              p.square
                                                  ? Icons.crop_free
                                                  : Icons.crop_square,
                                              () => setState(() => photos[i] = (
                                                    path: p.path,
                                                    turns: p.turns,
                                                    square: !p.square
                                                  ))),
                                          _button(
                                              'Remove',
                                              Icons.close,
                                              () => setState(
                                                  () => photos.removeAt(i)))
                                        ]));
                                  })
                            ],
                            if (text) ...[
                              TextButton.icon(
                                  onPressed: importText,
                                  icon: const Icon(Icons.upload_file),
                                  label: const Text('Import TXT')),
                              _field('Title', title),
                              _field('Document text', body, lines: 7)
                            ],
                            GlassPanel(
                                child: Wrap(
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                  _choice(
                                      'Page',
                                      paper,
                                      [
                                        ...paperSizes.keys,
                                        if (images) 'Original',
                                        'Custom'
                                      ],
                                      (v) => setState(() => paper = v)),
                                  if (paper == 'Custom') ...[
                                    SizedBox(
                                        width: 116,
                                        child: _field('Width mm', width)),
                                    SizedBox(
                                        width: 116,
                                        child: _field('Height mm', height))
                                  ],
                                  if (paper != 'Original')
                                    FilterChip(
                                        label: const Text('Landscape'),
                                        selected: landscape,
                                        onSelected: (v) =>
                                            setState(() => landscape = v)),
                                  _choice(
                                      'Margin pt',
                                      margin,
                                      [0, 12, 24, 36, 48, 72],
                                      (v) => setState(() => margin = v)),
                                  _choice('Paper', bg, ['White', 'Cream'],
                                      (v) => setState(() => bg = v)),
                                  if (images) ...[
                                    _choice(
                                        'Scale',
                                        fit,
                                        ['Fit', 'Fill', 'Center'],
                                        (v) => setState(() => fit = v)),
                                    _choice(
                                        'Quality',
                                        quality,
                                        ['High', 'Balanced', 'Small'],
                                        (v) => setState(() => quality = v))
                                  ],
                                  if (text) ...[
                                    _choice(
                                        'Font',
                                        font,
                                        ['Noto Sans', 'Times', 'Courier'],
                                        (v) => setState(() => font = v)),
                                    _choice(
                                        'Size',
                                        size,
                                        [10, 12, 14, 16, 20, 24],
                                        (v) => setState(() => size = v)),
                                    _choice(
                                        'Align',
                                        align,
                                        ['Left', 'Center', 'Right', 'Justify'],
                                        (v) => setState(() => align = v)),
                                    _choice('Ink', color, ink.keys.take(3),
                                        (v) => setState(() => color = v)),
                                    FilterChip(
                                        label: const Text('Page numbers'),
                                        selected: numbers,
                                        onSelected: (v) =>
                                            setState(() => numbers = v))
                                  ]
                                ])),
                            const SizedBox(height: 14),
                            if (busy) const LinearProgressIndicator(),
                            FilledButton.icon(
                                onPressed: preview,
                                icon: const Icon(Icons.preview),
                                label: const Text('Preview PDF'))
                          ]))))));
}
