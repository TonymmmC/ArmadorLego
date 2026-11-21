import 'grid.dart';
import 'placed_brick.dart';

/// Cambio atomico sobre la construccion. Mover = quitar + agregar.
///
/// Un solo tipo cubre colocar, quitar y mover, y su inverso es el deshacer.
final class BuildEdit {
  const BuildEdit({this.removed = const [], this.added = const []});

  final List<PlacedBrick> removed;
  final List<PlacedBrick> added;

  BuildEdit get inverse => BuildEdit(removed: added, added: removed);
  bool get isEmpty => removed.isEmpty && added.isEmpty;
}

/// Construccion sobre una placa base. Conoce colisiones y conexiones.
final class Assembly {
  Assembly({required this.baseplate});

  /// Huella de la placa base en studs. La superficie esta en y = 0.
  final GridBox baseplate;
  final Map<BrickId, PlacedBrick> _bricks = {};
  BrickId _nextId = 1;

  Iterable<PlacedBrick> get bricks => _bricks.values;
  int get brickCount => _bricks.length;

  PlacedBrick? brickById(BrickId id) => _bricks[id];

  BrickId allocateId() => _nextId++;

  void apply(BuildEdit edit) {
    for (final brick in edit.removed) {
      _bricks.remove(brick.id);
    }
    for (final brick in edit.added) {
      _bricks[brick.id] = brick;
    }
  }

  bool collides(PlacedBrick candidate, Set<BrickId> ignored) => _others(
        ignored,
      ).any((other) => other.bounds.intersects(candidate.bounds));

  bool fitsBaseplate(PlacedBrick candidate) {
    final box = candidate.bounds;
    return box.min.y >= 0 &&
        box.min.x >= baseplate.min.x &&
        box.min.z >= baseplate.min.z &&
        box.max.x <= baseplate.max.x &&
        box.max.z <= baseplate.max.z;
  }

  /// True si la pieza encaja en la placa base o en studs de otra pieza.
  bool isConnected(PlacedBrick candidate, Set<BrickId> ignored) {
    if (candidate.origin.y == 0) return true;
    return _others(ignored).any((other) => _studContact(other, candidate));
  }

  /// La pieza y todo lo que esta encajado encima, en cadena.
  ///
  /// Levantar un ladrillo real tambien levanta lo que tiene encima.
  Set<BrickId> stackFrom(BrickId rootId) {
    final stack = <BrickId>{rootId};
    final pending = <PlacedBrick>[_bricks[rootId]!];
    while (pending.isNotEmpty) {
      final current = pending.removeLast();
      for (final above in _restingOn(current)) {
        if (stack.add(above.id)) pending.add(above);
      }
    }
    return stack;
  }

  Iterable<PlacedBrick> _restingOn(PlacedBrick base) => _bricks.values.where(
        (other) =>
            other.origin.y == base.top &&
            other.bounds.overlapsXZ(base.bounds),
      );

  Iterable<PlacedBrick> _others(Set<BrickId> ignored) =>
      _bricks.values.where((brick) => !ignored.contains(brick.id));

  static bool _studContact(PlacedBrick a, PlacedBrick b) =>
      a.bounds.overlapsXZ(b.bounds) &&
      (a.top == b.origin.y || b.top == a.origin.y);
}
