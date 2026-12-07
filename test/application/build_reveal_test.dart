import 'dart:io';

import 'package:brick_assembler/application/app_settings.dart';
import 'package:brick_assembler/application/assembly_controller.dart';
import 'package:brick_assembler/application/build_reveal.dart';
import 'package:brick_assembler/domain/brick_catalog.dart';
import 'package:brick_assembler/domain/build_codec.dart';
import 'package:brick_assembler/domain/grid.dart';
import 'package:brick_assembler/domain/placed_brick.dart';
import 'package:flutter_test/flutter_test.dart';

PlacedBrick _brick(int id, int x, int y, int z) => PlacedBrick(
      id: id,
      type: BrickCatalog.byId('3003'),
      color: BrickPalette.red,
      origin: GridPos(x, y, z),
    );

/// Dos capas: dos piezas abajo (y 0) y una arriba (y 3).
String _tower() => BuildCodec.encode([
      _brick(1, 0, 0, 0),
      _brick(2, 4, 0, 0),
      _brick(3, 0, 3, 0),
    ]);

void main() {
  group('orden', () {
    test('de abajo hacia arriba, una capa tras otra', () {
      final bricks = [
        _brick(1, 0, 6, 0),
        _brick(2, 0, 0, 0),
        _brick(3, 4, 3, 0),
        _brick(4, 4, 0, 0),
        _brick(5, 0, 3, 0),
      ];
      final order = BuildReveal.orderOf(bricks);
      final heights = [
        for (final id in order) bricks.firstWhere((b) => b.id == id).origin.y
      ];
      expect(heights, [0, 0, 3, 3, 6]);
    });

    test('dentro de una capa el orden es estable', () {
      final bricks = [_brick(9, 4, 0, 0), _brick(2, 0, 0, 0)];
      expect(BuildReveal.orderOf(bricks), [2, 9]);
    });

    test('el ejemplo Ciudad sale en orden de altura creciente', () {
      final source = File('assets/models/ciudad.json').readAsStringSync();
      final c = AssemblyController()..loadJson(source);
      final order = BuildReveal.orderOf(c.assembly.bricks);
      var last = -1;
      for (final id in order) {
        final y = c.assembly.brickById(id)!.origin.y;
        expect(y, greaterThanOrEqualTo(last));
        last = y;
      }
      expect(order.length, c.assembly.brickCount);
    });
  });

  group('tiempo', () {
    test('aparecen a la velocidad pedida', () {
      final c = AssemblyController();
      c.loadJson(_tower(), piecesPerSecond: 2);
      expect(c.revealing, isTrue);
      expect(c.sceneBricks.length, 0);
      expect(c.advanceReveal(0.5), 1);
      expect(c.sceneBricks.length, 1);
      expect(c.advanceReveal(0.5), 1);
      expect(c.advanceReveal(0.5), 1);
      expect(c.revealing, isFalse);
      expect(c.sceneBricks.length, 3);
    });

    test('la capa baja aparece antes que la alta', () {
      final c = AssemblyController();
      c.loadJson(_tower(), piecesPerSecond: 2);
      c.advanceReveal(1.0);
      expect(c.sceneBricks.every((b) => b.origin.y == 0), isTrue);
      c.advanceReveal(0.5);
      expect(c.sceneBricks.any((b) => b.origin.y == 3), isTrue);
    });

    test('Ciudad a velocidad Normal tarda entre 20 y 30 s', () {
      final source = File('assets/models/ciudad.json').readAsStringSync();
      final c = AssemblyController()
        ..loadJson(source,
            piecesPerSecond: BuildSpeed.normal.piecesPerSecond);
      final seconds = c.assembly.brickCount / BuildSpeed.normal.piecesPerSecond;
      expect(seconds, inInclusiveRange(20, 30));
    });

    test('las velocidades se ordenan de lenta a rapida', () {
      expect(BuildSpeed.slow.piecesPerSecond,
          lessThan(BuildSpeed.normal.piecesPerSecond));
      expect(BuildSpeed.normal.piecesPerSecond,
          lessThan(BuildSpeed.fast.piecesPerSecond));
    });
  });

  group('saltar y terminar', () {
    test('saltar muestra todo y termina el armado', () {
      final c = AssemblyController();
      c.loadJson(_tower(), piecesPerSecond: 1);
      c.skipReveal();
      expect(c.revealing, isFalse);
      expect(c.sceneBricks.length, 3);
    });

    test('editar durante el armado lo termina', () {
      final c = AssemblyController();
      c.loadJson(_tower(), piecesPerSecond: 1);
      c.removeStack(1);
      expect(c.revealing, isFalse);
    });

    test('cargar al instante no anima', () {
      final c = AssemblyController();
      c.loadJson(_tower());
      expect(c.revealing, isFalse);
      expect(c.sceneBricks.length, 3);
    });

    test('un archivo vacio no deja un armado pendiente', () {
      final c = AssemblyController();
      c.loadJson(BuildCodec.encode(const []), piecesPerSecond: 30);
      expect(c.revealing, isFalse);
    });

    test('deshacer despues de cargar vuelve al estado anterior en un paso', () {
      final c = AssemblyController();
      c.loadJson(BuildCodec.encode([_brick(1, 8, 0, 8)]));
      final before = c.exportJson();
      c.loadJson(_tower(), piecesPerSecond: 30);
      c.advanceReveal(0.05);
      c.undo();
      expect(c.revealing, isFalse);
      expect(c.exportJson(), before);
      expect(c.canUndo, isTrue);
    });
  });

  group('ajustes del armado', () {
    test('por defecto animado y velocidad Normal', () {
      final s = AppSettings(MemorySettingsStore(), touchFirst: true);
      expect(s.animateBuilds, isTrue);
      expect(s.buildSpeed, BuildSpeed.normal);
    });

    test('modo y velocidad se recuerdan', () {
      final store = MemorySettingsStore();
      AppSettings(store, touchFirst: true)
        ..setAnimateBuilds(false)
        ..setBuildSpeed(BuildSpeed.fast);
      final again = AppSettings(store, touchFirst: true);
      expect(again.animateBuilds, isFalse);
      expect(again.buildSpeed, BuildSpeed.fast);
    });

    test('las etiquetas son Lenta, Normal y Rápida', () {
      expect([for (final s in BuildSpeed.values) s.label],
          ['Lenta', 'Normal', 'Rápida']);
    });
  });
}
