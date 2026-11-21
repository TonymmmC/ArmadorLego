import 'brick_catalog.dart';
import 'grid.dart';

typedef BrickId = int;

/// Punto del plano en medios studs.
typedef HalfStudPoint = (int, int);

/// Pieza colocada en la construccion.
///
/// `origin` es la esquina minima de su base, en medios studs. La rotacion va
/// en cuartos de vuelta sobre el eje vertical.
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

  /// Huella en studs, ya rotada.
  int get spanX => quarterTurns.isEven ? type.width : type.depth;
  int get spanZ => quarterTurns.isEven ? type.depth : type.width;
  int get top => origin.y + type.heightPlates;

  GridBox get bounds => GridBox(
        origin,
        GridPos(origin.x + spanX * 2, top, origin.z + spanZ * 2),
      );

  /// Studs de arriba en medios studs de mundo, ya rotados.
  ///
  /// Un cuarto de vuelta lleva (p, q) de una base w x d a (2d - q, p) en la
  /// base d x w. Es el mismo giro de `DragGroup`.
  Set<HalfStudPoint> get worldStudPoints {
    var points = type.topStudPoints;
    var depth = type.depth;
    var width = type.width;
    for (var turn = 0; turn < quarterTurns; turn++) {
      points = [for (final (p, q) in points) (2 * depth - q, p)];
      (width, depth) = (depth, width);
    }
    return {for (final (p, q) in points) (origin.x + p, origin.z + q)};
  }

  /// True si la base recibe un stud en ese punto.
  ///
  /// Reciben los centros de celda y, en bases de 2x2 o mas, las esquinas
  /// interiores, donde estan los tubos.
  bool receivesStudAt(HalfStudPoint point) {
    final a = point.$1 - origin.x;
    final b = point.$2 - origin.z;
    if (a <= 0 || b <= 0 || a >= spanX * 2 || b >= spanZ * 2) return false;
    return a.isOdd == b.isOdd;
  }

  /// True si esta pieza encaja sobre los studs de `lower`.
  bool restsOnStudsOf(PlacedBrick lower) =>
      origin.y == lower.top && lower.worldStudPoints.any(receivesStudAt);

  /// True si encaja en la placa base: studs en todos los centros de celda.
  bool fitsBaseplateStuds() =>
      _receptaclesWhere((a, b) => (origin.x + a).isOdd && (origin.z + b).isOdd);

  bool _receptaclesWhere(bool Function(int a, int b) test) {
    for (var a = 1; a < spanX * 2; a++) {
      for (var b = 1; b < spanZ * 2; b++) {
        if (a.isOdd == b.isOdd && test(a, b)) return true;
      }
    }
    return false;
  }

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
