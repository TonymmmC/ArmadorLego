import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../application/assembly_controller.dart';
import '../application/example_models.dart';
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
    required this.onNew,
    required this.onImport,
    required this.onExport,
    required this.onExample,
  });

  final AssemblyController controller;
  final ValueNotifier<bool> soundEnabled;
  final bool helpVisible;
  final VoidCallback onToggleHelp;
  final VoidCallback onClaim;

  /// Tras cada accion: devuelve el foco a la escena para el teclado.
  final VoidCallback onDone;

  final VoidCallback onNew;
  final VoidCallback onImport;
  final VoidCallback onExport;
  final ValueChanged<ExampleModel> onExample;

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
              _menu(LucideIcons.folderOpen, 'Archivo', [
                _item(LucideIcons.filePlus, 'Nueva', onNew),
                _item(LucideIcons.upload, 'Importar', onImport),
                _item(LucideIcons.download, 'Exportar', onExport,
                    enabled: count > 0),
              ]),
              _menu(LucideIcons.shapes, 'Ejemplos', [
                for (final model in ExampleModel.all)
                  _item(model.id == 'avion' ? LucideIcons.plane : LucideIcons.house,
                      model.name, () => onExample(model)),
              ]),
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

  Widget _item(IconData icon, String label, VoidCallback onPressed,
          {bool enabled = true}) =>
      ShadContextMenuItem(
        enabled: enabled,
        leading: Icon(icon, size: 16),
        onPressed: () {
          onPressed();
          onDone();
        },
        child: Text(label),
      );

  /// Boton de icono con tooltip que abre una lista de acciones debajo.
  Widget _menu(IconData icon, String tip, List<Widget> items) =>
      _MenuButton(icon: icon, tip: tip, items: items);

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

final class _MenuButton extends StatefulWidget {
  const _MenuButton({required this.icon, required this.tip, required this.items});

  final IconData icon;
  final String tip;
  final List<Widget> items;

  @override
  State<_MenuButton> createState() => _MenuButtonState();
}

final class _MenuButtonState extends State<_MenuButton> {
  final ShadContextMenuController _menu = ShadContextMenuController();

  @override
  void dispose() {
    _menu.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(left: 2),
        child: ShadContextMenu(
          controller: _menu,
          constraints: const BoxConstraints(minWidth: 160),
          anchor: const ShadAnchorAuto(
            offset: Offset(0, 6),
            followerAnchor: Alignment.topRight,
            targetAnchor: Alignment.bottomRight,
          ),
          items: widget.items,
          child: ShadTooltip(
            builder: (_) => Text(widget.tip),
            child: ShadIconButton.ghost(
              width: 32,
              height: 32,
              iconSize: 16,
              icon: Icon(widget.icon),
              onPressed: _menu.toggle,
            ),
          ),
        ),
      );
}
