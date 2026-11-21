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
