part of 'studio.dart';

Future<bool> _export(BuildContext c, String? folder, String base, String ext,
    List<String> sources, int count, Producer generate,
    {List<int>? pageCounts}) async {
  try {
    final manager = OperationManagerScope.read(c);
    var directory = folder;
    var filename = '$base.$ext';
    final accept = await showDialog<bool>(
        context: c,
        builder: (d) => StatefulBuilder(
            builder: (d, update) => AlertDialog(
                    title: Text(
                        count == 1 ? 'Save as' : 'Save $count numbered files'),
                    content: SingleChildScrollView(
                        child:
                            Column(mainAxisSize: MainAxisSize.min, children: [
                      TextFormField(
                          initialValue: filename,
                          onChanged: (v) => filename = v,
                          decoration:
                              InputDecoration(labelText: 'Filename (.$ext)')),
                      TextButton.icon(
                          onPressed: () async {
                            final pick = await destination(
                                d, directory ?? Paths.androidStorageRoot);
                            if (d.mounted && pick != null)
                              update(() => directory = pick);
                          },
                          icon: const Icon(Icons.folder_open),
                          label: Text(directory ?? 'Choose destination'))
                    ])),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(d),
                          child: const Text('Cancel')),
                      FilledButton(
                          onPressed: directory == null
                              ? null
                              : () => Navigator.pop(d, true),
                          child: const Text('Continue'))
                    ])));
    if (accept != true || !c.mounted) return false;
    final dest = directory!;
    if (!filename.contains('.')) filename = '$filename.$ext';
    if (_ext(filename) != ext ||
        filename.length <= ext.length + 1 ||
        filename.length > 200 ||
        filename.toLowerCase().startsWith('.sv-'))
      throw FormatException('Enter a valid .$ext filename.');
    Paths.validateName(filename);
    await Paths.ensureDestination(dest, localBackend);
    final targets = <String>[];
    Entry? replace;
    for (var i = 0; i < count; i++) {
      final name = count == 1
          ? filename
          : '${filename.substring(0, filename.length - ext.length - 1)}-${(i + 1).toString().padLeft(3, "0")}.$ext';
      var path = Paths.join(dest, name);
      if (await FileSystemEntity.type(path, followLinks: false) !=
          FileSystemEntityType.notFound) {
        final original = sources.any((s) => Paths.samePath(s, path));
        if (count == 1) {
          final old = await Entry.read(path);
          if (!c.mounted) return false;
          final result = await showDialog<String>(
              context: c,
              builder: (d) => AlertDialog(
                      title: const Text('Filename already exists'),
                      content: Text(original
                          ? 'The original is protected. Save another copy?'
                          : path),
                      actions: [
                        TextButton(
                            onPressed: () => Navigator.pop(d),
                            child: const Text('Cancel')),
                        if (!old.folder && !original)
                          TextButton(
                              onPressed: () => Navigator.pop(d, 'replace'),
                              child: const Text('Replace existing file')),
                        FilledButton(
                            onPressed: () => Navigator.pop(d, 'keep'),
                            child: const Text('Keep both'))
                      ]));
          if (result == null) return false;
          if (result == 'replace') replace = old;
        }
        if (replace == null)
          path = await Paths.findAvailableName(
              destinationFolder: dest, originalName: name, isDirectory: false);
      }
      targets.add(path);
    }
    if (!c.mounted) return false;
    if (count > 1 &&
        !await _confirm(
            c,
            'Confirm output names',
            targets.map(Paths.basename).join('\n'),
            'Save copies')) return false;
    if (!c.mounted) return false;
    final id = await DocumentExecutor.submit(
        manager,
        DocumentPlan(targets, sources, generate,
            pageCounts: pageCounts, replace: replace));
    if (!c.mounted) return false;
    await showDialog<void>(
        context: c,
        barrierDismissible: false,
        builder: (d) => ListenableBuilder(
            listenable: manager,
            builder: (d, child) {
              final snapshot = manager.operationById(id);
              if (snapshot == null || snapshot.isTerminal) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (d.mounted && ModalRoute.of(d)?.isCurrent == true)
                    Navigator.pop(d);
                });
              }
              final p = snapshot?.progress;
              return PopScope(
                  canPop: false,
                  child: AlertDialog(
                      title: Text(snapshot?.status.name ?? 'Export'),
                      content:
                          Column(mainAxisSize: MainAxisSize.min, children: [
                        LinearProgressIndicator(
                            value: (p?.totalBytes ?? 0) > 0
                                ? (p!.processedBytes / p.totalBytes!)
                                    .clamp(0.0, 1.0)
                                    .toDouble()
                                : null),
                        const SizedBox(height: 12),
                        Text(p?.currentItem ?? 'Waiting for Operations'),
                        Text('${p?.elapsed.inSeconds ?? 0} s')
                      ]),
                      actions: [
                        TextButton(
                            onPressed: snapshot?.canCancel == true
                                ? () => manager.cancel(id)
                                : null,
                            child: const Text('Cancel'))
                      ]));
            }));
    final snapshot = manager.operationById(id);
    if (snapshot?.status != OperationStatus.completed ||
        snapshot?.result?.successfulItems != count) {
      if (c.mounted)
        _message(
            c,
            snapshot?.result?.failures.firstOrNull?.message ??
                snapshot?.errorMessage ??
                'Export ${snapshot?.status.name ?? "unavailable"}. Check Operations.');
      return false;
    }
    for (final path in targets) {
      await Paths.ensureSafeEntity(path, localBackend);
      await Entry.read(path);
    }
    try {
      for (final path in targets.take(16).toList().reversed) {
        await _remember(path);
      }
    } catch (_) {/* Recents are independent from verified publication. */}
    if (c.mounted)
      _message(
          c,
          count == 1
              ? 'Saved ${targets.first}'
              : 'Saved $count files in $dest');
    return true;
  } catch (e) {
    if (c.mounted) _message(c, e);
    return false;
  }
}
