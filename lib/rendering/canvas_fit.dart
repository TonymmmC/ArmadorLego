import 'package:flutter/widgets.dart';

import 'package:flutter_angle/flutter_angle.dart' show AngleOptions;
import 'package:three_js/three_js.dart' as three;

/// Indica si el lienzo debe redimensionarse. Compara tamano CSS y densidad de
/// pixeles: un cambio de solo la densidad tambien invalida el buffer.
bool canvasNeedsResize(Size? current, double currentDpr, Size next, double nextDpr) {
  if (next.isEmpty || nextDpr <= 0) return false;
  return current != next || currentDpr != nextDpr;
}

/// Ajusta el lienzo WebGL al tamano CSS y la densidad actuales sin recargar.
/// Replica el redimensionado del paquete, que no actualiza la densidad del
/// renderer: con el buffer en la densidad nueva y el viewport en la vieja, la
/// escena se dibuja en un recorte de la esquina inferior izquierda.
Future<void> fitCanvas(three.ThreeJS viewer, Size size, double dpr) async {
  final texture = viewer.texture;
  final renderer = viewer.renderer;
  if (texture == null || renderer == null || !viewer.mounted) return;
  if (!canvasNeedsResize(viewer.screenSize, viewer.dpr, size, dpr)) return;
  viewer.screenSize = size;
  viewer.setResolution(dpr);
  await viewer.angle?.resize(
    texture,
    AngleOptions(width: size.width.toInt(), height: size.height.toInt(), dpr: dpr),
  );
  renderer.setPixelRatio(dpr);
  renderer.setSize(size.width, size.height);
  final camera = viewer.camera;
  if (camera is three.PerspectiveCamera) {
    camera.aspect = size.width / size.height;
    camera.updateProjectionMatrix();
  }
}

/// Avisa el tamano y la densidad de la escena cada vez que cambian, en el
/// cuadro siguiente al cambio. Cubre ventana, rotacion y densidad, y no depende
/// del layout compacto o de escritorio.
class CanvasFitObserver extends StatefulWidget {
  const CanvasFitObserver({
    super.key,
    required this.currentSize,
    required this.currentDpr,
    required this.onFit,
    this.effectiveDpr = _sameDpr,
    required this.child,
  });

  /// Tamano y densidad con los que el lienzo esta dibujado ahora.
  final Size? Function() currentSize;
  final double Function() currentDpr;
  final void Function(Size size, double dpr) onFit;

  /// Densidad que se usa de verdad a partir de la del dispositivo: permite
  /// limitarla en celulares.
  final double Function(double deviceDpr) effectiveDpr;
  final Widget child;

  static double _sameDpr(double dpr) => dpr;

  @override
  State<CanvasFitObserver> createState() => _CanvasFitObserverState();
}

class _CanvasFitObserverState extends State<CanvasFitObserver> {
  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final size = media.size;
    final dpr = widget.effectiveDpr(media.devicePixelRatio);
    if (canvasNeedsResize(widget.currentSize(), widget.currentDpr(), size, dpr)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onFit(size, dpr);
      });
    }
    return widget.child;
  }
}
