import 'package:material_ui/material_ui.dart';

import '../domain/brick_catalog.dart';

/// Vista superior de una pieza: huella y studs, en el color elegido.
final class BrickIcon extends StatelessWidget {
  const BrickIcon({super.key, required this.type, required this.color});

  final BrickType type;
  final Color color;

  @override
  Widget build(BuildContext context) => CustomPaint(
        size: const Size(52, 36),
        painter: _BrickIconPainter(type, color),
      );
}

final class _BrickIconPainter extends CustomPainter {
  const _BrickIconPainter(this.type, this.color);

  final BrickType type;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final cell = (size.width / type.width).clamp(0.0, size.height / type.depth) * 0.92;
    final body = Rect.fromCenter(
      center: size.center(Offset.zero),
      width: cell * type.width,
      height: cell * type.depth,
    );
    final rounded = RRect.fromRectAndRadius(body, Radius.circular(cell * 0.12));
    canvas.drawRRect(rounded, Paint()..color = color);
    canvas.drawRRect(
      rounded,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = Color.lerp(color, Colors.black, 0.35)!,
    );
    _paintStuds(canvas, body, cell);
  }

  void _paintStuds(Canvas canvas, Rect body, double cell) {
    final rim = Paint()..color = Color.lerp(color, Colors.black, 0.22)!;
    final top = Paint()..color = Color.lerp(color, Colors.white, 0.18)!;
    for (var x = 0; x < type.width; x++) {
      for (var z = 0; z < type.depth; z++) {
        final center = body.topLeft + Offset((x + 0.5) * cell, (z + 0.5) * cell);
        canvas.drawCircle(center, cell * 0.3, rim);
        canvas.drawCircle(center - Offset(cell * 0.03, cell * 0.03), cell * 0.24, top);
      }
    }
  }

  @override
  bool shouldRepaint(_BrickIconPainter old) =>
      old.type != type || old.color != color;
}
