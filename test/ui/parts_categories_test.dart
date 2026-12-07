import 'package:brick_assembler/application/assembly_controller.dart';
import 'package:brick_assembler/domain/brick_catalog.dart';
import 'package:brick_assembler/interaction/camera_rig.dart';
import 'package:brick_assembler/interaction/viewport_input.dart';
import 'package:brick_assembler/ui/parts_panel.dart';
import 'package:brick_assembler/ui/parts_sheet.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

/// Todas las categorias se recorren en el panel de escritorio y en la barra
/// inferior del celular sin desbordes ni miniaturas faltantes.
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

  testWidgets('barra inferior a 390 px recorre cada categoria', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ShadApp(
      home: Stack(children: [
        Positioned(
          left: 8,
          right: 8,
          bottom: 8,
          child: PartsSheet(
              controller: controller,
              input: input,
              trashKey: trashKey,
              startOpen: true),
        ),
      ]),
    ));
    await tester.pumpAndSettle();
    for (final category in BrickCategory.values) {
      final chip = find.text(category.label);
      await tester.ensureVisible(chip);
      await tester.pumpAndSettle();
      await tester.tap(chip);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: category.label);
      expect(find.byType(Image), findsWidgets, reason: category.label);
      final rect = tester.getRect(find.byType(PartsSheet));
      expect(rect.right, lessThanOrEqualTo(390));
    }
  });

  testWidgets('panel de escritorio recorre cada categoria', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ShadApp(
      home: Stack(children: [
        Positioned(
          left: 16,
          top: 16,
          bottom: 16,
          child:
              PartsPanel(controller: controller, input: input, trashKey: trashKey),
        ),
      ]),
    ));
    await tester.pumpAndSettle();
    for (final category in BrickCategory.values) {
      await tester.tap(find.byType(ShadSelect<BrickCategory>));
      await tester.pumpAndSettle();
      final option = find.text(category.label).last;
      await tester.ensureVisible(option);
      await tester.pumpAndSettle();
      await tester.tap(option);
      await tester.pumpAndSettle();
      // Tras elegir, la lista se cierra y queda solo el titulo del selector.
      expect(find.text(category.label), findsOneWidget, reason: category.label);
      expect(tester.takeException(), isNull, reason: category.label);
      expect(find.byType(Image), findsWidgets, reason: category.label);
    }
  });
}
