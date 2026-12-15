import '../studio/studio.dart' show studioSupports, openStudio;
import 'dart:io';

import 'package:flutter/material.dart';

import '../../ui/vault_design.dart';
import 'package:open_filex/open_filex.dart';

import 'file_explorer_service.dart';
import 'file_operations_service.dart';
import 'file_picker_service.dart';

enum FileSortOption {
  nameAscending,
  nameDescending,
  size,
  foldersFirst,
}

class FileExplorerScreen extends StatefulWidget {
  const FileExplorerScreen({super.key});

  @override
  State<FileExplorerScreen> createState() => _FileExplorerScreenState();
}

class _FileExplorerScreenState extends State<FileExplorerScreen> {
  Directory? currentDirectory;
  final List<Directory> directoryHistory = [];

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
      final root = await FileExplorerService.getRootDirectory();

      final importDirectory = Directory(
        '${root.path}${Platform.pathSeparator}Imported Files',
      );

      if (await importDirectory.exists()) {
        await _openDirectory(
          importDirectory,
          addToHistory: false,
        );
      } else {
        await _openDirectory(
          root,
          addToHistory: false,
        );
      }
    } catch (error) {
      if (!mounted) return;

      setState(() {
        errorMessage = error.toString();
        isLoading = false;
      });
    }
  }

  Future<void> _chooseFolder() async {
    try {
      final path = await FilePickerService.pickDirectory();

      if (path == null || path.isEmpty) return;

      directoryHistory.clear();

      await _openDirectory(
        Directory(path),
        addToHistory: false,
      );
    } catch (error) {
      _showMessage('Unable to choose folder: $error');
    }
  }

  Future<void> _openDirectory(
    Directory directory, {
    bool addToHistory = true,
  }) async {
    if (addToHistory && currentDirectory != null) {
      directoryHistory.add(currentDirectory!);
    }

    setState(() {
      isLoading = true;
      errorMessage = null;
      searchQuery = '';
    });

    try {
      final result = await FileExplorerService.listDirectory(directory);

      if (!mounted) return;

      setState(() {
        currentDirectory = directory;
        files = result;
        isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;

      if (addToHistory && directoryHistory.isNotEmpty) {
        directoryHistory.removeLast();
      }

      setState(() {
        errorMessage = error.toString();
        isLoading = false;
      });
    }
  }

  Future<void> _goBack() async {
    if (directoryHistory.isEmpty) return;

    final previousDirectory = directoryHistory.removeLast();

    await _openDirectory(
      previousDirectory,
      addToHistory: false,
    );
  }

  Future<void> _goUp() async {
    if (currentDirectory == null) return;

    final parent = currentDirectory!.parent;

    if (parent.path == currentDirectory!.path) return;

    await _openDirectory(parent);
  }

  Future<void> _refresh() async {
    if (currentDirectory != null) {
      await _openDirectory(
        currentDirectory!,
        addToHistory: false,
      );
    }
  }

  Future<void> _openFile(File file) async {
    try {
      if (studioSupports(file.path)) {
        await openStudio(context, paths: [file.path]);
        return;
      }
      final result = await OpenFilex.open(file.path);

      if (!mounted) return;

      if (result.type != ResultType.done) {
        _showMessage(
          result.message.isEmpty ? 'Unable to open this file.' : result.message,
        );
      }
    } catch (error) {
      _showMessage('Unable to open file: $error');
    }
  }

  List<FileSystemEntity> get filteredFiles {
    final result = files.where((file) {
      return FileExplorerService.getName(file.path)
          .toLowerCase()
          .contains(searchQuery.toLowerCase());
    }).toList();

    result.sort((a, b) {
      final aName = FileExplorerService.getName(a.path).toLowerCase();
      final bName = FileExplorerService.getName(b.path).toLowerCase();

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
      useRootNavigator: false,
      animationStyle: VaultMotion.style(context, VaultMotion.menu),
      builder: (context) => AlertDialog(
        backgroundColor: Vault.surface,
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
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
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
      useRootNavigator: false,
      animationStyle: VaultMotion.style(context, VaultMotion.menu),
      builder: (context) => AlertDialog(
        backgroundColor: Vault.surface,
        title: const Text(
          'Rename item',
          style: TextStyle(color: Colors.white),
        ),
        content: TextField(
          controller: controller,
          autofocus: true,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(hintText: 'New name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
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
      useRootNavigator: false,
      animationStyle: VaultMotion.style(context, VaultMotion.menu),
      builder: (context) => AlertDialog(
        backgroundColor: Vault.surface,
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
              style: TextStyle(color: Vault.danger),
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

  Future<void> _copyOrMoveItem(
    FileSystemEntity entity, {
    required bool move,
  }) async {
    try {
      final path = await FilePickerService.pickDirectory();

      if (path == null || path.isEmpty) return;

      final destination = Directory(path);

      if (move) {
        await FileOperationsService.moveEntity(
          entity,
          destination,
        );
      } else {
        await FileOperationsService.copyEntity(
          entity,
          destination,
        );
      }

      await _refresh();

      _showMessage(
        move ? 'Item moved successfully.' : 'Item copied successfully.',
      );
    } catch (error) {
      _showMessage('Operation failed: $error');
    }
  }

  Future<void> _showItemActions(FileSystemEntity entity) async {
    final action = await showModalBottomSheet<String>(
      sheetAnimationStyle: VaultMotion.style(context, VaultMotion.sheet),
      context: context,
      backgroundColor: Vault.surface,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(
                Icons.open_in_new,
                color: Colors.white,
              ),
              title: const Text(
                'Open',
                style: TextStyle(color: Colors.white),
              ),
              onTap: () => Navigator.pop(context, 'open'),
            ),
            ListTile(
              leading: const Icon(
                Icons.copy,
                color: Colors.white,
              ),
              title: const Text(
                'Copy to folder',
                style: TextStyle(color: Colors.white),
              ),
              onTap: () => Navigator.pop(context, 'copy'),
            ),
            ListTile(
              leading: const Icon(
                Icons.drive_file_move,
                color: Colors.white,
              ),
              title: const Text(
                'Move to folder',
                style: TextStyle(color: Colors.white),
              ),
              onTap: () => Navigator.pop(context, 'move'),
            ),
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
                color: Vault.danger,
              ),
              title: const Text(
                'Delete',
                style: TextStyle(color: Vault.danger),
              ),
              onTap: () => Navigator.pop(context, 'delete'),
            ),
          ],
        ),
      ),
    );

    if (!mounted) return;

    switch (action) {
      case 'open':
        if (entity is Directory) {
          await _openDirectory(entity);
        } else if (entity is File) {
          await _openFile(entity);
        }
        break;

      case 'copy':
        await _copyOrMoveItem(entity, move: false);
        break;

      case 'move':
        await _copyOrMoveItem(entity, move: true);
        break;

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
      useRootNavigator: false,
      animationStyle: VaultMotion.style(context, VaultMotion.menu),
      builder: (context) => AlertDialog(
        backgroundColor: Vault.surface,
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
      sheetAnimationStyle: VaultMotion.style(context, VaultMotion.sheet),
      context: context,
      backgroundColor: Vault.surface,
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
              color: Vault.accent,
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

    final canGoUp = currentDirectory != null &&
        currentDirectory!.parent.path != currentDirectory!.path;

    return Scaffold(
      backgroundColor: Vault.background,
      appBar: AppBar(
        backgroundColor: Vault.background,
        foregroundColor: Colors.white,
        leading: IconButton(
          tooltip: 'Go back',
          onPressed: directoryHistory.isNotEmpty
              ? _goBack
              : () => Navigator.maybePop(context),
          icon: const Icon(Icons.arrow_back),
        ),
        title: Text(
          currentDirectory == null
              ? 'File Explorer'
              : FileExplorerService.getName(
                  currentDirectory!.path,
                ),
          style: const TextStyle(
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Choose Folder',
            onPressed: _chooseFolder,
            icon: const Icon(Icons.folder_open),
          ),
          IconButton(
            tooltip: 'Go up one folder',
            onPressed: canGoUp ? _goUp : null,
            icon: const Icon(Icons.arrow_upward),
          ),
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
            popUpAnimationStyle: VaultMotion.style(context, VaultMotion.menu),
            color: Vault.surface,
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
                  hintStyle: const TextStyle(
                    color: Colors.white38,
                  ),
                  prefixIcon: const Icon(
                    Icons.search,
                    color: Vault.accent,
                  ),
                  filled: true,
                  fillColor: Vault.surface,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            if (currentDirectory != null)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                ),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    currentDirectory!.path,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Vault.muted,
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
                        color: Vault.accent,
                      ),
                    )
                  : errorMessage != null
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              errorMessage!,
                              style: const TextStyle(
                                color: Vault.danger,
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
                                final isDirectory = entity is Directory;

                                return ListTile(
                                  tileColor: Vault.surface,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  leading: Icon(
                                    isDirectory
                                        ? Icons.folder_rounded
                                        : Icons.insert_drive_file,
                                    color: Vault.accent,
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
                                      color: Vault.muted,
                                    ),
                                  ),
                                  onTap: isDirectory
                                      ? () => _openDirectory(entity)
                                      : entity is File
                                          ? () => _openFile(entity)
                                          : null,
                                  onLongPress: () => _showItemActions(entity),
                                  trailing: IconButton(
                                    icon: const Icon(
                                      Icons.more_vert,
                                      color: Vault.muted,
                                    ),
                                    onPressed: () => _showItemActions(entity),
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
