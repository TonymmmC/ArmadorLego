import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Tamano minimo, en pixeles logicos reales, de cualquier area tactil.
const double minTouchTarget = 44;

/// Factor de escala global de la interfaz. Lo leen los widgets que fijan un
/// tamano de area tactil, para no bajar de [minTouchTarget] al achicar.
final class UiScale extends InheritedWidget {
  const UiScale({super.key, required this.factor, required super.child});

  final double factor;

  /// Factor vigente; 1 si no hay escala encima.
  static double of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<UiScale>()?.factor ?? 1;

  /// Tamano de un area tactil que se ve de `base` a escala completa: nunca
  /// queda menor a [minTouchTarget] una vez escalada.
  static double target(BuildContext context, double base) =>
      targetFor(of(context), base);

  /// Misma cuenta sin contexto, para probarla.
  static double targetFor(double factor, double base) =>
      math.max(base, minTouchTarget / factor);

  @override
  bool updateShouldNotify(UiScale oldWidget) => factor != oldWidget.factor;
}

/// Dibuja `child` a escala `factor` desde la esquina superior izquierda. El
/// hijo ve un lienzo de `1 / factor` veces el tamano real, asi que todo lo
/// que mide en pixeles (botones, iconos, texto, paneles, margenes) se achica
/// por igual. Los toques se traducen solos.
///
/// Lleva su propio [Overlay]: los menus y popovers del hijo se montan en el
/// y se escalan igual que la interfaz, en vez de dibujarse a tamano real en
/// el [Overlay] de la app.
final class UiScaleLayer extends StatelessWidget {
  const UiScaleLayer({super.key, required this.factor, required this.child});

  final double factor;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (factor == 1) {
      return UiScale(factor: 1, child: _ScaledOverlay(child: child));
    }
    return LayoutBuilder(builder: (context, constraints) {
      final width = constraints.maxWidth / factor;
      final height = constraints.maxHeight / factor;
      final media = MediaQuery.of(context);
      return OverflowBox(
        alignment: Alignment.topLeft,
        minWidth: width,
        maxWidth: width,
        minHeight: height,
        maxHeight: height,
        child: Transform.scale(
          scale: factor,
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: width,
            height: height,
            child: MediaQuery(
              data: media.copyWith(
                size: Size(width, height),
                padding: media.padding / factor,
                viewPadding: media.viewPadding / factor,
                viewInsets: media.viewInsets / factor,
              ),
              child: UiScale(
                  factor: factor, child: _ScaledOverlay(child: child)),
            ),
          ),
        ),
      );
    });
  }
}

/// [Overlay] con una sola entrada que dibuja `child` y la rehace cuando
/// `child` cambia.
final class _ScaledOverlay extends StatefulWidget {
  const _ScaledOverlay({required this.child});

  final Widget child;

  @override
  State<_ScaledOverlay> createState() => _ScaledOverlayState();
}

final class _ScaledOverlayState extends State<_ScaledOverlay> {
  late final OverlayEntry _entry = OverlayEntry(builder: (_) => widget.child);

  @override
  void didUpdateWidget(_ScaledOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    _entry.markNeedsBuild();
  }

  @override
  void dispose() {
    _entry.remove();
    _entry.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      Overlay(initialEntries: [_entry]);
}
