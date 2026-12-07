import 'package:brick_assembler/application/app_settings.dart';
import 'package:brick_assembler/application/assembly_controller.dart';
import 'package:brick_assembler/domain/grid.dart';
import 'package:brick_assembler/ui/touch_controls.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

void main() {
  late AssemblyController controller;
  late ValueNotifier<bool> sound;
  var replays = 0;

  setUp(() {
    controller = AssemblyController();
    sound = ValueNotifier(true);
    replays = 0;
  });

  tearDown(() {
    controller.dispose();
    sound.dispose();
  });

  Future<void> openFileMenu(WidgetTester tester, {AppSettings? settings}) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ShadApp(
      home: Align(
        alignment: Alignment.topRight,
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
          onReplay: () => replays++,
          settings: settings,
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(LucideIcons.folderOpen));
    await tester.pumpAndSettle();
  }

  testWidgets('Ver armado aparece deshabilitado con la construccion vacia',
      (tester) async {
    await openFileMenu(tester);
    expect(find.text('Ver armado'), findsOneWidget);
    final item = tester.widget<ShadContextMenuItem>(
        find.widgetWithText(ShadContextMenuItem, 'Ver armado'));
    expect(item.enabled, isFalse);
    await tester.tap(find.text('Ver armado'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(replays, 0);
  });

  testWidgets('Ver armado se habilita con piezas y dispara la accion',
      (tester) async {
    controller.beginSpawn(silent: true);
    controller.dragTo([const GridPos(1, 0, 1)]);
    controller.endDrag();
    await openFileMenu(tester);
    final item = tester.widget<ShadContextMenuItem>(
        find.widgetWithText(ShadContextMenuItem, 'Ver armado'));
    expect(item.enabled, isTrue);
    await tester.tap(find.text('Ver armado'));
    await tester.pumpAndSettle();
    expect(replays, 1);
  });

  testWidgets('Ver armado queda deshabilitado en modo Al instante',
      (tester) async {
    final settings = AppSettings(MemorySettingsStore(), touchFirst: true)
      ..setAnimateBuilds(false);
    addTearDown(settings.dispose);
    controller.beginSpawn(silent: true);
    controller.dragTo([const GridPos(1, 0, 1)]);
    controller.endDrag();
    await openFileMenu(tester, settings: settings);
    final item = tester.widget<ShadContextMenuItem>(
        find.widgetWithText(ShadContextMenuItem, 'Ver armado'));
    expect(item.enabled, isFalse);
  });
}
