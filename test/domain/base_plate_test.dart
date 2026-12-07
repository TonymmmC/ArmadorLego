import 'package:brick_assembler/application/assembly_controller.dart';
import 'package:brick_assembler/domain/assembly.dart';
import 'package:brick_assembler/domain/brick_catalog.dart';
import 'package:brick_assembler/domain/build_codec.dart';
import 'package:brick_assembler/domain/grid.dart';
import 'package:brick_assembler/domain/placed_brick.dart';
import 'package:flutter_test/flutter_test.dart';

PlacedBrick _brick(int id, GridPos origin) => PlacedBrick(
      id: id,
      type: BrickCatalog.byId('3003'),
      color: BrickPalette.red,
      origin: origin,
    );

void main() {
  group('medidas validas', () {
    test('de 8 a 96 en pasos de 8', () {
      for (final ok in [8, 16, 24, 32, 48, 64, 96]) {
        expect(BasePlates.validSide(ok), isTrue, reason: '$ok');
      }
      for (final bad in [0, 4, 12, 40 + 1, 104, 100]) {
        expect(BasePlates.validSide(bad), isFalse, reason: '$bad');
      }
    });

    test('una base rectangular tiene huella de ancho por fondo', () {
      final box = BasePlates.box(48, 16);
      expect(box.min, const GridPos(-48, 0, -16));
      expect(box.max, const GridPos(48, 0, 16));
    });
  });

  group('guardar y cargar', () {
    test('una base rectangular de color se escribe y se lee igual', () {
      const spec = BaseSpec(64, 24, BrickPalette.tan);
      final json = BuildCodec.encode(
          [_brick(1, const GridPos(10, 0, 4))], base: spec);
      expect(json, contains('"baseW":64'));
      expect(json, contains('"baseD":24'));
      expect(json, contains('"baseColor":19'));
      expect(BuildCodec.readBase(json), spec);
    });

    test('una base cuadrada se sigue escribiendo como "base"', () {
      final json = BuildCodec.encode(const [],
          base: const BaseSpec(48, 48, BrickPalette.green));
      expect(json, contains('"base":48'));
      expect(json, isNot(contains('baseColor')));
    });

    test('un archivo viejo sin color ni medidas carga verde de 32', () {
      expect(BuildCodec.readBase('{"version":1,"bricks":[]}'),
          BaseSpec.standard);
      expect(BuildCodec.readBase('{"version":1,"base":48,"bricks":[]}'),
          const BaseSpec(48, 48, BrickPalette.green));
    });

    test('una medida o un color desconocidos se rechazan', () {
      for (final source in [
        '{"version":1,"baseW":50,"bricks":[]}',
        '{"version":1,"baseD":200,"bricks":[]}',
        '{"version":1,"baseColor":9999,"bricks":[]}',
        '{"version":1,"baseColor":"rojo","bricks":[]}',
      ]) {
        expect(() => BuildCodec.readBase(source),
            throwsA(isA<BuildFormatException>()),
            reason: source);
      }
    });

    test('exportar y volver a cargar (autoguardado) conserva la base', () {
      final a = AssemblyController();
      a.setBaseWidth(64);
      a.setBaseDepth(16);
      a.setBaseColor(BrickPalette.blue);
      final json = a.exportJson();
      final b = AssemblyController()..loadJson(json, undoable: false);
      expect(b.base, const BaseSpec(64, 16, BrickPalette.blue));
      expect(b.assembly.baseplate.max, const GridPos(64, 0, 16));
    });

    test('una pieza en el borde de la base rectangular entra', () {
      const spec = BaseSpec(48, 16, BrickPalette.grey);
      final json = BuildCodec.encode(
          [_brick(1, const GridPos(44, 0, 12))], base: spec);
      final c = AssemblyController()..loadJson(json);
      expect(c.assembly.brickCount, 1);
    });

    test('la misma pieza no entra si el fondo es menor', () {
      final json = BuildCodec.encode(
          [_brick(1, const GridPos(0, 0, 12))],
          base: const BaseSpec(48, 16, BrickPalette.green));
      expect(
          () => BuildCodec.decode(json, baseplate: BasePlates.box(48, 8)),
          throwsA(isA<BuildFormatException>()));
    });
  });

  group('cambiar la base', () {
    test('el color cambia sin tocar las piezas', () {
      final c = AssemblyController()
        ..loadJson(BuildCodec.encode([_brick(1, const GridPos(0, 0, 0))]));
      c.setBaseColor(BrickPalette.black);
      expect(c.base.color.ldrawCode, BrickPalette.black.ldrawCode);
      expect(c.assembly.brickCount, 1);
    });

    test('ancho y fondo son independientes', () {
      final c = AssemblyController();
      expect(c.setBaseWidth(96), isTrue);
      expect(c.base.width, 96);
      expect(c.base.depth, 32);
      expect(c.setBaseDepth(8), isTrue);
      expect(c.base.depth, 8);
      expect(c.baseSize, 96);
    });

    test('una medida fuera de rango no cambia nada', () {
      final c = AssemblyController();
      expect(c.setBaseWidth(100), isFalse);
      expect(c.setBaseWidth(12), isFalse);
      expect(c.base, BaseSpec.standard);
    });

    test('achicar con piezas fuera no borra nada y no cambia', () {
      final c = AssemblyController()..setBaseWidth(48);
      c.loadJson(BuildCodec.encode([
        _brick(1, const GridPos(0, 0, 0)),
        _brick(2, const GridPos(40, 0, 0)),
      ], base: const BaseSpec(48, 32, BrickPalette.green)));
      expect(c.minBaseWidth, 48);
      expect(c.setBaseWidth(32), isFalse);
      expect(c.base.width, 48);
      expect(c.assembly.brickCount, 2);
    });

    test('achicar hasta el borde de las piezas si se puede', () {
      final c = AssemblyController()..setBaseWidth(48);
      c.loadJson(BuildCodec.encode([
        _brick(1, const GridPos(28, 0, 0)),
      ], base: const BaseSpec(48, 32, BrickPalette.green)));
      expect(c.minBaseWidth, 32);
      expect(c.setBaseWidth(40), isTrue);
      expect(c.setBaseWidth(32), isTrue);
      expect(c.setBaseWidth(24), isFalse);
      expect(c.assembly.brickCount, 1);
    });

    test('agregar una construccion mide contra el ancho y el fondo', () {
      final source = BuildCodec.encode(
          [_brick(1, const GridPos(-10, 0, 0)), _brick(2, const GridPos(26, 0, 0))],
          base: const BaseSpec(32, 32, BrickPalette.green));
      final c = AssemblyController()
        ..setBaseWidth(16)
        ..setBaseDepth(32);
      expect(c.beginAddBuild(source).status, AddBuildStatus.tooBig);
      c.setBaseWidth(48);
      expect(c.beginAddBuild(source).status, AddBuildStatus.ready);
    });
  });
}
