import 'assembly.dart';

/// Pilas de deshacer y rehacer. Guarda ediciones, no copias del modelo.
final class EditHistory {
  EditHistory({this.limit = 200});

  final int limit;
  final List<BuildEdit> _undo = [];
  final List<BuildEdit> _redo = [];

  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;

  void clear() {
    _undo.clear();
    _redo.clear();
  }

  void record(BuildEdit edit) {
    if (edit.isEmpty) return;
    _undo.add(edit);
    _redo.clear();
    if (_undo.length > limit) _undo.removeAt(0);
  }

  /// Devuelve la edicion a aplicar para deshacer, o null si no hay.
  BuildEdit? undo() {
    if (_undo.isEmpty) return null;
    final edit = _undo.removeLast();
    _redo.add(edit);
    return edit.inverse;
  }

  BuildEdit? redo() {
    if (_redo.isEmpty) return null;
    final edit = _redo.removeLast();
    _undo.add(edit);
    return edit;
  }
}
