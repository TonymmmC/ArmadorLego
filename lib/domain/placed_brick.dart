import 'brick_catalog.dart';
import 'connectors.dart';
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

  /// True si esta pieza llena el hueco de `host`: es una hoja o un vidrio de
  /// ese marco y esta toda dentro de su caja.
  bool nestsIn(PlacedBrick host) =>
      type.fillsOpeningOf.contains(host.type.id) &&
      host.bounds.contains(bounds);

  /// True si las dos piezas ocupan el mismo espacio. Una hoja o un vidrio
  /// dentro de su marco no cuenta.
  bool collidesWith(PlacedBrick other) =>
      bounds.intersects(other.bounds) &&
      !nestsIn(other) &&
      !other.nestsIn(this);

  /// Studs de arriba en medios studs de mundo, ya rotados.
  ///
  /// Un cuarto de vuelta lleva (p, q) de una base w x d a (2d - q, p) en la
  /// base d x w. Es el mismo giro de `DragGroup`.
  Set<HalfStudPoint> get worldStudPoints =>
      _studPointsCache[this] ??= _computeWorldStudPoints();

  /// Las piezas son inmutables: el calculo se guarda por instancia. Las
  /// calles tienen cientos de studs y el encaje los consulta en cada paso.
  static final Expando<Set<HalfStudPoint>> _studPointsCache = Expando();

  Set<HalfStudPoint> _computeWorldStudPoints() {
    var points = type.topStudPoints;
    var depth = type.depth;
    var width = type.width;
    for (var turn = 0; turn < quarterTurns; turn++) {
      points = [for (final (p, q) in points) (2 * depth - q, p)];
      (width, depth) = (depth, width);
    }
    return {for (final (p, q) in points) (origin.x + p, origin.z + q)};
  }

  /// Studs de arriba como conectores.
  List<Connector> get upStuds => [
        for (final (x, z) in worldStudPoints)
          Connector(ConnectorKind.stud, GridPos(x, top, z), Facing.up),
      ];

  /// Studs de las caras laterales (piezas SNOT), ya girados.
  ///
  /// El punto cae sobre el limite de la pieza, en el centro de la celda.
  List<Connector> get sideStuds {
    final result = <Connector>[];
    for (final stud in type.sideStuds) {
      var (i, j) = stud.cell;
      var width = type.width;
      var depth = type.depth;
      // Punto local sobre la cara, en medios studs.
      var p = switch (stud.facing) {
        Facing.east => 2 * width,
        Facing.west => 0,
        _ => 2 * i + 1,
      };
      var q = switch (stud.facing) {
        Facing.south => 2 * depth,
        Facing.north => 0,
        _ => 2 * j + 1,
      };
      for (var turn = 0; turn < quarterTurns; turn++) {
        (p, q) = (2 * depth - q, p);
        (width, depth) = (depth, width);
      }
      result.add(Connector(
        ConnectorKind.stud,
        GridPos(origin.x + p, origin.y + stud.row, origin.z + q),
        stud.facing.rotated(quarterTurns),
      ));
    }
    return result;
  }

  /// Hueco de la base que recibe `stud`, o null si esta pieza no tiene uno
  /// ahi. Las piezas del catalogo solo reciben studs por abajo.
  Connector? socketFor(Connector stud) {
    if (stud.facing != Facing.up || stud.position.y != origin.y) return null;
    if (!receivesStudAt((stud.position.x, stud.position.z))) return null;
    return Connector(ConnectorKind.socket, stud.position, Facing.down);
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

  /// True si un stud de `lower` entra en la base de esta pieza.
  bool plugsOnto(PlacedBrick lower) =>
      origin.y == lower.top && lower.worldStudPoints.any(receivesStudAt);

  /// True si algun conector de `other` encaja con uno de esta pieza.
  bool matesWith(PlacedBrick other) =>
      other.upStuds.any((stud) => socketFor(stud)?.mates(stud) ?? false) ||
      other.sideStuds.any((stud) => socketFor(stud)?.mates(stud) ?? false);

  /// Los cuatro studs que apretarian el anillo de una pieza redonda 1x1:
  /// las esquinas de su celda. Sobre piezas alineadas, la pieza va corrida
  /// medio stud; sobre piezas ya corridas, va alineada. Vacio si la pieza
  /// no calza entre studs.
  Set<HalfStudPoint> get gripPoints {
    if (!type.gripsBetweenStuds) return const {};
    final cx = origin.x + 1;
    final cz = origin.z + 1;
    return {
      (cx - 1, cz - 1), (cx + 1, cz - 1),
      (cx - 1, cz + 1), (cx + 1, cz + 1),
    };
  }

  /// True si esta pieza se apoya en studs de `lower`: entra en uno, o
  /// `lower` aporta alguno de los cuatro que la aprietan. Sirve para
  /// levantar pilas; si el apriete esta completo lo decide `Assembly`.
  bool restsOnStudsOf(PlacedBrick lower) {
    if (plugsOnto(lower)) return true;
    if (origin.y != lower.top) return false;
    if (rollsOn(lower)) return true;
    final grip = gripPoints;
    return grip.isNotEmpty && lower.worldStudPoints.any(grip.contains);
  }

  /// True si es una pieza con ruedas apoyada sobre la cara plana de `lower`.
  bool rollsOn(PlacedBrick lower) =>
      type.rolls && origin.y == lower.top && bounds.overlapsXZ(lower.bounds);

  /// True si encaja en la placa base: un stud en su base, o cuatro studs
  /// alrededor de su anillo. Los studs de la placa caen en coordenadas impares.
  bool fitsBaseplateStuds() {
    if (type.rolls) return true;
    final grip = gripPoints;
    if (grip.isNotEmpty && grip.every((p) => p.$1.isOdd && p.$2.isOdd)) {
      return true;
    }
    return _receptaclesWhere(
        (a, b) => (origin.x + a).isOdd && (origin.z + b).isOdd);
  }

  bool _receptaclesWhere(bool Function(int a, int b) test) {
    for (var a = 1; a < spanX * 2; a++) {
      for (var b = 1; b < spanZ * 2; b++) {
        if (a.isOdd == b.isOdd && test(a, b)) return true;
      }
    }
    return false;
  }

  PlacedBrick movedTo(GridPos newOrigin) => _copy(origin: newOrigin);

  PlacedBrick withColor(BrickColor newColor) => _copy(color: newColor);

  PlacedBrick rotatedQuarter() =>
      _copy(quarterTurns: (quarterTurns + 1) % 4);

  PlacedBrick _copy({GridPos? origin, int? quarterTurns, BrickColor? color}) =>
      PlacedBrick(
        id: id,
        type: type,
        color: color ?? this.color,
        origin: origin ?? this.origin,
        quarterTurns: quarterTurns ?? this.quarterTurns,
      );
}
