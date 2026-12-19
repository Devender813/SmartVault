import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../ui/vault_design.dart';
import '../files/platform_storage_service.dart';
import '../workspace/workspace.dart';
import 'finder.dart';
import 'review.dart';
import 'scan_job.dart';

class ScanSetup extends StatefulWidget {
  const ScanSetup({super.key});
  @override
  State<ScanSetup> createState() => _ScanSetupState();
}

class _ScanSetupState extends State<ScanSetup> {
  final roots = <String>{}, exclude = <String>{}, kinds = {...categories};
  String mode = 'Quick scan', minimum = '0';
  bool hidden = false, busy = false;
  String get start => Platform.isAndroid
      ? PathRules.androidStorageRoot
      : Platform.environment['USERPROFILE'] ?? Directory.current.path;
  Future<void> pick(bool excluded) async {
    try {
      final path = await destination(context, start);
      if (!mounted || path == null) return;
      await checkPath(path, root: true);
      if (!mounted) return;
      setState(() {
        if (excluded) {
          exclude.add(path);
        } else {
          if (mode != 'Multiple folders') roots.clear();
          roots.add(path);
        }
      });
    } catch (e) {
      if (mounted) inform(context, e);
    }
  }

  Future<void> begin() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final size = int.tryParse(minimum);
      if (size == null || size < 0 || size > 8796093022207 || kinds.isEmpty)
        throw StateError(
          'Enter a valid minimum and choose at least one category.',
        );
      final paths = <String>[...roots];
      if (mode == 'Quick scan') {
        if (Platform.isAndroid) {
          for (final name in [
            'Download',
            'DCIM',
            'Pictures',
            'Documents',
            'Movies',
            'Music',
          ]) {
            final path = PathRules.join(start, name);
            if (await Directory(path).exists()) paths.add(path);
          }
        } else {
          paths.addAll(
            (await PlatformStorageService.getQuickAccessLocations()).map(
              (e) => e.path,
            ),
          );
        }
      } else if (mode == 'Full storage') {
        if (Platform.isAndroid) {
          paths.add(start);
        } else if (paths.isNotEmpty) {
          final root = Directory(paths.single).absolute.path.substring(0, 3);
          if (!PathRules.samePath(paths.single, root))
            throw StateError(
              'Select the drive root to authorize a full drive scan.',
            );
        }
      }
      if (paths.isEmpty)
        throw StateError('Select an accessible scan location first.');
      if (mounted)
        Navigator.pop(
          context,
          ScanOptions(
            paths,
            mode: mode,
            minimum: size * 1024 * 1024,
            hidden: hidden,
            exclude: exclude,
            include: kinds,
          ),
        );
    } catch (e) {
      if (mounted) inform(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('New scan')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        GlassPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DropdownButton<String>(
                isExpanded: true,
                value: mode,
                items: [
                  for (final name in [
                    'Quick scan',
                    'Full storage',
                    'Selected folder',
                    'Multiple folders',
                  ])
                    DropdownMenuItem(value: name, child: Text(name)),
                ],
                onChanged: (v) => setState(() {
                  mode = v!;
                  roots.clear();
                }),
              ),
              Text(switch (mode) {
                'Quick scan' => 'Common media, document and download folders. Best for a first scan.',
                'Full storage' =>
                  Platform.isAndroid
                      ? 'Accessible internal shared storage. This can use significant battery.'
                      : 'Select the root of one drive. All accessible folders on that drive will be checked.',
                _ => 'Only accessible files below your chosen folders will be checked.',
              }, style: Vault.caption),
              if (mode != 'Quick scan' &&
                  !(mode == 'Full storage' && Platform.isAndroid))
                TextButton.icon(
                  onPressed: () => pick(false),
                  icon: const Icon(Icons.create_new_folder_outlined),
                  label: const Text('Choose location'),
                ),
              for (final path in roots)
                ListTile(
                  title: Text(path),
                  trailing: IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => setState(() => roots.remove(path)),
                  ),
                ),
              TextButton(
                onPressed: () => pick(true),
                child: const Text('Exclude folder'),
              ),
              for (final path in exclude)
                ListTile(
                  title: Text(path),
                  trailing: IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => setState(() => exclude.remove(path)),
                  ),
                ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Include dotfiles'),
                value: hidden,
                onChanged: (v) => setState(() => hidden = v),
              ),
              const Text(
                'System, managed and redirected locations remain excluded.',
                style: Vault.caption,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        GlassPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextFormField(
                initialValue: minimum,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Minimum file size (MiB)',
                ),
                onChanged: (v) => minimum = v,
              ),
              Wrap(
                spacing: 8,
                children: [
                  TextButton(
                    onPressed: () => setState(() {
                      if (kinds.isEmpty) {
                        kinds.addAll(categories);
                      } else {
                        kinds.clear();
                      }
                    }),
                    child: Text(
                      kinds.isEmpty ? 'All categories' : 'Clear categories',
                    ),
                  ),
                  for (final k in categories)
                    FilterChip(
                      label: Text(k),
                      selected: kinds.contains(k),
                      onSelected: (v) => setState(() {
                        if (v) {
                          kinds.add(k);
                        } else {
                          kinds.remove(k);
                        }
                      }),
                    ),
                ],
              ),
              const Text(
                'Scan results are read-only. Nothing is removed automatically.',
                style: Vault.caption,
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: busy ? null : begin,
          child: const Text('Start scan'),
        ),
      ],
    ),
  );
}

class ScanHistory extends StatefulWidget {
  final SharedPreferences prefs;
  const ScanHistory(this.prefs, {super.key});
  @override
  State<ScanHistory> createState() => _ScanHistoryState();
}

class _ScanHistoryState extends State<ScanHistory> {
  @override
  Widget build(BuildContext context) {
    final entries = widget.prefs.getStringList(ScanJob.historyKey) ?? [];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Scan history'),
        actions: [
          TextButton(
            onPressed: entries.isEmpty
                ? null
                : () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (c) => AlertDialog(
                        title: const Text('Clear scan summaries?'),
                        content: const Text(
                          'Operation history and files will be kept.',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(c),
                            child: const Text('Cancel'),
                          ),
                          TextButton(
                            onPressed: () => Navigator.pop(c, true),
                            child: const Text('Clear'),
                          ),
                        ],
                      ),
                    );
                    if (ok == true) {
                      await widget.prefs.remove(ScanJob.historyKey);
                      if (mounted) setState(() {});
                    }
                  },
            child: const Text('Clear'),
          ),
        ],
      ),
      body: entries.isEmpty
          ? const Center(child: Text('No saved scan summaries'))
          : ListView.builder(
              itemCount: entries.length,
              itemBuilder: (_, i) {
                try {
                  final row = jsonDecode(entries[i]) as Map;
                  return ListTile(
                    title: Text(
                      '${stamp(DateTime.parse(row['date']))} · ${row['status']}',
                    ),
                    subtitle: Text(
                      '${(row['paths'] as List).join('\n')}\n${row['files']} files · ${row['groups']} groups · ${fmt(row['potential'])} potential\nPhysical space reclaimed unknown. Scan again before cleanup.',
                    ),
                  );
                } catch (_) {
                  return const ListTile(title: Text('Unreadable summary'));
                }
              },
            ),
    );
  }
}
