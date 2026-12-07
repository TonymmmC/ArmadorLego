import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

extension ShadTextStyles on ShadThemeData {
  /// Texto apagado con color explicito (el tema base no define color).
  TextStyle get mutedText =>
      textTheme.muted.copyWith(color: colorScheme.mutedForeground);
}

/// Superficie flotante comun a todos los paneles sobre la escena.
///
/// Reclama el clic para la UI y no toma el foco: el teclado sigue en la escena.
final class FloatingPanel extends StatelessWidget {
  const FloatingPanel({
    super.key,
    required this.child,
    required this.onClaim,
    this.padding = EdgeInsets.zero,
    this.excludeFocus = true,
  });

  final Widget child;
  final VoidCallback onClaim;

  /// Falso en paneles con un campo de texto: ese panel decide que excluir.
  final bool excludeFocus;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final scheme = ShadTheme.of(context).colorScheme;
    return Listener(
      onPointerDown: (_) => onClaim(),
      // La rueda sobre el panel no llega a la camara de la escena.
      onPointerSignal: (event) => GestureBinding.instance.pointerSignalResolver
          .register(event, (_) {}),
      child: ExcludeFocus(
        excluding: excludeFocus,
        child: DefaultTextStyle.merge(
          style: TextStyle(color: scheme.foreground),
          child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: scheme.card,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: scheme.border),
            boxShadow: const [
              BoxShadow(
                color: Color(0x0F000000),
                blurRadius: 12,
                offset: Offset(0, 4),
              ),
              BoxShadow(
                color: Color(0x0A000000),
                blurRadius: 2,
                offset: Offset(0, 1),
              ),
            ],
          ),
          child: child,
        ),
        ),
      ),
    );
  }
}

/// Titulo pequeno de seccion dentro de un panel.
final class PanelLabel extends StatelessWidget {
  const PanelLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Text(
        text,
        style: ShadTheme.of(context)
            .textTheme
            .small
            .copyWith(fontSize: 12, fontWeight: FontWeight.w500),
      );
}
