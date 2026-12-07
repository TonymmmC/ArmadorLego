import 'package:brick_assembler/application/assembly_controller.dart';
import 'package:brick_assembler/domain/brick_catalog.dart';
import 'package:brick_assembler/domain/build_codec.dart';
import 'package:brick_assembler/domain/grid.dart';
import 'package:brick_assembler/domain/placed_brick.dart';
import 'package:flutter_test/flutter_test.dart';

PlacedBrick _brick(int id, int x, int y, int z, BrickColor color) => PlacedBrick(
      id: id,
      type: BrickCatalog.byId('3003'),
      color: color,
      origin: GridPos(x, y, z),
    );

AssemblyController _build() => AssemblyController()
  ..loadJson(BuildCodec.encode([
    _brick(1, 0, 3, 0, BrickPalette.blue),
    _brick(2, 0, 0, 0, BrickPalette.red),
    _brick(3, 4, 0, 0, BrickPalette.green),
  ]));

List<(int, BrickColor, GridPos)> _snapshot(AssemblyController c) => [
      for (final b in c.assembly.bricks) (b.id, b.color, b.origin),
    ]..sort((a, b) => a.$1.compareTo(b.$1));

void main() {
  group('Ver armado', () {
    test('anima y al final la construccion queda idéntica', () {
      final c = _build();
      final before = _snapshot(c);
      c.replayBuild(piecesPerSecond: 1);
      expect(c.revealing, isTrue);
      expect(c.sceneBricks, isEmpty);
      c.advanceReveal(1.5);
      expect(c.revealing, isTrue);
      expect(c.sceneBricks.length, 1);
      c.advanceReveal(5);
      expect(c.revealing, isFalse);
      expect(c.sceneBricks.length, 3);
      expect(_snapshot(c), before);
    });

    test('las piezas aparecen de abajo hacia arriba', () {
      final c = _build();
      c.replayBuild(piecesPerSecond: 1);
      final heights = <int>[];
      final seen = <int>{};
      while (c.revealing) {
        c.advanceReveal(1);
        for (final b in c.sceneBricks) {
          if (seen.add(b.id)) heights.add(b.origin.y);
        }
      }
      // La ultima pieza aparece al terminar: se completa con lo que falte.
      for (final b in c.sceneBricks) {
        if (seen.add(b.id)) heights.add(b.origin.y);
      }
      expect(heights, [0, 0, 3]);
    });

    test('no cambia el historial ni la revision', () {
      final c = _build();
      final top = c.assembly.bricks.firstWhere((b) => b.origin.y == 3).id;
      c.recolor(top, BrickPalette.red);
      final revision = c.revision;
      c.replayBuild(piecesPerSecond: 3);
      c.advanceReveal(10);
      expect(c.revision, revision);
      expect(c.canUndo, isTrue);
      expect(c.canRedo, isFalse);
      c.undo();
      expect(c.assembly.brickById(top)!.color, BrickPalette.blue);
      expect(c.canUndo, isTrue);
    });

    test('con la construccion vacia no hace nada', () {
      final c = AssemblyController();
      c.replayBuild(piecesPerSecond: 3);
      expect(c.revealing, isFalse);
    });

    test('saltar la termina y deja todo visible', () {
      final c = _build();
      c.replayBuild(piecesPerSecond: 1);
      c.skipReveal();
      expect(c.revealing, isFalse);
      expect(c.sceneBricks.length, 3);
    });

    test('una edicion real la termina', () {
      final c = _build();
      c.replayBuild(piecesPerSecond: 1);
      c.removeStack(c.assembly.bricks.first.id);
      expect(c.revealing, isFalse);
    });

    test('cargar otra construccion la reemplaza', () {
      final c = _build();
      c.replayBuild(piecesPerSecond: 1);
      c.loadJson(BuildCodec.encode([_brick(1, 0, 0, 0, BrickPalette.red)]));
      expect(c.revealing, isFalse);
    });
  });
}
