
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:saf/saf.dart';

import '../../main.dart';

import '../operations/operation_center_screen.dart';
import '../operations/operation_manager.dart';
import '../operations/operation_models.dart';
import '../operations/operation_path_utils.dart';

import 'android_bulk_selection_actions.dart';
import 'android_file_list_tile.dart';
import 'android_folder_breadcrumb.dart';
import 'android_folder_preferences.dart';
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

class _AndroidStorageScreenState
    extends State<AndroidStorageScreen> {
  static const _background = Color(0xFF101116);
  static const _surface = Color(0xFF1B1C24);
  static const _primary = Color(0xFF927CFF);
  static const _accent = Color(0xFFAA96FF);
  static const _muted = Color(0xFFAAA8B8);
  static const _warning = Color(0xFFFFC078);
  static const _danger = Color(0xFFFF7474);

  final Saf _saf = Saf();

  final AndroidSafSelectionController _selection =
      AndroidSafSelectionController();

  final TextEditingController _searchController =
      TextEditingController();

  final Set<String> _observedTerminalOperations = {};

  List<SafDocumentFile> _entries = [];

  final List<_FolderHistory> _history = [];

  OperationManager? _manager;
  Timer? _refreshTimer;

  String? _currentUri;
  String _currentName = 'Phone storage';
  String _searchQuery = '';

  bool _loading = true;
  bool _busy = false;
  String? _error;

  int _folderLoadRequestId = 0;

  AndroidSortOption _sortOption =
      AndroidSortOption.foldersFirst;

  @override
  void initState() {
    super.initState();

    _selection.addListener(_onSelectionChanged);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _restoreOrChooseFolder();
      }
    });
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
    _folderLoadRequestId++;

    _refreshTimer?.cancel();

    _manager?.removeListener(_onOperationsChanged);

    _selection.removeListener(_onSelectionChanged);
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
      if (!operation.isTerminal) continue;

      if (operation.request.backend !=
              OperationBackend.androidSaf &&
          operation.request.backend !=
              OperationBackend.androidSharedStorage) {
        continue;
      }

      if (_observedTerminalOperations.add(
        operation.request.id,
      )) {
        refreshRequired = true;
      }
    }

    if (refreshRequired) {
      _scheduleRefresh();
    }
  }

  void _scheduleRefresh() {
    _refreshTimer?.cancel();

    _refreshTimer = Timer(
      const Duration(milliseconds: 350),
      () {
        if (!mounted || _currentUri == null) {
          return;
        }

        if (_loading || _busy) {
          _scheduleRefresh();
          return;
        }

        unawaited(_refresh());
      },
    );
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
            await AndroidFolderPreferences
                .getDocumentsFolderUri();

        final savedName =
            await AndroidFolderPreferences
                .getDocumentsFolderName();

        if (!mounted) return;

        if (savedUri != null &&
            savedUri.isNotEmpty) {
          final opened = await _loadFolder(
            savedUri,
            name: savedName ?? 'Documents',
          );

          if (opened || !mounted) return;

          await AndroidFolderPreferences
              .clearDocumentsFolder();
        }
      } else {
        final permissions =
            await _saf.persistedPermissions();

        if (!mounted) return;

        final readable = permissions
            .where((permission) => permission.read)
            .toList()
          ..sort(
            (a, b) => b.persistedTime.compareTo(
              a.persistedTime,
            ),
          );

        for (final permission in readable) {
          if (!mounted) return;

          final opened = await _loadFolder(
            permission.uri,
          );

          if (opened) return;
        }
      }

      if (!mounted) return;

      setState(() {
        _loading = false;
        _error =
            'Storage access is needed to browse your files.';
      });

      await _showStorageAccessDialog();
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _loading = false;
        _error =
            'Unable to check storage access: $error';
      });
    }
  }

  Future<void> _showStorageAccessDialog() async {
    if (!mounted || _busy) return;

    final shouldGrant = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: _surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
          ),
          icon: const Icon(
            Icons.folder_special_rounded,
            color: _accent,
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
            'SmartVault needs your permission to browse '
            'and manage files in a folder you choose. '
            'Your access is controlled by Android, '
            'and you can change it anytime.',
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
              onPressed: () =>
                  Navigator.pop(dialogContext, false),
              child: const Text('Not now'),
            ),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: _primary,
                foregroundColor: Colors.white,
              ),
              onPressed: () =>
                  Navigator.pop(dialogContext, true),
              icon: const Icon(
                Icons.folder_open_rounded,
              ),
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

  Future<void> _runPreparation(
    Future<void> Function() action,
  ) async {
    if (!mounted || _busy) return;

    setState(() {
      _busy = true;
    });

    try {
      await action();
    } catch (error) {
      if (mounted) {
        _showMessage(
          'Unable to prepare action: $error',
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
        });
      }
    }
  }

  Future<void> _chooseFolder() async {
    if (_busy || !mounted) return;

    await _runPreparation(() async {
      final folder = await _saf.pickDirectory(
        writePermission: true,
        persistablePermission: true,
      );

      if (folder == null || !mounted) return;

      final opened = await _loadFolder(
        folder.uri,
        name: folder.name,
      );

      if (!opened || !mounted) return;

      setState(() {
        _history.clear();
      });

      _selection.clear();

      if (widget.documentsMode) {
        await AndroidFolderPreferences
            .saveDocumentsFolder(
          uri: folder.uri,
          name: folder.name,
        );
      }
    });
  }

  Future<bool> _loadFolder(
    String uri, {
    String? name,
    bool preserveSearch = false,
    bool preserveSelection = false,
  }) async {
    if (!mounted) return false;

    final requestId = ++_folderLoadRequestId;

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final entries =
          await AndroidStorageService.listFolder(uri);

      if (!mounted ||
          requestId != _folderLoadRequestId) {
        return false;
      }

      final selectedUris = preserveSelection
          ? _selection.selectedUris.toSet()
          : <String>{};

      setState(() {
        _currentUri = uri;
        _currentName =
            name ?? _folderNameFromUri(uri);

        _entries = entries;

        if (!preserveSearch) {
          _searchQuery = '';
          _searchController.clear();
        }

        _loading = false;
        _error = null;
      });

      _selection.clear();

      if (preserveSelection &&
          selectedUris.isNotEmpty) {
        final retained = entries.where(
          (entry) =>
              selectedUris.contains(entry.uri),
        );

        for (final entry in retained) {
          _selection.toggle(entry);
        }
      }

      return true;
    } catch (error) {
      if (!mounted ||
          requestId != _folderLoadRequestId) {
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
      final parsed = Uri.parse(uri);

      final segments = parsed.pathSegments;

      String documentId = '';

      for (var index = segments.length - 2;
          index >= 0;
          index--) {
        if (segments[index] == 'document' ||
            segments[index] == 'tree') {
          documentId = segments[index + 1];
          break;
        }
      }

      if (documentId.isEmpty) {
        return 'Storage';
      }

      final parts = documentId
          .split(RegExp(r'[:/]'))
          .where((part) => part.isNotEmpty)
          .toList();

      if (parts.isEmpty) {
        return 'Storage';
      }

      if (parts.length == 1 &&
          parts.first.toLowerCase() == 'primary') {
        return 'Internal storage';
      }

      return parts.last;
    } catch (_) {
      return 'Storage';
    }
  }

  int _compareEntries(
    SafDocumentFile a,
    SafDocumentFile b,
  ) {
    if (_sortOption ==
            AndroidSortOption.foldersFirst &&
        a.isDir != b.isDir) {
      return a.isDir ? -1 : 1;
    }

    int result;

    switch (_sortOption) {
      case AndroidSortOption.foldersFirst:
      case AndroidSortOption.nameAscending:
        result = a.name.toLowerCase().compareTo(
              b.name.toLowerCase(),
            );
        break;

      case AndroidSortOption.nameDescending:
        result = b.name.toLowerCase().compareTo(
              a.name.toLowerCase(),
            );
        break;

      case AndroidSortOption.sizeAscending:
        result = a.length.compareTo(b.length);
        break;

      case AndroidSortOption.sizeDescending:
        result = b.length.compareTo(a.length);
        break;

      case AndroidSortOption.newestFirst:
        result =
            b.lastModified.compareTo(a.lastModified);
        break;

      case AndroidSortOption.oldestFirst:
        result =
            a.lastModified.compareTo(b.lastModified);
        break;
    }

    if (result != 0) return result;

    return a.uri.compareTo(b.uri);
  }

  List<SafDocumentFile> get _filteredEntries {
    final query = _searchQuery.toLowerCase();

    final entries = _entries.where((entry) {
      return entry.name
          .toLowerCase()
          .contains(query);
    }).toList();

    entries.sort(_compareEntries);

    return entries;
  }

  List<SafDocumentFile> get _selectedEntries {
    final uris = _selection.selectedUris.toSet();

    return _entries.where(
      (entry) => uris.contains(entry.uri),
    ).toList();
  }

  List<String> get _breadcrumbNames => [
        ..._history.map((folder) => folder.name),
        _currentName,
      ];

  Future<void> _navigateToBreadcrumb(
    int index,
  ) async {
    if (_busy ||
        _loading ||
        index < 0 ||
        index >= _history.length) {
      return;
    }

    final target = _history[index];

    final opened = await _loadFolder(
      target.uri,
      name: target.name,
    );

    if (opened && mounted) {
      setState(() {
        _history.removeRange(
          index,
          _history.length,
        );
      });
    }
  }

  Future<void> _openEntry(
    SafDocumentFile entry,
  ) async {
    if (_busy || _loading) return;

    if (_selection.hasSelection) {
      _selection.toggle(entry);
      return;
    }

    if (entry.isDir) {
      final currentUri = _currentUri;

      if (currentUri == null) return;

      final previous = _FolderHistory(
        uri: currentUri,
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
      }

      return;
    }

    await _openFile(entry);
  }

  Future<void> _openFile(
    SafDocumentFile entry,
  ) async {
    String? destination;

    try {
      final temporaryDirectory =
          await getTemporaryDirectory();

      final cacheDirectory = Directory(
        '${temporaryDirectory.path}'
        '${Platform.pathSeparator}'
        'smartvault_open',
      );

      if (!await cacheDirectory.exists()) {
        await cacheDirectory.create(
          recursive: true,
        );
      }

      await _cleanupTemporaryFiles(
        cacheDirectory,
      );

      var safeName = entry.name.replaceAll(
        RegExp(r'[<>:"/\\|?*\x00-\x1F]'),
        '_',
      );

      if (safeName.trim().isEmpty) {
        safeName = 'document';
      }

      destination =
          '${cacheDirectory.path}'
          '${Platform.pathSeparator}'
          '${DateTime.now().microsecondsSinceEpoch}'
          '_$safeName';

      await AndroidStorageService.copyFileToCache(
        entry.uri,
        destination,
      );

      if (!mounted) return;

      final result = await OpenFilex.open(
        destination,
      );

      if (!mounted) return;

      if (result.type != ResultType.done) {
        _showMessage(
          result.message.isEmpty
              ? 'Unable to open this file.'
              : result.message,
        );
      }
    } catch (error) {
      if (destination != null) {
        try {
          final partialFile = File(destination);

          if (await partialFile.exists()) {
            await partialFile.delete();
          }
        } catch (_) {
          // Ignore temporary cleanup failures.
        }
      }

      if (!mounted) return;

      _showMessage(
        'Could not open file: $error',
      );
    }
  }

  Future<void> _cleanupTemporaryFiles(
    Directory cacheDirectory,
  ) async {
    try {
      if (!await cacheDirectory.exists()) {
        return;
      }

      final cutoff = DateTime.now().subtract(
        const Duration(hours: 24),
      );

      await for (final entity in cacheDirectory.list(
        followLinks: false,
      )) {
        try {
          if (entity is! File) continue;

          final modified =
              await entity.lastModified();

          if (modified.isBefore(cutoff)) {
            await entity.delete();
          }
        } catch (_) {
          // Skip inaccessible temporary files.
        }
      }
    } catch (_) {
      // Cleanup must not prevent opening a file.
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
      }

      return;
    }

    if (mounted) {
      Navigator.maybePop(context);
    }
  }

  Future<void> _refresh() async {
    if (!mounted || _busy || _loading) {
      return;
    }

    final uri = _currentUri;

    if (uri == null) {
      await _restoreOrChooseFolder();
      return;
    }

    await _loadFolder(
      uri,
      name: _currentName,
      preserveSearch: true,
      preserveSelection: true,
    );
  }

  bool _managerAvailable() {
    if (!mounted) return false;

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

    return true;
  }

  OperationItem _toOperationItem(
    SafDocumentFile entry,
  ) {
    return OperationItem(
      source: entry.uri,
      name: entry.name,
      isDirectory: entry.isDir,
      sizeBytes: entry.isDir || entry.length < 0
          ? null
          : entry.length,
    );
  }

  bool _enqueueOperation({
    required OperationType type,
    required List<OperationItem> items,
    String? destination,
    String? newName,
  }) {
    if (!mounted ||
        items.isEmpty ||
        !_managerAvailable()) {
      return false;
    }

    final manager = _manager!;

    try {
      final request = OperationRequest(
        id: manager.generateId(),
        type: type,
        backend: OperationBackend.androidSaf,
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
            backgroundColor:
                const Color(0xFF292A35),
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

  Future<void> _openOperationCenter() async {
    if (!mounted || _manager == null) {
      return;
    }

    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            const OperationCenterScreen(),
      ),
    );

    if (mounted && !_busy && !_loading) {
      await _refresh();
    }
  }

  Future<String?> _showNameDialog({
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
            borderRadius:
                BorderRadius.circular(20),
          ),
          title: Text(title),
          content: Form(
            key: formKey,
            child: TextFormField(
              initialValue: initialValue,
              autofocus: true,
              decoration: InputDecoration(
                hintText: 'Enter name',
                filled: true,
                fillColor:
                    const Color(0xFF24252E),
                border: OutlineInputBorder(
                  borderRadius:
                      BorderRadius.circular(12),
                ),
              ),
              validator: (value) {
                try {
                  OperationPathUtils.validateName(
                    value?.trim() ?? '',
                  );

                  return null;
                } catch (_) {
                  return 'Enter a valid name.';
                }
              },
              onChanged: (value) {
                name = value;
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
              style: FilledButton.styleFrom(
                backgroundColor: _primary,
              ),
              onPressed: submit,
              child: Text(action),
            ),
          ],
        );
      },
    );
  }

  Future<void> _createFolder() async {
    final parentUri = _currentUri;

    if (parentUri == null ||
        _busy ||
        _loading ||
        !_managerAvailable()) {
      return;
    }

    final parentName = _currentName;

    await _runPreparation(() async {
      final name = await _showNameDialog(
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
            source: parentUri,
            name: parentName,
            isDirectory: true,
          ),
        ],
        newName: name,
      );
    });
  }

  Future<void> _renameSelected() async {
    final entries = _selectedEntries;

    if (_busy ||
        _loading ||
        entries.length != 1 ||
        !_managerAvailable()) {
      return;
    }

    final entry = entries.first;

    await _runPreparation(() async {
      final name = await _showNameDialog(
        title: 'Rename item',
        action: 'Rename',
        initialValue: entry.name,
      );

      if (!mounted ||
          name == null ||
          name.isEmpty ||
          name == entry.name) {
        return;
      }

      _enqueueOperation(
        type: OperationType.rename,
        items: [
          _toOperationItem(entry),
        ],
        newName: name,
      );
    });
  }

  void _toggleSelectAll() {
    if (_busy || _loading) return;

    final visible = _filteredEntries;

    if (visible.isEmpty) return;

    final allSelected = visible.every(
      _selection.isSelected,
    );

    if (allSelected) {
      _selection.clear();
    } else {
      _selection.clear();
      _selection.selectAll(visible);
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
    if (_busy ||
        _loading ||
        !_selection.hasSelection ||
        !_managerAvailable()) {
      return;
    }

    final selected = _selectedEntries;

    if (selected.isEmpty) return;

    final items = selected
        .map(_toOperationItem)
        .toList();

    await _runPreparation(() async {
      final destination =
          await _saf.pickDirectory(
        writePermission: true,
        persistablePermission: true,
      );

      if (!mounted || destination == null) {
        return;
      }

      final destinationUri = destination.uri;

      if (destinationUri.trim().isEmpty) {
        _showMessage(
          'Invalid destination folder.',
        );

        return;
      }

      await AndroidStorageService
          .ensureAccessibleFolder(
        destinationUri,
      );

      if (!mounted) return;

      _enqueueOperation(
        type: move
            ? OperationType.move
            : OperationType.copy,
        items: items,
        destination: destinationUri,
      );
    });
  }

  Future<void> _bulkDelete() async {
    if (_busy ||
        _loading ||
        !_selection.hasSelection ||
        !_managerAvailable()) {
      return;
    }

    final items = _selectedEntries
        .map(_toOperationItem)
        .toList();

    if (items.isEmpty) return;

    await _runPreparation(() async {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) {
          return AlertDialog(
            backgroundColor: _surface,
            shape: RoundedRectangleBorder(
              borderRadius:
                  BorderRadius.circular(20),
            ),
            title: Row(
              children: [
                const Icon(
                  Icons.delete_outline_rounded,
                  color: _danger,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Delete ${items.length} '
                    '${items.length == 1 ? 'item' : 'items'}?',
                  ),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment:
                    CrossAxisAlignment.start,
                children: [
                  const Text(
                    'The selected files and folders '
                    'will be permanently deleted. '
                    'This action cannot be undone.',
                    style: TextStyle(
                      color: Colors.white70,
                    ),
                  ),
                  const SizedBox(height: 16),
                  for (final item in items.take(5))
                    Padding(
                      padding: const EdgeInsets.only(
                        bottom: 8,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            item.isDirectory
                                ? Icons.folder_rounded
                                : Icons.insert_drive_file_rounded,
                            color: _muted,
                            size: 17,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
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
                        ],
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

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor:
              const Color(0xFF292A35),
        ),
      );
  }

  Future<void> _showSortOptions() async {
    if (_busy || _loading) return;

    final selected =
        await showModalBottomSheet<AndroidSortOption>(
      context: context,
      backgroundColor: _surface,
      showDragHandle: true,
      builder: (context) {
        return SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children:
                  AndroidSortOption.values.map(
                (option) {
                  return ListTile(
                    title: Text(
                      _labelForSort(option),
                      style: const TextStyle(
                        color: Colors.white,
                      ),
                    ),
                    trailing: _sortOption == option
                        ? const Icon(
                            Icons.check_rounded,
                            color: _accent,
                          )
                        : null,
                    onTap: () =>
                        Navigator.pop(context, option),
                  );
                },
              ).toList(),
            ),
          ),
        );
      },
    );

    if (selected != null && mounted) {
      setState(() {
        _sortOption = selected;
      });
    }
  }

  String _labelForSort(
    AndroidSortOption option,
  ) {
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

  Widget _buildOperationButton() {
    final manager = _manager;

    if (manager == null) {
      return const SizedBox.shrink();
    }

    final count =
        manager.activeOperations.length;

    final attention =
        manager.attentionRequiredCount > 0 ||
        manager.isPersistenceBlocked ||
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
          onPressed: _busy
              ? null
              : _openOperationCenter,
          icon: Icon(
            Icons.swap_horiz_rounded,
            color: attention
                ? _warning
                : _accent,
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

  Widget _buildLiveOperationPanel() {
    final manager = _manager;

    if (manager == null) {
      return const SizedBox.shrink();
    }

    final active = manager.activeOperation;
    final queued = manager.queuedCount;
    final attention =
        manager.attentionRequiredCount;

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

    final color = warning
        ? _warning
        : _accent;

    final progress = active?.progress;

    final supportsBytes =
        active?.capabilities
                .supportsByteProgress ??
            false;

    final progressValue = supportsBytes
        ? progress?.byteProgress ??
            progress?.itemProgress
        : progress?.itemProgress;

    final indeterminate =
        active?.status ==
            OperationStatus.preparing ||
        (active?.status ==
                OperationStatus.running &&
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
      subtitle =
          'Open Operation Center for details.';
    } else if (attention > 0) {
      title =
          '$attention '
          '${attention == 1 ? 'operation needs' : 'operations need'} attention';

      subtitle =
          'Review interrupted operations.';
    } else {
      title = '$queued queued operations';
      subtitle = 'Waiting for execution.';
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(
        12,
        0,
        12,
        10,
      ),
      decoration: BoxDecoration(
        color: const Color(0xFF242033),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: color.withValues(alpha: 0.20),
        ),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: _busy
              ? null
              : _openOperationCenter,
          borderRadius:
              BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.all(12),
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
                      size: 25,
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
                              color: Colors.white,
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
                    if (supportsBytes &&
                        progressValue != null &&
                        !indeterminate)
                      Text(
                        '${(progressValue * 100).toStringAsFixed(0)}%',
                        style: TextStyle(
                          color: color,
                          fontSize: 13,
                          fontWeight:
                              FontWeight.w700,
                        ),
                      ),
                    const SizedBox(width: 6),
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
                if (progress != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    '${progress.processedItems} of '
                    '${progress.totalItems} items processed',
                    style: const TextStyle(
                      color: _muted,
                      fontSize: 11,
                    ),
                  ),
                ],
                if (progress?.currentItem != null) ...[
                  const SizedBox(height: 5),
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
                    supportsBytes &&
                    active.status ==
                        OperationStatus.running &&
                    progress.bytesPerSecond > 0 &&
                    progress.bytesPerSecond.isFinite) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 14,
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
                if (active != null &&
                    active.request.backend ==
                        OperationBackend.androidSaf &&
                    active.request.isTransfer &&
                    active.status ==
                        OperationStatus.running) ...[
                  const SizedBox(height: 8),
                  const Text(
                    'Android document provider transfer. '
                    'Progress updates after each item.',
                    style: TextStyle(
                      color: _muted,
                      fontSize: 10,
                    ),
                  ),
                ],
                if (needsDecision) ...[
                  const SizedBox(height: 8),
                  const Text(
                    'Destination conflict. '
                    'Tap to review available actions.',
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

  Widget _buildHeader() {
    final hasSelection =
        _selection.hasSelection;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        12,
        14,
        12,
        12,
      ),
      child: Column(
        crossAxisAlignment:
            CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconButton(
                tooltip: hasSelection
                    ? 'Clear selection'
                    : 'Go back',
                onPressed: _busy
                    ? null
                    : _goBack,
                icon: Icon(
                  hasSelection
                      ? Icons.close_rounded
                      : Icons.arrow_back_rounded,
                  color: Colors.white70,
                ),
              ),
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: _primary.withValues(
                    alpha: 0.15,
                  ),
                  borderRadius:
                      BorderRadius.circular(13),
                ),
                child: Icon(
                  hasSelection
                      ? Icons.checklist_rounded
                      : Icons.folder_open_rounded,
                  color: _accent,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment:
                      CrossAxisAlignment.start,
                  children: [
                    Text(
                      hasSelection
                          ? '${_selection.selectedCount} selected'
                          : widget.documentsMode
                              ? 'Documents'
                              : 'File Explorer',
                      maxLines: 1,
                      overflow:
                          TextOverflow.ellipsis,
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
                      overflow:
                          TextOverflow.ellipsis,
                      softWrap: false,
                      style: const TextStyle(
                        color: _muted,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              _buildOperationButton(),
              PopupMenuButton<String>(
                enabled: !_busy && !_loading,
                icon: const Icon(
                  Icons.more_vert_rounded,
                  color: _accent,
                ),
                color: const Color(0xFF242530),
                shape: RoundedRectangleBorder(
                  borderRadius:
                      BorderRadius.circular(14),
                ),
                onSelected: (value) {
                  switch (value) {
                    case 'create':
                      _createFolder();
                      break;

                    case 'select':
                      _toggleSelectAll();
                      break;

                    case 'rename':
                      _renameSelected();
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

                    case 'operations':
                      _openOperationCenter();
                      break;
                  }
                },
                itemBuilder: (context) => [
                  if (!hasSelection &&
                      _currentUri != null &&
                      _error == null)
                    const PopupMenuItem(
                      value: 'create',
                      child: Text('Create folder'),
                    ),
                  if (_filteredEntries.isNotEmpty &&
                      _error == null)
                    PopupMenuItem(
                      value: 'select',
                      child: Text(
                        _filteredEntries.every(
                          _selection.isSelected,
                        )
                            ? 'Deselect all'
                            : 'Select all',
                      ),
                    ),
                  if (_selection.selectedCount == 1)
                    const PopupMenuItem(
                      value: 'rename',
                      child: Text('Rename selected'),
                    ),
                  if (hasSelection)
                    const PopupMenuItem(
                      value: 'clear',
                      child: Text('Clear selection'),
                    ),
                  if (!hasSelection &&
                      _currentUri != null &&
                      _error == null)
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
                  const PopupMenuDivider(),
                  const PopupMenuItem(
                    value: 'operations',
                    child: Text('Operation Center'),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _searchController,
            enabled: !hasSelection &&
                !_busy &&
                !_loading,
            onChanged: (value) {
              setState(() {
                _searchQuery = value;
              });
            },
            decoration: InputDecoration(
              hintText: 'Search in this folder',
              hintStyle: const TextStyle(
                color: Colors.white38,
                fontSize: 13,
              ),
              prefixIcon: const Icon(
                Icons.search_rounded,
                color: _accent,
              ),
              suffixIcon: _searchQuery.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      onPressed: _busy ||
                              _loading ||
                              hasSelection
                          ? null
                          : () {
                              _searchController.clear();

                              setState(() {
                                _searchQuery = '';
                              });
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
              contentPadding:
                  const EdgeInsets.symmetric(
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
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              _searchQuery.isEmpty
                  ? Icons.folder_open_outlined
                  : Icons.search_off_rounded,
              size: 54,
              color: _accent,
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
            Text(
              _searchQuery.isEmpty
                  ? 'Files in this folder will appear here'
                  : 'Try searching with a different name',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white38,
                fontSize: 12,
              ),
            ),
            if (_searchQuery.isEmpty) ...[
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: _busy
                    ? null
                    : _createFolder,
                icon: const Icon(
                  Icons.create_new_folder_outlined,
                ),
                label: const Text('Create folder'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildFileList() {
    final entries = _filteredEntries;

    return Expanded(
      child: entries.isEmpty
          ? _buildEmptyState()
          : ListView.builder(
              padding: const EdgeInsets.only(
                bottom: 20,
              ),
              itemCount: entries.length,
              itemBuilder: (context, index) {
                final entry = entries[index];

                return KeyedSubtree(
                  key: ValueKey(entry.uri),
                  child: AbsorbPointer(
                    absorbing: _busy,
                    child: AndroidFileListTile(
                      entry: entry,
                      onTap: () =>
                          _openEntry(entry),
                      onLongPress: () {
                        if (!_busy && !_loading) {
                          _selection.toggle(entry);
                        }
                      },
                      onChanged: _refresh,
                      selected:
                          _selection.isSelected(entry),
                    ),
                  ),
                );
              },
            ),
    );
  }

  Widget _buildError() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.folder_off_rounded,
              color: _accent,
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
              onPressed: _busy
                  ? null
                  : _showStorageAccessDialog,
              icon: const Icon(
                Icons.folder_open_rounded,
              ),
              label: const Text('Grant Access'),
            ),
            TextButton(
              onPressed: _busy
                  ? null
                  : _refresh,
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
            color: _accent,
          ),
        ),
      );
    }

    if (_error != null) {
      return Expanded(
        child: _buildError(),
      );
    }

    return _buildFileList();
  }

  Widget _buildStatusBar() {
    final entries = _filteredEntries;

    final folders = entries.where(
      (entry) => entry.isDir,
    ).length;

    final files = entries.length - folders;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        20,
        8,
        20,
        14,
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              _selection.hasSelection
                  ? '${_selection.selectedCount} selected'
                  : '${entries.length} items',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: _muted,
                fontSize: 11,
              ),
            ),
          ),
          Text(
            '$folders folders',
            style: const TextStyle(
              color: _muted,
              fontSize: 11,
            ),
          ),
          const SizedBox(width: 12),
          Text(
            '$files files',
            style: const TextStyle(
              color: _muted,
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<void>(
      canPop: !_busy &&
          !_loading &&
          _history.isEmpty &&
          !_selection.hasSelection,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && !_busy && !_loading) {
          _goBack();
        }
      },
      child: Scaffold(
        backgroundColor: _background,
        body: SafeArea(
          child: Column(
            children: [
              _buildHeader(),
              _buildLiveOperationPanel(),
              if (!_loading &&
                  _error == null &&
                  _currentUri != null)
                AndroidFolderBreadcrumb(
                  folderNames: _breadcrumbNames,
                  onNavigate:
                      _navigateToBreadcrumb,
                ),
              if (_selection.hasSelection &&
                  !_loading &&
                  _error == null)
                AndroidBulkSelectionActions(
                  selectedCount:
                      _selection.selectedCount,
                  busy: _busy,
                  onCopy: _bulkCopy,
                  onMove: _bulkMove,
                  onDelete: _bulkDelete,
                  onClear: () {
                    if (!_busy) {
                      _selection.clear();
                    }
                  },
                ),
              if (_busy)
                const LinearProgressIndicator(
                  minHeight: 2,
                  color: _accent,
                  backgroundColor: _surface,
                ),
              _buildContent(),
              if (!_loading && _error == null)
                _buildStatusBar(),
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
