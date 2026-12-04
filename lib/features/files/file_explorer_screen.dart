
import 'dart:io';

import 'package:flutter/material.dart';

import 'file_explorer_service.dart';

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

  List<FileSystemEntity> get filteredFiles {
    var result = files.where((file) {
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
      if (entity is File) {
        return entity.lengthSync();
      }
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

  Future<void> _showFileDetails(FileSystemEntity entity) async {
    int? size;

    try {
      if (entity is File) {
        size = await entity.length();
      }
    } catch (_) {
      size = null;
    }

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
      builder: (context) {
        return SafeArea(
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
        );
      },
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
        setState(() {
          sortOption = option;
        });
        Navigator.pop(context);
      },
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
            tooltip: 'Sort files',
            onPressed: _showSortOptions,
            icon: const Icon(Icons.sort_rounded),
          ),
          IconButton(
            tooltip: 'Refresh',
            onPressed: currentDirectory == null
                ? null
                : () => _openDirectory(currentDirectory!),
            icon: const Icon(Icons.refresh),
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
                  setState(() {
                    searchQuery = value;
                  });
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
                                  trailing: IconButton(
                                    icon: const Icon(
                                      Icons.info_outline,
                                      color: Colors.white54,
                                    ),
                                    onPressed: () =>
                                        _showFileDetails(entity),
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
