import 'brick_catalog.dart';
import 'grid.dart';

typedef BrickId = int;

/// Pieza colocada en la construccion.
///
/// `origin` es la celda minima de su caja. La rotacion va en cuartos de
/// vuelta sobre el eje vertical. Rotar cambia la huella, no el origen.
final class PlacedBrick {
  const PlacedBrick({
    required this.id,
    required this.type,
    required this.color,
    required this.origin,
    this.quarterTurns = 0,
  });

  final BrickId id;
  final BrickType type;
  final BrickColor color;
  final GridPos origin;
  final int quarterTurns;

  int get spanX => quarterTurns.isEven ? type.width : type.depth;
  int get spanZ => quarterTurns.isEven ? type.depth : type.width;
  int get top => origin.y + type.heightPlates;

  GridBox get bounds => GridBox(
        origin,
        GridPos(origin.x + spanX, top, origin.z + spanZ),
      );

  /// Celdas de mundo (x, z) con stud arriba, ya rotadas.
  ///
  /// Un cuarto de vuelta lleva la celda (i, j) de una huella w x d a
  /// (d - 1 - j, i) en la huella d x w. Es el mismo giro de `DragGroup`.
  Set<(int, int)> get worldStudCells {
    var cells = type.topStuds;
    var depth = type.depth;
    var width = type.width;
    for (var turn = 0; turn < quarterTurns; turn++) {
      cells = [for (final (i, j) in cells) (depth - 1 - j, i)];
      (width, depth) = (depth, width);
    }
    return {for (final (i, j) in cells) (origin.x + i, origin.z + j)};
  }

  bool coversCell((int, int) cell) {
    final (x, z) = cell;
    return x >= origin.x &&
        x < origin.x + spanX &&
        z >= origin.z &&
        z < origin.z + spanZ;
  }

  /// True si esta pieza encaja sobre los studs de `lower`.
  bool restsOnStudsOf(PlacedBrick lower) =>
      origin.y == lower.top && lower.worldStudCells.any(coversCell);

  PlacedBrick movedTo(GridPos newOrigin) => _copy(origin: newOrigin);

  PlacedBrick rotatedQuarter() =>
      _copy(quarterTurns: (quarterTurns + 1) % 4);

  PlacedBrick _copy({GridPos? origin, int? quarterTurns}) => PlacedBrick(
        id: id,
        type: type,
        color: color,
        origin: origin ?? this.origin,
        quarterTurns: quarterTurns ?? this.quarterTurns,
      );
}
