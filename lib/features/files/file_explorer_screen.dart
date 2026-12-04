
import 'dart:io';

import 'package:flutter/material.dart';

import 'file_explorer_service.dart';
import 'file_operations_service.dart';

enum FileSortOption {
  nameAscending,
  nameDescending,
  size,
  foldersFirst,
}

class FileExplorerScreen extends StatefulWidget {
  const FileExplorerScreen({super.key});

  @override
  State<FileExplorerScreen> createState() =>
      _FileExplorerScreenState();
}

class _FileExplorerScreenState extends State<FileExplorerScreen> {
  Directory? currentDirectory;
  List<FileSystemEntity> files = [];
  bool isLoading = true;
  String? errorMessage;
  String searchQuery = '';
  FileSortOption sortOption = FileSortOption.foldersFirst;

  @override
  void initState() {
    super.initState();
    _loadRoot();
  }

  Future<void> _loadRoot() async {
    try {
      final root =
          await FileExplorerService.getRootDirectory();
      await _openDirectory(root);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        errorMessage = error.toString();
        isLoading = false;
      });
    }
  }

  Future<void> _openDirectory(Directory directory) async {
    setState(() {
      isLoading = true;
      errorMessage = null;
      searchQuery = '';
    });

    try {
      final result =
          await FileExplorerService.listDirectory(directory);

      if (!mounted) return;

      setState(() {
        currentDirectory = directory;
        files = result;
        isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        errorMessage = error.toString();
        isLoading = false;
      });
    }
  }

  Future<void> _refresh() async {
    if (currentDirectory != null) {
      await _openDirectory(currentDirectory!);
    }
  }

  List<FileSystemEntity> get filteredFiles {
    final result = files.where((file) {
      return FileExplorerService.getName(file.path)
          .toLowerCase()
          .contains(searchQuery.toLowerCase());
    }).toList();

    result.sort((a, b) {
      final aName =
          FileExplorerService.getName(a.path).toLowerCase();
      final bName =
          FileExplorerService.getName(b.path).toLowerCase();

      switch (sortOption) {
        case FileSortOption.nameAscending:
          return aName.compareTo(bName);
        case FileSortOption.nameDescending:
          return bName.compareTo(aName);
        case FileSortOption.size:
          return _getSize(b).compareTo(_getSize(a));
        case FileSortOption.foldersFirst:
          if (a is Directory && b is! Directory) return -1;
          if (a is! Directory && b is Directory) return 1;
          return aName.compareTo(bName);
      }
    });

    return result;
  }

  int _getSize(FileSystemEntity entity) {
    try {
      if (entity is File) return entity.lengthSync();
    } catch (_) {}
    return 0;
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

  Future<void> _createItem({required bool folder}) async {
    if (currentDirectory == null) return;

    final controller = TextEditingController();

    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1B1C24),
        title: Text(
          folder ? 'Create folder' : 'Create file',
          style: const TextStyle(color: Colors.white),
        ),
        content: TextField(
          controller: controller,
          autofocus: true,
          style: const TextStyle(color: Colors.white),
          decoration: InputDecoration(
            hintText: folder ? 'Folder name' : 'File name',
            hintStyle: const TextStyle(color: Colors.white38),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () =>
                Navigator.pop(context, controller.text.trim()),
            child: const Text('Create'),
          ),
        ],
      ),
    );

    controller.dispose();

    if (name == null || name.trim().isEmpty) return;

    try {
      if (folder) {
        await FileOperationsService.createFolder(
          currentDirectory!,
          name,
        );
      } else {
        await FileOperationsService.createFile(
          currentDirectory!,
          name,
        );
      }

      await _refresh();
      _showMessage('${folder ? 'Folder' : 'File'} created.');
    } catch (error) {
      _showMessage(error.toString());
    }
  }

  Future<void> _renameItem(FileSystemEntity entity) async {
    final controller = TextEditingController(
      text: FileExplorerService.getName(entity.path),
    );

    final newName = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1B1C24),
        title: const Text(
          'Rename item',
          style: TextStyle(color: Colors.white),
        ),
        content: TextField(
          controller: controller,
          autofocus: true,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
            hintText: 'New name',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () =>
                Navigator.pop(context, controller.text.trim()),
            child: const Text('Rename'),
          ),
        ],
      ),
    );

    controller.dispose();

    if (newName == null || newName.trim().isEmpty) return;

    try {
      await FileOperationsService.rename(entity, newName);
      await _refresh();
      _showMessage('Item renamed.');
    } catch (error) {
      _showMessage(error.toString());
    }
  }

  Future<void> _deleteItem(FileSystemEntity entity) async {
    final name = FileExplorerService.getName(entity.path);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1B1C24),
        title: const Text(
          'Delete item?',
          style: TextStyle(color: Colors.white),
        ),
        content: Text(
          'Are you sure you want to delete "$name"? '
          'This cannot be undone.',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text(
              'Delete',
              style: TextStyle(color: Colors.redAccent),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      await FileOperationsService.delete(entity);
      await _refresh();
      _showMessage('Item deleted.');
    } catch (error) {
      _showMessage(error.toString());
    }
  }

  Future<void> _showItemActions(FileSystemEntity entity) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: const Color(0xFF1B1C24),
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(
                Icons.edit_outlined,
                color: Colors.white,
              ),
              title: const Text(
                'Rename',
                style: TextStyle(color: Colors.white),
              ),
              onTap: () => Navigator.pop(context, 'rename'),
            ),
            ListTile(
              leading: const Icon(
                Icons.info_outline,
                color: Colors.white,
              ),
              title: const Text(
                'Details',
                style: TextStyle(color: Colors.white),
              ),
              onTap: () => Navigator.pop(context, 'details'),
            ),
            ListTile(
              leading: const Icon(
                Icons.delete_outline,
                color: Colors.redAccent,
              ),
              title: const Text(
                'Delete',
                style: TextStyle(color: Colors.redAccent),
              ),
              onTap: () => Navigator.pop(context, 'delete'),
            ),
          ],
        ),
      ),
    );

    if (!mounted) return;

    switch (action) {
      case 'rename':
        await _renameItem(entity);
        break;
      case 'details':
        await _showFileDetails(entity);
        break;
      case 'delete':
        await _deleteItem(entity);
        break;
    }
  }

  Future<void> _showFileDetails(FileSystemEntity entity) async {
    int? size;

    try {
      if (entity is File) size = await entity.length();
    } catch (_) {}

    if (!mounted) return;

    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1B1C24),
        title: Text(
          FileExplorerService.getName(entity.path),
          style: const TextStyle(color: Colors.white),
        ),
        content: Text(
          'Path: ${entity.path}\n'
          'Type: ${entity is Directory ? 'Folder' : 'File'}\n'
          'Size: ${size == null ? 'Not available' : _formatSize(size)}',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  void _showSortOptions() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF1B1C24),
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(18),
              child: Text(
                'Sort files by',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            _sortTile('Name (A–Z)', FileSortOption.nameAscending),
            _sortTile('Name (Z–A)', FileSortOption.nameDescending),
            _sortTile('Largest first', FileSortOption.size),
            _sortTile('Folders first', FileSortOption.foldersFirst),
          ],
        ),
      ),
    );
  }

  Widget _sortTile(String title, FileSortOption option) {
    return ListTile(
      title: Text(
        title,
        style: const TextStyle(color: Colors.white),
      ),
      trailing: sortOption == option
          ? const Icon(
              Icons.check,
              color: Color(0xFF927CFF),
            )
          : null,
      onTap: () {
        setState(() => sortOption = option);
        Navigator.pop(context);
      },
    );
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final visibleFiles = filteredFiles;

    return Scaffold(
      backgroundColor: const Color(0xFF101116),
      appBar: AppBar(
        backgroundColor: const Color(0xFF101116),
        foregroundColor: Colors.white,
        title: const Text(
          'File Explorer',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            tooltip: 'Sort',
            onPressed: _showSortOptions,
            icon: const Icon(Icons.sort_rounded),
          ),
          IconButton(
            tooltip: 'Refresh',
            onPressed: _refresh,
            icon: const Icon(Icons.refresh),
          ),
          PopupMenuButton<String>(
            color: const Color(0xFF1B1C24),
            onSelected: (value) {
              _createItem(folder: value == 'folder');
            },
            itemBuilder: (context) => const [
              PopupMenuItem(
                value: 'folder',
                child: Text(
                  'New Folder',
                  style: TextStyle(color: Colors.white),
                ),
              ),
              PopupMenuItem(
                value: 'file',
                child: Text(
                  'New File',
                  style: TextStyle(color: Colors.white),
                ),
              ),
            ],
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: TextField(
                style: const TextStyle(color: Colors.white),
                onChanged: (value) {
                  setState(() => searchQuery = value);
                },
                decoration: InputDecoration(
                  hintText: 'Search this folder...',
                  hintStyle:
                      const TextStyle(color: Colors.white38),
                  prefixIcon: const Icon(
                    Icons.search,
                    color: Color(0xFF927CFF),
                  ),
                  filled: true,
                  fillColor: const Color(0xFF1B1C24),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            if (currentDirectory != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    currentDirectory!.path,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white54,
                      fontSize: 12,
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 12),
            Expanded(
              child: isLoading
                  ? const Center(
                      child: CircularProgressIndicator(
                        color: Color(0xFF927CFF),
                      ),
                    )
                  : errorMessage != null
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              errorMessage!,
                              style: const TextStyle(
                                color: Colors.redAccent,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        )
                      : visibleFiles.isEmpty
                          ? const Center(
                              child: Text(
                                'No files or folders found',
                                style: TextStyle(
                                  color: Colors.white38,
                                ),
                              ),
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                              ),
                              itemCount: visibleFiles.length,
                              separatorBuilder: (context, index) =>
                                  const SizedBox(height: 8),
                              itemBuilder: (context, index) {
                                final entity = visibleFiles[index];
                                final isDirectory =
                                    entity is Directory;

                                return ListTile(
                                  tileColor:
                                      const Color(0xFF1B1C24),
                                  shape: RoundedRectangleBorder(
                                    borderRadius:
                                        BorderRadius.circular(12),
                                  ),
                                  leading: Icon(
                                    isDirectory
                                        ? Icons.folder_rounded
                                        : Icons.insert_drive_file,
                                    color: const Color(0xFF927CFF),
                                    size: 30,
                                  ),
                                  title: Text(
                                    FileExplorerService.getName(
                                      entity.path,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                    ),
                                  ),
                                  subtitle: Text(
                                    isDirectory
                                        ? 'Folder'
                                        : 'File • ${_formatSize(_getSize(entity))}',
                                    style: const TextStyle(
                                      color: Colors.white54,
                                    ),
                                  ),
                                  onTap: isDirectory
                                      ? () => _openDirectory(
                                            entity as Directory,
                                          )
                                      : () => _showFileDetails(entity),
                                  onLongPress: () =>
                                      _showItemActions(entity),
                                  trailing: IconButton(
                                    icon: const Icon(
                                      Icons.more_vert,
                                      color: Colors.white54,
                                    ),
                                    onPressed: () =>
                                        _showItemActions(entity),
                                  ),
                                );
                              },
                            ),
            ),
          ],
        ),
      ),
    );
  }
}
