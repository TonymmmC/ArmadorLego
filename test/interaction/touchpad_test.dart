import 'dart:math' as math;

import 'package:brick_assembler/application/assembly_controller.dart';
import 'package:brick_assembler/interaction/camera_rig.dart';
import 'package:brick_assembler/interaction/touch_gestures.dart';
import 'package:brick_assembler/interaction/viewport_input.dart';
import 'package:brick_assembler/rendering/brick_scene.dart';
import 'package:flutter/gestures.dart';
import 'package:brick_assembler/ui/panel.dart';
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math_64.dart' as vm;

/// Suelo plano y = 0; sin piezas.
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

PointerScrollEvent _scroll(Offset delta,
        {PointerDeviceKind kind = PointerDeviceKind.trackpad,
        Offset at = const Offset(300, 200)}) =>
    PointerScrollEvent(kind: kind, position: at, scrollDelta: delta);

PointerScaleEvent _pinch(double scale, {Offset at = const Offset(300, 200)}) =>
    PointerScaleEvent(
        kind: PointerDeviceKind.trackpad, position: at, scale: scale);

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
    input.scene = _Floor();
  });

  tearDown(() {
    input.dispose();
    controller.dispose();
  });

  void signal(PointerSignalEvent event) {
    input.onPointerSignal(event);
    GestureBinding.instance.pointerSignalResolver.resolve(event);
  }

  double distance() {
    rig.update(10);
    return rig.distance;
  }

  double azimuth() {
    final d = rig.eye - rig.target;
    return math.atan2(d.x, d.z);
  }

  group('clasificar rueda', () {
    test('mouse siempre hace zoom', () {
      expect(
          TouchGestures.classifyScroll(PointerDeviceKind.mouse, shift: false),
          WheelIntent.wheelZoom);
      expect(
          TouchGestures.classifyScroll(PointerDeviceKind.mouse, shift: true),
          WheelIntent.wheelZoom);
    });

    test('touchpad orbita y con shift desplaza', () {
      expect(
          TouchGestures.classifyScroll(PointerDeviceKind.trackpad,
              shift: false),
          WheelIntent.touchpadOrbit);
      expect(
          TouchGestures.classifyScroll(PointerDeviceKind.trackpad,
              shift: true),
          WheelIntent.touchpadPan);
    });

    test('pellizco: escala mayor que 1 acerca', () {
      expect(TouchGestures.pinchScrollDelta(1.2), lessThan(0));
      expect(TouchGestures.pinchScrollDelta(0.8), greaterThan(0));
      expect(TouchGestures.pinchScrollDelta(1), 0);
    });
  });

  test('rueda de mouse sigue haciendo zoom', () {
    final start = distance();
    signal(
        _scroll(const Offset(0, -120), kind: PointerDeviceKind.mouse));
    expect(distance(), lessThan(start));
    signal(
        _scroll(const Offset(0, 240), kind: PointerDeviceKind.mouse));
    expect(distance(), greaterThan(start));
  });

  test('pellizco abre: acerca la camara sin orbitar', () {
    final start = distance();
    final az = azimuth();
    signal(_pinch(1.3));
    expect(distance(), lessThan(start));
    expect(azimuth(), closeTo(az, 1e-6));
  });

  test('pellizco cierra: aleja la camara', () {
    final start = distance();
    signal(_pinch(0.7));
    expect(distance(), greaterThan(start));
  });

  test('el pellizco ancla el zoom al cursor', () {
    // Cursor lejos del centro: el objetivo se acerca al punto bajo el cursor.
    signal(_pinch(1.5, at: const Offset(380, 100)));
    final moved = rig.target;
    distance();
    expect(rig.target.x, greaterThan(moved.x));
  });

  test('deslizar dos dedos orbita sin cambiar la distancia', () {
    final start = distance();
    final az = azimuth();
    signal(_scroll(const Offset(-30, 0)));
    expect(distance(), closeTo(start, 1e-6));
    expect(azimuth(), isNot(closeTo(az, 1e-3)));
  });

  test('deslizar con dedos a la derecha gira como arrastrar a la derecha', () {
    final other = CameraRig();
    other.orbit(30, 0);
    other.update(10);
    signal(_scroll(const Offset(-30, 0)));
    rig.update(10);
    expect(rig.eye.x, closeTo(other.eye.x, 1e-6));
    expect(rig.eye.z, closeTo(other.eye.z, 1e-6));
  });

  test('shift y deslizar desplaza sin orbitar', () async {
    final start = distance();
    final az = azimuth();
    final before = rig.target;
    await simulateKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    try {
      signal(_scroll(const Offset(-60, 0)));
    } finally {
      await simulateKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    }
    rig.update(10);
    expect(rig.distance, closeTo(start, 1e-6));
    expect(azimuth(), closeTo(az, 1e-6));
    expect((rig.target - before).length, greaterThan(0.1));
  });

  group('rueda sobre la interfaz', () {
    Future<void> pumpScene(WidgetTester tester) async {
      await tester.pumpWidget(Directionality(
        textDirection: TextDirection.ltr,
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerSignal: input.onPointerSignal,
          child: Stack(children: [
            Positioned.fill(child: const SizedBox.expand()),
            Positioned(
              left: 0,
              top: 0,
              width: 100,
              height: 400,
              child: ListView(
                key: const Key('panel'),
                children: [
                  for (var i = 0; i < 40; i++)
                    SizedBox(height: 50, child: Text('$i')),
                ],
              ),
            ),
          ]),
        ),
      ));
    }

    testWidgets('la rueda sobre un panel con scroll no mueve la camara',
        (tester) async {
      await pumpScene(tester);
      final start = distance();
      final pointer = TestPointer(1, PointerDeviceKind.mouse);
      pointer.hover(const Offset(50, 100));
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, 120)));
      await tester.pump();
      expect(distance(), start);
    });

    testWidgets('la rueda sobre la escena hace zoom', (tester) async {
      await pumpScene(tester);
      final start = distance();
      final pointer = TestPointer(1, PointerDeviceKind.mouse);
      pointer.hover(const Offset(500, 300));
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, -120)));
      await tester.pump();
      expect(distance(), lessThan(start));
    });

    testWidgets('un panel fijo reclama la rueda y la escena sigue haciendo zoom',
        (tester) async {
      await tester.pumpWidget(ShadApp(
        home: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerSignal: input.onPointerSignal,
          child: Stack(children: [
            const Positioned.fill(child: SizedBox.expand()),
            Positioned(
              left: 0,
              top: 0,
              width: 100,
              height: 100,
              child: FloatingPanel(
                onClaim: input.claimUi,
                child: const Text('panel'),
              ),
            ),
          ]),
        ),
      ));
      final start = distance();
      final pointer = TestPointer(1, PointerDeviceKind.mouse);
      pointer.hover(const Offset(50, 50));
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, -120)));
      await tester.pump();
      expect(distance(), start);
      pointer.hover(const Offset(500, 300));
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, -120)));
      await tester.pump();
      expect(distance(), lessThan(start));
    });
  });
}
