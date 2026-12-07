/// Cambio de ranura al quitar una pieza: la ultima del grupo ocupa el hueco.
final class SlotMove {
  const SlotMove(this.brickId, this.from, this.to);

  final int brickId;
  final int from;
  final int to;
}

/// Reparte las piezas quietas en grupos por tipo. Cada grupo es una lista
/// compacta de ranuras `0..count-1`: la escena dibuja el grupo entero con una
/// sola llamada. Logica pura, sin motor 3D.
///
/// Una pieza que se toca, se arrastra o se anima sale de su grupo
/// ([remove]) y vuelve al quedar quieta ([add]).
final class InstanceSlots {
  final Map<String, List<int>> _ids = {};
  final Map<int, (String, int)> _where = {};

  /// Piezas en grupos.
  int get total => _where.length;

  /// Tipos con al menos una pieza.
  Iterable<String> get types => _ids.keys;

  bool contains(int brickId) => _where.containsKey(brickId);

  int countOf(String type) => _ids[type]?.length ?? 0;

  /// Ranura de la pieza, o -1 si no esta en un grupo.
  int slotOf(int brickId) => _where[brickId]?.$2 ?? -1;

  String? typeOf(int brickId) => _where[brickId]?.$1;

  /// Piezas de un grupo en orden de ranura.
  List<int> idsOf(String type) => List.unmodifiable(_ids[type] ?? const []);

  /// Agrega la pieza al final del grupo y devuelve su ranura.
  int add(int brickId, String type) {
    assert(!_where.containsKey(brickId), 'la pieza $brickId ya esta en un grupo');
    final list = _ids.putIfAbsent(type, () => []);
    list.add(brickId);
    _where[brickId] = (type, list.length - 1);
    return list.length - 1;
  }

  /// Quita la pieza. Si no era la ultima, la ultima ocupa su ranura y se
  /// devuelve ese cambio para copiar los datos. Null si no hubo que mover nada.
  SlotMove? remove(int brickId) {
    final entry = _where.remove(brickId);
    if (entry == null) return null;
    final (type, slot) = entry;
    final list = _ids[type]!;
    final last = list.removeLast();
    SlotMove? move;
    if (last != brickId) {
      list[slot] = last;
      _where[last] = (type, slot);
      move = SlotMove(last, list.length, slot);
    }
    if (list.isEmpty) _ids.remove(type);
    return move;
  }

  void clear() {
    _ids.clear();
    _where.clear();
  }
}
