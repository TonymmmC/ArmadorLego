import 'brick_catalog.dart' show BrickColor, BrickPalette;
import 'fixed_piece.dart';
import 'grid.dart';
import 'placed_brick.dart';

/// Cambio atomico sobre la construccion. Mover = quitar + agregar.
///
/// Un solo tipo cubre colocar, quitar y mover, y su inverso es el deshacer.
final class BuildEdit {
  const BuildEdit({
    this.removed = const [],
    this.added = const [],
    this.removedFixed = const [],
    this.addedFixed = const [],
  });

  final List<PlacedBrick> removed;
  final List<PlacedBrick> added;
  final List<FixedPiece> removedFixed;
  final List<FixedPiece> addedFixed;

  BuildEdit get inverse => BuildEdit(
        removed: added,
        added: removed,
        removedFixed: addedFixed,
        addedFixed: removedFixed,
      );
  bool get isEmpty =>
      removed.isEmpty &&
      added.isEmpty &&
      removedFixed.isEmpty &&
      addedFixed.isEmpty;
}

/// Medidas de la placa base. Ancho (x) y fondo (z) se cuentan en studs.
abstract final class BasePlates {
  static const int defaultSize = 32;
  static const int minSide = 8;
  static const int maxSide = 96;
  static const int step = 8;

  /// Lado valido: de 8 a 96 en pasos de 8.
  static bool validSide(int studs) =>
      studs >= minSide && studs <= maxSide && studs % step == 0;

  /// Huella centrada en el origen, en medios studs. Sin fondo es cuadrada.
  static GridBox box(int width, [int? depth]) {
    final d = depth ?? width;
    return GridBox(GridPos(-width, 0, -d), GridPos(width, 0, d));
  }
}

/// Ancho, fondo y color de la placa base.
final class BaseSpec {
  const BaseSpec(this.width, this.depth, this.color);

  /// Placa verde de 32 por 32: la de siempre.
  static const BaseSpec standard = BaseSpec(
      BasePlates.defaultSize, BasePlates.defaultSize, BrickPalette.green);

  final int width;
  final int depth;
  final BrickColor color;

  GridBox get box => BasePlates.box(width, depth);

  @override
  bool operator ==(Object other) =>
      other is BaseSpec &&
      other.width == width &&
      other.depth == depth &&
      other.color.ldrawCode == color.ldrawCode;

  @override
  int get hashCode => Object.hash(width, depth, color.ldrawCode);
}

/// Construccion sobre una placa base. Conoce colisiones y conexiones.
final class Assembly {
  Assembly({required this.baseplate});

  /// Huella de la placa base en medios studs. La superficie esta en y = 0.
  /// Cambia al elegir otro tamano de base.
  GridBox baseplate;
  final Map<BrickId, PlacedBrick> _bricks = {};
  final List<FixedPiece> _fixed = [];
  BrickId _nextId = 1;

  /// Piezas fuera de la cuadricula (importadas). No colisionan ni encajan.
  List<FixedPiece> get fixed => List.unmodifiable(_fixed);

  /// Sube con cada cambio de las piezas fijas; la escena lo compara.
  int get fixedVersion => _fixedVersion;
  int _fixedVersion = 0;

  Iterable<PlacedBrick> get bricks => _bricks.values;
  int get brickCount => _bricks.length;

  PlacedBrick? brickById(BrickId id) => _bricks[id];

  BrickId allocateId() => _nextId++;

  void apply(BuildEdit edit) {
    _version++;
    for (final brick in edit.removed) {
      _bricks.remove(brick.id);
    }
    for (final brick in edit.added) {
      _bricks[brick.id] = brick;
    }
    if (edit.removedFixed.isNotEmpty || edit.addedFixed.isNotEmpty) {
      _fixedVersion++;
    }
    if (edit.removedFixed.isNotEmpty) {
      final gone = Set<FixedPiece>.identity()..addAll(edit.removedFixed);
      _fixed.removeWhere(gone.contains);
    }
    _fixed.addAll(edit.addedFixed);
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
    if (candidate.origin.y == 0) return candidate.fitsBaseplateStuds();
    final others = _others(ignored);
    return others.any((other) => _studContact(other, candidate)) ||
        _isGripped(candidate, others);
  }

  /// Pieza redonda 1x1 apretada entre cuatro studs, de una o varias piezas.
  static bool _isGripped(PlacedBrick candidate, Iterable<PlacedBrick> others) {
    final grip = candidate.gripPoints;
    if (grip.isEmpty) return false;
    final studs = {
      for (final other in others)
        if (other.top == candidate.origin.y) ...other.worldStudPoints,
    };
    return studs.containsAll(grip);
  }

  /// Lo que se levanta al tomar la pieza `rootId`: ella y las piezas que
  /// quedarian sueltas, sin camino hasta la placa base, si se la quita. Es lo
  /// que se sostiene solo a traves de ella, hacia arriba o hacia abajo.
  ///
  /// Nunca incluye las piezas de las que cuelga ni las que la sostienen: una
  /// pieza apoyada tambien en otra torre se queda donde esta. Con `single`
  /// devuelve solo la pieza.
  Set<BrickId> stackFrom(BrickId rootId, {bool single = false}) {
    if (single) return {rootId};
    final graph = _connectivity();
    final before = graph.reachable(null);
    final after = graph.reachable(rootId);
    final group = <BrickId>{rootId};
    if (before.contains(rootId)) {
      group.addAll(before.where((id) => !after.contains(id)));
      return group;
    }
    // Una pieza que ya estaba suelta lleva consigo lo suelto que la rodea.
    final pending = [rootId];
    while (pending.isNotEmpty) {
      for (final next in graph.neighbors[pending.removeLast()] ?? const []) {
        if (!before.contains(next) && group.add(next)) pending.add(next);
      }
    }
    return group;
  }

  /// Grafo de conexiones, calculado una vez por cambio de la construccion.
  _Connectivity _connectivity() {
    final cached = _connectivityCache;
    if (cached != null && cached.version == _version) return cached;
    final graph = _Connectivity(_version);
    final byBottom = <int, List<PlacedBrick>>{};
    final byTop = <int, List<PlacedBrick>>{};
    for (final brick in _bricks.values) {
      byBottom.putIfAbsent(brick.origin.y, () => []).add(brick);
      byTop.putIfAbsent(brick.top, () => []).add(brick);
      if (brick.origin.y == 0 && brick.fitsBaseplateStuds()) {
        graph.grounded.add(brick.id);
      }
    }
    for (final lower in _bricks.values) {
      for (final upper in byBottom[lower.top] ?? const <PlacedBrick>[]) {
        // La pieza redonda apretada entre studs se sostiene con el anillo
        // completo: se resuelve aparte, en `reachable`.
        final contact =
            upper.plugsOnto(lower) || upper.rollsOn(lower);
        if (contact) graph.link(lower.id, upper.id);
      }
    }
    for (final brick in _bricks.values) {
      final grip = brick.gripPoints;
      if (grip.isEmpty || graph.grounded.contains(brick.id)) continue;
      graph.grips.add(_Grip(brick.id, brick.origin.y, grip));
      for (final lower in byTop[brick.origin.y] ?? const <PlacedBrick>[]) {
        for (final point in lower.worldStudPoints) {
          if (grip.contains(point)) {
            (graph.studOwners[(brick.origin.y, point)] ??= []).add(lower.id);
          }
        }
      }
    }
    return _connectivityCache = graph;
  }

  _Connectivity? _connectivityCache;

  /// Sube con cada cambio de las piezas: invalida el grafo guardado.
  int _version = 0;

  Iterable<PlacedBrick> _others(Set<BrickId> ignored) =>
      _bricks.values.where((brick) => !ignored.contains(brick.id));

  /// Contacto real entre `other` y la pieza nueva: un stud entra en la base
  /// de una de las dos, o `other` ya esta apretado sobre la nueva.
  static bool _studContact(PlacedBrick other, PlacedBrick candidate) =>
      candidate.plugsOnto(other) ||
      candidate.rollsOn(other) ||
      other.restsOnStudsOf(candidate);
}

/// Conexiones entre piezas y piezas apoyadas en la placa base.
final class _Connectivity {
  _Connectivity(this.version);

  final int version;
  final Set<BrickId> grounded = {};
  final Map<BrickId, List<BrickId>> neighbors = {};

  /// Piezas redondas que se sostienen apretadas entre studs.
  final List<_Grip> grips = [];

  /// Piezas que aportan el stud `point` bajo el nivel `y`.
  final Map<(int, HalfStudPoint), List<BrickId>> studOwners = {};

  void link(BrickId a, BrickId b) {
    (neighbors[a] ??= []).add(b);
    (neighbors[b] ??= []).add(a);
  }

  /// Piezas con camino hasta la placa base, sin pasar por `excluded`.
  Set<BrickId> reachable(BrickId? excluded) {
    final seen = <BrickId>{
      for (final id in grounded)
        if (id != excluded) id,
    };
    final pending = seen.toList();
    var grew = true;
    while (grew) {
      while (pending.isNotEmpty) {
        for (final next
            in neighbors[pending.removeLast()] ?? const <BrickId>[]) {
          if (next != excluded && seen.add(next)) pending.add(next);
        }
      }
      // Una pieza apretada solo se sostiene con sus cuatro studs a mano.
      grew = false;
      for (final grip in grips) {
        if (grip.id == excluded || seen.contains(grip.id)) continue;
        final held = grip.points.every((point) =>
            (studOwners[(grip.level, point)] ?? const <BrickId>[])
                .any((owner) => owner != excluded && seen.contains(owner)));
        if (held) {
          seen.add(grip.id);
          pending.add(grip.id);
          grew = true;
        }
      }
    }
    return seen;
  }
}

/// Pieza apretada entre cuatro studs del nivel `level`.
final class _Grip {
  const _Grip(this.id, this.level, this.points);

  final BrickId id;
  final int level;
  final Set<HalfStudPoint> points;
}
