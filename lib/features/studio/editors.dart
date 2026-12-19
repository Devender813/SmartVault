part of 'studio.dart';

Future<void> _officeOpen(BuildContext c, Entry e, String? folder) async {
  OfficeView? view;
  try {
    view = await readOffice(e.path, e.extension);
  } catch (_) {
    view = null;
  }
  if (!c.mounted) return;
  final editable = view?.blocks;
  if (editable != null) {
    await _push<void>(c, _Editor(e.extension, folder, e.path, editable));
    return;
  }
  await _push<void>(
    c,
    Scaffold(
      appBar: AppBar(
        title: Text(e.name),
        actions: [
          _button(
            'Open externally',
            Icons.open_in_new,
            () => _external(c, e.path),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          Text(
            view == null
                ? 'Unsupported or damaged Office document. Only open files you trust.'
                : 'Read-only text extraction. Layout, pictures and order may differ. Open externally for the complete document.',
          ),
          const Divider(),
          SelectableText(view?.text ?? ''),
        ],
      ),
    ),
  );
}

const _templates = {
  'Blank document': <String>[],
  'Student assignment': [
    'Assignment title',
    'Student and course',
    'Introduction',
    'Discussion',
    'References',
  ],
  'Notes': ['Topic', 'Key ideas', 'Questions', 'Next steps'],
  'Basic report': ['Report title', 'Summary', 'Findings', 'Recommendations'],
  'Resume': [
    'Your name',
    'Contact details',
    'Experience',
    'Education',
    'Skills',
  ],
  'Letter': [
    'Date and recipient',
    'Dear recipient,',
    'Message',
    'Sincerely,',
    'Your name',
  ],
  'Minimal': ['Presentation title'],
  'Student project': ['Project title', 'Problem', 'Approach', 'Result'],
  'Academic': ['Research question', 'Method', 'Evidence', 'References'],
  'Business': ['Proposal', 'Opportunity', 'Plan', 'Next steps'],
};
Future<void> _newEditor(BuildContext c, String ext, String? folder) async {
  final prefs = await SharedPreferences.getInstance();
  if (!c.mounted) return;
  final draft = prefs.getString('studio.draft.$ext');
  if (draft != null) {
    final restore = await showDialog<bool>(
      context: c,
      builder: (d) => AlertDialog(
        title: Text('Unsaved $ext draft'),
        content: const Text(
          'Restore your last local draft or permanently discard it?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Discard draft'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Restore'),
          ),
        ],
      ),
    );
    if (restore == null || !c.mounted) return;
    if (restore) {
      final data = jsonDecode(draft);
      await _push<void>(
        c,
        _Editor(
          ext,
          folder,
          data['source'],
          (data['blocks'] as List).cast<Block>(),
          restored: true,
        ),
      );
      return;
    }
    await prefs.remove('studio.draft.$ext');
  }
  if (!c.mounted) return;
  final ppt = ext == 'pptx';
  final blocks = <Block>[];
  if (ext != 'txt') {
    final name = await showModalBottomSheet<String>(
      context: c,
      builder: (d) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final t
                in ppt ? _templates.keys.skip(6) : _templates.keys.take(6))
              ListTile(
                leading: Icon(ppt ? Icons.slideshow : Icons.article_outlined),
                title: Text(t),
                onTap: () => Navigator.pop(d, t),
              ),
          ],
        ),
      ),
    );
    if (name == null || !c.mounted) return;
    for (final (i, title) in _templates[name]!.indexed) {
      blocks.add(
        ppt
            ? {
                'title': title,
                'text': 'Add your content',
                'layout': i == 0 ? 'Title' : 'Title and content',
                'size': 24,
                'bg': i == 0 ? 'Blue' : 'White',
                'color': i == 0 ? 'White' : 'Black',
              }
            : {'text': title, 'heading': i == 0, 'size': i == 0 ? 24 : 14},
      );
    }
  }
  if (blocks.isEmpty) blocks.add({'text': ''});
  await _push<void>(c, _Editor(ext, folder, null, blocks));
}

Future<Block> _photoBlock(Uint8List bytes) =>
    Isolate.run(() => officeImage(bytes));

class _Editor extends StatefulWidget {
  const _Editor(
    this.ext,
    this.folder,
    this.source,
    this.initial, {
    this.restored = false,
  });
  final String ext;
  final String? folder, source;
  final List<Block> initial;
  final bool restored;
  @override
  State<_Editor> createState() => _EditorState();
}

typedef _Snapshot = ({List<Block> data, int index});

class _EditorState extends State<_Editor> {
  late List<Block> data = widget.initial;
  int index = 0;
  bool get txt => widget.ext == 'txt';
  bool get ppt => widget.ext == 'pptx';
  Block get block => data[index];
  final undo = <_Snapshot>[], redo = <_Snapshot>[];
  bool wrap = true, find = false, busy = false, changed = false;
  late bool dirty = widget.restored;
  String? draftStatus;
  final query = TextEditingController(), replacement = TextEditingController();
  final body = TextEditingController(),
      title = TextEditingController(),
      right = TextEditingController();
  Timer? timer;
  String get draftKey => 'studio.draft.${widget.ext}';
  bool owns = false;
  Future<void> pending = Future.value();
  @override
  void initState() {
    super.initState();
    owns = widget.restored;
    sync();
  }

  void sync() {
    body.text = block['text'] ?? '';
    right.text = block['right'] ?? '';
    title.text = block['title'] ?? '';
  }

  @override
  void dispose() {
    timer?.cancel();
    for (final t in [query, replacement, body, title, right]) {
      t.dispose();
    }
    super.dispose();
  }

  void schedule() {
    dirty = true;
    timer?.cancel();
    timer = Timer(const Duration(milliseconds: 750), () {
      changed = false;
      pending = pending
          .then((_) async {
            if (!mounted || !dirty) return;
            final prefs = await SharedPreferences.getInstance();
            if (!mounted || !dirty) return;
            if (!owns && prefs.containsKey(draftKey)) {
              setState(
                () => draftStatus =
                    'Another draft exists. Save this document before leaving.',
              );
              return;
            }
            final json = jsonEncode({'blocks': data, 'source': widget.source});
            if (utf8.encode(json).length > 1500000) {
              if (mounted)
                setState(
                  () => draftStatus =
                      'Draft too large for automatic recovery. Save a copy.',
                );
              return;
            }
            if (!await prefs.setString(draftKey, json))
              throw const FormatException('Draft unavailable.');
            owns = true;
            if (mounted) setState(() => draftStatus = 'Local recovery draft');
          })
          .catchError((Object error) {
            if (mounted)
              setState(
                () => draftStatus = 'Draft storage unavailable. Save a copy.',
              );
          });
    });
  }

  Future<void> clear() async {
    timer?.cancel();
    await pending;
    if (owns) {
      if (!await (await SharedPreferences.getInstance()).remove(draftKey))
        throw const FormatException('Unable to clear the recovery draft.');
      owns = false;
    }
    draftStatus = null;
  }

  void remember() {
    if (undo.length >= 24) undo.removeAt(0);
    undo.add((data: data, index: index));
    redo.clear();
  }

  void patch(Block change, {bool typing = false}) {
    if (!typing || !changed) remember();
    changed = typing;
    setState(() {
      data = [...data]..[index] = {...block, ...change};
      schedule();
    });
  }

  void move(int i) {
    setState(() {
      changed = false;
      index = i;
      sync();
    });
  }

  void structure(List<Block> next, int i) {
    if (next.length > 100) {
      _message(context, 'Limit documents to 100 sections.');
      return;
    }
    remember();
    data = next;
    move(i);
    schedule();
  }

  void history(List<_Snapshot> from, List<_Snapshot> to) {
    to.add((data: data, index: index));
    final old = from.removeLast();
    data = old.data;
    move(old.index);
    schedule();
  }

  Future<void> addImage() async {
    if (ppt && right.text.isNotEmpty) {
      _message(context, 'Clear the second column first.');
      return;
    }
    try {
      final files = await _pick(context, studioImages);
      if (files.isEmpty) return;
      final e = await _input(files.first, mb: 12);
      final photo = await _photoBlock(await File(e.path).readAsBytes());
      if (mounted) patch({...photo, if (ppt) 'layout': 'Image and text'});
    } catch (e) {
      if (mounted) _message(context, e);
    }
  }

  Future<void> save() async {
    setState(() => busy = true);
    try {
      final ext = widget.ext, source = widget.source;
      final snapshot = data;
      final saved = await _export(
        context,
        widget.folder,
        source == null
            ? 'Untitled'
            : '${Paths.basename(source).substring(0, Paths.basename(source).length - ext.length - 1)} copy',
        ext,
        [if (source != null) source],
        1,
        (i) async {
          if (ext != 'txt') return createOffice(ext, snapshot);
          final bytes = utf8.encode(snapshot.first['text'] ?? '');
          if (bytes.length > 1048576 || bytes.contains(0))
            throw const FormatException(
              'Use up to 1 MB of UTF-8 text without null bytes.',
            );
          return bytes;
        },
      );
      if (saved) {
        dirty = false;
        await clear();
      }
    } catch (e) {
      if (mounted) _message(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget input(
    String label,
    String key,
    TextEditingController controller, {
    int lines = 1,
  }) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: TextField(
      controller: controller,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
      minLines: lines,
      maxLines: null,
      maxLength: txt ? 1048576 : 30000,
      style: TextStyle(
        fontSize: (block['size'] as int? ?? (ppt ? 24 : 14)).toDouble(),
        fontWeight: block['bold'] == true || block['heading'] == true
            ? FontWeight.bold
            : null,
        fontStyle: block['italic'] == true ? FontStyle.italic : null,
        decoration: block['underline'] == true
            ? TextDecoration.underline
            : null,
      ),
      onChanged: (s) => patch({key: s}, typing: true),
    ),
  );
  Widget tools() => Wrap(
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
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
      _choice<int>('pt', block['size'] ?? (ppt ? 24 : 14), [
        10,
        12,
        14,
        16,
        18,
        20,
        24,
        28,
        32,
        36,
        40,
        48,
      ], (v) => patch({'size': v})),
      if (txt) ...[
        _button(
          'Find and replace',
          Icons.find_replace,
          () => setState(() => find = !find),
        ),
        FilterChip(
          label: const Text('Wrap'),
          selected: wrap,
          onSelected: (v) => setState(() => wrap = v),
        ),
      ] else ...[
        _choice<String>(
          'Ink',
          block['color'] ?? 'Black',
          ink.keys,
          (v) => patch({'color': v}),
        ),
        _button('Insert image', Icons.image_outlined, addImage),
        if (block['image'] != null)
          _button(
            'Remove image',
            Icons.hide_image_outlined,
            () => patch({'image': null, 'height': null}),
          ),
        if (ppt) ...[
          _choice<String>('Layout', block['layout'] ?? layouts[1], layouts, (
            v,
          ) {
            if (v != 'Two columns' && right.text.isNotEmpty ||
                v == 'Two columns' && block['image'] != null) {
              _message(context, 'Clear the second column or picture first.');
              return;
            }
            patch({'layout': v});
          }),
          _choice<String>(
            'Page',
            block['bg'] ?? 'White',
            ink.keys,
            (v) => patch({'bg': v}),
          ),
        ] else ...[
          for (final k in ['heading', 'bold', 'italic', 'underline', 'break'])
            FilterChip(
              label: Text(k == 'break' ? 'Page break' : k),
              selected: block[k] == true,
              onSelected: (v) => patch({k: v}),
            ),
          _choice<String>('Align', block['align'] ?? 'Left', [
            'Left',
            'Center',
            'Right',
          ], (v) => patch({'align': v})),
          _choice<String>('List', block['list'] ?? 'None', [
            'None',
            'Bullets',
            'Numbers',
          ], (v) => patch({'list': v})),
          _choice<int>('Space', block['spacing'] ?? 8, [
            0,
            4,
            8,
            12,
            16,
          ], (v) => patch({'spacing': v})),
        ],
      ],
    ],
  );
  Widget sections() => Column(
    children: [
      if (ppt)
        SizedBox(
          height: 86,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            itemCount: data.length,
            itemBuilder: (c, i) => GestureDetector(
              onTap: () => move(i),
              child: Container(
                width: 142,
                margin: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  border: Border.all(
                    color: index == i ? Colors.lightBlue : Colors.transparent,
                    width: 2,
                  ),
                ),
                child: _slideView(data[i]),
              ),
            ),
          ),
        ),
      Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          _button(
            'Previous',
            Icons.chevron_left,
            index > 0 ? () => move(index - 1) : null,
          ),
          Text('${ppt ? "Slide" : "Paragraph"} ${index + 1}/${data.length}'),
          _button(
            'Next',
            Icons.chevron_right,
            index < data.length - 1 ? () => move(index + 1) : null,
          ),
          _button(
            'Add',
            Icons.add,
            () => structure(
              [...data]..insert(index + 1, {'text': ''}),
              index + 1,
            ),
          ),
          if (!ppt)
            _button(
              'Insert table',
              Icons.table_chart_outlined,
              () => structure(
                [...data]..insert(index + 1, {
                  'table': true,
                  'text': 'Heading 1 | Heading 2\nValue 1 | Value 2',
                }),
                index + 1,
              ),
            ),
          _button(
            'Duplicate',
            Icons.copy,
            () => structure([...data]..insert(index + 1, block), index + 1),
          ),
          _button(
            'Earlier',
            Icons.arrow_upward,
            index == 0
                ? null
                : () {
                    final next = [...data];
                    next.insert(index - 1, next.removeAt(index));
                    structure(next, index - 1);
                  },
          ),
          _button(
            'Later',
            Icons.arrow_downward,
            index == data.length - 1
                ? null
                : () {
                    final next = [...data];
                    next.insert(index + 1, next.removeAt(index));
                    structure(next, index + 1);
                  },
          ),
          _button(
            'Delete',
            Icons.delete_outline,
            data.length < 2
                ? null
                : () => structure(
                    [...data]..removeAt(index),
                    math.min(index, data.length - 2),
                  ),
          ),
        ],
      ),
    ],
  );
  void locate() {
    if (query.text.isEmpty) return;
    final start = math.max(0, body.selection.end);
    var i = body.text.indexOf(query.text, start);
    if (i < 0) i = body.text.indexOf(query.text);
    if (i < 0) {
      _message(context, 'No match');
      return;
    }
    body.selection = TextSelection(
      baseOffset: i,
      extentOffset: i + query.text.length,
    );
  }

  void replaceAll() {
    if (query.text.isEmpty) return;
    final count = query.text.allMatches(body.text).length;
    if (body.text.length +
            count * (replacement.text.length - query.text.length) >
        1048576) {
      _message(context, 'Replacement exceeds the text limit.');
      return;
    }
    body.text = body.text.replaceAll(query.text, replacement.text);
    patch({'text': body.text});
  }

  @override
  Widget build(BuildContext context) {
    final value = body.text;
    return PopScope(
      canPop: !dirty && !busy,
      onPopInvokedWithResult: (did, result) async {
        if (!did &&
            !busy &&
            await _confirm(
              context,
              'Discard unsaved changes?',
              'Your local draft will also be removed.',
              'Discard',
            )) {
          await clear();
          if (mounted) Navigator.pop(context);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text('${dirty ? "* " : ""}${widget.ext.toUpperCase()}'),
          actions: [
            if (widget.source != null)
              _button(
                'Open original externally',
                Icons.open_in_new,
                () => _external(context, widget.source!),
              ),
            if (ppt)
              _button(
                'Present',
                Icons.slideshow,
                () => _push<void>(context, _Show(data, index)),
              ),
            TextButton(
              onPressed: busy ? null : save,
              child: const Text('Save as'),
            ),
          ],
        ),
        body: SafeArea(
          child: AbsorbPointer(
            absorbing: busy,
            child: ListView(
              padding: const EdgeInsets.all(14),
              children: [
                if (draftStatus != null) Text(draftStatus!),
                if (!txt) sections(),
                if (block['table'] == true)
                  const Text(
                    'Separate cells with | and start each row on a new line. Plain tables support 2 to 6 columns.',
                  )
                else
                  GlassPanel(padding: const EdgeInsets.all(8), child: tools()),
                if (find) ...[
                  _field('Find', query),
                  _field('Replace with', replacement),
                  Wrap(
                    children: [
                      TextButton(
                        onPressed: locate,
                        child: const Text('Find next'),
                      ),
                      TextButton(
                        onPressed: replaceAll,
                        child: const Text('Replace all'),
                      ),
                    ],
                  ),
                ],
                if (ppt) input('Slide title', 'title', title),
                if (txt && !wrap)
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: SizedBox(
                      width: math.max(
                        400.0,
                        math.min(
                          100000.0,
                          value
                                      .split('\n')
                                      .fold<int>(
                                        0,
                                        (n, s) => math.max(n, s.length),
                                      ) *
                                  (block['size'] as int? ?? 14) *
                                  1.1 +
                              48,
                        ),
                      ),
                      child: input('Text', 'text', body, lines: 12),
                    ),
                  )
                else
                  input(
                    txt
                        ? 'Text'
                        : ppt
                        ? 'Content'
                        : block['table'] == true
                        ? 'Table'
                        : 'Paragraph',
                    'text',
                    body,
                    lines: txt ? 12 : 5,
                  ),
                if (ppt && block['layout'] == 'Two columns')
                  input('Second column', 'right', right, lines: 4),
                if (block['image'] != null)
                  Image.memory(
                    base64.decode(block['image']),
                    height: 180,
                    cacheWidth: 480,
                  ),
                if (txt)
                  Text(
                    '${RegExp(r"\S+").allMatches(value).length} words · ${value.characters.length} characters · ${'\n'.allMatches(value).length + 1} lines',
                  ),
                if (!txt)
                  const Text(
                    'Basic Office layout. Check the finished file in a compatible office app.',
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Widget _slideView(Block b) {
  final color = Color(ink[b['color']] ?? ink['Black']!);
  return FittedBox(
    fit: BoxFit.contain,
    child: Container(
      width: 960,
      height: 540,
      color: Color(ink[b['bg']] ?? ink['White']!),
      padding: const EdgeInsets.all(32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (b['layout'] == 'Title') const SizedBox(height: 100),
          Text(
            b['title'] ?? '',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 38, color: color),
          ),
          const SizedBox(height: 22),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final field in [
                  'text',
                  if (b['layout'] == 'Two columns') 'right',
                ])
                  Expanded(
                    child: Text(
                      b[field] ?? '',
                      style: TextStyle(
                        fontSize: (b['size'] as int? ?? 24).toDouble(),
                        color: color,
                      ),
                    ),
                  ),
                if (b['image'] != null)
                  Expanded(
                    child: Image.memory(
                      base64.decode(b['image']),
                      cacheWidth: 680,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _Show extends StatefulWidget {
  const _Show(this.slides, this.index);
  final List<Block> slides;
  final int index;
  @override
  State<_Show> createState() => _ShowState();
}

class _ShowState extends State<_Show> {
  late final pages = PageController(initialPage: widget.index);
  late int index = widget.index;
  void go(int offset) {
    final n = index + offset;
    if (n >= 0 && n < widget.slides.length) pages.jumpToPage(n);
  }

  @override
  void dispose() {
    pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {
      const SingleActivator(LogicalKeyboardKey.arrowRight): () => go(1),
      const SingleActivator(LogicalKeyboardKey.arrowLeft): () => go(-1),
      const SingleActivator(LogicalKeyboardKey.escape): () =>
          Navigator.pop(context),
    },
    child: Focus(
      autofocus: true,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: PageView.builder(
                  controller: pages,
                  itemCount: widget.slides.length,
                  onPageChanged: (i) => setState(() => index = i),
                  itemBuilder: (c, i) => _slideView(widget.slides[i]),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _button('Previous', Icons.chevron_left, () => go(-1)),
                  Text('${index + 1} / ${widget.slides.length}'),
                  _button('Next', Icons.chevron_right, () => go(1)),
                  _button(
                    'End presentation',
                    Icons.close,
                    () => Navigator.pop(context),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
