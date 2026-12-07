import 'dart:ui';

import 'package:brick_assembler/application/assembly_controller.dart';
import 'package:brick_assembler/domain/brick_catalog.dart';
import 'package:brick_assembler/interaction/camera_rig.dart';
import 'package:brick_assembler/interaction/viewport_input.dart';
import 'package:brick_assembler/rendering/brick_scene.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math_64.dart' as vm;

final class _Floor implements ScenePicker {
  @override
  bool get belowFloor => false;
  @override
  vm.Vector3? groundAt(double ndcX, double ndcY) =>
      vm.Vector3(ndcX * 10, 0, -ndcY * 10);
  @override
  vm.Vector3? rayAtHeight(double y) => vm.Vector3(0, y, 0);
  @override
  ScenePick? pick(double ndcX, double ndcY, {Set<int> ignore = const {}}) =>
      ScenePick(vm.Vector3(ndcX * 10, 0, -ndcY * 10));
}

void main() {
  late AssemblyController controller;
  late ViewportInput input;

  setUp(() {
    controller = AssemblyController();
    input = ViewportInput(controller, CameraRig(), isOverTrash: (_) => false)
      ..viewport = const Size(400, 800);
    input.scene = _Floor();
  });

  tearDown(() {
    input.dispose();
    controller.dispose();
  });

  PointerDownEvent down(int id, Offset p) => PointerDownEvent(
      pointer: id, kind: PointerDeviceKind.touch, position: p, device: id);
  PointerUpEvent up(int id, Offset p) => PointerUpEvent(
      pointer: id, kind: PointerDeviceKind.touch, position: p, device: id);

  void tapPanelPiece(BrickType type) {
    input.pickFromPanel(type, touch: true);
    input.onPointerDown(down(1, const Offset(100, 700)));
    input.onPointerUp(up(1, const Offset(100, 700)));
  }

  test('elegir una pieza en el panel muestra su huella en el tablero', () {
    expect(controller.drag, isNull);
    tapPanelPiece(BrickCatalog.byId('3001'));
    expect(input.stamping.value, isTrue);
    expect(controller.drag, isNotNull);
    expect(controller.drag!.group.anchor.type.id, '3001');
  });

  test('un toque en el tablero coloca la pieza elegida ahi', () {
    tapPanelPiece(BrickCatalog.byId('3001'));
    input.onPointerDown(down(2, const Offset(120, 300)));
    input.onPointerUp(up(2, const Offset(120, 300)));
    expect(controller.assembly.brickCount, 1);
    expect(controller.assembly.bricks.single.type.id, '3001');
  });

  test('toques seguidos colocan varias piezas', () {
    tapPanelPiece(BrickCatalog.byId('3003'));
    for (final p in [const Offset(60, 200), const Offset(300, 200),
        const Offset(60, 500)]) {
      input.onPointerDown(down(2, p));
      input.onPointerUp(up(2, p));
    }
    expect(controller.assembly.brickCount, 3);
  });

  test('tocar de nuevo la pieza del panel termina la colocacion', () {
    final type = BrickCatalog.byId('3003');
    tapPanelPiece(type);
    tapPanelPiece(type);
    expect(input.stamping.value, isFalse);
    expect(controller.drag, isNull);
  });
}
