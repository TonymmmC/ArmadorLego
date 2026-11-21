import 'grid.dart';
import 'placed_brick.dart';

/// Piezas que se arrastran juntas. El ancla es la pieza tomada con el mouse.
final class DragGroup {
  DragGroup({required this.anchorId, required this.members})
      : assert(members.any((brick) => brick.id == anchorId));

  final BrickId anchorId;
  final List<PlacedBrick> members;

  PlacedBrick get anchor => members.firstWhere((b) => b.id == anchorId);

  Set<BrickId> get ids => {for (final brick in members) brick.id};

  int get lowestLevel =>
      members.map((brick) => brick.origin.y).reduce((a, b) => a < b ? a : b);

  DragGroup translated(GridPos delta) => DragGroup(
        anchorId: anchorId,
        members: [
          for (final brick in members) brick.movedTo(brick.origin + delta),
        ],
      );

  /// Gira el grupo 90 grados sobre el centro aproximado del ancla.
  ///
  /// El pivote cae en un punto par del grid de medios studs, asi el giro
  /// conserva la paridad: (x, z) -> (px - (z - pz), pz + (x - px)).
  DragGroup rotatedQuarter() {
    final pivotX = anchor.origin.x + 2 * (anchor.spanX ~/ 2);
    final pivotZ = anchor.origin.z + 2 * (anchor.spanZ ~/ 2);
    return DragGroup(
      anchorId: anchorId,
      members: [
        for (final brick in members) _rotateAround(brick, pivotX, pivotZ),
      ],
    );
  }

  static PlacedBrick _rotateAround(PlacedBrick brick, int px, int pz) {
    final box = brick.bounds;
    final newOrigin = GridPos(
      px - (box.max.z - pz),
      brick.origin.y,
      pz + (box.min.x - px),
    );
    return brick.rotatedQuarter().movedTo(newOrigin);
  }
}
