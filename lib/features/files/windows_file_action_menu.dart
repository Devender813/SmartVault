
import 'dart:io';

import 'package:flutter/material.dart';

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
          case 'rename':
            _showRenameDialog(context);
          case 'copy':
            _copy(context);
          case 'move':
            _move(context);
          case 'delete':
            _delete(context);
        }
      },
      itemBuilder: (context) => const [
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
