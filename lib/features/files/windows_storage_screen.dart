
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';

import 'platform_storage_service.dart';
import 'windows_file_action_menu.dart';
import 'windows_file_metadata.dart';
import 'windows_folder_service.dart';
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

class _WindowsStorageScreenState extends State<WindowsStorageScreen> {
  List<StorageLocation> _locations = [];
  List<Directory> _drives = [];
  Directory? _currentDirectory;
  List<FileSystemEntity> _entries = [];
  final List<Directory> _history = [];

  bool _loading = true;
  String? _error;
  String _title = 'This PC';
  String _searchQuery = '';
  FileSortOption _sortOption = FileSortOption.foldersFirst;

  int _navigationRequestId = 0;

  final Map<String, FileStat> _fileStats = {};

  List<FileSystemEntity> get _filteredEntries {
    final entries = _entries.where((entry) {
      final name = _name(entry).toLowerCase();
      return name.contains(_searchQuery.toLowerCase());
    }).toList();

    entries.sort(_compareEntries);
    return entries;
  }

  int get _folderCount =>
      _filteredEntries.whereType<Directory>().length;

  int get _fileCount =>
      _filteredEntries.whereType<File>().length;

  @override
  void initState() {
    super.initState();
    _loadLocations();
  }

  Future<void> _loadLocations() async {
    final requestId = ++_navigationRequestId;

    if (!mounted) return;

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final locations =
          await PlatformStorageService.getQuickAccessLocations();

      if (!mounted || requestId != _navigationRequestId) return;

      final drives = await _getAvailableDrives();

      if (!mounted || requestId != _navigationRequestId) return;

      setState(() {
        _locations = locations;
        _drives = drives;
        _loading = false;
        _title = 'This PC';
        _currentDirectory = null;
        _entries = [];
        _fileStats.clear();
        _searchQuery = '';
      });

      if (widget.initialLocationName != null) {
        final matches = locations.where(
          (item) =>
              item.name.toLowerCase() ==
              widget.initialLocationName!.toLowerCase(),
        );

        if (matches.isNotEmpty) {
          await _openLocation(matches.first);
        }
      }
    } catch (error) {
      if (!mounted || requestId != _navigationRequestId) return;

      setState(() {
        _loading = false;
        _error = 'Unable to load storage locations: $error';
      });
    }
  }

  Future<List<Directory>> _getAvailableDrives() async {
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

  Future<void> _openLocation(StorageLocation location) async {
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

  Future<void> _openDirectory(
    Directory directory, {
    String? title,
  }) async {
    final requestId = ++_navigationRequestId;

    if (!mounted) return;

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final exists = await directory.exists();

      if (!mounted || requestId != _navigationRequestId) return;

      if (!exists) {
        throw FileSystemException(
          'This folder does not exist.',
          directory.path,
        );
      }

      final entries = await directory
          .list(followLinks: false)
          .toList();

      if (!mounted || requestId != _navigationRequestId) return;

      setState(() {
        _currentDirectory = directory;
        _entries = entries;
        _title = title ?? _name(directory);
        _loading = false;
        _searchQuery = '';
        _fileStats.clear();
      });

      await _loadEntryStats(entries, requestId);
    } catch (error) {
      if (!mounted || requestId != _navigationRequestId) return;

      setState(() {
        _loading = false;
        _error = 'Unable to open this folder: $error';
      });
    }
  }

  Future<void> _loadEntryStats(
    List<FileSystemEntity> entries,
    int requestId,
  ) async {
    final results = await Future.wait(
      entries.map((entry) async {
        try {
          return MapEntry(entry.path, await entry.stat());
        } catch (_) {
          return null;
        }
      }),
    );

    if (!mounted || requestId != _navigationRequestId) return;

    setState(() {
      for (final result in results) {
        if (result != null) {
          _fileStats[result.key] = result.value;
        }
      }
    });
  }

  Future<void> _navigateToPath(String path) async {
    final target = Directory(path);
    final previous = _currentDirectory;

    await _openDirectory(target);

    if (!mounted) return;

    if (_currentDirectory?.path == target.path &&
        previous != null &&
        previous.path != target.path) {
      _history.add(previous);
    }
  }

  Future<void> _refreshCurrentDirectory() async {
    if (_currentDirectory == null) {
      await _loadLocations();
      return;
    }

    await _openDirectory(_currentDirectory!);
  }

  int _compareEntries(
    FileSystemEntity a,
    FileSystemEntity b,
  ) {
    final aIsDirectory = a is Directory;
    final bIsDirectory = b is Directory;

    if (_sortOption == FileSortOption.foldersFirst &&
        aIsDirectory != bIsDirectory) {
      return aIsDirectory ? -1 : 1;
    }

    switch (_sortOption) {
      case FileSortOption.nameAscending:
      case FileSortOption.foldersFirst:
        return _name(a).toLowerCase().compareTo(
              _name(b).toLowerCase(),
            );

      case FileSortOption.nameDescending:
        return _name(b).toLowerCase().compareTo(
              _name(a).toLowerCase(),
            );

      case FileSortOption.sizeAscending:
        return _fileSize(a).compareTo(_fileSize(b));

      case FileSortOption.sizeDescending:
        return _fileSize(b).compareTo(_fileSize(a));

      case FileSortOption.newestFirst:
        return _modifiedTime(b).compareTo(_modifiedTime(a));

      case FileSortOption.oldestFirst:
        return _modifiedTime(a).compareTo(_modifiedTime(b));
    }
  }

  int _fileSize(FileSystemEntity entity) {
    return _fileStats[entity.path]?.size ?? 0;
  }

  DateTime _modifiedTime(FileSystemEntity entity) {
    return _fileStats[entity.path]?.modified ??
        DateTime.fromMillisecondsSinceEpoch(0);
  }

  String get _sortLabel {
    switch (_sortOption) {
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
    final selected = await showModalBottomSheet<FileSortOption>(
      context: context,
      backgroundColor: const Color(0xFF1B1C24),
      builder: (context) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: FileSortOption.values.map((option) {
              return ListTile(
                title: Text(_labelForSort(option)),
                trailing: _sortOption == option
                    ? const Icon(
                        Icons.check_rounded,
                        color: Color(0xFFAA96FF),
                      )
                    : null,
                onTap: () => Navigator.pop(context, option),
              );
            }).toList(),
          ),
        );
      },
    );

    if (selected != null && mounted) {
      setState(() => _sortOption = selected);
    }
  }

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

  Future<void> _createFolder() async {
    final nameController = TextEditingController();

    final name = await showDialog<String>(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: const Color(0xFF1B1C24),
          title: const Text('Create new folder'),
          content: TextField(
            controller: nameController,
            autofocus: true,
            decoration: const InputDecoration(
              hintText: 'Folder name',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(
                  context,
                  nameController.text.trim(),
                );
              },
              child: const Text('Create'),
            ),
          ],
        );
      },
    );

    nameController.dispose();

    if (!mounted || name == null || name.trim().isEmpty) return;
    if (_currentDirectory == null) return;

    try {
      await WindowsFolderService.createFolder(
        parent: _currentDirectory!,
        name: name,
      );

      if (!mounted) return;

      await _refreshCurrentDirectory();

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Folder created successfully')),
      );
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not create folder: $error')),
      );
    }
  }

  Future<void> _openEntry(FileSystemEntity entry) async {
    if (entry is Directory) {
      final previous = _currentDirectory;

      await _openDirectory(entry);

      if (!mounted) return;

      if (_currentDirectory?.path == entry.path &&
          previous != null &&
          previous.path != entry.path) {
        _history.add(previous);
      }

      return;
    }

    if (entry is File) {
      try {
        final result = await OpenFilex.open(entry.path);

        if (!mounted) return;

        if (result.type != ResultType.done) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                result.message.isEmpty
                    ? 'Unable to open this file.'
                    : result.message,
              ),
            ),
          );
        }
      } catch (error) {
        if (!mounted) return;

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Unable to open file: $error')),
        );
      }
    }
  }

  Future<void> _goBack() async {
    if (_history.isNotEmpty) {
      final previous = _history.last;

      await _openDirectory(previous);

      if (!mounted) return;

      if (_currentDirectory?.path == previous.path) {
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
      _error = null;
      _loading = false;
    });
  }

  String _name(FileSystemEntity entity) {
    final normalized = entity.path.replaceAll('\\', '/');
    final parts = normalized.split('/').where((p) => p.isNotEmpty);

    return parts.isEmpty ? entity.path : parts.last;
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
    if (entity is Directory) return Icons.folder_rounded;

    final extension = entity.path.split('.').last.toLowerCase();

    if ([
      'jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp'
    ].contains(extension)) {
      return Icons.image_rounded;
    }

    if ([
      'mp4', 'mkv', 'mov', 'avi'
    ].contains(extension)) {
      return Icons.video_file_rounded;
    }

    if ([
      'mp3', 'wav', 'flac', 'aac'
    ].contains(extension)) {
      return Icons.audio_file_rounded;
    }

    if (['pdf'].contains(extension)) {
      return Icons.picture_as_pdf_rounded;
    }

    if ([
      'doc', 'docx', 'txt', 'rtf'
    ].contains(extension)) {
      return Icons.description_rounded;
    }

    if ([
      'zip', 'rar', '7z', 'tar', 'gz'
    ].contains(extension)) {
      return Icons.folder_zip_rounded;
    }

    return Icons.insert_drive_file_rounded;
  }

  Widget _buildLocationCard(StorageLocation location) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => _openLocation(location),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFF1B1C24),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.06),
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: const Color(0xFF927CFF)
                    .withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                _locationIcon(location.name),
                color: const Color(0xFFAA96FF),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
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
                      color: Color(0xFFAAA8B8),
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
          color: const Color(0xFF1B1C24),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.06),
          ),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.storage_rounded,
              color: Color(0xFFAA96FF),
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
            color: Color(0xFFAAA8B8),
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 12),
        if (_locations.isEmpty)
          const Text(
            'No accessible folders found.',
            style: TextStyle(color: Colors.white54),
          )
        else
          ..._locations.map(
            (location) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _buildLocationCard(location),
            ),
          ),
        if (_drives.isNotEmpty) ...[
          const SizedBox(height: 22),
          const Text(
            'Drives',
            style: TextStyle(
              fontSize: 13,
              color: Color(0xFFAAA8B8),
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 12),
          ..._drives.map(
            (drive) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _buildDriveCard(drive),
            ),
          ),
        ],
      ],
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
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: TextField(
            onChanged: (value) {
              setState(() => _searchQuery = value);
            },
            decoration: InputDecoration(
              hintText: 'Search this folder',
              prefixIcon: const Icon(Icons.search_rounded),
              filled: true,
              fillColor: const Color(0xFF1B1C24),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
              contentPadding: const EdgeInsets.symmetric(
                vertical: 12,
              ),
            ),
          ),
        ),
        Expanded(
          child: entries.isEmpty
              ? Center(
                  child: Text(
                    _searchQuery.isEmpty
                        ? 'This folder is empty'
                        : 'No matching files found',
                    style: const TextStyle(color: Colors.white54),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  itemCount: entries.length,
                  itemBuilder: (context, index) {
                    final entry = entries[index];
                    final isDirectory = entry is Directory;

                    return Container(
                      margin: const EdgeInsets.only(bottom: 5),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1B1C24),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: ListTile(
                        onTap: () => _openEntry(entry),
                        leading: Icon(
                          _fileIcon(entry),
                          color: isDirectory
                              ? const Color(0xFFAA96FF)
                              : const Color(0xFFB9B6C8),
                          size: 25,
                        ),
                        title: Text(
                          _name(entry),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        subtitle: WindowsFileMetadata(
                          entity: entry,
                        ),
                        trailing: WindowsFileActionMenu(
                          entity: entry,
                          onChanged: _refreshCurrentDirectory,
                        ),
                      ),
                    );
                  },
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
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.folder_off_rounded,
              color: Color(0xFFAA96FF),
              size: 48,
            ),
            const SizedBox(height: 16),
            Text(
              _error ?? 'Something went wrong.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70),
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: _refreshCurrentDirectory,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF101116),
      appBar: AppBar(
        backgroundColor: const Color(0xFF101116),
        foregroundColor: Colors.white,
        title: Text(_title),
        leading: _currentDirectory != null
            ? IconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: _goBack,
              )
            : null,
        actions: [
          IconButton(
            tooltip: 'Sort',
            onPressed: _currentDirectory == null
                ? null
                : _showSortOptions,
            icon: const Icon(Icons.sort_rounded),
          ),
          if (_currentDirectory != null)
            IconButton(
              tooltip: 'New folder',
              onPressed: _createFolder,
              icon: const Icon(Icons.create_new_folder_outlined),
            ),
          IconButton(
            tooltip: 'Refresh',
            onPressed: _refreshCurrentDirectory,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(
                color: Color(0xFFAA96FF),
              ),
            )
          : _error != null
              ? _buildError()
              : _currentDirectory == null
                  ? _buildQuickAccess()
                  : _buildFileList(),
    );
  }

  @override
  void dispose() {
    _navigationRequestId++;
    super.dispose();
  }
}
