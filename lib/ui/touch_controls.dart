import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../application/assembly_controller.dart';
import '../interaction/viewport_input.dart';
import 'panel.dart';

/// Lado de los botones flotantes. Mayor que el minimo tactil de 44 px.
const double _size = 48;

/// Botones flotantes de pantallas tactiles, sobre la barra inferior.
///
/// Izquierda: deshacer y rehacer, siempre visibles. Derecha: rotar y quitar
/// mientras hay una pieza seleccionada o en el aire, y listo al colocar
/// varias. Reemplazan R, Supr y Ctrl+Z / Ctrl+Y.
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
            input.touchMode,
          ]),
          builder: (context, _) {
            final idle = controller.drag == null;
            final hasTarget =
                input.selection.value != null || controller.drag != null;
            final showContext = input.touchMode.value && hasTarget;
            final showDone = input.touchMode.value && input.stamping.value;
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
              if (showDone) ...[
                _DoneButton(onPressed: input.stopStamping),
                const SizedBox(width: 8),
              ],
              if (showContext) ...[
                _RoundButton(
                  icon: LucideIcons.rotateCw,
                  label: 'Rotar',
                  onPressed: input.rotateCurrent,
                ),
                const SizedBox(width: 8),
                _RoundButton(
                  icon: LucideIcons.trash2,
                  label: 'Quitar',
                  onPressed: input.removeCurrent,
                ),
              ],
            ]);
          },
        ),
      );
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
          width: _size,
          height: _size,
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
  const _DoneButton({required this.onPressed});

  final VoidCallback onPressed;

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
          child: const Text('Listo'),
        ),
      );
}

/// Barra superior de pantallas chicas: conteo y menu de acciones menos usadas.
final class CompactBar extends StatefulWidget {
  const CompactBar({
    super.key,
    required this.controller,
    required this.soundEnabled,
    required this.onClaim,
    required this.onToggleHelp,
  });

  final AssemblyController controller;
  final ValueNotifier<bool> soundEnabled;
  final VoidCallback onClaim;
  final VoidCallback onToggleHelp;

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

  Future<void> _confirmClear() async {
    final confirmed = await showShadDialog<bool>(
      context: context,
      builder: (context) => ShadDialog.alert(
        title: const Text('¿Vaciar la placa?'),
        description: const Text('Se quitan todas las piezas. Deshacer las recupera.'),
        actions: [
          ShadButton.outline(
            height: 44,
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          ShadButton.destructive(
            height: 44,
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Vaciar'),
          ),
        ],
      ),
    );
    if (confirmed ?? false) widget.controller.clearAll();
  }

  @override
  Widget build(BuildContext context) => FloatingPanel(
        onClaim: widget.onClaim,
        padding: const EdgeInsets.fromLTRB(12, 0, 4, 0),
        child: ListenableBuilder(
          listenable: Listenable.merge([widget.controller, widget.soundEnabled]),
          builder: (context, _) {
            final count = widget.controller.assembly.brickCount;
            return Row(mainAxisSize: MainAxisSize.min, children: [
              ShadBadge.outline(
                child: Text('$count ${count == 1 ? 'pieza' : 'piezas'}'),
              ),
              const SizedBox(width: 4),
              ShadPopover(
                controller: _menu,
                popover: (context) => SizedBox(
                  width: 200,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    _item(LucideIcons.trash2, 'Vaciar placa', count > 0
                        ? _confirmClear
                        : null),
                    _item(
                      widget.soundEnabled.value
                          ? LucideIcons.volumeX
                          : LucideIcons.volume2,
                      widget.soundEnabled.value ? 'Silenciar' : 'Activar sonido',
                      () => widget.soundEnabled.value =
                          !widget.soundEnabled.value,
                    ),
                    _item(LucideIcons.circleHelp, 'Controles',
                        widget.onToggleHelp),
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
            ]);
          },
        ),
      );

  Widget _item(IconData icon, String label, VoidCallback? onPressed) =>
      ShadButton.ghost(
        width: double.infinity,
        height: 44,
        mainAxisAlignment: MainAxisAlignment.start,
        leading: Icon(icon, size: 18),
        onPressed: onPressed == null
            ? null
            : () {
                _menu.hide();
                onPressed();
              },
        child: Text(label),
      );
}
