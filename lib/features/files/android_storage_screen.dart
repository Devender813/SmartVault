
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:saf/saf.dart';

import 'android_file_list_tile.dart';
import 'android_folder_breadcrumb.dart';
import 'android_folder_preferences.dart';
import 'android_storage_service.dart';

enum AndroidSortOption {
  foldersFirst,
  nameAscending,
  nameDescending,
  sizeAscending,
  sizeDescending,
  newestFirst,
  oldestFirst,
}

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

class _AndroidStorageScreenState
    extends State<AndroidStorageScreen> {
  final Saf _saf = Saf();

  List<SafDocumentFile> _entries = [];
  final List<_FolderHistory> _history = [];

  String? _currentUri;
  String _currentName = 'Phone storage';
  String _searchQuery = '';

  bool _loading = true;
  String? _error;

  AndroidSortOption _sortOption = AndroidSortOption.foldersFirst;

  @override
  void initState() {
    super.initState();
    _restoreOrChooseFolder();
  }

  Future<void> _restoreOrChooseFolder() async {
    if (!mounted) return;

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      if (widget.documentsMode) {
        final savedUri =
            await AndroidFolderPreferences.getDocumentsFolderUri();

        final savedName =
            await AndroidFolderPreferences.getDocumentsFolderName();

        if (savedUri != null && savedUri.isNotEmpty) {
          try {
            await _loadFolder(
              savedUri,
              name: savedName ?? 'Documents',
            );
            return;
          } catch (_) {
            await AndroidFolderPreferences.clearDocumentsFolder();
          }
        }
      } else {
        final permissions = await _saf.persistedPermissions();

        final readable = permissions
            .where((permission) => permission.read)
            .toList()
          ..sort(
            (a, b) => b.persistedTime.compareTo(a.persistedTime),
          );

        if (readable.isNotEmpty) {
          try {
            await _loadFolder(readable.first.uri);
            return;
          } catch (_) {
            // The saved permission may no longer be valid.
          }
        }
      }

      if (!mounted) return;

      setState(() {
        _loading = false;
        _error = 'Storage access is needed to browse your files.';
      });

      await _showStorageAccessDialog();
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _loading = false;
        _error = 'Unable to check storage access: $error';
      });
    }
  }

  Future<void> _showStorageAccessDialog() async {
    if (!mounted) return;

    final shouldGrant = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: const Color(0xFF1B1C24),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
          ),
          icon: const Icon(
            Icons.folder_special_rounded,
            color: Color(0xFFAA96FF),
            size: 48,
          ),
          title: const Text(
            'Give SmartVault folder access',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
          content: const Text(
            'SmartVault needs your permission to browse and manage '
            'files in a folder you choose. Your access is controlled '
            'by Android, and you can change it anytime.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white70,
              height: 1.5,
              fontSize: 13,
            ),
          ),
          actionsAlignment: MainAxisAlignment.center,
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, false);
              },
              child: const Text(
                'Not now',
                style: TextStyle(color: Colors.white60),
              ),
            ),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF927CFF),
                foregroundColor: Colors.white,
              ),
              onPressed: () {
                Navigator.pop(dialogContext, true);
              },
              icon: const Icon(Icons.folder_open_rounded),
              label: const Text('Grant Access'),
            ),
          ],
        );
      },
    );

    if (shouldGrant == true && mounted) {
      await _chooseFolder();
    }
  }

  Future<void> _chooseFolder() async {
    try {
      final folder = await _saf.pickDirectory(
        writePermission: true,
        persistablePermission: true,
      );

      if (folder == null) {
        if (!mounted) return;

        setState(() {
          _loading = false;
          _error = 'No folder selected. Tap Grant Access to try again.';
        });
        return;
      }

      if (widget.documentsMode) {
        await AndroidFolderPreferences.saveDocumentsFolder(
          uri: folder.uri,
          name: folder.name,
        );
      }

      _history.clear();

      await _loadFolder(
        folder.uri,
        name: folder.name,
      );
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _loading = false;
        _error = 'Could not select folder: $error';
      });
    }
  }

  Future<void> _loadFolder(
    String uri, {
    String? name,
  }) async {
    if (!mounted) return;

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final entries = await AndroidStorageService.listFolder(uri);

      if (!mounted) return;

      setState(() {
        _currentUri = uri;
        _currentName = name ?? _folderNameFromUri(uri);
        _entries = entries;
        _searchQuery = '';
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _loading = false;
        _error = 'Unable to open folder: $error';
      });

      rethrow;
    }
  }

  String _folderNameFromUri(String uri) {
    try {
      final decoded = Uri.decodeComponent(uri);
      final lastPart = decoded.split('/').last;

      if (lastPart.contains(':')) {
        return lastPart.split(':').last;
      }

      return lastPart.isEmpty ? 'Storage' : lastPart;
    } catch (_) {
      return 'Storage';
    }
  }

  int _compareEntries(SafDocumentFile a, SafDocumentFile b) {
    if (_sortOption == AndroidSortOption.foldersFirst &&
        a.isDir != b.isDir) {
      return a.isDir ? -1 : 1;
    }

    switch (_sortOption) {
      case AndroidSortOption.foldersFirst:
      case AndroidSortOption.nameAscending:
        return a.name.toLowerCase().compareTo(
              b.name.toLowerCase(),
            );

      case AndroidSortOption.nameDescending:
        return b.name.toLowerCase().compareTo(
              a.name.toLowerCase(),
            );

      case AndroidSortOption.sizeAscending:
        return a.length.compareTo(b.length);

      case AndroidSortOption.sizeDescending:
        return b.length.compareTo(a.length);

      case AndroidSortOption.newestFirst:
        return b.lastModified.compareTo(a.lastModified);

      case AndroidSortOption.oldestFirst:
        return a.lastModified.compareTo(b.lastModified);
    }
  }

  List<SafDocumentFile> get _filteredEntries {
    final entries = _entries.where((entry) {
      return entry.name.toLowerCase().contains(
            _searchQuery.toLowerCase(),
          );
    }).toList();

    entries.sort(_compareEntries);
    return entries;
  }

  List<String> get _breadcrumbNames => [
        ..._history.map((folder) => folder.name),
        _currentName,
      ];

  Future<void> _navigateToBreadcrumb(int index) async {
    if (index < 0 || index >= _history.length) return;

    final target = _history[index];

    setState(() {
      _history.removeRange(index, _history.length);
    });

    await _loadFolder(
      target.uri,
      name: target.name,
    );
  }

  Future<void> _openEntry(SafDocumentFile entry) async {
    if (entry.isDir) {
      if (_currentUri == null) return;

      _history.add(
        _FolderHistory(
          uri: _currentUri!,
          name: _currentName,
        ),
      );

      await _loadFolder(
        entry.uri,
        name: entry.name,
      );
      return;
    }

    await _openFile(entry);
  }

  Future<void> _openFile(SafDocumentFile entry) async {
    try {
      final temporaryDirectory = await getTemporaryDirectory();

      final safeName = entry.name.replaceAll(
        RegExp(r'[<>:"/\\|?*]'),
        '_',
      );

      final destination =
          '${temporaryDirectory.path}${Platform.pathSeparator}'
          '${DateTime.now().microsecondsSinceEpoch}_$safeName';

      await AndroidStorageService.copyFileToCache(
        entry.uri,
        destination,
      );

      final result = await OpenFilex.open(destination);

      if (!mounted) return;

      if (result.type != ResultType.done) {
        _showMessage(
          result.message.isEmpty
              ? 'Unable to open this file.'
              : result.message,
        );
      }
    } catch (error) {
      if (!mounted) return;
      _showMessage('Could not open file: $error');
    }
  }

  Future<void> _goBack() async {
    if (_history.isNotEmpty) {
      final previous = _history.removeLast();

      await _loadFolder(
        previous.uri,
        name: previous.name,
      );
      return;
    }

    if (mounted) {
      Navigator.maybePop(context);
    }
  }

  Future<void> _refresh() async {
    if (_currentUri == null) return;

    await _loadFolder(
      _currentUri!,
      name: _currentName,
    );
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: const Color(0xFF292A35),
      ),
    );
  }

  Future<void> _showSortOptions() async {
    final selected = await showModalBottomSheet<AndroidSortOption>(
      context: context,
      backgroundColor: const Color(0xFF1B1C24),
      builder: (context) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: AndroidSortOption.values.map((option) {
              return ListTile(
                title: Text(
                  _labelForSort(option),
                  style: const TextStyle(color: Colors.white),
                ),
                trailing: _sortOption == option
                    ? const Icon(
                        Icons.check_rounded,
                        color: Color(0xFFAA96FF),
                      )
                    : null,
                onTap: () => Navigator.pop(context, option),
              );
            }).toList(),
          ),
        );
      },
    );

    if (selected != null && mounted) {
      setState(() => _sortOption = selected);
    }
  }

  String _labelForSort(AndroidSortOption option) {
    switch (option) {
      case AndroidSortOption.foldersFirst:
        return 'Folders first';
      case AndroidSortOption.nameAscending:
        return 'Name: A to Z';
      case AndroidSortOption.nameDescending:
        return 'Name: Z to A';
      case AndroidSortOption.sizeAscending:
        return 'Size: Smallest first';
      case AndroidSortOption.sizeDescending:
        return 'Size: Largest first';
      case AndroidSortOption.newestFirst:
        return 'Newest first';
      case AndroidSortOption.oldestFirst:
        return 'Oldest first';
    }
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 18, 20, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconButton(
                tooltip: 'Go back',
                onPressed: _goBack,
                icon: const Icon(
                  Icons.arrow_back_rounded,
                  color: Colors.white70,
                ),
              ),
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: const Color(0xFF927CFF)
                      .withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Icon(
                  Icons.folder_open_rounded,
                  color: Color(0xFFAA96FF),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.documentsMode
                          ? 'Documents'
                          : 'File Explorer',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      _currentName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFFAAA8B8),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Sort',
                onPressed: _showSortOptions,
                icon: const Icon(
                  Icons.sort_rounded,
                  color: Color(0xFFAA96FF),
                ),
              ),
              IconButton(
                tooltip: 'Refresh',
                onPressed: _refresh,
                icon: const Icon(
                  Icons.refresh_rounded,
                  color: Colors.white70,
                ),
              ),
              IconButton(
                tooltip: 'Choose folder',
                onPressed: _chooseFolder,
                icon: const Icon(
                  Icons.folder_open_rounded,
                  color: Color(0xFFAA96FF),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          TextField(
            onChanged: (value) {
              setState(() => _searchQuery = value);
            },
            decoration: InputDecoration(
              hintText: 'Search in this folder',
              hintStyle: const TextStyle(
                color: Colors.white38,
                fontSize: 13,
              ),
              prefixIcon: const Icon(
                Icons.search_rounded,
                color: Color(0xFFAA96FF),
              ),
              filled: true,
              fillColor: const Color(0xFF1B1C24),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
              contentPadding: const EdgeInsets.symmetric(
                vertical: 14,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            _searchQuery.isEmpty
                ? Icons.folder_open_outlined
                : Icons.search_off_rounded,
            size: 54,
            color: const Color(0xFFAA96FF),
          ),
          const SizedBox(height: 14),
          Text(
            _searchQuery.isEmpty
                ? 'This folder is empty'
                : 'No matching files found',
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Files in this folder will appear here',
            style: TextStyle(
              color: Colors.white38,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFileList() {
    final entries = _filteredEntries;

    return Expanded(
      child: entries.isEmpty
          ? _buildEmptyState()
          : ListView.builder(
              padding: const EdgeInsets.only(bottom: 20),
              itemCount: entries.length,
              itemBuilder: (context, index) {
                final entry = entries[index];

                return AndroidFileListTile(
                  entry: entry,
                  onTap: () => _openEntry(entry),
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
              color: Color(0xFFAA96FF),
              size: 50,
            ),
            const SizedBox(height: 16),
            Text(
              _error ?? 'Something went wrong.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: _showStorageAccessDialog,
              icon: const Icon(Icons.folder_open_rounded),
              label: const Text('Grant Access'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContent() {
    if (_loading) {
      return const Expanded(
        child: Center(
          child: CircularProgressIndicator(
            color: Color(0xFFAA96FF),
          ),
        ),
      );
    }

    if (_error != null) {
      return Expanded(child: _buildError());
    }

    return _buildFileList();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<void>(
      canPop: _history.isEmpty,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          _goBack();
        }
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF101116),
        body: SafeArea(
          child: Column(
            children: [
              _buildHeader(),
              if (!_loading && _error == null)
                AndroidFolderBreadcrumb(
                  folderNames: _breadcrumbNames,
                  onNavigate: _navigateToBreadcrumb,
                ),
              _buildContent(),
              if (!_loading && _error == null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
                  child: Row(
                    children: [
                      Text(
                        '${_filteredEntries.length} items',
                        style: const TextStyle(
                          color: Color(0xFFAAA8B8),
                          fontSize: 11,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        '${_filteredEntries.where((e) => e.isDir).length} folders',
                        style: const TextStyle(
                          color: Color(0xFFAAA8B8),
                          fontSize: 11,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        '${_filteredEntries.where((e) => !e.isDir).length} files',
                        style: const TextStyle(
                          color: Color(0xFFAAA8B8),
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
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
