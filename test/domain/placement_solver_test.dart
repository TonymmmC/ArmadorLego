import 'package:brick_assembler/domain/assembly.dart';
import 'package:brick_assembler/domain/brick_catalog.dart';
import 'package:brick_assembler/domain/drag_group.dart';
import 'package:brick_assembler/domain/grid.dart';
import 'package:brick_assembler/domain/placed_brick.dart';
import 'package:brick_assembler/domain/placement_solver.dart';
import 'package:flutter_test/flutter_test.dart';

// Coordenadas x/z en medios studs: 2 = un stud.
const _baseplate = GridBox(GridPos(-16, 0, -16), GridPos(16, 0, 16));

PlacedBrick _brick(int id, GridPos origin, {BrickType? type}) => PlacedBrick(
      id: id,
      type: type ?? BrickCatalog.brick2x2,
      color: BrickPalette.red,
      origin: origin,
    );

DragGroup _single(PlacedBrick brick) =>
    DragGroup(anchorId: brick.id, members: [brick]);

void main() {
  late Assembly assembly;
  late PlacementSolver solver;

  setUp(() {
    assembly = Assembly(baseplate: _baseplate);
    solver = PlacementSolver(assembly);
  });

  void place(PlacedBrick brick) =>
      assembly.apply(BuildEdit(added: [brick]));

  test('un ladrillo suelto en el aire cae hasta la placa base', () {
    final result = solver.solve(
      _single(_brick(1, GridPos.zero)),
      const GridPos(4, 9, 4),
    );
    expect(result.isValid, isTrue);
    expect(result.group.anchor.origin, const GridPos(4, 0, 4));
  });

  test('sobre otro ladrillo encaja en sus studs, tres plates arriba', () {
    place(_brick(1, GridPos.zero));
    final result = solver.solve(
      _single(_brick(2, const GridPos(10, 0, 10))),
      const GridPos(2, 0, 2),
    );
    expect(result.isValid, isTrue);
    expect(result.group.anchor.origin, const GridPos(2, 3, 2));
  });

  test('fuera de la placa base es invalido', () {
    final result = solver.solve(
      _single(_brick(1, GridPos.zero)),
      const GridPos(14, 0, 0),
    );
    expect(result.isValid, isFalse);
  });

  test('corrido medio stud en un solo eje no encaja en la placa base', () {
    final result = solver.solve(
      _single(_brick(1, GridPos.zero)),
      const GridPos(1, 0, 0),
    );
    expect(result.isValid, isFalse);
  });

  test('stackFrom levanta la pieza y todo lo encajado encima', () {
    place(_brick(1, GridPos.zero));
    place(_brick(2, const GridPos(2, 3, 2)));
    place(_brick(3, const GridPos(4, 6, 4)));
    place(_brick(4, const GridPos(10, 0, 10)));
    expect(assembly.stackFrom(1), {1, 2, 3});
    expect(assembly.stackFrom(2), {2, 3});
  });

  test('un grupo arrastrado ignora sus propias piezas al chocar', () {
    place(_brick(1, GridPos.zero));
    place(_brick(2, const GridPos(0, 3, 0)));
    final members = [assembly.brickById(1)!, assembly.brickById(2)!];
    final group = DragGroup(anchorId: 1, members: members);
    final result = solver.solve(group, const GridPos(8, 0, 8));
    expect(result.isValid, isTrue);
    expect(result.group.members.last.origin, const GridPos(8, 3, 8));
  });

  test('rotar un 2x4 intercambia su huella y se mantiene en el grid', () {
    final brick = _brick(1, GridPos.zero, type: BrickCatalog.brick2x4);
    final rotated = _single(brick).rotatedQuarter().anchor;
    expect(rotated.spanX, 2);
    expect(rotated.spanZ, 4);
    expect(rotated.quarterTurns, 1);
    expect(rotated.origin.x.isEven && rotated.origin.z.isEven, isTrue);
  });

  test('cuatro rotaciones devuelven el grupo a su lugar', () {
    final brick =
        _brick(1, const GridPos(2, 0, 4), type: BrickCatalog.brick2x4);
    var group = _single(brick);
    for (var i = 0; i < 4; i++) {
      group = group.rotatedQuarter();
    }
    expect(group.anchor.origin, brick.origin);
    expect(group.anchor.quarterTurns, 0);
  });

  test('solveFirstValid prefiere el encaje alineado a celdas', () {
    final result = solver.solveFirstValid(
      _single(_brick(1, GridPos.zero)),
      const [GridPos(4, 0, 4), GridPos(5, 0, 5)],
    );
    expect(result.group.anchor.origin, const GridPos(4, 0, 4));
  });
}
