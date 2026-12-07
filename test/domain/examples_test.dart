import 'dart:io';

import 'package:brick_assembler/application/assembly_controller.dart';
import 'package:brick_assembler/application/example_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ejemplos', () {
    for (final model in ExampleModel.all.where((m) => !m.isLdraw)) {
      test('${model.name} carga completo y valido', () {
        final controller = AssemblyController()
          ..loadJson(File(model.asset).readAsStringSync());
        expect(controller.assembly.brickCount, greaterThan(20));
      });
    }

    test('la ciudad usa la base de 48 y calles', () {
      final controller = AssemblyController()
        ..loadJson(File('assets/models/ciudad.json').readAsStringSync());
      expect(controller.baseSize, 48);
      expect(controller.assembly.brickCount, greaterThan(400));
      expect(controller.assembly.bricks.any((b) => b.type.id == '44336'),
          isTrue);
    });

    test('el auto usa chasis con ruedas sobre la calle', () {
      final controller = AssemblyController()
        ..loadJson(File('assets/models/auto.json').readAsStringSync());
      final chassis = controller.assembly.bricks
          .where((b) => b.type.id == 'chasis-4600')
          .toList();
      expect(chassis.length, 2);
      expect(chassis.every((b) => b.origin.y == 1), isTrue);
    });

    test('cargar la ciudad y volver a exportar conserva las piezas', () {
      final source = File('assets/models/ciudad.json').readAsStringSync();
      final controller = AssemblyController()..loadJson(source);
      final copy = AssemblyController()..loadJson(controller.exportJson());
      expect(copy.assembly.brickCount, controller.assembly.brickCount);
      expect(copy.baseSize, 48);
    });
  });
}
