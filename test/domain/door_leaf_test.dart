import 'dart:io';

import 'package:brick_assembler/application/assembly_controller.dart';
import 'package:brick_assembler/domain/brick_catalog.dart';
import 'package:brick_assembler/domain/grid.dart';
import 'package:brick_assembler/domain/part_search.dart';
import 'package:brick_assembler/domain/placed_brick.dart';
import 'package:flutter_test/flutter_test.dart';

const _leaves = {
  'hoja-60623': ('Hoja de puerta 1x4x6', '60596'),
  'hoja-3644': ('Hoja de puerta 1x4x6 tipo 1', '30179'),
};

/// Coloca una pieza con el flujo normal. Devuelve la pieza puesta, o null si
/// el soltar fue rechazado.
PlacedBrick? _place(AssemblyController c, String id, GridPos target,
    {int turns = 0}) {
  c.selectType(BrickCatalog.byId(id));
  c.beginSpawn(silent: true, quarterTurns: turns);
  c.dragTo([target]);
  final before = c.assembly.brickCount;
  c.endDrag();
  return c.assembly.brickCount == before + 1 ? c.assembly.bricks.last : null;
}

void main() {
  test('cada hoja esta en Ventanas y puertas con nombre corto', () {
    for (final entry in _leaves.entries) {
      final type = BrickCatalog.byId(entry.key);
      expect(type.name, entry.value.$1);
      expect(type.category, BrickCategory.windows);
      expect(type.fillsOpeningOf, [entry.value.$2]);
      expect(BrickCatalog.byId(entry.value.$2).category, BrickCategory.windows);
      expect(File('assets/parts/${entry.key}.glb').existsSync(), isTrue);
      expect(File('assets/parts_lo/${entry.key}.glb').existsSync(), isTrue);
      expect(File('assets/thumbs/${entry.key}.png').existsSync(), isTrue);
    }
  });

  test('el buscador encuentra las hojas por nombre', () {
    final search = PartSearch.catalog;
    for (final query in ['hoja', 'hoja de puerta', 'puerta 1x4x6']) {
      final ids = [for (final t in search.search(query)) t.id];
      expect(ids, containsAll(_leaves.keys), reason: query);
    }
  });

  test('la hoja encaja dentro del marco, en el piso del marco', () {
    final c = AssemblyController();
    final frame = _place(c, '60596', const GridPos(0, 0, 0))!;
    final leaf = _place(c, 'hoja-60623', const GridPos(0, 0, 0))!;
    expect(leaf.origin, frame.origin);
    expect(leaf.nestsIn(frame), isTrue);
    expect(frame.nestsIn(leaf), isFalse);
    expect(leaf.top, lessThan(frame.top));
    expect(c.assembly.brickCount, 2);
  });

  test('cada hoja tiene su marco: con otro marco no entra', () {
    final c = AssemblyController();
    final frame = _place(c, '30179', const GridPos(0, 0, 0))!;
    final wrong = _place(c, 'hoja-60623', const GridPos(0, 0, 0))!;
    expect(wrong.origin.y, frame.top);
    final right = _place(c, 'hoja-3644', const GridPos(8, 0, 0));
    expect(right, isNotNull);
    final c2 = AssemblyController();
    final frame2 = _place(c2, '30179', const GridPos(0, 0, 0))!;
    final leaf = _place(c2, 'hoja-3644', const GridPos(0, 0, 0))!;
    expect(leaf.origin, frame2.origin);
    expect(leaf.nestsIn(frame2), isTrue);
  });

  test('corrida medio stud la hoja no entra: choca con el marco', () {
    final c = AssemblyController();
    _place(c, '60596', const GridPos(0, 0, 0));
    expect(_place(c, 'hoja-60623', const GridPos(1, 0, 0)), isNull);
    expect(c.assembly.brickCount, 1);
  });

  test('una sola hoja por marco', () {
    final c = AssemblyController();
    final frame = _place(c, '60596', const GridPos(0, 0, 0))!;
    _place(c, 'hoja-60623', const GridPos(0, 0, 0));
    final second = _place(c, 'hoja-60623', const GridPos(0, 0, 0))!;
    expect(second.origin.y, frame.top);
  });

  test('un ladrillo normal sigue sin entrar en el marco', () {
    final c = AssemblyController();
    final frame = _place(c, '60596', const GridPos(0, 0, 0))!;
    final brick = _place(c, '3010', const GridPos(0, 0, 0))!;
    expect(brick.origin.y, frame.top);
  });

  test('marco sobre un piso de ladrillos: la hoja baja hasta el piso', () {
    final c = AssemblyController();
    _place(c, '3001', const GridPos(0, 0, 0));
    final frame = _place(c, '60596', const GridPos(0, 0, 0))!;
    expect(frame.origin.y, 3);
    final leaf = _place(c, 'hoja-60623', const GridPos(0, 0, 0))!;
    expect(leaf.origin.y, 3);
  });

  test('marco y hoja girados un cuarto de vuelta siguen encajando', () {
    final c = AssemblyController();
    final frame = _place(c, '60596', const GridPos(0, 0, 0), turns: 1)!;
    final leaf = _place(c, 'hoja-60623', const GridPos(0, 0, 0), turns: 1)!;
    expect(leaf.origin, frame.origin);
    expect(leaf.nestsIn(frame), isTrue);
  });

  test('guardar y abrir conserva marco y hoja', () {
    final c = AssemblyController();
    _place(c, '60596', const GridPos(0, 0, 0));
    _place(c, 'hoja-60623', const GridPos(0, 0, 0));
    _place(c, '30179', const GridPos(12, 0, 0));
    _place(c, 'hoja-3644', const GridPos(12, 0, 0));
    final saved = c.exportJson();
    final reopened = AssemblyController()..loadJson(saved);
    expect(reopened.assembly.brickCount, 4);
    expect(reopened.exportJson(), saved);
  });

  test('recolorear y Ver armado funcionan con la hoja', () {
    final c = AssemblyController();
    _place(c, '60596', const GridPos(0, 0, 0));
    final leaf = _place(c, 'hoja-60623', const GridPos(0, 0, 0))!;
    expect(c.recolor(leaf.id, BrickPalette.reddishBrown), isTrue);
    expect(c.assembly.brickById(leaf.id)!.color, BrickPalette.reddishBrown);
    c.replayBuild(piecesPerSecond: 1);
    c.advanceReveal(10);
    expect(c.revealing, isFalse);
    expect(c.sceneBricks.length, 2);
  });
}
