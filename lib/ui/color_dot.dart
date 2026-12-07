import 'package:flutter/widgets.dart';

import 'package:shadcn_ui/shadcn_ui.dart';

import '../domain/brick_catalog.dart';
import 'ui_scale.dart';

/// Muestra de color elegible: punto con anillo de seleccion. Es la unica
/// implementacion; la paleta de piezas y el menu de la base la comparten.
final class ColorChoice extends StatelessWidget {
  const ColorChoice(this.color, {super.key, required this.selected});

  final BrickColor color;
  final bool selected;

  /// Lado visible, anillo incluido.
  static const double size = 26;

  /// Separacion visible entre muestras de la grilla.
  static const double gap = 4;

  /// Muestras por fila en las grillas que lo piden.
  static const int perRow = 8;

  @override
  Widget build(BuildContext context) {
    final scheme = ShadTheme.of(context).colorScheme;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      width: size,
      height: size,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: selected ? scheme.foreground : const Color(0x00000000),
          width: 1.5,
        ),
      ),
      child: ColorDot(color: color),
    );
  }
}

/// Grilla de [ColorChoice] de `perRow` por fila. Cada celda mide lo que la
/// muestra mas su separacion, o el area tactil minima si es mayor: el circulo
/// visible es el mismo y el toque llega a 44 px en celular.
final class ColorGrid extends StatelessWidget {
  const ColorGrid(
      {super.key,
      required this.colors,
      required this.selected,
      required this.onPick});

  final List<BrickColor> colors;
  final BrickColor selected;
  final ValueChanged<BrickColor> onPick;

  @override
  Widget build(BuildContext context) {
    var cell = UiScale.target(context, ColorChoice.size + ColorChoice.gap);
    return LayoutBuilder(builder: (context, constraints) {
      // Si no cabe el area tactil, la celda se achica: el circulo no cambia.
      if (constraints.hasBoundedWidth &&
          cell * ColorChoice.perRow > constraints.maxWidth) {
        cell = constraints.maxWidth / ColorChoice.perRow;
      }
      return SizedBox(
        width: cell * ColorChoice.perRow,
        child: Wrap(children: [
        for (final color in colors)
          Semantics(
            button: true,
            selected: color.ldrawCode == selected.ldrawCode,
            label: color.name,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onPick(color),
              child: SizedBox(
                width: cell,
                height: cell,
                child: Center(
                  child: ColorChoice(color,
                      selected: color.ldrawCode == selected.ldrawCode),
                ),
              ),
            ),
          ),
      ]),
      );
    });
  }
}

/// Muestra redonda de un color. Un transparente lleva un fondo de cuadros
/// para que se note que deja ver lo de atras.
final class ColorDot extends StatelessWidget {
  const ColorDot({super.key, required this.color});

  final BrickColor color;

  @override
  Widget build(BuildContext context) {
    final border = Border.all(color: const Color(0x1F000000));
    if (!color.transparent) {
      return DecoratedBox(
        decoration: BoxDecoration(
            shape: BoxShape.circle, color: Color(color.argb), border: border),
        child: const SizedBox.expand(),
      );
    }
    return DecoratedBox(
      decoration: BoxDecoration(shape: BoxShape.circle, border: border),
      child: ClipOval(
        child: CustomPaint(
          painter: _CheckerPainter(
              tint: Color(color.argb)
                  .withValues(alpha: BrickPalette.glassOpacity + 0.1)),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}

final class _CheckerPainter extends CustomPainter {
  const _CheckerPainter({required this.tint});

  final Color tint;

  @override
  void paint(Canvas canvas, Size size) {
    const cells = 4;
    final cell = size.width / cells;
    final light = Paint()..color = const Color(0xFFFFFFFF);
    final dark = Paint()..color = const Color(0xFFC9CCD1);
    for (var y = 0; y < cells; y++) {
      for (var x = 0; x < cells; x++) {
        canvas.drawRect(Rect.fromLTWH(x * cell, y * cell, cell, cell),
            (x + y).isEven ? light : dark);
      }
    }
    canvas.drawRect(Offset.zero & size, Paint()..color = tint);
  }

  @override
  bool shouldRepaint(_CheckerPainter old) => old.tint != tint;
}
