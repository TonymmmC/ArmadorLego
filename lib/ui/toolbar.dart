import 'package:material_ui/material_ui.dart';

import '../application/assembly_controller.dart';
import 'panel.dart';

/// Deshacer, rehacer, vaciar y ayuda. Muestra el conteo de piezas.
final class Toolbar extends StatelessWidget {
  const Toolbar({
    super.key,
    required this.controller,
    required this.onToggleHelp,
    required this.onClaim,
  });

  final AssemblyController controller;
  final VoidCallback onToggleHelp;
  final VoidCallback onClaim;

  @override
  Widget build(BuildContext context) => Listener(
        onPointerDown: (_) => onClaim(),
        child: ListenableBuilder(
          listenable: controller,
          builder: (context, _) => FloatingPanel(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Text('${controller.assembly.brickCount} piezas',
                    style: const TextStyle(fontWeight: FontWeight.w600)),
              ),
              _button(Icons.undo, 'Deshacer (Ctrl+Z)',
                  controller.canUndo ? controller.undo : null),
              _button(Icons.redo, 'Rehacer (Ctrl+Y)',
                  controller.canRedo ? controller.redo : null),
              _button(Icons.delete_sweep_outlined, 'Vaciar la placa',
                  controller.assembly.brickCount > 0 ? controller.clearAll : null),
              _button(Icons.help_outline, 'Controles', onToggleHelp),
            ]),
          ),
        ),
      );

  static Widget _button(IconData icon, String tip, VoidCallback? onPressed) =>
      IconButton(icon: Icon(icon), tooltip: tip, onPressed: onPressed);
}
