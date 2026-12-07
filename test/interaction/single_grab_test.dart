import 'dart:ui';

import 'package:brick_assembler/application/assembly_controller.dart';
import 'package:brick_assembler/domain/grid.dart';
import 'package:brick_assembler/interaction/camera_rig.dart';
import 'package:brick_assembler/interaction/viewport_input.dart';
import 'package:brick_assembler/rendering/brick_scene.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math_64.dart' as vm;

final class _Scene implements ScenePicker {
  _Scene(this.controller);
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
      return ScenePick(vm.Vector3(0, 0.4, 0), brickId: bricks.first.id);
    }
    return ScenePick(vm.Vector3(ndcX * 10, 0, -ndcY * 10));
  }
}

void main() {
  late AssemblyController controller;
  late ViewportInput input;

  setUp(() {
    controller = AssemblyController();
    for (var i = 0; i < 2; i++) {
      controller.beginSpawn(silent: true);
      controller.dragTo([GridPos(-1, i * controller.selectedType.heightPlates, -1)]);
      controller.endDrag();
    }
    input = ViewportInput(controller, CameraRig(), isOverTrash: (_) => false)
      ..viewport = const Size(400, 800);
    input.scene = _Scene(controller);
  });

  tearDown(() {
    input.dispose();
    controller.dispose();
  });

  PointerDownEvent touchDown() => PointerDownEvent(
      pointer: 1,
      kind: PointerDeviceKind.touch,
      position: const Offset(200, 400),
      device: 1);
  PointerMoveEvent touchMove() => PointerMoveEvent(
      pointer: 1,
      kind: PointerDeviceKind.touch,
      position: const Offset(200, 470),
      delta: const Offset(0, 70),
      device: 1);

  test('un toque largo y arrastre toma solo la pieza', () async {
    input.onPointerDown(touchDown());
    await Future<void>.delayed(ViewportInput.holdForSingle +
        const Duration(milliseconds: 60));
    input.onPointerMove(touchMove());
    expect(controller.drag, isNotNull);
    expect(controller.drag!.group.members.length, 1);
  });

  test('un arrastre normal toma la pila entera', () {
    input.onPointerDown(touchDown());
    input.onPointerMove(touchMove());
    expect(controller.drag, isNotNull);
    expect(controller.drag!.group.members.length, 2);
  });

  testWidgets('Alt y arrastre con el mouse toma solo la pieza', (tester) async {
    await simulateKeyDownEvent(LogicalKeyboardKey.altLeft);
    input.onPointerDown(PointerDownEvent(
        pointer: 9,
        kind: PointerDeviceKind.mouse,
        position: const Offset(200, 400),
        buttons: kPrimaryButton));
    input.onPointerMove(PointerMoveEvent(
        pointer: 9,
        kind: PointerDeviceKind.mouse,
        position: const Offset(200, 470),
        delta: const Offset(0, 70),
        buttons: kPrimaryButton));
    expect(controller.drag!.group.members.length, 1);
    await simulateKeyUpEvent(LogicalKeyboardKey.altLeft);
  });

  testWidgets('sin Alt el mouse toma la pila entera', (tester) async {
    input.onPointerDown(PointerDownEvent(
        pointer: 9,
        kind: PointerDeviceKind.mouse,
        position: const Offset(200, 400),
        buttons: kPrimaryButton));
    input.onPointerMove(PointerMoveEvent(
        pointer: 9,
        kind: PointerDeviceKind.mouse,
        position: const Offset(200, 470),
        delta: const Offset(0, 70),
        buttons: kPrimaryButton));
    expect(controller.drag!.group.members.length, 2);
  });
}
