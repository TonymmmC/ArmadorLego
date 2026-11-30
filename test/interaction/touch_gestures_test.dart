import 'dart:math' as math;

import 'package:brick_assembler/interaction/touch_gestures.dart';
import 'package:flutter/painting.dart' show Axis;
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('toque o arrastre', () {
    test('un temblor corto sigue siendo toque', () {
      expect(TouchGestures.exceedsSlop(const Offset(6, 6)), isFalse);
    });

    test('mas alla del margen es arrastre', () {
      expect(TouchGestures.exceedsSlop(const Offset(0, 12)), isTrue);
    });
  });

  group('arrastre desde el panel', () {
    test('sin pasar el margen queda pendiente', () {
      expect(
        TouchGestures.classifyPanelDrag(const Offset(3, -4),
            spawnAxis: Axis.vertical),
        PanelDragIntent.pending,
      );
    });

    test('barra inferior: hacia arriba saca la pieza', () {
      expect(
        TouchGestures.classifyPanelDrag(const Offset(4, -20),
            spawnAxis: Axis.vertical),
        PanelDragIntent.spawn,
      );
    });

    test('barra inferior: horizontal desplaza la lista', () {
      expect(
        TouchGestures.classifyPanelDrag(const Offset(30, -8),
            spawnAxis: Axis.vertical),
        PanelDragIntent.scroll,
      );
    });

    test('barra inferior: hacia abajo no saca la pieza', () {
      expect(
        TouchGestures.classifyPanelDrag(const Offset(2, 25),
            spawnAxis: Axis.vertical),
        PanelDragIntent.scroll,
      );
    });

    test('panel lateral: hacia la derecha saca la pieza', () {
      expect(
        TouchGestures.classifyPanelDrag(const Offset(25, 5),
            spawnAxis: Axis.horizontal),
        PanelDragIntent.spawn,
      );
    });

    test('panel lateral: vertical desplaza la lista', () {
      expect(
        TouchGestures.classifyPanelDrag(const Offset(5, 25),
            spawnAxis: Axis.horizontal),
        PanelDragIntent.scroll,
      );
    });
  });

  group('pellizco', () {
    test('separar los dedos acerca la camara', () {
      final tracker =
          PinchTracker(const Offset(100, 100), const Offset(200, 100));
      final step =
          tracker.update(const Offset(80, 100), const Offset(220, 100))!;
      expect(step.scrollDelta, lessThan(0));
    });

    test('juntar los dedos aleja la camara', () {
      final tracker =
          PinchTracker(const Offset(100, 100), const Offset(300, 100));
      final step =
          tracker.update(const Offset(150, 100), const Offset(250, 100))!;
      expect(step.scrollDelta, greaterThan(0));
    });

    test('duplicar la distancia reduce la distancia de camara a la mitad', () {
      final delta = TouchGestures.zoomScrollDelta(100, 200);
      expect(math.exp(delta * 0.0012), closeTo(0.5, 1e-9));
    });

    test('mover ambos dedos sin cambiar la separacion solo desplaza', () {
      final tracker =
          PinchTracker(const Offset(100, 100), const Offset(200, 100));
      final step =
          tracker.update(const Offset(110, 130), const Offset(210, 130))!;
      expect(step.scrollDelta, closeTo(0, 1e-9));
      expect(step.midpointDelta, const Offset(10, 30));
    });

    test('las lecturas son incrementales', () {
      final tracker =
          PinchTracker(const Offset(0, 0), const Offset(100, 0));
      tracker.update(const Offset(0, 0), const Offset(150, 0));
      final step = tracker.update(const Offset(0, 0), const Offset(150, 0))!;
      expect(step.scrollDelta, closeTo(0, 1e-9));
      expect(step.midpointDelta, Offset.zero);
    });

    test('dedos superpuestos no producen escala', () {
      final tracker =
          PinchTracker(const Offset(100, 100), const Offset(200, 100));
      expect(
        tracker.update(const Offset(150, 100), const Offset(150, 100)),
        isNull,
      );
    });
  });
}
