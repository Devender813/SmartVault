
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';

import '../../main.dart';

import '../operations/operation_center_screen.dart';
import '../operations/operation_manager.dart';
import '../operations/operation_models.dart';

import 'android_shared_storage_service.dart';
import 'android_folder_picker_dialog.dart';
import 'android_storage_search_service.dart';
import 'android_selection_controller.dart';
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
  static const _background = Color(0xFF101116);
  static const _surface = Color(0xFF1B1C24);
  static const _accent = Color(0xFFAA96FF);
  static const _muted = Color(0xFF9B9CA8);
  static const _warning = Color(0xFFFFC078);

  String get _root =>
      AndroidSharedStorageService.storageRoot;

  late String _currentPath;

  final TextEditingController _searchController =
      TextEditingController();

  final AndroidSelectionController _selection =
      AndroidSelectionController();

  OperationManager? _manager;

  final Set<String> _observedTerminalOperations = {};

  Timer? _refreshTimer;

  List<AndroidStorageEntry> _entries = [];
  List<AndroidStorageEntry> _searchResults = [];

  bool _loading = true;
  bool _searching = false;
  bool _searchMode = false;
  bool _foldersFirst = true;
  bool _ascending = true;

  // This only protects operation submission.
  // It does not lock browsing during transfers.
  bool _submitting = false;

  int _folderRequestId = 0;
  int _searchRequestId = 0;

  StorageSortMode _sortMode =
      StorageSortMode.name;

  AndroidFileViewMode _viewMode =
      AndroidFileViewMode.list;

  String? _error;
  String? _searchError;

  bool get _atRoot =>
      _normalizePath(_currentPath) ==
      _normalizePath(_root);

  @override
  void initState() {
    super.initState();

    final initialPath =
        widget.initialPath ?? _root;

    _currentPath = _isInsideStorage(initialPath)
        ? _normalizePath(initialPath)
        : _normalizePath(_root);

    _selection.addListener(
      _onSelectionChanged,
    );

    _loadFolder();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    final manager =
        OperationManagerScope.maybeOf(context);

    if (identical(manager, _manager)) {
      return;
    }

    _manager?.removeListener(
      _onOperationsChanged,
    );

    _manager = manager;

    _observedTerminalOperations.clear();

    if (manager != null) {
      for (final operation in manager.history) {
        _observedTerminalOperations.add(
          operation.request.id,
        );
      }

      manager.addListener(
        _onOperationsChanged,
      );
    }
  }

  @override
  void dispose() {
    _folderRequestId++;
    _searchRequestId++;

    _refreshTimer?.cancel();

    _manager?.removeListener(
      _onOperationsChanged,
    );

    _selection.removeListener(
      _onSelectionChanged,
    );

    _selection.dispose();
    _searchController.dispose();

    super.dispose();
  }

  void _onSelectionChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  void _onOperationsChanged() {
    if (!mounted) return;

    final manager = _manager;

    if (manager == null) return;

    bool refreshRequired = false;

    for (final operation in manager.history) {
      if (operation.request.backend !=
          OperationBackend.androidSharedStorage) {
        continue;
      }

      if (!operation.isTerminal) {
        continue;
      }

      final isNew =
          _observedTerminalOperations.add(
        operation.request.id,
      );

      if (isNew) {
        refreshRequired = true;
      }
    }

    if (refreshRequired) {
      _refreshTimer?.cancel();

      _refreshTimer = Timer(
        const Duration(milliseconds: 350),
        () {
          if (!mounted) return;

          _selection.clear();

          unawaited(
            _refreshVisibleContent(),
          );
        },
      );
    }
  }

  String _normalizePath(String path) {
    var normalized =
        path.replaceAll('\\', '/');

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
    if (path.trim().isEmpty ||
        path.contains('\u0000')) {
      return false;
    }

    final normalizedRoot =
        _normalizePath(_root);

    final normalizedPath =
        _normalizePath(path);

    if (normalizedPath != normalizedRoot &&
        !normalizedPath.startsWith(
          '$normalizedRoot/',
        )) {
      return false;
    }

    if (normalizedPath == normalizedRoot) {
      return true;
    }

    final relativePath =
        normalizedPath.substring(
      normalizedRoot.length + 1,
    );

    return relativePath.split('/').every(
      (segment) =>
          segment.isNotEmpty &&
          segment != '.' &&
          segment != '..',
    );
  }

  List<AndroidStorageEntry>
      get _visibleEntries =>
          _searchMode
              ? _searchResults
              : _entries;

  String get _folderName {
    if (_atRoot) {
      return 'Internal storage';
    }

    final segments = _currentPath
        .split('/')
        .where((segment) => segment.isNotEmpty)
        .toList();

    return segments.isEmpty
        ? 'Folder'
        : segments.last;
  }

  Future<void> _navigateToBreadcrumb(
    String path,
  ) async {
    if (!_isInsideStorage(path)) {
      _showMessage(
        'This location is outside '
        'shared internal storage.',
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
    if (!mounted) return;

    final requestId = ++_folderRequestId;

    final requestedPath = _currentPath;

    if (!_isInsideStorage(requestedPath)) {
      setState(() {
        _error =
            'This location is outside '
            'shared internal storage.';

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
          await AndroidSharedStorageService
              .listFolder(requestedPath);

      if (!mounted ||
          requestId != _folderRequestId) {
        return;
      }

      setState(() {
        _entries = _sortEntries(entries);
        _loading = false;
      });
    } catch (error) {
      if (!mounted ||
          requestId != _folderRequestId) {
        return;
      }

      setState(() {
        _entries = [];
        _error = error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _performSearch(
    String query,
  ) async {
    if (!mounted) return;

    final requestId = ++_searchRequestId;

    final term = query.trim();

    if (term.isEmpty) {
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
      final results =
          await AndroidStorageSearchService.search(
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
    final sorted =
        List<AndroidStorageEntry>.from(entries);

    sorted.sort((a, b) {
      if (_foldersFirst &&
          a.isDirectory != b.isDirectory) {
        return a.isDirectory ? -1 : 1;
      }

      int comparison;

      switch (_sortMode) {
        case StorageSortMode.name:
          comparison = a.name
              .toLowerCase()
              .compareTo(
                b.name.toLowerCase(),
              );
          break;

        case StorageSortMode.size:
          comparison =
              a.size.compareTo(b.size);
          break;

        case StorageSortMode.modified:
          comparison =
              a.modified.compareTo(b.modified);
          break;
      }

      return _ascending
          ? comparison
          : -comparison;
    });

    return sorted;
  }

  void _applySorting() {
    if (!mounted) return;

    setState(() {
      _entries = _sortEntries(_entries);

      _searchResults =
          _sortEntries(_searchResults);
    });
  }

  void _showSortOptions() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: _surface,
      showDragHandle: true,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, updateSheet) {
            return SafeArea(
              child: SingleChildScrollView(
                child: Padding(
                  padding:
                      const EdgeInsets.all(20),
                  child: Column(
                    mainAxisSize:
                        MainAxisSize.min,
                    crossAxisAlignment:
                        CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Sort files',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 19,
                          fontWeight:
                              FontWeight.bold,
                        ),
                      ),

                      const SizedBox(height: 18),

                      for (final option in [
                        (
                          StorageSortMode.name,
                          'Name',
                        ),
                        (
                          StorageSortMode.size,
                          'Size',
                        ),
                        (
                          StorageSortMode.modified,
                          'Date modified',
                        ),
                      ])
                        ListTile(
                          leading: Icon(
                            _sortMode == option.$1
                                ? Icons
                                    .radio_button_checked
                                : Icons
                                    .radio_button_unchecked,
                            color:
                                _sortMode == option.$1
                                    ? _accent
                                    : _muted,
                          ),
                          title: Text(option.$2),
                          onTap: () {
                            _sortMode = option.$1;

                            updateSheet(() {});

                            _applySorting();
                          },
                        ),

                      const Divider(
                        color: Colors.white12,
                      ),

                      SwitchListTile(
                        value: _ascending,
                        activeThumbColor: _accent,
                        title: const Text(
                          'Ascending order',
                        ),
                        onChanged: (value) {
                          _ascending = value;

                          updateSheet(() {});

                          _applySorting();
                        },
                      ),

                      SwitchListTile(
                        value: _foldersFirst,
                        activeThumbColor: _accent,
                        title: const Text(
                          'Folders first',
                        ),
                        onChanged: (value) {
                          _foldersFirst = value;

                          updateSheet(() {});

                          _applySorting();
                        },
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _toggleSearch() {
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

  void _toggleSelection(
    AndroidStorageEntry entry,
  ) {
    if (_submitting) return;

    _selection.toggle(entry.path);
  }

  void _selectAllVisible() {
    if (_submitting) return;

    final allSelected =
        _visibleEntries.isNotEmpty &&
            _visibleEntries.every(
              (entry) =>
                  _selection.isSelected(
                entry.path,
              ),
            );

    if (allSelected) {
      _selection.removeAll(
        _visibleEntries.map(
          (entry) => entry.path,
        ),
      );
    } else {
      _selection.selectAll(
        _visibleEntries,
      );
    }
  }

  Future<void> _openDetails(
    AndroidStorageEntry entry,
  ) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (context) =>
            AndroidFileDetailsScreen(
          entry: entry,
        ),
      ),
    );
  }

  Future<void> _openEntry(
    AndroidStorageEntry entry,
  ) async {
    if (_selection.hasSelection) {
      _toggleSelection(entry);

      return;
    }

    if (entry.isDirectory) {
      await _navigateToBreadcrumb(
        entry.path,
      );

      return;
    }

    try {
      final result =
          await OpenFilex.open(entry.path);

      if (!mounted) return;

      if (result.type != ResultType.done) {
        _showMessage(
          result.message.isEmpty
              ? 'Unable to open file.'
              : result.message,
        );
      }
    } catch (error) {
      _showMessage(
        'Could not open file: $error',
      );
    }
  }

  Future<void> _goBack() async {
    if (_atRoot) {
      if (mounted) {
        Navigator.maybePop(context);
      }

      return;
    }

    final parent = _normalizePath(
      Directory(_currentPath).parent.path,
    );

    if (!_isInsideStorage(parent)) {
      return;
    }

    await _navigateToBreadcrumb(parent);
  }

  Future<void> _openOperationCenter() async {
    if (_manager == null) {
      _showMessage(
        'Operation Manager is unavailable.',
      );

      return;
    }

    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            const OperationCenterScreen(),
      ),
    );

    if (!mounted) return;

    await _refreshVisibleContent();
  }

  OperationItem _toOperationItem(
    AndroidStorageEntry entry,
  ) {
    return OperationItem(
      source: entry.path,
      name: entry.name,
      isDirectory: entry.isDirectory,
      sizeBytes: entry.isDirectory
          ? null
          : entry.size,
    );
  }

  Future<List<OperationItem>>
      _getSelectedItems() async {
    final paths =
        _selection.selectedPaths.toList();

    final knownEntries =
        <String, AndroidStorageEntry>{
      for (final entry in _entries)
        entry.path: entry,

      for (final entry in _searchResults)
        entry.path: entry,
    };

    final items = <OperationItem>[];

    for (final path in paths) {
      if (!_isInsideStorage(path) ||
          _normalizePath(path) ==
              _normalizePath(_root)) {
        throw StateError(
          'Invalid selected item: $path',
        );
      }

      final type =
          await FileSystemEntity.type(
        path,
        followLinks: false,
      );

      if (type != FileSystemEntityType.file &&
          type !=
              FileSystemEntityType.directory) {
        throw StateError(
          'Selected item is unavailable '
          'or unsupported: $path',
        );
      }

      final knownEntry = knownEntries[path];

      final isDirectory =
          type == FileSystemEntityType.directory;

      if (knownEntry != null &&
          knownEntry.isDirectory != isDirectory) {
        throw StateError(
          'Selected item has changed: $path',
        );
      }

      final name = knownEntry?.name ??
          _normalizePath(path).split('/').last;

      int? size;

      if (!isDirectory) {
        size = await File(path).length();
      }

      items.add(
        OperationItem(
          source: path,
          name: name,
          isDirectory: isDirectory,
          sizeBytes: size,
        ),
      );
    }

    return items;
  }

  bool _validateDestination(
    List<OperationItem> items,
    String destination,
  ) {
    if (!_isInsideStorage(destination)) {
      _showMessage(
        'Invalid destination folder.',
      );

      return false;
    }

    final normalizedDestination =
        _normalizePath(destination);

    for (final item in items) {
      final source =
          _normalizePath(item.source);

      if (normalizedDestination == source ||
          (item.isDirectory &&
              normalizedDestination.startsWith(
                '$source/',
              ))) {
        _showMessage(
          'The destination cannot be '
          'the selected item or its subfolder.',
        );

        return false;
      }
    }

    return true;
  }

  bool _enqueueOperation({
    required OperationType type,
    required List<OperationItem> items,
    String? destination,
    String? newName,
  }) {
    if (!mounted || items.isEmpty) {
      return false;
    }

    final manager = _manager;

    if (manager == null ||
        !manager.isInitialized) {
      _showMessage(
        'Operation Manager is not ready.',
      );

      return false;
    }

    if (manager.isPersistenceBlocked) {
      _showMessage(
        'Operation history requires attention. '
        'New operations are unavailable.',
      );

      return false;
    }

    try {
      final request = OperationRequest(
        id: manager.generateId(),
        type: type,
        backend:
            OperationBackend.androidSharedStorage,
        items: items,
        destination: destination,
        newName: newName,
        conflictPolicy:
            OperationConflictPolicy.ask,
      );

      manager.enqueue(request);

      _selection.clear();

      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              '${request.title} added '
              'to Operation Center.',
            ),
            action: SnackBarAction(
              label: 'View',
              textColor: _accent,
              onPressed: () {
                if (mounted) {
                  _openOperationCenter();
                }
              },
            ),
          ),
        );

      return true;
    } catch (error) {
      _showMessage(
        'Could not queue operation: $error',
      );

      return false;
    }
  }

  Future<void> _submit(
    Future<void> Function() action,
  ) async {
    if (_submitting || !mounted) {
      return;
    }

    setState(() {
      _submitting = true;
    });

    try {
      await action();
    } catch (error) {
      _showMessage(
        'Unable to prepare operation: $error',
      );
    } finally {
      if (mounted) {
        setState(() {
          _submitting = false;
        });
      }
    }
  }

  Future<void> _createFolder() async {
    await _submit(() async {
      final parentPath = _currentPath;

      final name = await _textDialog(
        title: 'Create folder',
        hint: 'Folder name',
        action: 'Create',
      );

      if (!mounted ||
          name == null ||
          name.trim().isEmpty) {
        return;
      }

      _enqueueOperation(
        type: OperationType.createFolder,
        items: [
          OperationItem(
            source: parentPath,
            name: parentPath ==
                    _normalizePath(_root)
                ? 'Internal storage'
                : parentPath.split('/').last,
            isDirectory: true,
          ),
        ],
        newName: name.trim(),
      );
    });
  }

  Future<String?> _textDialog({
    required String title,
    required String hint,
    required String action,
    String initialValue = '',
  }) async {
    final formKey = GlobalKey<FormState>();

    String value = initialValue;

    return showDialog<String>(
      context: context,
      builder: (dialogContext) {
        void submit() {
          if (formKey.currentState?.validate() !=
              true) {
            return;
          }

          Navigator.pop(
            dialogContext,
            value.trim(),
          );
        }

        return AlertDialog(
          backgroundColor: _surface,
          shape: RoundedRectangleBorder(
            borderRadius:
                BorderRadius.circular(20),
          ),
          title: Text(title),
          content: Form(
            key: formKey,
            child: TextFormField(
              initialValue: initialValue,
              autofocus: true,
              textInputAction:
                  TextInputAction.done,
              decoration: InputDecoration(
                hintText: hint,
                filled: true,
                fillColor:
                    const Color(0xFF24252E),
                border: OutlineInputBorder(
                  borderRadius:
                      BorderRadius.circular(12),
                ),
              ),
              validator: (input) {
                final name =
                    input?.trim() ?? '';

                if (name.isEmpty) {
                  return 'Enter a name.';
                }

                if (name == '.' ||
                    name == '..' ||
                    name.contains('/') ||
                    name.contains('\\') ||
                    name.contains('\u0000')) {
                  return 'Enter a valid name.';
                }

                return null;
              },
              onChanged: (input) {
                value = input;
              },
              onFieldSubmitted: (_) => submit(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () =>
                  Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),

            FilledButton(
              onPressed: submit,
              child: Text(action),
            ),
          ],
        );
      },
    );
  }

  Future<void> _renameEntry(
    AndroidStorageEntry entry,
  ) async {
    await _submit(() async {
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

      _enqueueOperation(
        type: OperationType.rename,
        items: [
          _toOperationItem(entry),
        ],
        newName: name.trim(),
      );
    });
  }

  Future<bool> _confirmDelete(
    int count,
  ) async {
    final confirmed =
        await showDialog<bool>(
      context: context,
      builder: (dialogContext) =>
          AlertDialog(
        backgroundColor: _surface,
        shape: RoundedRectangleBorder(
          borderRadius:
              BorderRadius.circular(20),
        ),
        title: Row(
          children: [
            const Icon(
              Icons.delete_outline_rounded,
              color: Color(0xFFFF7474),
            ),

            const SizedBox(width: 10),

            Expanded(
              child: Text(
                count == 1
                    ? 'Delete selected item?'
                    : 'Delete $count items?',
              ),
            ),
          ],
        ),
        content: const Text(
          'The selected files and folders '
          'will be permanently deleted. '
          'This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(
              dialogContext,
              false,
            ),
            child: const Text('Cancel'),
          ),

          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor:
                  const Color(0xFFFF7474),
              foregroundColor: Colors.black,
            ),
            onPressed: () => Navigator.pop(
              dialogContext,
              true,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    return confirmed == true;
  }

  Future<void> _deleteEntry(
    AndroidStorageEntry entry,
  ) async {
    await _submit(() async {
      final confirmed =
          await _confirmDelete(1);

      if (!mounted || !confirmed) {
        return;
      }

      _enqueueOperation(
        type: OperationType.delete,
        items: [
          _toOperationItem(entry),
        ],
      );
    });
  }

  Future<void> _runBulkDelete() async {
    await _submit(() async {
      final items =
          await _getSelectedItems();

      if (!mounted || items.isEmpty) {
        return;
      }

      final confirmed =
          await _confirmDelete(items.length);

      if (!mounted || !confirmed) {
        return;
      }

      _enqueueOperation(
        type: OperationType.delete,
        items: items,
      );
    });
  }

  Future<void> _runBulkCopyOrMove({
    required bool move,
  }) async {
    await _submit(() async {
      final items =
          await _getSelectedItems();

      if (!mounted || items.isEmpty) {
        return;
      }

      await _chooseTransferDestination(
        items: items,
        move: move,
      );
    });
  }

  Future<void> _copyOrMoveEntry(
    AndroidStorageEntry entry, {
    required bool move,
  }) async {
    await _submit(() async {
      await _chooseTransferDestination(
        items: [
          _toOperationItem(entry),
        ],
        move: move,
      );
    });
  }

  Future<void> _chooseTransferDestination({
    required List<OperationItem> items,
    required bool move,
  }) async {
    final destination =
        await AndroidFolderPickerDialog.show(
      context,
      initialPath: _root,
      startFromRoot: true,
    );

    if (!mounted || destination == null) {
      return;
    }

    final normalizedDestination =
        _normalizePath(destination);

    if (!_validateDestination(
      items,
      normalizedDestination,
    )) {
      return;
    }

    _enqueueOperation(
      type: move
          ? OperationType.move
          : OperationType.copy,
      items: items,
      destination: normalizedDestination,
    );
  }

  Future<void> _refreshVisibleContent() async {
    if (!mounted) return;

    await _loadFolder();

    if (!mounted) return;

    if (_searchMode &&
        _searchController.text.trim().isNotEmpty) {
      await _performSearch(
        _searchController.text,
      );
    }
  }

  void _handleEntryAction(
    AndroidStorageEntry entry,
    String action,
  ) {
    if (_submitting &&
        action != 'details') {
      return;
    }

    switch (action) {
      case 'details':
        _openDetails(entry);
        break;

      case 'rename':
        _renameEntry(entry);
        break;

      case 'copy':
        _copyOrMoveEntry(
          entry,
          move: false,
        );
        break;

      case 'move':
        _copyOrMoveEntry(
          entry,
          move: true,
        );
        break;

      case 'delete':
        _deleteEntry(entry);
        break;
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
        .showSnackBar(
      SnackBar(
        content: Text(message),
      ),
    );
  }

  Widget _buildSearchField() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        16,
        4,
        16,
        12,
      ),
      child: TextField(
        controller: _searchController,
        autofocus: true,
        onChanged: (query) {
          _selection.clear();

          _performSearch(query);
        },
        style: const TextStyle(
          color: Colors.white,
        ),
        decoration: InputDecoration(
          hintText:
              'Search files and folders...',
          hintStyle: const TextStyle(
            color: Colors.white38,
          ),
          prefixIcon: const Icon(
            Icons.search_rounded,
            color: _accent,
          ),
          suffixIcon: IconButton(
            onPressed: () {
              _selection.clear();

              _searchController.clear();

              _performSearch('');
            },
            icon: const Icon(
              Icons.close_rounded,
            ),
          ),
          filled: true,
          fillColor: _surface,
          border: OutlineInputBorder(
            borderRadius:
                BorderRadius.circular(14),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
  }

  Widget _buildEntryList(
    List<AndroidStorageEntry> entries,
  ) {
    if (entries.isEmpty) {
      return _buildEmptyState();
    }

    return ListView.builder(
      physics:
          const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(
        bottom: 16,
      ),
      itemCount: entries.length,
      itemBuilder: (context, index) {
        final entry = entries[index];

        return KeyedSubtree(
          key: ValueKey(entry.path),
          child: AndroidSelectableFileTile(
            entry: entry,
            selected:
                _selection.isSelected(
              entry.path,
            ),
            selectionMode:
                _selection.hasSelection,
            onTap: () => _openEntry(entry),
            onLongPress: () =>
                _toggleSelection(entry),
            onAction: (action) =>
                _handleEntryAction(
              entry,
              action,
            ),
          ),
        );
      },
    );
  }

  Widget _buildEntryGrid(
    List<AndroidStorageEntry> entries,
  ) {
    if (entries.isEmpty) {
      return _buildEmptyState();
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns =
            constraints.maxWidth >= 800
                ? 5
                : constraints.maxWidth >= 550
                    ? 4
                    : 3;

        return GridView.builder(
          physics:
              const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(
            14,
            4,
            14,
            16,
          ),
          gridDelegate:
              SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            childAspectRatio: 0.82,
          ),
          itemCount: entries.length,
          itemBuilder: (context, index) {
            final entry = entries[index];

            return KeyedSubtree(
              key: ValueKey(entry.path),
              child: AndroidGridFileTile(
                entry: entry,
                selected:
                    _selection.isSelected(
                  entry.path,
                ),
                selectionMode:
                    _selection.hasSelection,
                onTap: () => _openEntry(entry),
                onLongPress: () =>
                    _toggleSelection(entry),
                onAction: (action) =>
                    _handleEntryAction(
                  entry,
                  action,
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildEmptyState() {
    return LayoutBuilder(
      builder: (context, constraints) {
        return ListView(
          physics:
              const AlwaysScrollableScrollPhysics(),
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(
                minHeight:
                    constraints.maxHeight,
              ),
              child: Center(
                child: Padding(
                  padding:
                      const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize:
                        MainAxisSize.min,
                    children: [
                      Container(
                        width: 76,
                        height: 76,
                        decoration: BoxDecoration(
                          color: _accent.withValues(
                            alpha: 0.10,
                          ),
                          borderRadius:
                              BorderRadius.circular(
                            22,
                          ),
                        ),
                        child: Icon(
                          _searchMode
                              ? Icons.search_off_rounded
                              : Icons.folder_open_rounded,
                          color: _accent,
                          size: 36,
                        ),
                      ),

                      const SizedBox(height: 18),

                      Text(
                        _searchMode
                            ? 'No matching files'
                            : 'This folder is empty',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight:
                              FontWeight.w600,
                        ),
                      ),

                      const SizedBox(height: 8),

                      Text(
                        _searchMode
                            ? 'Try a different search term.'
                            : 'Create a folder or move '
                                'files here.',
                        textAlign:
                            TextAlign.center,
                        style: const TextStyle(
                          color: _muted,
                          fontSize: 12,
                        ),
                      ),

                      if (!_searchMode) ...[
                        const SizedBox(height: 16),

                        OutlinedButton.icon(
                          onPressed: _submitting
                              ? null
                              : _createFolder,
                          icon: const Icon(
                            Icons
                                .create_new_folder_outlined,
                            size: 18,
                          ),
                          label: const Text(
                            'New folder',
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildOperationButton() {
    final manager = _manager;

    if (manager == null) {
      return const SizedBox.shrink();
    }

    final count =
        manager.activeOperations.length;

    final attention =
        manager.attentionRequiredCount > 0 ||
            manager.persistenceError != null ||
            manager.activeOperations.any(
              (operation) =>
                  operation.status ==
                  OperationStatus.waitingForConflict,
            );

    return Stack(
      clipBehavior: Clip.none,
      children: [
        IconButton(
          tooltip: 'Operation Center',
          onPressed: _openOperationCenter,
          icon: Icon(
            Icons.swap_horiz_rounded,
            color: attention
                ? _warning
                : _accent,
          ),
        ),

        if (count > 0 || attention)
          Positioned(
            top: 4,
            right: 4,
            child: IgnorePointer(
              child: Container(
                constraints:
                    const BoxConstraints(
                  minWidth: 16,
                  minHeight: 16,
                ),
                padding:
                    const EdgeInsets.symmetric(
                  horizontal: 4,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: attention
                      ? _warning
                      : _accent,
                  borderRadius:
                      BorderRadius.circular(10),
                ),
                child: Text(
                  attention
                      ? '!'
                      : count > 99
                          ? '99+'
                          : '$count',
                  textAlign:
                      TextAlign.center,
                  style: const TextStyle(
                    color: _background,
                    fontSize: 9,
                    fontWeight:
                        FontWeight.bold,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildLiveOperationPanel() {
    final manager = _manager;

    if (manager == null) {
      return const SizedBox.shrink();
    }

    final active = manager.activeOperation;

    final queued = manager.queuedCount;

    final attention =
        manager.attentionRequiredCount;

    final persistenceError =
        manager.persistenceError != null ||
            manager.isPersistenceBlocked;

    if (active == null &&
        queued == 0 &&
        attention == 0 &&
        !persistenceError) {
      return const SizedBox.shrink();
    }

    final needsDecision =
        active?.status ==
            OperationStatus.waitingForConflict;

    final warning = needsDecision ||
        attention > 0 ||
        persistenceError;

    final color =
        warning ? _warning : _accent;

    final progress = active?.progress;

    final progressValue =
        progress?.byteProgress ??
            progress?.itemProgress;

    final indeterminate =
        active?.status ==
            OperationStatus.preparing ||
        (active?.status ==
                OperationStatus.running &&
            progressValue == null);

    String title;

    String subtitle;

    if (active != null) {
      title = active.request.title;

      subtitle = active.statusLabel;

      if (queued > 0) {
        subtitle += ' • $queued queued';
      }
    } else if (persistenceError) {
      title = 'Operation storage warning';

      subtitle =
          'Open Operation Center for details.';
    } else if (attention > 0) {
      title = '$attention '
          '${attention == 1 ? 'operation needs' : 'operations need'} attention';

      subtitle =
          'Review interrupted operations.';
    } else {
      title = '$queued queued '
          '${queued == 1 ? 'operation' : 'operations'}';

      subtitle = 'Waiting for execution.';
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(
        14,
        0,
        14,
        10,
      ),
      decoration: BoxDecoration(
        color: const Color(0xFF242033),
        borderRadius:
            BorderRadius.circular(14),
        border: Border.all(
          color: color.withValues(
            alpha: 0.16,
          ),
        ),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius:
            BorderRadius.circular(14),
        child: InkWell(
          onTap: _openOperationCenter,
          borderRadius:
              BorderRadius.circular(14),
          child: Padding(
            padding:
                const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment:
                  CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      warning
                          ? Icons.warning_amber_rounded
                          : Icons.swap_horiz_rounded,
                      color: color,
                      size: 23,
                    ),

                    const SizedBox(width: 10),

                    Expanded(
                      child: Column(
                        crossAxisAlignment:
                            CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 1,
                            overflow:
                                TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight:
                                  FontWeight.w600,
                            ),
                          ),

                          const SizedBox(height: 4),

                          Text(
                            subtitle,
                            maxLines: 1,
                            overflow:
                                TextOverflow.ellipsis,
                            style: TextStyle(
                              color: color,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),

                    if (progressValue != null &&
                        !indeterminate)
                      Text(
                        '${(progressValue * 100).toStringAsFixed(0)}%',
                        style: TextStyle(
                          color: color,
                          fontSize: 12,
                          fontWeight:
                              FontWeight.w700,
                        ),
                      ),

                    const SizedBox(width: 5),

                    Icon(
                      Icons.chevron_right_rounded,
                      color: color,
                      size: 22,
                    ),
                  ],
                ),

                if (active != null &&
                    !active.isTerminal &&
                    active.status !=
                        OperationStatus.queued) ...[
                  const SizedBox(height: 12),

                  ClipRRect(
                    borderRadius:
                        BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      minHeight: 5,
                      value: indeterminate
                          ? null
                          : progressValue ?? 0,
                      backgroundColor:
                          const Color(0xFF383442),
                      valueColor:
                          AlwaysStoppedAnimation<Color>(
                        color,
                      ),
                    ),
                  ),
                ],

                if (progress?.currentItem !=
                    null) ...[
                  const SizedBox(height: 8),

                  Text(
                    progress!.currentItem!,
                    maxLines: 1,
                    overflow:
                        TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: _muted,
                      fontSize: 11,
                    ),
                  ),
                ],

                if (active != null &&
                    progress != null &&
                    active.capabilities
                        .supportsByteProgress &&
                    active.status ==
                        OperationStatus.running &&
                    progress.bytesPerSecond > 0 &&
                    progress.bytesPerSecond
                        .isFinite) ...[
                  const SizedBox(height: 8),

                  Wrap(
                    spacing: 12,
                    runSpacing: 4,
                    children: [
                      Text(
                        '${_formatBytes(progress.bytesPerSecond.round())}/s',
                        style: const TextStyle(
                          color: _muted,
                          fontSize: 11,
                        ),
                      ),

                      if (progress.estimatedRemaining !=
                          null)
                        Text(
                          '${_formatDuration(progress.estimatedRemaining!)} left',
                          style: const TextStyle(
                            color: _muted,
                            fontSize: 11,
                          ),
                        ),
                    ],
                  ),
                ],

                if (needsDecision) ...[
                  const SizedBox(height: 8),

                  const Text(
                    'Tap to resolve the '
                    'destination conflict.',
                    style: TextStyle(
                      color: _warning,
                      fontSize: 11,
                    ),
                  ),
                ],

                if (attention > 0 &&
                    active != null) ...[
                  const SizedBox(height: 8),

                  Text(
                    '$attention '
                    '${attention == 1 ? 'operation needs' : 'operations need'} review.',
                    style: const TextStyle(
                      color: _warning,
                      fontSize: 11,
                    ),
                  ),
                ],

                if (persistenceError &&
                    active != null) ...[
                  const SizedBox(height: 8),

                  const Text(
                    'Operation history storage '
                    'requires attention.',
                    style: TextStyle(
                      color: _warning,
                      fontSize: 11,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) {
      return '$bytes B';
    }

    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }

    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }

    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  String _formatDuration(Duration duration) {
    final hours = duration.inHours;

    final minutes =
        duration.inMinutes.remainder(60);

    final seconds =
        duration.inSeconds.remainder(60);

    if (hours > 0) {
      return '${hours}h ${minutes}m';
    }

    if (minutes > 0) {
      return '${minutes}m ${seconds}s';
    }

    return '${seconds}s';
  }

  Widget _buildFolderSummary() {
    final count = _visibleEntries.length;

    final folderCount = _visibleEntries
        .where((entry) => entry.isDirectory)
        .length;

    final fileCount = count - folderCount;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        18,
        0,
        18,
        10,
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              _searchMode
                  ? '$count results'
                  : '$folderCount folders'
                      ' • $fileCount files',
              style: const TextStyle(
                color: _muted,
                fontSize: 11,
              ),
            ),
          ),

          if (!_searchMode)
            Text(
              switch (_sortMode) {
                StorageSortMode.name =>
                  'Name',
                StorageSortMode.size =>
                  'Size',
                StorageSortMode.modified =>
                  'Modified',
              },
              style: const TextStyle(
                color: _muted,
                fontSize: 11,
              ),
            ),

          if (!_searchMode) ...[
            const SizedBox(width: 4),

            Icon(
              _ascending
                  ? Icons.arrow_upward_rounded
                  : Icons.arrow_downward_rounded,
              color: _muted,
              size: 13,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildErrorState(
    String error,
  ) {
    return Center(
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize:
                MainAxisSize.min,
            children: [
              const Icon(
                Icons.folder_off_rounded,
                color: _warning,
                size: 42,
              ),

              const SizedBox(height: 16),

              const Text(
                'Unable to load files',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight:
                      FontWeight.w600,
                ),
              ),

              const SizedBox(height: 8),

              Text(
                error,
                textAlign:
                    TextAlign.center,
                style: const TextStyle(
                  color: _muted,
                  fontSize: 12,
                ),
              ),

              const SizedBox(height: 16),

              OutlinedButton.icon(
                onPressed:
                    _refreshVisibleContent,
                icon: const Icon(
                  Icons.refresh_rounded,
                  size: 18,
                ),
                label: const Text('Retry'),
              ),

              if (!_atRoot)
                TextButton.icon(
                  onPressed: () =>
                      _navigateToBreadcrumb(
                    _root,
                  ),
                  icon: const Icon(
                    Icons.home_outlined,
                    size: 18,
                  ),
                  label: const Text(
                    'Internal storage',
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFileContent({
    required List<AndroidStorageEntry> entries,
    required bool loading,
    required String? error,
  }) {
    if (loading) {
      return const Center(
        child: CircularProgressIndicator(
          color: _accent,
        ),
      );
    }

    if (error != null) {
      return _buildErrorState(error);
    }

    if (_searchMode &&
        _searchController.text.trim().isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.search_rounded,
                color: _accent,
                size: 48,
              ),

              SizedBox(height: 16),

              Text(
                'Search internal storage',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),

              SizedBox(height: 8),

              Text(
                'Find files and folders '
                'across shared storage.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: _muted,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _searchMode
          ? () => _performSearch(
                _searchController.text,
              )
          : _loadFolder,
      color: _accent,
      child: _viewMode ==
                  AndroidFileViewMode.grid &&
              !_searchMode
          ? _buildEntryGrid(entries)
          : _buildEntryList(entries),
    );
  }

  void _handleMenuAction(String action) {
    switch (action) {
      case 'sort':
        _showSortOptions();
        break;

      case 'refresh':
        _refreshVisibleContent();
        break;

      case 'create':
        _createFolder();
        break;

      case 'home':
        _navigateToBreadcrumb(_root);
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final visibleEntries = _visibleEntries;

    final visibleLoading =
        _searchMode ? _searching : _loading;

    final visibleError =
        _searchMode ? _searchError : _error;

    final allVisibleSelected =
        visibleEntries.isNotEmpty &&
            visibleEntries.every(
              (entry) =>
                  _selection.isSelected(
                entry.path,
              ),
            );

    return PopScope(
      canPop: !_selection.hasSelection &&
          !_searchMode &&
          _atRoot,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;

        if (_selection.hasSelection) {
          _selection.clear();
        } else if (_searchMode) {
          _toggleSearch();
        } else if (!_atRoot) {
          _goBack();
        }
      },
      child: Scaffold(
        backgroundColor: _background,
        appBar: AppBar(
          backgroundColor: _background,
          leading: IconButton(
            tooltip: _selection.hasSelection
                ? 'Clear selection'
                : 'Go back',
            onPressed: _selection.hasSelection
                ? _selection.clear
                : _searchMode
                    ? _toggleSearch
                    : _goBack,
            icon: Icon(
              _selection.hasSelection ||
                      _searchMode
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
            overflow:
                TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 18,
              fontWeight:
                  FontWeight.w600,
            ),
          ),
          actions: [
            _buildOperationButton(),

            if (!_selection.hasSelection) ...[
              IconButton(
                tooltip: 'Search',
                onPressed: _toggleSearch,
                icon: const Icon(
                  Icons.search_rounded,
                ),
              ),

              if (!_searchMode)
                AndroidFileViewModeButton(
                  mode: _viewMode,
                  onChanged: (mode) {
                    setState(() {
                      _viewMode = mode;
                    });
                  },
                ),

              PopupMenuButton<String>(
                tooltip: 'More options',
                color: _surface,
                onSelected: _handleMenuAction,
                itemBuilder: (context) => [
                  const PopupMenuItem(
                    value: 'sort',
                    child: ListTile(
                      contentPadding:
                          EdgeInsets.zero,
                      leading: Icon(
                        Icons.sort_rounded,
                        color: _accent,
                      ),
                      title: Text('Sort files'),
                    ),
                  ),

                  const PopupMenuItem(
                    value: 'refresh',
                    child: ListTile(
                      contentPadding:
                          EdgeInsets.zero,
                      leading: Icon(
                        Icons.refresh_rounded,
                        color: _accent,
                      ),
                      title: Text('Refresh'),
                    ),
                  ),

                  if (!_searchMode)
                    PopupMenuItem(
                      value: 'create',
                      enabled: !_submitting,
                      child: const ListTile(
                        contentPadding:
                            EdgeInsets.zero,
                        leading: Icon(
                          Icons
                              .create_new_folder_outlined,
                          color: _accent,
                        ),
                        title: Text(
                          'Create folder',
                        ),
                      ),
                    ),

                  if (!_atRoot)
                    const PopupMenuItem(
                      value: 'home',
                      child: ListTile(
                        contentPadding:
                            EdgeInsets.zero,
                        leading: Icon(
                          Icons.home_outlined,
                          color: _accent,
                        ),
                        title: Text(
                          'Internal storage',
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
        body: SafeArea(
          top: false,
          child: Column(
            children: [
              if (_selection.hasSelection)
                AndroidBulkSelectionToolbar(
                  selectedCount:
                      _selection.selectedCount,
                  allSelected:
                      allVisibleSelected,
                  isWorking: _submitting,
                  onSelectAll:
                      _selectAllVisible,
                  onCopy: () =>
                      _runBulkCopyOrMove(
                    move: false,
                  ),
                  onMove: () =>
                      _runBulkCopyOrMove(
                    move: true,
                  ),
                  onDelete: _runBulkDelete,
                  onCancel: _selection.clear,
                ),

              if (_searchMode)
                _buildSearchField()
              else
                Padding(
                  padding:
                      const EdgeInsets.only(
                    bottom: 12,
                  ),
                  child:
                      AndroidFolderBreadcrumbs(
                    currentPath: _currentPath,
                    storageRoot: _root,
                    onNavigate:
                        _navigateToBreadcrumb,
                  ),
                ),

              _buildLiveOperationPanel(),

              if (_submitting)
                const Padding(
                  padding:
                      EdgeInsets.fromLTRB(
                    16,
                    0,
                    16,
                    8,
                  ),
                  child:
                      LinearProgressIndicator(
                    minHeight: 2,
                    color: _accent,
                  ),
                ),

              if (!visibleLoading &&
                  visibleError == null &&
                  (!_searchMode ||
                      _searchController.text
                          .trim()
                          .isNotEmpty))
                _buildFolderSummary(),

              Expanded(
                child: _buildFileContent(
                  entries: visibleEntries,
                  loading: visibleLoading,
                  error: visibleError,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
