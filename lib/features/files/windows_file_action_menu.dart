
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';

import 'windows_file_actions_service.dart';

class WindowsFileActionMenu extends StatefulWidget {
  final FileSystemEntity entity;
  final VoidCallback onChanged;

  const WindowsFileActionMenu({
    super.key,
    required this.entity,
    required this.onChanged,
  });

  @override
  State<WindowsFileActionMenu> createState() =>
      _WindowsFileActionMenuState();
}

class _WindowsFileActionMenuState extends State<WindowsFileActionMenu> {
  bool _busy = false;

  FileSystemEntity get entity => widget.entity;

  String get _name {
    final path = entity.path.replaceAll('\\', '/');
    return path.split('/').last;
  }

  String? _validateName(String name) {
    final value = name.trim();

    if (value.isEmpty || value == '.' || value == '..') {
      return 'Enter a valid name.';
    }

    if (value.contains(RegExp(r'[<>:"/\\|?*]'))) {
      return 'The name contains invalid characters.';
    }

    if (value.endsWith('.') || value.endsWith(' ')) {
      return 'Names cannot end with a dot or space.';
    }

    final baseName = value.split('.').first.toUpperCase();

    const reservedNames = {
      'CON',
      'PRN',
      'AUX',
      'NUL',
      'COM1',
      'COM2',
      'COM3',
      'COM4',
      'COM5',
      'COM6',
      'COM7',
      'COM8',
      'COM9',
      'LPT1',
      'LPT2',
      'LPT3',
      'LPT4',
      'LPT5',
      'LPT6',
      'LPT7',
      'LPT8',
      'LPT9',
    };

    if (reservedNames.contains(baseName)) {
      return 'This name is reserved by Windows.';
    }

    return null;
  }

  Future<void> _open(BuildContext context) async {
    if (entity is Directory) {
      _showMessage(
        context,
        'Open folders by selecting them in the file list.',
      );
      return;
    }

    if (entity is! File) return;

    try {
      final result = await OpenFilex.open(entity.path);

      if (!context.mounted) return;

      if (result.type != ResultType.done) {
        _showMessage(
          context,
          result.message.isEmpty
              ? 'Unable to open this file.'
              : result.message,
        );
      }
    } catch (error) {
      if (!context.mounted) return;
      _showMessage(context, 'Unable to open file: $error');
    }
  }

  Future<void> _showProperties(BuildContext context) async {
    String size = 'Unavailable';
    String modified = 'Unavailable';
    String type = entity is Directory ? 'Folder' : 'File';

    try {
      final stat = await entity.stat();

      modified = stat.modified.toLocal().toString();

      if (entity is File) {
        final bytes = stat.size;

        if (bytes < 1024) {
          size = '$bytes B';
        } else if (bytes < 1024 * 1024) {
          size = '${(bytes / 1024).toStringAsFixed(2)} KB';
        } else if (bytes < 1024 * 1024 * 1024) {
          size = '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
        } else {
          size =
              '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
        }

        final extension = _name.contains('.')
            ? _name.split('.').last.toUpperCase()
            : 'Unknown';

        type = '$extension file';
      }
    } catch (_) {
      // Keep unavailable values if the item cannot be inspected.
    }

    if (!context.mounted) return;

    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: const Color(0xFF1B1C24),
          title: const Text(
            'Properties',
            style: TextStyle(color: Colors.white),
          ),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                _propertyRow('Name', _name),
                _propertyRow('Type', type),
                _propertyRow('Size', size),
                _propertyRow('Location', entity.parent.path),
                _propertyRow('Modified', modified),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
  }

  Widget _propertyRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              color: Color(0xFFAA96FF),
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 4),
          SelectableText(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showRenameDialog(BuildContext context) async {
    final controller = TextEditingController(text: _name);

    try {
      final newName = await showDialog<String>(
        context: context,
        builder: (dialogContext) {
          return AlertDialog(
            title: const Text('Rename'),
            content: TextField(
              controller: controller,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'New name',
                border: OutlineInputBorder(),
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
                child: const Text('Rename'),
              ),
            ],
          );
        },
      );

      if (!mounted || !context.mounted || newName == null) return;

      final trimmedName = newName.trim();

      if (trimmedName.isEmpty) {
        _showMessage(context, 'Enter a valid name.');
        return;
      }

      if (trimmedName == _name) return;

      final validationError = _validateName(trimmedName);

      if (validationError != null) {
        _showMessage(context, validationError);
        return;
      }

      await _performOperation(
        context,
        operation: () => WindowsFileActionsService.rename(
          entity,
          trimmedName,
        ),
        successMessage: 'Renamed successfully.',
      );
    } finally {
      controller.dispose();
    }
  }

  Future<void> _copy(BuildContext context) async {
    await _performOperation(
      context,
      operation: () => WindowsFileActionsService.copy(entity),
      successMessage: 'Copied successfully.',
      cancelledMessage: 'Copy was cancelled or not completed.',
    );
  }

  Future<void> _move(BuildContext context) async {
    await _performOperation(
      context,
      operation: () => WindowsFileActionsService.move(entity),
      successMessage: 'Moved successfully.',
      cancelledMessage: 'Move was cancelled or not completed.',
    );
  }

  Future<void> _delete(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Delete item?'),
          content: Text(
            'Are you sure you want to delete "$_name"? '
            'This action cannot be undone.',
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
        );
      },
    );

    if (!mounted || !context.mounted || confirmed != true) return;

    await _performOperation(
      context,
      operation: () async {
        await WindowsFileActionsService.delete(entity);
        return true;
      },
      successMessage: 'Deleted successfully.',
    );
  }

  Future<void> _performOperation(
    BuildContext context, {
    required Future<bool> Function() operation,
    required String successMessage,
    String? cancelledMessage,
  }) async {
    if (_busy || !mounted) return;

    setState(() {
      _busy = true;
    });

    try {
      final success = await operation();

      if (!mounted || !context.mounted) return;

      if (success) {
        _showMessage(context, successMessage);
        widget.onChanged();
      } else if (cancelledMessage != null) {
        _showMessage(context, cancelledMessage);
      }
    } catch (error) {
      if (!mounted || !context.mounted) return;

      _showMessage(context, 'Operation failed: $error');
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
        });
      }
    }
  }

  void _showMessage(BuildContext context, String message) {
    if (!context.mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message)),
      );
  }

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      tooltip: _busy ? 'Please wait...' : 'File actions',
      enabled: !_busy,
      icon: _busy
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.more_vert),
      onSelected: (action) {
        if (_busy) return;

        switch (action) {
          case 'open':
            _open(context);
            break;
          case 'properties':
            _showProperties(context);
            break;
          case 'rename':
            _showRenameDialog(context);
            break;
          case 'copy':
            _copy(context);
            break;
          case 'move':
            _move(context);
            break;
          case 'delete':
            _delete(context);
            break;
        }
      },
      itemBuilder: (context) => const [
        PopupMenuItem(
          value: 'open',
          child: ListTile(
            leading: Icon(Icons.open_in_new_rounded),
            title: Text('Open'),
            contentPadding: EdgeInsets.zero,
          ),
        ),
        PopupMenuItem(
          value: 'properties',
          child: ListTile(
            leading: Icon(Icons.info_outline_rounded),
            title: Text('Properties'),
            contentPadding: EdgeInsets.zero,
          ),
        ),
        PopupMenuItem(
          value: 'rename',
          child: ListTile(
            leading: Icon(Icons.drive_file_rename_outline),
            title: Text('Rename'),
            contentPadding: EdgeInsets.zero,
          ),
        ),
        PopupMenuItem(
          value: 'copy',
          child: ListTile(
            leading: Icon(Icons.copy_outlined),
            title: Text('Copy'),
            contentPadding: EdgeInsets.zero,
          ),
        ),
        PopupMenuItem(
          value: 'move',
          child: ListTile(
            leading: Icon(Icons.drive_file_move_outline),
            title: Text('Move'),
            contentPadding: EdgeInsets.zero,
          ),
        ),
        PopupMenuItem(
          value: 'delete',
          child: ListTile(
            leading: Icon(Icons.delete_outline, color: Colors.redAccent),
            title: Text('Delete'),
            contentPadding: EdgeInsets.zero,
          ),
        ),
      ],
    );
  }
}
