
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';

import 'platform_storage_service.dart';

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
  Directory? _currentDirectory;
  List<FileSystemEntity> _entries = [];
  final List<_WindowsFolderHistory> _history = [];

  bool _loading = true;
  String? _error;
  String _title = 'Quick Access';

  @override
  void initState() {
    super.initState();
    _loadLocations();
  }

  Future<void> _loadLocations() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final locations =
          await PlatformStorageService.getQuickAccessLocations();

      if (!mounted) return;

      setState(() {
        _locations = locations;
        _loading = false;
      });

      final requestedName = widget.initialLocationName;

      if (requestedName != null) {
        StorageLocation? requestedLocation;

        for (final location in locations) {
          if (location.name.toLowerCase() ==
              requestedName.toLowerCase()) {
            requestedLocation = location;
            break;
          }
        }

        if (requestedLocation == null) {
          setState(() {
            _error = '$requestedName folder was not found.';
          });
          return;
        }

        await _openLocation(requestedLocation);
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
    _title = location.name;
    await _openDirectory(location.directory);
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

      final entries =
          await directory.list(followLinks: false).toList();

      entries.sort((a, b) {
        final aFolder = a is Directory;
        final bFolder = b is Directory;

        if (aFolder != bFolder) {
          return aFolder ? -1 : 1;
        }

        return _name(a.path).toLowerCase().compareTo(
              _name(b.path).toLowerCase(),
            );
      });

      if (!mounted) return;

      setState(() {
        _currentDirectory = directory;
        _entries = entries;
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
      });
      return;
    }

    if (mounted) {
      Navigator.pop(context);
    }
  }

  String _name(String path) {
    final normalized = path.replaceAll('\\', '/');
    return normalized.split('/').last;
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

  @override
  Widget build(BuildContext context) {
    final browsing = _currentDirectory != null;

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
          IconButton(
            onPressed: browsing
                ? () => _openDirectory(_currentDirectory!)
                : _loadLocations,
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
              : browsing
                  ? _buildFileList()
                  : _buildQuickAccess(),
    );
  }

  Widget _buildQuickAccess() {
    if (_locations.isEmpty) {
      return const Center(
        child: Text(
          'No Windows folders were found.',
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
        ..._locations.map((location) {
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
                  child: Icon(
                    _locationIcon(location.name),
                    color: accent,
                  ),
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
                  style: const TextStyle(
                    color: Colors.white54,
                    fontSize: 12,
                  ),
                ),
                trailing: const Icon(
                  Icons.chevron_right_rounded,
                  color: Colors.white54,
                ),
                onTap: () => _openLocation(location),
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildFileList() {
    if (_entries.isEmpty) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.folder_open_rounded,
              color: Colors.white38,
              size: 48,
            ),
            SizedBox(height: 12),
            Text(
              'This folder is empty',
              style: TextStyle(color: Colors.white70),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _entries.length,
      itemBuilder: (context, index) {
        final entry = _entries[index];
        final isFolder = entry is Directory;

        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Material(
            color: surface,
            borderRadius: BorderRadius.circular(13),
            child: ListTile(
              leading: Icon(
                isFolder
                    ? Icons.folder_rounded
                    : Icons.insert_drive_file_rounded,
                color: isFolder ? accent : Colors.white70,
              ),
              title: Text(
                _name(entry.path),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white),
              ),
              trailing: Icon(
                isFolder
                    ? Icons.chevron_right_rounded
                    : Icons.open_in_new_rounded,
                color: Colors.white54,
              ),
              onTap: () => _openEntry(entry),
            ),
          ),
        );
      },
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
              onPressed: browsing
                  ? () => _openDirectory(_currentDirectory!)
                  : _loadLocations,
              child: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }

  bool get browsing => _currentDirectory != null;
}

class _WindowsFolderHistory {
  final Directory directory;
  final String title;

  const _WindowsFolderHistory({
    required this.directory,
    required this.title,
  });
}
