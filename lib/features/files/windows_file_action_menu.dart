
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';

import '../../main.dart';

import '../operations/operation_center_screen.dart';
import '../operations/operation_models.dart';
import '../operations/operation_path_utils.dart';

import 'file_picker_service.dart';

class WindowsFileActionMenu extends StatefulWidget {
  final FileSystemEntity entity;
  final VoidCallback onChanged;

  const WindowsFileActionMenu({
    super.key,
    required this.entity,
    required this.onChanged,
  });

  @override
  State<WindowsFileActionMenu> createState() =>
      _WindowsFileActionMenuState();
}

class _WindowsFileActionMenuState
    extends State<WindowsFileActionMenu> {
  static const _surface = Color(0xFF1B1C24);
  static const _primary = Color(0xFF927CFF);
  static const _accent = Color(0xFFAA96FF);
  static const _muted = Color(0xFFAAA8B8);
  static const _danger = Color(0xFFFF7474);

  bool _busy = false;

  FileSystemEntity get entity => widget.entity;

  String get _name =>
      OperationPathUtils.basename(entity.path);

  bool get _isSupported =>
      entity is File || entity is Directory;

  String? _validateName(String? name) {
    final value = name?.trim() ?? '';

    try {
      OperationPathUtils.validateName(value);
      return null;
    } catch (_) {
      return 'Enter a valid Windows file or folder name.';
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
        ),
      );
  }

  Future<void> _runAction(
    Future<void> Function() action,
  ) async {
    if (_busy || !mounted) return;

    setState(() {
      _busy = true;
    });

    try {
      await action();
    } catch (error) {
      if (!mounted) return;

      _showMessage(
        'Unable to prepare action: $error',
      );
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
        });
      }
    }
  }

  Future<OperationItem> _prepareItem(
    FileSystemEntity selectedEntity,
  ) async {
    if (selectedEntity is! File &&
        selectedEntity is! Directory) {
      throw StateError(
        'This item type is not supported.',
      );
    }

    final type =
        await OperationPathUtils.ensureSafeEntity(
      selectedEntity.path,
      OperationBackend.windows,
    );

    final expectedType = selectedEntity is Directory
        ? FileSystemEntityType.directory
        : FileSystemEntityType.file;

    if (type != expectedType) {
      throw StateError(
        'The selected item is missing or has changed.',
      );
    }

    final isDirectory =
        type == FileSystemEntityType.directory;

    final size = isDirectory
        ? null
        : await File(selectedEntity.path).length();

    return OperationItem(
      source: selectedEntity.path,
      name: OperationPathUtils.basename(
        selectedEntity.path,
      ),
      isDirectory: isDirectory,
      sizeBytes: size,
    );
  }

  bool _managerAvailable() {
    if (!mounted) return false;

    final manager =
        OperationManagerScope.maybeOf(context);

    if (manager == null ||
        !manager.isInitialized) {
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

  Future<void> _openOperationCenter() async {
    if (!mounted) return;

    final manager =
        OperationManagerScope.maybeOf(context);

    if (manager == null) {
      _showMessage(
        'Operation Manager is unavailable.',
      );

      return;
    }

    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            const OperationCenterScreen(),
      ),
    );

    if (!mounted) return;

    widget.onChanged();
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

    try {
      final request = OperationRequest(
        id: manager.generateId(),
        type: type,
        backend: OperationBackend.windows,
        items: [item],
        destination: destination,
        newName: newName,
        conflictPolicy:
            OperationConflictPolicy.ask,
      );

      manager.enqueue(request);

      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              '${request.title} added to '
              'Operation Center.',
            ),
            action: SnackBarAction(
              label: 'View',
              textColor: _accent,
              onPressed: () {
                if (mounted) {
                  _openOperationCenter();
                }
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

  Future<void> _open() async {
    final selectedEntity = entity;

    await _runAction(() async {
      if (selectedEntity is Directory) {
        _showMessage(
          'Open folders by selecting them '
          'in the file list.',
        );

        return;
      }

      if (selectedEntity is! File) {
        _showMessage(
          'This item type is not supported.',
        );

        return;
      }

      final result = await OpenFilex.open(
        selectedEntity.path,
      );

      if (!mounted) return;

      if (result.type != ResultType.done) {
        _showMessage(
          result.message.isEmpty
              ? 'Unable to open this file.'
              : result.message,
        );
      }
    });
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) {
      return '$bytes B';
    }

    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(2)} KB';
    }

    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
    }

    if (bytes < 1024 * 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
    }

    return '${(bytes / (1024 * 1024 * 1024 * 1024)).toStringAsFixed(2)} TB';
  }

  String _formatDate(DateTime date) {
    final local = date.toLocal();

    String twoDigits(int value) =>
        value.toString().padLeft(2, '0');

    return '${twoDigits(local.day)}/'
        '${twoDigits(local.month)}/'
        '${local.year} '
        '${twoDigits(local.hour)}:'
        '${twoDigits(local.minute)}:'
        '${twoDigits(local.second)}';
  }

  Future<void> _showProperties() async {
    final selectedEntity = entity;

    final selectedName =
        OperationPathUtils.basename(
      selectedEntity.path,
    );

    await _runAction(() async {
      String size = selectedEntity is Directory
          ? 'Not calculated'
          : 'Unavailable';

      String modified = 'Unavailable';
      String accessed = 'Unavailable';
      String changed = 'Unavailable';

      String type = selectedEntity is Directory
          ? 'Folder'
          : 'File';

      try {
        final stat = await selectedEntity.stat();

        if (stat.type ==
            FileSystemEntityType.notFound) {
          throw StateError(
            'The selected item no longer exists.',
          );
        }

        modified = _formatDate(stat.modified);
        accessed = _formatDate(stat.accessed);
        changed = _formatDate(stat.changed);

        if (selectedEntity is File) {
          size =
              '${_formatBytes(stat.size)} '
              '(${stat.size} bytes)';

          final dot =
              selectedName.lastIndexOf('.');

          if (dot > 0 &&
              dot < selectedName.length - 1) {
            final extension = selectedName
                .substring(dot + 1)
                .toUpperCase();

            type = '$extension file';
          }
        }
      } catch (_) {
        // Keep unavailable values when the item
        // cannot be inspected.
      }

      if (!mounted) return;

      await showDialog<void>(
        context: context,
        builder: (dialogContext) {
          return AlertDialog(
            backgroundColor: _surface,
            shape: RoundedRectangleBorder(
              borderRadius:
                  BorderRadius.circular(18),
            ),
            title: const Row(
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  color: _accent,
                ),
                SizedBox(width: 12),
                Text('Properties'),
              ],
            ),
            content: SizedBox(
              width: 440,
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment:
                      CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: double.infinity,
                      padding:
                          const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color:
                            const Color(0xFF242033),
                        borderRadius:
                            BorderRadius.circular(14),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            selectedEntity is Directory
                                ? Icons.folder_rounded
                                : Icons.insert_drive_file_rounded,
                            color: _accent,
                            size: 36,
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment:
                                  CrossAxisAlignment.start,
                              children: [
                                Text(
                                  selectedName,
                                  style: const TextStyle(
                                    fontWeight:
                                        FontWeight.w600,
                                    fontSize: 14,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  type,
                                  style: const TextStyle(
                                    color: _muted,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    _propertyRow(
                      'Name',
                      selectedName,
                    ),
                    _propertyRow(
                      'Type',
                      type,
                    ),
                    _propertyRow(
                      'Size',
                      size,
                    ),
                    _propertyRow(
                      'Location',
                      selectedEntity.parent.path,
                    ),
                    _propertyRow(
                      'Full path',
                      selectedEntity.path,
                    ),
                    _propertyRow(
                      'Modified',
                      modified,
                    ),
                    _propertyRow(
                      'Last accessed',
                      accessed,
                    ),
                    _propertyRow(
                      'Status changed',
                      changed,
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () =>
                    Navigator.pop(dialogContext),
                child: const Text('Close'),
              ),
            ],
          );
        },
      );
    });
  }

  Widget _propertyRow(
    String label,
    String value,
  ) {
    return Padding(
      padding:
          const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment:
            CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              color: _accent,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 5),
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

  Future<void> _showRenameDialog() async {
    if (!_managerAvailable()) return;

    final selectedEntity = entity;
    final originalName = _name;

    await _runAction(() async {
      final formKey = GlobalKey<FormState>();

      String enteredName = originalName;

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
                  BorderRadius.circular(18),
            ),
            title: const Row(
              children: [
                Icon(
                  Icons.drive_file_rename_outline,
                  color: _accent,
                ),
                SizedBox(width: 12),
                Text('Rename item'),
              ],
            ),
            content: SizedBox(
              width: 400,
              child: Form(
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
                    const SizedBox(height: 16),
                    TextFormField(
                      initialValue: originalName,
                      autofocus: true,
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
                      validator: _validateName,
                      onChanged: (value) {
                        enteredName = value;
                      },
                      onFieldSubmitted: (_) =>
                          submit(),
                    ),
                  ],
                ),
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
                  foregroundColor: Colors.black,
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
          newName == originalName) {
        return;
      }

      if (newName.toLowerCase() ==
          originalName.toLowerCase()) {
        _showMessage(
          'Changing only the letter case '
          'is not supported yet.',
        );

        return;
      }

      final item =
          await _prepareItem(selectedEntity);

      if (!mounted) return;

      _enqueueOperation(
        type: OperationType.rename,
        item: item,
        newName: newName,
      );
    });
  }

  Future<void> _copy() async {
    await _transfer(move: false);
  }

  Future<void> _move() async {
    await _transfer(move: true);
  }

  Future<void> _transfer({
    required bool move,
  }) async {
    if (!_managerAvailable()) return;

    final selectedEntity = entity;

    await _runAction(() async {
      final item =
          await _prepareItem(selectedEntity);

      if (!mounted) return;

      final destination =
          await FilePickerService.pickDirectory();

      if (!mounted ||
          destination == null ||
          destination.trim().isEmpty) {
        return;
      }

      await OperationPathUtils
          .validateTransferFolder(
        source: item.source,
        destinationFolder: destination,
        backend: OperationBackend.windows,
      );

      if (!mounted) return;

      _enqueueOperation(
        type: move
            ? OperationType.move
            : OperationType.copy,
        item: item,
        destination: destination,
      );
    });
  }

  Future<void> _delete() async {
    if (!_managerAvailable()) return;

    final selectedEntity = entity;
    final selectedName = _name;

    await _runAction(() async {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) {
          return AlertDialog(
            backgroundColor: _surface,
            shape: RoundedRectangleBorder(
              borderRadius:
                  BorderRadius.circular(18),
            ),
            title: const Row(
              children: [
                Icon(
                  Icons.delete_outline_rounded,
                  color: _danger,
                ),
                SizedBox(width: 12),
                Expanded(
                  child: Text('Delete item?'),
                ),
              ],
            ),
            content: SizedBox(
              width: 420,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment:
                    CrossAxisAlignment.start,
                children: [
                  const Text(
                    'The following item will be '
                    'permanently deleted:',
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
                          selectedEntity is Directory
                              ? Icons.folder_rounded
                              : Icons.insert_drive_file_rounded,
                          color: _danger,
                          size: 24,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            selectedName,
                            maxLines: 3,
                            overflow:
                                TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (selectedEntity is Directory)
                    const Padding(
                      padding:
                          EdgeInsets.only(bottom: 8),
                      child: Text(
                        'All files and subfolders '
                        'inside this folder will '
                        'also be deleted.',
                        style: TextStyle(
                          color: _muted,
                          fontSize: 12,
                        ),
                      ),
                    ),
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
                onPressed: () =>
                    Navigator.pop(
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
                onPressed: () =>
                    Navigator.pop(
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

      final item =
          await _prepareItem(selectedEntity);

      if (!mounted) return;

      _enqueueOperation(
        type: OperationType.delete,
        item: item,
      );
    });
  }

  PopupMenuItem<String> _menuItem({
    required String value,
    required IconData icon,
    required String label,
    Color color = Colors.white,
    bool enabled = true,
  }) {
    return PopupMenuItem<String>(
      value: value,
      enabled: enabled,
      child: Row(
        children: [
          Icon(
            icon,
            size: 20,
            color: enabled
                ? color == Colors.white
                    ? _accent
                    : color
                : Colors.white30,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: enabled
                    ? color
                    : Colors.white30,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final manager =
        OperationManagerScope.maybeOf(context);

    final canModify =
        _isSupported &&
        manager != null &&
        manager.isInitialized &&
        !manager.isPersistenceBlocked;

    return PopupMenuButton<String>(
      tooltip: _busy
          ? 'Preparing action...'
          : 'File actions',
      enabled: !_busy,
      color: _surface,
      elevation: 8,
      shape: RoundedRectangleBorder(
        borderRadius:
            BorderRadius.circular(14),
        side: BorderSide(
          color: Colors.white.withValues(
            alpha: 0.07,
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
              color: _muted,
            ),
      onSelected: (action) {
        if (_busy) return;

        switch (action) {
          case 'open':
            _open();
            break;

          case 'properties':
            _showProperties();
            break;

          case 'rename':
            _showRenameDialog();
            break;

          case 'copy':
            _copy();
            break;

          case 'move':
            _move();
            break;

          case 'delete':
            _delete();
            break;
        }
      },
      itemBuilder: (context) => [
        _menuItem(
          value: 'open',
          icon: Icons.open_in_new_rounded,
          label: 'Open',
          enabled: _isSupported,
        ),
        _menuItem(
          value: 'properties',
          icon: Icons.info_outline_rounded,
          label: 'Properties',
        ),
        const PopupMenuDivider(),
        _menuItem(
          value: 'rename',
          icon: Icons.drive_file_rename_outline,
          label: 'Rename',
          enabled: canModify,
        ),
        _menuItem(
          value: 'copy',
          icon: Icons.copy_outlined,
          label: 'Copy',
          enabled: canModify,
        ),
        _menuItem(
          value: 'move',
          icon: Icons.drive_file_move_outline,
          label: 'Move',
          enabled: canModify,
        ),
        const PopupMenuDivider(),
        _menuItem(
          value: 'delete',
          icon: Icons.delete_outline_rounded,
          label: 'Delete',
          color: _danger,
          enabled: canModify,
        ),
      ],
    );
  }
}
