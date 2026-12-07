import 'package:brick_assembler/interaction/camera_rig.dart';
import 'package:brick_assembler/interaction/touch_gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math_64.dart' as vm;

PinchStep _step({double from = 100, double to = 100, Offset move = Offset.zero}) =>
    PinchStep(
      previousDistance: from,
      distance: to,
      midpoint: const Offset(200, 400),
      midpointDelta: move,
    );

void main() {
  test('un temblor de un pixel no mueve la camara', () {
    final filter = PinchFilter();
    final out = filter.apply(_step(to: 100.5, move: const Offset(0.4, 0.3)));
    expect(out.scroll, 0);
    expect(out.pan, Offset.zero);
  });

  test('los cambios chicos se acumulan hasta pasar la zona muerta', () {
    final filter = PinchFilter();
    var total = 0.0;
    for (var i = 0; i < 6; i++) {
      total += filter.apply(_step(from: 100, to: 100.6)).scroll;
    }
    expect(total, isNot(0));
  });

  test('un pellizco puro no desplaza', () {
    final filter = PinchFilter();
    var pan = Offset.zero;
    for (var i = 0; i < 5; i++) {
      pan += filter.apply(_step(from: 100, to: 120, move: const Offset(1, 0))).pan;
    }
    expect(pan.distance, 0);
  });

  test('un desplazamiento puro no acerca', () {
    final filter = PinchFilter();
    var scroll = 0.0;
    var pan = Offset.zero;
    for (var i = 0; i < 5; i++) {
      final out =
          filter.apply(_step(from: 100, to: 101, move: const Offset(0, 20)));
      scroll += out.scroll;
      pan += out.pan;
    }
    expect(scroll, 0);
    expect(pan.dy, greaterThan(0));
  });

  test('pellizco y desplazamiento a la vez pasan los dos', () {
    final filter = PinchFilter();
    final out = filter.apply(_step(from: 100, to: 130, move: const Offset(0, 25)));
    expect(out.scroll, isNot(0));
    expect(out.pan.dy, greaterThan(0));
  });

  test('la salida se amortigua: un salto grande no pasa entero', () {
    final filter = PinchFilter();
    final out = filter.apply(_step(from: 100, to: 400));
    expect(out.scroll.abs(), lessThanOrEqualTo(PinchFilter.maxScroll));
    expect(out.scroll.abs(), lessThan(PinchFilter.maxScroll));
    expect(out.scroll, lessThan(0));
  });

  test('la camara no sale de sus limites de distancia ni de desplazamiento', () {
    final rig = CameraRig();
    for (var i = 0; i < 50; i++) {
      rig.zoomAt(-300, vm.Vector3.zero());
    }
    rig.update(10);
    expect(rig.distance, CameraRig.minDistance);
    for (var i = 0; i < 80; i++) {
      rig.zoomAt(300, null);
    }
    rig.update(10);
    expect(rig.distance, CameraRig.maxDistance);
    for (var i = 0; i < 400; i++) {
      rig.pan(300, 0, 800);
    }
    rig.update(10);
    expect(rig.target.x.abs(), lessThanOrEqualTo(CameraRig.maxTargetOffset + 1e-6));
    expect(rig.target.z.abs(), lessThanOrEqualTo(CameraRig.maxTargetOffset + 1e-6));
  });
}
