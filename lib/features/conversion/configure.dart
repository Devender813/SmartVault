part of 'converter.dart';

Future<Uint8List> _preview(Source s, Settings o) =>
    Isolate.run(() => renderPicture(s, o));

class _Setup extends StatefulWidget {
  const _Setup(this.paths, this.folder, this.tool, this.options);
  final List<String> paths;
  final String? folder;
  final String tool;
  final Settings? options;
  @override
  State<_Setup> createState() => _SetupState();
}

class _SetupState extends State<_Setup> {
  final inputs = <Source>[], errors = <String>[], ids = <String>[];
  final protected = <String>{};
  final pattern = TextEditingController(text: '{name}');
  late Settings options = widget.options ?? Settings();
  late String? folder = widget.folder;
  bool beside = false;
  Collision policy = Collision.keepBoth;
  SharedPreferences? prefs;
  bool busy = false, started = false, stop = false;
  String status = '';
  Set<String> get targets => commonTargets(inputs);
  Source get first => inputs.first;
  String get kind => options.target;
  @override
  void initState() {
    super.initState();
    add(widget.paths);
  }

  @override
  void dispose() {
    pattern.dispose();
    super.dispose();
  }

  void change(String k, Object value) =>
      setState(() => options = options.withValue(k, value));
  Future<void> add(List<String> files) async {
    if (busy || files.isEmpty) return;
    setState(() {
      busy = true;
      stop = false;
      status = 'Checking files';
    });
    try {
      prefs ??= await SharedPreferences.getInstance();
      final initial = inputs.isEmpty;
      for (final path in files) {
        if (!mounted || stop) break;
        if (inputs.length >= 50) {
          errors.add('Choose up to 50 files per batch.');
          break;
        }
        protected.add(path);
        if (inputs.any((s) => CPath.samePath(s.path, path))) continue;
        setState(() => status = 'Inspecting ${CPath.basename(path)}');
        try {
          final s = await inspectSource(path);
          if (inputs.isNotEmpty &&
              (targets.intersection(s.targets).isEmpty ||
                  first.image != s.image ||
                  first.video != s.video ||
                  first.audio != s.audio))
            throw const FormatException('No common conversion in this batch.');
          inputs.add(s);
        } catch (e) {
          errors.add(
            '${CPath.basename(path)} · ${e is FormatException ? e.message : "Unreadable or unsupported file"}',
          );
        }
      }
      if (inputs.isNotEmpty) {
        if (initial && widget.options == null) {
          final wanted = switch (widget.tool) {
            'Convert to PDF' => 'pdf',
            'Extract text' => 'txt',
            'PDF to image' => 'png',
            'Extract audio' =>
              targets.where(sounds.contains).firstOrNull ?? 'm4a',
            'Compress video' || 'Trim video' => 'mp4',
            'Resize image' || 'Compress image' => first.format,
            _ =>
              first.video
                  ? 'mp4'
                  : first.image && first.format == 'jpg'
                  ? 'png'
                  : targets.first,
          };
          options = Settings({
            'target': wanted,
            if (widget.tool == 'Resize image') 'size': '1080p',
            if (wanted == 'ico') 'size': 'Thumbnail',
            if (widget.tool == 'Compress image') 'quality': 70,
          });
        }
        if (!targets.contains(kind)) {
          if (widget.tool == 'Extract audio' && !targets.any(sounds.contains)) {
            errors.add('No supported audio track for extraction.');
            inputs.clear();
          } else {
            errors.add('Requested format unavailable. Check the new target.');
            options = Settings({'target': targets.first});
          }
        }
      }
    } catch (e) {
      if (mounted) _notify(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> choose(bool directory) async {
    try {
      if (!directory) {
        final files = await _choose();
        if (mounted) await add(files);
        return;
      }
      final dir = await destination(
        context,
        folder ?? CPath.androidStorageRoot,
      );
      if (dir == null || !mounted) return;
      await CPath.ensureDestination(dir, localBackend);
      final paths = await Directory(dir)
          .list(followLinks: false)
          .where((e) => e is File && convertible(e.path))
          .take(51)
          .map((e) => e.path)
          .toList();
      if (!mounted) return;
      if (paths.isEmpty) {
        _notify(context, 'No supported files in this folder.');
        return;
      }
      await add(paths);
    } catch (e) {
      if (mounted) _notify(context, e);
    }
  }

  Future<void> preview() async {
    setState(() {
      busy = true;
      status = 'Rendering first image';
    });
    try {
      final s = first;
      final data = await _preview(s, options);
      if (!mounted) return;
      final (w, h) = options.dimensions(s.width, s.height);
      await showDialog<void>(
        context: context,
        builder: (d) => AlertDialog(
          title: const Text('First file preview'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Source · ${_size(s.entry.size)} · ${s.width} × ${s.height}',
                ),
                if (['jpg', 'png', 'webp', 'gif', 'bmp'].contains(s.format))
                  Image.file(
                    File(s.path),
                    height: 150,
                    cacheWidth: 480,
                    errorBuilder: (_, a, b) =>
                        const Text('Source preview unavailable'),
                  ),
                const Divider(),
                Image.memory(
                  data,
                  height: 170,
                  cacheWidth: 480,
                  errorBuilder: (_, a, b) =>
                      const Text('Preview unavailable for this format'),
                ),
                Text(
                  '${kind.toUpperCase()} · $w × $h · ${_size(data.length)}\n${((1 - data.length / s.entry.size) * 100).toStringAsFixed(1)}% reduction',
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d),
              child: const Text('Close'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (mounted) _notify(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> start() async {
    if (busy || !beside && folder == null || inputs.isEmpty) return;
    final manager = OperationManagerScope.read(context);
    setState(() {
      busy = true;
      status = 'Checking output names';
      stop = false;
    });
    try {
      for (final s in inputs) {
        final now = await checkedInput(s.path);
        if (now.modified != s.entry.modified || now.size != s.entry.size)
          throw const FormatException('Source changed. Select again.');
      }
      final batch = await planBatch(
        inputs,
        options,
        folder ?? '',
        pattern.text,
        policy,
        beside: beside,
        protected: protected,
      );
      if (batch.jobs.isEmpty)
        throw const FormatException(
          'All outputs already exist. Choose Keep both or a new pattern.',
        );
      if (!mounted) return;
      final review = [
        beside ? 'Save beside each original' : folder!,
        for (final job in batch.jobs)
          '${job.source.name} → ${beside ? job.output : CPath.basename(job.output)}${job.replace == null ? "" : " · REPLACE"}',
        for (final name in batch.skipped) 'Skip $name',
        ...errors,
      ].join('\n');
      final replace = batch.jobs.any((j) => j.replace != null);
      if (!await _confirm(
            context,
            'Review ${batch.jobs.length} conversion(s)',
            review,
            replace ? 'Replace listed files' : 'Start conversion',
          ) ||
          !mounted)
        return;
      for (final job in batch.jobs) {
        if (stop || !mounted) break;
        try {
          final id = await enqueueConversion(manager, job);
          ids.add(id);
          try {
            await rememberConversion(prefs!, id, job);
          } catch (_) {
            errors.add(
              '${job.source.name} · Queued. History unavailable. Check Operations.',
            );
          }
        } catch (e) {
          errors.add(
            '${job.source.name} · ${e is FormatException ? e.message : "Could not queue file"}',
          );
        }
      }
      started = ids.isNotEmpty;
      if (!started && mounted)
        _notify(context, 'No jobs queued. Review the file messages.');
    } catch (e) {
      if (mounted) _notify(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget menu<T>(
    String label,
    T value,
    Iterable<T> items,
    ValueChanged<T> update,
  ) => Padding(
    padding: const EdgeInsets.only(right: 12, bottom: 6),
    child: DropdownButton<T>(
      value: items.contains(value) ? value : null,
      hint: Text(label),
      items: [
        for (final v in items)
          DropdownMenuItem(value: v, child: Text('$label $v')),
      ],
      onChanged: (v) {
        if (v != null) update(v);
      },
    ),
  );
  Widget toggle(String label, String key) => FilterChip(
    label: Text(label),
    selected: options.flag(key),
    onSelected: (v) => change(key, v),
  );
  Widget number(String label, String key, [int value = 0]) => SizedBox(
    width: 126,
    child: TextFormField(
      key: ValueKey((key, revision)),
      initialValue: '${options.integer(key, value)}',
      keyboardType: TextInputType.number,
      inputFormatters: [
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(6),
      ],
      decoration: InputDecoration(labelText: label),
      onChanged: (s) => change(key, int.tryParse(s) ?? 0),
    ),
  );
  int revision = 0;
  Future<void> presetEdit(String? old, {bool remove = false}) async {
    try {
      final user = presets(prefs!);
      if (remove) {
        user.remove(old);
      } else {
        for (final s in inputs) {
          options.validate(s);
        }
        final name = await askName(
          context,
          old == null ? 'Save settings' : 'Rename preset',
          old ?? '',
        );
        if (name == null) return;
        if (name != old && user.containsKey(name))
          throw const FormatException('Preset name already exists.');
        user[name] = old == null ? options : user.remove(old)!;
      }
      await savePresets(prefs!, user);
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) _notify(context, e);
    }
  }

  Widget presetBar() {
    final user = presets(prefs!);
    return Wrap(
      spacing: 5,
      children: [
        for (final p in {...recommended(targets), ...user}.entries)
          if (targets.contains(p.value.target) &&
              !(first.format == 'pdf' &&
                  p.value.target == 'jpg' &&
                  p.value.values.containsKey('size')))
            ActionChip(
              label: Text(p.key),
              onPressed: () {
                try {
                  for (final s in inputs) {
                    p.value.validate(s);
                  }
                  setState(() {
                    options = p.value;
                    revision++;
                  });
                } catch (e) {
                  _notify(context, e);
                }
              },
            ),
        ActionChip(
          label: const Text('Save preset'),
          onPressed: () => presetEdit(null),
        ),
        if (user.isNotEmpty)
          PopupMenuButton<(String, bool)>(
            tooltip: 'Manage presets',
            onSelected: (p) => presetEdit(p.$1, remove: p.$2),
            itemBuilder: (_) => [
              for (final k in user.keys)
                for (final remove in [false, true])
                  PopupMenuItem(
                    value: (k, remove),
                    child: Text('${remove ? "Delete" : "Rename"} $k'),
                  ),
            ],
          ),
      ],
    );
  }

  Widget settings() {
    final image = first.image && kind != 'pdf',
        video = first.video && movies.contains(kind),
        pcm = first.format == 'wav' && kind == 'wav';
    final transcode =
        (first.audio || first.video) && !pcm && Platform.isWindows;
    final o = options;
    final rows = <Widget>[
      menu(
        'Output',
        kind,
        targets,
        (String v) => setState(() {
          options = Settings({'target': v});
          revision++;
        }),
      ),
      if (image || video && transcode) ...[
        menu('Size', o.size, [
          'Original',
          ...resolutions.keys.where((k) => image || k != 'Thumbnail'),
          'Custom',
          'Percent',
        ], (String s) => change('size', s)),
        if (o.size == 'Custom') ...[
          number('Width', 'width'),
          number('Height', 'height'),
          if (image) toggle('Unlock ratio', 'stretch'),
        ],
        if (o.size == 'Percent') number('Percent', 'percent', 50),
        toggle('Allow enlargement', 'upscale'),
      ],
      if (image) ...[
        menu('Turn ×90°', o.integer('turns'), [
          0,
          1,
          2,
          3,
        ], (int v) => change('turns', v)),
        toggle('Center square', 'square'),
        if (['jpg', 'bmp', 'gif'].contains(kind))
          menu('Background', o.str('background', 'White'), [
            'White',
            'Black',
            'Navy',
          ], (String v) => change('background', v)),
        if (kind == 'webp') toggle('Lossless', 'lossless'),
      ],
      if (kind == 'png' && !first.video)
        menu(
          'PNG level',
          o.integer('level', 6),
          List.generate(10, (i) => i),
          (int v) => change('level', v),
        ),
      if (first.format == 'pdf' && kind != 'txt')
        menu('DPI', o.integer('dpi', 144), [
          72,
          96,
          144,
          200,
          300,
        ], (int v) => change('dpi', v)),
      if (inputs.any((s) => s.frames > 1) && kind != 'txt')
        number(first.image ? 'Frame' : 'Page', 'page', 1),
      if (first.audio || first.video) ...[
        number('Start (s)', 'start'),
        if (kind != 'png') number('End (0 = full)', 'end'),
      ],
      if (video) ...[
        toggle('Remove audio', 'mute'),
        if (transcode) ...[
          menu('FPS', o.integer('fps'), [
            0,
            24,
            25,
            30,
            50,
            60,
          ], (int v) => change('fps', v)),
          number('Video kbps', 'video', 3000),
        ],
      ],
      if (pcm || transcode && kind != 'png' && !(video && o.flag('mute'))) ...[
        if (kind != 'opus' && kind != 'webm')
          menu('Hz', o.integer('rate'), [
            0,
            8000,
            16000,
            22050,
            32000,
            44100,
            48000,
          ], (int v) => change('rate', v)),
        menu('Channels', o.integer('channels'), [
          0,
          1,
          2,
        ], (int v) => change('channels', v)),
        if (!['flac', 'wav'].contains(kind))
          menu('Audio kbps', o.integer('kbps', 128), [
            64,
            96,
            128,
            192,
            256,
            320,
          ], (int v) => change('kbps', v)),
      ],
    ];
    return GlassPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Output settings', style: Vault.heading),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: rows,
          ),
          if (kind == 'jpg' || kind == 'webp' && !o.flag('lossless'))
            Wrap(
              spacing: 6,
              children: [
                for (final entry in {
                  'Maximum': 100,
                  'Balanced': 85,
                  'Small': 60,
                }.entries)
                  ActionChip(
                    label: Text(entry.key),
                    onPressed: () => change('quality', entry.value),
                  ),
              ],
            ),
          if (kind == 'jpg' || kind == 'webp' && !o.flag('lossless'))
            Row(
              children: [
                Text('Quality ${o.quality}'),
                Expanded(
                  child: Slider(
                    value: o.quality.toDouble(),
                    min: 1,
                    max: 100,
                    divisions: 99,
                    onChanged: (v) => change('quality', v.round()),
                  ),
                ),
              ],
            ),
          if (video && transcode) ...[
            Text(
              'Output bounds · ${dimensions()} · ${kind == "mp4" ? "H.264" : "VP9"}',
              style: Vault.caption,
            ),
            Wrap(
              spacing: 6,
              children: [
                for (final e in {
                  'High quality': 8000,
                  'Balanced': 3000,
                  'Small file': 900,
                }.entries)
                  ActionChip(
                    label: Text(e.key),
                    onPressed: () => setState(() {
                      options = options.withValue('video', e.value);
                      revision++;
                    }),
                  ),
              ],
            ),
          ],
          if (image) ...[
            const Text(
              'Photo metadata is removed. JPEG, BMP and GIF flatten transparency. GIF uses a reduced palette.',
              style: Vault.caption,
            ),
            if (inputs.any((s) => s.frames > 1))
              const Text(
                'Only the selected animation frame will be exported.',
                style: TextStyle(color: Vault.warning),
              ),
            TextButton.icon(
              onPressed: preview,
              icon: const Icon(Icons.compare),
              label: Text('Compare first image · ${dimensions()}'),
            ),
          ],
          if (first.format == 'pdf' && kind != 'txt')
            const Text('One selected page per PDF.', style: Vault.caption),
          if (kind == 'txt')
            const Text(
              'Text only. Layout, images and scanned pages may be missing. No OCR.',
              style: Vault.caption,
            ),
          if (first.format == 'md')
            const Text(
              'Markdown syntax is kept as literal text.',
              style: Vault.caption,
            ),
          if (first.audio || first.video)
            Text(
              '${pcm
                  ? "Local PCM 16-bit"
                  : transcode
                  ? "FFmpeg · ${encoders[kind]} · software encoding"
                  : "Android stream copy · trim may start at an earlier keyframe"}. First applicable tracks only. 0 keeps source rate or channels. Metadata may be removed. Re-encoding can reduce quality.',
              style: Vault.caption,
            ),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: const Text('Presets'),
            children: [presetBar()],
          ),
        ],
      ),
    );
  }

  String dimensions() {
    try {
      final (w, h) = options.dimensions(first.width, first.height);
      return '$w × $h';
    } catch (_) {
      return 'check size';
    }
  }

  Widget fileList() => GlassPanel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          children: [
            TextButton.icon(
              onPressed: () => choose(false),
              icon: const Icon(Icons.add),
              label: const Text('Add files'),
            ),
            TextButton.icon(
              onPressed: () => choose(true),
              icon: const Icon(Icons.folder_open),
              label: const Text('From folder'),
            ),
          ],
        ),
        for (final s in inputs)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text(
              '${s.format.toUpperCase()} · ${_size(s.entry.size)}${s.seconds > 0 ? " · ${s.seconds.toStringAsFixed(1)} s" : ""}\n${s.details}',
            ),
            trailing: IconButton(
              tooltip: 'Remove',
              onPressed: () => setState(() => inputs.remove(s)),
              icon: const Icon(Icons.close),
            ),
          ),
        if (inputs.isEmpty) const Text('No compatible files selected.'),
      ],
    ),
  );
  Widget output() => GlassPanel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Save copies', style: Vault.heading),
        TextField(
          controller: pattern,
          decoration: InputDecoration(
            labelText: 'Name pattern · .$kind',
            helperText: '{name} original · {n} sequence',
          ),
        ),
        Wrap(
          spacing: 8,
          children: [
            for (final s in [
              '{name}',
              '{name}-small',
              '{n}-{name}',
              'Photo-{n}',
            ])
              ActionChip(label: Text(s), onPressed: () => pattern.text = s),
          ],
        ),
        menu(
          'Conflict',
          policy.name,
          Collision.values.map((v) => v.name),
          (String v) => setState(() => policy = Collision.values.byName(v)),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Save beside each original'),
          subtitle: const Text('Keep the existing folder structure'),
          value: beside,
          onChanged: (v) => setState(() => beside = v),
        ),
        if (!beside)
          TextButton.icon(
            onPressed: () async {
              try {
                final path = await destination(
                  context,
                  folder ?? CPath.androidStorageRoot,
                );
                if (path != null && mounted) setState(() => folder = path);
              } catch (e) {
                if (mounted) _notify(context, e);
              }
            },
            icon: const Icon(Icons.folder_outlined),
            label: Text(folder ?? 'Choose destination'),
          ),
        FilledButton.icon(
          onPressed: !beside && folder == null ? null : start,
          icon: const Icon(Icons.arrow_forward),
          label: Text('Review ${inputs.length} file(s)'),
        ),
      ],
    ),
  );
  Widget tracking() {
    final manager = OperationManagerScope.of(context);
    final states = ids
        .map(manager.operationById)
        .whereType<OperationSnapshot>()
        .toList();
    final completed = states.where((e) => e.isTerminal).length;
    return GlassPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$completed of ${ids.length} finished', style: Vault.heading),
          LinearProgressIndicator(value: completed / ids.length),
          if (completed < ids.length)
            TextButton(
              onPressed: () {
                for (final e in states) {
                  if (e.canCancel) manager.cancel(e.request.id);
                }
              },
              child: const Text('Cancel unfinished'),
            ),
          for (final s in states)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(s.request.items.first.name),
              subtitle: Text(
                '${s.status.name} · ${s.result?.failures.firstOrNull?.message ?? s.errorMessage ?? s.progress.currentItem ?? (s.status == OperationStatus.completed ? _size(s.progress.processedBytes) : "")}',
              ),
              trailing: s.canCancel
                  ? IconButton(
                      tooltip: 'Cancel',
                      icon: const Icon(Icons.close),
                      onPressed: () => manager.cancel(s.request.id),
                    )
                  : null,
            ),
          const Text(
            'Review results and retry from Recent conversions.',
            style: Vault.caption,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: Scaffold(
      appBar: AppBar(title: Text(widget.tool)),
      body: SafeArea(
        child: DropTarget(
          enable: !busy && !started,
          onDragDone: (event) => add(event.files.map((e) => e.path).toList()),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (errors.isNotEmpty)
                GlassPanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final e in errors)
                        Text(e, style: const TextStyle(color: Vault.warning)),
                    ],
                  ),
                ),
              if (busy) ...[
                const LinearProgressIndicator(),
                Text(status),
                if (status.startsWith('Inspecting'))
                  TextButton(
                    onPressed: () => stop = true,
                    child: const Text('Stop adding files'),
                  ),
              ] else if (started)
                tracking()
              else
                LayoutBuilder(
                  builder: (c, b) {
                    final controls = Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (inputs.isNotEmpty) ...[
                          settings(),
                          const SizedBox(height: 12),
                          output(),
                        ],
                      ],
                    );
                    return b.maxWidth >= 800
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: fileList()),
                              const SizedBox(width: 16),
                              Expanded(child: controls),
                            ],
                          )
                        : Column(
                            children: [
                              fileList(),
                              const SizedBox(height: 12),
                              controls,
                            ],
                          );
                  },
                ),
            ],
          ),
        ),
      ),
    ),
  );
}
