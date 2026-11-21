import 'package:brick_assembler/domain/assembly.dart';
import 'package:brick_assembler/domain/brick_catalog.dart';
import 'package:brick_assembler/domain/drag_group.dart';
import 'package:brick_assembler/domain/grid.dart';
import 'package:brick_assembler/domain/placed_brick.dart';
import 'package:brick_assembler/domain/placement_solver.dart';
import 'package:flutter_test/flutter_test.dart';

const _tile = BrickType(
  id: 'tile', name: 'Tile 2x2', width: 2, depth: 2, heightPlates: 1,
  category: BrickCategory.tiles, shape: BrickShape.tile, studCells: [],
);

/// Pendiente 2x2 con studs solo en la fila trasera (j = 0).
const _slope = BrickType(
  id: 'slope', name: 'Pendiente 2x2', width: 2, depth: 2, heightPlates: 3,
  category: BrickCategory.slopes, shape: BrickShape.slope,
  studCells: [(0, 0), (1, 0)],
);

PlacedBrick _at(int id, BrickType type, GridPos origin, {int turns = 0}) =>
    PlacedBrick(
      id: id, type: type, color: BrickPalette.white,
      origin: origin, quarterTurns: turns,
    );

void main() {
  late Assembly assembly;
  late PlacementSolver solver;

  setUp(() {
    assembly = Assembly(
      baseplate: const GridBox(GridPos(-8, 0, -8), GridPos(8, 0, 8)),
    );
    solver = PlacementSolver(assembly);
  });

  Placement drop(PlacedBrick brick, GridPos target) =>
      solver.solve(DragGroup(anchorId: brick.id, members: [brick]), target);

  test('sobre un tile no encaja nada: no tiene studs', () {
    assembly.apply(BuildEdit(added: [_at(1, _tile, GridPos.zero)]));
    final result = drop(_at(2, BrickCatalog.brick2x2, GridPos.zero),
        const GridPos(0, 1, 0));
    expect(result.isValid, isFalse);
  });

  test('una pendiente solo encaja en su fila de studs', () {
    assembly.apply(BuildEdit(added: [_at(1, _slope, GridPos.zero)]));
    final onStuds = drop(_at(2, BrickCatalog.brick1x2, const GridPos(5, 0, 5)),
        const GridPos(0, 3, 0));
    final onSlopeFace = drop(
        _at(3, BrickCatalog.brick1x2, const GridPos(5, 0, 5)),
        const GridPos(0, 3, 1));
    expect(onStuds.isValid, isTrue);
    expect(onSlopeFace.isValid, isFalse);
  });

  test('las celdas con stud giran con la pieza', () {
    final rotated = _at(1, _slope, GridPos.zero, turns: 1);
    expect(rotated.worldStudCells, {(1, 0), (1, 1)});
  });

  test('un ladrillo normal tiene stud en toda su huella', () {
    final brick = _at(1, BrickCatalog.brick2x4, const GridPos(2, 0, 3));
    expect(brick.worldStudCells.length, 8);
    expect(brick.worldStudCells, contains((5, 4)));
  });
}
