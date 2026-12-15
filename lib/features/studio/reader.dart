part of 'studio.dart';

Future<void> _readPdf(
  BuildContext c,
  Entry e, {
  bool unlock = false,
  String? folder,
}) async {
  await pdfrxFlutterInitialize();
  var tries = 0;
  final doc = await PdfDocument.openFile(
    e.path,
    firstAttemptByEmptyPassword: !unlock,
    passwordProvider: () async {
      if (!c.mounted || tries >= 5) return null;
      var password = '';
      return showDialog<String>(
        context: c,
        builder: (d) => AlertDialog(
          title: Text(
            tries == 0 ? 'Password required' : 'Incorrect password. Try again',
          ),
          content: TextField(
            autofocus: true,
            obscureText: true,
            enableSuggestions: false,
            autocorrect: false,
            onChanged: (s) => password = s,
            onSubmitted: (s) {
              tries++;
              Navigator.pop(d, s.isEmpty ? null : s);
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                tries++;
                Navigator.pop(d, password.isEmpty ? null : password);
              },
              child: const Text('Open'),
            ),
          ],
        ),
      );
    },
  );
  try {
    if (doc.pages.isEmpty || doc.pages.length > 3000)
      throw const FormatException('The reader supports 1 to 3,000 pages.');
    if (unlock) {
      if (!doc.isEncrypted || !permitsUnprotectedCopy(doc.permissions))
        throw const FormatException(
          'A protected PDF with full permissions is required.',
        );
      if (!c.mounted ||
          !await _confirm(
            c,
            'Save an unprotected copy?',
            'Anyone with access to the new file will be able to read its contents. Confirm that you are authorized to remove protection.',
            'Authorize removal',
          ) ||
          !c.mounted)
        return;
      await _export(
        c,
        folder,
        'Unlocked copy',
        'pdf',
        [e.path],
        1,
        (_) => doc.encodePdf(removeSecurity: true),
        pageCounts: [doc.pages.length],
      );
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    if (c.mounted) await _push<void>(c, _Reader(e, doc, prefs));
  } finally {
    await doc.dispose();
  }
}

class _Reader extends StatefulWidget {
  const _Reader(this.entry, this.doc, this.prefs);
  final Entry entry;
  final PdfDocument doc;
  final SharedPreferences prefs;
  @override
  State<_Reader> createState() => _ReaderState();
}

class _ReaderState extends State<_Reader> {
  final controller = PdfViewerController();
  late final search = PdfTextSearcher(controller);
  late final ref = PdfDocumentRefDirect(
    widget.doc,
    autoDispose: false,
    key: PdfDocumentRefKey(widget.doc.sourceName, [widget.doc]),
  );
  String get keyName => 'studio.page.${widget.entry.path}';
  int get count => widget.doc.pages.length;
  late int page = (widget.prefs.getInt(keyName) ?? 1).clamp(1, count).toInt();
  bool full = false, single = false, finding = false;
  final transform = TransformationController();
  void go(int n) {
    if (n < 1 || n > count) return;
    if (single) {
      setState(() {
        page = n;
        transform.value = Matrix4.identity();
      });
    } else if (controller.isReady) {
      controller.goToPage(pageNumber: n);
    }
  }

  @override
  void dispose() {
    unawaited(widget.prefs.setInt(keyName, page));
    search.dispose();
    transform.dispose();
    super.dispose();
  }

  Future<void> thumbnails() async {
    final n = await showModalBottomSheet<int>(
      context: context,
      builder: (d) => SafeArea(
        child: GridView.builder(
          padding: const EdgeInsets.all(14),
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 150,
            childAspectRatio: 0.7,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
          ),
          itemCount: count,
          itemBuilder: (c, i) => InkWell(
            onTap: () => Navigator.pop(d, i + 1),
            child: Column(
              children: [
                Expanded(
                  child: PdfPageView(
                    document: widget.doc,
                    pageNumber: i + 1,
                    maximumDpi: 60,
                  ),
                ),
                Text('${i + 1}'),
              ],
            ),
          ),
        ),
      ),
    );
    if (mounted && n != null) go(n);
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.entry;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.pageDown): () => go(page + 1),
        const SingleActivator(LogicalKeyboardKey.pageUp): () => go(page - 1),
        const SingleActivator(LogicalKeyboardKey.f11): () =>
            setState(() => full = !full),
        const SingleActivator(LogicalKeyboardKey.keyF, control: true): () =>
            setState(() {
              single = false;
              finding = true;
              full = false;
            }),
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          appBar: full
              ? null
              : AppBar(
                  title: Text(e.name),
                  actions: [
                    _button(
                      'Properties',
                      Icons.info_outline,
                      () => showDialog<void>(
                        context: context,
                        builder: (d) => AlertDialog(
                          title: Text(e.name),
                          content: SelectableText(
                            '$count pages · ${_size(e.size)}\nModified ${e.modified}\n${widget.doc.isEncrypted ? "Encrypted" : "Unencrypted"}\n${e.path}',
                          ),
                        ),
                      ),
                    ),
                    _button(
                      'Open externally',
                      Icons.open_in_new,
                      () => _external(context, e.path),
                    ),
                  ],
                ),
          body: SafeArea(
            child: Column(
              children: [
                if (!full)
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _button('Thumbnails', Icons.grid_view, thumbnails),
                        _button(
                          'Previous',
                          Icons.chevron_left,
                          page > 1 ? () => go(page - 1) : null,
                        ),
                        TextButton(
                          onPressed: () async {
                            final n = await askName(
                              context,
                              'Page 1 to $count',
                              '$page',
                            );
                            if (mounted && n != null) go(int.tryParse(n) ?? 0);
                          },
                          child: Text('$page / $count'),
                        ),
                        _button(
                          'Next',
                          Icons.chevron_right,
                          page < count ? () => go(page + 1) : null,
                        ),
                        _button(
                          single ? 'Continuous' : 'Single page',
                          single ? Icons.view_stream : Icons.crop_portrait,
                          () => setState(() {
                            single = !single;
                            if (!single) go(page);
                            finding = false;
                            transform.value = Matrix4.identity();
                          }),
                        ),
                        if (!single) ...[
                          _button('Zoom in', Icons.add, () {
                            if (controller.isReady) controller.zoomUp();
                          }),
                          _button('Zoom out', Icons.remove, () {
                            if (controller.isReady) controller.zoomDown();
                          }),
                          _button('Fit width', Icons.fit_screen, () {
                            if (controller.isReady)
                              controller.goToPage(
                                pageNumber: page,
                                anchor: PdfPageAnchor.top,
                              );
                          }),
                          _button('Fit page', Icons.aspect_ratio, () {
                            if (controller.isReady)
                              controller.goToPage(
                                pageNumber: page,
                                anchor: PdfPageAnchor.all,
                              );
                          }),
                          _button(
                            'Search',
                            Icons.search,
                            () => setState(() => finding = !finding),
                          ),
                        ],
                        _button(
                          'Full screen',
                          Icons.fullscreen,
                          () => setState(() => full = true),
                        ),
                      ],
                    ),
                  ),
                if (finding && !full)
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          autofocus: true,
                          decoration: const InputDecoration(
                            hintText: 'Find in PDF',
                          ),
                          onChanged: (s) {
                            if (controller.isReady) search.startTextSearch(s);
                          },
                        ),
                      ),
                      ListenableBuilder(
                        listenable: search,
                        builder: (_, child) => Text('${search.matches.length}'),
                      ),
                      _button('Previous match', Icons.keyboard_arrow_up, () {
                        if (search.matches.isNotEmpty) search.goToPrevMatch();
                      }),
                      _button('Next match', Icons.keyboard_arrow_down, () {
                        if (search.matches.isNotEmpty) search.goToNextMatch();
                      }),
                    ],
                  ),
                Expanded(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Offstage(
                        offstage: single,
                        child: PdfViewer(
                          ref,
                          controller: controller,
                          initialPageNumber: page,
                          params: PdfViewerParams(
                            textSelectionParams: PdfTextSelectionParams(
                              enabled: !widget.doc.isEncrypted,
                            ),
                            pagePaintCallbacks: [
                              search.pageTextMatchPaintCallback,
                            ],
                            onPageChanged: (n) {
                              if (n != null && mounted && !single && n != page)
                                setState(() => page = n);
                            },
                          ),
                        ),
                      ),
                      if (single)
                        GestureDetector(
                          onTapUp: (d) => go(
                            page +
                                (d.localPosition.dx <
                                        MediaQuery.sizeOf(context).width / 2
                                    ? -1
                                    : 1),
                          ),
                          child: InteractiveViewer(
                            transformationController: transform,
                            maxScale: 6,
                            child: PdfPageView(
                              document: widget.doc,
                              pageNumber: page,
                            ),
                          ),
                        ),
                      if (full)
                        Positioned(
                          right: 8,
                          top: 8,
                          child: IconButton.filledTonal(
                            tooltip: 'Exit full screen',
                            onPressed: () => setState(() => full = false),
                            icon: const Icon(Icons.fullscreen_exit),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
