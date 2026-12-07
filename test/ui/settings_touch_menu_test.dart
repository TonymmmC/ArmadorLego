import 'package:brick_assembler/application/app_settings.dart';
import 'package:brick_assembler/application/assembly_controller.dart';
import 'package:brick_assembler/ui/touch_controls.dart';
import 'package:brick_assembler/ui/ui_scale.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

/// Calidad e interfaz desde el menu "..." de la barra compacta, en celular.
void main() {
  late AssemblyController controller;
  late ValueNotifier<bool> sound;
  late AppSettings settings;

  setUp(() {
    controller = AssemblyController();
    sound = ValueNotifier(true);
    settings = AppSettings(MemorySettingsStore(), touchFirst: true);
  });

  tearDown(() {
    controller.dispose();
    sound.dispose();
    settings.dispose();
  });

  Future<void> pump(WidgetTester tester, UiSize size,
      {Size screen = const Size(390, 844)}) async {
    tester.view.physicalSize = screen * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    settings.setUiSize(size);
    await tester.pumpWidget(ShadApp(
      home: ListenableBuilder(
        listenable: settings,
        builder: (context, _) => Stack(children: [
          Positioned.fill(
            child: UiScaleLayer(
              factor: settings.uiSize.factor,
              child: Stack(children: [
                Positioned(
                  right: 12,
                  top: 12,
                  child: CompactBar(
                    controller: controller,
                    soundEnabled: sound,
                    partsOpen: false,
                    onClaim: () {},
                    onToggleHelp: () {},
                    onToggleParts: () {},
                    onNew: () {},
                    onOpen: () {},
                    onDownload: () {},
                    onExample: (_) {},
                    settings: settings,
                  ),
                ),
              ]),
            ),
          ),
        ]),
      ),
    ));
    await tester.pumpAndSettle();
  }

  const screen = Size(390, 844);

  Rect panelRect(WidgetTester tester) =>
      tester.getRect(find.byType(SingleChildScrollView).last);

  /// La fuente de pruebas ensancha el texto: un desborde horizontal de una
  /// etiqueta no cuenta, cualquier otro error si.
  void expectNoLayoutErrors(WidgetTester tester) {
    Object? error;
    while ((error = tester.takeException()) != null) {
      expect(error.toString(), contains('overflowed by'));
      expect(error.toString(), contains('on the right'));
    }
  }

  Future<void> openMenu(WidgetTester tester) async {
    await tester.tap(find.byIcon(LucideIcons.ellipsis));
    await tester.pumpAndSettle();
  }

  for (final size in UiSize.values) {
    group('interfaz ${size.label}', () {
      testWidgets('Baja se alcanza, se elige y la calidad cambia',
          (tester) async {
        await pump(tester, size);
        await openMenu(tester);
        final baja = find.text('Baja');
        expect(baja, findsOneWidget);
        // El panel abre bajo la barra y cabe en la pantalla.
        final bar = tester.getRect(find.byType(CompactBar));
        final panel = tester.getRect(find.byType(SingleChildScrollView).last);
        expect(panel.top, greaterThanOrEqualTo(bar.bottom));
        expect(panel.bottom, lessThanOrEqualTo(screen.height));
        expect(panel.right, lessThanOrEqualTo(screen.width));
        await tester.ensureVisible(baja);
        await tester.pumpAndSettle();
        final rect = tester.getRect(baja);
        expect(rect.top, greaterThanOrEqualTo(panel.top));
        expect(rect.bottom, lessThanOrEqualTo(panel.bottom));
        await tester.tap(baja);
        await tester.pumpAndSettle();
        expect(settings.quality, QualityChoice.low);
        expectNoLayoutErrors(tester);
      });

      testWidgets('el menu y Ejemplos abren bajo la barra y dentro de pantalla',
          (tester) async {
        await pump(tester, size);
        final bar = tester.getRect(find.byType(CompactBar));
        await tester.tap(find.byIcon(LucideIcons.shapes));
        await tester.pumpAndSettle();
        final examples = tester.getRect(find.text('Animado'));
        expect(examples.top, greaterThanOrEqualTo(bar.bottom));
        expect(examples.bottom, lessThanOrEqualTo(screen.height));
        await tester.tapAt(const Offset(5, 400));
        await tester.pumpAndSettle();
        await openMenu(tester);
        final panel = panelRect(tester);
        expect(panel.top, greaterThanOrEqualTo(bar.bottom));
        expect(panel.bottom, lessThanOrEqualTo(screen.height));
        expect(panel.left, greaterThanOrEqualTo(0));
        expect(panel.right, lessThanOrEqualTo(screen.width));
        expectNoLayoutErrors(tester);
      });

      testWidgets('los paneles miden segun el factor de la interfaz',
          (tester) async {
        await pump(tester, size);
        await openMenu(tester);
        final menuWidth = panelRect(tester).width;
        // El panel mide 240 de contenido a escala completa.
        expect(menuWidth, closeTo(240 * size.factor, 0.5));
        await tester.tapAt(const Offset(5, 400));
        await tester.pumpAndSettle();
        await tester.tap(find.byIcon(LucideIcons.shapes));
        await tester.pumpAndSettle();
        final item = tester.getRect(find.text('Animado'));
        // Una fila de 14 px de texto no pasa de 14 px escalada.
        expect(item.height, closeTo(14 * size.factor, 0.5));
        expectNoLayoutErrors(tester);
      });

      testWidgets('en una pantalla baja el panel se acorta y hace scroll',
          (tester) async {
        const short = Size(390, 560);
        await pump(tester, size, screen: short);
        final bar = tester.getRect(find.byType(CompactBar));
        await openMenu(tester);
        final panel = panelRect(tester);
        expect(panel.top, greaterThanOrEqualTo(bar.bottom));
        expect(panel.bottom, lessThanOrEqualTo(short.height));
        await tester.ensureVisible(find.text('Baja'));
        await tester.pumpAndSettle();
        final baja = tester.getRect(find.text('Baja'));
        expect(baja.bottom, lessThanOrEqualTo(panel.bottom));
        expect(baja.top, greaterThanOrEqualTo(panel.top));
        expectNoLayoutErrors(tester);
      });

      testWidgets('elegir el tamano deja el menu usable', (tester) async {
        await pump(tester, size);
        await openMenu(tester);
        final other =
            size == UiSize.small ? UiSize.large : UiSize.small;
        await tester.ensureVisible(find.text(other.label));
        await tester.pumpAndSettle();
        await tester.tap(find.text(other.label));
        await tester.pumpAndSettle();
        expect(settings.uiSize, other);
        expectNoLayoutErrors(tester);
        await openMenu(tester);
        expect(find.text('Baja'), findsOneWidget);
        expectNoLayoutErrors(tester);
      });
    });
  }
}
