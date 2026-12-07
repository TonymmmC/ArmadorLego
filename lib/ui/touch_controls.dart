import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../application/app_settings.dart';
import '../application/assembly_controller.dart';
import '../application/example_models.dart';
import '../interaction/viewport_input.dart';
import 'base_menu.dart';
import 'file_menus.dart';
import 'panel.dart';
import 'settings_menu.dart';
import 'ui_scale.dart';

/// Lado de los botones flotantes. Mayor que el minimo tactil de 44 px.
const double _size = 48;

/// Lado de los botones de la barra de pieza, al alcance del pulgar.
const double pieceBarButton = 56;

/// Botones flotantes de pantallas tactiles, sobre la barra inferior.
///
/// Izquierda: deshacer y rehacer, siempre visibles. Derecha: listo al colocar
/// varias. Rotar y quitar viven en `PieceBar`. Reemplazan R, Supr y
/// Ctrl+Z / Ctrl+Y.
final class TouchActions extends StatelessWidget {
  const TouchActions({super.key, required this.controller, required this.input});

  final AssemblyController controller;
  final ViewportInput input;

  @override
  Widget build(BuildContext context) => Listener(
        onPointerDown: (_) => input.claimUi(),
        child: ListenableBuilder(
          listenable: Listenable.merge([
            controller,
            input.selection,
            input.stamping,
            input.adding,
            input.touchMode,
            input.erasing,
          ]),
          builder: (context, _) {
            final idle = controller.drag == null;
            final showDone = input.touchMode.value && input.stamping.value;
            final adding = input.adding.value;
            return Row(children: [
              _RoundButton(
                icon: LucideIcons.undo2,
                label: 'Deshacer',
                onPressed: controller.canUndo && idle ? input.undo : null,
              ),
              const SizedBox(width: 8),
              _RoundButton(
                icon: LucideIcons.redo2,
                label: 'Rehacer',
                onPressed: controller.canRedo && idle ? input.redo : null,
              ),
              const SizedBox(width: 8),
              _LabeledButton(
                icon: LucideIcons.eraser,
                label: 'Borrar',
                active: input.erasing.value,
                onPressed: input.toggleErase,
              ),
              const Spacer(),
              if (adding) ...[
                _RoundButton(
                  icon: LucideIcons.x,
                  label: 'Cancelar',
                  onPressed: input.stopStamping,
                ),
                const SizedBox(width: 8),
                _RoundButton(
                  icon: LucideIcons.rotateCw,
                  label: 'Rotar',
                  onPressed: input.rotateCurrent,
                ),
                const SizedBox(width: 8),
                _DoneButton(
                  label: 'Colocar',
                  onPressed: controller.drag?.placement.isValid ?? false
                      ? input.confirmAdding
                      : null,
                ),
              ],
              if (showDone) ...[
                _DoneButton(onPressed: input.stopStamping),
                const SizedBox(width: 8),
              ],
            ]);
          },
        ),
      );
}

/// Barra flotante vertical al borde derecho, a la altura del pulgar: recentrar
/// la camara y, mientras hay una pieza o un grupo seleccionado o en el aire,
/// rotar y quitar. Solo con un dedo; el mouse usa F, R y Supr.
final class PieceBar extends StatelessWidget {
  const PieceBar({
    super.key,
    required this.controller,
    required this.input,
    required this.onRecenter,
  });

  final AssemblyController controller;
  final ViewportInput input;
  final VoidCallback onRecenter;

  /// Piezas del grupo tomado, o de la pila seleccionada.
  static int heldCount(AssemblyController controller, int? selected) {
    if (controller.drag != null) return controller.draggedIds.length;
    if (selected == null) return 0;
    return controller.assembly.stackFrom(selected).length;
  }

  /// Texto del contador. Nada si es una sola pieza.
  static String? countLabel(int count) => count > 1 ? '$count piezas' : null;

  /// Rotar y quitar se muestran con un dedo y una pieza o grupo como objetivo.
  static bool visibleFor({
    required bool touch,
    required bool hasTarget,
    required bool adding,
  }) =>
      touch && hasTarget && !adding;

  @override
  Widget build(BuildContext context) => Listener(
        onPointerDown: (_) => input.claimUi(),
        child: ListenableBuilder(
          listenable: Listenable.merge([
            controller,
            input.selection,
            input.adding,
            input.touchMode,
          ]),
          builder: (context, _) {
            final hasTarget =
                input.selection.value != null || controller.drag != null;
            if (!input.touchMode.value) return const SizedBox.shrink();
            final showPiece = visibleFor(
                touch: true,
                hasTarget: hasTarget,
                adding: input.adding.value);
            final label = showPiece
                ? countLabel(heldCount(controller, input.selection.value))
                : null;
            return Column(mainAxisSize: MainAxisSize.min, children: [
              if (label != null) ...[
                _CountChip(label),
                const SizedBox(height: 12),
              ],
              _LabeledButton(
                icon: LucideIcons.locateFixed,
                label: 'Centrar',
                stacked: true,
                onPressed: onRecenter,
              ),
              if (showPiece) ...[
                const SizedBox(height: 12),
                _LabeledButton(
                  icon: LucideIcons.rotateCw,
                  label: 'Rotar',
                  stacked: true,
                  onPressed: input.rotateCurrent,
                ),
                const SizedBox(height: 12),
                _LabeledButton(
                  icon: LucideIcons.trash2,
                  label: 'Quitar',
                  stacked: true,
                  destructive: true,
                  onPressed: input.removeCurrent,
                ),
              ],
            ]);
          },
        ),
      );
}

/// Boton con icono y etiqueta corta. `stacked`: etiqueta bajo el icono, para
/// la barra vertical; si no, en fila. `active` lo pinta como modo encendido.
final class _LabeledButton extends StatelessWidget {
  const _LabeledButton({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.stacked = false,
    this.active = false,
    this.destructive = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final bool stacked;
  final bool active;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final scheme = theme.colorScheme;
    final fg = active
        ? scheme.primaryForeground
        : destructive
            ? scheme.destructive
            : scheme.foreground;
    final text = theme.textTheme.small
        .copyWith(color: fg, fontSize: 11, fontWeight: FontWeight.w600);
    final content = stacked
        ? Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 22, color: fg),
            const SizedBox(height: 2),
            Text(label, style: text, maxLines: 1),
          ])
        : Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 20, color: fg),
            const SizedBox(width: 6),
            Text(label, style: text.copyWith(fontSize: 13)),
          ]);
    final enabled = onPressed != null;
    return Semantics(
      button: true,
      enabled: enabled,
      selected: active,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onPressed,
        child: Container(
          width: stacked ? UiScale.target(context, pieceBarButton + 8) : null,
          height: stacked
              ? UiScale.target(context, pieceBarButton + 8)
              : UiScale.target(context, _size),
          padding: EdgeInsets.symmetric(horizontal: stacked ? 4 : 14),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active ? scheme.primary : scheme.card,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: scheme.border),
            boxShadow: const [
              BoxShadow(
                  color: Color(0x1F000000),
                  blurRadius: 10,
                  offset: Offset(0, 3)),
            ],
          ),
          child: content,
        ),
      ),
    );
  }
}

/// Contador de piezas tomadas: "5 piezas".
final class _CountChip extends StatelessWidget {
  const _CountChip(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = ShadTheme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.primary,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(
              color: Color(0x1F000000), blurRadius: 10, offset: Offset(0, 3)),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Text(
          label,
          style: ShadTheme.of(context).textTheme.small.copyWith(
                color: scheme.primaryForeground,
                fontWeight: FontWeight.w600,
              ),
        ),
      ),
    );
  }
}

final class _RoundButton extends StatelessWidget {
  const _RoundButton(
      {required this.icon, required this.label, required this.onPressed});

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = ShadTheme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: label,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          boxShadow: const [
            BoxShadow(
                color: Color(0x1F000000), blurRadius: 10, offset: Offset(0, 3)),
          ],
        ),
        child: ShadIconButton.outline(
          width: UiScale.target(context, _size),
          height: UiScale.target(context, _size),
          iconSize: 20,
          backgroundColor: scheme.card,
          icon: Icon(icon),
          onPressed: onPressed,
        ),
      ),
    );
  }
}

final class _DoneButton extends StatelessWidget {
  const _DoneButton({required this.onPressed, this.label = 'Listo'});

  final VoidCallback? onPressed;
  final String label;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          boxShadow: const [
            BoxShadow(
                color: Color(0x1F000000), blurRadius: 10, offset: Offset(0, 3)),
          ],
        ),
        child: ShadButton(
          height: UiScale.target(context, _size),
          leading: const Icon(LucideIcons.check, size: 18),
          onPressed: onPressed,
          child: Text(label),
        ),
      );
}

/// Barra superior de pantallas chicas: archivo, ejemplos, piezas y menu de
/// acciones menos usadas.
final class CompactBar extends StatefulWidget {
  const CompactBar({
    super.key,
    required this.controller,
    required this.soundEnabled,
    required this.partsOpen,
    required this.onClaim,
    required this.onToggleHelp,
    required this.onToggleParts,
    required this.onNew,
    required this.onOpen,
    required this.onDownload,
    required this.onExample,
    this.onAddBuild,
    this.onReplay,
    this.settings,
    this.onBaseChanged,
  });

  /// Despues de cambiar la base: reencuadra la camara.
  final VoidCallback? onBaseChanged;

  /// Calidad y tamano de la interfaz: se eligen en el menu de ajustes.
  final AppSettings? settings;

  final AssemblyController controller;
  final ValueNotifier<bool> soundEnabled;
  final bool partsOpen;
  final VoidCallback onClaim;
  final VoidCallback onToggleHelp;
  final VoidCallback onToggleParts;
  final VoidCallback onNew;
  final VoidCallback onOpen;
  final VoidCallback onDownload;
  final ValueChanged<ExampleModel> onExample;
  final VoidCallback? onAddBuild;
  final VoidCallback? onReplay;

  @override
  State<CompactBar> createState() => _CompactBarState();
}

final class _CompactBarState extends State<CompactBar> {
  final ShadPopoverController _menu = ShadPopoverController();

  @override
  void dispose() {
    _menu.dispose();
    super.dispose();
  }

  /// Alto del menu: lo que queda bajo la barra. El panel ocupa unos 26 px
  /// mas por su relleno y borde; el resto es margen con el borde inferior.
  /// El panel se dibuja fuera de la capa de escala, pero hereda su
  /// MediaQuery: el alto real es ese alto por el factor.
  double _menuMaxHeight(BuildContext overlay) {
    final screen = MediaQuery.sizeOf(overlay).height * UiScale.of(overlay);
    final box = context.findRenderObject();
    final barBottom = box is RenderBox && box.hasSize
        ? box.localToGlobal(Offset(0, box.size.height)).dy
        : 0.0;
    return math.max(120.0, screen - barBottom - 4 - 26 - 8);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = ShadTheme.of(context).colorScheme;
    return FloatingPanel(
      onClaim: widget.onClaim,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: ListenableBuilder(
        listenable: widget.soundEnabled,
        builder: (context, _) => Row(mainAxisSize: MainAxisSize.min, children: [
          FileMenus(
            controller: widget.controller,
            onNew: widget.onNew,
            onOpen: widget.onOpen,
            onDownload: widget.onDownload,
            onExample: widget.onExample,
            onAddBuild: widget.onAddBuild,
            onReplay: widget.onReplay,
            settings: widget.settings,
            onDone: () {},
            size: UiScale.target(context, 48),
          ),
          Padding(
            padding: const EdgeInsets.only(left: 2),
            child: Semantics(
              button: true,
              label: 'Piezas',
              child: ShadIconButton.ghost(
                width: UiScale.target(context, 48),
                height: UiScale.target(context, 48),
                iconSize: 20,
                icon: const Icon(LucideIcons.list),
                backgroundColor: widget.partsOpen ? scheme.accent : null,
                onPressed: widget.onToggleParts,
              ),
            ),
          ),
          ShadPopover(
            controller: _menu,
            popover: (context) => SizedBox(
              width: 240,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: _menuMaxHeight(context)),
                child: SingleChildScrollView(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                _item(
                  widget.soundEnabled.value
                      ? LucideIcons.volume2
                      : LucideIcons.volumeX,
                  widget.soundEnabled.value
                      ? 'Sonido activado'
                      : 'Sonido desactivado',
                  () => widget.soundEnabled.value = !widget.soundEnabled.value,
                ),
                _item(LucideIcons.circleHelp, 'Controles', widget.onToggleHelp),
                const ShadSeparator.horizontal(
                    margin: EdgeInsets.symmetric(vertical: 4)),
                const _MenuHeading('Base'),
                BaseMenu(
                  controller: widget.controller,
                  touch: true,
                  onChanged: widget.onBaseChanged,
                ),
                if (widget.settings != null) ...[
                  const ShadSeparator.horizontal(
                      margin: EdgeInsets.symmetric(vertical: 4)),
                  SettingsMenu(
                      settings: widget.settings!, onPicked: _menu.hide),
                ],
                ]),
              ),
            ),
          ),
            child: ShadIconButton.ghost(
              width: UiScale.target(context, 48),
              height: UiScale.target(context, 48),
              iconSize: 20,
              icon: const Icon(LucideIcons.ellipsis),
              onPressed: _menu.toggle,
            ),
          ),
        ]),
      ),
    );
  }

  Widget _item(IconData icon, String label, VoidCallback onPressed) =>
      ShadButton.ghost(
        width: double.infinity,
        height: 44,
        mainAxisAlignment: MainAxisAlignment.start,
        leading: Icon(icon, size: 18),
        onPressed: () {
          _menu.hide();
          onPressed();
        },
        child: Text(label),
      );
}

/// Aviso de modo activo, arriba a la izquierda: "Borrar" con una goma y una
/// salida. Visible solo mientras el modo esta encendido.
final class ModeChip extends StatelessWidget {
  const ModeChip({super.key, required this.input});

  final ViewportInput input;

  @override
  Widget build(BuildContext context) => Listener(
        onPointerDown: (_) => input.claimUi(),
        child: ValueListenableBuilder<bool>(
          valueListenable: input.erasing,
          builder: (context, erasing, _) {
            if (!erasing) return const SizedBox.shrink();
            final theme = ShadTheme.of(context);
            final scheme = theme.colorScheme;
            return GestureDetector(
              onTap: input.toggleErase,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: scheme.destructive,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: const [
                    BoxShadow(
                        color: Color(0x33000000),
                        blurRadius: 10,
                        offset: Offset(0, 3)),
                  ],
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(LucideIcons.eraser,
                        size: 18, color: scheme.destructiveForeground),
                    const SizedBox(width: 6),
                    Text('Borrar',
                        style: theme.textTheme.small.copyWith(
                            color: scheme.destructiveForeground,
                            fontWeight: FontWeight.w600)),
                    const SizedBox(width: 6),
                    Icon(LucideIcons.x,
                        size: 16, color: scheme.destructiveForeground),
                  ]),
                ),
              ),
            );
          },
        ),
      );
}

/// Titulo de seccion del menu de la barra compacta.
final class _MenuHeading extends StatelessWidget {
  const _MenuHeading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
        child: Text(
          text.toUpperCase(),
          style: theme.textTheme.small.copyWith(
            color: theme.colorScheme.mutedForeground,
            fontSize: 11,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.6,
          ),
        ),
      ),
    );
  }
}

/// Salta al final del armado animado. Solo se ve mientras arma.
final class SkipChip extends StatelessWidget {
  const SkipChip({super.key, required this.controller});

  final AssemblyController controller;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          if (!controller.revealing) return const SizedBox.shrink();
          final theme = ShadTheme.of(context);
          final scheme = theme.colorScheme;
          return GestureDetector(
            onTap: controller.skipReveal,
            child: Semantics(
              button: true,
              label: 'Saltar',
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: scheme.foreground,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: const [
                    BoxShadow(
                        color: Color(0x33000000),
                        blurRadius: 10,
                        offset: Offset(0, 3)),
                  ],
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(LucideIcons.skipForward,
                        size: 18, color: scheme.background),
                    const SizedBox(width: 6),
                    Text('Saltar',
                        style: theme.textTheme.small.copyWith(
                            color: scheme.background,
                            fontWeight: FontWeight.w600)),
                  ]),
                ),
              ),
            ),
          );
        },
      );
}
