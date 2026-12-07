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
      // Lo que cuelga por debajo solo se sostiene de esta pieza: sube con ella.
      for (final below in _hangingFrom(current, stack)) {
        if (stack.add(below.id)) pending.add(below);
      }
    }
    return stack;
  }

  /// Piezas bajo `holder`, encajadas en su base, que no tienen otro apoyo
  /// que el conjunto levantado: ni placa base ni una pieza fuera de el.
  Iterable<PlacedBrick> _hangingFrom(PlacedBrick holder, Set<BrickId> lifted) =>
      _bricks.values.where((below) =>
          !lifted.contains(below.id) &&
          below.origin.y > 0 &&
          below.top == holder.origin.y &&
          holder.plugsOnto(below) &&
          !_bricks.values.any((support) =>
              !lifted.contains(support.id) &&
              support.id != below.id &&
              (below.plugsOnto(support) || below.rollsOn(support))));

  Iterable<PlacedBrick> _restingOn(PlacedBrick base) =>
      _bricks.values.where((other) => other.restsOnStudsOf(base));

  Iterable<PlacedBrick> _others(Set<BrickId> ignored) =>
      _bricks.values.where((brick) => !ignored.contains(brick.id));

  /// Contacto real entre `other` y la pieza nueva: un stud entra en la base
  /// de una de las dos, o `other` ya esta apretado sobre la nueva.
  static bool _studContact(PlacedBrick other, PlacedBrick candidate) =>
      candidate.plugsOnto(other) ||
      candidate.rollsOn(other) ||
      other.restsOnStudsOf(candidate);
}
