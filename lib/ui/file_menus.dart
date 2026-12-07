import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../application/assembly_controller.dart';
import '../application/example_models.dart';
import '../domain/assembly.dart';

/// Menus Archivo y Ejemplos, comunes a la barra de escritorio y a la compacta.
final class FileMenus extends StatelessWidget {
  const FileMenus({
    super.key,
    required this.controller,
    required this.onNew,
    required this.onImport,
    required this.onExport,
    required this.onExample,
    required this.onDone,
    this.onImportLdraw,
    this.onAddBuild,
    this.onBaseSize,
    this.size = 32,
  });

  final AssemblyController controller;
  final VoidCallback onNew;
  final VoidCallback onImport;
  final VoidCallback onExport;
  final ValueChanged<ExampleModel> onExample;

  /// Opcionales: sin ellos el menu no muestra la entrada.
  final VoidCallback? onImportLdraw;
  final VoidCallback? onAddBuild;
  final ValueChanged<int>? onBaseSize;

  /// Tras cada accion: devuelve el foco a la escena para el teclado.
  final VoidCallback onDone;

  /// Lado del boton. 48 en pantallas tactiles.
  final double size;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final hasBricks = controller.assembly.brickCount > 0 ||
              controller.assembly.fixed.isNotEmpty;
          final itemHeight = size > 32 ? 44.0 : null;
          Widget item(IconData icon, String label, VoidCallback onPressed,
                  {bool enabled = true, bool checked = false}) =>
              ShadContextMenuItem(
                enabled: enabled,
                height: itemHeight,
                leading: Icon(icon, size: 16),
                trailing: checked ? const Icon(LucideIcons.check, size: 14) : null,
                onPressed: () {
                  onPressed();
                  onDone();
                },
                child: Text(label),
              );
          return Row(mainAxisSize: MainAxisSize.min, children: [
            MenuButton(
              icon: LucideIcons.folderOpen,
              tip: 'Archivo',
              size: size,
              items: [
                item(LucideIcons.filePlus, 'Nueva', onNew, enabled: hasBricks),
                item(LucideIcons.upload, 'Importar', onImport),
                if (onAddBuild != null)
                  item(LucideIcons.copyPlus, 'Agregar construcción', onAddBuild!),
                item(LucideIcons.download, 'Exportar', onExport,
                    enabled: hasBricks),
                if (onImportLdraw != null)
                  item(LucideIcons.fileInput, 'Importar LDraw', onImportLdraw!),
                if (onBaseSize != null)
                  for (final studs in BasePlates.sizes)
                    item(LucideIcons.grid3x3, 'Base $studs×$studs',
                        () => onBaseSize!(studs),
                        checked: controller.baseSize == studs),
              ],
            ),
            MenuButton(
              icon: LucideIcons.shapes,
              tip: 'Ejemplos',
              size: size,
              items: [
                for (final model in ExampleModel.all)
                  item(_exampleIcon(model), model.name, () => onExample(model)),
              ],
            ),
          ]);
        },
      );
}

IconData _exampleIcon(ExampleModel model) => switch (model.id) {
      'avion' => LucideIcons.plane,
      'ciudad' => LucideIcons.building2,
      'auto' => LucideIcons.car,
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
