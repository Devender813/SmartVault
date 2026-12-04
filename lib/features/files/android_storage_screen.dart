
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:saf/saf.dart';

import 'android_bulk_file_action.dart';
import 'android_bulk_selection_actions.dart';
import 'android_file_list_tile.dart';
import 'android_file_operations_service.dart';
import 'android_folder_breadcrumb.dart';
import 'android_folder_preferences.dart';
import 'android_new_folder_dialog.dart';
import 'android_selection_controller.dart';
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

class _AndroidStorageScreenState extends State<AndroidStorageScreen> {
  final Saf _saf = Saf();
  final AndroidSelectionController _selection =
      AndroidSelectionController();

  List<SafDocumentFile> _entries = [];
  final List<_FolderHistory> _history = [];

  String? _currentUri;
  String _currentName = 'Phone storage';
  String _searchQuery = '';

  bool _loading = true;
  bool _deleting = false;
  String? _error;

  AndroidSortOption _sortOption = AndroidSortOption.foldersFirst;

  @override
  void initState() {
    super.initState();
    _selection.addListener(_onSelectionChanged);
    _restoreOrChooseFolder();
  }

  @override
  void dispose() {
    _selection.removeListener(_onSelectionChanged);
    _selection.dispose();
    super.dispose();
  }

  void _onSelectionChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _restoreOrChooseFolder() async {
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

        await _chooseFolder();
        return;
      }

      final permissions = await _saf.persistedPermissions();

      final readable = permissions
          .where((permission) => permission.read)
          .toList()
        ..sort(
          (a, b) => b.persistedTime.compareTo(a.persistedTime),
        );

      if (readable.isNotEmpty) {
        await _loadFolder(readable.first.uri);
        return;
      }

      await _chooseFolder();
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _loading = false;
        _error = 'Unable to access storage: $error';
      });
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
          _error = 'No folder selected.';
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
      _selection.clear();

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
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final entries = await AndroidStorageService.listFolder(uri);

      if (!mounted) return;

      _selection.clear();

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
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      case AndroidSortOption.nameDescending:
        return b.name.toLowerCase().compareTo(a.name.toLowerCase());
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

    await _loadFolder(target.uri, name: target.name);
  }

  Future<void> _openEntry(SafDocumentFile entry) async {
    if (_selection.hasSelection) {
      _selection.toggle(entry);
      return;
    }

    if (entry.isDir) {
      if (_currentUri == null) return;

      _history.add(
        _FolderHistory(
          uri: _currentUri!,
          name: _currentName,
        ),
      );

      await _loadFolder(entry.uri, name: entry.name);
      return;
    }

    await _openFile(entry);
  }

  void _startSelection(SafDocumentFile entry) {
    _selection.toggle(entry);
  }

  void _selectAll() {
    _selection.selectAll(_filteredEntries);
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

  Future<void> _createFolder() async {
    final uri = _currentUri;
    if (uri == null || _loading) return;

    await AndroidNewFolderDialog.show(
      context: context,
      parentUri: uri,
      onCreated: _refresh,
    );
  }

  Future<void> _deleteSelected() async {
    if (!_selection.hasSelection || _deleting) return;

    final count = _selection.selectedCount;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: const Color(0xFF1B1C24),
          title: const Text(
            'Delete selected items?',
            style: TextStyle(color: Colors.white),
          ),
          content: Text(
            'Are you sure you want to delete $count selected '
            '${count == 1 ? 'item' : 'items'}? This cannot be undone.',
            style: const TextStyle(color: Colors.white70),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text(
                'Cancel',
                style: TextStyle(color: Colors.white60),
              ),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Colors.redAccent,
              ),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;

    final selectedUris = _selection.selectedUris.toList();

    setState(() => _deleting = true);

    try {
      final deletedCount =
          await AndroidFileOperationsService.deleteMultiple(
        selectedUris,
      );

      if (!mounted) return;

      _selection.clear();
      await _refresh();

      if (!mounted) return;
      _showMessage('$deletedCount items deleted.');
    } catch (error) {
      if (!mounted) return;
      _showMessage('Some items could not be deleted: $error');
      await _refresh();
    } finally {
      if (mounted) {
        setState(() => _deleting = false);
      }
    }
  }

  Future<void> _runBulkAction({required bool move}) async {
    if (!_selection.hasSelection || _deleting) return;

    setState(() => _deleting = true);

    try {
      await AndroidBulkFileAction.show(
        context: context,
        sourceUris: _selection.selectedUris,
        move: move,
        onCompleted: () {
          _selection.clear();
          _refresh();
        },
      );
    } finally {
      if (mounted) {
        setState(() => _deleting = false);
      }
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _goBack() async {
    if (_selection.hasSelection) {
      _selection.clear();
      return;
    }

    if (_history.isNotEmpty) {
      final previous = _history.removeLast();
      await _loadFolder(previous.uri, name: previous.name);
      return;
    }

    if (widget.documentsMode) {
      Navigator.pop(context);
      return;
    }

    await _chooseFolder();
  }

  Future<void> _refresh() async {
    if (_currentUri == null) return;

    await _loadFolder(
      _currentUri!,
      name: _currentName,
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
                title: Text(_labelForSort(option)),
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
    final selecting = _selection.hasSelection;

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 18, 12, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconButton(
                tooltip: selecting ? 'Clear selection' : 'Go back',
                onPressed: _goBack,
                icon: Icon(
                  selecting
                      ? Icons.close_rounded
                      : Icons.arrow_back_rounded,
                  color: Colors.white70,
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      selecting
                          ? '${_selection.selectedCount} selected'
                          : widget.documentsMode
                              ? 'Documents'
                              : 'File Explorer',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      selecting
                          ? 'Tap items to change selection'
                          : _currentName,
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
              if (selecting)
                TextButton(
                  onPressed: _selectAll,
                  child: const Text(
                    'Select all',
                    style: TextStyle(color: Color(0xFFAA96FF)),
                  ),
                )
              else ...[
                IconButton(
                  tooltip: 'New folder',
                  onPressed: _loading ? null : _createFolder,
                  icon: const Icon(
                    Icons.create_new_folder_outlined,
                    color: Color(0xFFAA96FF),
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
              contentPadding: const EdgeInsets.symmetric(vertical: 14),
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
          const Icon(
            Icons.folder_open_outlined,
            size: 54,
            color: Color(0xFFAA96FF),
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
                  selected: _selection.isSelected(entry),
                  onTap: () => _openEntry(entry),
                  onLongPress: () => _startSelection(entry),
                  onChanged: _refresh,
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
              onPressed: _restoreOrChooseFolder,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try again'),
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
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _goBack();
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
              if (_selection.hasSelection && !_loading && _error == null)
                AndroidBulkSelectionActions(
                  selectedCount: _selection.selectedCount,
                  busy: _deleting,
                  onCopy: () => _runBulkAction(move: false),
                  onMove: () => _runBulkAction(move: true),
                  onDelete: _deleteSelected,
                  onClear: _selection.clear,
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
