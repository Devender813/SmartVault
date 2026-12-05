
import 'package:flutter/foundation.dart';

import 'android_shared_storage_service.dart';

class AndroidSelectionController extends ChangeNotifier {
  final Set<String> _selectedPaths = <String>{};

  Set<String> get selectedPaths => Set.unmodifiable(_selectedPaths);

  int get selectedCount => _selectedPaths.length;

  bool get hasSelection => _selectedPaths.isNotEmpty;

  bool isSelected(String path) {
    return _selectedPaths.contains(path);
  }

  void toggle(String path) {
    if (!_isValidPath(path)) return;

    if (!_selectedPaths.add(path)) {
      _selectedPaths.remove(path);
    }

    notifyListeners();
  }

  void select(String path) {
    if (!_isValidPath(path)) return;

    if (_selectedPaths.add(path)) {
      notifyListeners();
    }
  }

  void deselect(String path) {
    if (_selectedPaths.remove(path)) {
      notifyListeners();
    }
  }

  void selectAll(Iterable<AndroidStorageEntry> entries) {
    var changed = false;

    for (final entry in entries) {
      if (_isValidPath(entry.path)) {
        changed = _selectedPaths.add(entry.path) || changed;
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
      changed = _selectedPaths.remove(path) || changed;
    }

    if (changed) {
      notifyListeners();
    }
  }

  bool _isValidPath(String path) {
    if (path.trim().isEmpty || path.contains('\u0000')) {
      return false;
    }

    final normalized = path.replaceAll('\\', '/');

    final root = AndroidSharedStorageService.storageRoot
        .replaceAll('\\', '/')
        .replaceAll(RegExp(r'/+$'), '');

    if (normalized != root &&
        !normalized.startsWith('$root/')) {
      return false;
    }

    if (normalized == root) return true;

    final relativePath = normalized.substring(root.length + 1);
    final segments = relativePath.split('/');

    for (final segment in segments) {
      if (segment.isEmpty ||
          segment == '.' ||
          segment == '..') {
        return false;
      }
    }

    return true;
  }
}
