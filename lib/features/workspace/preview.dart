import '../studio/studio.dart';

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:open_filex/open_filex.dart';

import '../../ui/vault_design.dart';
import '../../ui/file_glyph.dart';
import '../dashboard/dashboard_service.dart';
import 'library.dart';
import '../operations/operation_path_utils.dart';

const imageTypes = {'png', 'jpg', 'jpeg', 'webp', 'bmp', 'gif'};
const textTypes = {
  'txt',
  'md',
  'json',
  'xml',
  'css',
  'html',
  'js',
  'ts',
  'dart',
  'py',
  'java',
  'kt',
  'c',
  'cpp',
  'h',
  'rs',
  'yaml',
  'csv',
  'log',
  'ini',
  'sh',
  'ps1',
};

class Preview extends StatefulWidget {
  final Entry entry;
  final bool temporary;
  const Preview(this.entry, {super.key, this.temporary = false});
  @override
  State<Preview> createState() => _PreviewState();
}

class _PreviewState extends State<Preview> {
  late final info = _read();
  Future<Widget> _read() async {
    final e = widget.entry;
    if (!widget.temporary)
      await OperationPathUtils.ensureSafeEntity(e.path, localBackend);
    final stat = await FileStat.stat(e.path);
    if (e.folder) {
      final totals = await measure([e], stop: () => !mounted);
      return Text(
        '${totals.items} items · ${DashboardService.formatBytes(totals.bytes)}',
      );
    }
    final file = File(e.path);
    if (textTypes.contains(e.extension)) {
      final stream = await file.open();
      try {
        final bytes = await stream.read(128 * 1024);
        return SelectableText(
          utf8.decode(bytes, allowMalformed: true) +
              (stat.size > bytes.length ? '\n… First 128 KiB only' : ''),
          style: const TextStyle(fontFamily: 'monospace'),
        );
      } finally {
        await stream.close();
      }
    }
    if (imageTypes.contains(e.extension) && stat.size <= 24 * 1024 * 1024) {
      final buffer = await ui.ImmutableBuffer.fromFilePath(e.path);
      try {
        final descriptor = await ui.ImageDescriptor.encoded(buffer);
        try {
          final w = descriptor.width, h = descriptor.height;
          if (w * h > 64000000)
            return Text('$w × $h · Image exceeds preview limit');
          return Column(
            children: [
              Text('$w × $h pixels'),
              SizedBox(
                height: 360,
                child: InteractiveViewer(
                  maxScale: 8,
                  child: Image.file(
                    file,
                    fit: BoxFit.contain,
                    cacheWidth: w > 1600 ? 1600 : null,
                  ),
                ),
              ),
            ],
          );
        } finally {
          descriptor.dispose();
        }
      } finally {
        buffer.dispose();
      }
    }
    return const Text('Inline preview unavailable for this format or size.');
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.entry;
    return Scaffold(
      appBar: AppBar(title: Text(e.name)),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          GlassPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FileGlyph(e.name, folder: e.folder),
                const SizedBox(height: 12),
                SelectableText(
                  e.folder
                      ? 'Folder'
                      : '${e.extension.toUpperCase()} file · ${DashboardService.formatBytes(e.size)}',
                ),
                if (widget.temporary)
                  const Text('Temporary ZIP preview', style: Vault.caption)
                else
                  Text('Modified ${e.modified}', style: Vault.caption),
                if (!widget.temporary) ...[
                  SelectableText(e.path),
                  if (!e.folder && studioSupports(e.path))
                    TextButton(
                      onPressed: () => openStudio(
                        context,
                        paths: [e.path],
                        folder: File(e.path).parent.path,
                      ),
                      child: const Text('Document Studio'),
                    ),
                  TextButton.icon(
                    onPressed: () =>
                        Clipboard.setData(ClipboardData(text: e.path)),
                    icon: const Icon(Icons.copy),
                    label: const Text('Copy path'),
                  ),
                ],
                if (!widget.temporary)
                  FutureBuilder<FileStat>(
                    future: FileStat.stat(e.path),
                    builder: (_, s) => Text(s.data?.modeString() ?? ''),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          GlassPanel(
            child: FutureBuilder<Widget>(
              future: info,
              builder: (_, s) => s.hasError
                  ? const Text(
                      'Preview unavailable. Check access or file integrity.',
                    )
                  : s.data ?? const LinearProgressIndicator(),
            ),
          ),
          if (!e.folder &&
              !widget.temporary &&
              !{
                'exe',
                'pif',
                'reg',
                'wsf',
                'msix',
                'hta',
                'msc',
                'cpl',
                'dll',
                'py',
                'psm1',
                'jse',
                'vb',
                'vbe',
                'wsh',
                'msp',
                'gadget',
                'application',
                'appref-ms',
                'scf',
                'inf',
                'chm',
                'sct',
                'command',
                'bash',
                'pl',
                'rb',
                'com',
                'bat',
                'cmd',
                'msi',
                'scr',
                'lnk',
                'ps1',
                'vbs',
                'sh',
                'js',
                'jar',
                'apk',
                'url',
              }.contains(e.extension))
            TextButton.icon(
              onPressed: () async {
                try {
                  await OperationPathUtils.ensureSafeEntity(
                    e.path,
                    localBackend,
                  );
                  final result = await OpenFilex.open(e.path);
                  if (result.type != ResultType.done)
                    throw StateError(result.message);
                } catch (error) {
                  if (context.mounted)
                    ScaffoldMessenger.of(context)
                        .showSnackBar(SnackBar(content: Text('$error')));
                }
              },
              icon: const Icon(Icons.open_in_new),
              label: const Text('Open externally'),
            ),
        ],
      ),
    );
  }
}

Future<void> preview(BuildContext context, Entry e, {bool temporary = false}) {
  final page = Preview(e, temporary: temporary);
  if (Platform.isWindows)
    return showDialog<void>(
      context: context,
      animationStyle: VaultMotion.style(context, VaultMotion.page),
      builder: (_) =>
          Dialog(child: SizedBox(width: 760, height: 640, child: page)),
    );
  return Navigator.of(context)
      .push<void>(MaterialPageRoute(builder: (_) => page));
}
