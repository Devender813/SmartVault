import 'package:flutter/material.dart';

import '../../ui/vault_design.dart';

import '../../ui/file_glyph.dart';
import 'package:flutter/services.dart';
import 'android_shared_storage_service.dart';

class AndroidSelectableFileTile extends StatelessWidget {
  final AndroidStorageEntry entry;
  final bool selected;
  final bool selectionMode;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final ValueChanged<String> onAction;

  const AndroidSelectableFileTile({
    super.key,
    required this.entry,
    required this.selected,
    required this.selectionMode,
    required this.onTap,
    required this.onLongPress,
    required this.onAction,
  });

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

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: VaultMotion.of(context, VaultMotion.selection),
      margin: const EdgeInsets.symmetric(
        horizontal: 14,
        vertical: 4,
      ),
      decoration: BoxDecoration(
        color: selected
            ? Vault.accent.withValues(alpha: 0.16)
            : Colors.white.withValues(alpha: 0.035),
        borderRadius: BorderRadius.circular(14),
        border: selected
            ? Border.all(
                color: Vault.highlight.withValues(alpha: 0.65),
              )
            : null,
      ),
      child: ListTile(
        onTap: onTap,
        onLongPress: () {
          HapticFeedback.selectionClick();
          onLongPress();
        },
        leading: selectionMode
            ? Icon(
                selected
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked_rounded,
                color: selected ? Vault.highlight : Colors.white38,
                size: 25,
              )
            : FileGlyph(entry.name, folder: entry.isDirectory, size: 30),
        title: Text(
          entry.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
        ),
        subtitle: Text(
          entry.isDirectory ? 'Folder' : _formatSize(entry.size),
          style: const TextStyle(
            color: Vault.muted,
            fontSize: 11,
          ),
        ),
        trailing: selectionMode
            ? null
            : PopupMenuButton<String>(
                popUpAnimationStyle:
                    VaultMotion.style(context, VaultMotion.menu),
                color: Vault.surface,
                onSelected: onAction,
                itemBuilder: (context) => [
                  const PopupMenuItem(
                      value: 'preview', child: Text('Preview & properties')),
                  const PopupMenuItem(
                      value: 'compress', child: Text('Create ZIP')),
                  if (!entry.isDirectory &&
                      entry.name.toLowerCase().endsWith('.zip'))
                    const PopupMenuItem(
                        value: 'inspect', child: Text('Browse ZIP')),
                  const PopupMenuItem(
                    value: 'details',
                    child: Row(
                      children: [
                        Icon(Icons.info_outline_rounded, size: 19),
                        SizedBox(width: 10),
                        Text('Details'),
                      ],
                    ),
                  ),
                  const PopupMenuDivider(),
                  const PopupMenuItem(
                    value: 'rename',
                    child: Text('Rename'),
                  ),
                  const PopupMenuItem(
                    value: 'copy',
                    child: Text('Copy'),
                  ),
                  const PopupMenuItem(
                    value: 'move',
                    child: Text('Move'),
                  ),
                  const PopupMenuDivider(),
                  const PopupMenuItem(
                    value: 'delete',
                    child: Text(
                      'Delete',
                      style: TextStyle(color: Vault.danger),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
