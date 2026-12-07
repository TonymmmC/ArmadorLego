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
import 'ui_scale.dart';
import 'parts_panel.dart' show Divider;

/// Altura minima de un area tactil.
const double _tap = 44;

/// Catalogo en pantallas chicas: barra inferior plegable.
///
/// Plegada muestra la pieza elegida, que se puede arrastrar o tocar. Abierta
/// agrega categorias, piezas y colores en listas horizontales. Mientras un
/// dedo sostiene una pieza la barra se pliega para dejar ver la escena; su
/// caja sigue siendo la zona de quitar.
final class PartsSheet extends StatefulWidget {
  const PartsSheet({
    super.key,
    required this.controller,
    required this.input,
    required this.trashKey,
    this.startOpen = true,
  });

  final AssemblyController controller;
  final ViewportInput input;
  final GlobalKey trashKey;
  final bool startOpen;

  @override
  State<PartsSheet> createState() => _PartsSheetState();
}

final class _PartsSheetState extends State<PartsSheet> {
  late bool _open = widget.startOpen;
  late BrickCategory _category = widget.controller.selectedType.category;
  late BrickType _lastSelected = widget.controller.selectedType;
  final PartSearchController _search = PartSearchController();
  bool _searching = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_followSelection);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_followSelection);
    _search.dispose();
    super.dispose();
  }

  void _closeSearch() {
    _search.clear();
    _search.dismiss();
    setState(() => _searching = false);
  }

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
    return SizedBox(
      key: widget.trashKey,
      width: double.infinity,
      child: Stack(children: [
        FloatingPanel(
          onClaim: widget.input.claimUi,
          excludeFocus: false,
          child: ListenableBuilder(
            listenable: Listenable.merge(
                [
              widget.controller,
              widget.input.carrying,
              widget.input.selection,
              _search,
            ]),
            builder: (context, _) {
              final open = _open && !widget.input.carrying.value;
              return AnimatedSize(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  open
                      ? (_searching
                          ? _searchHeader()
                          : ExcludeFocus(child: _openHeader()))
                      : ExcludeFocus(child: _closedHeader()),
                  if (open) ...[
                    _line(context),
                    SizedBox(
                        height: 132,
                        child: ExcludeFocus(child: _partsList())),
                    _line(context),
                    SizedBox(
                        height: 52,
                        child: ExcludeFocus(child: _colorsList())),
                  ],
                ]),
              );
            },
          ),
        ),
        Positioned.fill(child: _TrashStrip(
              controller: widget.controller, input: widget.input)),
      ]),
    );
  }

  Widget _line(BuildContext context) => Divider(
        color: ShadTheme.of(context).colorScheme.border,
      );

  Widget _toggle({required bool open}) => ShadIconButton.ghost(
        width: UiScale.target(context, _tap),
        height: UiScale.target(context, _tap),
        iconSize: 20,
        icon: Icon(open ? LucideIcons.chevronDown : LucideIcons.chevronUp),
        onPressed: () => setState(() => _open = !open),
      );

  Widget _openHeader() => SizedBox(
        height: 56,
        child: Row(children: [
          Expanded(
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.only(left: 8),
              children: [
                for (final category in BrickCategory.values)
                  _CategoryChip(
                    label: category.label,
                    selected: category == _category,
                    onTap: () => setState(() => _category = category),
                  ),
              ],
            ),
          ),
          ShadIconButton.ghost(
            width: UiScale.target(context, _tap),
            height: UiScale.target(context, _tap),
            iconSize: 20,
            icon: const Icon(LucideIcons.search),
            onPressed: () => setState(() => _searching = true),
          ),
          _toggle(open: true),
          const SizedBox(width: 4),
        ]),
      );

  /// Campo de busqueda en lugar de las categorias; la x lo cierra.
  Widget _searchHeader() => SizedBox(
        height: 56,
        child: Row(children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(left: 8),
              child: PartSearchField(
                search: _search,
                autofocus: true,
                onClose: _closeSearch,
              ),
            ),
          ),
          ShadIconButton.ghost(
            width: UiScale.target(context, _tap),
            height: UiScale.target(context, _tap),
            iconSize: 20,
            icon: const Icon(LucideIcons.x),
            onPressed: _closeSearch,
          ),
          const SizedBox(width: 4),
        ]),
      );

  /// Plegada: la pieza elegida (arrastrable) y su nombre; tocar el nombre abre.
  Widget _closedHeader() {
    final theme = ShadTheme.of(context);
    final type = widget.controller.selectedType;
    final color = widget.controller.selectedColor;
    return SizedBox(
      height: 64,
      child: Row(children: [
        const SizedBox(width: 8),
        _PartCard(
          type: type,
          color: Color(color.argb),
          selected: true,
          input: widget.input,
          onPicked: _search.dismiss,
          width: 84,
          height: 52,
          iconSize: const Size(56, 42),
          showName: false,
        ),
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => _open = true),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(type.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.small.copyWith(
                          fontSize: 13, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(color.name,
                      maxLines: 1,
                      style: theme.mutedText.copyWith(fontSize: 12)),
                ],
              ),
            ),
          ),
        ),
        _toggle(open: false),
        const SizedBox(width: 4),
      ]),
    );
  }

  Widget _partsList() {
    final searching = _searching && _search.active;
    final types =
        searching ? _search.results : BrickCatalog.inCategory(_category);
    if (searching && types.isEmpty) return const NoResults();
    final color = Color(widget.controller.selectedColor.argb);
    return ListView.separated(
      key: PageStorageKey(searching ? 'resultados' : _category),
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      itemCount: types.length,
      separatorBuilder: (_, _) => const SizedBox(width: 6),
      itemBuilder: (context, index) => _PartCard(
        type: types[index],
        color: color,
        selected: widget.controller.selectedType == types[index],
        input: widget.input,
        onPicked: _search.dismiss,
        width: 104,
        height: 120,
        iconSize: const Size(84, 63),
      ),
    );
  }

  Widget _colorsList() {
    // Con una pieza seleccionada la paleta muestra y cambia su color.
    final current =
        widget.input.selectedBrickColor ?? widget.controller.selectedColor;
    return ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        children: [
          for (final color in BrickPalette.all)
            _Swatch(
              color,
              selected: current == color,
              onTap: () => widget.input.pickColor(color),
            ),
          // Separador del grupo de vidrios.
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
            child: SizedBox(
              width: 1,
              child: ColoredBox(color: ShadTheme.of(context).colorScheme.border),
            ),
          ),
          for (final color in BrickPalette.transparent)
            _Swatch(
              color,
              selected: current == color,
              onTap: () => widget.input.pickColor(color),
            ),
        ],
    );
  }
}

final class _CategoryChip extends StatelessWidget {
  const _CategoryChip(
      {required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final scheme = theme.colorScheme;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: 56,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: Container(
          height: _tap - 6,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: selected ? scheme.foreground : const Color(0x00000000),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            label,
            style: theme.textTheme.small.copyWith(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: selected ? scheme.background : scheme.mutedForeground,
            ),
          ),
        ),
      ),
    );
  }
}

final class _PartCard extends StatelessWidget {
  const _PartCard({
    required this.type,
    required this.color,
    required this.selected,
    required this.input,
    required this.onPicked,
    required this.width,
    required this.height,
    required this.iconSize,
    this.showName = true,
  });

  final BrickType type;
  final Color color;
  final bool selected;
  final ViewportInput input;
  final VoidCallback onPicked;
  final double width;
  final double height;
  final Size iconSize;
  final bool showName;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final scheme = theme.colorScheme;
    return Listener(
      // Pointer down crudo: arrastrar hacia arriba saca la pieza a la escena.
      onPointerDown: (event) {
        // Al elegir una pieza el teclado se cierra.
        onPicked();
        input.pickFromPanel(
          type,
          touch: event.kind == PointerDeviceKind.touch,
        );
      },
      child: Container(
        width: width,
        height: height,
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: scheme.card,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected ? scheme.foreground : scheme.border,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Column(children: [
          Expanded(
            child: Center(
                child: BrickIcon(type: type, color: color, size: iconSize)),
          ),
          if (showName)
            SizedBox(
              width: double.infinity,
              height: 28,
              child: Text(
                type.name,
                maxLines: 2,
                overflow: TextOverflow.clip,
                style: theme.textTheme.small.copyWith(
                    fontSize: 11, fontWeight: FontWeight.w500, height: 1.2),
              ),
            ),
          if (showName)
            SizedBox(
              width: double.infinity,
              child: Text(
                type.id,
                maxLines: 1,
                style: theme.mutedText.copyWith(
                  fontFamily: 'packages/shadcn_ui/GeistMono',
                  fontSize: 10,
                  height: 1.2,
                ),
              ),
            ),
        ]),
      ),
    );
  }
}

final class _Swatch extends StatelessWidget {
  const _Swatch(this.color, {required this.selected, required this.onTap});

  final BrickColor color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = ShadTheme.of(context).colorScheme;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: SizedBox(
        width: UiScale.target(context, _tap),
        height: UiScale.target(context, 52),
        child: Center(
          child: Container(
            width: 32,
            height: 32,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: selected ? scheme.foreground : const Color(0x00000000),
                width: 1.5,
              ),
            ),
            child: ColorDot(color: color),
          ),
        ),
      ),
    );
  }
}

/// Aviso de quitar sobre la barra mientras se arrastra una pieza de la escena.
final class _TrashStrip extends StatelessWidget {
  const _TrashStrip({required this.controller, required this.input});

  final AssemblyController controller;
  final ViewportInput input;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([controller, input.touchMode]),
        builder: (context, _) {
          final scheme = ShadTheme.of(context).colorScheme;
          final drag = controller.drag;
          final show = drag != null && !drag.isSpawn && !input.touchMode.value;
          return IgnorePointer(
            child: AnimatedOpacity(
              opacity: show ? 1 : 0,
              duration: const Duration(milliseconds: 140),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: scheme.background.withValues(alpha: 0.985),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: scheme.destructive, width: 1.5),
                ),
                child: Center(
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(LucideIcons.trash2,
                        size: 20, color: scheme.foreground),
                    const SizedBox(width: 10),
                    DefaultTextStyle.merge(
                      style: TextStyle(
                          color: scheme.foreground,
                          fontSize: 14,
                          fontWeight: FontWeight.w600),
                      child: const Text('Quitar'),
                    ),
                  ]),
                ),
              ),
            ),
          );
        },
      );
}
