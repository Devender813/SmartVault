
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
import 'android_saf_selection_controller.dart';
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

  final AndroidSafSelectionController _selection =
      AndroidSafSelectionController();

  List<SafDocumentFile> _entries = [];
  final List<_FolderHistory> _history = [];

  String? _currentUri;
  String _currentName = 'Phone storage';
  String _searchQuery = '';

  bool _loading = true;
  bool _busy = false;
  String? _error;

  // Prevents older folder requests from overwriting newer results.
  int _folderLoadRequestId = 0;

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
          final opened = await _loadFolder(
            savedUri,
            name: savedName ?? 'Documents',
          );

          if (opened) return;

          await AndroidFolderPreferences.clearDocumentsFolder();
        }
      } else {
        final permissions = await _saf.persistedPermissions();

        final readable = permissions
            .where((permission) => permission.read)
            .toList()
          ..sort(
            (a, b) => b.persistedTime.compareTo(a.persistedTime),
          );

        for (final permission in readable) {
          final opened = await _loadFolder(permission.uri);
          if (opened) return;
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
    if (_busy) return;

    try {
      final folder = await _saf.pickDirectory(
        writePermission: true,
        persistablePermission: true,
      );

      if (folder == null || !mounted) return;

      if (widget.documentsMode) {
        await AndroidFolderPreferences.saveDocumentsFolder(
          uri: folder.uri,
          name: folder.name,
        );
      }

      final opened = await _loadFolder(
        folder.uri,
        name: folder.name,
      );

      if (opened) {
        _history.clear();
        _selection.clear();
      }
    } catch (error) {
      if (!mounted) return;
      _showMessage('Could not select folder: $error');
    }
  }

  Future<bool> _loadFolder(
    String uri, {
    String? name,
  }) async {
    if (!mounted) return false;

    final requestId = ++_folderLoadRequestId;

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final entries = await AndroidStorageService.listFolder(uri);

      // Ignore results from an older folder request.
      if (!mounted || requestId != _folderLoadRequestId) {
        return false;
      }

      setState(() {
        _currentUri = uri;
        _currentName = name ?? _folderNameFromUri(uri);
        _entries = entries;
        _searchQuery = '';
        _loading = false;
        _error = null;
      });

      return true;
    } catch (error) {
      // An older request must not overwrite the current screen's state.
      if (!mounted || requestId != _folderLoadRequestId) {
        return false;
      }

      setState(() {
        _loading = false;
        _error = 'Unable to open folder: $error';
      });

      return false;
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
    if (_busy || index < 0 || index >= _history.length) return;

    final target = _history[index];

    final opened = await _loadFolder(
      target.uri,
      name: target.name,
    );

    if (opened && mounted) {
      setState(() {
        _history.removeRange(index, _history.length);
      });
      _selection.clear();
    }
  }

  Future<void> _openEntry(SafDocumentFile entry) async {
    if (_busy || _loading) return;

    if (_selection.hasSelection) {
      _selection.toggle(entry);
      return;
    }

    if (entry.isDir) {
      if (_currentUri == null) return;

      final previous = _FolderHistory(
        uri: _currentUri!,
        name: _currentName,
      );

      final opened = await _loadFolder(
        entry.uri,
        name: entry.name,
      );

      if (opened && mounted) {
        setState(() {
          _history.add(previous);
        });
        _selection.clear();
      }

      return;
    }

    await _openFile(entry);
  }

  // Opens a SAF document using a dedicated temporary cache directory.
  Future<void> _openFile(SafDocumentFile entry) async {
    String? destination;

    try {
      final temporaryDirectory = await getTemporaryDirectory();

      final cacheDirectory = Directory(
        '${temporaryDirectory.path}${Platform.pathSeparator}'
        'smartvault_open',
      );

      if (!await cacheDirectory.exists()) {
        await cacheDirectory.create(recursive: true);
      }

      // Remove only old SmartVault temporary copies.
      await _cleanupTemporaryFiles(cacheDirectory);

      final safeName = entry.name.replaceAll(
        RegExp(r'[<>:"/\\|?*]'),
        '_',
      );

      destination =
          '${cacheDirectory.path}${Platform.pathSeparator}'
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
      // Remove an incomplete copy if the operation failed.
      if (destination != null) {
        try {
          final partialFile = File(destination);
          if (await partialFile.exists()) {
            await partialFile.delete();
          }
        } catch (_) {
          // Ignore cleanup errors.
        }
      }

      if (!mounted) return;
      _showMessage('Could not open file: $error');
    }
  }

  // Deletes only files in SmartVault's own cache that are older than 24 hours.
  Future<void> _cleanupTemporaryFiles(
    Directory cacheDirectory,
  ) async {
    try {
      if (!await cacheDirectory.exists()) return;

      final cutoff = DateTime.now().subtract(
        const Duration(hours: 24),
      );

      await for (final entity in cacheDirectory.list()) {
        try {
          if (entity is! File) continue;

          final modified = await entity.lastModified();

          if (modified.isBefore(cutoff)) {
            await entity.delete();
          }
        } catch (_) {
          // Skip files that cannot be accessed or deleted.
        }
      }
    } catch (_) {
      // Cleanup failure must not prevent opening a document.
    }
  }

  Future<void> _goBack() async {
    if (_busy || _loading) return;

    if (_selection.hasSelection) {
      _selection.clear();
      return;
    }

    if (_history.isNotEmpty) {
      final previous = _history.last;

      final opened = await _loadFolder(
        previous.uri,
        name: previous.name,
      );

      if (opened && mounted) {
        setState(() {
          _history.removeLast();
        });
        _selection.clear();
      }

      return;
    }

    if (mounted) {
      Navigator.maybePop(context);
    }
  }

  Future<void> _refresh() async {
    if (_currentUri == null || _busy) return;

    await _loadFolder(
      _currentUri!,
      name: _currentName,
    );
  }

  Future<void> _createFolder() async {
    if (_currentUri == null || _busy || _loading) return;

    await AndroidNewFolderDialog.show(
      context: context,
      parentUri: _currentUri!,
      onCreated: () {
        _refresh();
      },
    );
  }

  void _toggleSelectAll() {
    if (_selection.selectedCount == _filteredEntries.length) {
      _selection.clear();
    } else {
      _selection.selectAll(_filteredEntries);
    }
  }

  Future<void> _bulkCopy() async {
    await _runBulkTransfer(move: false);
  }

  Future<void> _bulkMove() async {
    await _runBulkTransfer(move: true);
  }

  Future<void> _runBulkTransfer({
    required bool move,
  }) async {
    if (_busy || !_selection.hasSelection) return;

    setState(() => _busy = true);

    try {
      await AndroidBulkFileAction.show(
        context: context,
        sourceUris: _selection.selectedUris,
        move: move,
        onCompleted: () {
          _selection.clear();
        },
      );
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        await _refresh();
      }
    }
  }

  // Bulk delete with refresh after the busy state has ended.
  Future<void> _bulkDelete() async {
    if (_busy || !_selection.hasSelection) return;

    final uris = _selection.selectedUris.toList();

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
            'Are you sure you want to delete ${uris.length} items? '
            'This action cannot be undone.',
            style: const TextStyle(color: Colors.white70),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, false);
              },
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Colors.redAccent,
              ),
              onPressed: () {
                Navigator.pop(dialogContext, true);
              },
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);

    try {
      final deleted = await AndroidFileOperationsService.deleteMultiple(
        uris,
      );

      if (!mounted) return;

      _selection.clear();
      _showMessage('$deleted items deleted successfully.');
    } catch (error) {
      if (!mounted) return;

      _showMessage('Some items could not be deleted: $error');
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }

    if (mounted) {
      await _refresh();
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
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
    final hasSelection = _selection.hasSelection;

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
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
                  color: const Color(0xFF927CFF).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Icon(
                  Icons.folder_open_rounded,
                  color: Color(0xFFAA96FF),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      hasSelection
                          ? '${_selection.selectedCount} selected'
                          : widget.documentsMode
                              ? 'Documents'
                              : 'File Explorer',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _currentName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      softWrap: false,
                      style: const TextStyle(
                        color: Color(0xFFAAA8B8),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                icon: const Icon(
                  Icons.more_vert_rounded,
                  color: Color(0xFFAA96FF),
                ),
                color: const Color(0xFF242530),
                onSelected: (value) {
                  switch (value) {
                    case 'create':
                      _createFolder();
                      break;
                    case 'select':
                      _toggleSelectAll();
                      break;
                    case 'sort':
                      _showSortOptions();
                      break;
                    case 'refresh':
                      _refresh();
                      break;
                    case 'choose':
                      _chooseFolder();
                      break;
                    case 'clear':
                      _selection.clear();
                      break;
                  }
                },
                itemBuilder: (context) => [
                  if (!hasSelection)
                    const PopupMenuItem(
                      value: 'create',
                      child: Text('Create folder'),
                    ),
                  if (!hasSelection && _filteredEntries.isNotEmpty)
                    const PopupMenuItem(
                      value: 'select',
                      child: Text('Select all'),
                    ),
                  if (hasSelection)
                    const PopupMenuItem(
                      value: 'clear',
                      child: Text('Clear selection'),
                    ),
                  if (!hasSelection)
                    const PopupMenuItem(
                      value: 'sort',
                      child: Text('Sort files'),
                    ),
                  const PopupMenuItem(
                    value: 'refresh',
                    child: Text('Refresh'),
                  ),
                  const PopupMenuItem(
                    value: 'choose',
                    child: Text('Change folder'),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          TextField(
            enabled: !hasSelection && !_busy,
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
          if (_searchQuery.isEmpty) ...[
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: _createFolder,
              icon: const Icon(Icons.create_new_folder_outlined),
              label: const Text('Create folder'),
            ),
          ],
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
                  onLongPress: () {
                    if (!_busy && !_loading) {
                      _selection.toggle(entry);
                    }
                  },
                  onChanged: _refresh,
                  selected: _selection.isSelected(entry),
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
            TextButton(
              onPressed: _refresh,
              child: const Text('Try again'),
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
    final visibleEntries = _filteredEntries;

    return PopScope<void>(
      canPop: _history.isEmpty && !_selection.hasSelection,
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
              if (_selection.hasSelection &&
                  !_loading &&
                  _error == null)
                AndroidBulkSelectionActions(
                  selectedCount: _selection.selectedCount,
                  busy: _busy,
                  onCopy: _bulkCopy,
                  onMove: _bulkMove,
                  onDelete: _bulkDelete,
                  onClear: _selection.clear,
                ),
              _buildContent(),
              if (!_loading && _error == null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
                  child: Row(
                    children: [
                      Text(
                        '${visibleEntries.length} items',
                        style: const TextStyle(
                          color: Color(0xFFAAA8B8),
                          fontSize: 11,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        '${visibleEntries.where((e) => e.isDir).length} folders',
                        style: const TextStyle(
                          color: Color(0xFFAAA8B8),
                          fontSize: 11,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        '${visibleEntries.where((e) => !e.isDir).length} files',
                        style: const TextStyle(
                          color: Color(0xFFAAA8B8),
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
              if (_busy)
                const LinearProgressIndicator(
                  minHeight: 2,
                  color: Color(0xFFAA96FF),
                  backgroundColor: Color(0xFF1B1C24),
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
