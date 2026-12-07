import 'package:brick_assembler/application/assembly_controller.dart';
import 'package:brick_assembler/domain/brick_catalog.dart';
import 'package:brick_assembler/domain/build_codec.dart';
import 'package:brick_assembler/domain/grid.dart';
import 'package:brick_assembler/domain/ldraw_import.dart';
import 'package:brick_assembler/domain/placed_brick.dart';
import 'package:flutter_test/flutter_test.dart';

PlacedBrick _byLevel(LdrawImport r, int level) =>
    r.bricks.singleWhere((b) => b.origin.y == level);

void main() {
  group('lector LDraw', () {
    test('aplana submodelos multiplicando matrices', () {
      const mpd = '''
0 FILE main.ldr
1 4 0 0 0 1 0 0 0 1 0 0 0 1 sub.ldr
1 4 100 0 0 1 0 0 0 1 0 0 0 1 3001.dat
0 FILE sub.ldr
1 16 40 -24 0 1 0 0 0 1 0 0 0 1 3003.dat
''';
      final parts = LdrawParser.flatten(mpd);
      expect(parts.map((p) => p.id), ['3003', '3001']);
      expect(parts.first.pose.sublist(0, 3), [40, -24, 0]);
    });

    test('un submodelo girado mueve a sus hijos', () {
      const mpd = '''
0 FILE main.ldr
1 4 0 0 0 0 0 1 0 1 0 -1 0 0 sub.ldr
0 FILE sub.ldr
1 16 40 -24 0 1 0 0 0 1 0 0 0 1 3003.dat
''';
      final part = LdrawParser.flatten(mpd).single;
      // x local 40 gira a z = -40; la matriz resultante es la del padre.
      expect(part.pose[0], 0);
      expect(part.pose[2], -40);
      expect(part.pose.sublist(3), [0, 0, 1, 0, 1, 0, -1, 0, 0]);
    });

    test('el color 16 hereda del padre y el 24 tambien', () {
      const mpd = '''
0 FILE main.ldr
1 1 0 0 0 1 0 0 0 1 0 0 0 1 sub.ldr
1 16 20 0 0 1 0 0 0 1 0 0 0 1 3005.dat
0 FILE sub.ldr
1 16 0 0 0 1 0 0 0 1 0 0 0 1 3003.dat
1 2 40 0 0 1 0 0 0 1 0 0 0 1 3003.dat
''';
      final parts = LdrawParser.flatten(mpd);
      expect(parts.map((p) => p.color), [1, 2, LdrawParser.defaultColor]);
    });

    test('un .ldr sin FILE es un solo modelo y se ignoran primitivas', () {
      const ldr = '''
0 Modelo
0 STEP
1 4 0 -24 0 1 0 0 0 1 0 0 0 1 3003.dat
1 16 0 0 0 1 0 0 0 1 0 0 0 1 s\\3003s01.dat
''';
      expect(LdrawParser.flatten(ldr).map((p) => p.id), ['3003']);
    });

    test('un archivo sin piezas se rechaza', () {
      expect(() => LdrawImporter.import('0 vacio\n'),
          throwsA(isA<LdrawFormatException>()));
      expect(() => LdrawImporter.import('hola'),
          throwsA(isA<LdrawFormatException>()));
    });

    test('una referencia circular se corta', () {
      const mpd = '''
0 FILE a.ldr
1 4 0 0 0 1 0 0 0 1 0 0 0 1 b.ldr
0 FILE b.ldr
1 4 0 0 0 1 0 0 0 1 0 0 0 1 a.ldr
''';
      expect(() => LdrawParser.flatten(mpd),
          throwsA(isA<LdrawFormatException>()));
    });
  });

  group('importacion a la cuadricula', () {
    test('apila ladrillos: 24 LDU de alto son 3 plates', () {
      const ldr = '''
1 4 0 -24 0 1 0 0 0 1 0 0 0 1 3003.dat
1 1 0 -48 0 1 0 0 0 1 0 0 0 1 3003.dat
''';
      final r = LdrawImporter.import(ldr);
      expect(r.bricks.length, 2);
      expect(r.fixed, isEmpty);
      expect(r.baseSize, 32);
      final lower = _byLevel(r, 0);
      final upper = _byLevel(r, 3);
      expect(lower.type.id, '3003');
      expect(lower.color.ldrawCode, 4);
      expect(upper.color.ldrawCode, 1);
      expect(upper.origin.x, lower.origin.x);
      expect(upper.origin.z, lower.origin.z);
    });

    test('el modelo se centra y su fondo queda en y = 0', () {
      // Fondo del ladrillo en y = 0 de LDraw y desplazado lejos del centro.
      const ldr = '1 4 2000 -224 -1000 1 0 0 0 1 0 0 0 1 3003.dat\n';
      final b = LdrawImporter.import(ldr).bricks.single;
      expect(b.origin, const GridPos(-2, 0, -2));
    });

    test('el giro de 90 grados da un cuarto de vuelta', () {
      // a=0 c=1 g=-1 i=0: huella 2x4 con una 4x2 sin girar a su lado.
      const ldr = '''
1 4 0 -24 0 0 0 1 0 1 0 -1 0 0 3001.dat
1 4 100 -24 0 1 0 0 0 1 0 0 0 1 3001.dat
''';
      final r = LdrawImporter.import(ldr);
      final turned = r.bricks.firstWhere((b) => b.quarterTurns == 1);
      expect((turned.spanX, turned.spanZ), (2, 4));
      expect(r.bricks.any((b) => b.quarterTurns == 0), isTrue);
    });

    test('cuatro giros posibles', () {
      const matrices = {
        0: '1 0 0 0 1 0 0 0 1',
        1: '0 0 1 0 1 0 -1 0 0',
        2: '-1 0 0 0 1 0 0 0 -1',
        3: '0 0 -1 0 1 0 1 0 0',
      };
      matrices.forEach((turns, m) {
        final r = LdrawImporter.import('1 4 0 -24 0 $m 3001.dat\n');
        expect(r.bricks.single.quarterTurns, turns, reason: 'giro $turns');
      });
    });

    test('sobre los studs: un plate 1x1 apoya encima de un ladrillo', () {
      const ldr = '''
1 4 0 -24 0 1 0 0 0 1 0 0 0 1 3003.dat
1 2 10 -32 -10 1 0 0 0 1 0 0 0 1 3024.dat
''';
      final r = LdrawImporter.import(ldr);
      final plate = _byLevel(r, 3);
      final brick = _byLevel(r, 0);
      expect(plate.type.id, '3024');
      expect(plate.origin.x, brick.origin.x + 2);
      expect(plate.origin.z, brick.origin.z + 2);
    });

    test('una pieza inclinada queda como pieza fija', () {
      const ldr = '''
1 4 0 -24 0 1 0 0 0 1 0 0 0 1 3003.dat
1 4 0 -24 40 1 0 0 0 0 -1 0 1 0 3003.dat
''';
      final r = LdrawImporter.import(ldr);
      expect(r.bricks.length, 1);
      expect(r.fixed.length, 1);
      expect(r.fixed.single.type!.id, '3003');
      expect(r.placeholders, 0);
    });

    test('una pieza boca abajo y una espejada quedan fijas', () {
      const ldr = '''
1 4 0 -24 0 1 0 0 0 -1 0 0 0 -1 3003.dat
1 4 40 -24 0 -1 0 0 0 1 0 0 0 1 3003.dat
''';
      final r = LdrawImporter.import(ldr);
      expect(r.bricks, isEmpty);
      expect(r.fixed.length, 2);
    });

    test('una posicion fuera de la cuadricula queda fija', () {
      const ldr = '''
1 4 0 -24 0 1 0 0 0 1 0 0 0 1 3003.dat
1 4 7 -24 40 1 0 0 0 1 0 0 0 1 3003.dat
1 4 0 -28 80 1 0 0 0 1 0 0 0 1 3003.dat
''';
      final r = LdrawImporter.import(ldr);
      expect(r.bricks.length, 1);
      expect(r.fixed.length, 2);
    });

    test('una pieza fuera del catalogo es una caja gris y se cuenta', () {
      const ldr = '''
1 4 0 -24 0 1 0 0 0 1 0 0 0 1 3003.dat
1 4 0 -24 40 1 0 0 0 1 0 0 0 1 99999.dat
1 4 0 -24 80 1 0 0 0 1 0 0 0 1 99998.dat
''';
      final r = LdrawImporter.import(ldr);
      expect(r.bricks.length, 1);
      expect(r.placeholders, 2);
      expect(r.fixed.every((p) => p.isBox), isTrue);
      expect(r.fixed.first.color.ldrawCode, BrickPalette.grey.ldrawCode);
      expect(r.total, 3);
    });

    test('las variantes de LDraw usan la pieza del catalogo', () {
      final r = LdrawImporter.import('1 4 0 -24 0 1 0 0 0 1 0 0 0 1 3040.dat\n');
      expect(r.bricks.single.type.id, '3040b');
    });

    test('un modelo mayor que 32 studs usa la base de 48', () {
      // Dos ladrillos a 40 studs de distancia: no caben en 32.
      const ldr = '''
1 4 -400 -24 0 1 0 0 0 1 0 0 0 1 3003.dat
1 4 400 -24 0 1 0 0 0 1 0 0 0 1 3003.dat
''';
      final r = LdrawImporter.import(ldr);
      expect(r.baseSize, 48);
      expect(r.bricks.length, 2);
    });

    test('un color fuera de la paleta pasa al mas cercano', () {
      // 5 = Dark_Pink; 0x2FF0000 = rojo directo; 4 ya esta en la paleta.
      expect(LdrawImporter.colorFor(5).ldrawCode, BrickPalette.magenta.ldrawCode);
      expect(LdrawImporter.colorFor(4).ldrawCode, BrickPalette.red.ldrawCode);
      expect(LdrawImporter.colorFor(0x2FF0000).ldrawCode, BrickPalette.red.ldrawCode);
    });
  });

  group('controlador', () {
    test('importar reemplaza la escena, es una sola edicion y se deshace', () {
      final controller = AssemblyController();
      controller.loadJson(BuildCodec.encode([
        PlacedBrick(
            id: 1,
            type: BrickCatalog.brick2x2,
            color: BrickPalette.red,
            origin: GridPos.zero),
      ]));
      final result = controller.importLdraw('''
1 4 0 -24 0 1 0 0 0 1 0 0 0 1 3003.dat
1 4 0 -24 40 1 0 0 0 0 -1 0 1 0 3003.dat
''');
      expect(result.bricks.length, 1);
      expect(controller.assembly.brickCount, 1);
      expect(controller.assembly.fixed.length, 1);
      controller.undo();
      expect(controller.assembly.fixed, isEmpty);
      expect(controller.assembly.brickCount, 1);
      controller.redo();
      expect(controller.assembly.fixed.length, 1);
    });

    test('las piezas fijas viajan en el JSON y Nueva las quita', () {
      final controller = AssemblyController();
      controller.importLdraw('''
1 4 0 -24 0 1 0 0 0 1 0 0 0 1 3003.dat
1 4 0 -24 40 1 0 0 0 0 -1 0 1 0 3003.dat
1 4 0 -24 80 1 0 0 0 1 0 0 0 1 99999.dat
''');
      final json = controller.exportJson();
      expect(json, contains('"fixed"'));
      final copy = AssemblyController()..loadJson(json);
      expect(copy.assembly.brickCount, 1);
      expect(copy.assembly.fixed.length, 2);
      expect(copy.assembly.fixed.where((p) => p.isBox).length, 1);
      controller.clearAll();
      expect(controller.assembly.fixed, isEmpty);
    });

    test('un archivo ilegible deja la escena intacta', () {
      final controller = AssemblyController();
      expect(() => controller.importLdraw('hola'),
          throwsA(isA<LdrawFormatException>()));
      expect(controller.assembly.brickCount, 0);
    });
  });
}
