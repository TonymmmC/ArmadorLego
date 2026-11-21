import 'package:material_ui/material_ui.dart';

import '../application/assembly_controller.dart';
import 'panel.dart';

/// Tabla de controles. El docente la ve sin preguntar como se usa.
final class HelpCard extends StatelessWidget {
  const HelpCard({super.key});

  static const _rows = [
    ('Arrastrar pieza', 'Mover (con lo encajado encima)'),
    ('Arrastrar vacio', 'Girar camara'),
    ('Clic derecho + arrastrar', 'Desplazar camara'),
    ('Rueda', 'Zoom hacia el cursor'),
    ('R  /  Shift+R', 'Rotar 90 grados'),
    ('Supr', 'Quitar pieza'),
    ('Doble clic', 'Centrar en la pieza'),
    ('Ctrl+Z  /  Ctrl+Y', 'Deshacer  /  rehacer'),
    ('Esc', 'Cancelar arrastre'),
  ];

  @override
  Widget build(BuildContext context) => FloatingPanel(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const PanelLabel('Controles'),
            for (final (input, action) in _rows) _HelpRow(input, action),
          ],
        ),
      );
}

final class _HelpRow extends StatelessWidget {
  const _HelpRow(this.input, this.action);

  final String input;
  final String action;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          SizedBox(
            width: 168,
            child: Text(input,
                style: const TextStyle(
                    fontSize: 12.5, fontWeight: FontWeight.w600)),
          ),
          Text(action,
              style: const TextStyle(fontSize: 12.5, color: Color(0xFF4A5563))),
        ]),
      );
}

/// Pista contextual durante el arrastre.
final class DragHint extends StatelessWidget {
  const DragHint({super.key, required this.controller});

  final AssemblyController controller;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final drag = controller.drag;
          final visible = drag != null && drag.isVisible;
          final valid = drag?.placement.isValid ?? true;
          return AnimatedOpacity(
            opacity: visible ? 1 : 0,
            duration: const Duration(milliseconds: 140),
            child: FloatingPanel(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              tint: valid ? null : const Color(0xF2FFEBEE),
              child: Text(
                valid
                    ? 'R rota  ·  Esc cancela  ·  suelta en el panel para quitar'
                    : 'No encaja aqui',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: valid ? const Color(0xFF1B2A34) : const Color(0xFFB71C1C),
                ),
              ),
            ),
          );
        },
      );
}
