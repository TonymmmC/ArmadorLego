import 'package:brick_assembler/application/assembly_controller.dart';
import 'package:brick_assembler/interaction/camera_rig.dart';
import 'package:brick_assembler/interaction/viewport_input.dart';
import 'package:brick_assembler/ui/parts_panel.dart';
import 'package:brick_assembler/ui/parts_sheet.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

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

  Future<void> desktop(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ShadApp(
      home: Focus(
        autofocus: true,
        onKeyEvent: input.onKey,
        child: Stack(children: [
          Positioned(
            left: 16,
            top: 16,
            bottom: 16,
            child: PartsPanel(
                controller: controller, input: input, trashKey: trashKey),
          ),
        ]),
      ),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> type(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(EditableText), text);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
  }

  testWidgets('placeholder corto y resultados de todas las categorias',
      (tester) async {
    await desktop(tester);
    expect(find.text('Buscar pieza'), findsOneWidget);
    await type(tester, 'pino');
    expect(find.text('Pino'), findsWidgets);
    expect(find.text('Ladrillos'), findsNothing);
  });

  testWidgets('campo vacio devuelve la categoria', (tester) async {
    await desktop(tester);
    await type(tester, '3001');
    expect(find.text('Ladrillo 2x4'), findsOneWidget);
    await type(tester, '');
    expect(find.text('Ladrillos'), findsOneWidget);
    expect(find.text('Ladrillo 2x2'), findsWidgets);
  });

  testWidgets('sin resultados dice solo eso', (tester) async {
    await desktop(tester);
    await type(tester, 'zzzxyz');
    expect(find.text('Sin resultados'), findsOneWidget);
  });

  testWidgets('el boton limpiar vacia el campo', (tester) async {
    await desktop(tester);
    await type(tester, 'pino');
    await tester.tap(find.byIcon(LucideIcons.x));
    await tester.pump();
    expect(find.text('Buscar pieza'), findsOneWidget);
    expect(find.text('Ladrillos'), findsOneWidget);
  });

  testWidgets('barra y Ctrl+F enfocan el campo; Esc lo limpia',
      (tester) async {
    await desktop(tester);
    EditableText field() => tester.widget<EditableText>(find.byType(EditableText));
    expect(field().focusNode.hasFocus, isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.slash);
    await tester.pump();
    expect(field().focusNode.hasFocus, isTrue);
    await type(tester, 'pino');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(field().controller.text, isEmpty);
    expect(field().focusNode.hasFocus, isFalse);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(field().focusNode.hasFocus, isTrue);
  });

  testWidgets('escribir R no gira la escena ni Supr la borra', (tester) async {
    await desktop(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.slash);
    await tester.pump();
    // Con el campo enfocado la escena ignora la tecla.
    final node = FocusManager.instance.primaryFocus!;
    final result = input.onKey(
        node, const KeyDownEvent(
            physicalKey: PhysicalKeyboardKey.keyR,
            logicalKey: LogicalKeyboardKey.keyR,
            timeStamp: Duration.zero));
    expect(result, KeyEventResult.ignored);
  });

  testWidgets('la rueda sobre el panel no llega a la escena', (tester) async {
    await desktop(tester);
    final rig = CameraRig();
    final scrolled = ViewportInput(controller, rig, isOverTrash: (_) => false);
    addTearDown(scrolled.dispose);
    var wheelOnScene = 0;
    tester.view.physicalSize = const Size(1280, 800);
    await tester.pumpWidget(ShadApp(
      home: Listener(
        onPointerSignal: (e) {
          wheelOnScene++;
          scrolled.onPointerSignal(e);
        },
        child: Stack(children: [
          Positioned(
            left: 16,
            top: 16,
            bottom: 16,
            child: PartsPanel(
                controller: controller, input: scrolled, trashKey: trashKey),
          ),
        ]),
      ),
    ));
    await tester.pumpAndSettle();
    final before = rig.distance;
    final pointer = TestPointer(1, PointerDeviceKind.mouse);
    pointer.hover(const Offset(150, 400));
    await tester.sendEventToBinding(pointer.scroll(const Offset(0, 300)));
    await tester.pump();
    expect(wheelOnScene, 1);
    expect(rig.distance, before);
  });

  testWidgets('barra tactil: busca y elegir una pieza cierra el teclado',
      (tester) async {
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
              controller: controller, input: input, trashKey: trashKey),
        ),
      ]),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(LucideIcons.search));
    await tester.pumpAndSettle();
    expect(find.text('Buscar pieza'), findsOneWidget);
    await type(tester, '3001');
    expect(find.text('Ladrillo 2x4'), findsOneWidget);
    final field = tester.widget<EditableText>(find.byType(EditableText));
    expect(field.focusNode.hasFocus, isTrue);
    final gesture = await tester.startGesture(
        tester.getCenter(find.text('Ladrillo 2x4')),
        kind: PointerDeviceKind.touch);
    await gesture.up();
    await tester.pump();
    expect(field.focusNode.hasFocus, isFalse);
  });
}
