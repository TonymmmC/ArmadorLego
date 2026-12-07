import 'package:brick_assembler/domain/assembly.dart';
import 'package:brick_assembler/domain/brick_catalog.dart';
import 'package:brick_assembler/domain/connectors.dart';
import 'package:brick_assembler/domain/drag_group.dart';
import 'package:brick_assembler/domain/grid.dart';
import 'package:brick_assembler/domain/placed_brick.dart';
import 'package:brick_assembler/domain/placement_solver.dart';
import 'package:flutter_test/flutter_test.dart';

PlacedBrick _brick(int id, String part, GridPos origin, {int turns = 0}) =>
    PlacedBrick(
      id: id,
      type: BrickCatalog.byId(part),
      color: BrickPalette.red,
      origin: origin,
      quarterTurns: turns,
    );

DragGroup _single(PlacedBrick b) => DragGroup(anchorId: b.id, members: [b]);

void main() {
  group('conectores', () {
    test('encajan con tipo opuesto, cara opuesta y mismo punto', () {
      const p = GridPos(1, 3, 1);
      const stud = Connector(ConnectorKind.stud, p, Facing.up);
      const socket = Connector(ConnectorKind.socket, p, Facing.down);
      expect(stud.mates(socket), isTrue);
      expect(socket.mates(stud), isTrue);
    });

    test('no encajan con el mismo tipo, la misma cara u otro punto', () {
      const p = GridPos(1, 3, 1);
      const stud = Connector(ConnectorKind.stud, p, Facing.up);
      expect(stud.mates(stud), isFalse);
      expect(
          stud.mates(const Connector(ConnectorKind.socket, p, Facing.up)),
          isFalse);
      expect(
          stud.mates(const Connector(
              ConnectorKind.socket, GridPos(3, 3, 1), Facing.down)),
          isFalse);
      expect(
          stud.mates(const Connector(
              ConnectorKind.socket, GridPos(1, 2, 1), Facing.down)),
          isFalse);
    });

    test('un stud lateral solo encaja con un hueco que lo mira de frente', () {
      const p = GridPos(1, 1, 2);
      const stud = Connector(ConnectorKind.stud, p, Facing.south);
      expect(stud.mates(const Connector(ConnectorKind.socket, p, Facing.north)),
          isTrue);
      expect(stud.mates(const Connector(ConnectorKind.socket, p, Facing.down)),
          isFalse);
    });

    test('los giros llevan cada cara a la siguiente', () {
      expect(Facing.south.rotated(1), Facing.west);
      expect(Facing.east.rotated(1), Facing.south);
      expect(Facing.south.rotated(4), Facing.south);
      expect(Facing.up.rotated(3), Facing.up);
    });

    test('equivalen al encaje por studs de arriba', () {
      final base = _brick(1, '3003', GridPos.zero);
      final on = _brick(2, '3022', const GridPos(0, 3, 0));
      final shifted = _brick(3, '3022', const GridPos(2, 3, 2));
      final apart = _brick(4, '3022', const GridPos(8, 3, 8));
      final wrongLevel = _brick(5, '3022', const GridPos(0, 4, 0));
      for (final candidate in [on, shifted, apart, wrongLevel]) {
        expect(candidate.matesWith(base), candidate.plugsOnto(base),
            reason: '${candidate.id}');
      }
      expect(on.matesWith(base), isTrue);
      expect(apart.matesWith(base), isFalse);
    });

    test('un stud de arriba mira hacia arriba, en la cara superior', () {
      final studs = _brick(1, '3004', GridPos.zero).upStuds;
      expect(studs.length, 2);
      expect(studs.every((s) => s.facing == Facing.up), isTrue);
      expect(studs.every((s) => s.position.y == 3), isTrue);
    });
  });

  group('studs laterales', () {
    test('el 1x1 con stud lateral tiene uno en la cara sur', () {
      final studs = _brick(1, '87087', const GridPos(4, 0, 6)).sideStuds;
      expect(studs.length, 1);
      expect(studs.single.facing, Facing.south);
      // Centro de la celda en x, limite sur de la huella en z, segunda fila.
      expect(studs.single.position, const GridPos(5, 1, 8));
    });

    test('el 1x4 tiene cuatro studs en una cara y giran con la pieza', () {
      final studs = _brick(1, '30414', GridPos.zero).sideStuds;
      expect(studs.map((s) => s.position.x), [1, 3, 5, 7]);
      expect(studs.every((s) => s.position.z == 2), isTrue);

      // Un cuarto de vuelta: la cara sur pasa a mirar al oeste.
      final turned = _brick(1, '30414', GridPos.zero, turns: 1).sideStuds;
      expect(turned.every((s) => s.facing == Facing.west), isTrue);
      expect(turned.map((s) => s.position.z), [1, 3, 5, 7]);
      expect(turned.every((s) => s.position.x == 0), isTrue);
    });

    test('las piezas sin studs laterales no declaran ninguno', () {
      expect(_brick(1, '3003', GridPos.zero).sideStuds, isEmpty);
    });
  });

  group('colgar bajo una pieza elevada', () {
    late Assembly assembly;
    late PlacementSolver solver;
    const base = GridBox(GridPos(-32, 0, -32), GridPos(32, 0, 32));

    setUp(() {
      assembly = Assembly(baseplate: base);
      solver = PlacementSolver(assembly);
    });

    // Techo: plate 2x4 sobre cuatro columnas de 1x1 en las esquinas.
    void roof() {
      assembly.apply(BuildEdit(added: [
        _brick(1, '3005', const GridPos(0, 0, 0)),
        _brick(2, '3005', const GridPos(6, 0, 0)),
        _brick(3, '3005', const GridPos(0, 0, 2)),
        _brick(4, '3005', const GridPos(6, 0, 2)),
        _brick(5, '3020', const GridPos(0, 3, 0)),
      ]));
    }

    test('el destino exacto bajo el techo es valido y no cae al suelo', () {
      roof();
      // Lampara 1x2 bajo el centro del techo: su cara de arriba toca el
      // techo, que descansa sobre las columnas, a 3 plates del suelo.
      final lamp = _brick(9, '3023', GridPos.zero);
      final hung = solver.solveExact(_single(lamp), const GridPos(2, 2, 0));
      expect(hung.isValid, isTrue);
      expect(hung.group.anchor.origin, const GridPos(2, 2, 0));
    });

    test('el solver normal respeta una pieza ya encajada bajo el techo', () {
      roof();
      final lamp = _brick(9, '3023', GridPos.zero);
      final kept = solver.solve(_single(lamp), const GridPos(2, 2, 0));
      expect(kept.isValid, isTrue);
      expect(kept.group.anchor.origin.y, 2);
      // Fuera de la huella del techo no hay encaje y cae al suelo.
      final dropped = solver.solve(_single(lamp), const GridPos(20, 2, 0));
      expect(dropped.group.anchor.origin.y, 0);
    });

    test('no cuelga si choca o no toca studs', () {
      roof();
      final colliding =
          solver.solveExact(_single(_brick(9, '3023', GridPos.zero)),
              const GridPos(2, 1, 0));
      expect(colliding.isValid, isFalse);
      final far = solver.solveExact(
          _single(_brick(9, '3023', GridPos.zero)), const GridPos(20, 2, 0));
      expect(far.isValid, isFalse);
    });

    test('solveFirstValid prueba los destinos exactos primero', () {
      roof();
      final result = solver.solveFirstValid(
        _single(_brick(9, '3023', GridPos.zero)),
        [const GridPos(2, 0, 0)],
        exact: [const GridPos(2, 2, 0)],
      );
      expect(result.isValid, isTrue);
      expect(result.group.anchor.origin.y, 2);
      // Sin destino exacto valido queda el encaje normal.
      final fallback = solver.solveFirstValid(
        _single(_brick(9, '3023', GridPos.zero)),
        [const GridPos(20, 0, 0)],
        exact: [const GridPos(20, 5, 0)],
      );
      expect(fallback.group.anchor.origin, const GridPos(20, 0, 0));
    });

    test('levantar el techo se lleva lo que cuelga solo de el', () {
      roof();
      final hanging = _brick(9, '3023', const GridPos(2, 2, 0));
      assembly.apply(BuildEdit(added: [hanging]));
      expect(assembly.stackFrom(5), {5, 9});
    });

    test('lo colgado que tambien se apoya abajo no sube con el techo', () {
      roof();
      // Pieza bajo el techo y sobre otra pieza apoyada en la placa base.
      final hanging = _brick(9, '3023', const GridPos(2, 2, 0));
      final support = _brick(10, '3022', const GridPos(2, 1, 0));
      final under = _brick(11, '3022', const GridPos(2, 0, 0));
      assembly.apply(BuildEdit(added: [under, support, hanging]));
      expect(assembly.stackFrom(5), {5});
    });
  });
}
