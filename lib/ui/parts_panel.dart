import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../application/assembly_controller.dart';
import '../domain/brick_catalog.dart';
import '../interaction/viewport_input.dart';
import 'brick_icon.dart';
import 'color_dot.dart';
import 'panel.dart';
import 'part_search_field.dart';

/// Catalogo de piezas y colores. Tambien es la papelera al arrastrar.
final class PartsPanel extends StatefulWidget {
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
  State<PartsPanel> createState() => _PartsPanelState();
}

final class _PartsPanelState extends State<PartsPanel> {
  late BrickCategory _category = widget.controller.selectedType.category;
  late BrickType _lastSelected = widget.controller.selectedType;
  final PartSearchController _search = PartSearchController();

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_followSelection);
    widget.input.focusSearch = _search.requestFocus;
  }

  @override
  void dispose() {
    if (widget.input.focusSearch == _search.requestFocus) {
      widget.input.focusSearch = null;
    }
    widget.controller.removeListener(_followSelection);
    _search.dispose();
    super.dispose();
  }

  /// El cuentagotas puede elegir una pieza de otra categoria: el panel la
  /// muestra.
  void _followSelection() {
    final selected = widget.controller.selectedType;
    if (selected == _lastSelected) return;
    _lastSelected = selected;
    if (selected.category != _category) {
      setState(() => _category = selected.category);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = ShadTheme.of(context).colorScheme;
    return SizedBox(
      key: widget.trashKey,
      width: 280,
      child: Stack(children: [
        FloatingPanel(
          onClaim: widget.input.claimUi,
          excludeFocus: false,
          child: ListenableBuilder(
            listenable: Listenable.merge(
                [widget.controller, widget.input.selection, _search]),
            builder: (context, _) => Column(children: [
              ExcludeFocus(child: const _Header()),
              Divider(color: scheme.border),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: PartSearchField(search: _search),
              ),
              if (!_search.active)
                ExcludeFocus(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: _CategoryTabs(
                      selected: _category,
                      onChanged: (value) => setState(() => _category = value),
                    ),
                  ),
                ),
              Expanded(
                child: ExcludeFocus(
                  child: !_search.active
                      ? _PartsGrid(
                          category: _category,
                          types: BrickCatalog.inCategory(_category),
                          controller: widget.controller,
                          input: widget.input,
                          onPicked: _search.dismiss,
                        )
                      : _search.results.isEmpty
                          ? const NoResults()
                          : _PartsGrid(
                              key: const ValueKey('resultados'),
                              category: null,
                              types: _search.results,
                              controller: widget.controller,
                              input: widget.input,
                              onPicked: _search.dismiss,
                            ),
                ),
              ),
              Divider(color: scheme.border),
              ExcludeFocus(child: _ColorSection(widget.controller, widget.input)),
            ]),
          ),
        ),
        Positioned.fill(
          child: ListenableBuilder(
            listenable: widget.controller,
            builder: (context, _) {
              final drag = widget.controller.drag;
              return IgnorePointer(
                child: AnimatedOpacity(
                  opacity: drag != null && !drag.isSpawn ? 1 : 0,
                  duration: const Duration(milliseconds: 140),
                  child: const _TrashOverlay(),
                ),
              );
            },
          ),
        ),
      ]),
    );
  }
}

/// Un divisor de 1px sin margen.
final class Divider extends StatelessWidget {
  const Divider({super.key, required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) =>
      SizedBox(height: 1, width: double.infinity, child: ColoredBox(color: color));
}

final class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      child: SizedBox(
        width: double.infinity,
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Armador LEGO 3D',
              style: theme.textTheme.large.copyWith(
                  fontSize: 17, fontWeight: FontWeight.w600, height: 1.2)),
        ],
        ),
      ),
    );
  }
}

/// Selector de categoria: una lista desplegable con el total de cada una.
/// Con tantas categorias, los botones en fila ocuparian todo el panel.
final class _CategoryTabs extends StatelessWidget {
  const _CategoryTabs({required this.selected, required this.onChanged});

  final BrickCategory selected;
  final ValueChanged<BrickCategory> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return ShadSelect<BrickCategory>(
      // La categoria puede cambiar desde fuera (cuentagotas): se recrea.
      key: ValueKey(selected),
      initialValue: selected,
      minWidth: 248,
      maxHeight: 440,
      onChanged: (value) {
        if (value != null) onChanged(value);
      },
      options: [
        for (final category in BrickCategory.values)
          ShadOption<BrickCategory>(
            value: category,
            // El tick va en su propia columna a la derecha, fija en todas las
            // filas; el numero queda a su izquierda, alineado a la derecha.
            selectedIcon: const SizedBox.shrink(),
            child: Row(children: [
              Expanded(child: Text(category.label)),
              SizedBox(
                width: 32,
                child: Text('${BrickCatalog.inCategory(category).length}',
                    textAlign: TextAlign.right,
                    style: theme.mutedText.copyWith(fontSize: 12)),
              ),
              const SizedBox(width: 10),
              SizedBox(
                width: 16,
                child: category == selected
                    ? const Icon(LucideIcons.check, size: 16)
                    : null,
              ),
            ]),
          ),
      ],
      selectedOptionBuilder: (context, value) => Text(value.label),
    );
  }
}

final class _CategoryChip extends StatefulWidget {
  const _CategoryChip(
      {required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_CategoryChip> createState() => _CategoryChipState();
}

final class _CategoryChipState extends State<_CategoryChip> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final scheme = theme.colorScheme;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          decoration: BoxDecoration(
            color: widget.selected ? scheme.background : const Color(0x00000000),
            borderRadius: BorderRadius.circular(6),
            boxShadow: widget.selected
                ? const [
                    BoxShadow(
                        color: Color(0x14000000),
                        blurRadius: 2,
                        offset: Offset(0, 1)),
                  ]
                : null,
          ),
          child: Text(
            widget.label,
            style: theme.textTheme.small.copyWith(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: widget.selected || _hover
                  ? scheme.foreground
                  : scheme.mutedForeground,
            ),
          ),
        ),
      ),
    );
  }
}

final class _PartsGrid extends StatelessWidget {
  const _PartsGrid({
    super.key,
    required this.category,
    required this.types,
    required this.controller,
    required this.input,
    required this.onPicked,
  });

  /// Categoria que se muestra; nula en los resultados de busqueda.
  final BrickCategory? category;
  final List<BrickType> types;
  final AssemblyController controller;
  final ViewportInput input;
  final VoidCallback onPicked;

  @override
  Widget build(BuildContext context) {
    final color = Color(controller.selectedColor.argb);
    return CustomScrollView(
      key: PageStorageKey(category ?? 'resultados'),
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          sliver: SliverGrid(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              mainAxisExtent: 152,
            ),
            delegate: SliverChildBuilderDelegate(
              (context, index) => _PartCard(
                type: types[index],
                color: color,
                selected: controller.selectedType == types[index],
                controller: controller,
                input: input,
                onPicked: onPicked,
              ),
              childCount: types.length,
            ),
          ),
        ),
      ],
    );
  }
}

final class _PartCard extends StatefulWidget {
  const _PartCard({
    required this.type,
    required this.color,
    required this.selected,
    required this.controller,
    required this.input,
    required this.onPicked,
  });

  final BrickType type;
  final Color color;
  final bool selected;
  final AssemblyController controller;
  final ViewportInput input;
  final VoidCallback onPicked;

  @override
  State<_PartCard> createState() => _PartCardState();
}

final class _PartCardState extends State<_PartCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final scheme = theme.colorScheme;
    final type = widget.type;
    final selected = widget.selected;
    final bricksTall = type.heightPlates > 3 ? type.heightPlates / 3 : 0.0;
    return MouseRegion(
      cursor: SystemMouseCursors.grab,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      // Pointer down crudo: la pieza se arrastra a la escena sin soltar.
      child: Listener(
        onPointerDown: (event) {
          // Al elegir una pieza el teclado se cierra.
          widget.onPicked();
          widget.input.pickFromPanel(
            type,
            touch: event.kind == PointerDeviceKind.touch,
            spawnAxis: Axis.horizontal,
          );
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          decoration: BoxDecoration(
            color: _hover && !selected ? scheme.muted.withValues(alpha: 0.6) : scheme.card,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: selected ? scheme.foreground : scheme.border,
              width: selected ? 1.5 : 1,
            ),
          ),
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
          child: Stack(children: [
            Column(children: [
              Expanded(
                child: Center(
                  child: BrickIcon(
                      type: type,
                      color: widget.color,
                      size: const Size(112, 84)),
                ),
              ),
              const SizedBox(height: 4),
              SizedBox(
                width: double.infinity,
                height: 30,
                child: Text(
                  type.name,
                  maxLines: 2,
                  overflow: TextOverflow.clip,
                  style: theme.textTheme.small.copyWith(
                      fontSize: 12, fontWeight: FontWeight.w500, height: 1.25),
                ),
              ),
              const SizedBox(height: 1),
              SizedBox(
                width: double.infinity,
                child: Text(
                  type.id,
                  style: theme.mutedText.copyWith(
                    fontFamily: 'packages/shadcn_ui/GeistMono',
                    fontSize: 10.5,
                    height: 1.2,
                  ),
                ),
              ),
            ]),
            if (bricksTall > 0)
              Positioned(
                right: 0,
                top: 0,
                child: Text(
                  'x${bricksTall.round()}',
                  style: theme.mutedText.copyWith(
                    fontFamily: 'packages/shadcn_ui/GeistMono',
                    fontSize: 10.5,
                  ),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

final class _ColorSection extends StatelessWidget {
  const _ColorSection(this.controller, this.input);

  final AssemblyController controller;
  final ViewportInput input;

  @override
  Widget build(BuildContext context) {
    // Con una pieza seleccionada la paleta muestra y cambia su color.
    final current = input.selectedBrickColor ?? controller.selectedColor;
    return Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              const PanelLabel('Color'),
              const Spacer(),
              Text(
                current.name,
                style: ShadTheme.of(context).mutedText.copyWith(fontSize: 12),
              ),
            ]),
            const SizedBox(height: 10),
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                for (final color in BrickPalette.all)
                  ShadTooltip(
                    builder: (_) => Text(color.name),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => input.pickColor(color),
                      child: MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: _Swatch(color, selected: current == color),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            const PanelLabel('Transparentes'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                for (final color in BrickPalette.transparent)
                  ShadTooltip(
                    builder: (_) => Text(color.name),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => input.pickColor(color),
                      child: MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: _Swatch(color, selected: current == color),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
    );
  }
}

final class _Swatch extends StatelessWidget {
  const _Swatch(this.color, {required this.selected});

  final BrickColor color;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final scheme = ShadTheme.of(context).colorScheme;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      width: 26,
      height: 26,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: selected ? scheme.foreground : const Color(0x00000000),
          width: 1.5,
        ),
      ),
      child: ColorDot(color: color),
    );
  }
}

final class _TrashOverlay extends StatelessWidget {
  const _TrashOverlay();

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final scheme = theme.colorScheme;
    return DefaultTextStyle.merge(
      style: TextStyle(color: scheme.foreground),
      child: DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.background.withValues(alpha: 0.985),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.destructive, width: 1.5),
      ),
      child: Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: scheme.foreground,
            ),
            child: Icon(LucideIcons.trash2, size: 22, color: scheme.background),
          ),
          const SizedBox(height: 14),
          Text('Quitar',
              style: theme.textTheme.small
                  .copyWith(fontSize: 14, fontWeight: FontWeight.w600)),
        ]),
      ),
      ),
    );
  }
}
