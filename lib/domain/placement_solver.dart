import 'assembly.dart';
import 'drag_group.dart';
import 'grid.dart';

/// Resultado de intentar ubicar un grupo en una celda.
final class Placement {
  const Placement(this.group, {required this.isValid});

  final DragGroup group;
  final bool isValid;
}

/// Encaje por studs: decide la altura y la validez de un grupo arrastrado.
///
/// Regla: el grupo sube hasta no chocar y despues cae hasta encajar en
/// algun stud o en la placa base. Es lo que hace la mano con un ladrillo.
final class PlacementSolver {
  const PlacementSolver(this.assembly);

  static const int _maxLevels = 240;

  final Assembly assembly;

  /// Prueba los origenes en orden y devuelve el primero valido.
  ///
  /// El primero es el encaje normal, alineado a celdas. Los siguientes van
  /// corridos medio stud: solo sirven sobre studs centrales (cono 2x2).
  Placement solveFirstValid(DragGroup group, List<GridPos> targets,
      {List<GridPos> exact = const []}) {
    // Los destinos exactos van primero: colgar bajo una pieza elevada.
    for (final target in exact) {
      final placement = solveExact(group, target);
      if (placement.isValid) return placement;
    }
    Placement? first;
    for (final target in targets) {
      final placement = solve(group, target);
      if (placement.isValid) return placement;
      first ??= placement;
    }
    return first!;
  }

  /// Coloca el grupo justo en `target`, sin subir ni bajar. Es valido si no
  /// choca, cabe y esta encajado: sirve para colgar una pieza bajo otra,
  /// donde el solver normal la dejaria caer al suelo.
  Placement solveExact(DragGroup group, GridPos target) {
    final candidate = group.translated(target - group.anchor.origin);
    return Placement(candidate,
        isValid: candidate.lowestLevel >= 0 &&
            _isValid(candidate, group.ids));
  }

  /// `target` es el origen deseado del ancla. Su `y` es la altura preferida.
  Placement solve(DragGroup group, GridPos target) {
    final ignored = group.ids;
    var candidate = group.translated(target - group.anchor.origin);
    candidate = _clampAboveGround(candidate);
    candidate = _liftUntilFree(candidate, ignored);
    candidate = _dropUntilConnected(candidate, ignored);
    return Placement(candidate, isValid: _isValid(candidate, ignored));
  }

  DragGroup _clampAboveGround(DragGroup group) {
    final lowest = group.lowestLevel;
    if (lowest >= 0) return group;
    return group.translated(GridPos(0, -lowest, 0));
  }

  DragGroup _liftUntilFree(DragGroup group, Set<int> ignored) {
    var current = group;
    for (var i = 0; i < _maxLevels && _collides(current, ignored); i++) {
      current = current.translated(const GridPos(0, 1, 0));
    }
    return current;
  }

  DragGroup _dropUntilConnected(DragGroup group, Set<int> ignored) {
    var current = group;
    while (!_connected(current, ignored) && current.lowestLevel > 0) {
      final lower = current.translated(const GridPos(0, -1, 0));
      if (_collides(lower, ignored)) break;
      current = lower;
    }
    return current;
  }

  bool _isValid(DragGroup group, Set<int> ignored) =>
      !_collides(group, ignored) &&
      _connected(group, ignored) &&
      group.members.every(assembly.fitsBaseplate);

  bool _collides(DragGroup group, Set<int> ignored) =>
      group.members.any((brick) => assembly.collides(brick, ignored));

  bool _connected(DragGroup group, Set<int> ignored) =>
      group.members.any((brick) => assembly.isConnected(brick, ignored));
}
