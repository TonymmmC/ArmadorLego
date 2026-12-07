import 'dart:io';

import 'package:brick_assembler/application/assembly_controller.dart';
import 'package:brick_assembler/domain/brick_catalog.dart';
import 'package:brick_assembler/domain/grid.dart';
import 'package:brick_assembler/domain/part_search.dart';
import 'package:brick_assembler/domain/placed_brick.dart';
import 'package:flutter_test/flutter_test.dart';

/// Vidrio -> ventana que llena.
const _glass = {
  '60601': '60592',
  '60602': '60593',
  '86210': '60594',
  '2494': '2493b',
  'vidrio-30186': '30185',
};

PlacedBrick? _place(AssemblyController c, String id, GridPos target) {
  c.selectType(BrickCatalog.byId(id));
  c.beginSpawn(silent: true);
  c.dragTo([target]);
  final before = c.assembly.brickCount;
  c.endDrag();
  return c.assembly.brickCount == before + 1 ? c.assembly.bricks.last : null;
}

void main() {
  test('cada vidrio mide lo mismo que su ventana', () {
    for (final entry in _glass.entries) {
      final glass = BrickCatalog.byId(entry.key);
      final window = BrickCatalog.byId(entry.value);
      expect(glass.category, BrickCategory.windows, reason: entry.key);
      expect(glass.fillsOpeningOf, [entry.value]);
      expect((glass.width, glass.depth, glass.heightPlates),
          (window.width, window.depth, window.heightPlates),
          reason: entry.key);
      expect(glass.name, startsWith('Vidrio '));
      expect(File('assets/parts/${entry.key}.glb').existsSync(), isTrue);
      expect(File('assets/parts_lo/${entry.key}.glb').existsSync(), isTrue);
      expect(File('assets/thumbs/${entry.key}.png').existsSync(), isTrue);
    }
  });

  test('el buscador encuentra los vidrios por nombre', () {
    final ids = [for (final t in PartSearch.catalog.search('vidrio')) t.id];
    expect(ids, containsAll(_glass.keys));
    expect([for (final t in PartSearch.catalog.search('vidrio 1x4')) t.id],
        containsAll(['86210', '2494']));
  });

  test('elegir un vidrio deja el color Cristal', () {
    final c = AssemblyController()..selectColor(BrickPalette.red);
    c.selectType(BrickCatalog.byId('60601'));
    expect(c.selectedColor, BrickPalette.transClear);
    expect(c.selectedColor.transparent, isTrue);
  });

  test('cada vidrio entra en su ventana y queda transparente', () {
    for (final entry in _glass.entries) {
      final c = AssemblyController();
      final window = _place(c, entry.value, const GridPos(0, 0, 0))!;
      final glass = _place(c, entry.key, const GridPos(0, 0, 0))!;
      expect(glass.origin, window.origin, reason: entry.key);
      expect(glass.nestsIn(window), isTrue, reason: entry.key);
      expect(glass.color.transparent, isTrue, reason: entry.key);
      expect(c.assembly.brickCount, 2, reason: entry.key);
    }
  });

  test('un vidrio no entra en otra ventana', () {
    final c = AssemblyController();
    final window = _place(c, '60593', const GridPos(0, 0, 0))!;
    final glass = _place(c, '60601', const GridPos(0, 0, 0))!;
    expect(glass.origin.y, window.top);
  });

  test('un solo vidrio por ventana', () {
    final c = AssemblyController();
    final window = _place(c, '60592', const GridPos(0, 0, 0))!;
    _place(c, '60601', const GridPos(0, 0, 0));
    final second = _place(c, '60601', const GridPos(0, 0, 0))!;
    expect(second.origin.y, window.top);
  });

  test('guardar y abrir conserva ventana, vidrio y su color', () {
    final c = AssemblyController();
    _place(c, '60594', const GridPos(0, 0, 0));
    _place(c, '86210', const GridPos(0, 0, 0));
    final saved = c.exportJson();
    expect(saved, contains('"color":47'));
    final reopened = AssemblyController()..loadJson(saved);
    expect(reopened.assembly.brickCount, 2);
    expect(reopened.exportJson(), saved);
  });

  test('recolorear y Ver armado funcionan con el vidrio', () {
    final c = AssemblyController();
    _place(c, '60592', const GridPos(0, 0, 0));
    final glass = _place(c, '60601', const GridPos(0, 0, 0))!;
    expect(c.recolor(glass.id, BrickPalette.transLightBlue), isTrue);
    expect(c.assembly.brickById(glass.id)!.color, BrickPalette.transLightBlue);
    c.replayBuild(piecesPerSecond: 1);
    c.advanceReveal(10);
    expect(c.revealing, isFalse);
    expect(c.sceneBricks.length, 2);
  });
}
