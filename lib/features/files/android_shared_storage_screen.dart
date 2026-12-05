
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';

import 'android_shared_storage_service.dart';
import 'android_folder_picker_dialog.dart';
import 'android_storage_search_service.dart';
import 'android_selection_controller.dart';
import 'android_bulk_file_actions.dart';
import 'android_bulk_selection_toolbar.dart';
import 'android_selectable_file_tile.dart';
import 'android_grid_file_tile.dart';
import 'android_file_view_mode.dart';
import 'android_folder_breadcrumbs.dart';
import 'android_file_details_screen.dart';

enum StorageSortMode {
  name,
  size,
  modified,
}

class AndroidSharedStorageScreen extends StatefulWidget {
  final String? initialPath;

  const AndroidSharedStorageScreen({
    super.key,
    this.initialPath,
  });

  @override
  State<AndroidSharedStorageScreen> createState() =>
      _AndroidSharedStorageScreenState();
}

class _AndroidSharedStorageScreenState
    extends State<AndroidSharedStorageScreen> {
  String get _root => AndroidSharedStorageService.storageRoot;

  late String _currentPath;

  final TextEditingController _searchController =
      TextEditingController();

  final AndroidSelectionController _selection =
      AndroidSelectionController();

  List<AndroidStorageEntry> _entries = [];
  List<AndroidStorageEntry> _searchResults = [];

  bool _loading = true;
  bool _searching = false;
  bool _searchMode = false;
  bool _foldersFirst = true;
  bool _ascending = true;
  bool _bulkWorking = false;

  int _folderRequestId = 0;
  int _searchRequestId = 0;

  StorageSortMode _sortMode = StorageSortMode.name;

  AndroidFileViewMode _viewMode = AndroidFileViewMode.list;

  String? _error;
  String? _searchError;

  @override
  void initState() {
    super.initState();

    final initialPath = widget.initialPath ?? _root;

    _currentPath = _isInsideStorage(initialPath)
        ? _normalizePath(initialPath)
        : _normalizePath(_root);

    _selection.addListener(_onSelectionChanged);

    _loadFolder();
  }

  @override
  void dispose() {
    _folderRequestId++;
    _searchRequestId++;

    _selection.removeListener(_onSelectionChanged);
    _selection.dispose();
    _searchController.dispose();

    super.dispose();
  }

  void _onSelectionChanged() {
    if (mounted) setState(() {});
  }

  String _normalizePath(String path) {
    var normalized = path.replaceAll('\\', '/');

    while (normalized.length > 1 &&
        normalized.endsWith('/')) {
      normalized = normalized.substring(
        0,
        normalized.length - 1,
      );
    }

    return normalized;
  }

  bool _isInsideStorage(String path) {
    if (path.trim().isEmpty || path.contains('\u0000')) {
      return false;
    }

    final normalizedRoot = _normalizePath(_root);
    final normalizedPath = _normalizePath(path);

    if (normalizedPath != normalizedRoot &&
        !normalizedPath.startsWith('$normalizedRoot/')) {
      return false;
    }

    if (normalizedPath == normalizedRoot) {
      return true;
    }

    final relativePath =
        normalizedPath.substring(normalizedRoot.length + 1);

    final segments = relativePath.split('/');

    return segments.every(
      (segment) =>
          segment.isNotEmpty &&
          segment != '.' &&
          segment != '..',
    );
  }

  List<AndroidStorageEntry> get _visibleEntries =>
      _searchMode ? _searchResults : _entries;

  String get _folderName {
    if (_normalizePath(_currentPath) ==
        _normalizePath(_root)) {
      return 'Internal storage';
    }

    final segments = _currentPath
        .split('/')
        .where((segment) => segment.isNotEmpty)
        .toList();

    return segments.isEmpty ? 'Folder' : segments.last;
  }

  Future<void> _navigateToBreadcrumb(String path) async {
    if (_bulkWorking) return;

    if (!_isInsideStorage(path)) {
      _showMessage(
        'This location is outside shared internal storage.',
      );
      return;
    }

    _folderRequestId++;
    _searchRequestId++;

    _selection.clear();

    setState(() {
      _currentPath = _normalizePath(path);
      _searchMode = false;
      _searchController.clear();
      _searchResults = [];
      _searchError = null;
      _searching = false;
    });

    await _loadFolder();
  }

  Future<void> _loadFolder() async {
    final requestId = ++_folderRequestId;
    final requestedPath = _currentPath;

    if (!_isInsideStorage(requestedPath)) {
      if (!mounted || requestId != _folderRequestId) return;

      setState(() {
        _error = 'This location is outside shared internal storage.';
        _entries = [];
        _loading = false;
      });

      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final entries =
          await AndroidSharedStorageService.listFolder(
        requestedPath,
      );

      if (!mounted || requestId != _folderRequestId) return;

      setState(() {
        _entries = _sortEntries(entries);
        _loading = false;
      });
    } catch (error) {
      if (!mounted || requestId != _folderRequestId) return;

      setState(() {
        _entries = [];
        _error = error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _performSearch(String query) async {
    final requestId = ++_searchRequestId;
    final term = query.trim();

    if (term.isEmpty) {
      if (!mounted) return;

      setState(() {
        _searchResults = [];
        _searchError = null;
        _searching = false;
      });

      return;
    }

    setState(() {
      _searching = true;
      _searchError = null;
    });

    try {
      final results = await AndroidStorageSearchService.search(
        query: term,
        startPath: _root,
      );

      if (!mounted ||
          requestId != _searchRequestId ||
          _searchController.text.trim() != term ||
          !_searchMode) {
        return;
      }

      setState(() {
        _searchResults = _sortEntries(results);
        _searching = false;
      });
    } catch (error) {
      if (!mounted ||
          requestId != _searchRequestId ||
          _searchController.text.trim() != term ||
          !_searchMode) {
        return;
      }

      setState(() {
        _searchResults = [];
        _searchError = error.toString();
        _searching = false;
      });
    }
  }

  List<AndroidStorageEntry> _sortEntries(
    List<AndroidStorageEntry> entries,
  ) {
    final sorted = List<AndroidStorageEntry>.from(entries);

    sorted.sort((a, b) {
      if (_foldersFirst && a.isDirectory != b.isDirectory) {
        return a.isDirectory ? -1 : 1;
      }

      int comparison;

      switch (_sortMode) {
        case StorageSortMode.name:
          comparison = a.name.toLowerCase().compareTo(
                b.name.toLowerCase(),
              );
          break;
        case StorageSortMode.size:
          comparison = a.size.compareTo(b.size);
          break;
        case StorageSortMode.modified:
          comparison = a.modified.compareTo(b.modified);
          break;
      }

      return _ascending ? comparison : -comparison;
    });

    return sorted;
  }

  void _applySorting() {
    setState(() {
      _entries = _sortEntries(_entries);
      _searchResults = _sortEntries(_searchResults);
    });
  }

  void _showSortOptions() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF1B1C24),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, updateSheet) {
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Sort files',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 19,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 18),
                    ...[
                      (StorageSortMode.name, 'Name'),
                      (StorageSortMode.size, 'Size'),
                      (StorageSortMode.modified, 'Date modified'),
                    ].map((option) {
                      return RadioListTile<StorageSortMode>(
                        value: option.$1,
                        groupValue: _sortMode,
                        activeColor: const Color(0xFFAA96FF),
                        title: Text(
                          option.$2,
                          style: const TextStyle(color: Colors.white),
                        ),
                        onChanged: (value) {
                          if (value == null) return;

                          setState(() => _sortMode = value);
                          updateSheet(() {});
                          _applySorting();
                        },
                      );
                    }),
                    const Divider(color: Colors.white12),
                    SwitchListTile(
                      value: _ascending,
                      activeThumbColor: const Color(0xFFAA96FF),
                      title: const Text(
                        'Ascending order',
                        style: TextStyle(color: Colors.white),
                      ),
                      onChanged: (value) {
                        setState(() => _ascending = value);
                        updateSheet(() {});
                        _applySorting();
                      },
                    ),
                    SwitchListTile(
                      value: _foldersFirst,
                      activeThumbColor: const Color(0xFFAA96FF),
                      title: const Text(
                        'Folders first',
                        style: TextStyle(color: Colors.white),
                      ),
                      onChanged: (value) {
                        setState(() => _foldersFirst = value);
                        updateSheet(() {});
                        _applySorting();
                      },
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _toggleSearch() {
    if (_bulkWorking) return;

    _searchRequestId++;
    _selection.clear();

    setState(() {
      _searchMode = !_searchMode;
      _searchController.clear();
      _searchResults = [];
      _searchError = null;
      _searching = false;
    });
  }

  void _toggleSelection(AndroidStorageEntry entry) {
    if (_bulkWorking) return;
    _selection.toggle(entry.path);
  }

  void _selectAllVisible() {
    if (_bulkWorking) return;

    final allSelected = _visibleEntries.isNotEmpty &&
        _visibleEntries.every(
          (entry) => _selection.isSelected(entry.path),
        );

    if (allSelected) {
      _selection.removeAll(
        _visibleEntries.map((entry) => entry.path),
      );
    } else {
      _selection.selectAll(_visibleEntries);
    }
  }

  Future<void> _openDetails(AndroidStorageEntry entry) async {
    if (_bulkWorking) return;

    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (context) => AndroidFileDetailsScreen(
          entry: entry,
        ),
      ),
    );
  }

  Future<void> _openEntry(AndroidStorageEntry entry) async {
    if (_bulkWorking) return;

    if (_selection.hasSelection) {
      _toggleSelection(entry);
      return;
    }

    if (entry.isDirectory) {
      await _navigateToBreadcrumb(entry.path);
      return;
    }

    try {
      await OpenFilex.open(entry.path);
    } catch (error) {
      _showMessage('Could not open file: $error');
    }
  }

  Future<void> _goBack() async {
    if (_bulkWorking ||
        _normalizePath(_currentPath) ==
            _normalizePath(_root)) {
      return;
    }

    final parent = _normalizePath(
      Directory(_currentPath).parent.path,
    );

    if (!_isInsideStorage(parent)) return;

    await _navigateToBreadcrumb(parent);
  }

  Future<void> _createFolder() async {
    if (_bulkWorking) return;

    final name = await _textDialog(
      title: 'Create folder',
      hint: 'Folder name',
      action: 'Create',
    );

    if (!mounted || name == null || name.trim().isEmpty) return;

    try {
      await AndroidSharedStorageService.createFolder(
        parentPath: _currentPath,
        folderName: name,
      );

      await _refreshVisibleContent();
      _showMessage('Folder created');
    } catch (error) {
      _showMessage('Could not create folder: $error');
    }
  }

  Future<String?> _textDialog({
    required String title,
    required String hint,
    required String action,
    String initialValue = '',
  }) async {
    final controller = TextEditingController(text: initialValue);

    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF1B1C24),
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(hintText: hint),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(
              dialogContext,
              controller.text.trim(),
            ),
            child: Text(action),
          ),
        ],
      ),
    );

    controller.dispose();
    return result;
  }

  Future<void> _renameEntry(AndroidStorageEntry entry) async {
    if (_bulkWorking) return;

    final name = await _textDialog(
      title: 'Rename item',
      hint: 'New name',
      action: 'Rename',
      initialValue: entry.name,
    );

    if (!mounted ||
        name == null ||
        name.trim().isEmpty ||
        name == entry.name) {
      return;
    }

    try {
      await AndroidSharedStorageService.rename(
        path: entry.path,
        newName: name,
      );

      await _refreshVisibleContent();
      _showMessage('Item renamed');
    } catch (error) {
      _showMessage('Could not rename item: $error');
    }
  }

  Future<bool> _confirmDelete(int count) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF1B1C24),
        title: Text('Delete $count selected items?'),
        content: const Text(
          'This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.redAccent,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    return confirmed == true;
  }

  Future<void> _deleteEntry(AndroidStorageEntry entry) async {
    if (_bulkWorking) return;
    if (!await _confirmDelete(1) || !mounted) return;

    try {
      await AndroidSharedStorageService.delete(entry.path);
      await _refreshVisibleContent();
      _showMessage('Item deleted');
    } catch (error) {
      _showMessage('Could not delete item: $error');
    }
  }

  Future<void> _runBulkDelete() async {
    if (_bulkWorking) return;

    final paths = _selection.selectedPaths.toList();

    if (paths.isEmpty ||
        !await _confirmDelete(paths.length) ||
        !mounted) {
      return;
    }

    setState(() => _bulkWorking = true);

    try {
      final result = await AndroidBulkFileActions.delete(paths);

      _selection.clear();
      await _refreshVisibleContent();

      _showMessage(result.message);

      if (result.hasErrors) {
        debugPrint('Bulk delete errors: ${result.errors.join('\n')}');
      }
    } catch (error) {
      _showMessage('Bulk delete failed: $error');
    } finally {
      if (mounted) {
        setState(() => _bulkWorking = false);
      }
    }
  }

  Future<void> _runBulkCopyOrMove({
    required bool move,
  }) async {
    if (_bulkWorking) return;

    final paths = _selection.selectedPaths.toList();

    if (paths.isEmpty) return;

    final destination = await AndroidFolderPickerDialog.show(
      context,
      initialPath: _currentPath,
    );

    if (!mounted || destination == null) return;

    final normalizedDestination = _normalizePath(destination);

    if (!_isInsideStorage(normalizedDestination) ||
        paths.any((path) {
          final normalizedPath = _normalizePath(path);

          return normalizedDestination == normalizedPath ||
              normalizedDestination.startsWith(
                '$normalizedPath/',
              );
        })) {
      _showMessage(
        'The destination cannot be a selected item or its subfolder.',
      );
      return;
    }

    setState(() => _bulkWorking = true);

    try {
      final result = move
          ? await AndroidBulkFileActions.move(
              paths: paths,
              destinationFolderPath: normalizedDestination,
            )
          : await AndroidBulkFileActions.copy(
              paths: paths,
              destinationFolderPath: normalizedDestination,
            );

      _selection.clear();
      await _refreshVisibleContent();

      _showMessage(result.message);

      if (result.hasErrors) {
        debugPrint('Bulk operation errors: ${result.errors.join('\n')}');
      }
    } catch (error) {
      _showMessage(
        'Bulk ${move ? 'move' : 'copy'} failed: $error',
      );
    } finally {
      if (mounted) {
        setState(() => _bulkWorking = false);
      }
    }
  }

  Future<void> _copyOrMoveEntry(
    AndroidStorageEntry entry, {
    required bool move,
  }) async {
    if (_bulkWorking) return;

    final destination = await AndroidFolderPickerDialog.show(
      context,
      initialPath: _currentPath,
    );

    if (!mounted || destination == null) return;

    final normalizedDestination = _normalizePath(destination);
    final normalizedEntryPath = _normalizePath(entry.path);

    if (!_isInsideStorage(normalizedDestination) ||
        normalizedDestination == normalizedEntryPath ||
        (entry.isDirectory &&
            normalizedDestination.startsWith(
              '$normalizedEntryPath/',
            ))) {
      _showMessage(
        'You cannot select the item itself or its subfolder.',
      );
      return;
    }

    try {
      if (move) {
        await AndroidSharedStorageService.move(
          sourcePath: entry.path,
          destinationFolderPath: normalizedDestination,
        );
      } else if (entry.isDirectory) {
        await AndroidSharedStorageService.copyFolder(
          sourcePath: entry.path,
          destinationFolderPath: normalizedDestination,
        );
      } else {
        await AndroidSharedStorageService.copyFile(
          sourcePath: entry.path,
          destinationFolderPath: normalizedDestination,
        );
      }

      await _refreshVisibleContent();
      _showMessage(move ? 'Item moved' : 'Item copied');
    } catch (error) {
      _showMessage(
        'Could not ${move ? 'move' : 'copy'} item: $error',
      );
    }
  }

  Future<void> _refreshVisibleContent() async {
    await _loadFolder();

    if (_searchMode && _searchController.text.trim().isNotEmpty) {
      await _performSearch(_searchController.text);
    }
  }

  void _handleEntryAction(
    AndroidStorageEntry entry,
    String action,
  ) {
    if (_bulkWorking) return;

    switch (action) {
      case 'details':
        _openDetails(entry);
        break;
      case 'rename':
        _renameEntry(entry);
        break;
      case 'copy':
        _copyOrMoveEntry(entry, move: false);
        break;
      case 'move':
        _copyOrMoveEntry(entry, move: true);
        break;
      case 'delete':
        _deleteEntry(entry);
        break;
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Widget _buildSearchField() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: TextField(
        controller: _searchController,
        autofocus: true,
        onChanged: _performSearch,
        style: const TextStyle(color: Colors.white),
        decoration: InputDecoration(
          hintText: 'Search files and folders...',
          hintStyle: const TextStyle(color: Colors.white38),
          prefixIcon: const Icon(
            Icons.search_rounded,
            color: Color(0xFFAA96FF),
          ),
          suffixIcon: IconButton(
            onPressed: () {
              _searchController.clear();
              _performSearch('');
            },
            icon: const Icon(Icons.close_rounded),
          ),
          filled: true,
          fillColor: const Color(0xFF1B1C24),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
  }

  Widget _buildEntryList(List<AndroidStorageEntry> entries) {
    if (entries.isEmpty) {
      return _buildEmptyState();
    }

    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      itemCount: entries.length,
      itemBuilder: (context, index) {
        final entry = entries[index];

        return AndroidSelectableFileTile(
          entry: entry,
          selected: _selection.isSelected(entry.path),
          selectionMode: _selection.hasSelection,
          onTap: () => _openEntry(entry),
          onLongPress: () => _toggleSelection(entry),
          onAction: (action) => _handleEntryAction(entry, action),
        );
      },
    );
  }

  Widget _buildEntryGrid(List<AndroidStorageEntry> entries) {
    if (entries.isEmpty) {
      return _buildEmptyState();
    }

    return GridView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 16),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        childAspectRatio: 0.82,
      ),
      itemCount: entries.length,
      itemBuilder: (context, index) {
        final entry = entries[index];

        return AndroidGridFileTile(
          entry: entry,
          selected: _selection.isSelected(entry.path),
          selectionMode: _selection.hasSelection,
          onTap: () => _openEntry(entry),
          onLongPress: () => _toggleSelection(entry),
          onAction: (action) => _handleEntryAction(entry, action),
        );
      },
    );
  }

  Widget _buildEmptyState() {
    return const Center(
      child: Text(
        'No files or folders found',
        style: TextStyle(color: Colors.white54),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final visibleEntries = _visibleEntries;
    final visibleLoading = _searchMode ? _searching : _loading;
    final visibleError = _searchMode ? _searchError : _error;

    final allVisibleSelected = visibleEntries.isNotEmpty &&
        visibleEntries.every(
          (entry) => _selection.isSelected(entry.path),
        );

    return PopScope(
      canPop: !_selection.hasSelection &&
          !_searchMode &&
          _normalizePath(_currentPath) ==
              _normalizePath(_root),
      onPopInvokedWithResult: (didPop, result) {
        if (didPop || _bulkWorking) return;

        if (_selection.hasSelection) {
          _selection.clear();
        } else if (_searchMode) {
          _toggleSearch();
        } else if (_normalizePath(_currentPath) !=
            _normalizePath(_root)) {
          _goBack();
        }
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF101116),
        appBar: AppBar(
          backgroundColor: const Color(0xFF101116),
          leading: IconButton(
            onPressed: _bulkWorking
                ? null
                : _selection.hasSelection
                    ? _selection.clear
                    : _searchMode
                        ? _toggleSearch
                        : _normalizePath(_currentPath) ==
                                _normalizePath(_root)
                            ? null
                            : _goBack,
            icon: Icon(
              _selection.hasSelection
                  ? Icons.close_rounded
                  : _searchMode
                      ? Icons.close_rounded
                      : Icons.arrow_back_rounded,
            ),
          ),
          title: Text(
            _selection.hasSelection
                ? '${_selection.selectedCount} selected'
                : _searchMode
                    ? 'Search storage'
                    : _folderName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          actions: [
            if (!_selection.hasSelection) ...[
              IconButton(
                tooltip: 'Search',
                onPressed: _bulkWorking ? null : _toggleSearch,
                icon: const Icon(Icons.search_rounded),
              ),
              IconButton(
                tooltip: 'Sort',
                onPressed: _bulkWorking ? null : _showSortOptions,
                icon: const Icon(Icons.sort_rounded),
              ),
              if (!_searchMode)
                AndroidFileViewModeButton(
                  mode: _viewMode,
                  onChanged: (mode) {
                    if (_bulkWorking) return;
                    setState(() => _viewMode = mode);
                  },
                ),
              IconButton(
                tooltip: 'Refresh',
                onPressed: _bulkWorking
                    ? null
                    : _searchMode
                        ? () => _performSearch(_searchController.text)
                        : _loadFolder,
                icon: const Icon(Icons.refresh_rounded),
              ),
              if (!_searchMode)
                IconButton(
                  tooltip: 'Create folder',
                  onPressed: _bulkWorking ? null : _createFolder,
                  icon: const Icon(Icons.create_new_folder_outlined),
                ),
            ],
          ],
        ),
        body: Column(
          children: [
            if (_selection.hasSelection)
              AndroidBulkSelectionToolbar(
                selectedCount: _selection.selectedCount,
                allSelected: allVisibleSelected,
                isWorking: _bulkWorking,
                onSelectAll: _selectAllVisible,
                onCopy: () => _runBulkCopyOrMove(move: false),
                onMove: () => _runBulkCopyOrMove(move: true),
                onDelete: _runBulkDelete,
                onCancel: _bulkWorking ? () {} : _selection.clear,
              ),
            if (_searchMode)
              _buildSearchField()
            else
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: AndroidFolderBreadcrumbs(
                  currentPath: _currentPath,
                  storageRoot: _root,
                  onNavigate: _navigateToBreadcrumb,
                ),
              ),
            if (_searchMode && _searchController.text.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '${_searchResults.length} results',
                    style: const TextStyle(
                      color: Colors.white54,
                      fontSize: 12,
                    ),
                  ),
                ),
              ),
            Expanded(
              child: visibleLoading
                  ? const Center(
                      child: CircularProgressIndicator(
                        color: Color(0xFFAA96FF),
                      ),
                    )
                  : visibleError != null
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              visibleError,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.white54,
                              ),
                            ),
                          ),
                        )
                      : _searchMode &&
                              _searchController.text.trim().isEmpty
                          ? const Center(
                              child: Text(
                                'Search all shared internal storage',
                                style: TextStyle(
                                  color: Colors.white54,
                                ),
                              ),
                            )
                          : RefreshIndicator(
                              onRefresh: _searchMode
                                  ? () => _performSearch(
                                        _searchController.text,
                                      )
                                  : _loadFolder,
                              color: const Color(0xFFAA96FF),
                              child: _viewMode == AndroidFileViewMode.grid &&
                                      !_searchMode
                                  ? _buildEntryGrid(visibleEntries)
                                  : _buildEntryList(visibleEntries),
                            ),
            ),
          ],
        ),
      ),
    );
  }
}
