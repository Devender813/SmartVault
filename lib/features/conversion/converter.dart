import 'dart:io';
import 'dart:isolate';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:open_filex/open_filex.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../main.dart';
import '../../ui/vault_design.dart';
import '../dashboard/dashboard_service.dart';
import '../operations/operation_models.dart';
import '../workspace/workspace.dart' show Workspace, askName, destination;
import '../workspace/library.dart';
import 'batch.dart';
import 'engine.dart';
import 'media.dart';
import 'model.dart';
import 'pictures.dart';
part 'configure.dart';

Set<String> get _extensions => {
  ...pictures,
  ...aliases.keys,
  ...texts,
  'docx',
  'pptx',
  'pdf',
  'wav',
  if (Platform.isAndroid) ...['mov', 'mp4', 'm4a', 'aac'],
  if (DesktopMedia.enabled) ...{...sounds, ...movies},
};
bool convertible(String path) => _extensions.contains(extension(path));
List<String> convertActions(List<Entry> entries) {
  if (entries.isEmpty || entries.any((e) => e.folder || !convertible(e.path)))
    return [];
  final images = entries.every((e) => pictures.contains(extension(e.path)));
  return [
    entries.length > 1 ? 'Batch convert' : 'Convert file',
    if (images) ...['Compress image', 'Resize image'],
    if (entries.every(
      (e) => [
        'png',
        'jpg',
        'webp',
        'bmp',
        'txt',
        'md',
      ].contains(extension(e.path)),
    ))
      'Convert to PDF',
  ];
}

String _size(int bytes) => DashboardService.formatBytes(bytes);
void _notify(BuildContext c, Object error) {
  if (c.mounted)
    ScaffoldMessenger.of(c).showSnackBar(
      SnackBar(
        content: Text(
          error is FormatException
              ? error.message
              : error is String
              ? error
              : 'Cannot process this file. Check permissions, filename and format.',
        ),
      ),
    );
}

Future<bool> _confirm(
  BuildContext c,
  String title,
  String message,
  String button,
) async =>
    await showDialog<bool>(
      context: c,
      builder: (d) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(child: Text(message)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: Text(button),
          ),
        ],
      ),
    ) ??
    false;
Future<List<String>> _choose([Set<String>? filter]) async {
  final formats = filter ?? _extensions;
  final picker = await FilePicker.platform.pickFiles(
    type: FileType.custom,
    allowedExtensions: [
      ...formats,
      for (final a in aliases.entries)
        if (formats.contains(a.value)) a.key,
    ].toSet().toList(),
    allowMultiple: true,
  );
  return picker?.paths.whereType<String>().toList() ?? [];
}

Future<void> openConverter(
  BuildContext c, {
  List<String> paths = const [],
  String? folder,
  String tool = 'Convert file',
  Settings? settings,
}) async {
  await Navigator.push<void>(
    c,
    MaterialPageRoute(
      builder: (_) => paths.isEmpty
          ? Scaffold(appBar: AppBar(), body: const FileConverter())
          : _Setup(paths, folder, tool, settings),
    ),
  );
}

class FileConverter extends StatefulWidget {
  const FileConverter({super.key});
  @override
  State<FileConverter> createState() => _ConverterState();
}

class _ConverterState extends State<FileConverter> {
  SharedPreferences? prefs;
  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      if (mounted) setState(() => prefs = p);
    });
  }

  Future<void> begin(
    String tool,
    Set<String> allowed, [
    List<String>? paths,
  ]) async {
    try {
      final files = paths ?? await _choose(allowed);
      if (files.isEmpty || !mounted) return;
      await openConverter(context, paths: files, tool: tool);
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) _notify(context, e);
    }
  }

  Future<void> enable() async {
    if (!await _confirm(
      context,
      'Use installed FFmpeg?',
      'Only continue if you trust ffmpeg.exe and ffprobe.exe in ${DesktopMedia.location}. SmartVault will run these local programs for this session. No installer or binary is included.',
      'Check tools',
    ))
      return;
    try {
      await DesktopMedia.enable();
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted)
        _notify(
          context,
          'Compatible FFmpeg and ffprobe were not found in ${DesktopMedia.location}.',
        );
    }
  }

  Widget section(
    String title,
    IconData icon,
    Map<String, Set<String>> actions,
    String note,
  ) => GlassPanel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, color: Vault.highlight),
            const SizedBox(width: 10),
            Expanded(child: Text(title, style: Vault.heading)),
          ],
        ),
        const SizedBox(height: 10),
        Text(note, style: Vault.caption),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 4,
          children: [
            for (final a in actions.entries)
              ActionChip(
                label: Text(a.key),
                onPressed: () => begin(a.key, a.value),
              ),
          ],
        ),
        if (title == 'Video' && Platform.isWindows && !DesktopMedia.enabled)
          TextButton(
            onPressed: enable,
            child: const Text('Check installed FFmpeg'),
          ),
      ],
    ),
  );
  Future<void> historyAction(Receipt r, String action) async {
    try {
      final dir = File(r.output).parent.path;
      if (action == 'Open folder') {
        await CPath.ensureDestination(dir, localBackend);
        if (mounted)
          await Navigator.push<void>(
            context,
            MaterialPageRoute(
              builder: (_) => Scaffold(
                appBar: AppBar(title: const Text('Output folder')),
                body: Workspace(initial: dir),
              ),
            ),
          );
      } else if (action == 'Open output') {
        await CPath.ensureSafeEntity(r.output, localBackend);
        if (!{
          ...pictures,
          ...sounds,
          ...movies,
          'txt',
          'docx',
          'pdf',
        }.contains(extension(r.output)))
          throw const FormatException('Invalid output type.');
        final result = await OpenFilex.open(r.output);
        if (result.type != ResultType.done && mounted)
          _notify(context, result.message);
      } else {
        await openConverter(
          context,
          paths: [r.input],
          folder: dir,
          settings: r.options,
        );
        if (mounted) setState(() {});
      }
    } catch (e) {
      if (mounted) _notify(context, e);
    }
  }

  Widget history(Receipt row, OperationSnapshot? state) {
    final done = state?.status == OperationStatus.completed;
    final bytes = state?.progress.processedBytes ?? 0;
    final start = state?.startedAt, finish = state?.finishedAt;
    final status = state?.status.name ?? 'History unavailable';
    final active = state?.isActive == true;
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      title: Text(CPath.basename(row.output), overflow: TextOverflow.ellipsis),
      subtitle: Text(
        '${CPath.basename(row.input)} · $status${done ? " · ${_size(bytes)}" : ""}',
      ),
      children: [
        if (active) const LinearProgressIndicator(),
        SelectableText(
          '${row.input}\n→ ${row.output}\n${row.format.toUpperCase()} → ${row.options.target.toUpperCase()} · ${_size(row.bytes)}${done ? " → ${_size(bytes)} · ${((1 - bytes / row.bytes) * 100).toStringAsFixed(1)}% reduction" : ""}\n${finish?.toLocal().toString().split(".").first ?? ""} ${start != null && finish != null ? "· ${finish.difference(start).inMilliseconds} ms" : ""}\n${state?.result?.failures.firstOrNull?.message ?? state?.errorMessage ?? state?.progress.currentItem ?? ""}',
        ),
        Wrap(
          children: [
            if (active)
              TextButton(
                onPressed: state?.canCancel == true
                    ? () => OperationManagerScope.read(context).cancel(row.id)
                    : null,
                child: const Text('Cancel'),
              )
            else
              for (final label in [
                if (done) ...['Open output', 'Open folder'],
                done ? 'Reuse settings' : 'Review and retry',
              ])
                TextButton(
                  onPressed: () => historyAction(row, label),
                  child: Text(label),
                ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final manager = OperationManagerScope.of(context);
    final rows = prefs == null ? <Receipt>[] : receipts(prefs!);
    final videos = movies.intersection(_extensions),
        audio = sounds.intersection(_extensions);
    final cards = [
      section('Images', Icons.photo_outlined, {
        for (final tool in [
          'Convert image',
          'Compress image',
          'Resize image',
          'Batch images',
        ])
          tool: pictures,
      }, 'JPEG, PNG, WebP, GIF, TIFF, ICO and BMP'),
      section('Documents', Icons.description_outlined, {
        'Convert document': {...texts, 'docx', 'pptx', 'pdf'},
        'Convert to PDF': {'jpg', 'bmp', 'png', 'webp', ...texts},
        'PDF to image': {'pdf'},
        'Extract text': {'pdf', 'pptx', 'docx', 'md'},
      }, 'Render one PDF page or extract existing text. No OCR.'),
      section(
        'Audio',
        Icons.graphic_eq,
        {'Convert audio': audio, 'Trim audio': audio},
        '16-bit PCM WAV · resample, trim or mix channels${DesktopMedia.enabled ? " · FFmpeg enabled" : ""}',
      ),
      section(
        'Video',
        Icons.movie_outlined,
        {
          if (videos.isNotEmpty) ...{
            'Convert video': videos,
            'Trim video': videos,
            'Extract audio': videos,
            if (DesktopMedia.enabled &&
                DesktopMedia.writable.intersection({'mp4', 'webm'}).isNotEmpty)
              'Compress video': videos,
          },
        },
        Platform.isAndroid
            ? 'Copy compatible AVC and AAC tracks without re-encoding.'
            : DesktopMedia.enabled
            ? 'Local FFmpeg · targets depend on installed encoders.'
            : 'Optional local FFmpeg is required for video and additional audio formats.',
      ),
    ];
    return SafeArea(
      child: DropTarget(
        onDragDone: (event) => begin(
          'Batch convert',
          _extensions,
          event.files.map((e) => e.path).toList(),
        ),
        child: ListView(
          padding: const EdgeInsets.all(18),
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'File Converter',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                FilledButton.icon(
                  onPressed: () => begin('Batch convert', _extensions),
                  icon: const Icon(Icons.add),
                  label: const Text('Choose files'),
                ),
              ],
            ),
            Text(
              Platform.isWindows
                  ? 'Drop local files here or choose a tool.'
                  : 'Choose files from accessible storage.',
              style: Vault.caption,
            ),
            const SizedBox(height: 18),
            LayoutBuilder(
              builder: (c, b) => Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final card in cards)
                    SizedBox(
                      width: b.maxWidth >= 680
                          ? (b.maxWidth - 12) / 2
                          : b.maxWidth,
                      child: card,
                    ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            GlassPanel(
              child: Column(
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text('Recent conversions', style: Vault.heading),
                      ),
                      if (rows.isNotEmpty)
                        TextButton(
                          onPressed: () async {
                            if (await _confirm(
                              context,
                              'Clear conversion details?',
                              'Outputs and the Operations log will remain.',
                              'Clear',
                            )) {
                              await prefs!.remove(historyKey);
                              if (mounted) setState(() {});
                            }
                          },
                          child: const Text('Clear'),
                        ),
                    ],
                  ),
                  if (rows.isEmpty)
                    const Text(
                      'Your conversions will appear here.',
                      style: Vault.caption,
                    ),
                  for (final r in rows) history(r, manager.operationById(r.id)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
