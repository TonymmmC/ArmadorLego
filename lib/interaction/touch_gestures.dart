import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/painting.dart' show Axis;

/// Logica pura de gestos tactiles: sin widgets ni motor 3D, probada en test.
abstract final class TouchGestures {
  /// Desplazamiento maximo para que un toque siga siendo toque. El dedo
  /// tiembla mas que el mouse.
  static const double tapSlop = 10;

  /// Distancia sobre el dedo a la que apunta la pieza arrastrada: cerca de
  /// un dedo de ancho, lo justo para que el dedo no tape el punto de encaje.
  static const double liftPixels = 48;

  /// Con un dedo, una pieza con mas piezas encima que esto es una base (la
  /// calle o el piso de una ciudad): no se toma ni se selecciona, el dedo
  /// gira la camara como sobre el suelo.
  static const int maxGrabStack = 60;

  /// Pendiente de `CameraRig.zoomAt`: factor = exp(delta * 0.0012).
  static const double _zoomSensitivity = 0.0012;

  /// Ventana maxima entre dos toques para contar como doble toque.
  static const Duration doubleTap = Duration(milliseconds: 350);

  static bool exceedsSlop(Offset total) => total.distance > tapSlop;

  /// Intencion al arrastrar desde una pieza del panel.
  ///
  /// El panel inferior lista en horizontal: sacar la pieza es arrastrar hacia
  /// arriba (`Axis.vertical`). El panel lateral izquierdo lista en vertical:
  /// sacarla es arrastrar hacia la derecha (`Axis.horizontal`). El arrastre
  /// a lo largo de la lista la desplaza.
  static PanelDragIntent classifyPanelDrag(Offset total,
      {required Axis spawnAxis}) {
    if (!exceedsSlop(total)) return PanelDragIntent.pending;
    final vertical = total.dy.abs() > total.dx.abs();
    final out = switch (spawnAxis) {
      Axis.vertical => vertical && total.dy < 0,
      Axis.horizontal => !vertical && total.dx > 0,
    };
    return out ? PanelDragIntent.spawn : PanelDragIntent.scroll;
  }

  /// Valor de rueda equivalente a un cambio de distancia entre los dedos.
  /// Separar los dedos (cur > prev) acerca la camara: delta negativo.
  static double zoomScrollDelta(double previous, double current) {
    if (previous <= 0 || current <= 0) return 0;
    return math.log(previous / current) / _zoomSensitivity;
  }

  /// Valor de rueda equivalente a un pellizco de touchpad. El navegador
  /// entrega ctrl + rueda como escala: mayor que 1 acerca la camara.
  static double pinchScrollDelta(double scale) => zoomScrollDelta(1, scale);

  /// Que hace un evento de rueda. El motor web marca como `trackpad` los
  /// deslizamientos de dos dedos (deltas finos y continuos). Todo lo demas,
  /// incluido Firefox que no los distingue, se trata como rueda de mouse.
  static WheelIntent classifyScroll(PointerDeviceKind kind,
      {required bool shift}) {
    if (kind != PointerDeviceKind.trackpad) return WheelIntent.wheelZoom;
    return shift ? WheelIntent.touchpadPan : WheelIntent.touchpadOrbit;
  }
}

enum WheelIntent { wheelZoom, touchpadOrbit, touchpadPan }

enum PanelDragIntent { pending, spawn, scroll }

/// Paso de un gesto de dos dedos: cambio de distancia, de punto medio y de
/// angulo de la recta que une los dedos.
final class PinchStep {
  const PinchStep({
    required this.previousDistance,
    required this.distance,
    required this.midpoint,
    required this.midpointDelta,
    this.angleDelta = 0,
  });

  /// Giro de la recta entre los dedos en radianes. Positivo = sentido de las
  /// agujas del reloj en pantalla.
  final double angleDelta;

  final double previousDistance;
  final double distance;
  final Offset midpoint;
  final Offset midpointDelta;

  double get scrollDelta =>
      TouchGestures.zoomScrollDelta(previousDistance, distance);
}

/// Sigue dos dedos y entrega el cambio entre una lectura y la siguiente.
final class PinchTracker {
  PinchTracker(Offset a, Offset b)
      : _distance = (a - b).distance,
        _midpoint = (a + b) / 2,
        _angle = _angleOf(a, b);

  double _distance;
  Offset _midpoint;
  double _angle;

  static double _angleOf(Offset a, Offset b) =>
      math.atan2(b.dy - a.dy, b.dx - a.dx);

  /// Actualiza con las posiciones actuales. Devuelve null si los dedos
  /// quedaron superpuestos (distancia nula): no hay escala medible.
  PinchStep? update(Offset a, Offset b) {
    final distance = (a - b).distance;
    final midpoint = (a + b) / 2;
    final angle = _angleOf(a, b);
    var turn = angle - _angle;
    // Cruzar el limite de -pi a pi no es un giro grande.
    if (turn > math.pi) turn -= 2 * math.pi;
    if (turn < -math.pi) turn += 2 * math.pi;
    final step = distance < 1e-3 || _distance < 1e-3
        ? null
        : PinchStep(
            previousDistance: _distance,
            distance: distance,
            midpoint: midpoint,
            midpointDelta: midpoint - _midpoint,
            angleDelta: turn,
          );
    _distance = distance;
    _midpoint = midpoint;
    _angle = angle;
    return step;
  }
}

/// Resultado filtrado de un paso de dos dedos.
final class PinchOutput {
  const PinchOutput(this.scroll, this.pan, [this.rotation = 0]);

  static const none = PinchOutput(0, Offset.zero);

  /// Giro en radianes, positivo en el sentido de las agujas del reloj.
  final double rotation;

  /// Equivalente de rueda para `CameraRig.zoomAt`.
  final double scroll;

  /// Desplazamiento del punto medio, en pixeles.
  final Offset pan;
}

/// Suaviza y separa los tres gestos de dos dedos: pellizco (zoom),
/// desplazamiento y giro.
///
/// - Zona muerta: un movimiento menor a unos pixeles se acumula y no se
///   aplica hasta sumar lo suficiente, para que el temblor no mueva nada.
/// - Dominio: cada movimiento se compara, en pixeles, con el mayor de los
///   tres. Si es mucho menor, se descarta: un pellizco no desplaza ni gira, y
///   un giro no acerca. El giro se mide como el arco que recorre cada dedo.
/// - Amortiguacion: la salida sigue a la entrada con un promedio movil.
/// - Limite: cada paso de zoom se recorta.
final class PinchFilter {
  static const double deadZoomPx = 2;
  static const double deadPanPx = 2;

  /// Arco minimo, en pixeles, que recorre un dedo antes de contar como giro.
  /// Es mayor que las otras zonas muertas: girar sin querer es lo mas facil.
  static const double deadRotatePx = 6;
  static const double dominance = 0.4;
  static const double smoothing = 0.5;
  static const double maxScroll = 150;

  double _accZoomPx = 0;
  double _accScroll = 0;
  Offset _accPan = Offset.zero;
  double _accAngle = 0;
  double _scroll = 0;
  Offset _pan = Offset.zero;
  double _rotation = 0;

  PinchOutput apply(PinchStep step) {
    _accZoomPx += step.distance - step.previousDistance;
    _accScroll += step.scrollDelta;
    _accPan += step.midpointDelta;
    _accAngle += step.angleDelta;
    final zoomMag = _accZoomPx.abs();
    final panMag = _accPan.distance;
    final rotMag = _accAngle.abs() * step.distance / 2;
    final biggest = math.max(zoomMag, math.max(panMag, rotMag));
    var zoom = 0.0;
    var pan = Offset.zero;
    var rotation = 0.0;
    bool wins(double mag, double dead) => mag >= dead && mag >= biggest * dominance;
    if (zoomMag >= deadZoomPx) {
      if (wins(zoomMag, deadZoomPx)) {
        zoom = _accScroll.clamp(-maxScroll, maxScroll);
      }
      _accZoomPx = 0;
      _accScroll = 0;
    }
    if (panMag >= deadPanPx) {
      if (wins(panMag, deadPanPx)) pan = _accPan;
      _accPan = Offset.zero;
    }
    if (rotMag >= deadRotatePx) {
      if (wins(rotMag, deadRotatePx)) rotation = _accAngle;
      _accAngle = 0;
    }
    _scroll += (zoom - _scroll) * smoothing;
    _pan += (pan - _pan) * smoothing;
    _rotation += (rotation - _rotation) * smoothing;
    return PinchOutput(_scroll, _pan, _rotation);
  }
}
