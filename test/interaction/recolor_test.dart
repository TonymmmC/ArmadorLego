import 'dart:ui';

import 'package:brick_assembler/application/assembly_controller.dart';
import 'package:brick_assembler/domain/brick_catalog.dart';
import 'package:brick_assembler/domain/grid.dart';
import 'package:brick_assembler/interaction/camera_rig.dart';
import 'package:brick_assembler/interaction/viewport_input.dart';
import 'package:brick_assembler/rendering/brick_scene.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math_64.dart' as vm;

/// Escena falsa: el centro de la pantalla toca la primera pieza.
final class _FakeScene implements ScenePicker {
  _FakeScene(this.controller);

  final AssemblyController controller;

  @override
  bool get belowFloor => false;

  @override
  vm.Vector3? groundAt(double ndcX, double ndcY) =>
      vm.Vector3(ndcX * 10, 0, -ndcY * 10);

  @override
  vm.Vector3? rayAtHeight(double y) => vm.Vector3(0, y, 0);

  @override
  ScenePick? pick(double ndcX, double ndcY, {Set<int> ignore = const {}}) {
    final bricks = controller.assembly.bricks.toList();
    if (ndcX.abs() < 0.1 && ndcY.abs() < 0.1 && bricks.isNotEmpty) {
      return ScenePick(vm.Vector3(ndcX * 10, 0.4, -ndcY * 10),
          brickId: bricks.first.id);
    }
    return ScenePick(vm.Vector3(ndcX * 10, 0, -ndcY * 10));
  }
}

void main() {
  late AssemblyController controller;
  late ViewportInput input;
  const center = Offset(200, 400);
  const corner = Offset(20, 20);

  void tap(Offset p, PointerDeviceKind kind) {
    input.onPointerDown(
        PointerDownEvent(pointer: 1, kind: kind, position: p, device: 1));
    input.onPointerUp(
        PointerUpEvent(pointer: 1, kind: kind, position: p, device: 1));
  }

  setUp(() {
    controller = AssemblyController();
    controller.beginSpawn(silent: true);
    controller.dragTo([const GridPos(-1, 0, -1)]);
    controller.endDrag();
    input = ViewportInput(controller, CameraRig(), isOverTrash: (_) => false);
    input.viewport = const Size(400, 800);
    input.scene = _FakeScene(controller);
  });

  tearDown(() {
    input.dispose();
    controller.dispose();
  });

  BrickColor brickColor() => controller.assembly.bricks.single.color;

  for (final kind in [PointerDeviceKind.mouse, PointerDeviceKind.touch]) {
    group('recolorear con ${kind.name}', () {
      test('la paleta cambia el color de la pieza seleccionada', () {
        tap(center, kind);
        expect(input.selection.value, isNotNull);
        expect(input.selectedBrickColor, BrickPalette.red);
        input.pickColor(BrickPalette.blue);
        expect(brickColor(), BrickPalette.blue);
        expect(input.selectedBrickColor, BrickPalette.blue);
        expect(controller.selectedColor, BrickPalette.red);
      });

      test('con un vidrio funciona y vuelve a opaco', () {
        final glass = BrickPalette.transparent.first;
        tap(center, kind);
        input.pickColor(glass);
        expect(brickColor(), glass);
        input.pickColor(BrickPalette.green);
        expect(brickColor(), BrickPalette.green);
      });

      test('sin seleccion solo cambia el color de las piezas nuevas', () {
        input.pickColor(BrickPalette.blue);
        expect(controller.selectedColor, BrickPalette.blue);
        expect(brickColor(), BrickPalette.red);
        expect(controller.canUndo, isTrue);
        controller.undo();
        expect(controller.assembly.brickCount, 0);
      });

      test('tocar el vacio deselecciona', () {
        tap(center, kind);
        tap(corner, kind);
        expect(input.selection.value, isNull);
        input.pickColor(BrickPalette.blue);
        expect(brickColor(), BrickPalette.red);
      });
    });
  }

  group('historial', () {
    test('deshacer y rehacer el recoloreo', () {
      tap(center, PointerDeviceKind.mouse);
      input.pickColor(BrickPalette.blue);
      controller.undo();
      expect(brickColor(), BrickPalette.red);
      controller.redo();
      expect(brickColor(), BrickPalette.blue);
    });

    test('mismo color no agrega una edicion', () {
      final id = controller.assembly.bricks.single.id;
      expect(controller.recolor(id, BrickPalette.red), isFalse);
      controller.undo();
      expect(controller.assembly.brickCount, 0);
    });

    test('pieza inexistente no falla', () {
      expect(controller.recolor(999, BrickPalette.blue), isFalse);
    });
  });
}
