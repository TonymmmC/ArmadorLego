import 'package:brick_assembler/application/assembly_controller.dart';
import 'package:brick_assembler/domain/grid.dart';
import 'package:brick_assembler/interaction/camera_rig.dart';
import 'package:brick_assembler/interaction/viewport_input.dart';
import 'package:brick_assembler/ui/touch_controls.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

bool isButton(Widget w) => w is Semantics && (w.properties.button ?? false);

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
    expect(find.byWidgetPredicate(isButton), findsOneWidget);
  });

  testWidgets('con una pieza tomada hay centrar, rotar y quitar de 56 px o mas',
      (tester) async {
    input.touchMode.value = true;
    controller.beginSpawn(silent: true);
    await pump(tester);
    final buttons = find.byWidgetPredicate(isButton);
    expect(buttons, findsNWidgets(3));
    for (final element in buttons.evaluate()) {
      final size = tester.getSize(find.byWidget(element.widget));
      expect(size.width, greaterThanOrEqualTo(48));
      expect(size.height, greaterThanOrEqualTo(48));
      expect(size.width, greaterThanOrEqualTo(pieceBarButton));
    }
  });

  testWidgets('Quitar y Rotar llevan icono y etiqueta', (tester) async {
    input.touchMode.value = true;
    controller.beginSpawn(silent: true);
    await pump(tester);
    expect(find.text('Quitar'), findsOneWidget);
    expect(find.text('Rotar'), findsOneWidget);
    expect(find.byIcon(LucideIcons.trash2), findsOneWidget);
  });

  testWidgets('con el mouse la barra no se muestra', (tester) async {
    input.touchMode.value = false;
    controller.beginSpawn(silent: true);
    await pump(tester);
    expect(find.byWidgetPredicate(isButton), findsNothing);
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

  group('contador del grupo', () {
    void buildStack(int n) {
      final h = controller.selectedType.heightPlates;
      for (var i = 0; i < n; i++) {
        controller.beginSpawn(silent: true);
        controller.dragTo([GridPos(0, i * h, 0)]);
        controller.endDrag();
      }
    }

    test('la etiqueta solo aparece desde dos piezas', () {
      expect(PieceBar.countLabel(0), isNull);
      expect(PieceBar.countLabel(1), isNull);
      expect(PieceBar.countLabel(2), '2 piezas');
      expect(PieceBar.countLabel(5), '5 piezas');
    });

    test('una pila seleccionada cuenta todas sus piezas', () {
      buildStack(4);
      final bottom = controller.assembly.bricks
          .reduce((a, b) => a.origin.y <= b.origin.y ? a : b);
      expect(PieceBar.heldCount(controller, bottom.id), 4);
      expect(PieceBar.heldCount(controller, null), 0);
    });

    test('al tomar la base de una pila se cuenta el grupo en el aire', () {
      buildStack(3);
      final bottom = controller.assembly.bricks
          .reduce((a, b) => a.origin.y <= b.origin.y ? a : b);
      controller.beginMove(bottom.id);
      expect(PieceBar.heldCount(controller, null), 3);
      controller.cancelDrag();
    });

    test('una pieza suelta no muestra contador', () {
      buildStack(1);
      final only = controller.assembly.bricks.single;
      expect(PieceBar.countLabel(PieceBar.heldCount(controller, only.id)), isNull);
    });
  });
}
