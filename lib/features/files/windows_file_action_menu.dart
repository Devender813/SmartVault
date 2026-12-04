
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';

import 'windows_file_actions_service.dart';

class WindowsFileActionMenu extends StatelessWidget {
  final FileSystemEntity entity;
  final VoidCallback onChanged;

  const WindowsFileActionMenu({
    super.key,
    required this.entity,
    required this.onChanged,
  });

  String get _name {
    final path = entity.path.replaceAll('\\', '/');
    return path.split('/').last;
  }

  Future<void> _open(BuildContext context) async {
    if (entity is Directory) {
      _showMessage(context, 'Open folders by selecting them in the file list.');
      return;
    }

    if (entity is File) {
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

    controller.dispose();

    if (newName == null || newName.trim().isEmpty) return;

    try {
      await WindowsFileActionsService.rename(entity, newName);
      onChanged();
    } catch (error) {
      _showMessage(context, 'Rename failed: $error');
    }
  }

  Future<void> _copy(BuildContext context) async {
    try {
      final copied = await WindowsFileActionsService.copy(entity);

      if (copied) {
        _showMessage(context, 'Copied successfully.');
        onChanged();
      }
    } catch (error) {
      _showMessage(context, 'Copy failed: $error');
    }
  }

  Future<void> _move(BuildContext context) async {
    try {
      final moved = await WindowsFileActionsService.move(entity);

      if (moved) {
        _showMessage(context, 'Moved successfully.');
        onChanged();
      }
    } catch (error) {
      _showMessage(context, 'Move failed: $error');
    }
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

    if (confirmed != true) return;

    try {
      await WindowsFileActionsService.delete(entity);
      onChanged();
    } catch (error) {
      _showMessage(context, 'Delete failed: $error');
    }
  }

  void _showMessage(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      tooltip: 'File actions',
      icon: const Icon(Icons.more_vert),
      onSelected: (action) {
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
