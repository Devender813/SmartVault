
import 'package:flutter/foundation.dart';
import 'package:saf/saf.dart';

class AndroidSelectionController extends ChangeNotifier {
  final Set<String> _selectedUris = {};

  Set<String> get selectedUris => Set.unmodifiable(_selectedUris);

  bool get hasSelection => _selectedUris.isNotEmpty;

  int get selectedCount => _selectedUris.length;

  bool isSelected(SafDocumentFile entry) {
    return _selectedUris.contains(entry.uri);
  }

  void toggle(SafDocumentFile entry) {
    if (!_selectedUris.add(entry.uri)) {
      _selectedUris.remove(entry.uri);
    }

    notifyListeners();
  }

  void selectAll(List<SafDocumentFile> entries) {
    _selectedUris
      ..clear()
      ..addAll(entries.map((entry) => entry.uri));

    notifyListeners();
  }

  void clear() {
    if (_selectedUris.isEmpty) return;

    _selectedUris.clear();
    notifyListeners();
  }

  void remove(String uri) {
    if (_selectedUris.remove(uri)) {
      notifyListeners();
    }
  }
}
