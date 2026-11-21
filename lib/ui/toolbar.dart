import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../application/assembly_controller.dart';
import 'panel.dart';

/// Deshacer, rehacer, vaciar, sonido y ayuda. Muestra el conteo de piezas.
final class Toolbar extends StatelessWidget {
  const Toolbar({
    super.key,
    required this.controller,
    required this.soundEnabled,
    required this.helpVisible,
    required this.onToggleHelp,
    required this.onClaim,
    required this.onDone,
  });

  final AssemblyController controller;
  final ValueNotifier<bool> soundEnabled;
  final bool helpVisible;
  final VoidCallback onToggleHelp;
  final VoidCallback onClaim;

  /// Tras cada accion: devuelve el foco a la escena para el teclado.
  final VoidCallback onDone;

  Future<void> _confirmClear(BuildContext context) async {
    final confirmed = await showShadDialog<bool>(
      context: context,
      builder: (context) => ShadDialog.alert(
        title: const Text('Vaciar la placa?'),
        description: const Text(
            'Se quitan todas las piezas. Puedes recuperarlas con Deshacer.'),
        actions: [
          ShadButton.outline(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          ShadButton.destructive(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Vaciar'),
          ),
        ],
      ),
    );
    if (confirmed ?? false) controller.clearAll();
    onDone();
  }

  @override
  Widget build(BuildContext context) => FloatingPanel(
        onClaim: onClaim,
        padding: const EdgeInsets.all(6),
        child: ListenableBuilder(
          listenable: Listenable.merge([controller, soundEnabled]),
          builder: (context, _) {
            final theme = ShadTheme.of(context);
            final count = controller.assembly.brickCount;
            return Row(mainAxisSize: MainAxisSize.min, children: [
              Padding(
                padding: const EdgeInsets.only(left: 6, right: 8),
                child: ShadBadge.outline(
                  child: Text('$count ${count == 1 ? 'pieza' : 'piezas'}'),
                ),
              ),
              SizedBox(
                height: 20,
                child: ColoredBox(
                  color: theme.colorScheme.border,
                  child: const SizedBox(width: 1),
                ),
              ),
              const SizedBox(width: 6),
              _action(LucideIcons.undo2, 'Deshacer  Ctrl+Z',
                  controller.canUndo ? controller.undo : null),
              _action(LucideIcons.redo2, 'Rehacer  Ctrl+Y',
                  controller.canRedo ? controller.redo : null),
              _action(LucideIcons.trash2, 'Vaciar la placa',
                  count > 0 ? () => _confirmClear(context) : null),
              _action(
                  soundEnabled.value ? LucideIcons.volume2 : LucideIcons.volumeX,
                  soundEnabled.value ? 'Silenciar' : 'Activar sonido',
                  () => soundEnabled.value = !soundEnabled.value),
              _action(LucideIcons.circleHelp, 'Controles', onToggleHelp,
                  active: helpVisible),
            ]);
          },
        ),
      );

  Widget _action(IconData icon, String tip, VoidCallback? onPressed,
          {bool active = false}) =>
      Padding(
        padding: const EdgeInsets.only(left: 2),
        child: ShadTooltip(
          builder: (_) => Text(tip),
          child: Builder(builder: (context) {
            final scheme = ShadTheme.of(context).colorScheme;
            return ShadIconButton.ghost(
              width: 32,
              height: 32,
              iconSize: 16,
              icon: Icon(icon),
              backgroundColor: active ? scheme.accent : null,
              onPressed: onPressed == null
                  ? null
                  : () {
                      onPressed();
                      onDone();
                    },
            );
          }),
        ),
      );
}
