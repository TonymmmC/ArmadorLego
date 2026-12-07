import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../application/assembly_controller.dart';
import 'panel.dart';

/// Tabla de controles. El docente la ve sin preguntar como se usa.
final class HelpCard extends StatelessWidget {
  const HelpCard({
    super.key,
    required this.onClaim,
    required this.onClose,
    this.touch = false,
    this.width = 400,
  });

  final VoidCallback onClaim;
  final VoidCallback onClose;

  /// Muestra los gestos tactiles en vez de mouse y teclado.
  final bool touch;
  final double width;

  static const _touchRows = <_Row>[
    _Row(LucideIcons.move, 'Mover pieza y lo encajado encima', [
      [Kbd('Arrastrar')],
    ]),
    _Row(LucideIcons.mousePointerClick, 'Seleccionar pieza', [
      [Kbd('Tocar')],
    ]),
    _Row(LucideIcons.rotate3d, 'Girar cámara', [
      [Kbd('1 dedo')],
    ]),
    _Row(LucideIcons.hand, 'Desplazar cámara', [
      [Kbd('2 dedos')],
    ]),
    _Row(LucideIcons.zoomIn, 'Zoom', [
      [Kbd('Pellizcar')],
    ]),
    _Row(LucideIcons.crosshair, 'Centrar en la pieza', [
      [Kbd('Doble toque')],
    ]),
    _Row(LucideIcons.stamp, 'Colocar varias', [
      [Kbd('Tocar en el panel')],
    ]),
    _Row(LucideIcons.rotateCw, 'Rotar pieza', [
      [_IconChip(LucideIcons.rotateCw)],
    ]),
    _Row(LucideIcons.trash2, 'Quitar pieza', [
      [_IconChip(LucideIcons.trash2)],
    ]),
  ];

  static const _rows = <_Row>[
    _Row(LucideIcons.move, 'Mover pieza y lo encajado encima', [
      [_MouseChip(_MouseButton.left), _IconChip(LucideIcons.move)],
    ]),
    _Row(LucideIcons.rotate3d, 'Girar camara (arrastrar el vacio)', [
      [_MouseChip(_MouseButton.left), _IconChip(LucideIcons.move)],
    ]),
    _Row(LucideIcons.stamp, 'Colocar varias (clic en el panel)', [
      [_MouseChip(_MouseButton.left)],
    ]),
    _Row(LucideIcons.pipette, 'Copiar pieza y color', [
      [_MouseChip(_MouseButton.wheel)],
    ]),
    _Row(LucideIcons.hand, 'Desplazar camara', [
      [_MouseChip(_MouseButton.right), _IconChip(LucideIcons.move)],
    ]),
    _Row(LucideIcons.zoomIn, 'Zoom al cursor', [
      [_MouseChip(_MouseButton.wheel)],
    ]),
    _Row(LucideIcons.rotateCw, 'Rotar 90 grados', [
      [Kbd('R')],
      [Kbd('Shift'), Kbd('R')],
    ]),
    _Row(LucideIcons.trash2, 'Quitar pieza', [
      [Kbd('Supr')],
    ]),
    _Row(LucideIcons.crosshair, 'Centrar en la pieza', [
      [_MouseChip(_MouseButton.left), _Times('x2')],
    ]),
    _Row(LucideIcons.undo2, 'Deshacer / rehacer', [
      [Kbd('Ctrl'), Kbd('Z')],
      [Kbd('Ctrl'), Kbd('Y')],
    ]),
    _Row(LucideIcons.circleX, 'Cancelar / terminar', [
      [Kbd('Esc')],
    ]),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final border = theme.colorScheme.border;
    final rows = touch ? _touchRows : _rows;
    return SizedBox(
      width: width,
      child: FloatingPanel(
        onClaim: onClaim,
        padding: const EdgeInsets.fromLTRB(16, 10, 10, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(children: [
                Expanded(
                  child: Text('Controles',
                      style: theme.textTheme.large
                          .copyWith(fontSize: 15, fontWeight: FontWeight.w600)),
                ),
                ShadIconButton.ghost(
                  width: touch ? 44 : 28,
                  height: touch ? 44 : 28,
                  iconSize: touch ? 18 : 14,
                  icon: const Icon(LucideIcons.x),
                  onPressed: onClose,
                ),
              ]),
            ),
            for (var i = 0; i < rows.length; i++)
              Container(
                height: 34,
                margin: const EdgeInsets.only(right: 6),
                decoration: BoxDecoration(
                  border:
                      i == 0 ? null : Border(top: BorderSide(color: border)),
                ),
                child: _HelpRow(rows[i]),
              ),
          ],
        ),
      ),
    );
  }
}

final class _Row {
  const _Row(this.icon, this.action, this.inputs);

  final IconData icon;
  final String action;

  /// Alternativas de entrada; cada una es una secuencia de chips.
  final List<List<Widget>> inputs;
}

final class _HelpRow extends StatelessWidget {
  const _HelpRow(this.row);

  final _Row row;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return Row(children: [
      Icon(row.icon, size: 16, color: theme.colorScheme.mutedForeground),
      const SizedBox(width: 10),
      Expanded(
        child: Text(row.action,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.small
                .copyWith(fontSize: 13, fontWeight: FontWeight.w400)),
      ),
      const SizedBox(width: 8),
      for (var i = 0; i < row.inputs.length; i++) ...[
        if (i > 0) _Sep('/', theme),
        for (var k = 0; k < row.inputs[i].length; k++) ...[
          if (k > 0 && row.inputs[i][k - 1] is Kbd && row.inputs[i][k] is Kbd)
            _Sep('+', theme)
          else if (k > 0)
            const SizedBox(width: 4),
          row.inputs[i][k],
        ],
      ],
    ]);
  }
}

final class _Sep extends StatelessWidget {
  const _Sep(this.text, this.theme);

  final String text;
  final ShadThemeData theme;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Text(text, style: theme.mutedText.copyWith(fontSize: 11)),
      );
}

BoxDecoration _chipDecoration(ShadColorScheme scheme) => BoxDecoration(
      color: scheme.muted,
      borderRadius: BorderRadius.circular(5),
      border: Border.all(color: scheme.border),
      boxShadow: [BoxShadow(color: scheme.border, offset: const Offset(0, 1))],
    );

/// Tecla en un chip pequeno: borde fino, mono, fondo apagado.
final class Kbd extends StatelessWidget {
  const Kbd(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      height: 22,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      alignment: Alignment.center,
      decoration: _chipDecoration(scheme),
      child: Text(
        label,
        style: theme.textTheme.small.copyWith(
          fontFamily: 'packages/shadcn_ui/GeistMono',
          fontSize: 11,
          fontWeight: FontWeight.w500,
          height: 1.1,
          color: scheme.foreground,
        ),
      ),
    );
  }
}

/// Chip cuadrado con un icono Lucide (por ejemplo, la flecha de arrastrar).
final class _IconChip extends StatelessWidget {
  const _IconChip(this.icon);

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final scheme = ShadTheme.of(context).colorScheme;
    return Container(
      width: 22,
      height: 22,
      alignment: Alignment.center,
      decoration: _chipDecoration(scheme),
      child: Icon(icon, size: 12, color: scheme.foreground),
    );
  }
}

/// Texto mono pequeno junto a un chip, como el "x2" del doble clic.
final class _Times extends StatelessWidget {
  const _Times(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(text,
      style: ShadTheme.of(context).mutedText.copyWith(
          fontFamily: 'packages/shadcn_ui/GeistMono',
          fontSize: 11,
          fontWeight: FontWeight.w500));
}

enum _MouseButton { left, right, wheel }

/// Raton dibujado en un chip, con el boton relevante relleno.
final class _MouseChip extends StatelessWidget {
  const _MouseChip(this.button);

  final _MouseButton button;

  @override
  Widget build(BuildContext context) {
    final scheme = ShadTheme.of(context).colorScheme;
    return Container(
      width: 22,
      height: 22,
      decoration: _chipDecoration(scheme),
      child: CustomPaint(painter: _MousePainter(button, scheme.foreground)),
    );
  }
}

final class _MousePainter extends CustomPainter {
  const _MousePainter(this.button, this.color);

  final _MouseButton button;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final body = RRect.fromRectAndRadius(
      Rect.fromCenter(center: size.center(Offset.zero), width: 10, height: 15),
      const Radius.circular(5),
    );
    final split = body.top + 6.5;
    final fill = Paint()..color = color;
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1
      ..color = color;
    canvas.save();
    canvas.clipRRect(body);
    switch (button) {
      case _MouseButton.left:
        canvas.drawRect(
            Rect.fromLTRB(body.left, body.top, body.center.dx, split), fill);
      case _MouseButton.right:
        canvas.drawRect(
            Rect.fromLTRB(body.center.dx, body.top, body.right, split), fill);
      case _MouseButton.wheel:
        break;
    }
    canvas.restore();
    canvas.drawRRect(body, line);
    canvas.drawLine(Offset(body.left, split), Offset(body.right, split), line);
    canvas.drawLine(
        Offset(body.center.dx, body.top), Offset(body.center.dx, split), line);
    if (button == _MouseButton.wheel) {
      final wheel = RRect.fromRectAndRadius(
        Rect.fromCenter(
            center: Offset(body.center.dx, body.top + 3.3),
            width: 2.6,
            height: 4.2),
        const Radius.circular(1.3),
      );
      canvas.drawRRect(wheel, Paint()..color = const Color(0xFFFFFFFF));
      canvas.drawRRect(wheel, fill);
    }
  }

  @override
  bool shouldRepaint(_MousePainter old) =>
      old.button != button || old.color != color;
}

/// Pista contextual durante el arrastre.
final class DragHint extends StatelessWidget {
  const DragHint({
    super.key,
    required this.controller,
    required this.stamping,
    required this.adding,
    this.touch = false,
  });

  final AssemblyController controller;
  final ValueListenable<bool> stamping;

  /// Una construccion agregada espera lugar.
  final ValueListenable<bool> adding;
  final bool touch;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([controller, stamping, adding]),
        builder: (context, _) {
          final theme = ShadTheme.of(context);
          final scheme = theme.colorScheme;
          final drag = controller.drag;
          final isStamping = stamping.value;
          final isAdding = adding.value;
          final visible = isStamping || isAdding || (drag != null && drag.isVisible);
          final valid = drag?.placement.isValid ?? true;
          return AnimatedOpacity(
            opacity: visible ? 1 : 0,
            duration: const Duration(milliseconds: 140),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: valid ? scheme.foreground : scheme.background,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                    color: valid ? scheme.foreground : scheme.border),
                boxShadow: const [
                  BoxShadow(
                      color: Color(0x1F000000),
                      blurRadius: 12,
                      offset: Offset(0, 4)),
                ],
              ),
              child: Text(
                !valid
                    ? 'No encaja aqui'
                    : isAdding
                        ? (touch
                            ? 'Tocar mueve  ·  Colocar fija'
                            : 'Clic coloca  ·  R rota  ·  Esc cancela')
                    : touch
                        ? (isStamping
                            ? 'Tocar coloca'
                            : 'Soltar para colocar')
                        : isStamping
                        ? 'Clic coloca  ·  R rota  ·  Esc o clic derecho termina'
                        : 'R rota  ·  Esc cancela  ·  suelta en el panel para quitar',
                style: theme.textTheme.small.copyWith(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: valid ? scheme.background : scheme.destructive,
                ),
              ),
            ),
          );
        },
      );
}
