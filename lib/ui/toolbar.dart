import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../application/assembly_controller.dart';
import '../application/example_models.dart';
import '../application/app_settings.dart';
import 'base_menu.dart';
import 'file_menus.dart';
import 'panel.dart';
import 'settings_menu.dart';

/// Archivo, ejemplos, deshacer, rehacer, sonido y ayuda.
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
    required this.onOpen,
    required this.onDownload,
    required this.onExample,
    this.onAddBuild,
    this.onReplay,
    required this.erasing,
    required this.onToggleErase,
    this.settings,
    this.onBaseChanged,
  });

  /// Despues de cambiar la base: reencuadra la camara.
  final VoidCallback? onBaseChanged;

  /// Calidad y tamano de la interfaz: menu de ajustes.
  final AppSettings? settings;

  /// Modo Borrar: el clic en una pieza la quita.
  final ValueNotifier<bool> erasing;
  final VoidCallback onToggleErase;

  final AssemblyController controller;
  final ValueNotifier<bool> soundEnabled;
  final bool helpVisible;
  final VoidCallback onToggleHelp;
  final VoidCallback onClaim;

  /// Tras cada accion: devuelve el foco a la escena para el teclado.
  final VoidCallback onDone;

  final VoidCallback onNew;
  final VoidCallback onOpen;
  final VoidCallback onDownload;
  final ValueChanged<ExampleModel> onExample;
  final VoidCallback? onAddBuild;
  final VoidCallback? onReplay;

  @override
  Widget build(BuildContext context) => FloatingPanel(
        onClaim: onClaim,
        padding: const EdgeInsets.all(6),
        child: ListenableBuilder(
          listenable: Listenable.merge(
              [controller, soundEnabled, erasing, ?settings]),
          builder: (context, _) {
            return Row(mainAxisSize: MainAxisSize.min, children: [
              FileMenus(
                controller: controller,
                onNew: onNew,
                onOpen: onOpen,
                onDownload: onDownload,
                onExample: onExample,
                onAddBuild: onAddBuild,
                onReplay: onReplay,
                settings: settings,
                onDone: onDone,
              ),
              _action(LucideIcons.undo2, 'Deshacer  Ctrl+Z',
                  controller.canUndo ? controller.undo : null),
              _action(LucideIcons.redo2, 'Rehacer  Ctrl+Y',
                  controller.canRedo ? controller.redo : null),
              _action(LucideIcons.eraser, 'Borrar', onToggleErase,
                  active: erasing.value),
              _action(
                  soundEnabled.value ? LucideIcons.volume2 : LucideIcons.volumeX,
                  soundEnabled.value ? 'Sonido activado' : 'Sonido desactivado',
                  () => soundEnabled.value = !soundEnabled.value),
              _action(LucideIcons.circleHelp, 'Controles', onToggleHelp,
                  active: helpVisible),
              _BaseButton(controller: controller, onChanged: onBaseChanged),
              if (settings != null) _SettingsButton(settings: settings!),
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

/// Boton de ajustes del escritorio: abre el mismo menu que la barra compacta.
final class _SettingsButton extends StatefulWidget {
  const _SettingsButton({required this.settings});

  final AppSettings settings;

  @override
  State<_SettingsButton> createState() => _SettingsButtonState();
}

final class _SettingsButtonState extends State<_SettingsButton> {
  final ShadPopoverController _menu = ShadPopoverController();

  @override
  void dispose() {
    _menu.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(left: 2),
        child: ShadPopover(
          controller: _menu,
          popover: (context) => SizedBox(
            width: 180,
            child: SettingsMenu(settings: widget.settings, onPicked: _menu.hide),
          ),
          child: ShadTooltip(
            builder: (_) => const Text('Ajustes'),
            child: ShadIconButton.ghost(
              width: 32,
              height: 32,
              iconSize: 16,
              icon: const Icon(LucideIcons.settings),
              onPressed: _menu.toggle,
            ),
          ),
        ),
      );
}

/// Boton Base del escritorio: ancho, fondo y color de la placa.
final class _BaseButton extends StatefulWidget {
  const _BaseButton({required this.controller, this.onChanged});

  final AssemblyController controller;
  final VoidCallback? onChanged;

  @override
  State<_BaseButton> createState() => _BaseButtonState();
}

final class _BaseButtonState extends State<_BaseButton> {
  final ShadPopoverController _menu = ShadPopoverController();

  @override
  void dispose() {
    _menu.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(left: 2),
        child: ShadPopover(
          controller: _menu,
          popover: (context) => SizedBox(
            width: 240,
            child: BaseMenu(
              controller: widget.controller,
              touch: false,
              onChanged: widget.onChanged,
            ),
          ),
          child: ShadTooltip(
            builder: (_) => const Text('Base'),
            child: ShadIconButton.ghost(
              width: 32,
              height: 32,
              iconSize: 16,
              icon: const Icon(LucideIcons.grid3x3),
              onPressed: _menu.toggle,
            ),
          ),
        ),
      );
}
