import 'dart:io';

import 'package:flutter/material.dart';

import '../../ui/vault_design.dart';

class WindowsFileMetadata extends StatefulWidget {
  final FileSystemEntity entity;

  const WindowsFileMetadata({
    super.key,
    required this.entity,
  });

  @override
  State<WindowsFileMetadata> createState() => _WindowsFileMetadataState();
}

class _WindowsFileMetadataState extends State<WindowsFileMetadata> {
  FileStat? _stat;
  bool _loading = true;
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    _loadMetadata();
  }

  @override
  void didUpdateWidget(covariant WindowsFileMetadata oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.entity.path != widget.entity.path ||
        oldWidget.entity.runtimeType != widget.entity.runtimeType) {
      _stat = null;
      _loading = true;
      _loadMetadata();
    }
  }

  Future<void> _loadMetadata() async {
    final requestId = ++_requestId;

    try {
      final stat = await widget.entity.stat();

      if (!mounted || requestId != _requestId) return;

      setState(() {
        _stat = stat;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || requestId != _requestId) return;

      setState(() {
        _stat = null;
        _loading = false;
      });
    }
  }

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

  String _formatDate(DateTime date) {
    final local = date.toLocal();

    final day = local.day.toString().padLeft(2, '0');
    final month = local.month.toString().padLeft(2, '0');
    final year = local.year.toString();

    final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final minute = local.minute.toString().padLeft(2, '0');
    final period = local.hour >= 12 ? 'PM' : 'AM';

    return '$day/$month/$year · $hour:$minute $period';
  }

  String get _metadataText {
    if (_loading) {
      return 'Loading details...';
    }

    if (_stat == null) {
      return 'Date unavailable';
    }

    final size = widget.entity is File ? _formatSize(_stat!.size) : '';

    final modified = _formatDate(_stat!.modified);

    return [
      if (size.isNotEmpty) size,
      modified,
    ].join('  •  ');
  }

  @override
  Widget build(BuildContext context) {
    return Text(
      _metadataText,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        color: Vault.muted,
        fontSize: 11,
      ),
    );
  }

  @override
  void dispose() {
    _requestId++;
    super.dispose();
  }
}
