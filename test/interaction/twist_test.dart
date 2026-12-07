import 'dart:math' as math;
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

PinchStep _step({
  double from = 100,
  double to = 100,
  Offset move = Offset.zero,
  double turn = 0,
}) =>
    PinchStep(
      previousDistance: from,
      distance: to,
      midpoint: const Offset(200, 400),
      midpointDelta: move,
      angleDelta: turn,
    );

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
      return ScenePick(vm.Vector3(ndcX * 10, 0.4, -ndcY * 10),
          brickId: bricks.first.id);
    }
    return ScenePick(vm.Vector3(ndcX * 10, 0, -ndcY * 10));
  }
}

PointerDownEvent _down(int id, Offset p) => PointerDownEvent(
    pointer: id, kind: PointerDeviceKind.touch, position: p, device: id);
PointerMoveEvent _move(int id, Offset p) => PointerMoveEvent(
    pointer: id, kind: PointerDeviceKind.touch, position: p, device: id);
PointerUpEvent _up(int id, Offset p) =>
    PointerUpEvent(pointer: id, kind: PointerDeviceKind.touch, position: p, device: id);

void main() {
  group('filtro de tres gestos', () {
    test('un giro puro no acerca ni desplaza', () {
      final filter = PinchFilter();
      var rotation = 0.0, scroll = 0.0;
      var pan = Offset.zero;
      for (var i = 0; i < 6; i++) {
        final out = filter.apply(_step(turn: 0.12, to: 100.5));
        rotation += out.rotation;
        scroll += out.scroll;
        pan += out.pan;
      }
      expect(rotation, greaterThan(0.3));
      expect(scroll, 0);
      expect(pan, Offset.zero);
    });

    test('un pellizco puro no gira', () {
      final filter = PinchFilter();
      var rotation = 0.0;
      for (var i = 0; i < 6; i++) {
        rotation += filter.apply(_step(from: 100, to: 115, turn: 0.01)).rotation;
      }
      expect(rotation, 0);
    });

    test('un desplazamiento puro no gira', () {
      final filter = PinchFilter();
      var rotation = 0.0;
      for (var i = 0; i < 6; i++) {
        rotation += filter
            .apply(_step(move: const Offset(0, 25), turn: 0.01))
            .rotation;
      }
      expect(rotation, 0);
    });

    test('un giro chico es temblor y no se aplica', () {
      final filter = PinchFilter();
      final out = filter.apply(_step(turn: 0.02));
      expect(out.rotation, 0);
    });

    test('dos gestos a la vez pasan si son parecidos', () {
      final filter = PinchFilter();
      final out = filter.apply(_step(from: 100, to: 130, turn: 0.5));
      expect(out.scroll, isNot(0));
      expect(out.rotation, isNot(0));
    });

    test('el rastreador mide el giro con signo y cruza pi sin saltar', () {
      final tracker = PinchTracker(const Offset(100, 400), const Offset(300, 400));
      final cw = tracker.update(const Offset(100, 380), const Offset(300, 420))!;
      expect(cw.angleDelta, greaterThan(0));
      final back = PinchTracker(const Offset(300, 399), const Offset(100, 401));
      final step = back.update(const Offset(300, 401), const Offset(100, 399))!;
      expect(step.angleDelta.abs(), lessThan(0.1));
    });
  });

  group('giro con dos dedos', () {
    late AssemblyController controller;
    late CameraRig rig;
    late ViewportInput input;

    setUp(() {
      controller = AssemblyController();
      rig = CameraRig();
      input = ViewportInput(controller, rig, isOverTrash: (_) => false);
      input.viewport = const Size(400, 800);
      input.scene = _Scene(controller);
    });

    tearDown(() {
      input.dispose();
      controller.dispose();
    });

    Offset a(double t) =>
        Offset(200 - 50 * math.cos(t), 400 - 50 * math.sin(t));
    Offset b(double t) =>
        Offset(200 + 50 * math.cos(t), 400 + 50 * math.sin(t));

    void twist(int idA, int idB, double total) {
      const steps = 12;
      for (var i = 1; i <= steps; i++) {
        final t = total * i / steps;
        input.onPointerMove(_move(idA, a(t)));
        input.onPointerMove(_move(idB, b(t)));
        input.flush();
      }
    }

    double azimuth() {
      final d = rig.eye - rig.target;
      return math.atan2(d.x, d.z);
    }

    test('sin pieza en la mano, el giro gira la camara', () {
      final before = azimuth();
      input.onPointerDown(_down(1, a(0)));
      input.onPointerDown(_down(2, b(0)));
      twist(1, 2, math.pi / 3);
      rig.update(10);
      // La camara sigue al giro de los dedos sin amplificarlo.
      expect((azimuth() - before).abs(), closeTo(math.pi / 3, 0.25));
      input.onPointerUp(_up(1, a(1)));
      input.onPointerUp(_up(2, b(1)));
    });

    test('el sentido horario sube el azimut', () {
      input.onPointerDown(_down(1, a(0)));
      input.onPointerDown(_down(2, b(0)));
      final start = azimuth();
      twist(1, 2, math.pi / 4);
      rig.update(10);
      final cw = azimuth() - start;
      input.onPointerUp(_up(1, a(1)));
      input.onPointerUp(_up(2, b(1)));
      expect(cw, greaterThan(0));
    });

    test('con una pieza en la mano, el giro la rota de a 90 grados', () {
      controller.beginSpawn(silent: true);
      controller.dragTo([const GridPos(-1, 0, -1)]);
      controller.endDrag();
      input.onPointerDown(_down(1, const Offset(200, 400)));
      input.onPointerMove(_move(1, const Offset(200, 460)));
      input.flush();
      expect(controller.drag, isNotNull);
      final turns0 = controller.drag!.group.anchor.quarterTurns;
      final before = azimuth();
      input.onPointerMove(_move(1, a(0)));
      input.flush();
      input.onPointerDown(_down(2, b(0)));
      twist(1, 2, math.pi / 2);
      rig.update(10);
      final turns1 = controller.drag!.group.anchor.quarterTurns;
      expect((turns1 - turns0) % 4, 1);
      // La camara no se movio con el giro.
      expect(azimuth(), closeTo(before, 1e-6));
      input.onPointerUp(_up(1, a(1)));
      input.onPointerUp(_up(2, b(1)));
      expect(controller.drag, isNull);
    });

    test('un giro chico no rota la pieza', () {
      controller.beginSpawn(silent: true);
      controller.dragTo([const GridPos(-1, 0, -1)]);
      controller.endDrag();
      input.onPointerDown(_down(1, const Offset(200, 400)));
      input.onPointerMove(_move(1, const Offset(200, 460)));
      input.flush();
      final turns0 = controller.drag!.group.anchor.quarterTurns;
      input.onPointerMove(_move(1, a(0)));
      input.flush();
      input.onPointerDown(_down(2, b(0)));
      twist(1, 2, 0.2);
      expect(controller.drag!.group.anchor.quarterTurns, turns0);
      input.onPointerUp(_up(1, a(1)));
      input.onPointerUp(_up(2, b(1)));
    });
  });
}
