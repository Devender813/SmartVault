
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:open_filex/open_filex.dart';

import '../../main.dart';
import '../operations/operation_center_screen.dart';
import '../operations/operation_manager.dart';
import '../operations/operation_models.dart';

import 'file_picker_service.dart';
import 'platform_storage_service.dart';
import 'windows_file_action_menu.dart';
import 'windows_file_metadata.dart';
import 'windows_path_bar.dart';
import 'windows_storage_status_bar.dart';

enum FileSortOption {
  nameAscending,
  nameDescending,
  sizeAscending,
  sizeDescending,
  newestFirst,
  oldestFirst,
  foldersFirst,
}

class WindowsStorageScreen extends StatefulWidget {
  final String? initialLocationName;

  const WindowsStorageScreen({
    super.key,
    this.initialLocationName,
  });

  @override
  State<WindowsStorageScreen> createState() =>
      _WindowsStorageScreenState();
}

class _WindowsStorageScreenState
    extends State<WindowsStorageScreen> {
  static const _background = Color(0xFF101116);
  static const _surface = Color(0xFF1B1C24);
  static const _primary = Color(0xFF927CFF);
  static const _accent = Color(0xFFAA96FF);
  static const _muted = Color(0xFFAAA8B8);
  static const _warning = Color(0xFFFFC078);
  static const _danger = Color(0xFFFF7474);

  List<StorageLocation> _locations = [];
  List<Directory> _drives = [];
  Directory? _currentDirectory;
  List<FileSystemEntity> _entries = [];

  final List<Directory> _history = [];
  final Map<String, FileStat> _fileStats = {};
  final Set<String> _selectedPaths = {};
  final Set<String> _observedTerminalOperations = {};

  final TextEditingController _searchController =
      TextEditingController();

  final FocusNode _searchFocusNode = FocusNode();
  final FocusNode _browserFocusNode = FocusNode();

  OperationManager? _manager;
  Timer? _refreshTimer;

  String? _selectionAnchor;
  bool _loading = true;
  bool _submitting = false;
  String? _error;
  String _title = 'This PC';
  String _searchQuery = '';

  FileSortOption _sortOption =
      FileSortOption.foldersFirst;

  int _navigationRequestId = 0;

  bool get _hasSelection =>
      _selectedPaths.isNotEmpty;

  int get _selectedCount =>
      _selectedPaths.length;

  List<FileSystemEntity> get _filteredEntries {
    final entries = _entries.where((entry) {
      return _name(entry)
          .toLowerCase()
          .contains(_searchQuery.toLowerCase());
    }).toList();

    entries.sort(_compareEntries);
    return entries;
  }

  List<FileSystemEntity> get _selectableEntries =>
      _filteredEntries.where(_isSelectable).toList();

  List<FileSystemEntity> get _selectedEntries =>
      _entries.where(_isSelected).toList();

  bool get _allVisibleSelected {
    final entries = _selectableEntries;

    return entries.isNotEmpty &&
        entries.every(_isSelected);
  }

  int get _folderCount =>
      _filteredEntries.whereType<Directory>().length;

  int get _fileCount =>
      _filteredEntries.whereType<File>().length;

  @override
  void initState() {
    super.initState();

    _loadLocations(openInitialLocation: true);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    final manager =
        OperationManagerScope.maybeOf(context);

    if (identical(manager, _manager)) return;

    _manager?.removeListener(_onOperationsChanged);

    _manager = manager;

    _observedTerminalOperations.clear();

    if (manager != null) {
      for (final operation in manager.history) {
        _observedTerminalOperations.add(
          operation.request.id,
        );
      }

      manager.addListener(_onOperationsChanged);
    }
  }

  @override
  void dispose() {
    _navigationRequestId++;

    _refreshTimer?.cancel();

    _manager?.removeListener(_onOperationsChanged);

    _searchController.dispose();
    _searchFocusNode.dispose();
    _browserFocusNode.dispose();

    super.dispose();
  }

  String _pathKey(String path) {
    var normalized =
        path.replaceAll('\\', '/').toLowerCase();

    while (normalized.length > 3 &&
        normalized.endsWith('/')) {
      normalized = normalized.substring(
        0,
        normalized.length - 1,
      );
    }

    return normalized;
  }

  bool _isSelectable(FileSystemEntity entry) {
    return entry is File || entry is Directory;
  }

  bool _isSelected(FileSystemEntity entry) {
    return _selectedPaths.contains(
      _pathKey(entry.path),
    );
  }

  void _resetSelection() {
    _selectedPaths.clear();
    _selectionAnchor = null;
  }

  void _clearSelection() {
    if (!mounted || !_hasSelection) return;

    setState(_resetSelection);
  }

  void _toggleSelection(FileSystemEntity entry) {
    if (_submitting || !_isSelectable(entry)) {
      return;
    }

    final key = _pathKey(entry.path);

    setState(() {
      if (_selectedPaths.contains(key)) {
        _selectedPaths.remove(key);
      } else {
        _selectedPaths.add(key);
      }

      _selectionAnchor = key;
    });
  }

  void _selectRange(
    FileSystemEntity entry, {
    bool additive = false,
  }) {
    if (_submitting || !_isSelectable(entry)) {
      return;
    }

    final entries = _filteredEntries;
    final targetKey = _pathKey(entry.path);

    final targetIndex = entries.indexWhere(
      (item) => _pathKey(item.path) == targetKey,
    );

    if (targetIndex < 0) return;

    final anchorIndex = entries.indexWhere(
      (item) =>
          _pathKey(item.path) == _selectionAnchor,
    );

    if (anchorIndex < 0) {
      setState(() {
        if (!additive) {
          _selectedPaths.clear();
        }

        _selectedPaths.add(targetKey);
        _selectionAnchor = targetKey;
      });

      return;
    }

    final start = anchorIndex < targetIndex
        ? anchorIndex
        : targetIndex;

    final end = anchorIndex > targetIndex
        ? anchorIndex
        : targetIndex;

    setState(() {
      if (!additive) {
        _selectedPaths.clear();
      }

      for (var index = start; index <= end; index++) {
        final item = entries[index];

        if (_isSelectable(item)) {
          _selectedPaths.add(_pathKey(item.path));
        }
      }
    });
  }

  void _selectAllVisible() {
    if (_submitting ||
        _currentDirectory == null ||
        _loading ||
        _error != null) {
      return;
    }

    final entries = _selectableEntries;

    setState(() {
      _selectedPaths
        ..clear()
        ..addAll(
          entries.map(
            (entry) => _pathKey(entry.path),
          ),
        );

      _selectionAnchor = entries.isEmpty
          ? null
          : _pathKey(entries.first.path);
    });
  }

  void _toggleSelectAll() {
    if (_submitting) return;

    if (_allVisibleSelected) {
      _clearSelection();
    } else {
      _selectAllVisible();
    }
  }

  KeyEventResult _handleKeyboardEvent(
    FocusNode node,
    KeyEvent event,
  ) {
    if (event is! KeyDownEvent) {
      return KeyEventResult.ignored;
    }

    final focusContext =
        FocusManager.instance.primaryFocus?.context;

    final editingText =
        _searchFocusNode.hasFocus ||
        (focusContext != null &&
            (focusContext.widget is EditableText ||
                focusContext
                        .findAncestorWidgetOfExactType<
                            EditableText>() !=
                    null));

    if (editingText ||
        ModalRoute.of(context)?.isCurrent != true ||
        _currentDirectory == null ||
        _loading ||
        _error != null ||
        _submitting) {
      return KeyEventResult.ignored;
    }

    final keyboard = HardwareKeyboard.instance;

    if (keyboard.isControlPressed &&
        event.logicalKey == LogicalKeyboardKey.keyA) {
      _selectAllVisible();
      return KeyEventResult.handled;
    }

    if (event.logicalKey ==
            LogicalKeyboardKey.escape &&
        _hasSelection) {
      _clearSelection();
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }

  void _handleEntryTap(FileSystemEntity entry) {
    if (_submitting) return;

    _browserFocusNode.requestFocus();

    final keyboard = HardwareKeyboard.instance;

    if (keyboard.isShiftPressed) {
      _selectRange(
        entry,
        additive: keyboard.isControlPressed,
      );

      return;
    }

    if (keyboard.isControlPressed) {
      _toggleSelection(entry);
      return;
    }

    if (_hasSelection) {
      _clearSelection();
      return;
    }

    _openEntry(entry);
  }

  void _onOperationsChanged() {
    if (!mounted) return;

    final manager = _manager;

    if (manager == null) return;

    bool refreshRequired = false;

    for (final operation in manager.history) {
      if (operation.request.backend !=
              OperationBackend.windows ||
          !operation.isTerminal) {
        continue;
      }

      if (_observedTerminalOperations.add(
        operation.request.id,
      )) {
        refreshRequired = true;
      }
    }

    if (!refreshRequired) return;

    _scheduleRefresh();
  }

  void _scheduleRefresh() {
    _refreshTimer?.cancel();

    _refreshTimer = Timer(
      const Duration(milliseconds: 350),
      () {
        if (!mounted ||
            _currentDirectory == null) {
          return;
        }

        if (_loading || _submitting) {
          _scheduleRefresh();
          return;
        }

        unawaited(_refreshCurrentDirectory());
      },
    );
  }

  Future<void> _loadLocations({
    bool openInitialLocation = false,
  }) async {
    final requestId = ++_navigationRequestId;

    if (!mounted) return;

    setState(() {
      _loading = true;
      _error = null;
      _resetSelection();
    });

    try {
      final locations =
          await PlatformStorageService
              .getQuickAccessLocations();

      if (!mounted ||
          requestId != _navigationRequestId) {
        return;
      }

      final drives = await _getAvailableDrives();

      if (!mounted ||
          requestId != _navigationRequestId) {
        return;
      }

      setState(() {
        _locations = locations;
        _drives = drives;
        _loading = false;
        _title = 'This PC';
        _currentDirectory = null;
        _entries = [];
        _fileStats.clear();
        _history.clear();
        _searchQuery = '';
        _searchController.clear();
        _resetSelection();
      });

      if (openInitialLocation &&
          widget.initialLocationName != null) {
        final matches = locations.where(
          (item) =>
              item.name.toLowerCase() ==
              widget.initialLocationName!
                  .toLowerCase(),
        );

        if (matches.isNotEmpty) {
          await _openLocation(matches.first);
        }
      }
    } catch (error) {
      if (!mounted ||
          requestId != _navigationRequestId) {
        return;
      }

      setState(() {
        _loading = false;
        _error =
            'Unable to load storage locations: $error';
      });
    }
  }

  Future<List<Directory>>
      _getAvailableDrives() async {
    final drives = <Directory>[];

    for (var code = 65; code <= 90; code++) {
      final letter = String.fromCharCode(code);
      final drive = Directory('$letter:\\');

      try {
        if (await drive.exists()) {
          drives.add(drive);
        }
      } catch (_) {
        // Skip inaccessible drives.
      }
    }

    return drives;
  }

  Future<void> _openLocation(
    StorageLocation location,
  ) async {
    await _openDirectory(
      location.directory,
      title: location.name,
    );
  }

  Future<void> _openDrive(Directory drive) async {
    await _openDirectory(
      drive,
      title: drive.path,
    );
  }

  Future<bool> _openDirectory(
    Directory directory, {
    String? title,
    bool preserveSearch = false,
    bool preserveSelection = false,
  }) async {
    final requestId = ++_navigationRequestId;

    if (!mounted) return false;

    setState(() {
      _loading = true;
      _error = null;

      if (!preserveSelection) {
        _resetSelection();
      }
    });

    try {
      final exists = await directory.exists();

      if (!mounted ||
          requestId != _navigationRequestId) {
        return false;
      }

      if (!exists) {
        throw FileSystemException(
          'This folder does not exist.',
          directory.path,
        );
      }

      final entries = await directory
          .list(followLinks: false)
          .toList();

      if (!mounted ||
          requestId != _navigationRequestId) {
        return false;
      }

      setState(() {
        _currentDirectory = directory;
        _entries = entries;
        _title = title ?? _name(directory);
        _loading = false;
        _fileStats.clear();

        if (!preserveSearch) {
          _searchQuery = '';
          _searchController.clear();
        }

        if (preserveSelection) {
          final validPaths = entries
              .where(_isSelectable)
              .map((entry) => _pathKey(entry.path))
              .toSet();

          _selectedPaths.removeWhere(
            (path) => !validPaths.contains(path),
          );

          if (!validPaths.contains(
            _selectionAnchor,
          )) {
            _selectionAnchor = null;
          }
        } else {
          _resetSelection();
        }
      });

      unawaited(
        _loadEntryStats(entries, requestId),
      );

      return true;
    } catch (error) {
      if (!mounted ||
          requestId != _navigationRequestId) {
        return false;
      }

      setState(() {
        _loading = false;
        _error = 'Unable to open this folder: $error';
        _resetSelection();
      });

      return false;
    }
  }

  Future<void> _loadEntryStats(
    List<FileSystemEntity> entries,
    int requestId,
  ) async {
    const batchSize = 64;

    final collected = <String, FileStat>{};

    for (var start = 0;
        start < entries.length;
        start += batchSize) {
      if (!mounted ||
          requestId != _navigationRequestId) {
        return;
      }

      final batch =
          entries.skip(start).take(batchSize);

      final results = await Future.wait(
        batch.map((entry) async {
          try {
            return MapEntry(
              entry.path,
              await entry.stat(),
            );
          } catch (_) {
            return null;
          }
        }),
      );

      if (!mounted ||
          requestId != _navigationRequestId) {
        return;
      }

      for (final result in results) {
        if (result != null) {
          collected[result.key] = result.value;
        }
      }
    }

    if (!mounted ||
        requestId != _navigationRequestId) {
      return;
    }

    setState(() {
      _fileStats.addAll(collected);
    });
  }

  Future<void> _navigateToPath(String path) async {
    if (_submitting) return;

    final target = Directory(path);
    final previous = _currentDirectory;

    final opened = await _openDirectory(target);

    if (!mounted || !opened) return;

    if (previous != null &&
        _pathKey(previous.path) !=
            _pathKey(target.path)) {
      _history.add(previous);
    }
  }

  Future<void> _refreshCurrentDirectory() async {
    if (_currentDirectory == null) {
      await _loadLocations();
      return;
    }

    await _openDirectory(
      _currentDirectory!,
      title: _title,
      preserveSearch: true,
      preserveSelection: true,
    );
  }

  Future<void> _goBack() async {
    if (_submitting) return;

    if (_hasSelection) {
      _clearSelection();
      return;
    }

    if (_history.isNotEmpty) {
      final previous = _history.last;

      final opened = await _openDirectory(previous);

      if (!mounted || !opened) return;

      if (_history.isNotEmpty &&
          _pathKey(_history.last.path) ==
              _pathKey(previous.path)) {
        _history.removeLast();
      }

      return;
    }

    ++_navigationRequestId;

    setState(() {
      _currentDirectory = null;
      _entries = [];
      _fileStats.clear();
      _title = 'This PC';
      _searchQuery = '';
      _searchController.clear();
      _error = null;
      _loading = false;
      _resetSelection();
    });
  }

  int _compareEntries(
    FileSystemEntity a,
    FileSystemEntity b,
  ) {
    final aIsDirectory = a is Directory;
    final bIsDirectory = b is Directory;

    if (_sortOption ==
            FileSortOption.foldersFirst &&
        aIsDirectory != bIsDirectory) {
      return aIsDirectory ? -1 : 1;
    }

    int result;

    switch (_sortOption) {
      case FileSortOption.nameAscending:
      case FileSortOption.foldersFirst:
        result = _name(a)
            .toLowerCase()
            .compareTo(_name(b).toLowerCase());
        break;

      case FileSortOption.nameDescending:
        result = _name(b)
            .toLowerCase()
            .compareTo(_name(a).toLowerCase());
        break;

      case FileSortOption.sizeAscending:
        result =
            _fileSize(a).compareTo(_fileSize(b));
        break;

      case FileSortOption.sizeDescending:
        result =
            _fileSize(b).compareTo(_fileSize(a));
        break;

      case FileSortOption.newestFirst:
        result =
            _modifiedTime(b).compareTo(_modifiedTime(a));
        break;

      case FileSortOption.oldestFirst:
        result =
            _modifiedTime(a).compareTo(_modifiedTime(b));
        break;
    }

    if (result != 0) return result;

    return _pathKey(a.path).compareTo(
      _pathKey(b.path),
    );
  }

  int _fileSize(FileSystemEntity entity) {
    return _fileStats[entity.path]?.size ?? 0;
  }

  DateTime _modifiedTime(FileSystemEntity entity) {
    return _fileStats[entity.path]?.modified ??
        DateTime.fromMillisecondsSinceEpoch(0);
  }

  String get _sortLabel =>
      _labelForSort(_sortOption);

  String _labelForSort(FileSortOption option) {
    switch (option) {
      case FileSortOption.nameAscending:
        return 'Name: A to Z';

      case FileSortOption.nameDescending:
        return 'Name: Z to A';

      case FileSortOption.sizeAscending:
        return 'Size: Smallest first';

      case FileSortOption.sizeDescending:
        return 'Size: Largest first';

      case FileSortOption.newestFirst:
        return 'Newest first';

      case FileSortOption.oldestFirst:
        return 'Oldest first';

      case FileSortOption.foldersFirst:
        return 'Folders first';
    }
  }

  Future<void> _showSortOptions() async {
    final selected =
        await showModalBottomSheet<FileSortOption>(
      context: context,
      backgroundColor: _surface,
      showDragHandle: true,
      builder: (context) {
        return SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children:
                  FileSortOption.values.map((option) {
                return ListTile(
                  title: Text(_labelForSort(option)),
                  trailing: _sortOption == option
                      ? const Icon(
                          Icons.check_rounded,
                          color: _accent,
                        )
                      : null,
                  onTap: () =>
                      Navigator.pop(context, option),
                );
              }).toList(),
            ),
          ),
        );
      },
    );

    if (selected != null && mounted) {
      setState(() {
        _sortOption = selected;
        _selectionAnchor = null;
      });
    }
  }

  void _updateSearch(String value) {
    setState(() {
      _searchQuery = value;
      _resetSelection();
    });
  }

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message)),
      );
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

    if (!mounted ||
        _currentDirectory == null) {
      return;
    }

    await _refreshCurrentDirectory();
  }

  Future<void> _submit(
    Future<void> Function() action,
  ) async {
    if (_submitting || !mounted) return;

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

  Future<List<OperationItem>> _prepareItems(
    List<FileSystemEntity> entities,
  ) async {
    final items = <OperationItem>[];

    for (final entity in entities) {
      if (!_isSelectable(entity)) {
        throw StateError(
          'Unsupported item: ${entity.path}',
        );
      }

      final type = await FileSystemEntity.type(
        entity.path,
        followLinks: false,
      );

      final expectedType = entity is Directory
          ? FileSystemEntityType.directory
          : FileSystemEntityType.file;

      if (type != expectedType) {
        throw StateError(
          'The selected item is missing '
          'or has changed: ${entity.path}',
        );
      }

      final isDirectory = entity is Directory;

      final size = isDirectory
          ? null
          : await File(entity.path).length();

      items.add(
        OperationItem(
          source: entity.path,
          name: _name(entity),
          isDirectory: isDirectory,
          sizeBytes: size,
        ),
      );
    }

    return items;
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
        backend: OperationBackend.windows,
        items: items,
        destination: destination,
        newName: newName,
        conflictPolicy: OperationConflictPolicy.ask,
      );

      manager.enqueue(request);

      _clearSelection();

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

  Future<String?> _nameDialog({
    required String title,
    required String action,
    String initialValue = '',
  }) {
    final formKey = GlobalKey<FormState>();

    String name = initialValue;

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
            name.trim(),
          );
        }

        return AlertDialog(
          backgroundColor: _surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          title: Text(title),
          content: SizedBox(
            width: 380,
            child: Form(
              key: formKey,
              child: TextFormField(
                initialValue: initialValue,
                autofocus: true,
                decoration: InputDecoration(
                  hintText: 'Enter name',
                  filled: true,
                  fillColor: const Color(0xFF24252E),
                  border: OutlineInputBorder(
                    borderRadius:
                        BorderRadius.circular(12),
                  ),
                ),
                validator: (value) {
                  final input = value?.trim() ?? '';

                  if (input.isEmpty) {
                    return 'Enter a name.';
                  }

                  if (input == '.' ||
                      input == '..' ||
                      input.endsWith('.') ||
                      input.endsWith(' ') ||
                      input.contains(
                        RegExp(
                          r'[<>:"/\\|?*\x00-\x1F]',
                        ),
                      )) {
                    return 'Invalid Windows name.';
                  }

                  final base =
                      input.split('.').first.toUpperCase();

                  if (RegExp(
                    r'^(CON|PRN|AUX|NUL|COM[1-9¹²³]|LPT[1-9¹²³])$',
                  ).hasMatch(base)) {
                    return 'This name is reserved.';
                  }

                  return null;
                },
                onChanged: (value) {
                  name = value;
                },
                onFieldSubmitted: (_) => submit(),
              ),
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

  Future<void> _createFolder() async {
    final parent = _currentDirectory;

    if (parent == null) return;

    await _submit(() async {
      final name = await _nameDialog(
        title: 'Create new folder',
        action: 'Create',
      );

      if (!mounted ||
          name == null ||
          name.isEmpty) {
        return;
      }

      _enqueueOperation(
        type: OperationType.createFolder,
        items: [
          OperationItem(
            source: parent.path,
            name: _name(parent),
            isDirectory: true,
          ),
        ],
        newName: name,
      );
    });
  }

  Future<void> _renameSelected() async {
    final entries = _selectedEntries;

    if (entries.length != 1) return;

    final entry = entries.first;

    await _submit(() async {
      final name = await _nameDialog(
        title: 'Rename item',
        action: 'Rename',
        initialValue: _name(entry),
      );

      if (!mounted ||
          name == null ||
          name == _name(entry)) {
        return;
      }

      final items = await _prepareItems([entry]);

      if (!mounted) return;

      _enqueueOperation(
        type: OperationType.rename,
        items: items,
        newName: name,
      );
    });
  }

  Future<void> _runBulkTransfer({
    required bool move,
  }) async {
    final selected = _selectedEntries;

    if (selected.isEmpty) return;

    await _submit(() async {
      final items = await _prepareItems(selected);

      if (!mounted) return;

      final destination =
          await FilePickerService.pickDirectory();

      if (!mounted ||
          destination == null ||
          destination.trim().isEmpty) {
        return;
      }

      final targetKey = _pathKey(destination);

      for (final item in items) {
        final sourceKey = _pathKey(item.source);

        if (item.isDirectory &&
            (targetKey == sourceKey ||
                targetKey.startsWith('$sourceKey/'))) {
          _showMessage(
            'A folder cannot be transferred '
            'into itself or its subfolder.',
          );

          return;
        }
      }

      _enqueueOperation(
        type: move
            ? OperationType.move
            : OperationType.copy,
        items: items,
        destination: destination,
      );
    });
  }

  Future<void> _runBulkDelete() async {
    final selected = _selectedEntries;

    if (selected.isEmpty) return;

    await _submit(() async {
      final items = await _prepareItems(selected);

      if (!mounted) return;

      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) {
          return AlertDialog(
            backgroundColor: _surface,
            shape: RoundedRectangleBorder(
              borderRadius:
                  BorderRadius.circular(18),
            ),
            title: Row(
              children: [
                const Icon(
                  Icons.delete_outline_rounded,
                  color: _danger,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Delete ${items.length} '
                    '${items.length == 1 ? 'item' : 'items'}?',
                  ),
                ),
              ],
            ),
            content: SizedBox(
              width: 420,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment:
                    CrossAxisAlignment.start,
                children: [
                  const Text(
                    'These files and folders will '
                    'be permanently deleted. '
                    'This action cannot be undone.',
                  ),
                  const SizedBox(height: 16),
                  for (final item in items.take(5))
                    Padding(
                      padding: const EdgeInsets.only(
                        bottom: 6,
                      ),
                      child: Text(
                        item.name,
                        maxLines: 1,
                        overflow:
                            TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: _muted,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  if (items.length > 5)
                    Text(
                      'And ${items.length - 5} more',
                      style: const TextStyle(
                        color: _muted,
                        fontSize: 12,
                      ),
                    ),
                ],
              ),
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
                  backgroundColor: _danger,
                  foregroundColor: Colors.black,
                ),
                onPressed: () => Navigator.pop(
                  dialogContext,
                  true,
                ),
                child: const Text('Delete'),
              ),
            ],
          );
        },
      );

      if (!mounted || confirmed != true) {
        return;
      }

      _enqueueOperation(
        type: OperationType.delete,
        items: items,
      );
    });
  }

  Future<void> _openEntry(
    FileSystemEntity entry,
  ) async {
    if (entry is Directory) {
      await _navigateToPath(entry.path);
      return;
    }

    if (entry is File) {
      try {
        final result =
            await OpenFilex.open(entry.path);

        if (!mounted) return;

        if (result.type != ResultType.done) {
          _showMessage(
            result.message.isEmpty
                ? 'Unable to open this file.'
                : result.message,
          );
        }
      } catch (error) {
        _showMessage(
          'Unable to open file: $error',
        );
      }

      return;
    }

    _showMessage(
      'This item type is not supported.',
    );
  }

  String _name(FileSystemEntity entity) {
    final normalized =
        entity.path.replaceAll('\\', '/');

    final parts = normalized
        .split('/')
        .where((part) => part.isNotEmpty);

    return parts.isEmpty
        ? entity.path
        : parts.last;
  }

  IconData _locationIcon(String name) {
    switch (name.toLowerCase()) {
      case 'desktop':
        return Icons.desktop_windows_rounded;

      case 'documents':
        return Icons.description_rounded;

      case 'downloads':
        return Icons.download_rounded;

      case 'pictures':
        return Icons.image_rounded;

      case 'videos':
        return Icons.video_library_rounded;

      case 'music':
        return Icons.music_note_rounded;

      default:
        return Icons.folder_rounded;
    }
  }

  IconData _fileIcon(FileSystemEntity entity) {
    if (entity is Directory) {
      return Icons.folder_rounded;
    }

    if (entity is Link) {
      return Icons.link_rounded;
    }

    final extension =
        entity.path.split('.').last.toLowerCase();

    if ([
      'jpg',
      'jpeg',
      'png',
      'gif',
      'webp',
      'bmp',
    ].contains(extension)) {
      return Icons.image_rounded;
    }

    if ([
      'mp4',
      'mkv',
      'mov',
      'avi',
    ].contains(extension)) {
      return Icons.video_file_rounded;
    }

    if ([
      'mp3',
      'wav',
      'flac',
      'aac',
    ].contains(extension)) {
      return Icons.audio_file_rounded;
    }

    if (extension == 'pdf') {
      return Icons.picture_as_pdf_rounded;
    }

    if ([
      'doc',
      'docx',
      'txt',
      'rtf',
    ].contains(extension)) {
      return Icons.description_rounded;
    }

    if ([
      'zip',
      'rar',
      '7z',
      'tar',
      'gz',
    ].contains(extension)) {
      return Icons.folder_zip_rounded;
    }

    return Icons.insert_drive_file_rounded;
  }

  Widget _buildLocationCard(
    StorageLocation location,
  ) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => _openLocation(location),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: _surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: Colors.white.withValues(
              alpha: 0.06,
            ),
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: _primary.withValues(
                  alpha: 0.14,
                ),
                borderRadius:
                    BorderRadius.circular(12),
              ),
              child: Icon(
                _locationIcon(location.name),
                color: _accent,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment:
                    CrossAxisAlignment.start,
                children: [
                  Text(
                    location.name,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    location.description,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: _muted,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              color: Colors.white38,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDriveCard(Directory drive) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => _openDrive(drive),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: _surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: Colors.white.withValues(
              alpha: 0.06,
            ),
          ),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.storage_rounded,
              color: _accent,
              size: 26,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                drive.path,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              color: Colors.white38,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickAccess() {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text(
          'Quick Access',
          style: TextStyle(
            fontSize: 13,
            color: _muted,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 12),
        if (_locations.isEmpty)
          const Text(
            'No accessible folders found.',
            style: TextStyle(
              color: Colors.white54,
            ),
          )
        else
          ..._locations.map(
            (location) => Padding(
              padding:
                  const EdgeInsets.only(bottom: 10),
              child: _buildLocationCard(location),
            ),
          ),
        if (_drives.isNotEmpty) ...[
          const SizedBox(height: 22),
          const Text(
            'Drives',
            style: TextStyle(
              fontSize: 13,
              color: _muted,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 12),
          ..._drives.map(
            (drive) => Padding(
              padding:
                  const EdgeInsets.only(bottom: 10),
              child: _buildDriveCard(drive),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildSelectionToolbar() {
    return Container(
      margin: const EdgeInsets.fromLTRB(
        16,
        0,
        16,
        12,
      ),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFF242033),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: _accent.withValues(alpha: 0.20),
        ),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment:
            WrapCrossAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 9,
            ),
            decoration: BoxDecoration(
              color: _accent.withValues(
                alpha: 0.12,
              ),
              borderRadius:
                  BorderRadius.circular(9),
            ),
            child: Text(
              '$_selectedCount selected',
              style: const TextStyle(
                color: _accent,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          _selectionButton(
            icon: Icons.select_all_rounded,
            label: _allVisibleSelected
                ? 'Deselect all'
                : 'Select all',
            onPressed: _toggleSelectAll,
          ),
          _selectionButton(
            icon: Icons.copy_rounded,
            label: 'Copy',
            onPressed: () =>
                _runBulkTransfer(move: false),
          ),
          _selectionButton(
            icon: Icons.drive_file_move_outline,
            label: 'Move',
            onPressed: () =>
                _runBulkTransfer(move: true),
          ),
          if (_selectedCount == 1)
            _selectionButton(
              icon: Icons.edit_outlined,
              label: 'Rename',
              onPressed: _renameSelected,
            ),
          _selectionButton(
            icon: Icons.delete_outline_rounded,
            label: 'Delete',
            color: _danger,
            onPressed: _runBulkDelete,
          ),
          _selectionButton(
            icon: Icons.close_rounded,
            label: 'Clear',
            onPressed: _clearSelection,
          ),
        ],
      ),
    );
  }

  Widget _selectionButton({
    required IconData icon,
    required String label,
    required VoidCallback onPressed,
    Color color = _accent,
  }) {
    return TextButton.icon(
      onPressed: _submitting ? null : onPressed,
      icon: Icon(icon, size: 18),
      label: Text(label),
      style: TextButton.styleFrom(
        foregroundColor: color,
        padding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 10,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(9),
        ),
      ),
    );
  }

  Widget _buildOperationButton() {
    final manager = _manager;

    if (manager == null) {
      return const SizedBox.shrink();
    }

    final count = manager.activeOperations.length;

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
            color: attention ? _warning : _accent,
          ),
        ),
        if (count > 0 || attention)
          Positioned(
            right: 3,
            top: 3,
            child: IgnorePointer(
              child: Container(
                constraints: const BoxConstraints(
                  minWidth: 17,
                  minHeight: 17,
                ),
                padding: const EdgeInsets.symmetric(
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
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: _background,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ),
      ],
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
    final minutes = duration.inMinutes.remainder(60);
    final seconds = duration.inSeconds.remainder(60);

    if (hours > 0) {
      return '${hours}h ${minutes}m';
    }

    if (minutes > 0) {
      return '${minutes}m ${seconds}s';
    }

    return '${seconds}s';
  }

  Widget _buildLiveOperationPanel() {
    final manager = _manager;

    if (manager == null) {
      return const SizedBox.shrink();
    }

    final active = manager.activeOperation;
    final queued = manager.queuedCount;
    final attention = manager.attentionRequiredCount;

    final persistenceWarning =
        manager.isPersistenceBlocked ||
        manager.persistenceError != null;

    if (active == null &&
        queued == 0 &&
        attention == 0 &&
        !persistenceWarning) {
      return const SizedBox.shrink();
    }

    final needsDecision =
        active?.status ==
            OperationStatus.waitingForConflict;

    final warning =
        needsDecision ||
        attention > 0 ||
        persistenceWarning;

    final color = warning ? _warning : _accent;

    final progress = active?.progress;

    final progressValue =
        progress?.byteProgress ??
        progress?.itemProgress;

    final indeterminate =
        active?.status == OperationStatus.preparing ||
        (active?.status == OperationStatus.running &&
            progressValue == null);

    final String title;
    final String subtitle;

    if (active != null) {
      title = active.request.title;

      subtitle =
          '${active.statusLabel}'
          '${queued > 0 ? ' • $queued queued' : ''}';
    } else if (persistenceWarning) {
      title = 'Operation storage warning';
      subtitle = 'Open Operation Center for details.';
    } else if (attention > 0) {
      title =
          '$attention '
          '${attention == 1 ? 'operation needs' : 'operations need'} attention';

      subtitle = 'Review interrupted operations.';
    } else {
      title = '$queued queued operations';
      subtitle = 'Waiting for execution.';
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(
        16,
        0,
        16,
        12,
      ),
      decoration: BoxDecoration(
        color: const Color(0xFF242033),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: color.withValues(alpha: 0.18),
        ),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: _openOperationCenter,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.all(14),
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
                      size: 26,
                    ),
                    const SizedBox(width: 12),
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
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                    const SizedBox(width: 10),
                    Icon(
                      Icons.chevron_right_rounded,
                      color: color,
                    ),
                  ],
                ),
                if (active != null &&
                    !active.isTerminal) ...[
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius:
                        BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: indeterminate
                          ? null
                          : progressValue ?? 0,
                      minHeight: 5,
                      backgroundColor:
                          const Color(0xFF383442),
                      valueColor:
                          AlwaysStoppedAnimation<Color>(
                        color,
                      ),
                    ),
                  ),
                ],
                if (progress?.currentItem != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    progress!.currentItem!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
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
                    progress.bytesPerSecond.isFinite) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 16,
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
                          '${_formatDuration(progress.estimatedRemaining!)} remaining',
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
                    'Destination conflict. '
                    'Click to choose an action.',
                    style: TextStyle(
                      color: _warning,
                      fontSize: 11,
                    ),
                  ),
                ],
                if (active != null &&
                    attention > 0) ...[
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
                if (active != null &&
                    persistenceWarning) ...[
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

  Widget _buildSearchField() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        16,
        0,
        16,
        12,
      ),
      child: TextField(
        controller: _searchController,
        focusNode: _searchFocusNode,
        enabled: !_submitting,
        onChanged: _updateSearch,
        decoration: InputDecoration(
          hintText: 'Search this folder',
          prefixIcon: const Icon(
            Icons.search_rounded,
            color: _accent,
          ),
          suffixIcon: _searchQuery.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Clear search',
                  onPressed: _submitting
                      ? null
                      : () {
                          _searchController.clear();
                          _updateSearch('');
                        },
                  icon: const Icon(
                    Icons.close_rounded,
                  ),
                ),
          filled: true,
          fillColor: _surface,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none,
          ),
          contentPadding:
              const EdgeInsets.symmetric(
            vertical: 12,
          ),
        ),
      ),
    );
  }

  Widget _buildSelectionHint() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        18,
        0,
        18,
        10,
      ),
      child: Row(
        children: [
          Checkbox(
            value: _allVisibleSelected
                ? true
                : _hasSelection
                    ? null
                    : false,
            tristate: true,
            activeColor: _primary,
            onChanged:
                _submitting ||
                        _selectableEntries.isEmpty
                    ? null
                    : (_) => _toggleSelectAll(),
          ),
          const SizedBox(width: 4),
          const Expanded(
            child: Text(
              'Ctrl + Click to select'
              '  •  Shift + Click for range'
              '  •  Ctrl + A for all',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: _muted,
                fontSize: 11,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFileTile(FileSystemEntity entry) {
    final selected = _isSelected(entry);
    final isDirectory = entry is Directory;
    final selectable = _isSelectable(entry);

    return Container(
      key: ValueKey(_pathKey(entry.path)),
      margin: const EdgeInsets.only(bottom: 5),
      decoration: BoxDecoration(
        color: selected
            ? const Color(0xFF302747)
            : _surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: selected
              ? _accent.withValues(alpha: 0.60)
              : Colors.transparent,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: ListTile(
          selected: selected,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          onTap: _submitting
              ? null
              : () => _handleEntryTap(entry),
          onLongPress: selectable && !_submitting
              ? () {
                  _browserFocusNode.requestFocus();
                  _toggleSelection(entry);
                }
              : null,
          leading: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Checkbox(
                value: selected,
                activeColor: _primary,
                onChanged:
                    !selectable || _submitting
                        ? null
                        : (_) {
                            _browserFocusNode
                                .requestFocus();

                            _toggleSelection(entry);
                          },
              ),
              const SizedBox(width: 4),
              Icon(
                _fileIcon(entry),
                color: selected || isDirectory
                    ? _accent
                    : const Color(0xFFB9B6C8),
                size: 25,
              ),
            ],
          ),
          title: Text(
            _name(entry),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: selected
                  ? const Color(0xFFE2D9FF)
                  : Colors.white,
              fontSize: 13,
              fontWeight: selected
                  ? FontWeight.w600
                  : FontWeight.w500,
            ),
          ),
          subtitle: WindowsFileMetadata(
            entity: entry,
          ),
          trailing:
              _hasSelection ||
                      _submitting ||
                      !selectable
                  ? null
                  : WindowsFileActionMenu(
                      entity: entry,
                      onChanged:
                          _refreshCurrentDirectory,
                    ),
        ),
      ),
    );
  }

  Widget _buildFileList() {
    final entries = _filteredEntries;

    return Column(
      children: [
        WindowsPathBar(
          path: _currentDirectory!.path,
          onNavigate: _navigateToPath,
        ),
        _buildSearchField(),
        if (_hasSelection)
          _buildSelectionToolbar(),
        _buildSelectionHint(),
        if (_submitting)
          const Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              0,
              16,
              8,
            ),
            child: LinearProgressIndicator(
              minHeight: 2,
              color: _accent,
            ),
          ),
        Expanded(
          child: entries.isEmpty
              ? Center(
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _searchQuery.isEmpty
                              ? Icons.folder_open_rounded
                              : Icons.search_off_rounded,
                          color: _accent,
                          size: 46,
                        ),
                        const SizedBox(height: 14),
                        Text(
                          _searchQuery.isEmpty
                              ? 'This folder is empty'
                              : 'No matching files found',
                          style: const TextStyle(
                            color: Colors.white54,
                          ),
                        ),
                        if (_searchQuery.isEmpty) ...[
                          const SizedBox(height: 14),
                          OutlinedButton.icon(
                            onPressed: _submitting
                                ? null
                                : _createFolder,
                            icon: const Icon(
                              Icons.create_new_folder_outlined,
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
                )
              : ListView.builder(
                  padding:
                      const EdgeInsets.symmetric(
                    horizontal: 12,
                  ),
                  itemCount: entries.length,
                  itemBuilder: (context, index) {
                    return _buildFileTile(
                      entries[index],
                    );
                  },
                ),
        ),
        if (_hasSelection)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(
              horizontal: 18,
              vertical: 8,
            ),
            color: _accent.withValues(alpha: 0.06),
            child: Text(
              '$_selectedCount of '
              '${entries.length} items selected',
              style: const TextStyle(
                color: _accent,
                fontSize: 11,
              ),
            ),
          ),
        WindowsStorageStatusBar(
          totalItems: entries.length,
          folderCount: _folderCount,
          fileCount: _fileCount,
          sortLabel: _sortLabel,
        ),
      ],
    );
  }

  Widget _buildError() {
    return Center(
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.folder_off_rounded,
                color: _accent,
                size: 48,
              ),
              const SizedBox(height: 16),
              Text(
                _error ?? 'Something went wrong.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white70,
                ),
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: _refreshCurrentDirectory,
                icon: const Icon(
                  Icons.refresh_rounded,
                ),
                label: const Text('Try again'),
              ),
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: () => _loadLocations(),
                icon: const Icon(
                  Icons.home_outlined,
                ),
                label: const Text(
                  'Return to This PC',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBrowserContent() {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(
          color: _accent,
        ),
      );
    }

    if (_error != null) {
      return _buildError();
    }

    if (_currentDirectory == null) {
      return _buildQuickAccess();
    }

    return _buildFileList();
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      focusNode: _browserFocusNode,
      autofocus: true,
      onKeyEvent: _handleKeyboardEvent,
      child: Scaffold(
        backgroundColor: _background,
        appBar: AppBar(
          backgroundColor: _background,
          foregroundColor: Colors.white,
          title: Text(
            _hasSelection
                ? '$_selectedCount selected'
                : _title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          leading: _hasSelection
              ? IconButton(
                  tooltip: 'Clear selection',
                  icon: const Icon(
                    Icons.close_rounded,
                  ),
                  onPressed: _submitting
                      ? null
                      : _clearSelection,
                )
              : _currentDirectory != null
                  ? IconButton(
                      tooltip: 'Go back',
                      icon: const Icon(
                        Icons.arrow_back_rounded,
                      ),
                      onPressed: _submitting
                          ? null
                          : _goBack,
                    )
                  : null,
          actions: [
            _buildOperationButton(),
            IconButton(
              tooltip: 'Sort',
              onPressed:
                  _currentDirectory == null ||
                          _loading ||
                          _submitting
                      ? null
                      : _showSortOptions,
              icon: const Icon(
                Icons.sort_rounded,
              ),
            ),
            if (_currentDirectory != null)
              IconButton(
                tooltip: 'Select all (Ctrl+A)',
                onPressed:
                    _loading || _submitting
                        ? null
                        : _selectAllVisible,
                icon: const Icon(
                  Icons.select_all_rounded,
                ),
              ),
            if (_currentDirectory != null)
              IconButton(
                tooltip: 'New folder',
                onPressed:
                    _submitting ||
                            _loading ||
                            _error != null
                        ? null
                        : _createFolder,
                icon: const Icon(
                  Icons.create_new_folder_outlined,
                ),
              ),
            IconButton(
              tooltip: 'Refresh',
              onPressed: _loading || _submitting
                  ? null
                  : _refreshCurrentDirectory,
              icon: const Icon(
                Icons.refresh_rounded,
              ),
            ),
          ],
        ),
        body: Column(
          children: [
            _buildLiveOperationPanel(),
            Expanded(
              child: _buildBrowserContent(),
            ),
          ],
        ),
      ),
    );
  }
}
