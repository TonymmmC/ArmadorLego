import 'dart:math' as math;

import 'package:brick_assembler/interaction/camera_rig.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math_64.dart' as vm;

void main() {
  CameraRig framed(double distance, {vm.Vector3? center}) {
    final rig = CameraRig();
    rig.frame(center ?? vm.Vector3.zero(), distance);
    rig.update(10);
    return rig;
  }

  double horizontal(CameraRig rig, [vm.Vector3? from]) {
    final d = rig.target - (from ?? vm.Vector3.zero());
    return math.sqrt(d.x * d.x + d.z * d.z);
  }

  test('zoom extremo acotado segun el encuadre', () {
    final rig = framed(30);
    for (var i = 0; i < 200; i++) {
      rig.zoomAt(300, null);
    }
    rig.update(10);
    expect(rig.distance, closeTo(30 * CameraRig.zoomOutPerFrame, 1e-6));
    for (var i = 0; i < 200; i++) {
      rig.zoomAt(-300, null);
    }
    rig.update(10);
    expect(rig.distance, CameraRig.minDistance);
  });

  test('desplazar lejos de la base queda acotado', () {
    final rig = framed(40);
    for (var i = 0; i < 400; i++) {
      rig.pan(300, 100, 800);
    }
    rig.update(10);
    expect(horizontal(rig), lessThanOrEqualTo(40 * CameraRig.panReachPerFrame + 1e-6));
  });

  test('el desplazamiento se mide desde el centro del encuadre', () {
    final center = vm.Vector3(20, 3, -15);
    final rig = framed(40, center: center);
    for (var i = 0; i < 400; i++) {
      rig.pan(-300, 0, 800);
    }
    rig.update(10);
    expect(horizontal(rig, center),
        lessThanOrEqualTo(40 * CameraRig.panReachPerFrame + 1e-6));
  });

  test('se puede mirar desde abajo sin voltear la camara', () {
    final rig = framed(40);
    for (var i = 0; i < 200; i++) {
      rig.orbit(0, -50);
    }
    rig.update(10);
    expect(rig.eye.y, lessThan(0));
    // Casi en el polo inferior, sin pasarlo: el vector arriba nunca es
    // paralelo a la vista.
    final look = (rig.target - rig.eye)..normalize();
    expect(look.dot(vm.Vector3(0, 1, 0)).abs(), lessThan(1 - 1e-4));
    // Seguir arrastrando no cruza el polo.
    for (var i = 0; i < 200; i++) {
      rig.orbit(0, -50);
    }
    rig.update(10);
    expect(rig.eye.y, greaterThanOrEqualTo(-rig.distance));
    expect(rig.eye.y / rig.distance, closeTo(-math.sin(CameraRig.maxPitch), 1e-6));
    // Y del polo inferior al superior en un solo gesto.
    for (var i = 0; i < 400; i++) {
      rig.orbit(0, 50);
    }
    rig.update(10);
    expect(rig.eye.y / rig.distance, closeTo(math.sin(CameraRig.maxPitch), 1e-6));
  });

  test('frame con lift desde abajo no produce valores invalidos', () {
    final rig = CameraRig();
    for (var i = 0; i < 300; i++) {
      rig.orbit(0, -50);
    }
    rig.frame(vm.Vector3.zero(), 40, lift: 0.12);
    rig.update(10);
    expect(rig.target.x.isFinite && rig.target.y.isFinite && rig.target.z.isFinite,
        isTrue);
  });

  test('frame de un modelo grande no se recorta', () {
    final rig = CameraRig();
    final center = vm.Vector3(5, 12, -4);
    rig.frame(center, 200);
    rig.update(10);
    expect(rig.distance, CameraRig.maxDistance);
    expect(rig.target.x, closeTo(5, 1e-6));
    expect(rig.target.y, closeTo(12, 1e-6));
    expect(rig.target.z, closeTo(-4, 1e-6));
    rig.zoomAt(300, null);
    rig.update(10);
    expect(rig.distance, greaterThanOrEqualTo(CameraRig.maxDistance));
  });

  test('frame con lift conserva el centro dentro del alcance', () {
    final plain = framed(40);
    final lifted = CameraRig()..frame(vm.Vector3.zero(), 40, lift: 0.12);
    lifted.update(10);
    expect(lifted.distance, plain.distance);
    expect(horizontal(lifted), greaterThan(0));
  });

  test('sin encuadre rigen los limites fijos', () {
    final rig = CameraRig();
    for (var i = 0; i < 100; i++) {
      rig.zoomAt(300, null);
    }
    rig.update(10);
    expect(rig.distance, CameraRig.maxDistance);
  });

  test('el punto de giro llega a las cuatro esquinas de una base de 48x48', () {
    // Encuadre estrecho: el disco solo no alcanzaria la esquina.
    for (final corner in [
      vm.Vector3(24, 0, 24),
      vm.Vector3(-24, 0, 24),
      vm.Vector3(24, 0, -24),
      vm.Vector3(-24, 0, -24),
    ]) {
      final rig = CameraRig()
        ..setBase(48, 48)
        ..frame(vm.Vector3.zero(), 20);
      rig.focus(corner);
      rig.update(10);
      expect(rig.target.x, closeTo(corner.x, 1e-6));
      expect(rig.target.z, closeTo(corner.z, 1e-6));
    }
  });
}
