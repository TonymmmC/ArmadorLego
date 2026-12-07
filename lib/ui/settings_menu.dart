import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../application/app_settings.dart';

/// Opciones del menu de ajustes: calidad de dibujo y tamano de la interfaz.
/// Cada opcion marca la elegida con una palomita y guarda al tocarla.
final class SettingsMenu extends StatelessWidget {
  const SettingsMenu({super.key, required this.settings, this.onPicked});

  final AppSettings settings;

  /// Despues de elegir; la barra lo usa para cerrar el menu.
  final VoidCallback? onPicked;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: settings,
        builder: (context, _) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _Heading('Calidad'),
            for (final choice in QualityChoice.values)
              _Choice(
                label: choice.label,
                selected: settings.quality == choice,
                onPressed: () {
                  settings.setQuality(choice);
                  onPicked?.call();
                },
              ),
            const _Heading('Interfaz'),
            for (final size in UiSize.values)
              _Choice(
                label: size.label,
                selected: settings.uiSize == size,
                onPressed: () {
                  settings.setUiSize(size);
                  onPicked?.call();
                },
              ),
          ],
        ),
      );
}

final class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Text(
        text.toUpperCase(),
        style: theme.textTheme.small.copyWith(
          color: theme.colorScheme.mutedForeground,
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.6,
        ),
      ),
    );
  }
}

final class _Choice extends StatelessWidget {
  const _Choice({
    required this.label,
    required this.selected,
    required this.onPressed,
  });

  final String label;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: selected,
        label: label,
        child: ShadButton.ghost(
          width: double.infinity,
          height: 40,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          onPressed: onPressed,
          // El tick va en su propia columna fija, a la derecha.
          trailing: SizedBox(
            width: 18,
            child: selected ? const Icon(LucideIcons.check, size: 16) : null,
          ),
          child: Text(label),
        ),
      );
}
