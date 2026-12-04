
import 'package:flutter/material.dart';

import 'android_file_operations_service.dart';

class AndroidNewFolderDialog {
  AndroidNewFolderDialog._();

  static Future<void> show({
    required BuildContext context,
    required String parentUri,
    required VoidCallback onCreated,
  }) async {
    final controller = TextEditingController();

    try {
      final folderName = await showDialog<String>(
        context: context,
        builder: (dialogContext) {
          return AlertDialog(
            backgroundColor: const Color(0xFF1B1C24),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            title: const Text(
              'Create new folder',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
            content: TextField(
              controller: controller,
              autofocus: true,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                hintText: 'Enter folder name',
                hintStyle: const TextStyle(color: Colors.white38),
                filled: true,
                fillColor: const Color(0xFF101116),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
              onSubmitted: (value) {
                if (value.trim().isNotEmpty) {
                  Navigator.pop(dialogContext, value);
                }
              },
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text(
                  'Cancel',
                  style: TextStyle(color: Colors.white60),
                ),
              ),
              FilledButton(
                onPressed: () {
                  final name = controller.text.trim();

                  if (name.isNotEmpty) {
                    Navigator.pop(dialogContext, name);
                  }
                },
                child: const Text('Create'),
              ),
            ],
          );
        },
      );

      if (folderName == null || folderName.trim().isEmpty) {
        return;
      }

      await AndroidFileOperationsService.createFolder(
        parentUri: parentUri,
        folderName: folderName,
      );

      if (!context.mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Folder created successfully'),
        ),
      );

      onCreated();
    } catch (error) {
      if (!context.mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not create folder: $error'),
        ),
      );
    } finally {
      controller.dispose();
    }
  }
}
