
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';

import 'android_shared_storage_service.dart';
import 'android_folder_picker_dialog.dart';
import 'android_storage_search_service.dart';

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

  List<AndroidStorageEntry> _entries = [];
  List<AndroidStorageEntry> _searchResults = [];

  bool _loading = true;
  bool _searching = false;
  bool _searchMode = false;
  bool _foldersFirst = true;
  bool _ascending = true;

  StorageSortMode _sortMode = StorageSortMode.name;

  String? _error;
  String? _searchError;

  @override
  void initState() {
    super.initState();
    _currentPath = widget.initialPath ?? _root;
    _loadFolder();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String get _folderName {
    if (_currentPath == _root) return 'Internal storage';

    final segments = _currentPath
        .split('/')
        .where((segment) => segment.isNotEmpty)
        .toList();

    return segments.isEmpty ? 'Folder' : segments.last;
  }

  bool _isInsideStorage(String path) {
    final root = _root.endsWith('/') ? _root : '$_root/';
    return path == _root || path.startsWith(root);
  }

  Future<void> _loadFolder() async {
    if (!_isInsideStorage(_currentPath)) {
      if (!mounted) return;
      setState(() {
        _error = 'This location is outside shared internal storage.';
        _entries = [];
        _loading = false;
      });
      return;
    }

    if (!mounted) return;

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final entries =
          await AndroidSharedStorageService.listFolder(_currentPath);

      if (!mounted) return;

      setState(() {
        _entries = _sortEntries(entries);
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _entries = [];
        _error = error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _performSearch(String query) async {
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

      if (!mounted) return;

      setState(() {
        _searchResults = _sortEntries(results);
        _searching = false;
      });
    } catch (error) {
      if (!mounted) return;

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
    setState(() {
      _searchMode = !_searchMode;
      _searchController.clear();
      _searchResults = [];
      _searchError = null;
      _searching = false;
    });
  }

  Future<void> _openEntry(AndroidStorageEntry entry) async {
    if (entry.isDirectory) {
      setState(() {
        _currentPath = entry.path;
        _searchMode = false;
        _searchController.clear();
        _searchResults = [];
      });

      await _loadFolder();
      return;
    }

    try {
      await OpenFilex.open(entry.path);
    } catch (error) {
      _showMessage('Could not open file: $error');
    }
  }

  Future<void> _goBack() async {
    if (_currentPath == _root) return;

    final parent = Directory(_currentPath).parent.path;
    if (!_isInsideStorage(parent)) return;

    setState(() => _currentPath = parent);
    await _loadFolder();
  }

  Future<void> _createFolder() async {
    final name = await _textDialog(
      title: 'Create folder',
      hint: 'Folder name',
      action: 'Create',
    );

    if (name == null || name.trim().isEmpty) return;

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
    final name = await _textDialog(
      title: 'Rename item',
      hint: 'New name',
      action: 'Rename',
      initialValue: entry.name,
    );

    if (name == null || name.trim().isEmpty || name == entry.name) {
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

  Future<void> _deleteEntry(AndroidStorageEntry entry) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF1B1C24),
        title: const Text('Delete item?'),
        content: Text(
          'Delete "${entry.name}"? This cannot be undone.',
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

    if (confirmed != true) return;

    try {
      await AndroidSharedStorageService.delete(entry.path);
      await _refreshVisibleContent();
      _showMessage('Item deleted');
    } catch (error) {
      _showMessage('Could not delete item: $error');
    }
  }

  Future<void> _copyOrMoveEntry(
    AndroidStorageEntry entry, {
    required bool move,
  }) async {
    final destination = await AndroidFolderPickerDialog.show(
      context,
      initialPath: _currentPath,
    );

    if (destination == null) return;

    if (destination == entry.path ||
        (entry.isDirectory &&
            destination.startsWith('${entry.path}/'))) {
      _showMessage('You cannot select the item itself or its subfolder.');
      return;
    }

    try {
      if (move) {
        await AndroidSharedStorageService.move(
          sourcePath: entry.path,
          destinationFolderPath: destination,
        );
      } else if (entry.isDirectory) {
        await AndroidSharedStorageService.copyFolder(
          sourcePath: entry.path,
          destinationFolderPath: destination,
        );
      } else {
        await AndroidSharedStorageService.copyFile(
          sourcePath: entry.path,
          destinationFolderPath: destination,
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

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  IconData _iconFor(AndroidStorageEntry entry) {
    if (entry.isDirectory) return Icons.folder_rounded;

    final extension = entry.name.contains('.')
        ? entry.name.split('.').last.toLowerCase()
        : '';

    switch (extension) {
      case 'pdf':
        return Icons.picture_as_pdf_rounded;
      case 'jpg':
      case 'jpeg':
      case 'png':
      case 'webp':
        return Icons.image_rounded;
      case 'mp4':
      case 'mkv':
      case 'mov':
        return Icons.movie_rounded;
      case 'mp3':
      case 'wav':
        return Icons.audio_file_rounded;
      case 'zip':
      case 'rar':
      case '7z':
      case 'tar':
        return Icons.archive_rounded;
      default:
        return Icons.insert_drive_file_rounded;
    }
  }

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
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
      return const Center(
        child: Text(
          'No files or folders found',
          style: TextStyle(color: Colors.white54),
        ),
      );
    }

    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      itemCount: entries.length,
      itemBuilder: (context, index) {
        final entry = entries[index];

        return Container(
          margin: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 4,
          ),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.035),
            borderRadius: BorderRadius.circular(14),
          ),
          child: ListTile(
            onTap: () => _openEntry(entry),
            leading: Icon(
              _iconFor(entry),
              color: entry.isDirectory
                  ? const Color(0xFFAA96FF)
                  : Colors.lightBlueAccent,
              size: 27,
            ),
            title: Text(
              entry.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
              ),
            ),
            subtitle: Text(
              entry.isDirectory
                  ? 'Folder'
                  : _formatSize(entry.size),
              style: const TextStyle(
                color: Colors.white54,
                fontSize: 11,
              ),
            ),
            trailing: PopupMenuButton<String>(
              onSelected: (value) {
                switch (value) {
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
              },
              itemBuilder: (context) => [
                const PopupMenuItem(
                  value: 'rename',
                  child: Text('Rename'),
                ),
                const PopupMenuItem(
                  value: 'copy',
                  child: Text('Copy'),
                ),
                const PopupMenuItem(
                  value: 'move',
                  child: Text('Move'),
                ),
                const PopupMenuDivider(),
                const PopupMenuItem(
                  value: 'delete',
                  child: Text(
                    'Delete',
                    style: TextStyle(color: Colors.redAccent),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final visibleEntries = _searchMode ? _searchResults : _entries;
    final visibleLoading = _searchMode ? _searching : _loading;
    final visibleError = _searchMode ? _searchError : _error;

    return PopScope(
      canPop: !_searchMode && _currentPath == _root,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;

        if (_searchMode) {
          _toggleSearch();
        } else if (_currentPath != _root) {
          _goBack();
        }
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF101116),
        appBar: AppBar(
          backgroundColor: const Color(0xFF101116),
          leading: IconButton(
            onPressed: _searchMode
                ? _toggleSearch
                : _currentPath == _root
                    ? null
                    : _goBack,
            icon: Icon(
              _searchMode
                  ? Icons.close_rounded
                  : Icons.arrow_back_rounded,
            ),
          ),
          title: Text(
            _searchMode ? 'Search storage' : _folderName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          actions: [
            IconButton(
              tooltip: 'Search',
              onPressed: _toggleSearch,
              icon: const Icon(Icons.search_rounded),
            ),
            IconButton(
              tooltip: 'Sort',
              onPressed: _showSortOptions,
              icon: const Icon(Icons.sort_rounded),
            ),
            IconButton(
              tooltip: 'Refresh',
              onPressed: _searchMode
                  ? () => _performSearch(_searchController.text)
                  : _loadFolder,
              icon: const Icon(Icons.refresh_rounded),
            ),
            if (!_searchMode)
              IconButton(
                tooltip: 'Create folder',
                onPressed: _createFolder,
                icon: const Icon(Icons.create_new_folder_outlined),
              ),
          ],
        ),
        body: Column(
          children: [
            if (_searchMode)
              _buildSearchField()
            else
              Container(
                width: double.infinity,
                margin: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF1B1C24),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.folder_open_rounded,
                      color: Color(0xFFAA96FF),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _currentPath,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ],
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
                              child: _buildEntryList(visibleEntries),
                            ),
            ),
          ],
        ),
      ),
    );
  }
}
