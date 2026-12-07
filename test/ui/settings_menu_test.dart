import 'package:brick_assembler/application/app_settings.dart';
import 'package:brick_assembler/ui/settings_menu.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

void main() {
  late MemorySettingsStore store;
  late AppSettings settings;

  setUp(() {
    store = MemorySettingsStore();
    settings = AppSettings(store, touchFirst: true);
  });

  Future<void> pump(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ShadApp(
      home: Align(
        alignment: Alignment.topRight,
        child: SizedBox(width: 200, child: SettingsMenu(settings: settings)),
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('lista Auto, Alta, Media y Baja', (tester) async {
    await pump(tester);
    for (final label in ['Auto', 'Alta', 'Media', 'Baja']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('CALIDAD'), findsOneWidget);
  });

  testWidgets('la opcion elegida lleva palomita', (tester) async {
    await pump(tester);
    expect(find.byIcon(LucideIcons.check), findsNWidgets(2));
    await tester.tap(find.text('Media'));
    await tester.pumpAndSettle();
    expect(settings.quality, QualityChoice.medium);
    expect(find.byIcon(LucideIcons.check), findsNWidgets(2));
  });

  testWidgets('elegir guarda la calidad', (tester) async {
    await pump(tester);
    await tester.tap(find.text('Baja'));
    await tester.pumpAndSettle();
    expect(AppSettings(store, touchFirst: true).quality, QualityChoice.low);
  });

  testWidgets('lista Pequeño, Mediano y Grande y guarda el tamaño',
      (tester) async {
    await pump(tester);
    for (final label in ['Pequeño', 'Mediano', 'Grande']) {
      expect(find.text(label), findsOneWidget);
    }
    await tester.tap(find.text('Pequeño'));
    await tester.pumpAndSettle();
    expect(settings.uiSize, UiSize.small);
    expect(AppSettings(store, touchFirst: true).uiSize, UiSize.small);
    expect(find.byIcon(LucideIcons.check), findsNWidgets(2));
  });
}
