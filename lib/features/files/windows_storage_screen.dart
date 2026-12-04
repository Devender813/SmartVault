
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
  String _searchQuery = '';

  bool get _browsing => _currentDirectory != null;

  List<FileSystemEntity> get _filteredEntries {
    if (_searchQuery.trim().isEmpty) return _entries;

    return _entries.where((entry) {
      return _name(entry.path).toLowerCase().contains(
            _searchQuery.toLowerCase(),
          );
    }).toList();
  }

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
          SnackBar(content: Text('Could not open file: $error')),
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

    if (mounted) {
      Navigator.pop(context);
    }
  }

  String _name(String path) {
    final normalized = path.replaceAll('\\', '/');
    return normalized.split('/').last;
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

  String _entrySize(FileSystemEntity entry) {
    try {
      if (entry is File) {
        return _formatSize(entry.lengthSync());
      }
    } catch (_) {
      // File may no longer be available.
    }

    return 'Folder';
  }

  IconData _fileIcon(String name) {
    final extension = name.split('.').last.toLowerCase();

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
      case 'flac':
        return Icons.music_note_rounded;
      case 'doc':
      case 'docx':
      case 'txt':
        return Icons.description_rounded;
      case 'zip':
      case 'rar':
      case '7z':
        return Icons.archive_rounded;
      default:
        return Icons.insert_drive_file_rounded;
    }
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
    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        backgroundColor: background,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              _browsing ? 'Windows storage' : 'Your folders',
              style: const TextStyle(
                color: Colors.white54,
                fontSize: 11,
              ),
            ),
          ],
        ),
        leading: IconButton(
          onPressed: _goBack,
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        actions: [
          IconButton(
            onPressed: _browsing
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
              : _browsing
                  ? _buildBrowsingView()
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

  Widget _buildBrowsingView() {
    final entries = _filteredEntries;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          margin: const EdgeInsets.fromLTRB(18, 12, 18, 8),
          padding: const EdgeInsets.all(19),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [
                Color(0xFF29233F),
                Color(0xFF1B1C24),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(19),
            border: Border.all(
              color: accent.withValues(alpha: 0.16),
            ),
          ),
          child: Row(
            children: [
              Container(
                height: 48,
                width: 48,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.17),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.folder_open_rounded,
                  color: Color(0xFFAA96FF),
                  size: 26,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Browsing folder',
                      style: TextStyle(
                        color: Colors.white54,
                        fontSize: 11,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.folder_rounded,
                color: Color(0xFFAA96FF),
                size: 21,
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 0),
          child: TextField(
            onChanged: (value) {
              setState(() {
                _searchQuery = value;
              });
            },
            style: const TextStyle(
              color: Colors.white,
              fontSize: 14,
            ),
            decoration: InputDecoration(
              hintText: 'Search in this folder...',
              hintStyle: const TextStyle(
                color: Colors.white38,
                fontSize: 13,
              ),
              prefixIcon: const Icon(
                Icons.search_rounded,
                color: Colors.white54,
              ),
              filled: true,
              fillColor: surface,
              contentPadding: const EdgeInsets.symmetric(
                vertical: 14,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(15),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
          child: Row(
            children: [
              const Text(
                'CONTENTS',
                style: TextStyle(
                  color: Colors.white54,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.5,
                ),
              ),
              const Spacer(),
              Text(
                '${entries.length} items',
                style: const TextStyle(
                  color: Colors.white38,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: entries.isEmpty
              ? _buildEmpty()
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(
                    16, 0, 16, 24,
                  ),
                  itemCount: entries.length,
                  itemBuilder: (context, index) {
                    final entry = entries[index];
                    final isFolder = entry is Directory;
                    final name = _name(entry.path);

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 9),
                      child: Material(
                        color: surface,
                        borderRadius: BorderRadius.circular(15),
                        child: ListTile(
                          contentPadding:
                              const EdgeInsets.symmetric(
                            horizontal: 15,
                            vertical: 5,
                          ),
                          leading: Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: accent.withValues(alpha: 0.13),
                              borderRadius: BorderRadius.circular(13),
                            ),
                            child: Icon(
                              isFolder
                                  ? Icons.folder_rounded
                                  : _fileIcon(name),
                              color: isFolder
                                  ? const Color(0xFFAA96FF)
                                  : Colors.white70,
                              size: 23,
                            ),
                          ),
                          title: Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                          subtitle: Text(
                            _entrySize(entry),
                            style: const TextStyle(
                              color: Colors.white54,
                              fontSize: 11,
                            ),
                          ),
                          trailing: Icon(
                            isFolder
                                ? Icons.chevron_right_rounded
                                : Icons.open_in_new_rounded,
                            color: Colors.white38,
                            size: 20,
                          ),
                          onTap: () => _openEntry(entry),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildEmpty() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(25),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              _searchQuery.isEmpty
                  ? Icons.folder_open_rounded
                  : Icons.search_off_rounded,
              color: Colors.white30,
              size: 55,
            ),
            const SizedBox(height: 15),
            Text(
              _searchQuery.isEmpty
                  ? 'This folder is empty'
                  : 'No matching files found',
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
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
                  ? () => _openDirectory(_currentDirectory!)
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
