import 'package:brick_assembler/application/assembly_controller.dart';
import 'package:brick_assembler/interaction/camera_rig.dart';
import 'package:brick_assembler/interaction/viewport_input.dart';
import 'package:brick_assembler/ui/touch_controls.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

void main() {
  late AssemblyController controller;
  late ViewportInput input;

  setUp(() {
    controller = AssemblyController();
    input = ViewportInput(controller, CameraRig(), isOverTrash: (_) => false);
  });

  tearDown(() {
    input.dispose();
    controller.dispose();
  });

  Future<void> pump(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ShadApp(
      home: Align(
        alignment: Alignment.centerRight,
        child: PieceBar(
            controller: controller, input: input, onRecenter: () {}),
      ),
    ));
    await tester.pumpAndSettle();
  }

  test('la barra solo aparece con un dedo y una pieza como objetivo', () {
    bool v(bool touch, bool target, bool adding) => PieceBar.visibleFor(
        touch: touch, hasTarget: target, adding: adding);
    expect(v(true, true, false), isTrue);
    expect(v(false, true, false), isFalse);
    expect(v(true, false, false), isFalse);
    expect(v(true, true, true), isFalse);
  });

  testWidgets('sin pieza tomada solo queda el boton de centrar',
      (tester) async {
    input.touchMode.value = true;
    await pump(tester);
    expect(find.byIcon(LucideIcons.locateFixed), findsOneWidget);
    expect(find.byType(ShadIconButton), findsOneWidget);
  });

  testWidgets('con una pieza tomada hay centrar, rotar y quitar de 56 px o mas',
      (tester) async {
    input.touchMode.value = true;
    controller.beginSpawn(silent: true);
    await pump(tester);
    final buttons = find.byType(ShadIconButton);
    expect(buttons, findsNWidgets(3));
    for (final element in buttons.evaluate()) {
      final size = tester.getSize(find.byWidget(element.widget));
      expect(size.width, greaterThanOrEqualTo(48));
      expect(size.height, greaterThanOrEqualTo(48));
      expect(size.width, greaterThanOrEqualTo(pieceBarButton));
    }
  });

  testWidgets('con el mouse la barra no se muestra', (tester) async {
    input.touchMode.value = false;
    controller.beginSpawn(silent: true);
    await pump(tester);
    expect(find.byType(ShadIconButton), findsNothing);
  });

  testWidgets('Centrar llama a la accion', (tester) async {
    input.touchMode.value = true;
    var calls = 0;
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ShadApp(
      home: Align(
        alignment: Alignment.centerRight,
        child: PieceBar(
            controller: controller, input: input, onRecenter: () => calls++),
      ),
    ));
    await tester.tap(find.byIcon(LucideIcons.locateFixed));
    expect(calls, 1);
  });
}
