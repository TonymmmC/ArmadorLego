import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../domain/brick_catalog.dart';

/// Vista superior de una pieza: huella, studs y forma, en el color elegido.
final class BrickIcon extends StatelessWidget {
  const BrickIcon({
    super.key,
    required this.type,
    required this.color,
    this.size = const Size(96, 52),
  });

  final BrickType type;
  final Color color;
  final Size size;

  @override
  Widget build(BuildContext context) {
    final glyph = switch (type.shape) {
      BrickShape.plant => LucideIcons.sprout,
      BrickShape.animal => LucideIcons.pawPrint,
      _ => null,
    };
    if (glyph != null) {
      return SizedBox.fromSize(
        size: size,
        child: Center(child: Icon(glyph, size: size.height * 0.62, color: color)),
      );
    }
    return CustomPaint(size: size, painter: _BrickIconPainter(type, color));
  }
}

Color _shade(Color base, double amount) => Color.lerp(
    base,
    amount < 0 ? const Color(0xFF000000) : const Color(0xFFFFFFFF),
    amount.abs())!;

final class _BrickIconPainter extends CustomPainter {
  const _BrickIconPainter(this.type, this.color);

  final BrickType type;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final cell = math.min(
      math.min(size.width * 0.92 / type.width, size.height * 0.88 / type.depth),
      22.0,
    );
    final body = Rect.fromCenter(
      center: size.center(Offset.zero),
      width: cell * type.width,
      height: cell * type.depth,
    );
    final outline = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = _shade(color, -0.4);

    switch (type.shape) {
      case BrickShape.round:
        _paintRound(canvas, body, cell, outline);
      case BrickShape.box:
        _paintBox(canvas, body, cell, outline);
      case BrickShape.tile:
        _paintTile(canvas, body, cell, outline);
      case BrickShape.slope:
        _paintSlope(canvas, body, cell, outline);
      case BrickShape.window:
        _paintWindow(canvas, body, cell, outline);
      case BrickShape.plant || BrickShape.animal:
        // Se dibujan como glifo en BrickIcon.build.
        break;
    }
  }

  RRect _rrect(Rect rect, double cell) =>
      RRect.fromRectAndRadius(rect, Radius.circular(cell * 0.14));

  void _paintShadow(Canvas canvas, Rect body, double cell) => canvas.drawRRect(
      _rrect(body.shift(Offset(0, cell * 0.08)), cell),
      Paint()..color = const Color(0x22000000));

  void _paintBox(Canvas canvas, Rect body, double cell, Paint outline) {
    _paintShadow(canvas, body, cell);
    final rrect = _rrect(body, cell);
    canvas.drawRRect(rrect, Paint()..color = color);
    canvas.drawRRect(rrect, outline);
    _paintStuds(canvas, body, cell, type.topStuds);
  }

  void _paintTile(Canvas canvas, Rect body, double cell, Paint outline) {
    _paintShadow(canvas, body, cell);
    final rrect = _rrect(body, cell);
    canvas.drawRRect(rrect, Paint()..color = color);
    canvas.save();
    canvas.clipRRect(rrect);
    canvas.drawRect(
      body,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            _shade(color, 0.5).withValues(alpha: 0.75),
            _shade(color, 0.5).withValues(alpha: 0),
            _shade(color, -0.2).withValues(alpha: 0.35),
          ],
          stops: const [0, 0.55, 1],
        ).createShader(body),
    );
    canvas.restore();
    canvas.drawRRect(rrect, outline);
    // Inset fino: sugiere el borde de la cara lisa.
    canvas.drawRRect(
      _rrect(body.deflate(cell * 0.1), cell * 0.7),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..color = _shade(color, 0.4).withValues(alpha: 0.7),
    );
  }

  void _paintSlope(Canvas canvas, Rect body, double cell, Paint outline) {
    _paintShadow(canvas, body, cell);
    final rrect = _rrect(body, cell);
    canvas.drawRRect(rrect, Paint()..color = color);

    // Las filas sin stud forman la cara inclinada.
    final studRows = {for (final (_, j) in type.topStuds) j};
    final sloped = [
      for (var j = 0; j < type.depth; j++)
        if (!studRows.contains(j)) j,
    ];
    if (sloped.isNotEmpty) {
      final band = Rect.fromLTRB(
        body.left,
        body.top + sloped.first * cell,
        body.right,
        body.top + (sloped.last + 1) * cell,
      );
      // La fila alta esta del lado de los studs: ahi la cara es mas clara.
      final highAtTop = sloped.first > 0;
      canvas.save();
      canvas.clipRRect(rrect);
      canvas.drawRect(
        band,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: highAtTop
                ? [_shade(color, 0.3), _shade(color, -0.14)]
                : [_shade(color, -0.14), _shade(color, 0.3)],
          ).createShader(band),
      );
      final lines = Paint()
        ..strokeWidth = 0.8
        ..color = _shade(color, -0.35).withValues(alpha: 0.4);
      final count = math.max(2, (band.height / (cell * 0.34)).round());
      for (var k = 1; k < count; k++) {
        final y = band.top + band.height * k / count;
        canvas.drawLine(Offset(body.left, y), Offset(body.right, y), lines);
      }
      canvas.restore();
    }
    canvas.drawRRect(rrect, outline);
    _paintStuds(canvas, body, cell, type.topStuds);
  }

  void _paintWindow(Canvas canvas, Rect body, double cell, Paint outline) {
    _paintShadow(canvas, body, cell);
    final rrect = _rrect(body, cell);
    canvas.drawRRect(rrect, Paint()..color = color);
    canvas.drawRRect(rrect, outline);
    // Marco con vano y cruz de vidrio.
    final pane = body.deflate(math.min(cell * 0.3, body.shortestSide * 0.22));
    final glass = Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: 0.55);
    canvas.drawRRect(_rrect(pane, cell * 0.5), glass);
    canvas.drawRRect(_rrect(pane, cell * 0.5), outline);
    canvas.drawLine(Offset(pane.center.dx, pane.top),
        Offset(pane.center.dx, pane.bottom), outline);
    canvas.drawLine(Offset(pane.left, pane.center.dy),
        Offset(pane.right, pane.center.dy), outline);
  }

  void _paintRound(Canvas canvas, Rect body, double cell, Paint outline) {
    final center = body.center;
    final radius = cell * 0.48;
    canvas.drawCircle(center + Offset(0, cell * 0.08), radius,
        Paint()..color = const Color(0x22000000));
    canvas.drawCircle(center, radius, Paint()..color = color);
    canvas.drawCircle(center, radius, outline);
    _paintStud(canvas, center, cell);
  }

  void _paintStuds(Canvas canvas, Rect body, double cell, List<StudCell> cells) {
    for (final (i, j) in cells) {
      _paintStud(canvas,
          body.topLeft + Offset((i + 0.5) * cell, (j + 0.5) * cell), cell);
    }
  }

  void _paintStud(Canvas canvas, Offset center, double cell) {
    canvas.drawCircle(center, cell * 0.31, Paint()..color = _shade(color, -0.28));
    canvas.drawCircle(center - Offset(cell * 0.02, cell * 0.02), cell * 0.25,
        Paint()..color = _shade(color, 0.14));
    canvas.drawCircle(
      center - Offset(cell * 0.08, cell * 0.08),
      cell * 0.08,
      Paint()..color = _shade(color, 0.55).withValues(alpha: 0.8),
    );
  }

  @override
  bool shouldRepaint(_BrickIconPainter old) =>
      old.type != type || old.color != color;
}
