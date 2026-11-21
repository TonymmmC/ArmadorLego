import 'package:material_ui/material_ui.dart';

import '../application/assembly_controller.dart';
import '../domain/brick_catalog.dart';
import '../interaction/viewport_input.dart';
import 'brick_icon.dart';
import 'panel.dart';

/// Catalogo de piezas y colores. Tambien es la papelera al arrastrar.
final class PartsPanel extends StatelessWidget {
  const PartsPanel({
    super.key,
    required this.controller,
    required this.input,
    required this.trashKey,
  });

  final AssemblyController controller;
  final ViewportInput input;
  final GlobalKey trashKey;

  @override
  Widget build(BuildContext context) => Listener(
        onPointerDown: (_) => input.claimUi(),
        child: ListenableBuilder(
          listenable: controller,
          builder: (context, _) {
            final drag = controller.drag;
            final isTrash = drag != null && !drag.isSpawn;
            return SizedBox(
              key: trashKey,
              width: 230,
              child: Stack(children: [
                FloatingPanel(child: _content()),
                if (isTrash) const Positioned.fill(child: _TrashOverlay()),
              ]),
            );
          },
        ),
      );

  Widget _content() => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _Brand(),
          const SizedBox(height: 16),
          const PanelLabel('Piezas'),
          for (final type in BrickCatalog.all) _PartTile(type, controller, input),
          const SizedBox(height: 12),
          const PanelLabel('Color'),
          _ColorGrid(controller),
        ],
      );
}

final class _Brand extends StatelessWidget {
  const _Brand();

  @override
  Widget build(BuildContext context) => const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Armador LEGO 3D',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          SizedBox(height: 2),
          Text('Arrastra una pieza a la placa',
              style: TextStyle(fontSize: 12, color: Color(0xFF6B7480))),
        ],
      );
}

final class _PartTile extends StatelessWidget {
  const _PartTile(this.type, this.controller, this.input);

  final BrickType type;
  final AssemblyController controller;
  final ViewportInput input;

  @override
  Widget build(BuildContext context) {
    final selected = controller.selectedType == type;
    return MouseRegion(
      cursor: SystemMouseCursors.grab,
      child: Listener(
        onPointerDown: (_) {
          controller.selectType(type);
          input.armSpawn();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          margin: const EdgeInsets.only(bottom: 4),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: selected ? const Color(0xFFEFF3F8) : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(children: [
            BrickIcon(type: type, color: Color(controller.selectedColor.argb)),
            const SizedBox(width: 10),
            Expanded(child: Text(type.name, style: const TextStyle(fontSize: 13))),
            Text(type.id,
                style: const TextStyle(fontSize: 11, color: Color(0xFF9AA3AE))),
          ]),
        ),
      ),
    );
  }
}

final class _ColorGrid extends StatelessWidget {
  const _ColorGrid(this.controller);

  final AssemblyController controller;

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final color in BrickPalette.all)
            Tooltip(
              message: color.name,
              child: GestureDetector(
                onTap: () => controller.selectColor(color),
                child: _Swatch(color, selected: controller.selectedColor == color),
              ),
            ),
        ],
      );
}

final class _Swatch extends StatelessWidget {
  const _Swatch(this.color, {required this.selected});

  final BrickColor color;
  final bool selected;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        width: 40,
        height: 26,
        decoration: BoxDecoration(
          color: Color(color.argb),
          borderRadius: BorderRadius.circular(7),
          border: Border.all(
            color: selected ? const Color(0xFF1B2A34) : const Color(0x22000000),
            width: selected ? 2.5 : 1,
          ),
        ),
      );
}

final class _TrashOverlay extends StatelessWidget {
  const _TrashOverlay();

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          color: const Color(0xEEFFEBEE),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE53935), width: 2),
        ),
        child: const Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.delete_outline, color: Color(0xFFE53935), size: 36),
            SizedBox(height: 6),
            Text('Suelta aqui para quitar',
                style: TextStyle(
                    color: Color(0xFFB71C1C), fontWeight: FontWeight.w600)),
          ]),
        ),
      );
}
