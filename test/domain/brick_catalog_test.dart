import 'dart:io';

import 'package:brick_assembler/domain/brick_catalog.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('cada pieza del catalogo tiene su GLB en assets/parts', () {
    final missing = [
      for (final type in BrickCatalog.all)
        if (!File(type.meshAsset).existsSync()) type.id,
    ];
    expect(missing, isEmpty);
  });

  test('los ids LDraw no se repiten', () {
    final ids = [for (final type in BrickCatalog.all) type.id];
    expect(ids.toSet().length, ids.length);
  });

  test('las celdas con stud caen dentro de la huella', () {
    for (final type in BrickCatalog.all) {
      for (final (i, j) in type.topStuds) {
        expect(i >= 0 && i < type.width && j >= 0 && j < type.depth, isTrue,
            reason: '${type.id} tiene un stud fuera de su huella: ($i, $j)');
      }
    }
  });

  test('toda categoria tiene al menos una pieza', () {
    for (final category in BrickCategory.values) {
      expect(BrickCatalog.inCategory(category), isNotEmpty,
          reason: category.label);
    }
  });
}
