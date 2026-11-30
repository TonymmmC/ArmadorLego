import 'package:brick_assembler/domain/brick_catalog.dart';
import 'package:brick_assembler/domain/grid.dart';
import 'package:brick_assembler/domain/parts_list.dart';
import 'package:brick_assembler/domain/placed_brick.dart';
import 'package:flutter_test/flutter_test.dart';

PlacedBrick _brick(int id, BrickType type, BrickColor color) => PlacedBrick(
      id: id,
      type: type,
      color: color,
      origin: GridPos(id * 4, 0, 0),
    );

void main() {
  test('sin piezas la lista queda vacia', () {
    expect(countParts(const []), isEmpty);
  });

  test('agrupa por tipo y color', () {
    final lines = countParts([
      _brick(1, BrickCatalog.brick2x2, BrickPalette.red),
      _brick(2, BrickCatalog.brick2x2, BrickPalette.red),
      _brick(3, BrickCatalog.brick2x2, BrickPalette.blue),
      _brick(4, BrickCatalog.brick2x4, BrickPalette.red),
    ]);
    expect(lines.length, 3);
    expect(lines.fold<int>(0, (sum, l) => sum + l.count), 4);
    expect(lines.first.type, BrickCatalog.brick2x2);
    expect(lines.first.color, BrickPalette.red);
    expect(lines.first.count, 2);
  });

  test('ordena por cantidad descendente con desempate estable', () {
    final lines = countParts([
      _brick(1, BrickCatalog.brick2x4, BrickPalette.red),
      _brick(2, BrickCatalog.brick2x2, BrickPalette.blue),
      _brick(3, BrickCatalog.brick1x2, BrickPalette.green),
      _brick(4, BrickCatalog.brick1x2, BrickPalette.green),
      _brick(5, BrickCatalog.brick1x2, BrickPalette.green),
    ]);
    expect([for (final l in lines) l.count], [3, 1, 1]);
    // A igual cantidad, primero el tipo que va antes en el catalogo.
    expect(lines[1].type, BrickCatalog.brick2x2);
    expect(lines[2].type, BrickCatalog.brick2x4);
  });
}
