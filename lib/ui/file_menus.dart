import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../application/app_settings.dart';
import '../application/assembly_controller.dart';
import '../application/example_models.dart';

/// Menus Archivo y Ejemplos, comunes a la barra de escritorio y a la compacta.
final class FileMenus extends StatelessWidget {
  const FileMenus({
    super.key,
    required this.controller,
    required this.onNew,
    required this.onOpen,
    required this.onDownload,
    required this.onExample,
    required this.onDone,
    this.onAddBuild,
    this.onReplay,
    this.settings,
    this.size = 32,
  });

  /// Modo y velocidad del armado animado de los ejemplos.
  final AppSettings? settings;

  final AssemblyController controller;
  final VoidCallback onNew;
  final VoidCallback onOpen;
  final VoidCallback onDownload;
  final ValueChanged<ExampleModel> onExample;

  /// Opcionales: sin ellos el menu no muestra la entrada.
  final VoidCallback? onAddBuild;
  final VoidCallback? onReplay;

  /// Tras cada accion: devuelve el foco a la escena para el teclado.
  final VoidCallback onDone;

  /// Lado del boton. 48 en pantallas tactiles.
  final double size;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([controller, ?settings]),
        builder: (context, _) {
          final hasBricks = controller.assembly.brickCount > 0 ||
              controller.assembly.fixed.isNotEmpty;
          final itemHeight = size > 32 ? 44.0 : null;
          Widget item(IconData icon, String label, VoidCallback onPressed,
                  {bool enabled = true, String? hint, bool? checked}) =>
              ShadContextMenuItem(
                enabled: enabled,
                height: itemHeight,
                leading: Icon(icon, size: 16),
                // El tick va en su propia columna fija, a la derecha.
                trailing: checked == null
                    ? null
                    : SizedBox(
                        width: 16,
                        child: checked
                            ? const Icon(LucideIcons.check, size: 14)
                            : null,
                      ),
                onPressed: () {
                  onPressed();
                  onDone();
                },
                child: hint == null
                    ? Text(label)
                    : ShadTooltip(
                        builder: (_) => Text(hint),
                        child: Text(label),
                      ),
              );
          return Row(mainAxisSize: MainAxisSize.min, children: [
            MenuButton(
              icon: LucideIcons.folderOpen,
              tip: 'Archivo',
              size: size,
              items: [
                item(LucideIcons.filePlus, 'Nueva', onNew,
                    enabled: hasBricks, hint: 'Vacía la escena'),
                item(LucideIcons.folderOpen, 'Abrir…', onOpen,
                    hint: 'Reemplaza la escena'),
                if (onAddBuild != null)
                  item(LucideIcons.copyPlus, 'Agregar construcción', onAddBuild!,
                      hint: 'Suma a la escena'),
                if (onReplay != null)
                  item(LucideIcons.play, 'Ver armado', onReplay!,
                      enabled: controller.assembly.brickCount > 0 &&
                          (settings?.animateBuilds ?? true),
                      hint: 'Anima la construcción'),
                item(LucideIcons.download, 'Descargar', onDownload,
                    enabled: hasBricks, hint: 'Guarda un .json'),
              ],
            ),
            MenuButton(
              icon: LucideIcons.shapes,
              tip: 'Ejemplos',
              size: size,
              items: [
                for (final model in ExampleModel.all)
                  item(_exampleIcon(model), model.name, () => onExample(model)),
                if (settings != null) ...[
                  const ShadSeparator.horizontal(
                      margin: EdgeInsets.symmetric(vertical: 4)),
                  item(LucideIcons.play, 'Animado',
                      () => settings!.setAnimateBuilds(true),
                      checked: settings!.animateBuilds),
                  item(LucideIcons.zap, 'Al instante',
                      () => settings!.setAnimateBuilds(false),
                      checked: !settings!.animateBuilds),
                  if (settings!.animateBuilds) ...[
                    const ShadSeparator.horizontal(
                        margin: EdgeInsets.symmetric(vertical: 4)),
                    for (final speed in BuildSpeed.values)
                      item(LucideIcons.gauge, speed.label,
                          () => settings!.setBuildSpeed(speed),
                          checked: settings!.buildSpeed == speed),
                  ],
                ],
              ],
            ),
          ]);
        },
      );
}

IconData _exampleIcon(ExampleModel model) => switch (model.id) {
      'avion' => LucideIcons.plane,
      'ciudad' => LucideIcons.building2,
      'auto' || 'auto-blanco' => LucideIcons.car,
      'dragon' || 'fenix' || 'serpiente' => LucideIcons.bird,
      _ => LucideIcons.house,
    };

/// Boton de icono con tooltip que abre una lista de acciones debajo.
final class MenuButton extends StatefulWidget {
  const MenuButton({
    super.key,
    required this.icon,
    required this.tip,
    required this.items,
    this.size = 32,
  });

  final IconData icon;
  final String tip;
  final List<Widget> items;
  final double size;

  @override
  State<MenuButton> createState() => _MenuButtonState();
}

final class _MenuButtonState extends State<MenuButton> {
  final ShadContextMenuController _menu = ShadContextMenuController();

  @override
  void dispose() {
    _menu.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // En pantallas tactiles no hay hover: el tooltip tapa el primer item.
    final touch = widget.size > 32;
    final button = ShadIconButton.ghost(
      width: widget.size,
      height: widget.size,
      iconSize: touch ? 20 : 16,
      icon: Icon(widget.icon),
      onPressed: _menu.toggle,
    );
    return Padding(
      padding: const EdgeInsets.only(left: 2),
      child: ShadContextMenu(
        controller: _menu,
        constraints: const BoxConstraints(minWidth: 160),
        items: widget.items,
        child: touch
            ? Semantics(button: true, label: widget.tip, child: button)
            : ShadTooltip(builder: (_) => Text(widget.tip), child: button),
      ),
    );
  }
}
