
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';

import 'platform_storage_service.dart';
import 'windows_file_action_menu.dart';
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
  static const Color background = Color(0xFF101116);
  static const Color surface = Color(0xFF1B1C24);
  static const Color accent = Color(0xFF927CFF);

  List<StorageLocation> _locations = [];
  List<Directory> _drives = [];
  Directory? _currentDirectory;
  List<FileSystemEntity> _entries = [];

  final List<_WindowsFolderHistory> _history = [];

  bool _loading = true;
  String? _error;
  String _title = 'Quick Access';
  String _searchQuery = '';

  FileSortOption _sortOption = FileSortOption.foldersFirst;

  bool get _browsing => _currentDirectory != null;

  List<FileSystemEntity> get _filteredEntries {
    final query = _searchQuery.trim().toLowerCase();

    final entries = _entries.where((entry) {
      return query.isEmpty ||
          _name(entry.path).toLowerCase().contains(query);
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
    _loadLocations(openInitialLocation: true);
  }

  Future<List<Directory>> _getAvailableDrives() async {
    final drives = <Directory>[];

    for (var letter = 65; letter <= 90; letter++) {
      final drive = Directory('${String.fromCharCode(letter)}:\\');

      try {
        if (await drive.exists()) drives.add(drive);
      } catch (_) {
        // Skip inaccessible drives.
      }
    }

    return drives;
  }

  Future<void> _loadLocations({
    bool openInitialLocation = false,
  }) async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final locations =
          await PlatformStorageService.getQuickAccessLocations();
      final drives = await _getAvailableDrives();

      if (!mounted) return;

      setState(() {
        _locations = locations;
        _drives = drives;
        _loading = false;
      });

      if (openInitialLocation &&
          widget.initialLocationName != null) {
        for (final location in locations) {
          if (location.name.toLowerCase() ==
              widget.initialLocationName!.toLowerCase()) {
            await _openLocation(location);
            break;
          }
        }
      }
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _openLocation(StorageLocation location) async {
    _history.clear();
    _searchQuery = '';
    _title = location.name;
    await _openDirectory(location.directory);
  }

  Future<void> _openDrive(Directory drive) async {
    _history.clear();
    _searchQuery = '';
    _title = drive.path;
    await _openDirectory(drive);
  }

  Future<void> _openDirectory(Directory directory) async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      if (!await directory.exists()) {
        throw Exception('This folder does not exist.');
      }

      final entries = await directory.list(followLinks: false).toList();

      if (!mounted) return;

      setState(() {
        _currentDirectory = directory;
        _entries = entries;
        _searchQuery = '';
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _navigateToPath(String path) async {
    final target = Directory(path);

    if (_currentDirectory != null &&
        _currentDirectory!.absolute.path.toLowerCase() ==
            target.absolute.path.toLowerCase()) {
      return;
    }

    if (_currentDirectory != null) {
      _history.add(
        _WindowsFolderHistory(
          directory: _currentDirectory!,
          title: _title,
        ),
      );
    }

    final name = _name(path);
    _title = name.isEmpty ? path : name;

    await _openDirectory(target);
  }

  int _compareEntries(FileSystemEntity a, FileSystemEntity b) {
    final aDirectory = a is Directory;
    final bDirectory = b is Directory;

    if (_sortOption == FileSortOption.foldersFirst &&
        aDirectory != bDirectory) {
      return aDirectory ? -1 : 1;
    }

    switch (_sortOption) {
      case FileSortOption.nameAscending:
        return _name(a.path)
            .toLowerCase()
            .compareTo(_name(b.path).toLowerCase());

      case FileSortOption.nameDescending:
        return _name(b.path)
            .toLowerCase()
            .compareTo(_name(a.path).toLowerCase());

      case FileSortOption.sizeAscending:
      case FileSortOption.sizeDescending:
        final aSize = _fileSize(a);
        final bSize = _fileSize(b);

        return _sortOption == FileSortOption.sizeAscending
            ? aSize.compareTo(bSize)
            : bSize.compareTo(aSize);

      case FileSortOption.newestFirst:
      case FileSortOption.oldestFirst:
        final aDate = _modifiedTime(a);
        final bDate = _modifiedTime(b);

        return _sortOption == FileSortOption.newestFirst
            ? bDate.compareTo(aDate)
            : aDate.compareTo(bDate);

      case FileSortOption.foldersFirst:
        return _name(a.path)
            .toLowerCase()
            .compareTo(_name(b.path).toLowerCase());
    }
  }

  int _fileSize(FileSystemEntity entity) {
    try {
      return entity is File ? entity.lengthSync() : 0;
    } catch (_) {
      return 0;
    }
  }

  DateTime _modifiedTime(FileSystemEntity entity) {
    try {
      return entity.statSync().modified;
    } catch (_) {
      return DateTime.fromMillisecondsSinceEpoch(0);
    }
  }

  Future<void> _showSortOptions() async {
    final selected = await showModalBottomSheet<FileSortOption>(
      context: context,
      backgroundColor: surface,
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Sort files',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 19,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 14),
                ...FileSortOption.values.map((option) {
                  return RadioListTile<FileSortOption>(
                    value: option,
                    groupValue: _sortOption,
                    activeColor: accent,
                    title: Text(
                      _sortLabel(option),
                      style: const TextStyle(color: Colors.white),
                    ),
                    onChanged: (value) {
                      Navigator.pop(context, value);
                    },
                  );
                }),
              ],
            ),
          ),
        );
      },
    );

    if (selected != null && mounted) {
      setState(() => _sortOption = selected);
    }
  }

  String _sortLabel(FileSortOption option) {
    switch (option) {
      case FileSortOption.nameAscending:
        return 'Name (A–Z)';
      case FileSortOption.nameDescending:
        return 'Name (Z–A)';
      case FileSortOption.sizeAscending:
        return 'Size (smallest first)';
      case FileSortOption.sizeDescending:
        return 'Size (largest first)';
      case FileSortOption.newestFirst:
        return 'Date modified (newest first)';
      case FileSortOption.oldestFirst:
        return 'Date modified (oldest first)';
      case FileSortOption.foldersFirst:
        return 'Folders first';
    }
  }

  Future<void> _refreshCurrentDirectory() async {
    final directory = _currentDirectory;

    if (directory != null) {
      await _openDirectory(directory);
    } else {
      await _loadLocations();
    }
  }

  Future<void> _createFolder() async {
    final parent = _currentDirectory;
    if (parent == null) return;

    final controller = TextEditingController();

    final folderName = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: surface,
          title: const Text(
            'Create new folder',
            style: TextStyle(color: Colors.white),
          ),
          content: TextField(
            controller: controller,
            autofocus: true,
            style: const TextStyle(color: Colors.white),
            decoration: InputDecoration(
              hintText: 'Enter folder name',
              hintStyle: const TextStyle(color: Colors.white38),
              filled: true,
              fillColor: background,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onSubmitted: (value) {
              Navigator.pop(dialogContext, value);
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(dialogContext, controller.text);
              },
              child: const Text('Create'),
            ),
          ],
        );
      },
    );

    controller.dispose();

    if (folderName == null || folderName.trim().isEmpty) return;

    try {
      await WindowsFolderService.createFolder(
        parent: parent,
        name: folderName,
      );

      await _openDirectory(parent);

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Folder created successfully.')),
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
      if (_currentDirectory != null) {
        _history.add(
          _WindowsFolderHistory(
            directory: _currentDirectory!,
            title: _title,
          ),
        );
      }

      _title = _name(entry.path);
      await _openDirectory(entry);
      return;
    }

    if (entry is File) {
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
    }
  }

  Future<void> _goBack() async {
    if (_history.isNotEmpty) {
      final previous = _history.removeLast();
      _title = previous.title;
      await _openDirectory(previous.directory);
      return;
    }

    if (_currentDirectory != null) {
      setState(() {
        _currentDirectory = null;
        _entries = [];
        _title = 'Quick Access';
        _searchQuery = '';
      });
      return;
    }

    if (mounted) Navigator.pop(context);
  }

  String _name(String path) {
    final normalized = path.replaceAll('\\', '/');
    return normalized.split('/').last;
  }

  String _formatSize(FileSystemEntity entry) {
    if (entry is! File) return '';

    final bytes = _fileSize(entry);

    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }

    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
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
        return Icons.movie_rounded;
      case 'music':
        return Icons.music_note_rounded;
      default:
        return Icons.folder_rounded;
    }
  }

  IconData _fileIcon(FileSystemEntity entry) {
    if (entry is Directory) return Icons.folder_rounded;

    final name = _name(entry.path).toLowerCase();

    if (name.endsWith('.pdf')) return Icons.picture_as_pdf_rounded;

    if (name.endsWith('.doc') ||
        name.endsWith('.docx') ||
        name.endsWith('.txt')) {
      return Icons.description_rounded;
    }

    if (name.endsWith('.jpg') ||
        name.endsWith('.jpeg') ||
        name.endsWith('.png') ||
        name.endsWith('.webp')) {
      return Icons.image_rounded;
    }

    if (name.endsWith('.mp4') ||
        name.endsWith('.mkv') ||
        name.endsWith('.mov')) {
      return Icons.movie_rounded;
    }

    if (name.endsWith('.zip') ||
        name.endsWith('.rar') ||
        name.endsWith('.7z')) {
      return Icons.archive_rounded;
    }

    return Icons.insert_drive_file_rounded;
  }

  Widget _buildLocationCard(StorageLocation location) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 11),
      child: Material(
        color: surface,
        borderRadius: BorderRadius.circular(16),
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 17,
            vertical: 7,
          ),
          leading: Container(
            width: 45,
            height: 45,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(_locationIcon(location.name), color: accent),
          ),
          title: Text(
            location.name,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w600,
            ),
          ),
          subtitle: Text(
            location.description,
            style: const TextStyle(color: Colors.white54, fontSize: 12),
          ),
          trailing: const Icon(
            Icons.chevron_right_rounded,
            color: Colors.white54,
          ),
          onTap: () => _openLocation(location),
        ),
      ),
    );
  }

  Widget _buildDriveCard(Directory drive) {
    final driveName = drive.path.replaceAll('\\', '');

    return Padding(
      padding: const EdgeInsets.only(bottom: 11),
      child: Material(
        color: surface,
        borderRadius: BorderRadius.circular(16),
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 17,
            vertical: 7,
          ),
          leading: Container(
            width: 45,
            height: 45,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(13),
            ),
            child: const Icon(Icons.storage_rounded, color: accent),
          ),
          title: Text(
            'Local Disk ($driveName)',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w600,
            ),
          ),
          subtitle: Text(
            drive.path,
            style: const TextStyle(color: Colors.white54, fontSize: 12),
          ),
          trailing: const Icon(
            Icons.chevron_right_rounded,
            color: Colors.white54,
          ),
          onTap: () => _openDrive(drive),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        backgroundColor: background,
        foregroundColor: Colors.white,
        title: Text(_title),
        leading: IconButton(
          onPressed: _goBack,
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        actions: [
          if (_browsing) ...[
            IconButton(
              onPressed: _showSortOptions,
              tooltip: 'Sort files',
              icon: const Icon(Icons.sort_rounded),
            ),
            IconButton(
              onPressed: _createFolder,
              tooltip: 'New folder',
              icon: const Icon(Icons.create_new_folder_outlined),
            ),
          ],
          IconButton(
            onPressed: _refreshCurrentDirectory,
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh',
          ),
        ],
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(color: accent),
            )
          : _error != null
              ? _buildError()
              : _browsing
                  ? _buildFileList()
                  : _buildQuickAccess(),
    );
  }

  Widget _buildQuickAccess() {
    if (_locations.isEmpty && _drives.isEmpty) {
      return const Center(
        child: Text(
          'No folders or drives were found.',
          style: TextStyle(color: Colors.white70),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.all(22),
      children: [
        const Text(
          'YOUR FOLDERS',
          style: TextStyle(
            color: Color(0xFFAA96FF),
            fontSize: 11,
            fontWeight: FontWeight.bold,
            letterSpacing: 1.8,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Quick Access',
          style: TextStyle(
            color: Colors.white,
            fontSize: 25,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 5),
        const Text(
          'Jump straight into your Windows folders.',
          style: TextStyle(color: Colors.white54),
        ),
        const SizedBox(height: 22),
        ..._locations.map(_buildLocationCard),
        if (_drives.isNotEmpty) ...[
          const SizedBox(height: 15),
          const Text(
            'YOUR DRIVES',
            style: TextStyle(
              color: Color(0xFFAA96FF),
              fontSize: 11,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.8,
            ),
          ),
          const SizedBox(height: 14),
          ..._drives.map(_buildDriveCard),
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
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: TextField(
            onChanged: (value) {
              setState(() => _searchQuery = value);
            },
            style: const TextStyle(color: Colors.white),
            decoration: InputDecoration(
              hintText: 'Search this folder...',
              hintStyle: const TextStyle(color: Colors.white38),
              prefixIcon: const Icon(
                Icons.search_rounded,
                color: Colors.white54,
              ),
              filled: true,
              fillColor: surface,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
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
                    style: const TextStyle(color: Colors.white70),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: entries.length,
                  itemBuilder: (context, index) {
                    final entry = entries[index];
                    final isFolder = entry is Directory;
                    final size = _formatSize(entry);

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Material(
                        color: surface,
                        borderRadius: BorderRadius.circular(13),
                        child: ListTile(
                          leading: Icon(
                            _fileIcon(entry),
                            color: isFolder ? accent : Colors.white70,
                          ),
                          title: Text(
                            _name(entry.path),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white),
                          ),
                          subtitle: size.isEmpty
                              ? null
                              : Text(
                                  size,
                                  style: const TextStyle(
                                    color: Colors.white38,
                                    fontSize: 11,
                                  ),
                                ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                isFolder
                                    ? Icons.chevron_right_rounded
                                    : Icons.open_in_new_rounded,
                                color: Colors.white54,
                              ),
                              WindowsFileActionMenu(
                                entity: entry,
                                onChanged: _refreshCurrentDirectory,
                              ),
                            ],
                          ),
                          onTap: () => _openEntry(entry),
                        ),
                      ),
                    );
                  },
                ),
        ),
        WindowsStorageStatusBar(
          totalItems: entries.length,
          folderCount: entries.whereType<Directory>().length,
          fileCount: entries.whereType<File>().length,
          sortLabel: _sortLabel(_sortOption),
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
              Icons.error_outline_rounded,
              color: Colors.redAccent,
              size: 42,
            ),
            const SizedBox(height: 12),
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _browsing
                  ? _refreshCurrentDirectory
                  : _loadLocations,
              child: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}

class _WindowsFolderHistory {
  final Directory directory;
  final String title;

  const _WindowsFolderHistory({
    required this.directory,
    required this.title,
  });
}
