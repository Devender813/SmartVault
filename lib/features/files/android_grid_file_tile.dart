import 'package:flutter/material.dart';

import '../../ui/vault_design.dart';

import '../../ui/file_glyph.dart';

import 'package:flutter/services.dart';

import 'android_shared_storage_service.dart';

class AndroidGridFileTile extends StatelessWidget {
  final AndroidStorageEntry entry;
  final bool selected;
  final bool selectionMode;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final ValueChanged<String> onAction;

  const AndroidGridFileTile({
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
    return GestureDetector(
      onTap: onTap,
      onLongPress: () {
        HapticFeedback.selectionClick();
        onLongPress();
      },
      child: AnimatedContainer(
        duration: VaultMotion.of(context, VaultMotion.selection),
        decoration: BoxDecoration(
          color: selected
              ? Vault.accent.withValues(alpha: 0.16)
              : Colors.white.withValues(alpha: 0.035),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected
                ? Vault.highlight.withValues(alpha: 0.65)
                : Colors.white.withValues(alpha: 0.06),
          ),
        ),
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  FileGlyph(entry.name, folder: entry.isDirectory, size: 38),
                  const SizedBox(height: 12),
                  Text(
                    entry.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    entry.isDirectory ? 'Folder' : _formatSize(entry.size),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Vault.muted, fontSize: 10),
                  ),
                ],
              ),
            ),
            if (selectionMode)
              Positioned(
                top: 7,
                right: 7,
                child: Icon(
                  selected
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                  color: selected ? Vault.highlight : Vault.muted,
                  size: 21,
                ),
              )
            else
              Positioned(
                top: 0,
                right: 0,
                child: PopupMenuButton<String>(
                  popUpAnimationStyle: VaultMotion.style(
                    context,
                    VaultMotion.menu,
                  ),
                  padding: EdgeInsets.zero,
                  icon: const Icon(
                    Icons.more_vert_rounded,
                    color: Colors.white70,
                    size: 20,
                  ),
                  color: Vault.surface,
                  onSelected: onAction,
                  itemBuilder: (context) => [
                    const PopupMenuItem(
                      value: 'preview',
                      child: Text('Preview & properties'),
                    ),
                    const PopupMenuItem(
                      value: 'compress',
                      child: Text('Create ZIP'),
                    ),
                    if (!entry.isDirectory &&
                        entry.name.toLowerCase().endsWith('.zip'))
                      const PopupMenuItem(
                        value: 'inspect',
                        child: Text('Browse ZIP'),
                      ),
                    const PopupMenuItem(
                      value: 'details',
                      child: Row(
                        children: [
                          Icon(
                            Icons.info_outline_rounded,
                            color: Colors.white70,
                            size: 19,
                          ),
                          SizedBox(width: 10),
                          Text(
                            'Details',
                            style: TextStyle(color: Colors.white),
                          ),
                        ],
                      ),
                    ),
                    const PopupMenuDivider(),
                    const PopupMenuItem(
                      value: 'rename',
                      child: Text(
                        'Rename',
                        style: TextStyle(color: Colors.white),
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'copy',
                      child: Text(
                        'Copy',
                        style: TextStyle(color: Colors.white),
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'move',
                      child: Text(
                        'Move',
                        style: TextStyle(color: Colors.white),
                      ),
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
          ],
        ),
      ),
    );
  }
}
