
import 'dart:io';

import 'package:flutter/material.dart';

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
  static const _accent = Color(0xFFAA96FF);

  static const _muted = Color(0xFF9B9CA8);

  String get _root =>
      AndroidSharedStorageService.storageRoot;

  late String _currentPath;

  List<AndroidStorageEntry> _folders = [];

  bool _loading = true;

  bool _creatingFolder = false;

  String? _error;

  int _loadRequest = 0;

  bool get _atRoot =>
      _normalize(_currentPath) == _normalize(_root);

  bool get _busy =>
      _loading || _creatingFolder;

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
          await AndroidSharedStorageService.listFolder(
        path,
      );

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
            .compareTo(b.name.toLowerCase()),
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
    if (_busy ||
        !folder.isDirectory) {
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

    if (name == '.' ||
        name == '..' ||
        name.contains('/') ||
        name.contains('\\') ||
        name.contains('\u0000')) {
      return 'Enter a valid folder name.';
    }

    return null;
  }

  Future<void> _createFolder() async {
    if (_busy || _error != null) {
      return;
    }

    final parentPath = _currentPath;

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
          backgroundColor:
              const Color(0xFF1B1C24),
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

    if (_currentPath != parentPath) {
      return;
    }

    setState(() {
      _creatingFolder = true;
    });

    try {
      await AndroidSharedStorageService.createFolder(
        parentPath: parentPath,
        folderName: name,
      );

      if (!mounted) return;

      setState(() {
        _creatingFolder = false;
      });

      final newPath = '$parentPath/$name';

      if (_isInsideStorage(newPath)) {
        await _navigateTo(newPath);
      } else {
        await _loadFolders();
      }
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _creatingFolder = false;
      });

      await showDialog<void>(
        context: context,
        builder: (dialogContext) {
          return AlertDialog(
            title: const Text(
              'Unable to create folder',
            ),
            content: SingleChildScrollView(
              child: SelectableText(
                error.toString(),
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
        backgroundColor:
            const Color(0xFF1B1C24),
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
              backgroundColor:
                  const Color(0xFF927CFF),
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
          tooltip: 'Create new folder',
          onPressed: _busy || _error != null
              ? null
              : _createFolder,
          icon: const Icon(
            Icons.create_new_folder_outlined,
            color: _accent,
            size: 23,
          ),
        ),
      ],
    );
  }

  Widget _buildFolderList() {
    if (_busy) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(
              color: _accent,
              strokeWidth: 3,
            ),

            const SizedBox(height: 14),

            Text(
              _creatingFolder
                  ? 'Creating folder...'
                  : 'Loading folders...',
              style: const TextStyle(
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
                onPressed: _createFolder,
                icon: const Icon(
                  Icons.create_new_folder_outlined,
                  size: 18,
                ),
                label: const Text('New folder'),
              ),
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
                color: Color(0xFFFFC078),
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
