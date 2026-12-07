import 'dart:math' as math;

import 'package:vector_math/vector_math_64.dart';

/// Camara orbital con suavizado exponencial.
///
/// La entrada mueve valores objetivo. `update` acerca los valores visibles
/// al objetivo con `1 - e^(-k*dt)`, independiente de los FPS. Eso da el
/// movimiento fluido sin tirones aunque el mouse mande eventos irregulares.
final class CameraRig {
  CameraRig({
    double yaw = math.pi / 4,
    double pitch = 0.72,
    double distance = 44,
    Vector3? target,
  })  : _goalYaw = yaw,
        _goalPitch = pitch,
        _goalDistance = distance,
        _goalTarget = target ?? Vector3.zero(),
        _yaw = yaw,
        _pitch = pitch,
        _distance = distance,
        _target = (target ?? Vector3.zero()).clone();

  /// Rango simetrico: de mirar desde arriba a mirar desde abajo del piso.
  /// Se queda a 0.05 rad de los polos para que el vector arriba de la
  /// camara nunca sea paralelo a la vista (evita el salto del gimbal).
  static const double maxPitch = math.pi / 2 - 0.05;
  static const double minPitch = -maxPitch;
  static const double minDistance = 4;
  static const double maxDistance = 90;
  static const double sharpness = 14;

  /// El objetivo no se aleja mas de esto del centro de la base ni sube mas
  /// de `maxTargetHeight`: un desplazamiento brusco no deja la vista vacia.
  static const double maxTargetOffset = 60;
  static const double maxTargetHeight = 40;

  /// Alcance de la vista tras `frame`: el zoom y el desplazamiento se miden
  /// contra la distancia de encuadre, que ya depende del tamano de la base o
  /// de la construccion. Sin encuadre rigen los limites fijos de arriba.
  static const double zoomOutPerFrame = 2.2;
  static const double panReachPerFrame = 0.6;
  static const double minPanReach = 8;

  /// Altura minima del ojo sobre el suelo: la camara nunca queda bajo el piso.
  static const double minEyeHeight = 0.5;

  /// Margen del desplazamiento alrededor de la base, en studs.
  static const double baseMargin = 4;

  Vector3? _frameCenter;
  double? _frameDistance;
  double _baseHalfWidth = 0, _baseHalfDepth = 0;

  /// Medidas de la base en studs (centrada en el origen). Se aplican en el
  /// proximo movimiento de camara.
  void setBase(int width, int depth) {
    _baseHalfWidth = width / 2;
    _baseHalfDepth = depth / 2;
  }

  double _goalYaw, _goalPitch, _goalDistance;
  final Vector3 _goalTarget;
  double _yaw, _pitch, _distance;
  final Vector3 _target;

  Vector3 get target => _target.clone();
  double get distance => _distance;

  Vector3 get eye => _target + _offset(_yaw, _pitch, _distance);

  void orbit(double dxPixels, double dyPixels) {
    _goalYaw -= dxPixels * 0.006;
    _goalPitch = (_goalPitch + dyPixels * 0.005).clamp(minPitch, maxPitch);
    _clampView();
  }

  /// Desplaza el objetivo en el plano de la pantalla, a escala de la vista.
  void pan(double dxPixels, double dyPixels, double viewportHeight) {
    final worldPerPixel = _goalDistance * 0.83 / viewportHeight;
    final forward = -_offset(_goalYaw, _goalPitch, 1);
    final right = forward.cross(Vector3(0, 1, 0))..normalize();
    final up = right.cross(forward)..normalize();
    _goalTarget
      ..addScaled(right, -dxPixels * worldPerPixel)
      ..addScaled(up, dyPixels * worldPerPixel);
    _clampView();
  }

  /// Distancia maxima de zoom: la fija, o la del encuadre por un margen.
  /// Es mayor que la distancia de `frame`, asi que nunca la recorta.
  double get _zoomLimit {
    final framed = _frameDistance;
    if (framed == null) return maxDistance;
    return framed * zoomOutPerFrame;
  }

  /// Se aplica tras cualquier movimiento: distancia, punto de giro dentro
  /// de la base (o del modelo) con margen, y ojo sobre el suelo.
  void _clampView() {
    _goalDistance = _goalDistance.clamp(minDistance, _zoomLimit);
    _clampTarget();
    final center = _frameCenter, framed = _frameDistance;
    if (center != null && framed != null) {
      final reach = math.max(minPanReach, framed * panReachPerFrame);
      final dx = _goalTarget.x - center.x, dz = _goalTarget.z - center.z;
      final far = math.sqrt(dx * dx + dz * dz);
      // Alcance = union del encuadre (disco) y de la base real (rectangulo
      // con margen): toda la base queda alcanzable. Fuera de ambos, el
      // objetivo vuelve al borde mas cercano.
      final halfW = _baseHalfWidth + baseMargin;
      final halfD = _baseHalfDepth + baseMargin;
      final inBase = _goalTarget.x.abs() <= halfW && _goalTarget.z.abs() <= halfD;
      if (far > reach && !inBase) {
        final k = reach / far;
        final discX = center.x + dx * k, discZ = center.z + dz * k;
        final rectX = _goalTarget.x.clamp(-halfW, halfW);
        final rectZ = _goalTarget.z.clamp(-halfD, halfD);
        final toDisc = (discX - _goalTarget.x).abs() + (discZ - _goalTarget.z).abs();
        final toRect = (rectX - _goalTarget.x).abs() + (rectZ - _goalTarget.z).abs();
        _goalTarget
          ..x = toDisc <= toRect ? discX : rectX
          ..z = toDisc <= toRect ? discZ : rectZ;
      }
    }
    final lowest = math.asin(
        ((minEyeHeight - _goalTarget.y) / _goalDistance).clamp(-1.0, 1.0));
    if (_goalPitch < lowest) _goalPitch = lowest;
  }

  void _clampTarget() {
    _goalTarget
      ..x = _goalTarget.x.clamp(-maxTargetOffset, maxTargetOffset)
      ..z = _goalTarget.z.clamp(-maxTargetOffset, maxTargetOffset)
      ..y = _goalTarget.y.clamp(0.0, maxTargetHeight);
  }

  /// Zoom hacia `anchor`: el punto bajo el cursor queda fijo en pantalla.
  void zoomAt(double scrollDelta, Vector3? anchor) {
    final factor = math.exp(scrollDelta * 0.0012);
    final next = (_goalDistance * factor).clamp(minDistance, _zoomLimit);
    final applied = next / _goalDistance;
    if (anchor != null) {
      _goalTarget.setFrom(anchor + (_goalTarget - anchor) * applied);
    }
    _goalDistance = next;
    _clampView();
  }

  /// Gira la vista alrededor del centro. Positivo: la escena gira en el
  /// sentido de las agujas del reloj, visto desde arriba.
  void twist(double radians) => _goalYaw += radians;

  void focus(Vector3 point) {
    _goalTarget.setFrom(point);
    _clampView();
  }

  /// Encuadra una construccion: objetivo en `center` y distancia dentro de los limites.
  ///
  /// `lift` sube la construccion en pantalla esa fraccion del alto de la
  /// vista: deja el modelo centrado en la zona que no tapan los paneles. El
  /// objetivo se acerca a la camara en horizontal, sin bajar de altura.
  void frame(Vector3 center, double distance, {double lift = 0}) {
    _frameCenter = center.clone();
    _frameDistance = distance.clamp(minDistance, maxDistance);
    _goalTarget.setFrom(center);
    _goalDistance = distance.clamp(minDistance, maxDistance);
    if (lift != 0) {
      final amount = lift * 0.83 * _goalDistance / math.sin(_goalPitch);
      _goalTarget
        ..x += math.sin(_goalYaw) * amount
        ..z += math.cos(_goalYaw) * amount;
      _clampTarget();
    }
    _clampView();
  }

  /// Avanza el suavizado. Devuelve true si la camara se movio.
  bool update(double dt) {
    final t = 1 - math.exp(-sharpness * dt);
    final moving = (_goalYaw - _yaw).abs() > 1e-4 ||
        (_goalPitch - _pitch).abs() > 1e-4 ||
        (_goalDistance - _distance).abs() > 1e-3 ||
        (_goalTarget - _target).length2 > 1e-6;
    _yaw += (_goalYaw - _yaw) * t;
    _pitch += (_goalPitch - _pitch) * t;
    _distance += (_goalDistance - _distance) * t;
    _target.add((_goalTarget - _target) * t);
    return moving;
  }

  static Vector3 _offset(double yaw, double pitch, double distance) => Vector3(
        math.cos(pitch) * math.sin(yaw),
        math.sin(pitch),
        math.cos(pitch) * math.cos(yaw),
      )..scale(distance);
}
