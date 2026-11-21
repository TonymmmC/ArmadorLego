import 'package:brick_assembler/domain/assembly.dart';
import 'package:brick_assembler/domain/brick_catalog.dart';
import 'package:brick_assembler/domain/edit_history.dart';
import 'package:brick_assembler/domain/grid.dart';
import 'package:brick_assembler/domain/placed_brick.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const brick = PlacedBrick(
    id: 1,
    type: BrickCatalog.brick2x2,
    color: BrickPalette.blue,
    origin: GridPos.zero,
  );

  test('deshacer y rehacer una colocacion', () {
    final assembly = Assembly(
      baseplate: const GridBox(GridPos(-4, 0, -4), GridPos(4, 0, 4)),
    );
    final history = EditHistory();
    const edit = BuildEdit(added: [brick]);

    assembly.apply(edit);
    history.record(edit);
    assembly.apply(history.undo()!);
    expect(assembly.brickCount, 0);

    assembly.apply(history.redo()!);
    expect(assembly.brickById(1), same(brick));
  });

  test('una edicion nueva borra la pila de rehacer', () {
    final history = EditHistory()..record(const BuildEdit(added: [brick]));
    history.undo();
    history.record(const BuildEdit(removed: [brick]));
    expect(history.canRedo, isFalse);
  });

  test('respeta el limite de historial', () {
    final history = EditHistory(limit: 2);
    for (var i = 0; i < 5; i++) {
      history.record(const BuildEdit(added: [brick]));
    }
    expect(history.undo(), isNotNull);
    expect(history.undo(), isNotNull);
    expect(history.undo(), isNull);
  });
}
