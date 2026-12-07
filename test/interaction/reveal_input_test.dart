import 'dart:ui';

import 'package:brick_assembler/application/assembly_controller.dart';
import 'package:brick_assembler/domain/brick_catalog.dart';
import 'package:brick_assembler/domain/build_codec.dart';
import 'package:brick_assembler/domain/grid.dart';
import 'package:brick_assembler/domain/placed_brick.dart';
import 'package:brick_assembler/interaction/camera_rig.dart';
import 'package:brick_assembler/interaction/viewport_input.dart';
import 'package:brick_assembler/rendering/brick_scene.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math_64.dart' as vm;

/// Suelo plano y = 0, sin piezas bajo el cursor.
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

PlacedBrick _brick(int id, int x, int y, int z) => PlacedBrick(
      id: id,
      type: BrickCatalog.byId('3003'),
      color: BrickPalette.red,
      origin: GridPos(x, y, z),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AssemblyController controller;
  late CameraRig rig;
  late ViewportInput input;

  setUp(() {
    controller = AssemblyController()
      ..loadJson(
        BuildCodec.encode([_brick(1, 0, 0, 0), _brick(2, 4, 0, 0)]),
        piecesPerSecond: 1,
      );
    rig = CameraRig();
    input = ViewportInput(controller, rig, isOverTrash: (_) => false);
    input.viewport = const Size(400, 800);
    input.scene = _Floor();
  });

  tearDown(() {
    input.dispose();
    controller.dispose();
  });

  group('el armado animado', () {
    test('seguia en curso al cargar', () {
      expect(controller.revealing, isTrue);
    });

    test('mover el cursor no lo termina', () {
      for (var i = 0; i < 20; i++) {
        input.onPointerHover(PointerHoverEvent(
            kind: PointerDeviceKind.mouse,
            position: Offset(100.0 + i * 10, 300)));
      }
      expect(controller.revealing, isTrue);
    });

    test('girar la camara no lo termina', () {
      input.onPointerDown(const PointerDownEvent(
          kind: PointerDeviceKind.mouse,
          buttons: kPrimaryButton,
          position: Offset(200, 400)));
      input.onPointerMove(const PointerMoveEvent(
          kind: PointerDeviceKind.mouse,
          buttons: kPrimaryButton,
          position: Offset(260, 420),
          delta: Offset(60, 20)));
      input.onPointerUp(const PointerUpEvent(
          kind: PointerDeviceKind.mouse, position: Offset(260, 420)));
      expect(controller.revealing, isTrue);
    });

    test('el zoom de rueda no lo termina', () {
      const event = PointerScrollEvent(
          kind: PointerDeviceKind.mouse,
          position: Offset(200, 400),
          scrollDelta: Offset(0, 120));
      input.onPointerSignal(event);
      GestureBinding.instance.pointerSignalResolver.resolve(event);
      expect(controller.revealing, isTrue);
    });

    test('deslizar con el touchpad no lo termina', () {
      const event = PointerScrollEvent(
          kind: PointerDeviceKind.trackpad,
          position: Offset(200, 400),
          scrollDelta: Offset(10, 5));
      input.onPointerSignal(event);
      GestureBinding.instance.pointerSignalResolver.resolve(event);
      expect(controller.revealing, isTrue);
    });

    test('una edicion lo termina', () {
      controller.advanceReveal(1);
      controller.beginSpawn();
      controller.dragTo([const GridPos(8, 0, 8)]);
      controller.endDrag();
      expect(controller.revealing, isFalse);
    });

    test('tomar una pieza lo termina', () {
      controller.advanceReveal(1);
      controller.beginMove(1);
      expect(controller.revealing, isFalse);
    });

    test('deshacer lo termina', () {
      controller.undo();
      expect(controller.revealing, isFalse);
    });

    test('saltar al final lo termina', () {
      controller.skipReveal();
      expect(controller.revealing, isFalse);
    });

    test('cargar otra construccion lo reemplaza', () {
      controller.loadJson(BuildCodec.encode([_brick(1, 0, 0, 0)]));
      expect(controller.revealing, isFalse);
    });
  });
}
