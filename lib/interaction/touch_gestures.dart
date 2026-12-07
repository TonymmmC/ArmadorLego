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
