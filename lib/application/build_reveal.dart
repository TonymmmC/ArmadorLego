import '../domain/placed_brick.dart';

/// Armado progresivo de una construccion ya cargada: las piezas aparecen de
/// abajo hacia arriba, una capa tras otra. La construccion completa ya esta
/// en el ensamble; esto solo decide cuales se ven.
final class BuildReveal {
  BuildReveal(Iterable<PlacedBrick> bricks, {required this.piecesPerSecond})
      : _order = orderOf(bricks) {
    _rank = {for (var i = 0; i < _order.length; i++) _order[i]: i};
  }

  /// Orden de aparicion: por altura, y dentro de cada capa por fila y columna.
  static List<BrickId> orderOf(Iterable<PlacedBrick> bricks) {
    final sorted = bricks.toList()
      ..sort((a, b) {
        final byY = a.origin.y.compareTo(b.origin.y);
        if (byY != 0) return byY;
        final byZ = a.origin.z.compareTo(b.origin.z);
        if (byZ != 0) return byZ;
        final byX = a.origin.x.compareTo(b.origin.x);
        return byX != 0 ? byX : a.id.compareTo(b.id);
      });
    return [for (final brick in sorted) brick.id];
  }

  /// Piezas por segundo.
  final double piecesPerSecond;

  final List<BrickId> _order;
  late final Map<BrickId, int> _rank;
  double _progress = 0;

  int get total => _order.length;

  /// Cantidad de piezas ya visibles.
  int get revealed => _progress.floor().clamp(0, total);

  bool get done => revealed >= total;

  /// Duracion total en segundos.
  double get seconds => total / piecesPerSecond;

  bool contains(BrickId id) {
    final rank = _rank[id];
    return rank != null && rank < revealed;
  }

  /// Avanza `dt` segundos. Devuelve las piezas que aparecen ahora, en orden.
  List<BrickId> advance(double dt) {
    final before = revealed;
    _progress += dt * piecesPerSecond;
    return _order.sublist(before, revealed);
  }

  /// Muestra todo de una vez.
  void skip() => _progress = total.toDouble();
}
