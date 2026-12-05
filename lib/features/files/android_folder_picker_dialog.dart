
import 'dart:io';

import 'package:flutter/material.dart';

import 'android_shared_storage_service.dart';

class AndroidFolderPickerDialog extends StatefulWidget {
  final String initialPath;

  const AndroidFolderPickerDialog({
    super.key,
    required this.initialPath,
  });

  static Future<String?> show(
    BuildContext context, {
    required String initialPath,
  }) {
    return showDialog<String>(
      context: context,
      builder: (_) => AndroidFolderPickerDialog(
        initialPath: initialPath,
      ),
    );
  }

  @override
  State<AndroidFolderPickerDialog> createState() =>
      _AndroidFolderPickerDialogState();
}

class _AndroidFolderPickerDialogState
    extends State<AndroidFolderPickerDialog> {
  String get _root => AndroidSharedStorageService.storageRoot;

  late String _currentPath;

  List<AndroidStorageEntry> _folders = [];
  bool _loading = true;
  String? _error;
  int _loadRequest = 0;

  @override
  void initState() {
    super.initState();

    _currentPath = _isInsideStorage(widget.initialPath)
        ? _normalize(widget.initialPath)
        : _normalize(_root);

    _loadFolders();
  }

  bool _isInsideStorage(String path) {
    if (path.trim().isEmpty || path.contains('\u0000')) {
      return false;
    }

    final normalized = _normalize(path);
    final root = _normalize(_root);

    if (normalized != root &&
        !normalized.startsWith('$root/')) {
      return false;
    }

    if (normalized == root) return true;

    final relativePath = normalized.substring(root.length + 1);

    return relativePath.split('/').every(
          (segment) =>
              segment.isNotEmpty &&
              segment != '.' &&
              segment != '..',
        );
  }

  String _normalize(String path) {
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

  String get _folderName {
    if (_normalize(_currentPath) == _normalize(_root)) {
      return 'Internal storage';
    }

    final parts = _currentPath
        .split('/')
        .where((part) => part.isNotEmpty)
        .toList();

    return parts.isEmpty ? 'Folder' : parts.last;
  }

  Future<void> _loadFolders() async {
    final request = ++_loadRequest;
    final path = _currentPath;

    if (!_isInsideStorage(path)) {
      if (!mounted) return;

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
    });

    try {
      final entries =
          await AndroidSharedStorageService.listFolder(path);

      if (!mounted || request != _loadRequest) return;

      setState(() {
        _folders = entries
            .where((entry) => entry.isDirectory)
            .toList();
        _loading = false;
      });
    } catch (error) {
      if (!mounted || request != _loadRequest) return;

      setState(() {
        _folders = [];
        _error = error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _openFolder(AndroidStorageEntry folder) async {
    if (_loading || !folder.isDirectory) return;

    final path = _normalize(folder.path);

    if (!_isInsideStorage(path)) return;

    setState(() {
      _currentPath = path;
    });

    await _loadFolders();
  }

  Future<void> _goUp() async {
    if (_loading ||
        _normalize(_currentPath) == _normalize(_root)) {
      return;
    }

    final parent = _normalize(
      Directory(_currentPath).parent.path,
    );

    if (!_isInsideStorage(parent)) return;

    setState(() {
      _currentPath = parent;
    });

    await _loadFolders();
  }

  @override
  Widget build(BuildContext context) {
    final atRoot =
        _normalize(_currentPath) == _normalize(_root);

    return PopScope(
      canPop: atRoot,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && !atRoot && !_loading) {
          _goUp();
        }
      },
      child: AlertDialog(
        backgroundColor: const Color(0xFF1B1C24),
        titlePadding: const EdgeInsets.fromLTRB(20, 18, 12, 8),
        contentPadding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        actionsPadding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
        title: Row(
          children: [
            IconButton(
              tooltip: 'Go up',
              onPressed: atRoot || _loading || _error != null
                  ? null
                  : _goUp,
              icon: const Icon(Icons.arrow_back_rounded),
            ),
            Expanded(
              child: Text(
                _folderName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: double.maxFinite,
          height: 340,
          child: Column(
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  _currentPath,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white54,
                    fontSize: 11,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: _loading
                    ? const Center(
                        child: CircularProgressIndicator(
                          color: Color(0xFFAA96FF),
                        ),
                      )
                    : _error != null
                        ? Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.folder_off_rounded,
                                  color: Colors.white38,
                                  size: 32,
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  _error!,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: Colors.white54,
                                    fontSize: 12,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                TextButton.icon(
                                  onPressed: _loadFolders,
                                  icon: const Icon(Icons.refresh_rounded),
                                  label: const Text('Retry'),
                                ),
                              ],
                            ),
                          )
                        : _folders.isEmpty
                            ? const Center(
                                child: Text(
                                  'No folders here',
                                  style: TextStyle(
                                    color: Colors.white54,
                                  ),
                                ),
                              )
                            : ListView.builder(
                                itemCount: _folders.length,
                                itemBuilder: (context, index) {
                                  final folder = _folders[index];

                                  return ListTile(
                                    dense: true,
                                    leading: const Icon(
                                      Icons.folder_rounded,
                                      color: Color(0xFFAA96FF),
                                    ),
                                    title: Text(
                                      folder.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 13,
                                      ),
                                    ),
                                    trailing: const Icon(
                                      Icons.chevron_right_rounded,
                                      color: Colors.white38,
                                    ),
                                    onTap: _loading || _error != null
                                        ? null
                                        : () => _openFolder(folder),
                                  );
                                },
                              ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton.icon(
            onPressed: _loading || _error != null
                ? null
                : () => Navigator.pop(context, _currentPath),
            icon: const Icon(Icons.check_rounded),
            label: const Text('Select folder'),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF927CFF),
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}
