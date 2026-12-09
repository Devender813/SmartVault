
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../../main.dart';

import '../operations/operation_center_screen.dart';
import '../operations/operation_manager.dart';
import '../operations/operation_models.dart';
import '../operations/operation_path_utils.dart';

import 'android_shared_storage_service.dart';

class AndroidFolderPickerDialog extends StatefulWidget {
  final String initialPath;
  final bool startFromRoot;

  const AndroidFolderPickerDialog({
    super.key,
    required this.initialPath,
    this.startFromRoot = true,
  });

  static Future<String?> show(
    BuildContext context, {
    required String initialPath,
    bool startFromRoot = true,
  }) {
    return showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AndroidFolderPickerDialog(
        initialPath: initialPath,
        startFromRoot: startFromRoot,
      ),
    );
  }

  @override
  State<AndroidFolderPickerDialog> createState() =>
      _AndroidFolderPickerDialogState();
}

class _AndroidFolderPickerDialogState
    extends State<AndroidFolderPickerDialog> {
  static const _surface = Color(0xFF1B1C24);
  static const _primary = Color(0xFF927CFF);
  static const _accent = Color(0xFFAA96FF);
  static const _muted = Color(0xFF9B9CA8);
  static const _warning = Color(0xFFFFC078);

  String get _root =>
      AndroidSharedStorageService.storageRoot;

  late String _currentPath;

  List<AndroidStorageEntry> _folders = [];

  OperationManager? _manager;

  String? _creationOperationId;
  String? _pendingFolderPath;
  String? _pendingFolderName;

  bool _loading = true;
  bool _creatingFolder = false;
  bool _handlingCompletion = false;
  bool _openingOperationCenter = false;

  String? _error;

  int _loadRequest = 0;

  bool get _atRoot =>
      _normalize(_currentPath) ==
      _normalize(_root);

  bool get _busy =>
      _loading || _creatingFolder;

  bool get _canCreateFolder {
    final manager = _manager;

    return !_busy &&
        _error == null &&
        manager != null &&
        manager.isInitialized &&
        !manager.isPersistenceBlocked;
  }

  OperationSnapshot? get _creationOperation {
    final id = _creationOperationId;

    if (id == null) return null;

    return _manager?.operationById(id);
  }

  @override
  void initState() {
    super.initState();

    _currentPath = widget.startFromRoot
        ? _normalize(_root)
        : _isInsideStorage(widget.initialPath)
            ? _normalize(widget.initialPath)
            : _normalize(_root);

    _loadFolders();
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

    _manager?.addListener(
      _onOperationsChanged,
    );
  }

  @override
  void dispose() {
    _loadRequest++;

    _manager?.removeListener(
      _onOperationsChanged,
    );

    super.dispose();
  }

  void _onOperationsChanged() {
    if (!mounted ||
        !_creatingFolder ||
        _creationOperationId == null) {
      return;
    }

    final operation = _creationOperation;

    if (operation == null) {
      return;
    }

    if (operation.isTerminal) {
      if (_handlingCompletion ||
          _openingOperationCenter) {
        return;
      }

      _handlingCompletion = true;

      WidgetsBinding.instance.addPostFrameCallback(
        (_) {
          if (!mounted) return;

          if (_openingOperationCenter) {
            _handlingCompletion = false;
            return;
          }

          unawaited(
            _handleCreationCompletion(operation),
          );
        },
      );

      return;
    }

    setState(() {});
  }

  Future<void> _handleCreationCompletion(
    OperationSnapshot operation,
  ) async {
    if (!mounted) return;

    if (operation.request.id !=
        _creationOperationId) {
      _handlingCompletion = false;
      return;
    }

    final newPath = _pendingFolderPath;
    final folderName = _pendingFolderName;

    final successful =
        operation.status ==
            OperationStatus.completed &&
        operation.result?.successfulItems == 1 &&
        operation.result?.requiresRecovery != true;

    final cancelled =
        operation.status ==
            OperationStatus.cancelled;

    String? failureMessage;

    if (!successful && !cancelled) {
      final result = operation.result;

      if (result != null &&
          result.failures.isNotEmpty) {
        failureMessage =
            result.failures.first.message;
      } else {
        failureMessage =
            operation.errorMessage ??
            operation.statusLabel;
      }
    }

    try {
      if (successful && newPath != null) {
        if (!_isInsideStorage(newPath)) {
          throw StateError(
            'Invalid created folder location.',
          );
        }

        await OperationPathUtils.ensureDestination(
          newPath,
          OperationBackend.androidSharedStorage,
        );

        if (!mounted) return;

        _clearCreationState();

        await _navigateTo(newPath);

        return;
      }
    } catch (error) {
      failureMessage =
          'The operation completed, but the new '
          'folder could not be opened: $error';
    }

    if (!mounted) return;

    _clearCreationState();

    await _loadFolders();

    if (!mounted) return;

    if (cancelled) {
      return;
    }

    if (failureMessage != null) {
      await _showErrorDialog(
        title: 'Unable to open new folder',
        message:
            '${folderName ?? 'Folder'}\n\n'
            '$failureMessage',
      );
    }
  }

  void _clearCreationState() {
    if (!mounted) return;

    setState(() {
      _creatingFolder = false;
      _handlingCompletion = false;

      _creationOperationId = null;
      _pendingFolderPath = null;
      _pendingFolderName = null;
    });
  }

  Future<void> _openOperationCenter() async {
    if (!mounted ||
        _manager == null ||
        _openingOperationCenter) {
      return;
    }

    setState(() {
      _openingOperationCenter = true;
    });

    try {
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) =>
              const OperationCenterScreen(),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _openingOperationCenter = false;
        });

        _onOperationsChanged();
      }
    }
  }

  void _cancelCreation() {
    final manager = _manager;
    final operation = _creationOperation;

    if (manager == null ||
        operation == null ||
        !operation.canCancel) {
      return;
    }

    manager.cancel(operation.request.id);
  }

  bool _isInsideStorage(String path) {
    if (path.trim().isEmpty ||
        path.contains('\u0000') ||
        path.contains('\\')) {
      return false;
    }

    final normalized = _normalize(path);
    final root = _normalize(_root);

    if (normalized != root &&
        !normalized.startsWith('$root/')) {
      return false;
    }

    if (normalized == root) {
      return true;
    }

    final relativePath =
        normalized.substring(root.length + 1);

    return relativePath.split('/').every(
          (segment) =>
              segment.isNotEmpty &&
              segment != '.' &&
              segment != '..',
        );
  }

  String _normalize(String path) {
    var normalized = path;

    while (normalized.length > 1 &&
        normalized.endsWith('/')) {
      normalized = normalized.substring(
        0,
        normalized.length - 1,
      );
    }

    return normalized;
  }

  String get _folderName {
    if (_atRoot) {
      return 'Internal storage';
    }

    final parts = _currentPath
        .split('/')
        .where((part) => part.isNotEmpty)
        .toList();

    return parts.isEmpty
        ? 'Folder'
        : parts.last;
  }

  Future<void> _loadFolders() async {
    final request = ++_loadRequest;

    final path = _currentPath;

    if (!mounted) return;

    if (!_isInsideStorage(path)) {
      setState(() {
        _folders = [];
        _error = 'Invalid folder location.';
        _loading = false;
      });

      return;
    }

    setState(() {
      _loading = true;
      _error = null;
      _folders = [];
    });

    try {
      final entries =
          await AndroidSharedStorageService
              .listFolder(path);

      if (!mounted ||
          request != _loadRequest) {
        return;
      }

      final folders = entries
          .where((entry) => entry.isDirectory)
          .toList();

      folders.sort(
        (a, b) => a.name
            .toLowerCase()
            .compareTo(
              b.name.toLowerCase(),
            ),
      );

      setState(() {
        _folders = folders;
        _loading = false;
      });
    } catch (error) {
      if (!mounted ||
          request != _loadRequest) {
        return;
      }

      setState(() {
        _folders = [];
        _error = error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _navigateTo(
    String path,
  ) async {
    if (_creatingFolder) return;

    if (!_isInsideStorage(path)) return;

    final normalized = _normalize(path);

    if (!mounted) return;

    setState(() {
      _currentPath = normalized;
    });

    await _loadFolders();
  }

  Future<void> _openFolder(
    AndroidStorageEntry folder,
  ) async {
    if (_busy || !folder.isDirectory) {
      return;
    }

    await _navigateTo(folder.path);
  }

  Future<void> _goHome() async {
    if (_creatingFolder) return;

    await _navigateTo(_root);
  }

  Future<void> _goUp() async {
    if (_creatingFolder || _atRoot) {
      return;
    }

    final parent = _normalize(
      Directory(_currentPath).parent.path,
    );

    if (!_isInsideStorage(parent)) {
      return;
    }

    await _navigateTo(parent);
  }

  String? _validateFolderName(
    String? value,
  ) {
    final name = value?.trim() ?? '';

    if (name.isEmpty) {
      return 'Enter a folder name.';
    }

    try {
      OperationPathUtils.validateName(name);

      return null;
    } catch (_) {
      return 'Enter a valid folder name.';
    }
  }

  Future<void> _showErrorDialog({
    required String title,
    required String message,
  }) async {
    if (!mounted) return;

    await showDialog<void>(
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
                Icons.warning_amber_rounded,
                color: _warning,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(title),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: SelectableText(
              message,
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 13,
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () =>
                  Navigator.pop(dialogContext),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _createFolder() async {
    if (!_canCreateFolder) {
      return;
    }

    final manager = _manager;

    if (manager == null) return;

    final parentPath = _currentPath;
    final parentName = _folderName;

    final formKey = GlobalKey<FormState>();

    String folderName = '';

    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        void submit() {
          if (formKey.currentState?.validate() !=
              true) {
            return;
          }

          Navigator.pop(
            dialogContext,
            folderName.trim(),
          );
        }

        return AlertDialog(
          backgroundColor: _surface,
          shape: RoundedRectangleBorder(
            borderRadius:
                BorderRadius.circular(20),
          ),
          title: const Row(
            children: [
              Icon(
                Icons.create_new_folder_outlined,
                color: _accent,
              ),
              SizedBox(width: 10),
              Expanded(
                child: Text('New folder'),
              ),
            ],
          ),
          content: Form(
            key: formKey,
            child: TextFormField(
              autofocus: true,
              textInputAction:
                  TextInputAction.done,
              decoration: InputDecoration(
                labelText: 'Folder name',
                hintText: 'Enter folder name',
                filled: true,
                fillColor:
                    const Color(0xFF24252E),
                border: OutlineInputBorder(
                  borderRadius:
                      BorderRadius.circular(12),
                ),
              ),
              validator: _validateFolderName,
              onChanged: (value) {
                folderName = value;
              },
              onFieldSubmitted: (_) =>
                  submit(),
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
                foregroundColor: Colors.white,
              ),
              onPressed: submit,
              child: const Text('Create'),
            ),
          ],
        );
      },
    );

    if (!mounted ||
        name == null ||
        name.isEmpty) {
      return;
    }

    if (_currentPath != parentPath ||
        !_canCreateFolder ||
        !identical(manager, _manager)) {
      return;
    }

    setState(() {
      _creatingFolder = true;
    });

    try {
      final newPath =
          OperationPathUtils.join(
        parentPath,
        name,
      );

      if (!_isInsideStorage(newPath)) {
        throw ArgumentError(
          'Invalid destination folder.',
        );
      }

      await OperationPathUtils.ensureDestination(
        parentPath,
        OperationBackend.androidSharedStorage,
      );

      if (!mounted) return;

      final existingType =
          await FileSystemEntity.type(
        newPath,
        followLinks: false,
      );

      if (!mounted) return;

      if (existingType !=
          FileSystemEntityType.notFound) {
        throw FileSystemException(
          'An item with this name already exists.',
          newPath,
        );
      }

      if (!manager.isInitialized ||
          manager.isPersistenceBlocked ||
          !identical(manager, _manager)) {
        throw StateError(
          'Operation Manager is unavailable.',
        );
      }

      final request = OperationRequest(
        id: manager.generateId(),
        type: OperationType.createFolder,
        backend:
            OperationBackend.androidSharedStorage,
        items: [
          OperationItem(
            source: parentPath,
            name: parentName,
            isDirectory: true,
          ),
        ],
        newName: name,
        conflictPolicy:
            OperationConflictPolicy.ask,
      );

      setState(() {
        _creationOperationId = request.id;
        _pendingFolderPath = newPath;
        _pendingFolderName = name;
      });

      manager.enqueue(request);

      _onOperationsChanged();
    } catch (error) {
      if (!mounted) return;

      _clearCreationState();

      await _showErrorDialog(
        title: 'Unable to create folder',
        message: error.toString(),
      );
    }
  }

  void _selectFolder() {
    if (_busy ||
        _error != null ||
        !_isInsideStorage(_currentPath)) {
      return;
    }

    Navigator.pop(
      context,
      _currentPath,
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight =
        MediaQuery.sizeOf(context).height;

    final dialogHeight =
        (screenHeight * 0.46)
            .clamp(140.0, 420.0)
            .toDouble();

    return PopScope<String>(
      canPop: _atRoot && !_creatingFolder,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop &&
            !_atRoot &&
            !_creatingFolder) {
          _goUp();
        }
      },
      child: AlertDialog(
        backgroundColor: _surface,
        shape: RoundedRectangleBorder(
          borderRadius:
              BorderRadius.circular(22),
        ),
        insetPadding:
            const EdgeInsets.symmetric(
          horizontal: 20,
          vertical: 20,
        ),
        titlePadding:
            const EdgeInsets.fromLTRB(
          18,
          18,
          12,
          8,
        ),
        contentPadding:
            const EdgeInsets.fromLTRB(
          14,
          8,
          14,
          8,
        ),
        actionsPadding:
            const EdgeInsets.fromLTRB(
          14,
          8,
          14,
          14,
        ),
        title: _buildTitle(),
        content: SizedBox(
          width: 480,
          height: dialogHeight,
          child: Column(
            crossAxisAlignment:
                CrossAxisAlignment.start,
            children: [
              _buildBreadcrumbs(),
              const SizedBox(height: 12),
              _buildFolderToolbar(),
              const SizedBox(height: 8),
              Expanded(
                child: _buildFolderList(),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _creatingFolder
                ? null
                : () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton.icon(
            onPressed: _busy || _error != null
                ? null
                : _selectFolder,
            icon: const Icon(
              Icons.check_rounded,
              size: 19,
            ),
            label: const Text(
              'Select folder',
            ),
            style: FilledButton.styleFrom(
              backgroundColor: _primary,
              foregroundColor: Colors.white,
              padding:
                  const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTitle() {
    return Row(
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: _accent.withValues(
              alpha: 0.13,
            ),
            borderRadius:
                BorderRadius.circular(12),
          ),
          child: const Icon(
            Icons.folder_open_rounded,
            color: _accent,
            size: 24,
          ),
        ),
        const SizedBox(width: 12),
        const Expanded(
          child: Column(
            crossAxisAlignment:
                CrossAxisAlignment.start,
            children: [
              Text(
                'Choose destination',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              SizedBox(height: 4),
              Text(
                'Select where to place your files',
                style: TextStyle(
                  color: _muted,
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildBreadcrumbs() {
    final root = _normalize(_root);

    final relativePath = _atRoot
        ? ''
        : _currentPath.substring(
            root.length + 1,
          );

    final segments = relativePath
        .split('/')
        .where((segment) => segment.isNotEmpty)
        .toList();

    final breadcrumbs = <Widget>[
      _buildBreadcrumb(
        label: 'Internal storage',
        path: root,
        isCurrent: _atRoot,
        icon: Icons.storage_rounded,
      ),
    ];

    String path = root;

    for (int index = 0;
        index < segments.length;
        index++) {
      path = '$path/${segments[index]}';

      breadcrumbs.add(
        const Icon(
          Icons.chevron_right_rounded,
          color: _muted,
          size: 15,
        ),
      );

      breadcrumbs.add(
        _buildBreadcrumb(
          label: segments[index],
          path: path,
          isCurrent:
              index == segments.length - 1,
        ),
      );
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: const Color(0xFF24252E),
        borderRadius:
            BorderRadius.circular(11),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: breadcrumbs,
        ),
      ),
    );
  }

  Widget _buildBreadcrumb({
    required String label,
    required String path,
    required bool isCurrent,
    IconData? icon,
  }) {
    return Material(
      color: isCurrent
          ? _accent.withValues(alpha: 0.12)
          : Colors.transparent,
      borderRadius:
          BorderRadius.circular(8),
      child: InkWell(
        borderRadius:
            BorderRadius.circular(8),
        onTap: _creatingFolder || isCurrent
            ? null
            : () => _navigateTo(path),
        child: Padding(
          padding:
              const EdgeInsets.symmetric(
            horizontal: 8,
            vertical: 8,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: 15,
                  color: isCurrent
                      ? _accent
                      : _muted,
                ),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: TextStyle(
                  color: isCurrent
                      ? _accent
                      : _muted,
                  fontSize: 11,
                  fontWeight: isCurrent
                      ? FontWeight.w600
                      : FontWeight.normal,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFolderToolbar() {
    return Row(
      children: [
        IconButton(
          tooltip: 'Internal storage',
          onPressed:
              _atRoot || _creatingFolder
                  ? null
                  : _goHome,
          icon: const Icon(
            Icons.home_outlined,
            size: 21,
          ),
        ),
        IconButton(
          tooltip: 'Parent folder',
          onPressed:
              _atRoot || _creatingFolder
                  ? null
                  : _goUp,
          icon: const Icon(
            Icons.arrow_upward_rounded,
            size: 21,
          ),
        ),
        Expanded(
          child: Text(
            _folderName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        IconButton(
          tooltip: 'Refresh folders',
          onPressed:
              _busy ? null : _loadFolders,
          icon: const Icon(
            Icons.refresh_rounded,
            size: 20,
          ),
        ),
        IconButton(
          tooltip: _canCreateFolder
              ? 'Create new folder'
              : 'Folder creation unavailable',
          onPressed: _canCreateFolder
              ? _createFolder
              : null,
          icon: Icon(
            Icons.create_new_folder_outlined,
            color: _canCreateFolder
                ? _accent
                : Colors.white30,
            size: 23,
          ),
        ),
      ],
    );
  }

  Widget _buildCreationState() {
    final operation = _creationOperation;

    final queued =
        operation?.status ==
            OperationStatus.queued;

    final active =
        _manager?.activeOperation;

    final conflictWaiting =
        active?.status ==
            OperationStatus.waitingForConflict;

    final cancelling =
        operation?.status ==
            OperationStatus.cancelling;

    final canCancel =
        operation?.canCancel ?? false;

    final String status;

    if (cancelling) {
      status = 'Cancelling folder creation...';
    } else if (queued && conflictWaiting) {
      status =
          'Another operation needs attention.';
    } else if (queued) {
      status =
          'Waiting in the operation queue...';
    } else if (operation?.isTerminal == true) {
      status = 'Checking operation result...';
    } else if (operation == null) {
      status = 'Preparing folder creation...';
    } else {
      status = 'Creating folder...';
    }

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                color: _accent.withValues(
                  alpha: 0.10,
                ),
                borderRadius:
                    BorderRadius.circular(16),
              ),
              child: const Icon(
                Icons.create_new_folder_outlined,
                color: _accent,
                size: 30,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              _pendingFolderName ??
                  'New folder',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              status,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: conflictWaiting
                    ? _warning
                    : _muted,
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 16),
            ClipRRect(
              borderRadius:
                  BorderRadius.circular(8),
              child: const LinearProgressIndicator(
                minHeight: 5,
                color: _accent,
                backgroundColor:
                    Color(0xFF383442),
              ),
            ),
            if (queued) ...[
              const SizedBox(height: 10),
              const Text(
                'The folder will open automatically '
                'after successful creation.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: _muted,
                  fontSize: 11,
                ),
              ),
            ],
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                OutlinedButton.icon(
                  onPressed:
                      _openingOperationCenter
                          ? null
                          : _openOperationCenter,
                  icon: const Icon(
                    Icons.swap_horiz_rounded,
                    size: 18,
                  ),
                  label: const Text(
                    'Operations',
                  ),
                ),
                if (canCancel)
                  TextButton.icon(
                    onPressed: _cancelCreation,
                    icon: const Icon(
                      Icons.close_rounded,
                      size: 17,
                    ),
                    label: const Text(
                      'Cancel creation',
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFolderList() {
    if (_creatingFolder) {
      return _buildCreationState();
    }

    if (_loading) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(
              color: _accent,
              strokeWidth: 3,
            ),
            SizedBox(height: 14),
            Text(
              'Loading folders...',
              style: TextStyle(
                color: _muted,
                fontSize: 12,
              ),
            ),
          ],
        ),
      );
    }

    if (_error != null) {
      return _buildErrorState();
    }

    if (_folders.isEmpty) {
      return _buildEmptyState();
    }

    return Scrollbar(
      child: ListView.separated(
        key: ValueKey(_currentPath),
        itemCount: _folders.length,
        separatorBuilder: (_, __) =>
            const SizedBox(height: 5),
        itemBuilder: (context, index) {
          return _buildFolderTile(
            _folders[index],
          );
        },
      ),
    );
  }

  Widget _buildFolderTile(
    AndroidStorageEntry folder,
  ) {
    return Material(
      color: const Color(0xFF24252E),
      borderRadius:
          BorderRadius.circular(11),
      child: ListTile(
        dense: true,
        shape: RoundedRectangleBorder(
          borderRadius:
              BorderRadius.circular(11),
        ),
        contentPadding:
            const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 3,
        ),
        leading: Container(
          width: 37,
          height: 37,
          decoration: BoxDecoration(
            color: _accent.withValues(
              alpha: 0.10,
            ),
            borderRadius:
                BorderRadius.circular(10),
          ),
          child: const Icon(
            Icons.folder_rounded,
            color: _accent,
            size: 23,
          ),
        ),
        title: Text(
          folder.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
        ),
        trailing: const Icon(
          Icons.chevron_right_rounded,
          color: _muted,
          size: 20,
        ),
        onTap: () => _openFolder(folder),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: _accent.withValues(
                    alpha: 0.10,
                  ),
                  borderRadius:
                      BorderRadius.circular(18),
                ),
                child: const Icon(
                  Icons.folder_open_rounded,
                  color: _accent,
                  size: 32,
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'No subfolders',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Select this folder or create '
                'a new destination.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: _muted,
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _canCreateFolder
                    ? _createFolder
                    : null,
                icon: const Icon(
                  Icons.create_new_folder_outlined,
                  size: 18,
                ),
                label: const Text('New folder'),
              ),
              if (!_canCreateFolder) ...[
                const SizedBox(height: 8),
                const Text(
                  'Folder creation is currently '
                  'unavailable.',
                  textAlign: TextAlign.center,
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
    );
  }

  Widget _buildErrorState() {
    return Center(
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.folder_off_rounded,
                color: _warning,
                size: 38,
              ),
              const SizedBox(height: 12),
              const Text(
                'Unable to access folder',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _error!,
                maxLines: 5,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: _muted,
                  fontSize: 11,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  OutlinedButton.icon(
                    onPressed: _loadFolders,
                    icon: const Icon(
                      Icons.refresh_rounded,
                      size: 17,
                    ),
                    label: const Text('Retry'),
                  ),
                  if (!_atRoot)
                    TextButton.icon(
                      onPressed: _goHome,
                      icon: const Icon(
                        Icons.home_outlined,
                        size: 17,
                      ),
                      label: const Text(
                        'Internal storage',
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
