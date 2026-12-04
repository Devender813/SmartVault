
import 'package:flutter/material.dart';
import 'package:saf/saf.dart';

import 'android_file_details.dart';
import 'android_file_operations_service.dart';

class AndroidFileActionMenu extends StatelessWidget {
  final SafDocumentFile entry;
  final VoidCallback onChanged;

  const AndroidFileActionMenu({
    super.key,
    required this.entry,
    required this.onChanged,
  });

  Future<void> _rename(BuildContext context) async {
    final controller = TextEditingController(text: entry.name);

    final newName = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF1B1C24),
        title: const Text('Rename'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'Enter new name',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(dialogContext, controller.text.trim());
            },
            child: const Text('Rename'),
          ),
        ],
      ),
    );

    controller.dispose();

    if (!context.mounted ||
        newName == null ||
        newName.isEmpty ||
        newName == entry.name) {
      return;
    }

    try {
      await AndroidFileOperationsService.rename(
        uri: entry.uri,
        newName: newName,
      );

      if (!context.mounted) return;
      onChanged();
    } catch (error) {
      if (context.mounted) {
        _showError(context, error);
      }
    }
  }

  Future<void> _delete(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF1B1C24),
        title: const Text('Delete item?'),
        content: Text(
          'Are you sure you want to delete "${entry.name}"? '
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
      ),
    );

    if (confirmed != true || !context.mounted) return;

    try {
      await AndroidFileOperationsService.delete(uri: entry.uri);

      if (!context.mounted) return;
      onChanged();
    } catch (error) {
      if (context.mounted) {
        _showError(context, error);
      }
    }
  }

  Future<void> _copyOrMove(
    BuildContext context, {
    required bool move,
  }) async {
    try {
      final saf = Saf();

      final destination = await saf.pickDirectory(
        writePermission: true,
        persistablePermission: true,
      );

      if (destination == null || !context.mounted) return;

      if (move) {
        await AndroidFileOperationsService.move(
          sourceUri: entry.uri,
          destinationFolderUri: destination.uri,
        );
      } else {
        await AndroidFileOperationsService.copy(
          sourceUri: entry.uri,
          destinationFolderUri: destination.uri,
        );
      }

      if (!context.mounted) return;

      onChanged();

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(move ? 'Item moved.' : 'Item copied.'),
        ),
      );
    } catch (error) {
      if (context.mounted) {
        _showError(context, error);
      }
    }
  }

  void _showError(BuildContext context, Object error) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Operation failed: $error'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      icon: const Icon(
        Icons.more_vert_rounded,
        color: Colors.white54,
      ),
      color: const Color(0xFF242530),
      onSelected: (value) {
        switch (value) {
          case 'properties':
            AndroidFileDetails.show(context, entry);
            break;
          case 'rename':
            _rename(context);
            break;
          case 'delete':
            _delete(context);
            break;
          case 'copy':
            _copyOrMove(context, move: false);
            break;
          case 'move':
            _copyOrMove(context, move: true);
            break;
        }
      },
      itemBuilder: (context) => [
        const PopupMenuItem(
          value: 'properties',
          child: _MenuItem(
            icon: Icons.info_outline_rounded,
            label: 'Properties',
          ),
        ),
        const PopupMenuItem(
          value: 'rename',
          child: _MenuItem(
            icon: Icons.edit_rounded,
            label: 'Rename',
          ),
        ),
        const PopupMenuItem(
          value: 'copy',
          child: _MenuItem(
            icon: Icons.copy_rounded,
            label: 'Copy to',
          ),
        ),
        PopupMenuItem(
          value: 'move',
          child: _MenuItem(
            icon: Icons.drive_file_move,
            label: 'Move to',
          ),
        ),
        const PopupMenuItem(
          value: 'delete',
          child: _MenuItem(
            icon: Icons.delete_outline_rounded,
            label: 'Delete',
            isDestructive: true,
          ),
        ),
      ],
    );
  }
}

class _MenuItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isDestructive;

  const _MenuItem({
    required this.icon,
    required this.label,
    this.isDestructive = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = isDestructive ? Colors.redAccent : Colors.white70;

    return Row(
      children: [
        Icon(icon, size: 19, color: color),
        const SizedBox(width: 12),
        Text(
          label,
          style: TextStyle(color: color, fontSize: 13),
        ),
      ],
    );
  }
}
