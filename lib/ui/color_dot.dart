import 'package:flutter/widgets.dart';

import '../domain/brick_catalog.dart';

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
