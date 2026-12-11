import 'package:flutter/foundation.dart';
import 'package:saf/saf.dart';

class AndroidSafSelectionController extends ChangeNotifier {
  final Set<String> _selectedUris = <String>{};

  Set<String> get selectedUris => Set.unmodifiable(_selectedUris);

  int get selectedCount => _selectedUris.length;

  bool get hasSelection => _selectedUris.isNotEmpty;

  bool isSelected(SafDocumentFile entry) {
    return _selectedUris.contains(entry.uri);
  }

  void toggle(SafDocumentFile entry) {
    if (!_selectedUris.add(entry.uri)) {
      _selectedUris.remove(entry.uri);
    }

    notifyListeners();
  }

  void select(SafDocumentFile entry) {
    if (_selectedUris.add(entry.uri)) {
      notifyListeners();
    }
  }

  void deselect(SafDocumentFile entry) {
    if (_selectedUris.remove(entry.uri)) {
      notifyListeners();
    }
  }

  void selectAll(Iterable<SafDocumentFile> entries) {
    var changed = false;

    for (final entry in entries) {
      changed = _selectedUris.add(entry.uri) || changed;
    }

    if (changed) {
      notifyListeners();
    }
  }

  void clear() {
    if (_selectedUris.isEmpty) return;

    _selectedUris.clear();
    notifyListeners();
  }

  void removeAll(Iterable<String> uris) {
    var changed = false;

    for (final uri in uris) {
      changed = _selectedUris.remove(uri) || changed;
    }

    if (changed) {
      notifyListeners();
    }
  }
}
