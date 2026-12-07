import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../application/assembly_controller.dart';
import '../domain/assembly.dart';
import '../domain/brick_catalog.dart';
import 'color_dot.dart';
import 'ui_scale.dart';

/// Lado desde el que una base pesa en celulares.
const int heavyBaseSide = 64;

/// Ancho, fondo y color de la placa base. Cambia la escena al instante.
final class BaseMenu extends StatelessWidget {
  const BaseMenu({
    super.key,
    required this.controller,
    required this.touch,
    this.onChanged,
  });

  final AssemblyController controller;

  /// En pantallas tactiles avisa si la base es pesada.
  final bool touch;

  /// Despues de cambiar la base: la pagina reencuadra la camara.
  final VoidCallback? onChanged;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final base = controller.base;
          final heavy =
              touch && (base.width > heavyBaseSide || base.depth > heavyBaseSide);
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Stepper(
                label: 'Ancho',
                value: base.width,
                min: controller.minBaseWidth,
                onChanged: (v) {
                  controller.setBaseWidth(v);
                  onChanged?.call();
                },
              ),
              _Stepper(
                label: 'Fondo',
                value: base.depth,
                min: controller.minBaseDepth,
                onChanged: (v) {
                  controller.setBaseDepth(v);
                  onChanged?.call();
                },
              ),
              if (heavy) const _HeavyFlag(),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                child: ColorGrid(
                  colors: BrickPalette.all,
                  selected: base.color,
                  onPick: controller.setBaseColor,
                ),
              ),
            ],
          );
        },
      );
}

final class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.label,
    required this.value,
    required this.min,
    required this.onChanged,
  });

  final String label;
  final int value;

  /// Menor valor que no deja piezas fuera de la base.
  final int min;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final side = UiScale.target(context, 32);
    final canShrink = value - BasePlates.step >= min;
    final canGrow = value + BasePlates.step <= BasePlates.maxSide;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
      child: Row(children: [
        Expanded(child: Text(label)),
        Semantics(
          button: true,
          label: 'Menos $label',
          child: ShadIconButton.outline(
            width: side,
            height: side,
            iconSize: 16,
            icon: const Icon(LucideIcons.minus),
            onPressed: canShrink
                ? () => onChanged(value - BasePlates.step)
                : null,
          ),
        ),
        SizedBox(
          width: 40,
          child: Text('$value',
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w600)),
        ),
        Semantics(
          button: true,
          label: 'Mas $label',
          child: ShadIconButton.outline(
            width: side,
            height: side,
            iconSize: 16,
            icon: const Icon(LucideIcons.plus),
            onPressed:
                canGrow ? () => onChanged(value + BasePlates.step) : null,
          ),
        ),
      ]),
    );
  }
}

final class _HeavyFlag extends StatelessWidget {
  const _HeavyFlag();

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 2, 12, 0),
      child: Row(children: [
        Icon(LucideIcons.triangleAlert,
            size: 14, color: theme.colorScheme.destructive),
        const SizedBox(width: 6),
        Text('Pesada',
            style: theme.textTheme.small.copyWith(
                fontSize: 12, color: theme.colorScheme.destructive)),
      ]),
    );
  }
}
