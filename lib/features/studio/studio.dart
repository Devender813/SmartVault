import '../conversion/converter.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../main.dart';
import '../../ui/vault_design.dart';
import '../dashboard/dashboard_service.dart';
import '../operations/operation_models.dart';
import '../operations/operation_executor.dart'
    show OperationValidationException;
import '../operations/operation_path_utils.dart';
import '../workspace/library.dart';
import '../workspace/workspace.dart' show destination, askName, Workspace;
import 'document_job.dart';
import 'formats.dart';
import 'office.dart';
part 'reader.dart';
part 'composer.dart';
part 'pages.dart';
part 'editors.dart';
part 'save.dart';

typedef Paths = OperationPathUtils;
const studioImages = ['jpg', 'jpeg', 'png', 'webp', 'bmp'];
const _formats = ['pdf', 'txt', 'docx', 'pptx'];
String _ext(String path) => path.split('.').last.toLowerCase();
bool studioSupports(String path) => _formats.contains(_ext(path));
String _size(int n) => DashboardService.formatBytes(n);
void _message(BuildContext c, Object error) {
  if (c.mounted)
    ScaffoldMessenger.of(c).showSnackBar(
      SnackBar(
        content: Text(
          error is OperationValidationException
              ? error.message
              : error is PdfPasswordException
              ? 'Password entry cancelled or incorrect.'
              : error is FormatException
              ? error.message
              : error is String
              ? error
              : 'Could not complete this action. Check the file, permissions and available space.',
        ),
      ),
    );
}

Future<T?> _push<T>(BuildContext c, Widget child) async {
  final route = MaterialPageRoute<T>(builder: (_) => child);
  final result = await Navigator.of(c).push<T>(route);
  await route.completed;
  return result;
}

Future<bool> _confirm(
  BuildContext c,
  String title,
  String details,
  String ok,
) async =>
    await showDialog<bool>(
      context: c,
      builder: (d) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(child: Text(details)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: Text(ok),
          ),
        ],
      ),
    ) ??
    false;
Future<Entry> _input(String path, {int mb = 100}) async {
  if (Platform.isAndroid &&
      path.startsWith('${(await getTemporaryDirectory()).path}/')) {
    if (await File(path).resolveSymbolicLinks() != path)
      throw const FormatException('Linked files are unsupported.');
  } else {
    await Paths.ensureSafeEntity(path, localBackend);
  }
  final e = await Entry.read(path);
  if (e.folder || e.size > mb * 1048576)
    throw FormatException('Choose a file up to $mb MB.');
  return e;
}

Future<List<String>> _pick(
  BuildContext context,
  List<String> extensions, {
  bool many = false,
}) async {
  try {
    final r = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: extensions,
      allowMultiple: many,
    );
    if (r == null) return [];
    final paths = <String>[];
    for (final f in r.files) {
      if (f.path == null || !extensions.contains(_ext(f.path!)))
        throw FormatException('Choose ${extensions.join(", ")} files.');
      paths.add((await _input(f.path!)).path);
    }
    return paths;
  } catch (e) {
    if (context.mounted) _message(context, e);
    return [];
  }
}

Future<void> _remember(String path) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setStringList(
    'studio.recent',
    [
      path,
      ...?prefs.getStringList('studio.recent')?.where((x) => x != path),
    ].take(16).toList(),
  );
}

Future<void> openStudio(
  BuildContext c, {
  List<String> paths = const [],
  String? folder,
}) async {
  try {
    if (paths.isEmpty) {
      await _push<void>(
        c,
        Scaffold(
          appBar: AppBar(title: const Text('New document')),
          body: DocumentStudio(folder: folder),
        ),
      );
      return;
    }
    final first = await _input(paths.first);
    if (first.extension == 'pdf' && paths.any((path) => _ext(path) != 'pdf'))
      throw const FormatException('Select only PDFs.');
    if (!c.mounted) return;
    if (studioImages.contains(first.extension)) {
      await _push<void>(c, _Composer('Images to PDF', folder, paths));
      return;
    }
    if (paths.length > 1) {
      await _push<void>(c, _Pages('Merge PDF', folder, paths));
      return;
    }
    if (first.extension == 'pdf') {
      await _readPdf(c, first);
    } else if (first.extension == 'txt') {
      final data = await readText(first.path);
      if (c.mounted)
        await _push<void>(
          c,
          _Editor('txt', folder, first.path, [
            {'text': data},
          ]),
        );
    } else if (['docx', 'pptx'].contains(first.extension)) {
      await _officeOpen(c, first, folder);
    } else {
      return;
    }
    await _remember(first.path);
  } catch (e) {
    if (c.mounted) _message(c, e);
  }
}

class DocumentStudio extends StatefulWidget {
  const DocumentStudio({super.key, this.folder});
  final String? folder;
  @override
  State<DocumentStudio> createState() => _StudioState();
}

class _StudioState extends State<DocumentStudio> {
  late Future<List<Entry>> recent = _recent();
  Future<List<Entry>> _recent() async {
    final prefs = await SharedPreferences.getInstance();
    final result = <Entry>[];
    for (final path in prefs.getStringList('studio.recent') ?? <String>[]) {
      try {
        result.add(await _input(path));
      } catch (_) {
        continue;
      }
    }
    return result;
  }

  Future<void> launch(String action) async {
    try {
      final folder = widget.folder;
      if (action == 'Open') {
        final paths = await _pick(context, _formats);
        if (paths.isNotEmpty && mounted)
          await openStudio(context, paths: paths, folder: folder);
      } else if (_create.containsKey(action)) {
        final ext = {
          'Word document': 'docx',
          'Presentation': 'pptx',
          'Plain text': 'txt',
        }[action];
        if (ext == null) {
          await _push<void>(context, _Composer(action, folder, const []));
        } else {
          await _newEditor(context, ext, folder);
        }
      } else {
        final files = await _pick(context, [
          'pdf',
        ], many: action == 'Merge PDF');
        if (mounted && files.isNotEmpty) {
          if (action == 'Remove password') {
            final e = await _input(files.first);
            if (mounted)
              await _readPdf(context, e, unlock: true, folder: folder);
          } else {
            await _push<void>(context, _Pages(action, folder, files));
          }
        }
      }
    } catch (e) {
      if (mounted) _message(context, e);
    }
    if (mounted) setState(() => recent = _recent());
  }

  static const _create = {
    'Blank PDF': Icons.note_add_outlined,
    'Images to PDF': Icons.collections_outlined,
    'Text to PDF': Icons.text_fields,
    'Word document': Icons.article_outlined,
    'Presentation': Icons.slideshow,
    'Plain text': Icons.notes,
  };
  static const _tools = {
    'Remove password': Icons.lock_open_outlined,
    'Merge PDF': Icons.merge,
    'Split PDF': Icons.call_split,
    'Organize pages': Icons.grid_view,
    'Rotate pages': Icons.rotate_right,
    'Extract pages': Icons.filter_none,
    'Compress PDF': Icons.compress,
    'Watermark': Icons.water_drop_outlined,
  };
  Widget section(String title, Map<String, IconData> items) => Padding(
    padding: const EdgeInsets.only(bottom: 22),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (c, b) {
            final count = (b.maxWidth / 164).floor().clamp(1, 5);
            return Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final e in items.entries)
                  SizedBox(
                    width: (b.maxWidth + 10) / count - 10,
                    child: GlassPanel(
                      padding: EdgeInsets.zero,
                      child: TextButton(
                        onPressed: () => launch(e.key),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 9),
                          child: Column(
                            children: [
                              Icon(
                                e.value,
                                size: 28,
                                color: const Color(0xff83baff),
                              ),
                              const SizedBox(height: 8),
                              Text(e.key, textAlign: TextAlign.center),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    ),
  );
  @override
  Widget build(BuildContext context) => SafeArea(
    child: ListView(
      padding: const EdgeInsets.all(18),
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'Document Studio',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            FilledButton.icon(
              onPressed: () => launch('Open'),
              icon: const Icon(Icons.folder_open),
              label: const Text('Open'),
            ),
          ],
        ),
        const SizedBox(height: 20),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => openConverter(context),
            icon: const Icon(Icons.transform),
            label: const Text('File Converter'),
          ),
        ),
        section('Create', _create),
        section('PDF tools', _tools),
        const Text(
          'Removing a password requires full permissions. Adding PDF protection and annotations is unavailable.',
        ),
        const SizedBox(height: 20),
        GlassPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Recent documents',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              FutureBuilder<List<Entry>>(
                future: recent,
                builder: (c, s) => s.data?.isNotEmpty != true
                    ? const Padding(
                        padding: EdgeInsets.symmetric(vertical: 18),
                        child: Text(
                          'Open or export a document to see it here.',
                        ),
                      )
                    : Column(
                        children: [
                          for (final e in s.data!)
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: e.extension == 'pdf'
                                  ? _RecentCover(
                                      e,
                                      key: ValueKey((e.path, e.modified)),
                                    )
                                  : const Icon(Icons.description_outlined),
                              title: Text(
                                e.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                '${e.extension.toUpperCase()} · ${_size(e.size)} · ${e.modified.toLocal().toString().split(".").first}',
                              ),
                              onTap: () => openStudio(
                                c,
                                paths: [e.path],
                                folder: widget.folder,
                              ),
                              trailing: PopupMenuButton<String>(
                                onSelected: (v) async {
                                  if (v == 'Convert file') {
                                    await openConverter(
                                      c,
                                      paths: [e.path],
                                      folder: widget.folder,
                                    );
                                    return;
                                  }
                                  if (v == 'Open externally') {
                                    await _external(c, e.path);
                                    return;
                                  }
                                  final parent = File(e.path).parent.path;
                                  try {
                                    await Paths.ensureDestination(
                                      parent,
                                      localBackend,
                                    );
                                    if (c.mounted)
                                      await _push<void>(
                                        c,
                                        Scaffold(
                                          appBar: AppBar(
                                            title: const Text('Workspace'),
                                          ),
                                          body: Workspace(initial: parent),
                                        ),
                                      );
                                  } catch (_) {
                                    if (c.mounted)
                                      _message(
                                        c,
                                        'This folder is private to the file picker.',
                                      );
                                  }
                                },
                                itemBuilder: (_) => [
                                  for (final v in [
                                    'Convert file',
                                    'Open folder',
                                    'Open externally',
                                  ])
                                    PopupMenuItem(value: v, child: Text(v)),
                                ],
                              ),
                            ),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

Future<void> _external(BuildContext c, String path) async {
  try {
    await _input(path);
    final r = await OpenFilex.open(path);
    if (c.mounted && r.type != ResultType.done) _message(c, r.message);
  } catch (e) {
    if (c.mounted) _message(c, e);
  }
}

Widget _button(String label, IconData icon, VoidCallback? tap) =>
    IconButton(tooltip: label, onPressed: tap, icon: Icon(icon));
Widget _choice<T>(
  String label,
  T value,
  Iterable<T> values,
  ValueChanged<T> update,
) => Padding(
  padding: const EdgeInsets.all(4),
  child: DropdownButton<T>(
    value: value,
    hint: Text(label),
    items: [
      for (final v in values)
        DropdownMenuItem(value: v, child: Text('$label $v')),
    ],
    onChanged: (v) {
      if (v != null) update(v);
    },
  ),
);
Widget _field(
  String label,
  TextEditingController controller, {
  int lines = 1,
}) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 6),
  child: TextField(
    controller: controller,
    minLines: lines,
    maxLines: lines == 1 ? 1 : null,
    decoration: InputDecoration(
      labelText: label,
      border: const OutlineInputBorder(),
    ),
  ),
);

class _RecentCover extends StatefulWidget {
  const _RecentCover(this.entry, {super.key});
  final Entry entry;
  @override
  State<_RecentCover> createState() => _RecentCoverState();
}

class _RecentCoverState extends State<_RecentCover> {
  static Future<void> queue = Future.value();
  Uint8List? cover;
  @override
  void initState() {
    super.initState();
    queue = queue.then((_) async {
      if (!mounted || widget.entry.size > 12 * 1048576) return;
      try {
        await pdfrxFlutterInitialize();
        if (!mounted) return;
        final entry = await _input(widget.entry.path, mb: 12);
        final doc = await PdfDocument.openFile(
          entry.path,
          useProgressiveLoading: true,
        );
        try {
          if (!mounted || doc.isEncrypted || doc.pages.isEmpty) return;
          final page = doc.pages.first;
          final scale = 120 / math.max(page.width, page.height);
          final bitmap = await page.render(
            fullWidth: page.width * scale,
            fullHeight: page.height * scale,
            backgroundColor: 0xffffffff,
          );
          if (bitmap == null) return;
          try {
            final bytes = await _jpeg(
              bitmap.pixels,
              bitmap.width,
              bitmap.height,
              78,
            );
            if (mounted) setState(() => cover = bytes);
          } finally {
            bitmap.dispose();
          }
        } finally {
          await doc.dispose();
        }
      } catch (_) {
        /* Keep the file icon for protected or unavailable PDFs. */
      }
    });
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 38,
    height: 48,
    child: cover == null
        ? const Icon(Icons.picture_as_pdf)
        : Image.memory(cover!),
  );
}
