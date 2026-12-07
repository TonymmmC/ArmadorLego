import 'package:brick_assembler/application/assembly_controller.dart';
import 'package:brick_assembler/interaction/camera_rig.dart';
import 'package:brick_assembler/interaction/viewport_input.dart';
import 'package:brick_assembler/ui/parts_sheet.dart';
import 'package:brick_assembler/ui/touch_controls.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

/// Barra inferior y botones flotantes a anchos de celular y tablet.
void main() {
  late AssemblyController controller;
  late ViewportInput input;
  final trashKey = GlobalKey();

  setUp(() {
    controller = AssemblyController();
    input = ViewportInput(controller, CameraRig(), isOverTrash: (_) => false);
  });

  tearDown(() {
    input.dispose();
    controller.dispose();
  });

  Future<void> pump(WidgetTester tester, Size size,
      {bool startOpen = true}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ShadApp(
      home: Stack(children: [
        Positioned(
          right: 12,
          top: 300,
          child: PieceBar(
              controller: controller, input: input, onRecenter: () {}),
        ),
        Positioned(
          left: 8,
          right: 8,
          bottom: 8,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
              child: TouchActions(controller: controller, input: input),
            ),
            PartsSheet(
              controller: controller,
              input: input,
              trashKey: trashKey,
              startOpen: startOpen,
            ),
          ]),
        ),
      ]),
    ));
    await tester.pumpAndSettle();
  }

  for (final size in const [Size(390, 844), Size(820, 1180)]) {
    group('${size.width.toInt()} px', () {
      testWidgets('se arma sin desbordes y cabe en el ancho', (tester) async {
        await pump(tester, size);
        expect(tester.takeException(), isNull);
        final sheet = tester.getRect(find.byType(PartsSheet));
        expect(sheet.left, greaterThanOrEqualTo(0));
        expect(sheet.right, lessThanOrEqualTo(size.width));
        expect(sheet.bottom, lessThanOrEqualTo(size.height));
      });

      testWidgets('los botones de deshacer y rehacer miden 44 px o mas',
          (tester) async {
        await pump(tester, size);
        final buttons = find.byType(ShadIconButton);
        expect(buttons, findsWidgets);
        for (final element in buttons.evaluate()) {
          final box = tester.getSize(find.byWidget(element.widget));
          expect(box.width, greaterThanOrEqualTo(44));
          expect(box.height, greaterThanOrEqualTo(44));
        }
      });

      testWidgets('plegada deja una barra baja y no tapa la escena',
          (tester) async {
        await pump(tester, size, startOpen: false);
        expect(tester.getSize(find.byType(PartsSheet)).height, lessThan(110));
      });

      testWidgets('abierta ocupa menos de un tercio del alto', (tester) async {
        await pump(tester, size);
        expect(tester.getSize(find.byType(PartsSheet)).height,
            lessThan(size.height / 3));
      });
    });
  }

  testWidgets('rotar y quitar aparecen con una pieza en el aire',
      (tester) async {
    await pump(tester, const Size(390, 844));
    expect(find.byIcon(LucideIcons.rotateCw), findsNothing);
    input.touchMode.value = true;
    controller.beginSpawn();
    await tester.pump();
    expect(find.byIcon(LucideIcons.rotateCw), findsOneWidget);
    expect(find.byIcon(LucideIcons.trash2), findsWidgets);
  });

  testWidgets('con mouse los botones contextuales no aparecen',
      (tester) async {
    await pump(tester, const Size(390, 844));
    input.touchMode.value = false;
    controller.beginSpawn();
    await tester.pump();
    expect(find.byIcon(LucideIcons.rotateCw), findsNothing);
  });

  testWidgets('tocar el nombre de la barra plegada la abre', (tester) async {
    await pump(tester, const Size(390, 844), startOpen: false);
    final before = tester.getSize(find.byType(PartsSheet)).height;
    await tester.tap(find.text(controller.selectedType.name));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(PartsSheet)).height, greaterThan(before));
  });

  testWidgets('la barra se pliega mientras un dedo sostiene una pieza',
      (tester) async {
    await pump(tester, const Size(390, 844));
    final open = tester.getSize(find.byType(PartsSheet)).height;
    input.carrying.value = true;
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(PartsSheet)).height, lessThan(open));
    input.carrying.value = false;
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(PartsSheet)).height, open);
  });
}
