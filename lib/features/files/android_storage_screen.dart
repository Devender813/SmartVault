
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';

import 'android_folder_preferences.dart';
import 'android_storage_service.dart';

class AndroidStorageScreen extends StatefulWidget {
  final bool documentsMode;

  const AndroidStorageScreen({
    super.key,
    this.documentsMode = false,
  });

  @override
  State<AndroidStorageScreen> createState() =>
      _AndroidStorageScreenState();
}

class _AndroidStorageScreenState extends State<AndroidStorageScreen> {
  static const Color background = Color(0xFF101116);
  static const Color surface = Color(0xFF1B1C24);
  static const Color accent = Color(0xFF927CFF);

  String? _currentUri;
  String _folderName = 'Phone Storage';

  List<dynamic> _entries = [];
  final List<_FolderHistory> _history = [];

  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _restoreOrChooseFolder();
  }

  Future<void> _restoreOrChooseFolder() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    if (widget.documentsMode) {
      final savedUri =
          await AndroidFolderPreferences.getDocumentsFolderUri();
      final savedName =
          await AndroidFolderPreferences.getDocumentsFolderName();

      if (savedUri != null && savedUri.isNotEmpty) {
        _folderName = savedName ?? 'Documents';

        try {
          await _loadFolder(savedUri);
          return;
        } catch (_) {
          await AndroidFolderPreferences.clearDocumentsFolder();
        }
      }

      await _chooseFolder();
      return;
    }

    try {
      final permissions =
          await AndroidStorageService.getSavedPermissions();

      permissions.sort(
        (a, b) => b.persistedTime.compareTo(a.persistedTime),
      );

      for (final permission in permissions) {
        if (!permission.read) continue;

        try {
          _history.clear();
          _folderName = 'Phone Storage';
          await _loadFolder(permission.uri);
          return;
        } catch (_) {
          // Try another saved permission.
        }
      }

      await _chooseFolder();
    } catch (_) {
      await _chooseFolder();
    }
  }

  Future<void> _chooseFolder() async {
    try {
      final directory = await AndroidStorageService.pickFolder();

      if (!mounted) return;

      if (directory == null) {
        setState(() {
          _loading = false;
          _error = 'No folder selected.';
        });
        return;
      }

      _history.clear();
      _folderName = directory.name;

      if (widget.documentsMode) {
        await AndroidFolderPreferences.saveDocumentsFolder(
          uri: directory.uri,
          name: directory.name,
        );
      }

      await _loadFolder(directory.uri);
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _loading = false;
        _error = error.toString();
      });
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

      setState(() {
        _currentUri = uri;
        _entries = entries;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) rethrow;

      setState(() {
        _error = error.toString();
        _loading = false;
      });

      rethrow;
    }
  }

  Future<void> _openEntry(dynamic entry) async {
    final name = entry.name.toString();
    final uri = entry.uri.toString();

    if (entry.isDir == true) {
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
          '${cache.path}${Platform.pathSeparator}'
          '${DateTime.now().microsecondsSinceEpoch}_$safeName';

      final copiedPath =
          await AndroidStorageService.copyFileToCache(
        uri,
        localPath,
      );

      if (!mounted) return;

      final result = await OpenFilex.open(copiedPath);

      if (!mounted) return;

      if (result.type != ResultType.done) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              result.message.isEmpty
                  ? 'No compatible app could open $name.'
                  : result.message,
            ),
          ),
        );
      }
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
      backgroundColor: background,
      appBar: AppBar(
        backgroundColor: background,
        foregroundColor: Colors.white,
        title: Text(_folderName),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: _goBack,
        ),
        actions: [
          IconButton(
            onPressed: _chooseFolder,
            icon: const Icon(Icons.folder_open_rounded),
            tooltip: 'Choose another folder',
          ),
          IconButton(
            onPressed: _currentUri == null
                ? null
                : () => _loadFolder(_currentUri!),
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh',
          ),
        ],
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(color: accent),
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
                        final isFolder = entry.isDir == true;

                        return Padding(
                          padding: const EdgeInsets.only(bottom: 9),
                          child: Material(
                            color: surface,
                            borderRadius: BorderRadius.circular(14),
                            child: ListTile(
                              contentPadding:
                                  const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 5,
                              ),
                              leading: Container(
                                width: 42,
                                height: 42,
                                decoration: BoxDecoration(
                                  color: accent.withValues(alpha: 0.13),
                                  borderRadius:
                                      BorderRadius.circular(12),
                                ),
                                child: Icon(
                                  isFolder
                                      ? Icons.folder_rounded
                                      : Icons.insert_drive_file_rounded,
                                  color: isFolder
                                      ? const Color(0xFFAA96FF)
                                      : Colors.white70,
                                ),
                              ),
                              title: Text(
                                name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              trailing: Icon(
                                isFolder
                                    ? Icons.chevron_right_rounded
                                    : Icons.open_in_new_rounded,
                                color: Colors.white54,
                              ),
                              onTap: () => _openEntry(entry),
                            ),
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
              Icons.folder_off_rounded,
              color: Colors.white38,
              size: 48,
            ),
            const SizedBox(height: 14),
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70),
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: _chooseFolder,
              icon: const Icon(Icons.folder_open_rounded),
              label: const Text('Choose folder'),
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
            Icons.folder_open_rounded,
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
