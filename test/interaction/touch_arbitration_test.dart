import 'package:brick_assembler/application/assembly_controller.dart';
import 'package:brick_assembler/domain/grid.dart';
import 'package:brick_assembler/interaction/camera_rig.dart';
import 'package:brick_assembler/interaction/touch_gestures.dart';
import 'package:brick_assembler/interaction/viewport_input.dart';
import 'package:brick_assembler/rendering/brick_scene.dart';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math_64.dart' as vm;

/// Escena falsa: el suelo es el plano y = 0 y una pieza ocupa el centro.
final class _FakeScene implements ScenePicker {
  _FakeScene(this.controller);

  final AssemblyController controller;
  double _x = 0, _z = 0;
  int picks = 0;

  @override
  bool get belowFloor => false;

  @override
  vm.Vector3? groundAt(double ndcX, double ndcY) =>
      vm.Vector3(ndcX * 10, 0, -ndcY * 10);

  @override
  vm.Vector3? rayAtHeight(double y) => vm.Vector3(_x, y, _z);

  @override
  ScenePick? pick(double ndcX, double ndcY, {Set<int> ignore = const {}}) {
    picks++;
    _x = ndcX * 10;
    _z = -ndcY * 10;
    final center = ndcX.abs() < 0.1 && ndcY.abs() < 0.1;
    final bricks = controller.assembly.bricks
        .where((b) => !ignore.contains(b.id))
        .toList();
    if (center && bricks.isNotEmpty) {
      return ScenePick(vm.Vector3(_x, 0.4, _z), brickId: bricks.first.id);
    }
    return ScenePick(vm.Vector3(_x, 0, _z));
  }
}

PointerDownEvent _down(int id, Offset p) => PointerDownEvent(
    pointer: id, kind: PointerDeviceKind.touch, position: p, device: id);
PointerMoveEvent _move(int id, Offset p, {Offset delta = Offset.zero}) =>
    PointerMoveEvent(
        pointer: id,
        kind: PointerDeviceKind.touch,
        position: p,
        delta: delta,
        device: id);
PointerUpEvent _up(int id, Offset p) =>
    PointerUpEvent(pointer: id, kind: PointerDeviceKind.touch, position: p, device: id);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AssemblyController controller;
  late CameraRig rig;
  late ViewportInput input;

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

  void placeCenterBrick() {
    controller.beginSpawn(silent: true);
    controller.dragTo([const GridPos(-1, 0, -1)]);
    controller.endDrag();
  }

  double distanceAfterSettling() {
    input.flush();
    rig.update(10);
    return rig.distance;
  }

  test('separar los dedos acerca la camara y no orbita', () {
    double azimuth() {
      final d = rig.eye - rig.target;
      return math.atan2(d.x, d.z);
    }

    double elevation() {
      final d = rig.eye - rig.target;
      return math.atan2(d.y, math.sqrt(d.x * d.x + d.z * d.z));
    }

    final azimuth0 = azimuth();
    final elevation0 = elevation();
    input.onPointerDown(_down(1, const Offset(150, 400)));
    input.onPointerDown(_down(2, const Offset(250, 400)));
    final start = distanceAfterSettling();
    input.onPointerMove(_move(1, const Offset(100, 400)));
    input.onPointerMove(_move(2, const Offset(300, 400)));
    expect(distanceAfterSettling(), lessThan(start));
    // Mismo punto medio: sin desplazamiento ni giro.
    expect(azimuth(), closeTo(azimuth0, 1e-6));
    expect(elevation(), closeTo(elevation0, 1e-6));
    input.onPointerUp(_up(1, const Offset(100, 400)));
    input.onPointerUp(_up(2, const Offset(300, 400)));
  });

  test('juntar los dedos aleja la camara', () {
    input.onPointerDown(_down(1, const Offset(100, 400)));
    input.onPointerDown(_down(2, const Offset(300, 400)));
    final start = distanceAfterSettling();
    input.onPointerMove(_move(1, const Offset(170, 400)));
    input.onPointerMove(_move(2, const Offset(230, 400)));
    expect(distanceAfterSettling(), greaterThan(start));
  });

  test('arrastrar con dos dedos desplaza el objetivo sin cambiar la distancia',
      () {
    input.onPointerDown(_down(1, const Offset(150, 400)));
    input.onPointerDown(_down(2, const Offset(250, 400)));
    final before = rig.target;
    final start = distanceAfterSettling();
    input.onPointerMove(_move(1, const Offset(150, 500)));
    input.onPointerMove(_move(2, const Offset(250, 500)));
    input.flush();
    rig.update(10);
    expect(rig.distance, closeTo(start, 1e-6));
    expect((rig.target - before).length, greaterThan(0.1));
  });

  test('el segundo dedo no suelta la pieza: se coloca al soltar los dos', () {
    placeCenterBrick();
    // Dedo 1 sobre la pieza y la arrastra.
    input.onPointerDown(_down(1, const Offset(200, 400)));
    input.onPointerMove(_move(1, const Offset(260, 330)));
    input.onPointerMove(_move(1, const Offset(300, 300)));
    input.flush();
    expect(controller.drag, isNotNull);
    final carriedOrigin = controller.drag!.group.anchor.origin;
    // Aparece el segundo dedo: la pieza sigue en la mano, quieta.
    input.onPointerDown(_down(2, const Offset(100, 600)));
    expect(controller.drag, isNotNull);
    expect(controller.drag!.group.anchor.origin, carriedOrigin);
    // Con un dedo suelto sigue en la mano.
    input.onPointerUp(_up(1, const Offset(300, 300)));
    expect(controller.drag, isNotNull);
    // Al soltar el ultimo se coloca donde estaba.
    input.onPointerUp(_up(2, const Offset(100, 600)));
    expect(controller.drag, isNull);
    expect(controller.assembly.brickCount, 1);
    expect(controller.assembly.bricks.single.origin, carriedOrigin);
  });

  test('soltar un dedo no dispara acciones ni mueve la camara', () {
    placeCenterBrick();
    input.onPointerDown(_down(1, const Offset(150, 100)));
    input.onPointerDown(_down(2, const Offset(250, 100)));
    input.onPointerMove(_move(1, const Offset(120, 100)));
    input.onPointerMove(_move(2, const Offset(280, 100)));
    input.flush();
    rig.update(10);
    final eye = rig.eye;
    final target = rig.target;
    input.onPointerUp(_up(1, const Offset(120, 100)));
    // El dedo que queda se mueve sobre la pieza: nada ocurre.
    input.onPointerMove(_move(2, const Offset(200, 400)));
    input.onPointerMove(_move(2, const Offset(210, 420)));
    input.flush();
    input.flush();
    rig.update(10);
    expect(controller.drag, isNull);
    expect(controller.hovered, isNull);
    expect(rig.target, target);
    expect((rig.eye - eye).length, lessThan(1e-9));
    input.onPointerUp(_up(2, const Offset(210, 420)));
    expect(controller.assembly.brickCount, 1);
  });

  test('volver a apoyar el segundo dedo retoma el pellizco sin saltos', () {
    input.onPointerDown(_down(1, const Offset(150, 400)));
    input.onPointerDown(_down(2, const Offset(250, 400)));
    input.onPointerMove(_move(2, const Offset(300, 400)));
    input.onPointerUp(_up(2, const Offset(300, 400)));
    final start = distanceAfterSettling();
    final target = rig.target;
    input.onPointerDown(_down(3, const Offset(260, 400)));
    expect(distanceAfterSettling(), closeTo(start, 1e-9));
    input.flush();
    rig.update(10);
    expect((rig.target - target).length, lessThan(1e-9));
    input.onPointerMove(_move(3, const Offset(340, 400)));
    expect(distanceAfterSettling(), lessThan(start));
  });

  test('un tercer dedo se ignora', () {
    input.onPointerDown(_down(1, const Offset(150, 400)));
    input.onPointerDown(_down(2, const Offset(250, 400)));
    input.onPointerDown(_down(3, const Offset(50, 50)));
    final start = distanceAfterSettling();
    input.onPointerMove(_move(3, const Offset(10, 10)));
    expect(distanceAfterSettling(), closeTo(start, 1e-9));
    expect(controller.drag, isNull);
  });

  test('un dedo en vacio orbita y al soltar no deja estado', () {
    final before = rig.eye;
    input.onPointerDown(_down(1, const Offset(100, 100)));
    input.onPointerMove(_move(1, const Offset(160, 100),
        delta: const Offset(60, 0)));
    input.onPointerUp(_up(1, const Offset(160, 100)));
    input.flush();
    rig.update(10);
    expect((rig.eye - before).length, greaterThan(0.1));
    // El siguiente toque vuelve a funcionar.
    input.onPointerDown(_down(2, const Offset(100, 100)));
    input.onPointerMove(_move(2, const Offset(100, 160),
        delta: const Offset(0, 60)));
    input.onPointerUp(_up(2, const Offset(100, 160)));
  });

  test('los eventos de movimiento se juntan en un calculo por cuadro', () {
    final scene = _FakeScene(controller);
    input.scene = scene;
    placeCenterBrick();
    input.onPointerDown(_down(1, const Offset(200, 400)));
    final before = scene.picks;
    for (var i = 1; i <= 30; i++) {
      input.onPointerMove(_move(1, Offset(200.0 + i * 3, 400.0 - i * 2)));
    }
    // Sin cuadro de por medio, la punteria no se recalcula.
    expect(scene.picks - before, lessThan(5));
    input.flush();
    expect(scene.picks - before, lessThan(10));
    input.onPointerUp(_up(1, const Offset(290, 340)));
    expect(controller.drag, isNull);
  });

  test('con un dedo la pieza apunta un dedo de ancho sobre el toque', () {
    expect(TouchGestures.liftPixels, inInclusiveRange(40, 56));
    placeCenterBrick();
    input.onPointerDown(_down(1, const Offset(200, 400)));
    input.onPointerMove(
        _move(1, const Offset(200, 600), delta: const Offset(0, 200)));
    input.flush();
    final anchor = controller.drag!.group.anchor;
    // Rayo falso: z = (1 - 2 * y / 800) * -10 * -1 con y = toque - desfase.
    double zAt(double y) => (2 * y / 800 - 1) * 10;
    int snapped(double y) =>
        2 * (((zAt(y) - anchor.spanZ / 2) * 2) / 2).round();
    expect(anchor.origin.z, snapped(600 - TouchGestures.liftPixels));
    expect(anchor.origin.z, isNot(snapped(600)));
    input.onPointerUp(_up(1, const Offset(200, 600)));
  });

  void stackAtCenter(int n) {
    final h = controller.selectedType.heightPlates;
    for (var i = 0; i < n; i++) {
      controller.beginSpawn(silent: true);
      controller.dragTo([GridPos(-1, i * h, -1)]);
      controller.endDrag();
    }
  }

  group('que toma un dedo', () {
    test('una pila chica se toma completa', () {
      stackAtCenter(3);
      input.onPointerDown(_down(1, const Offset(200, 400)));
      input.onPointerMove(
          _move(1, const Offset(200, 460), delta: const Offset(0, 60)));
      expect(controller.drag, isNotNull);
      expect(controller.draggedIds.length, 3);
      input.onPointerUp(_up(1, const Offset(200, 460)));
    });

    test('una base de cientos de piezas no se toma: gira la camara', () {
      stackAtCenter(TouchGestures.maxGrabStack + 2);
      final before = rig.eye.clone();
      input.onPointerDown(_down(1, const Offset(200, 400)));
      input.onPointerMove(
          _move(1, const Offset(260, 400), delta: const Offset(60, 0)));
      expect(controller.drag, isNull);
      rig.update(10);
      expect((rig.eye - before).length, greaterThan(0.5));
      input.onPointerUp(_up(1, const Offset(260, 400)));
      expect(controller.assembly.brickCount, TouchGestures.maxGrabStack + 2);
    });

    test('tocar una base no la selecciona', () {
      stackAtCenter(TouchGestures.maxGrabStack + 2);
      input.onPointerDown(_down(1, const Offset(200, 400)));
      input.onPointerUp(_up(1, const Offset(200, 400)));
      expect(input.selection.value, isNull);
      expect(controller.hovered, isNull);
    });

    test('con el mouse una pila grande se sigue tomando', () {
      stackAtCenter(TouchGestures.maxGrabStack + 2);
      input.onPointerDown(PointerDownEvent(
          pointer: 9,
          kind: PointerDeviceKind.mouse,
          position: const Offset(200, 400),
          buttons: kPrimaryButton));
      input.onPointerMove(PointerMoveEvent(
          pointer: 9,
          kind: PointerDeviceKind.mouse,
          position: const Offset(200, 440),
          delta: const Offset(0, 40),
          buttons: kPrimaryButton));
      expect(controller.drag, isNotNull);
      input.onPointerUp(PointerUpEvent(
          pointer: 9,
          kind: PointerDeviceKind.mouse,
          position: const Offset(200, 440)));
    });
  });
}

