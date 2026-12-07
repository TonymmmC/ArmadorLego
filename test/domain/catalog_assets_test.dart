import 'dart:io';

import 'package:brick_assembler/domain/brick_catalog.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('cada tipo del catalogo tiene su malla y su miniatura', () {
    final sinMalla = <String>[];
    final sinMiniatura = <String>[];
    for (final type in BrickCatalog.all) {
      if (!File('assets/parts/${type.id}.glb').existsSync()) sinMalla.add(type.id);
      if (!File('assets/thumbs/${type.id}.png').existsSync()) {
        sinMiniatura.add(type.id);
      }
    }
    expect(sinMalla, isEmpty);
    expect(sinMiniatura, isEmpty);
  });

  test('los ids son unicos', () {
    final ids = [for (final t in BrickCatalog.all) t.id];
    expect(ids.toSet().length, ids.length);
  });

  test('el catalogo ofrece mas de 300 piezas en cada categoria nueva', () {
    expect(BrickCatalog.all.length, greaterThan(300));
    for (final category in BrickCategory.values) {
      expect(BrickCatalog.inCategory(category), isNotEmpty,
          reason: category.label);
    }
  });

  test('los nombres caben en dos lineas de la tarjeta', () {
    final largos = [
      for (final t in BrickCatalog.all)
        if (t.name.length > 34) '${t.id} ${t.name}',
    ];
    expect(largos, isEmpty);
  });

  test('la huella y la altura de cada pieza son validas', () {
    for (final t in BrickCatalog.all) {
      expect(t.width, greaterThan(0), reason: t.id);
      expect(t.depth, greaterThan(0), reason: t.id);
      expect(t.heightPlates, greaterThan(0), reason: t.id);
      for (final (i, j) in t.topStuds) {
        expect(i, inInclusiveRange(0, t.width - 1), reason: t.id);
        expect(j, inInclusiveRange(0, t.depth - 1), reason: t.id);
      }
    }
  });
}
