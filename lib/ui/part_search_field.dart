import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../domain/brick_catalog.dart';
import '../domain/part_search.dart';
import 'panel.dart';

/// Estado de la busqueda de piezas: texto, foco y resultados.
///
/// El filtro corre tras una pausa corta al escribir, no en cada tecla. El
/// indice del catalogo se arma una sola vez.
final class PartSearchController extends ChangeNotifier {
  PartSearchController({
    PartSearch? index,
    this.debounce = const Duration(milliseconds: 120),
  }) : _index = index ?? PartSearch.catalog {
    text.addListener(_onText);
  }

  final PartSearch _index;
  final Duration debounce;
  final TextEditingController text = TextEditingController();
  final FocusNode focus = FocusNode(debugLabel: 'busqueda de piezas');
  Timer? _timer;
  String _applied = '';
  List<BrickType> _results = const [];

  /// Hay una consulta y los resultados reemplazan la lista de la categoria.
  bool get active => _applied.isNotEmpty;

  List<BrickType> get results => _results;

  void _onText() {
    _timer?.cancel();
    if (text.text.trim().isEmpty) {
      _apply('');
    } else {
      _timer = Timer(debounce, () => _apply(text.text));
    }
    // El boton de limpiar sigue al texto, sin esperar el filtro.
    notifyListeners();
  }

  void _apply(String query) {
    final normalized = query.trim();
    if (normalized == _applied) return;
    _applied = normalized;
    _results = normalized.isEmpty ? const [] : _index.search(normalized);
    notifyListeners();
  }

  /// Vacia el campo; la categoria elegida vuelve.
  void clear() {
    text.clear();
    _apply('');
  }

  void requestFocus() {
    focus.requestFocus();
    text.selection =
        TextSelection(baseOffset: 0, extentOffset: text.text.length);
  }

  /// Cierra el teclado, por ejemplo al elegir una pieza.
  void dismiss() =>
      focus.unfocus(disposition: UnfocusDisposition.previouslyFocusedChild);

  @override
  void dispose() {
    _timer?.cancel();
    text.removeListener(_onText);
    text.dispose();
    focus.dispose();
    super.dispose();
  }
}

/// Campo "Buscar pieza" con lupa y boton para limpiar. Esc limpia el campo.
final class PartSearchField extends StatelessWidget {
  const PartSearchField({
    super.key,
    required this.search,
    this.autofocus = false,
    this.onClose,
  });

  final PartSearchController search;
  final bool autofocus;

  /// En tactil, cierra el modo de busqueda.
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final scheme = ShadTheme.of(context).colorScheme;
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: (node, event) {
        if (event is KeyDownEvent &&
            event.logicalKey == LogicalKeyboardKey.escape) {
          search.clear();
          search.dismiss();
          onClose?.call();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: ListenableBuilder(
        listenable: search.text,
        builder: (context, _) => ShadInput(
          controller: search.text,
          focusNode: search.focus,
          autofocus: autofocus,
          placeholder: const Text('Buscar pieza'),
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => search.dismiss(),
          leading: Icon(LucideIcons.search,
              size: 16, color: scheme.mutedForeground),
          trailing: search.text.text.isEmpty
              ? null
              : Semantics(
                  button: true,
                  label: 'Limpiar',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: search.clear,
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Icon(LucideIcons.x,
                          size: 16, color: scheme.mutedForeground),
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}

/// Texto de una busqueda sin coincidencias.
final class NoResults extends StatelessWidget {
  const NoResults({super.key});

  @override
  Widget build(BuildContext context) => Center(
        child: Text('Sin resultados',
            style: ShadTheme.of(context).mutedText.copyWith(fontSize: 13)),
      );
}
