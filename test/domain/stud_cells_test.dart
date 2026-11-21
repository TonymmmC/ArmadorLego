import 'package:brick_assembler/domain/assembly.dart';
import 'package:brick_assembler/domain/brick_catalog.dart';
import 'package:brick_assembler/domain/drag_group.dart';
import 'package:brick_assembler/domain/grid.dart';
import 'package:brick_assembler/domain/placed_brick.dart';
import 'package:brick_assembler/domain/placement_solver.dart';
import 'package:flutter_test/flutter_test.dart';

// Coordenadas x/z en medios studs: 2 = un stud.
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

/// Cono 2x2 con un unico stud en el centro, entre celdas.
const _cone = BrickType(
  id: 'cone', name: 'Cono 2x2', width: 2, depth: 2, heightPlates: 6,
  category: BrickCategory.round, shape: BrickShape.round,
  studCells: [], extraStudPoints: [(2, 2)],
);

const _cone1x1 = BrickType(
  id: 'cone1', name: 'Cono 1x1', width: 1, depth: 1, heightPlates: 3,
  category: BrickCategory.round, shape: BrickShape.round,
);

/// Hoja con base 1x1 y studs en voladizo.
const _leaf = BrickType(
  id: 'leaf', name: 'Hojas', width: 1, depth: 1, heightPlates: 1,
  category: BrickCategory.nature, shape: BrickShape.plant, studCells: [],
  meshAtOrigin: true, extraStudPoints: [(1, 1), (3, 3)],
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
      baseplate: const GridBox(GridPos(-16, 0, -16), GridPos(16, 0, 16)),
    );
    solver = PlacementSolver(assembly);
  });

  Placement drop(PlacedBrick brick, GridPos target) =>
      solver.solve(DragGroup(anchorId: brick.id, members: [brick]), target);

  void place(PlacedBrick brick) => assembly.apply(BuildEdit(added: [brick]));

  test('sobre un tile no encaja nada: no tiene studs', () {
    place(_at(1, _tile, GridPos.zero));
    final result = drop(_at(2, BrickCatalog.brick2x2, GridPos.zero),
        const GridPos(0, 1, 0));
    expect(result.isValid, isFalse);
  });

  test('una pendiente solo encaja en su fila de studs', () {
    place(_at(1, _slope, GridPos.zero));
    final onStuds = drop(_at(2, BrickCatalog.brick1x2, const GridPos(10, 0, 10)),
        const GridPos(0, 3, 0));
    final onSlopeFace = drop(
        _at(3, BrickCatalog.brick1x2, const GridPos(10, 0, 10)),
        const GridPos(0, 3, 2));
    expect(onStuds.isValid, isTrue);
    expect(onSlopeFace.isValid, isFalse);
  });

  test('los studs giran con la pieza', () {
    final rotated = _at(1, _slope, GridPos.zero, turns: 1);
    expect(rotated.worldStudPoints, {(3, 1), (3, 3)});
  });

  test('un ladrillo normal tiene un stud por celda', () {
    final brick = _at(1, BrickCatalog.brick2x4, const GridPos(4, 0, 6));
    expect(brick.worldStudPoints.length, 8);
    expect(brick.worldStudPoints, contains((11, 9)));
  });

  test('un plate 2x2 encaja centrado en el stud central del cono', () {
    place(_at(1, _cone, GridPos.zero));
    final result = drop(_at(2, BrickCatalog.byId('4032'), const GridPos(10, 0, 10)),
        const GridPos(0, 6, 0));
    expect(result.isValid, isTrue);
  });

  test('un cono 1x1 encaja en el cono 2x2 corrido medio stud', () {
    place(_at(1, _cone, GridPos.zero));
    final aligned = solver.solveFirstValid(
      DragGroup(anchorId: 2, members: [_at(2, _cone1x1, GridPos.zero)]),
      const [GridPos(2, 6, 2), GridPos(1, 6, 1)],
    );
    expect(aligned.isValid, isTrue);
    expect(aligned.group.anchor.origin, const GridPos(1, 6, 1));
  });

  test('una pieza redonda 1x1 calza entre cuatro studs de un 2x2', () {
    place(_at(1, BrickCatalog.byId('4032'), GridPos.zero));
    final round = drop(_at(2, BrickCatalog.byId('4073'), const GridPos(10, 0, 10)),
        const GridPos(1, 1, 1));
    expect(round.isValid, isTrue);
    expect(round.group.anchor.origin, const GridPos(1, 1, 1));
  });

  test('una pieza cuadrada 1x1 no calza entre cuatro studs', () {
    place(_at(1, BrickCatalog.brick2x2, GridPos.zero));
    final square = drop(_at(2, BrickCatalog.byId('3024'), const GridPos(10, 0, 10)),
        const GridPos(1, 3, 1));
    expect(square.isValid, isFalse);
  });

  test('entre dos studs no calza: necesita los cuatro', () {
    place(_at(1, BrickCatalog.brick1x2, GridPos.zero));
    final round = drop(_at(2, BrickCatalog.byId('4073'), const GridPos(10, 0, 10)),
        const GridPos(1, 3, 1));
    expect(round.isValid, isFalse);
  });

  test('una pieza redonda 1x1 calza entre cuatro studs de piezas distintas', () {
    final roundPlate = BrickCatalog.byId('4073');
    place(_at(1, roundPlate, GridPos.zero));
    place(_at(2, roundPlate, const GridPos(2, 0, 0)));
    place(_at(3, roundPlate, const GridPos(0, 0, 2)));
    final threeStuds = drop(_at(9, roundPlate, const GridPos(10, 0, 10)),
        const GridPos(1, 1, 1));
    expect(threeStuds.isValid, isFalse);
    place(_at(4, roundPlate, const GridPos(2, 0, 2)));
    final fourStuds = drop(_at(9, roundPlate, const GridPos(10, 0, 10)),
        const GridPos(1, 1, 1));
    expect(fourStuds.isValid, isTrue);
  });

  test('una pieza redonda 1x1 calza entre cuatro studs de la placa base', () {
    final round = drop(_at(1, BrickCatalog.byId('4073'), GridPos.zero),
        const GridPos(1, 0, 1));
    final square = drop(_at(2, BrickCatalog.byId('3024'), GridPos.zero),
        const GridPos(1, 0, 1));
    expect(round.isValid, isTrue);
    expect(square.isValid, isFalse);
  });

  test('entre cuatro piezas ya corridas medio stud, la de arriba va alineada', () {
    final roundPlate = BrickCatalog.byId('4073');
    for (final (id, x, z) in const [(1, 1, 1), (2, 3, 1), (3, 1, 3), (4, 3, 3)]) {
      place(_at(id, roundPlate, GridPos(x, 0, z)));
    }
    final onTop = drop(_at(9, roundPlate, const GridPos(10, 0, 10)),
        const GridPos(2, 1, 2));
    expect(onTop.isValid, isTrue);
    expect(onTop.group.anchor.origin, const GridPos(2, 1, 2));
  });

  test('levantar una de las cuatro piezas levanta la que esta apretada encima', () {
    final roundPlate = BrickCatalog.byId('4073');
    for (final (id, x, z) in const [(1, 0, 0), (2, 2, 0), (3, 0, 2), (4, 2, 2)]) {
      place(_at(id, roundPlate, GridPos(x, 0, z)));
    }
    place(_at(5, roundPlate, const GridPos(1, 1, 1)));
    expect(assembly.stackFrom(4), {4, 5});
  });

  test('las hojas aceptan piezas en sus studs en voladizo', () {
    place(_at(1, _leaf, GridPos.zero));
    final onOverhang = drop(_at(2, _cone1x1, const GridPos(10, 0, 10)),
        const GridPos(2, 1, 2));
    expect(onOverhang.isValid, isTrue);
  });
}
