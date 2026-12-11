import 'package:flutter/foundation.dart';

import 'android_shared_storage_service.dart';

class AndroidSelectionController extends ChangeNotifier {
  final Set<String> _selectedPaths = <String>{};

  Set<String> get selectedPaths => Set.unmodifiable(_selectedPaths);

  int get selectedCount => _selectedPaths.length;

  bool get hasSelection => _selectedPaths.isNotEmpty;

  bool isSelected(String path) {
    final normalized = _normalizePath(path);

    return normalized != null && _selectedPaths.contains(normalized);
  }

  void toggle(String path) {
    final normalized = _normalizePath(path);

    if (normalized == null) return;

    if (!_selectedPaths.add(normalized)) {
      _selectedPaths.remove(normalized);
    }

    notifyListeners();
  }

  void select(String path) {
    final normalized = _normalizePath(path);

    if (normalized == null) return;

    if (_selectedPaths.add(normalized)) {
      notifyListeners();
    }
  }

  void deselect(String path) {
    final normalized = _normalizePath(path);

    if (normalized != null && _selectedPaths.remove(normalized)) {
      notifyListeners();
    }
  }

  void selectAll(Iterable<AndroidStorageEntry> entries) {
    var changed = false;

    for (final entry in entries) {
      final normalized = _normalizePath(entry.path);

      if (normalized != null) {
        changed = _selectedPaths.add(normalized) || changed;
      }
    }

    if (changed) {
      notifyListeners();
    }
  }

  void clear() {
    if (_selectedPaths.isEmpty) return;

    _selectedPaths.clear();
    notifyListeners();
  }

  void removeAll(Iterable<String> paths) {
    var changed = false;

    for (final path in paths) {
      final normalized = _normalizePath(path);

      if (normalized != null) {
        changed = _selectedPaths.remove(normalized) || changed;
      }
    }

    if (changed) {
      notifyListeners();
    }
  }

  String? _normalizePath(String path) {
    if (path.trim().isEmpty || path.contains('\u0000')) {
      return null;
    }

    final normalized = path.replaceAll('\\', '/');

    final root = AndroidSharedStorageService.storageRoot
        .replaceAll('\\', '/')
        .replaceAll(RegExp(r'/+$'), '');

    if (normalized != root && !normalized.startsWith('$root/')) {
      return null;
    }

    if (normalized == root) {
      return root;
    }

    var result = normalized;

    while (result.endsWith('/')) {
      result = result.substring(0, result.length - 1);
    }

    final relativePath = result.substring(root.length + 1);
    final segments = relativePath.split('/');

    for (final segment in segments) {
      if (segment.isEmpty || segment == '.' || segment == '..') {
        return null;
      }
    }

    return result;
  }
}
