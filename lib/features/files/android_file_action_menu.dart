
import 'package:flutter/material.dart';
import 'package:saf/saf.dart';

import '../../main.dart';

import '../operations/operation_center_screen.dart';
import '../operations/operation_models.dart';
import '../operations/operation_path_utils.dart';

import 'android_file_details.dart';
import 'android_storage_service.dart';

class AndroidFileActionMenu extends StatefulWidget {
  final SafDocumentFile entry;
  final VoidCallback onChanged;

  const AndroidFileActionMenu({
    super.key,
    required this.entry,
    required this.onChanged,
  });

  @override
  State<AndroidFileActionMenu> createState() =>
      _AndroidFileActionMenuState();
}

class _AndroidFileActionMenuState
    extends State<AndroidFileActionMenu> {
  static const _surface = Color(0xFF1B1C24);
  static const _primary = Color(0xFF927CFF);
  static const _accent = Color(0xFFAA96FF);
  static const _muted = Color(0xFFAAA8B8);
  static const _danger = Color(0xFFFF7474);

  final Saf _saf = Saf();

  bool _busy = false;

  SafDocumentFile get entry => widget.entry;

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          backgroundColor:
              const Color(0xFF292A35),
          content: Text(message),
        ),
      );
  }

  bool _managerAvailable() {
    if (!mounted) return false;

    final manager =
        OperationManagerScope.read(context);

    if (!manager.isInitialized) {
      _showMessage(
        'Operation Manager is not ready.',
      );

      return false;
    }

    if (manager.isPersistenceBlocked) {
      _showMessage(
        'Operation history requires attention. '
        'New operations are unavailable.',
      );

      return false;
    }

    return true;
  }

  Future<void> _runPreparation(
    Future<void> Function() action,
  ) async {
    if (!mounted || _busy) return;

    setState(() {
      _busy = true;
    });

    try {
      await action();
    } catch (error) {
      if (mounted) {
        _showMessage(
          'Unable to prepare operation: $error',
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
        });
      }
    }
  }

  OperationItem _toOperationItem(
    SafDocumentFile selectedEntry,
  ) {
    final uri = Uri.tryParse(
      selectedEntry.uri,
    );

    if (uri == null ||
        uri.scheme != 'content' ||
        uri.authority.isEmpty) {
      throw ArgumentError(
        'Invalid Android document URI.',
      );
    }

    return OperationItem(
      source: selectedEntry.uri,
      name: selectedEntry.name,
      isDirectory: selectedEntry.isDir,
      sizeBytes: selectedEntry.isDir ||
              selectedEntry.length < 0
          ? null
          : selectedEntry.length,
    );
  }

  bool _enqueueOperation({
    required OperationType type,
    required OperationItem item,
    String? destination,
    String? newName,
  }) {
    if (!mounted || !_managerAvailable()) {
      return false;
    }

    final manager =
        OperationManagerScope.read(context);

    final navigator = Navigator.of(context);
    final messenger =
        ScaffoldMessenger.of(context);

    try {
      final request = OperationRequest(
        id: manager.generateId(),
        type: type,
        backend: OperationBackend.androidSaf,
        items: [item],
        destination: destination,
        newName: newName,
        conflictPolicy:
            OperationConflictPolicy.ask,
      );

      manager.enqueue(request);

      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            backgroundColor:
                const Color(0xFF292A35),
            content: Text(
              '${request.title} added '
              'to Operation Center.',
            ),
            action: SnackBarAction(
              label: 'View',
              textColor: _accent,
              onPressed: () {
                if (!navigator.mounted) return;

                navigator.push<void>(
                  MaterialPageRoute(
                    builder: (_) =>
                        const OperationCenterScreen(),
                  ),
                );
              },
            ),
          ),
        );

      return true;
    } catch (error) {
      _showMessage(
        'Could not queue operation: $error',
      );

      return false;
    }
  }

  String? _validateName(String? value) {
    final name = value?.trim() ?? '';

    try {
      OperationPathUtils.validateName(name);

      return null;
    } catch (_) {
      return 'Enter a valid file or folder name.';
    }
  }

  Future<void> _rename() async {
    if (_busy || !_managerAvailable()) {
      return;
    }

    final selectedEntry = entry;

    await _runPreparation(() async {
      final formKey = GlobalKey<FormState>();

      String enteredName = selectedEntry.name;

      final newName = await showDialog<String>(
        context: context,
        builder: (dialogContext) {
          void submit() {
            if (formKey.currentState?.validate() !=
                true) {
              return;
            }

            Navigator.pop(
              dialogContext,
              enteredName.trim(),
            );
          }

          return AlertDialog(
            backgroundColor: _surface,
            shape: RoundedRectangleBorder(
              borderRadius:
                  BorderRadius.circular(20),
            ),
            title: const Row(
              children: [
                Icon(
                  Icons.edit_rounded,
                  color: _accent,
                ),
                SizedBox(width: 10),
                Text('Rename item'),
              ],
            ),
            content: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment:
                    CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Enter a new name for this item.',
                    style: TextStyle(
                      color: _muted,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    initialValue: selectedEntry.name,
                    autofocus: true,
                    validator: _validateName,
                    onChanged: (value) {
                      enteredName = value;
                    },
                    onFieldSubmitted: (_) =>
                        submit(),
                    decoration: InputDecoration(
                      labelText: 'New name',
                      filled: true,
                      fillColor:
                          const Color(0xFF24252E),
                      border: OutlineInputBorder(
                        borderRadius:
                            BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () =>
                    Navigator.pop(dialogContext),
                child: const Text('Cancel'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: _primary,
                  foregroundColor: Colors.white,
                ),
                onPressed: submit,
                child: const Text('Rename'),
              ),
            ],
          );
        },
      );

      if (!mounted ||
          newName == null ||
          newName.isEmpty ||
          newName == selectedEntry.name) {
        return;
      }

      _enqueueOperation(
        type: OperationType.rename,
        item: _toOperationItem(selectedEntry),
        newName: newName,
      );
    });
  }

  Future<void> _delete() async {
    if (_busy || !_managerAvailable()) {
      return;
    }

    final selectedEntry = entry;

    await _runPreparation(() async {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) {
          return AlertDialog(
            backgroundColor: _surface,
            shape: RoundedRectangleBorder(
              borderRadius:
                  BorderRadius.circular(20),
            ),
            title: const Row(
              children: [
                Icon(
                  Icons.delete_outline_rounded,
                  color: _danger,
                ),
                SizedBox(width: 10),
                Expanded(
                  child: Text('Delete item?'),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment:
                    CrossAxisAlignment.start,
                children: [
                  const Text(
                    'The following item will be '
                    'permanently deleted:',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    width: double.infinity,
                    padding:
                        const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color:
                          const Color(0xFF29232B),
                      borderRadius:
                          BorderRadius.circular(12),
                      border: Border.all(
                        color: _danger.withValues(
                          alpha: 0.15,
                        ),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          selectedEntry.isDir
                              ? Icons.folder_rounded
                              : Icons.insert_drive_file_rounded,
                          color: _danger,
                          size: 24,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            selectedEntry.name,
                            maxLines: 3,
                            overflow:
                                TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight:
                                  FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (selectedEntry.isDir) ...[
                    const SizedBox(height: 14),
                    const Text(
                      'All files and subfolders '
                      'inside this folder will '
                      'also be deleted.',
                      style: TextStyle(
                        color: _muted,
                        fontSize: 12,
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  const Text(
                    'This action cannot be undone.',
                    style: TextStyle(
                      color: _danger,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(
                  dialogContext,
                  false,
                ),
                child: const Text('Cancel'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: _danger,
                  foregroundColor: Colors.black,
                ),
                onPressed: () => Navigator.pop(
                  dialogContext,
                  true,
                ),
                child: const Text('Delete'),
              ),
            ],
          );
        },
      );

      if (!mounted || confirmed != true) {
        return;
      }

      _enqueueOperation(
        type: OperationType.delete,
        item: _toOperationItem(selectedEntry),
      );
    });
  }

  Future<void> _copyOrMove({
    required bool move,
  }) async {
    if (_busy || !_managerAvailable()) {
      return;
    }

    final selectedEntry = entry;

    await _runPreparation(() async {
      final item =
          _toOperationItem(selectedEntry);

      final destination =
          await _saf.pickDirectory(
        writePermission: true,
        persistablePermission: true,
      );

      if (!mounted || destination == null) {
        return;
      }

      final destinationUri = destination.uri;

      final parsedUri =
          Uri.tryParse(destinationUri);

      if (parsedUri == null ||
          parsedUri.scheme != 'content' ||
          parsedUri.authority.isEmpty) {
        _showMessage(
          'Invalid destination folder.',
        );

        return;
      }

      if (destinationUri == item.source) {
        _showMessage(
          'An item cannot be transferred '
          'into itself.',
        );

        return;
      }

      await AndroidStorageService
          .ensureAccessibleFolder(
        destinationUri,
      );

      if (!mounted) return;

      _enqueueOperation(
        type: move
            ? OperationType.move
            : OperationType.copy,
        item: item,
        destination: destinationUri,
      );
    });
  }

  void _showProperties() {
    if (!mounted || _busy) return;

    AndroidFileDetails.show(
      context,
      entry,
    );
  }

  PopupMenuItem<String> _buildMenuItem({
    required String value,
    required IconData icon,
    required String label,
    bool enabled = true,
    bool isDestructive = false,
  }) {
    return PopupMenuItem<String>(
      value: value,
      enabled: enabled,
      child: _MenuItem(
        icon: icon,
        label: label,
        enabled: enabled,
        isDestructive: isDestructive,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final manager =
        OperationManagerScope.maybeOf(context);

    final canModify =
        !_busy &&
        manager != null &&
        manager.isInitialized &&
        !manager.isPersistenceBlocked;

    return PopupMenuButton<String>(
      tooltip: _busy
          ? 'Preparing operation...'
          : 'File actions',
      enabled: !_busy,
      color: const Color(0xFF242530),
      elevation: 8,
      shape: RoundedRectangleBorder(
        borderRadius:
            BorderRadius.circular(14),
        side: BorderSide(
          color: Colors.white.withValues(
            alpha: 0.06,
          ),
        ),
      ),
      icon: _busy
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: _accent,
              ),
            )
          : const Icon(
              Icons.more_vert_rounded,
              color: Colors.white54,
            ),
      onSelected: (value) {
        if (_busy) return;

        switch (value) {
          case 'properties':
            _showProperties();
            break;

          case 'rename':
            _rename();
            break;

          case 'copy':
            _copyOrMove(move: false);
            break;

          case 'move':
            _copyOrMove(move: true);
            break;

          case 'delete':
            _delete();
            break;
        }
      },
      itemBuilder: (context) => [
        _buildMenuItem(
          value: 'properties',
          icon: Icons.info_outline_rounded,
          label: 'Properties',
        ),
        const PopupMenuDivider(),
        _buildMenuItem(
          value: 'rename',
          icon: Icons.edit_rounded,
          label: 'Rename',
          enabled: canModify,
        ),
        _buildMenuItem(
          value: 'copy',
          icon: Icons.copy_rounded,
          label: 'Copy to',
          enabled: canModify,
        ),
        _buildMenuItem(
          value: 'move',
          icon: Icons.drive_file_move,
          label: 'Move to',
          enabled: canModify,
        ),
        const PopupMenuDivider(),
        _buildMenuItem(
          value: 'delete',
          icon: Icons.delete_outline_rounded,
          label: 'Delete',
          enabled: canModify,
          isDestructive: true,
        ),
      ],
    );
  }
}

class _MenuItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool enabled;
  final bool isDestructive;

  const _MenuItem({
    required this.icon,
    required this.label,
    this.enabled = true,
    this.isDestructive = false,
  });

  @override
  Widget build(BuildContext context) {
    final Color color;

    if (!enabled) {
      color = Colors.white30;
    } else if (isDestructive) {
      color = const Color(0xFFFF7474);
    } else {
      color = const Color(0xFFAA96FF);
    }

    return Row(
      children: [
        Icon(
          icon,
          size: 19,
          color: color,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              color: !enabled || isDestructive
                  ? color
                  : Colors.white70,
              fontSize: 13,
            ),
          ),
        ),
      ],
    );
  }
}
