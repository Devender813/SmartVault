import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import '../../ui/file_glyph.dart';
import '../../ui/vault_design.dart';
import '../files/platform_storage_service.dart';
import 'library.dart';
import 'preview.dart';
import 'workspace.dart';

class LocationSearch extends StatefulWidget {
  const LocationSearch({super.key});
  @override
  State<LocationSearch> createState() => _LocationSearchState();
}

class _LocationSearchState extends State<LocationSearch> {
  Timer? debounce;
  int request = 0;
  bool searching = false;
  List<Entry> matches = [];
  String? status;
  void update(String value) {
    debounce?.cancel();
    final id = ++request;
    final query = value.trim().toLowerCase();
    setState(() {
      matches = [];
      searching = query.isNotEmpty;
      status = null;
    });
    if (query.isNotEmpty)
      debounce =
          Timer(const Duration(milliseconds: 280), () => scan(query, id));
  }

  Future<void> scan(String query, int id) async {
    try {
      final pending = Platform.isAndroid
          ? [Directory(Paths.androidStorageRoot)]
          : (await PlatformStorageService.getQuickAccessLocations())
              .map((r) => r.directory)
              .toList();
      final found = <Entry>[];
      while (pending.isNotEmpty && found.length < 500) {
        if (id != request) return;
        final dir = pending.removeLast();
        try {
          await Paths.ensureDestination(dir.path, localBackend);
          await for (final child in dir.list(followLinks: false)) {
            if (id != request) return;
            final name = Paths.basename(child.path);
            if (child is Link || name.startsWith('.')) continue;
            if (child is Directory) pending.add(child);
            if (!name.toLowerCase().contains(query)) continue;
            try {
              found.add(await Entry.read(child.path));
            } on FileSystemException {
              continue;
            }
            if (found.length % 25 == 0 && id == request)
              setState(() => matches = List.of(found));
            if (found.length == 500) break;
          }
        } on Exception {
          continue;
        }
      }
      if (id == request)
        setState(() {
          matches = found;
          status = found.length == 500
              ? 'First 500 matches'
              : '${found.length} matches';
        });
    } catch (error) {
      if (id == request) setState(() => status = '$error');
    } finally {
      if (id == request) setState(() => searching = false);
    }
  }

  @override
  void dispose() {
    request++;
    debounce?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(
          title: Text(Platform.isAndroid
              ? 'Search shared storage'
              : 'Search Quick Access')),
      body: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(children: [
            TextField(
                autofocus: true,
                onChanged: update,
                decoration: InputDecoration(
                    hintText: Platform.isAndroid
                        ? 'Search accessible folders'
                        : 'Search your Quick Access folders',
                    prefixIcon: Icon(Icons.search))),
            if (searching) const LinearProgressIndicator(),
            if (status != null) Text(status!, style: Vault.caption),
            Expanded(
                child: ListView.builder(
                    itemCount: matches.length,
                    itemBuilder: (_, i) {
                      final entry = matches[i];
                      return ListTile(
                          leading: FileGlyph(entry.name, folder: entry.folder),
                          title: Text(entry.name),
                          subtitle: Text(entry.path),
                          onTap: () {
                            if (entry.folder) {
                              Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                      builder: (_) =>
                                          Workspace(initial: entry.path)));
                            } else {
                              preview(context, entry);
                            }
                          });
                    }))
          ])));
}
