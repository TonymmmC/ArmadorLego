import 'dart:io';

import 'package:brick_assembler/application/assembly_controller.dart';
import 'package:brick_assembler/domain/brick_catalog.dart';
import 'package:brick_assembler/domain/grid.dart';
import 'package:brick_assembler/domain/part_search.dart';
import 'package:brick_assembler/domain/placed_brick.dart';
import 'package:flutter_test/flutter_test.dart';

const _farm = {
  '4493c01': 'Caballo',
  'heno-2x4': 'Fardo de heno 2x4',
  'valla-1x4': 'Valla 1x4',
  'bebedero-2x4': 'Bebedero 2x4',
};

/// Coloca una pieza del catalogo con el flujo normal: elegir, sacar, soltar.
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
  test('las piezas de granja estan en su categoria con nombre corto', () {
    expect(BrickCategory.farm.label, 'Granja');
    final inFarm = {
      for (final t in BrickCatalog.inCategory(BrickCategory.farm)) t.id: t.name
    };
    expect(inFarm, _farm);
  });

  test('el buscador encuentra cada pieza de granja por nombre', () {
    final search = PartSearch.catalog;
    for (final (query, id) in [
      ('caballo', '4493c01'),
      ('heno', 'heno-2x4'),
      ('fardo', 'heno-2x4'),
      ('valla', 'valla-1x4'),
      ('bebedero', 'bebedero-2x4'),
      ('4493c01', '4493c01'),
    ]) {
      expect([for (final t in search.search(query)) t.id], contains(id),
          reason: query);
    }
  });

  test('cada pieza de granja tiene malla, malla ligera y miniatura', () {
    for (final id in _farm.keys) {
      expect(File('assets/parts/$id.glb').existsSync(), isTrue, reason: id);
      expect(File('assets/parts_lo/$id.glb').existsSync(), isTrue, reason: id);
      expect(File('assets/thumbs/$id.png').existsSync(), isTrue, reason: id);
    }
  });

  test('el caballo se apoya en la placa base por sus cuatro patas', () {
    final c = AssemblyController();
    final horse = _place(c, '4493c01', const GridPos(-2, 0, -6));
    expect(horse.origin.y, 0);
    expect(horse.fitsBaseplateStuds(), isTrue);
    expect(horse.bounds.max.x - horse.bounds.min.x, 4);
    expect(horse.bounds.max.z - horse.bounds.min.z, 12);
  });

  test('el heno encaja sobre un ladrillo y recibe piezas encima', () {
    final c = AssemblyController();
    _place(c, '3001', const GridPos(0, 0, 0));
    final hay = _place(c, 'heno-2x4', const GridPos(0, 0, 0));
    expect(hay.origin.y, 3);
    final top = _place(c, '3001', const GridPos(0, 0, 0));
    expect(top.origin.y, 3 + 6);
  });

  test('la valla solo recibe studs en sus dos postes', () {
    final c = AssemblyController();
    final fence = _place(c, 'valla-1x4', const GridPos(0, 0, 0));
    expect(fence.upStuds.length, 2);
    final trough = _place(c, 'bebedero-2x4', const GridPos(8, 0, 0));
    expect(trough.upStuds, isEmpty);
  });

  test('elegir el heno cambia el color a paja y la pieza lo conserva', () {
    final c = AssemblyController();
    c.selectColor(BrickPalette.blue);
    c.selectType(BrickCatalog.byId('3001'));
    expect(c.selectedColor, BrickPalette.blue);
    c.selectType(BrickCatalog.byId('heno-2x4'));
    expect(c.selectedColor, BrickPalette.tan);
    final hay = _place(c, 'heno-2x4', const GridPos(0, 0, 0));
    expect(hay.color, BrickPalette.tan);
  });

  test('guardar y abrir conserva las piezas de granja', () {
    final c = AssemblyController();
    _place(c, '4493c01', const GridPos(-10, 0, -6));
    _place(c, 'heno-2x4', const GridPos(0, 0, 0));
    _place(c, 'valla-1x4', const GridPos(0, 0, 8));
    _place(c, 'bebedero-2x4', const GridPos(8, 0, 0));
    final saved = c.exportJson();
    final reopened = AssemblyController()..loadJson(saved);
    expect({for (final b in reopened.assembly.bricks) b.type.id},
        _farm.keys.toSet());
    expect(reopened.exportJson(), saved);
  });

  test('recolorear y Ver armado funcionan con las piezas de granja', () {
    final c = AssemblyController();
    final horse = _place(c, '4493c01', const GridPos(-10, 0, -6));
    _place(c, 'heno-2x4', const GridPos(0, 0, 0));
    expect(c.recolor(horse.id, BrickPalette.reddishBrown), isTrue);
    expect(c.assembly.brickById(horse.id)!.color, BrickPalette.reddishBrown);
    c.replayBuild(piecesPerSecond: 1);
    expect(c.revealing, isTrue);
    c.advanceReveal(10);
    expect(c.revealing, isFalse);
    expect(c.sceneBricks.length, 2);
  });
}
