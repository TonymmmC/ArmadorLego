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

  test('la camara no baja del suelo al orbitar ni al acercar', () {
    final rig = framed(40);
    for (var i = 0; i < 100; i++) {
      rig.orbit(0, -50);
    }
    rig.update(10);
    expect(rig.eye.y, greaterThanOrEqualTo(CameraRig.minEyeHeight - 1e-6));
    for (var i = 0; i < 100; i++) {
      rig.zoomAt(300, null);
      rig.update(10);
      expect(rig.eye.y, greaterThanOrEqualTo(CameraRig.minEyeHeight - 1e-6));
    }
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
