import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../application/assembly_controller.dart';
import '../application/example_models.dart';
import '../interaction/viewport_input.dart';
import 'file_menus.dart';
import 'panel.dart';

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
              _RoundButton(
                icon: LucideIcons.locateFixed,
                label: 'Centrar',
                size: pieceBarButton,
                onPressed: onRecenter,
              ),
              if (showPiece) ...[
                const SizedBox(height: 12),
                _RoundButton(
                  icon: LucideIcons.rotateCw,
                  label: 'Rotar',
                  size: pieceBarButton,
                  onPressed: input.rotateCurrent,
                ),
                const SizedBox(height: 12),
                _RoundButton(
                  icon: LucideIcons.trash2,
                  label: 'Quitar',
                  size: pieceBarButton,
                  onPressed: input.removeCurrent,
                ),
              ],
            ]);
          },
        ),
      );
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
      {required this.icon,
      required this.label,
      required this.onPressed,
      this.size = _size});

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final double size;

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
          width: size,
          height: size,
          iconSize: size > _size ? 24 : 20,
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
          height: _size,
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
    required this.onImport,
    required this.onExport,
    required this.onExample,
    this.onImportLdraw,
    this.onAddBuild,
    this.onBaseSize,
  });

  final AssemblyController controller;
  final ValueNotifier<bool> soundEnabled;
  final bool partsOpen;
  final VoidCallback onClaim;
  final VoidCallback onToggleHelp;
  final VoidCallback onToggleParts;
  final VoidCallback onNew;
  final VoidCallback onImport;
  final VoidCallback onExport;
  final ValueChanged<ExampleModel> onExample;
  final VoidCallback? onImportLdraw;
  final VoidCallback? onAddBuild;
  final ValueChanged<int>? onBaseSize;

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
            onImport: widget.onImport,
            onExport: widget.onExport,
            onExample: widget.onExample,
            onImportLdraw: widget.onImportLdraw,
            onAddBuild: widget.onAddBuild,
            onBaseSize: widget.onBaseSize,
            onDone: () {},
            size: 48,
          ),
          Padding(
            padding: const EdgeInsets.only(left: 2),
            child: Semantics(
              button: true,
              label: 'Piezas',
              child: ShadIconButton.ghost(
                width: 48,
                height: 48,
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
              width: 200,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                _item(
                  widget.soundEnabled.value
                      ? LucideIcons.volumeX
                      : LucideIcons.volume2,
                  widget.soundEnabled.value ? 'Silenciar' : 'Activar sonido',
                  () => widget.soundEnabled.value = !widget.soundEnabled.value,
                ),
                _item(LucideIcons.circleHelp, 'Controles', widget.onToggleHelp),
              ]),
            ),
            child: ShadIconButton.ghost(
              width: 48,
              height: 48,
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
