import 'dart:ui';

import 'package:brick_assembler/application/assembly_controller.dart';
import 'package:brick_assembler/domain/grid.dart';
import 'package:brick_assembler/interaction/camera_rig.dart';
import 'package:brick_assembler/interaction/touch_gestures.dart';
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
    final bricks = controller.assembly.bricks
        .where((b) => !ignore.contains(b.id))
        .toList();
    if (ndcX.abs() < 0.1 && ndcY.abs() < 0.1 && bricks.isNotEmpty) {
      return ScenePick(vm.Vector3(ndcX * 10, 0.4, -ndcY * 10),
          brickId: bricks.first.id);
    }
    return ScenePick(vm.Vector3(ndcX * 10, 0, -ndcY * 10));
  }
}

PointerDownEvent _down(Offset p) => PointerDownEvent(
    pointer: 1, kind: PointerDeviceKind.touch, position: p, device: 1);
PointerMoveEvent _move(Offset p, Offset delta) => PointerMoveEvent(
    pointer: 1,
    kind: PointerDeviceKind.touch,
    position: p,
    delta: delta,
    device: 1);
PointerUpEvent _up(Offset p) =>
    PointerUpEvent(pointer: 1, kind: PointerDeviceKind.touch, position: p, device: 1);

void main() {
  late AssemblyController controller;
  late CameraRig rig;
  late ViewportInput input;
  const center = Offset(200, 400);

  void stack(int n) {
    final h = controller.selectedType.heightPlates;
    for (var i = 0; i < n; i++) {
      controller.beginSpawn(silent: true);
      controller.dragTo([GridPos(-1, i * h, -1)]);
      controller.endDrag();
    }
  }

  setUp(() {
    controller = AssemblyController();
    rig = CameraRig();
    input = ViewportInput(controller, rig, isOverTrash: (_) => false);
    input.viewport = const Size(400, 800);
    input.scene = _FakeScene(controller);
  });

  tearDown(() {
    input.dispose();
    controller.dispose();
  });

  test('el modo se enciende y se apaga', () {
    expect(input.erasing.value, isFalse);
    input.toggleErase();
    expect(input.erasing.value, isTrue);
    input.toggleErase();
    expect(input.erasing.value, isFalse);
  });

  test('con el modo activo, un toque quita la pieza tocada', () {
    stack(1);
    input.toggleErase();
    input.onPointerDown(_down(center));
    input.onPointerUp(_up(center));
    expect(controller.assembly.brickCount, 0);
  });

  test('sin el modo, un toque solo selecciona', () {
    stack(1);
    input.onPointerDown(_down(center));
    input.onPointerUp(_up(center));
    expect(controller.assembly.brickCount, 1);
    expect(input.selection.value, isNotNull);
  });

  test('quitar se puede deshacer', () {
    stack(2);
    input.toggleErase();
    input.onPointerDown(_down(center));
    input.onPointerUp(_up(center));
    expect(controller.assembly.brickCount, 0);
    expect(controller.canUndo, isTrue);
    controller.undo();
    expect(controller.assembly.brickCount, 2);
  });

  test('un toque en el vacio no quita nada', () {
    stack(1);
    input.toggleErase();
    const empty = Offset(40, 100);
    input.onPointerDown(_down(empty));
    input.onPointerUp(_up(empty));
    expect(controller.assembly.brickCount, 1);
  });

  test('arrastrar con el modo activo gira la camara y no quita ni mueve', () {
    stack(1);
    input.toggleErase();
    final before = rig.eye.clone();
    input.onPointerDown(_down(center));
    input.onPointerMove(_move(const Offset(260, 400), const Offset(60, 0)));
    input.onPointerUp(_up(const Offset(260, 400)));
    expect(controller.assembly.brickCount, 1);
    expect(controller.drag, isNull);
    rig.update(10);
    expect((rig.eye - before).length, greaterThan(0.5));
  });

  test('una base enorme no se borra de un toque', () {
    stack(TouchGestures.maxGrabStack + 2);
    input.toggleErase();
    input.onPointerDown(_down(center));
    input.onPointerUp(_up(center));
    expect(controller.assembly.brickCount, TouchGestures.maxGrabStack + 2);
  });

  test('elegir una pieza del panel apaga el modo', () {
    input.toggleErase();
    input.pickFromPanel(controller.selectedType, touch: true);
    expect(input.erasing.value, isFalse);
  });

  test('encender el modo suelta la seleccion y la colocacion continua', () {
    stack(1);
    input.onPointerDown(_down(center));
    input.onPointerUp(_up(center));
    expect(input.selection.value, isNotNull);
    input.toggleErase();
    expect(input.selection.value, isNull);
    expect(input.stamping.value, isFalse);
  });

  test('la pieza bajo el dedo se marca antes de quitarla', () {
    stack(1);
    input.toggleErase();
    input.onPointerDown(_down(center));
    expect(controller.hovered, isNotNull);
    expect(controller.assembly.brickCount, 1);
    input.onPointerUp(_up(center));
    expect(controller.hovered, isNull);
    expect(controller.assembly.brickCount, 0);
  });

  test('si el dedo se arrastra la marca se quita y nada se borra', () {
    stack(1);
    input.toggleErase();
    input.onPointerDown(_down(center));
    input.onPointerMove(_move(const Offset(260, 400), const Offset(60, 0)));
    expect(controller.hovered, isNull);
    input.onPointerUp(_up(const Offset(260, 400)));
    expect(controller.assembly.brickCount, 1);
  });

  test('varios toques seguidos quitan una pieza cada uno y cada uno se deshace',
      () {
    // Dos pilas separadas: el centro de la pantalla toca la primera pieza.
    controller.beginSpawn(silent: true);
    controller.dragTo([const GridPos(-1, 0, -1)]);
    controller.endDrag();
    controller.beginSpawn(silent: true);
    controller.dragTo([const GridPos(10, 0, 10)]);
    controller.endDrag();
    input.toggleErase();
    for (var i = 0; i < 2; i++) {
      input.onPointerDown(_down(center));
      input.onPointerUp(_up(center));
    }
    expect(input.erasing.value, isTrue);
    expect(controller.assembly.brickCount, 0);
    controller.undo();
    expect(controller.assembly.brickCount, 1);
    controller.undo();
    expect(controller.assembly.brickCount, 2);
  });

  test('con el mouse el clic tambien quita y el cursor marca la pieza', () {
    stack(1);
    input.toggleErase();
    input.onPointerHover(const PointerHoverEvent(position: center));
    input.flush();
    expect(controller.hovered, isNotNull);
    input.onPointerDown(const PointerDownEvent(
        pointer: 5, position: center, buttons: kPrimaryButton));
    input.onPointerUp(const PointerUpEvent(pointer: 5, position: center));
    expect(controller.assembly.brickCount, 0);
  });
}

