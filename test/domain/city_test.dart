import 'dart:io';

import 'package:brick_assembler/application/assembly_controller.dart';
import 'package:brick_assembler/domain/assembly.dart';
import 'package:brick_assembler/domain/brick_catalog.dart';
import 'package:brick_assembler/domain/build_codec.dart';
import 'package:brick_assembler/domain/drag_group.dart';
import 'package:brick_assembler/domain/grid.dart';
import 'package:brick_assembler/domain/placed_brick.dart';
import 'package:brick_assembler/domain/placement_solver.dart';
import 'package:flutter_test/flutter_test.dart';

PlacedBrick _brick(int id, String partId, GridPos origin, {int turns = 0}) =>
    PlacedBrick(
      id: id,
      type: BrickCatalog.byId(partId),
      color: BrickPalette.red,
      origin: origin,
      quarterTurns: turns,
    );

void main() {
  group('catalogo', () {
    test('cada pieza tiene su malla y los ids no se repiten', () {
      final ids = <String>{};
      for (final type in BrickCatalog.all) {
        expect(ids.add(type.id), isTrue, reason: 'id repetido ${type.id}');
        expect(File(type.meshAsset).existsSync(), isTrue,
            reason: 'falta ${type.meshAsset}');
      }
      expect(File('assets/parts/3867.glb').existsSync(), isTrue);
    });

    test('las calles miden 32x32 y tienen studs solo en las aceras', () {
      expect(BrickCatalog.byId('44336').topStuds.length, 384);
      expect(BrickCatalog.byId('44342').topStuds.length, 501);
      expect(BrickCatalog.byId('611').topStuds.length, 256);
      expect(BrickCatalog.byId('612').topStuds.length, 384);
      for (final id in ['44336', '44342', '611', '612']) {
        final type = BrickCatalog.byId(id);
        expect((type.width, type.depth, type.heightPlates), (32, 32, 1));
        expect(type.category, BrickCategory.city);
      }
      // Calle recta: asfalto liso en el centro.
      final straight = BrickCatalog.byId('44336').topStuds.toSet();
      expect(straight.contains((2, 10)), isTrue);
      expect(straight.contains((16, 10)), isFalse);
    });

    test('las categorias nuevas tienen piezas', () {
      for (final category in [
        BrickCategory.city,
        BrickCategory.vehicles,
        BrickCategory.lateral,
      ]) {
        expect(BrickCatalog.inCategory(category), isNotEmpty);
      }
    });
  });

  group('calle y vehiculo', () {
    late Assembly assembly;
    late PlacementSolver solver;
    const base = GridBox(GridPos(-32, 0, -32), GridPos(32, 0, 32));

    setUp(() {
      assembly = Assembly(baseplate: base);
      solver = PlacementSolver(assembly);
    });

    PlacedBrick road() => _brick(1, '44336', const GridPos(-32, 0, -32));

    test('la calle encaja en la placa base', () {
      expect(assembly.fitsBaseplate(road()), isTrue);
      expect(assembly.isConnected(road(), {1}), isTrue);
    });

    test('un ladrillo encaja en la acera y no en el asfalto', () {
      assembly.apply(BuildEdit(added: [road()]));
      PlacedBrick at(int cellX) => _brick(
          2, '3003', GridPos(-32 + cellX * 2, 1, 0));
      expect(assembly.isConnected(at(1), {2}), isTrue);
      expect(assembly.isConnected(at(14), {2}), isFalse);
    });

    test('el solver baja un ladrillo hasta la acera, un plate arriba', () {
      assembly.apply(BuildEdit(added: [road()]));
      final brick = _brick(2, '3003', GridPos.zero);
      final result = solver.solve(
        DragGroup(anchorId: 2, members: [brick]),
        const GridPos(-28, 5, 0),
      );
      expect(result.isValid, isTrue);
      expect(result.group.anchor.origin.y, 1);
    });

    test('el chasis rueda sobre la placa base', () {
      final car = _brick(1, 'chasis-4600', const GridPos(0, 0, 0));
      expect(assembly.isConnected(car, {1}), isTrue);
    });

    test('el chasis rueda sobre el asfalto liso', () {
      assembly.apply(BuildEdit(added: [road()]));
      final result = solver.solve(
        DragGroup(
            anchorId: 2,
            members: [_brick(2, 'chasis-4600', GridPos.zero)]),
        const GridPos(0, 6, 0),
      );
      expect(result.isValid, isTrue);
      expect(result.group.anchor.origin.y, 1);
    });

    test('levantar la calle levanta el chasis que rueda encima', () {
      assembly.apply(BuildEdit(added: [
        road(),
        _brick(2, 'chasis-4600', const GridPos(0, 1, 0)),
      ]));
      expect(assembly.stackFrom(1), {1, 2});
    });

    test('el guardabarros encaja sobre el chasis', () {
      final car = _brick(1, 'chasis-4600', const GridPos(0, 0, 0));
      assembly.apply(BuildEdit(added: [car]));
      final fender = _brick(2, '3788', const GridPos(-2, 3, 0));
      expect(assembly.collides(fender, {2}), isFalse);
      expect(assembly.isConnected(fender, {2}), isTrue);
      final windscreen = _brick(3, '3823', const GridPos(-2, 5, 0));
      assembly.apply(BuildEdit(added: [fender]));
      expect(assembly.isConnected(windscreen, {3}), isTrue);
    });
  });

  group('placa base', () {
    test('48 guarda y lee el tamano en el JSON', () {
      final json = BuildCodec.encode(
          [_brick(1, '3003', const GridPos(40, 0, 40))],
          base: const BaseSpec(48, 48, BrickPalette.green));
      expect(json, contains('"base":48'));
      expect(BuildCodec.readBase(json).width, 48);
      expect(
          BuildCodec.decode(json, baseplate: BasePlates.box(48)).single.origin,
          const GridPos(40, 0, 40));
    });

    test('sin campo base el tamano es 32', () {
      expect(BuildCodec.readBase('{"version":1,"bricks":[]}'), BaseSpec.standard);
      expect(BuildCodec.encode(const []), isNot(contains('base')));
    });

    test('un tamano desconocido se rechaza', () {
      expect(
          () => BuildCodec.readBase('{"version":1,"base":50,"bricks":[]}'),
          throwsA(isA<BuildFormatException>()));
    });

    test('una pieza en el borde de 48 no cabe en 32', () {
      final json = BuildCodec.encode(
          [_brick(1, '3003', const GridPos(40, 0, 40))],
          base: const BaseSpec(48, 48, BrickPalette.green));
      expect(() => BuildCodec.decode(json, baseplate: BasePlates.box(32)),
          throwsA(isA<BuildFormatException>()));
    });

    test('cargar un modelo de 48 cambia la base y vacia el historial', () {
      final controller = AssemblyController();
      controller.loadJson(BuildCodec.encode(
          [_brick(1, '3003', const GridPos(40, 0, 40))],
          base: const BaseSpec(48, 48, BrickPalette.green)));
      expect(controller.baseSize, 48);
      expect(controller.assembly.baseplate.max, const GridPos(48, 0, 48));
      expect(controller.canUndo, isFalse);
      expect(controller.assembly.brickCount, 1);
    });

    test('achicar la base con piezas fuera no cambia nada y no borra', () {
      final controller = AssemblyController();
      controller.setBaseWidth(48);
      controller.setBaseDepth(48);
      controller.loadJson(
        BuildCodec.encode([
          _brick(1, '3003', const GridPos(0, 0, 0)),
          _brick(2, '3003', const GridPos(40, 0, 40)),
        ], base: const BaseSpec(48, 48, BrickPalette.green)),
      );
      expect(controller.setBaseWidth(32), isFalse);
      expect(controller.setBaseDepth(32), isFalse);
      expect(controller.base.width, 48);
      expect(controller.assembly.brickCount, 2);
      expect(controller.minBaseWidth, 48);
    });

    test('achicar hasta donde llegan las piezas si se puede', () {
      final controller = AssemblyController();
      controller.loadJson(BuildCodec.encode(
          [_brick(1, '3003', const GridPos(0, 0, 0))]));
      expect(controller.minBaseWidth, 8);
      expect(controller.setBaseWidth(8), isTrue);
      expect(controller.setBaseDepth(16), isTrue);
      expect(controller.base.width, 8);
      expect(controller.base.depth, 16);
      expect(controller.assembly.baseplate.max, const GridPos(8, 0, 16));
      expect(controller.assembly.brickCount, 1);
    });

    test('crecer la base conserva las piezas', () {
      final controller = AssemblyController();
      controller.loadJson(BuildCodec.encode(
          [_brick(1, '3003', const GridPos(0, 0, 0))]));
      controller.setBaseWidth(48);
      controller.setBaseDepth(48);
      expect(controller.assembly.brickCount, 1);
    });
  });
}
