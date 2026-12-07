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
}

enum PanelDragIntent { pending, spawn, scroll }

/// Paso de un gesto de dos dedos: cambio de distancia y de punto medio.
final class PinchStep {
  const PinchStep({
    required this.previousDistance,
    required this.distance,
    required this.midpoint,
    required this.midpointDelta,
  });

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
        _midpoint = (a + b) / 2;

  double _distance;
  Offset _midpoint;

  /// Actualiza con las posiciones actuales. Devuelve null si los dedos
  /// quedaron superpuestos (distancia nula): no hay escala medible.
  PinchStep? update(Offset a, Offset b) {
    final distance = (a - b).distance;
    final midpoint = (a + b) / 2;
    final step = distance < 1e-3 || _distance < 1e-3
        ? null
        : PinchStep(
            previousDistance: _distance,
            distance: distance,
            midpoint: midpoint,
            midpointDelta: midpoint - _midpoint,
          );
    _distance = distance;
    _midpoint = midpoint;
    return step;
  }
}

/// Resultado filtrado de un paso de dos dedos.
final class PinchOutput {
  const PinchOutput(this.scroll, this.pan);

  static const none = PinchOutput(0, Offset.zero);

  /// Equivalente de rueda para `CameraRig.zoomAt`.
  final double scroll;

  /// Desplazamiento del punto medio, en pixeles.
  final Offset pan;
}

/// Suaviza y separa el pellizco del desplazamiento de dos dedos.
///
/// - Zona muerta: los cambios menores a unos pixeles se acumulan y no se
///   aplican hasta sumar lo suficiente, para que el temblor no mueva la camara.
/// - Dominio: si uno de los dos movimientos es mucho menor que el otro, se
///   descarta. Un pellizco no desplaza y un desplazamiento no acerca.
/// - Amortiguacion: la salida sigue a la entrada con un promedio movil.
/// - Limite: cada paso de zoom se recorta para que un salto no cruce toda la
///   distancia de la camara.
final class PinchFilter {
  static const double deadZoomPx = 2;
  static const double deadPanPx = 2;
  static const double dominance = 0.4;
  static const double smoothing = 0.5;
  static const double maxScroll = 150;

  double _accZoomPx = 0;
  double _accScroll = 0;
  Offset _accPan = Offset.zero;
  double _scroll = 0;
  Offset _pan = Offset.zero;

  PinchOutput apply(PinchStep step) {
    _accZoomPx += step.distance - step.previousDistance;
    _accScroll += step.scrollDelta;
    _accPan += step.midpointDelta;
    final zoomMag = _accZoomPx.abs();
    final panMag = _accPan.distance;
    var zoom = 0.0;
    var pan = Offset.zero;
    final zoomPast = zoomMag >= deadZoomPx;
    final panPast = panMag >= deadPanPx;
    if (zoomPast && zoomMag >= panMag * dominance) {
      zoom = _accScroll.clamp(-maxScroll, maxScroll);
      _accZoomPx = 0;
      _accScroll = 0;
    } else if (zoomPast) {
      _accZoomPx = 0;
      _accScroll = 0;
    }
    if (panPast && panMag >= zoomMag * dominance) {
      pan = _accPan;
      _accPan = Offset.zero;
    } else if (panPast) {
      _accPan = Offset.zero;
    }
    _scroll += (zoom - _scroll) * smoothing;
    _pan += (pan - _pan) * smoothing;
    return PinchOutput(_scroll, _pan);
  }
}
