import 'package:flutter/material.dart';

import '../../ui/vault_design.dart';
import 'package:saf/saf.dart';

import 'android_file_operations_service.dart';

class AndroidBulkFileAction {
  AndroidBulkFileAction._();

  static final Saf _saf = Saf();

  static Future<void> show({
    required BuildContext context,
    required Iterable<String> sourceUris,
    required bool move,
    required VoidCallback onCompleted,
  }) async {
    final uris = sourceUris.toList();

    if (uris.isEmpty) return;

    final action = move ? 'Move' : 'Copy';

    final confirmed = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      animationStyle: VaultMotion.style(context, VaultMotion.menu),
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: Vault.surface,
          title: Text(
            '$action ${uris.length} items?',
            style: const TextStyle(color: Colors.white),
          ),
          content: Text(
            'Choose a destination folder for the selected items.',
            style: const TextStyle(color: Colors.white70),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, false);
              },
              child: const Text(
                'Cancel',
                style: TextStyle(color: Vault.muted),
              ),
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(dialogContext, true);
              },
              child: Text(action),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !context.mounted) return;

    try {
      final destination = await _saf.pickDirectory(
        writePermission: true,
        persistablePermission: true,
      );

      if (destination == null || !context.mounted) return;

      final result = move
          ? await AndroidFileOperationsService.moveMultiple(
              sourceUris: uris,
              destinationFolderUri: destination.uri,
            )
          : await AndroidFileOperationsService.copyMultiple(
              sourceUris: uris,
              destinationFolderUri: destination.uri,
            );

      if (!context.mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '$result items ${move ? 'moved' : 'copied'} successfully.',
          ),
        ),
      );

      onCompleted();
    } catch (error) {
      if (!context.mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('$action failed: $error'),
        ),
      );
    }
  }
}
