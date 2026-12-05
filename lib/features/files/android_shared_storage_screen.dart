
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';

import 'android_shared_storage_service.dart';
import 'android_folder_picker_dialog.dart';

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

  List<AndroidStorageEntry> _entries = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _currentPath = widget.initialPath ?? _root;
    _loadFolder();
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
        _entries = entries;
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

  Future<void> _openEntry(AndroidStorageEntry entry) async {
    if (entry.isDirectory) {
      setState(() => _currentPath = entry.path);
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
      await _loadFolder();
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
      await _loadFolder();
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
      await _loadFolder();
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

      await _loadFolder();
      _showMessage(move ? 'Item moved' : 'Item copied');
    } catch (error) {
      _showMessage(
        'Could not ${move ? 'move' : 'copy'} item: $error',
      );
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

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _currentPath == _root,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _currentPath != _root) {
          _goBack();
        }
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF101116),
        appBar: AppBar(
          backgroundColor: const Color(0xFF101116),
          leading: IconButton(
            onPressed: _currentPath == _root ? null : _goBack,
            icon: const Icon(Icons.arrow_back_rounded),
          ),
          title: Text(
            _folderName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          actions: [
            IconButton(
              tooltip: 'Refresh',
              onPressed: _loadFolder,
              icon: const Icon(Icons.refresh_rounded),
            ),
            IconButton(
              tooltip: 'Create folder',
              onPressed: _createFolder,
              icon: const Icon(Icons.create_new_folder_outlined),
            ),
          ],
        ),
        body: Column(
          children: [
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
            Expanded(
              child: _loading
                  ? const Center(
                      child: CircularProgressIndicator(
                        color: Color(0xFFAA96FF),
                      ),
                    )
                  : _error != null
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.folder_off_rounded,
                                  size: 44,
                                  color: Colors.white38,
                                ),
                                const SizedBox(height: 12),
                                const Text(
                                  'Unable to access this folder',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  _error!,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: Colors.white54,
                                    fontSize: 12,
                                  ),
                                ),
                                const SizedBox(height: 16),
                                FilledButton(
                                  onPressed: _loadFolder,
                                  child: const Text('Try again'),
                                ),
                              ],
                            ),
                          ),
                        )
                      : _entries.isEmpty
                          ? const Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.folder_open_rounded,
                                    size: 54,
                                    color: Colors.white24,
                                  ),
                                  SizedBox(height: 12),
                                  Text(
                                    'This folder is empty',
                                    style: TextStyle(
                                      color: Colors.white54,
                                    ),
                                  ),
                                ],
                              ),
                            )
                          : RefreshIndicator(
                              onRefresh: _loadFolder,
                              color: const Color(0xFFAA96FF),
                              child: ListView.builder(
                                physics:
                                    const AlwaysScrollableScrollPhysics(),
                                itemCount: _entries.length,
                                itemBuilder: (context, index) {
                                  final entry = _entries[index];

                                  return Container(
                                    margin: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(
                                        alpha: 0.035,
                                      ),
                                      borderRadius:
                                          BorderRadius.circular(14),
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
                                              style: TextStyle(
                                                color: Colors.redAccent,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
            ),
          ],
        ),
      ),
    );
  }
}
