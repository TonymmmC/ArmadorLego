import 'dart:io';

import 'package:brick_assembler/application/assembly_controller.dart';
import 'package:brick_assembler/application/autosave.dart';
import 'package:brick_assembler/application/example_models.dart';
import 'package:brick_assembler/domain/assembly.dart';
import 'package:brick_assembler/domain/brick_catalog.dart';
import 'package:brick_assembler/domain/build_codec.dart';
import 'package:brick_assembler/domain/drag_group.dart';
import 'package:brick_assembler/domain/grid.dart';
import 'package:brick_assembler/domain/placed_brick.dart';
import 'package:brick_assembler/domain/placement_solver.dart';
import 'package:brick_assembler/platform/browser_io.dart';
import 'package:flutter_test/flutter_test.dart';

const _baseplate = AssemblyController.baseplateBox;

PlacedBrick _brick(int id, GridPos origin,
        {String part = '3003', int turns = 0, BrickColor? color}) =>
    PlacedBrick(
      id: id,
      type: BrickCatalog.byId(part),
      color: color ?? BrickPalette.red,
      origin: origin,
      quarterTurns: turns,
    );

void _expectFails(String source, String message) => expect(
      () => BuildCodec.decode(source, baseplate: _baseplate),
      throwsA(isA<BuildFormatException>()
          .having((e) => e.message, 'message', message)),
    );

String _one(String fields) => '{"version":1,"bricks":[{$fields}]}';

void main() {
  group('BuildCodec', () {
    test('ida y vuelta conserva pieza, color, posicion y rotacion', () {
      final bricks = [
        _brick(1, const GridPos(0, 0, 0)),
        _brick(2, const GridPos(0, 3, 0),
            part: '3001', turns: 1, color: BrickPalette.blue),
        _brick(3, const GridPos(10, 0, 4), part: '3039', turns: 3),
      ];
      final decoded =
          BuildCodec.decode(BuildCodec.encode(bricks), baseplate: _baseplate);
      expect(decoded.length, 3);
      for (final original in bricks) {
        final match = decoded.singleWhere((b) =>
            b.type.id == original.type.id && b.origin == original.origin);
        expect(match.color.ldrawCode, original.color.ldrawCode);
        expect(match.quarterTurns, original.quarterTurns);
      }
    });

    test('el texto lleva la version 1', () {
      expect(BuildCodec.encode(const []), contains('"version":1'));
    });

    test('construccion vacia es valida', () {
      final json = BuildCodec.encode(const []);
      expect(BuildCodec.decode(json, baseplate: _baseplate), isEmpty);
    });

    test('version desconocida', () {
      _expectFails('{"version":2,"bricks":[]}', 'Versión 2 no compatible');
    });

    test('sin version', () => _expectFails('{"bricks":[]}', 'Archivo no válido'));

    test('pieza inexistente en el catalogo', () {
      _expectFails(
          _one('"part":"9999","color":4,"x":0,"y":0,"z":0,"turns":0'),
          'Pieza desconocida: 9999');
    });

    test('color inexistente', () {
      _expectFails(
          _one('"part":"3003","color":999,"x":0,"y":0,"z":0,"turns":0'),
          'Color desconocido: 999');
    });

    test('rotacion fuera de rango', () {
      _expectFails(
          _one('"part":"3003","color":4,"x":0,"y":0,"z":0,"turns":4'),
          'Rotación no válida');
    });

    test('JSON roto o a medias', () {
      _expectFails('', 'Archivo no válido');
      _expectFails('{"version":1,"bricks":[{"part":"3003"', 'Archivo no válido');
      _expectFails('texto cualquiera', 'Archivo no válido');
      _expectFails('[1,2]', 'Archivo no válido');
    });

    test('campo faltante o de tipo incorrecto', () {
      _expectFails(_one('"part":"3003","color":4,"x":0,"y":0'), 'Archivo no válido');
      _expectFails(
          _one('"part":3003,"color":4,"x":0,"y":0,"z":0'), 'Archivo no válido');
    });

    test('piezas superpuestas', () {
      _expectFails(
          '{"version":1,"bricks":['
          '{"part":"3003","color":4,"x":0,"y":0,"z":0,"turns":0},'
          '{"part":"3003","color":4,"x":2,"y":0,"z":0,"turns":0}]}',
          'Piezas superpuestas');
    });

    test('pieza flotando', () {
      _expectFails(
          _one('"part":"3003","color":4,"x":0,"y":9,"z":0,"turns":0'),
          'Piezas sin encaje');
    });

    test('pieza fuera de la placa', () {
      _expectFails(
          _one('"part":"3003","color":4,"x":100,"y":0,"z":0,"turns":0'),
          'Piezas fuera de la placa');
    });
  });

  group('AssemblyController', () {
    final saved = BuildCodec.encode([
      _brick(1, const GridPos(0, 0, 0)),
      _brick(2, const GridPos(0, 3, 0), part: '3001', turns: 1),
    ]);

    test('cargar reemplaza la escena y se deshace', () {
      final controller = AssemblyController();
      controller.loadJson(
          BuildCodec.encode([_brick(1, const GridPos(10, 0, 10))]));
      expect(controller.assembly.brickCount, 1);
      controller.loadJson(saved);
      expect(controller.assembly.brickCount, 2);
      controller.undo();
      expect(controller.assembly.brickCount, 1);
      expect(controller.assembly.bricks.single.origin, const GridPos(10, 0, 10));
      controller.redo();
      expect(controller.assembly.brickCount, 2);
    });

    test('un archivo invalido deja la escena intacta', () {
      final controller = AssemblyController()..loadJson(saved);
      final revision = controller.revision;
      expect(() => controller.loadJson('{"version":1,'),
          throwsA(isA<BuildFormatException>()));
      expect(controller.assembly.brickCount, 2);
      expect(controller.revision, revision);
    });

    test('exportar y volver a cargar reproduce la construccion', () {
      final controller = AssemblyController()..loadJson(saved);
      final other = AssemblyController()..loadJson(controller.exportJson());
      expect(other.exportJson(), controller.exportJson());
    });

    test('restaurar sin historial no se puede deshacer', () {
      final controller = AssemblyController()
        ..loadJson(saved, undoable: false);
      expect(controller.assembly.brickCount, 2);
      expect(controller.canUndo, isFalse);
    });

    test('vaciar (Nueva) se deshace', () {
      final controller = AssemblyController()..loadJson(saved);
      controller.clearAll();
      expect(controller.assembly.brickCount, 0);
      controller.undo();
      expect(controller.assembly.brickCount, 2);
    });
  });

  group('modelos de ejemplo', () {
    for (final model in ExampleModel.all.where((m) => !m.isLdraw)) {
      test('${model.name}: cada pieza encaja segun el solver', () {
        final source = File(model.asset).readAsStringSync();
        final plate = BuildCodec.readBase(source).box;
        final bricks = BuildCodec.decode(source, baseplate: plate);
        expect(bricks.length, greaterThan(20));

        // Se arma en el orden del archivo: cada pieza debe quedar donde esta
        // (sin subir ni caer) y ser valida.
        final assembly = Assembly(baseplate: plate);
        final solver = PlacementSolver(assembly);
        final ordered = [...bricks]..sort((a, b) => a.origin.y.compareTo(b.origin.y));
        for (final brick in ordered) {
          final result = solver.solve(
              DragGroup(anchorId: brick.id, members: [brick]), brick.origin);
          expect(result.isValid, isTrue,
              reason: '${brick.type.id} en ${brick.origin}');
          expect(result.group.anchor.origin, brick.origin,
              reason: '${brick.type.id} se movio al encajar');
          assembly.apply(BuildEdit(added: [brick]));
        }
      });

      test('${model.name}: carga en el controlador', () {
        final controller = AssemblyController()
          ..loadJson(File(model.asset).readAsStringSync());
        expect(controller.assembly.brickCount, greaterThan(20));
      });
    }
  });

  group('Autosave', () {
    final saved = BuildCodec.encode([_brick(1, const GridPos(0, 0, 0))]);

    test('guarda tras un cambio y restaura en otra sesion', () {
      final store = LocalBuildStore();
      final controller = AssemblyController();
      final autosave = Autosave(controller, store)..start();
      controller.loadJson(saved);
      expect(store.read(), isNull);
      autosave.flush();
      expect(store.read(), controller.exportJson());

      final reopened = AssemblyController();
      expect(Autosave(reopened, store).restore(), isTrue);
      expect(reopened.assembly.brickCount, 1);
      expect(reopened.canUndo, isFalse);
      autosave.dispose();
    });

    test('contenido dañado se ignora', () {
      final store = LocalBuildStore()..write('{"version":1,"bricks":[{"par');
      final controller = AssemblyController();
      expect(Autosave(controller, store).restore(), isFalse);
      expect(controller.assembly.brickCount, 0);
    });

    test('sin cambios no escribe', () {
      final store = LocalBuildStore();
      final autosave = Autosave(AssemblyController(), store)..start();
      autosave.flush();
      expect(store.read(), isNull);
      autosave.dispose();
    });
  });
}
