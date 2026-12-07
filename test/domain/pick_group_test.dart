import 'package:brick_assembler/application/assembly_controller.dart';
import 'package:brick_assembler/domain/brick_catalog.dart';
import 'package:brick_assembler/domain/build_codec.dart';
import 'package:brick_assembler/domain/grid.dart';
import 'package:brick_assembler/domain/placed_brick.dart';
import 'package:flutter_test/flutter_test.dart';

PlacedBrick _b(int id, String part, int x, int y, int z) => PlacedBrick(
      id: id,
      type: BrickCatalog.byId(part),
      color: BrickPalette.red,
      origin: GridPos(x, y, z),
    );

AssemblyController _load(List<PlacedBrick> bricks) =>
    AssemblyController()..loadJson(BuildCodec.encode(bricks));

/// Id de la pieza cuyo origen es (x, y): los ids se reasignan al cargar.
BrickId _at(AssemblyController c, int x, int y) => c.assembly.bricks
    .firstWhere((b) => b.origin.x == x && b.origin.y == y)
    .id;

Set<BrickId> _ids(AssemblyController c, List<(int, int)> cells) =>
    {for (final (x, y) in cells) _at(c, x, y)};

void main() {
  group('pila normal apoyada', () {
    AssemblyController stack() => _load([
          _b(1, '3003', 0, 0, 0),
          _b(2, '3003', 0, 3, 0),
          _b(3, '3003', 0, 6, 0),
        ]);

    test('la del medio lleva ella y lo que tiene encima', () {
      final c = stack();
      expect(c.assembly.stackFrom(_at(c, 0, 3)), _ids(c, [(0, 3), (0, 6)]));
    });

    test('la de arriba va sola', () {
      final c = stack();
      expect(c.assembly.stackFrom(_at(c, 0, 6)), _ids(c, [(0, 6)]));
    });

    test('la de abajo lleva toda la pila', () {
      final c = stack();
      expect(c.assembly.stackFrom(_at(c, 0, 0)).length, 3);
    });
  });

  group('piezas colgantes', () {
    // Torre de tres ladrillos con un 2x4 encima. Bajo el 2x4, junto a la
    // torre, cuelga un 2x2 y de ese otro: solo los sostiene el 2x4.
    AssemblyController hanging() => _load([
          _b(1, '3003', 0, 0, 0),
          _b(2, '3003', 0, 3, 0),
          _b(3, '3003', 0, 6, 0),
          _b(4, '3001', 0, 9, 0),
          _b(5, '3003', 4, 6, 0),
          _b(6, '3003', 4, 3, 0),
        ]);

    test('una colgante sola se toma sola', () {
      final c = hanging();
      expect(c.assembly.stackFrom(_at(c, 4, 3)), _ids(c, [(4, 3)]));
    });

    test('una colgante con otra colgando debajo lleva las dos', () {
      final c = hanging();
      expect(
          c.assembly.stackFrom(_at(c, 4, 6)), _ids(c, [(4, 6), (4, 3)]));
    });

    test('nunca lleva la pieza de la que cuelga ni la torre', () {
      final c = hanging();
      final group = c.assembly.stackFrom(_at(c, 4, 6));
      expect(group.contains(_at(c, 0, 9)), isFalse);
      expect(group.contains(_at(c, 0, 0)), isFalse);
    });

    test('tomar la pieza que sostiene lleva lo que cuelga de ella', () {
      final c = hanging();
      expect(c.assembly.stackFrom(_at(c, 0, 9)),
          _ids(c, [(0, 9), (4, 6), (4, 3)]));
    });
  });

  group('pieza puente entre dos torres', () {
    AssemblyController bridge() => _load([
          _b(1, '3003', 0, 0, 0),
          _b(2, '3003', 0, 3, 0),
          _b(3, '3003', 12, 0, 0),
          _b(4, '3003', 12, 3, 0),
          _b(5, '3007', 0, 6, 0),
        ]);

    test('tomar el tope de una torre deja el puente donde esta', () {
      final c = bridge();
      expect(c.assembly.stackFrom(_at(c, 0, 3)), _ids(c, [(0, 3)]));
    });

    test('tomar el puente lo lleva solo', () {
      final c = bridge();
      expect(c.assembly.stackFrom(_at(c, 0, 6)), _ids(c, [(0, 6)]));
    });

    test('la base de una torre no arrastra lo que el puente sostiene', () {
      final c = bridge();
      final group = c.assembly.stackFrom(_at(c, 12, 0));
      expect(group, _ids(c, [(12, 0)]));
      expect(group.contains(_at(c, 0, 6)), isFalse);
    });
  });

  group('atajo de una sola pieza', () {
    test('single devuelve solo la pieza aunque tenga encima', () {
      final c = _load([_b(1, '3003', 0, 0, 0), _b(2, '3003', 0, 3, 0)]);
      expect(c.assembly.stackFrom(_at(c, 0, 0), single: true),
          _ids(c, [(0, 0)]));
    });

    test('beginMove con single toma un solo ladrillo', () {
      final c = _load([_b(1, '3003', 0, 0, 0), _b(2, '3003', 0, 3, 0)]);
      c.beginMove(_at(c, 0, 0), single: true);
      expect(c.drag!.group.members.length, 1);
      c.cancelDrag();
      c.beginMove(_at(c, 0, 0));
      expect(c.drag!.group.members.length, 2);
    });

    test('el grafo se recalcula al cambiar la construccion', () {
      final c = _load([_b(1, '3003', 0, 0, 0), _b(2, '3003', 0, 3, 0)]);
      expect(c.assembly.stackFrom(_at(c, 0, 0)).length, 2);
      c.removeStack(_at(c, 0, 3));
      expect(c.assembly.stackFrom(_at(c, 0, 0)).length, 1);
    });
  });
}
