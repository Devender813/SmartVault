
import 'package:flutter/foundation.dart';

import 'android_shared_storage_service.dart';

class AndroidSelectionController extends ChangeNotifier {
  final Set<String> _selectedPaths = {};

  Set<String> get selectedPaths => Set.unmodifiable(_selectedPaths);

  int get selectedCount => _selectedPaths.length;

  bool get hasSelection => _selectedPaths.isNotEmpty;

  bool isSelected(String path) => _selectedPaths.contains(path);

  void toggle(String path) {
    if (!_selectedPaths.add(path)) {
      _selectedPaths.remove(path);
    }

    notifyListeners();
  }

  void select(String path) {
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
    _selectedPaths.addAll(
      entries.map((entry) => entry.path),
    );

    notifyListeners();
  }

  void clear() {
    if (_selectedPaths.isEmpty) return;

    _selectedPaths.clear();
    notifyListeners();
  }

  void removeAll(Iterable<String> paths) {
    _selectedPaths.removeAll(paths);
    notifyListeners();
  }
}
