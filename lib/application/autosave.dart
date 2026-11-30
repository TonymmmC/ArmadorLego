import 'dart:async';

import '../domain/build_codec.dart';
import 'assembly_controller.dart';

/// Lugar donde persiste la ultima construccion.
abstract interface class BuildStore {
  String? read();

  /// Reemplaza el contenido guardado. No lanza: si el medio falla, se pierde
  /// solo ese guardado.
  void write(String json);

  /// Registra una llamada para cuando la pagina se oculta o se cierra.
  void onLeave(void Function() callback);
}

/// Guarda la construccion tras cada cambio, con debounce, y la restaura al
/// abrir. Cada guardado reemplaza el anterior completo: una lectura nunca
/// ve un archivo a medias.
final class Autosave {
  Autosave(this._controller, this._store,
      {this.delay = const Duration(milliseconds: 800)});

  final AssemblyController _controller;
  final BuildStore _store;
  final Duration delay;

  Timer? _timer;
  int _seenRevision = 0;
  bool _dirty = false;

  /// Carga lo guardado como estado inicial (sin entrada en el historial).
  /// Devuelve true si cargo piezas. Un contenido dañado se ignora y se
  /// sobrescribe en el siguiente cambio.
  bool restore() {
    final saved = _store.read();
    if (saved == null) return false;
    try {
      _controller.loadJson(saved, undoable: false);
    } on BuildFormatException {
      return false;
    }
    return _controller.assembly.brickCount > 0;
  }

  void start() {
    _seenRevision = _controller.revision;
    _controller.addListener(_onChange);
    _store.onLeave(flush);
  }

  void _onChange() {
    if (_controller.revision == _seenRevision) return;
    _seenRevision = _controller.revision;
    _dirty = true;
    _timer?.cancel();
    _timer = Timer(delay, flush);
  }

  /// Escribe ya si hay cambios pendientes.
  void flush() {
    _timer?.cancel();
    if (!_dirty) return;
    _dirty = false;
    _store.write(_controller.exportJson());
  }

  void dispose() {
    _controller.removeListener(_onChange);
    flush();
  }
}
