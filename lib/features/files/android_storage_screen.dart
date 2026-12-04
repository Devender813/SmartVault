
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';

import 'android_storage_service.dart';

class AndroidStorageScreen extends StatefulWidget {
  const AndroidStorageScreen({super.key});

  @override
  State<AndroidStorageScreen> createState() =>
      _AndroidStorageScreenState();
}

class _AndroidStorageScreenState extends State<AndroidStorageScreen> {
  String? _currentUri;
  String _folderName = 'Phone Storage';

  List<dynamic> _entries = [];
  final List<_FolderHistory> _history = [];

  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _chooseFolder();
  }

  Future<void> _chooseFolder() async {
    try {
      final uri = await AndroidStorageService.pickFolder();

      if (!mounted || uri == null) return;

      _history.clear();
      _folderName = 'Phone Storage';

      await _loadFolder(uri);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    }
  }

  Future<void> _loadFolder(String uri) async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final entries =
          await AndroidStorageService.listFolder(uri);

      if (!mounted) return;

      entries.sort((a, b) {
        final aFolder = a.isDirectory == true;
        final bFolder = b.isDirectory == true;

        if (aFolder != bFolder) {
          return aFolder ? -1 : 1;
        }

        return a.name.toString().toLowerCase().compareTo(
              b.name.toString().toLowerCase(),
            );
      });

      setState(() {
        _currentUri = uri;
        _entries = entries;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _openEntry(dynamic entry) async {
    final name = entry.name.toString();
    final uri = entry.uri.toString();

    if (entry.isDirectory == true) {
      if (_currentUri != null) {
        _history.add(
          _FolderHistory(
            uri: _currentUri!,
            name: _folderName,
          ),
        );
      }

      _folderName = name;
      await _loadFolder(uri);
      return;
    }

    await _openDocument(uri, name);
  }

  Future<void> _openDocument(String uri, String name) async {
    try {
      final cache = await getTemporaryDirectory();
      final safeName = name.replaceAll(
        RegExp(r'[<>:"/\\|?*]'),
        '_',
      );

      final localPath =
          '${cache.path}${Platform.pathSeparator}$safeName';

      final copiedPath =
          await AndroidStorageService.copyFileToCache(
        uri,
        localPath,
      );

      if (!mounted) return;

      await OpenFilex.open(copiedPath);
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not open $name: $error'),
        ),
      );
    }
  }

  Future<void> _goBack() async {
    if (_history.isEmpty) {
      Navigator.pop(context);
      return;
    }

    final previous = _history.removeLast();
    _folderName = previous.name;

    await _loadFolder(previous.uri);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF101116),
      appBar: AppBar(
        backgroundColor: const Color(0xFF101116),
        foregroundColor: Colors.white,
        title: Text(_folderName),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: _goBack,
        ),
        actions: [
          IconButton(
            onPressed: _chooseFolder,
            icon: const Icon(Icons.folder_open),
            tooltip: 'Choose another folder',
          ),
        ],
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(
                color: Color(0xFF927CFF),
              ),
            )
          : _error != null
              ? _buildError()
              : _entries.isEmpty
                  ? _buildEmpty()
                  : ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: _entries.length,
                      itemBuilder: (context, index) {
                        final entry = _entries[index];
                        final name = entry.name.toString();
                        final isFolder =
                            entry.isDirectory == true;

                        return Card(
                          color: const Color(0xFF1B1C24),
                          margin: const EdgeInsets.only(bottom: 9),
                          child: ListTile(
                            leading: Icon(
                              isFolder
                                  ? Icons.folder_rounded
                                  : Icons.insert_drive_file_rounded,
                              color: isFolder
                                  ? const Color(0xFFAA96FF)
                                  : Colors.white70,
                            ),
                            title: Text(
                              name,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            trailing: Icon(
                              isFolder
                                  ? Icons.chevron_right
                                  : Icons.open_in_new,
                              color: Colors.white54,
                            ),
                            onTap: () => _openEntry(entry),
                          ),
                        );
                      },
                    ),
    );
  }

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.error_outline,
              color: Colors.redAccent,
              size: 42,
            ),
            const SizedBox(height: 12),
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _chooseFolder,
              child: const Text('Choose folder again'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmpty() {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.folder_open,
            color: Colors.white38,
            size: 52,
          ),
          SizedBox(height: 12),
          Text(
            'This folder is empty',
            style: TextStyle(color: Colors.white70),
          ),
        ],
      ),
    );
  }
}

class _FolderHistory {
  final String uri;
  final String name;

  const _FolderHistory({
    required this.uri,
    required this.name,
  });
}
