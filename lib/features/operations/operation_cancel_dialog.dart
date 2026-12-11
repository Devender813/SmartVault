import 'package:flutter/material.dart';

import '../../ui/vault_design.dart';
import 'operation_manager.dart';
import 'operation_models.dart';

Future<void> confirmOperationCancel(
  BuildContext context,
  OperationManager manager,
  OperationSnapshot operation,
) async {
  void showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  final isImport = operation.request.backend == OperationBackend.fileImport;

  final confirmed = await showDialog<bool>(
    context: context,
    useRootNavigator: false,
    animationStyle: VaultMotion.style(context, VaultMotion.menu),
    builder: (context) {
      return AlertDialog(
        title: Text(
          isImport ? 'Cancel import?' : 'Cancel operation?',
        ),
        content: Text(
          isImport
              ? 'Files that have already been imported '
                  'will remain in SmartVault. Unfinished '
                  'work will stop where possible.'
              : 'Completed items will not be undone. '
                  'The current filesystem or document '
                  'provider action may need to finish '
                  'before cancellation takes effect.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(
              isImport ? 'Continue import' : 'Continue operation',
            ),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(
              backgroundColor: Vault.danger,
              foregroundColor: Colors.black,
            ),
            child: Text(
              isImport ? 'Cancel import' : 'Cancel operation',
            ),
          ),
        ],
      );
    },
  );

  if (!context.mounted || confirmed != true) {
    return;
  }

  final current = manager.operationById(
    operation.request.id,
  );

  if (current?.canCancel != true) {
    showMessage(
      'This operation can no longer be cancelled.',
    );
    return;
  }

  try {
    if (!manager.cancel(operation.request.id)) {
      showMessage(
        'Unable to cancel this operation.',
      );
    }
  } catch (error) {
    showMessage(error.toString());
  }
}
