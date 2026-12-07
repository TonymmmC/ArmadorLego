import 'dart:io';

import 'package:brick_assembler/application/assembly_controller.dart';
import 'package:brick_assembler/domain/brick_catalog.dart';
import 'package:brick_assembler/domain/grid.dart';
import 'package:brick_assembler/domain/part_search.dart';
import 'package:brick_assembler/domain/placed_brick.dart';
import 'package:flutter_test/flutter_test.dart';

PlacedBrick _place(AssemblyController c, String id, GridPos target) {
  c.selectType(BrickCatalog.byId(id));
  c.beginSpawn(silent: true);
  c.dragTo([target]);
  final before = c.assembly.brickCount;
  c.endDrag();
  expect(c.assembly.brickCount, before + 1, reason: id);
  return c.assembly.bricks.last;
}

void main() {
  test('la minifigura esta con los animales y el buscador la encuentra', () {
    final type = BrickCatalog.byId('minifigura');
    expect(type.name, 'Minifigura');
    expect(type.category, BrickCategory.nature);
    expect(type.shape, BrickShape.animal);
    expect(type.meshAtOrigin, isTrue);
    expect(BrickCatalog.byId('11602').category, type.category);
    expect([for (final t in PartSearch.catalog.search('minifigura')) t.id],
        contains('minifigura'));
    expect(File('assets/parts/minifigura.glb').existsSync(), isTrue);
    expect(File('assets/parts_lo/minifigura.glb').existsSync(), isTrue);
    expect(File('assets/thumbs/minifigura.png').existsSync(), isTrue);
  });

  test('se para sobre la placa base y sobre un ladrillo', () {
    final c = AssemblyController();
    final onBase = _place(c, 'minifigura', const GridPos(-8, 0, 0));
    expect(onBase.origin.y, 0);
    expect(onBase.fitsBaseplateStuds(), isTrue);
    _place(c, '3001', const GridPos(0, 0, 0));
    final onBrick = _place(c, 'minifigura', const GridPos(0, 0, 0));
    expect(onBrick.origin.y, 3);
  });

  test('guardar, abrir, recolorear y Ver armado', () {
    final c = AssemblyController();
    final figure = _place(c, 'minifigura', const GridPos(0, 0, 0));
    final saved = c.exportJson();
    final reopened = AssemblyController()..loadJson(saved);
    expect(reopened.assembly.brickCount, 1);
    expect(reopened.exportJson(), saved);
    expect(c.recolor(figure.id, BrickPalette.yellow), isTrue);
    expect(c.assembly.brickById(figure.id)!.color, BrickPalette.yellow);
    c.replayBuild(piecesPerSecond: 1);
    c.advanceReveal(10);
    expect(c.revealing, isFalse);
    expect(c.sceneBricks.length, 1);
  });
}
