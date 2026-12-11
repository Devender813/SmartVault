import 'package:flutter/material.dart';

import '../../ui/vault_design.dart';

class AndroidBulkSelectionToolbar extends StatelessWidget {
  final int selectedCount;
  final bool allSelected;
  final bool isWorking;
  final VoidCallback onSelectAll;
  final VoidCallback onCopy;
  final VoidCallback onMove;
  final VoidCallback onDelete;
  final VoidCallback onCancel;

  const AndroidBulkSelectionToolbar({
    super.key,
    required this.selectedCount,
    required this.allSelected,
    required this.onSelectAll,
    required this.onCopy,
    required this.onMove,
    required this.onDelete,
    required this.onCancel,
    this.isWorking = false,
  });

  @override
  Widget build(BuildContext context) {
    final hasSelection = selectedCount > 0;
    final actionsEnabled = hasSelection && !isWorking;

    return IgnorePointer(
      ignoring: isWorking,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 10,
        ),
        decoration: const BoxDecoration(
          gradient: Vault.panelGradient,
          border: Border(
            bottom: BorderSide(color: Colors.white12),
          ),
        ),
        child: Column(
          children: [
            Row(
              children: [
                IconButton(
                  tooltip: 'Cancel selection',
                  onPressed: onCancel,
                  icon: const Icon(
                    Icons.close_rounded,
                    color: Colors.white70,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '$selectedCount selected',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: onSelectAll,
                  child: Text(
                    allSelected ? 'Clear all' : 'Select all',
                    style: const TextStyle(
                      color: Vault.highlight,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _ActionButton(
                    icon: Icons.copy_rounded,
                    label: 'Copy',
                    onPressed: onCopy,
                    enabled: actionsEnabled,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _ActionButton(
                    icon: Icons.drive_file_move_rounded,
                    label: 'Move',
                    onPressed: onMove,
                    enabled: actionsEnabled,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _ActionButton(
                    icon: Icons.delete_outline_rounded,
                    label: 'Delete',
                    color: Vault.danger,
                    onPressed: onDelete,
                    enabled: actionsEnabled,
                  ),
                ),
              ],
            ),
            if (isWorking) ...[
              const SizedBox(height: 12),
              const LinearProgressIndicator(
                color: Vault.highlight,
                backgroundColor: Colors.white12,
              ),
              const SizedBox(height: 5),
              const Text(
                'Please wait…',
                style: TextStyle(
                  color: Vault.muted,
                  fontSize: 12,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onPressed;
  final bool enabled;

  const _ActionButton({
    required this.icon,
    required this.label,
    required this.enabled,
    this.color = Vault.highlight,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return FilledButton.tonalIcon(
      onPressed: enabled ? onPressed : null,
      icon: Icon(icon, size: 18),
      label: Text(label),
      style: FilledButton.styleFrom(
        foregroundColor: color,
        backgroundColor: color.withValues(alpha: 0.12),
        disabledForegroundColor: Colors.white30,
        padding: const EdgeInsets.symmetric(vertical: 12),
      ),
    );
  }
}
