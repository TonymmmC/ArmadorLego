import 'package:brick_assembler/rendering/instance_slots.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late InstanceSlots slots;
  setUp(() => slots = InstanceSlots());

  test('agregar asigna ranuras seguidas por tipo', () {
    expect(slots.add(1, '3001'), 0);
    expect(slots.add(2, '3001'), 1);
    expect(slots.add(3, '3003'), 0);
    expect(slots.countOf('3001'), 2);
    expect(slots.total, 3);
    expect(slots.types.toSet(), {'3001', '3003'});
  });

  test('quitar la ultima no mueve nada', () {
    slots.add(1, 'a');
    slots.add(2, 'a');
    expect(slots.remove(2), isNull);
    expect(slots.idsOf('a'), [1]);
  });

  test('quitar una del medio trae la ultima a su ranura', () {
    for (final id in [1, 2, 3, 4]) {
      slots.add(id, 'a');
    }
    final move = slots.remove(2)!;
    expect(move.brickId, 4);
    expect(move.from, 3);
    expect(move.to, 1);
    expect(slots.idsOf('a'), [1, 4, 3]);
    expect(slots.slotOf(4), 1);
    expect(slots.slotOf(2), -1);
  });

  test('un grupo vacio desaparece', () {
    slots.add(1, 'a');
    slots.remove(1);
    expect(slots.types, isEmpty);
    expect(slots.countOf('a'), 0);
  });

  test('sacar y devolver una pieza deja el mismo conjunto', () {
    for (final id in [1, 2, 3]) {
      slots.add(id, 'a');
    }
    slots.remove(1);
    expect(slots.contains(1), isFalse);
    slots.add(1, 'a');
    expect(slots.idsOf('a').toSet(), {1, 2, 3});
    expect(slots.total, 3);
  });

  test('cada pieza apunta a su ranura despues de muchos cambios', () {
    final ids = List.generate(40, (i) => i + 1);
    for (final id in ids) {
      slots.add(id, id.isEven ? 'a' : 'b');
    }
    for (final id in [3, 8, 40, 1, 22, 17]) {
      slots.remove(id);
    }
    for (final id in slots.types.expand((t) => slots.idsOf(t))) {
      final type = slots.typeOf(id)!;
      expect(slots.idsOf(type)[slots.slotOf(id)], id);
    }
    expect(slots.total, 34);
  });

  test('quitar una pieza ausente no hace nada', () {
    slots.add(1, 'a');
    expect(slots.remove(99), isNull);
    expect(slots.total, 1);
  });

  test('deshacer: quitar y volver a agregar en orden inverso restaura el grupo', () {
    for (final id in [1, 2, 3]) {
      slots.add(id, 'a');
    }
    slots.remove(3);
    slots.remove(2);
    slots.add(2, 'a');
    slots.add(3, 'a');
    expect(slots.idsOf('a'), [1, 2, 3]);
  });

  test('mover una pieza es quitarla y agregarla con su dato nuevo', () {
    // Datos por ranura, como el buffer de matrices del grupo.
    final data = <int, int>{};
    void put(int id, int value, String type) {
      data[slots.add(id, type)] = value;
    }

    void take(int id) {
      final move = slots.remove(id);
      if (move != null) data[move.to] = data[move.from]!;
      data.remove(slots.countOf('a'));
    }

    for (final id in [1, 2, 3]) {
      put(id, id * 10, 'a');
    }
    take(1);
    put(1, 99, 'a');
    for (final id in slots.idsOf('a')) {
      final expected = id == 1 ? 99 : id * 10;
      expect(data[slots.slotOf(id)], expected);
    }
    expect(slots.countOf('a'), 3);
  });
}
