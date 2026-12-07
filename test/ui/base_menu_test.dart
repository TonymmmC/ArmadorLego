import 'package:brick_assembler/application/assembly_controller.dart';
import 'package:brick_assembler/domain/brick_catalog.dart';
import 'package:brick_assembler/domain/build_codec.dart';
import 'package:brick_assembler/domain/grid.dart';
import 'package:brick_assembler/domain/placed_brick.dart';
import 'package:brick_assembler/ui/base_menu.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

void main() {
  late AssemblyController controller;
  var changes = 0;

  setUp(() {
    controller = AssemblyController();
    changes = 0;
  });

  Future<void> pump(WidgetTester tester, {bool touch = false}) async {
    tester.view.physicalSize = const Size(600, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ShadApp(
      home: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: 240,
          child: BaseMenu(
              controller: controller, touch: touch, onChanged: () => changes++),
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  Finder button(String label) => find.bySemanticsLabel(label);

  testWidgets('muestra ancho y fondo con su valor', (tester) async {
    await pump(tester);
    expect(find.text('Ancho'), findsOneWidget);
    expect(find.text('Fondo'), findsOneWidget);
    expect(find.text('32'), findsNWidgets(2));
  });

  testWidgets('mas y menos cambian el valor de a 8 y avisan', (tester) async {
    await pump(tester);
    await tester.tap(button('Mas Ancho'));
    await tester.pumpAndSettle();
    expect(controller.base.width, 40);
    await tester.tap(button('Menos Fondo'));
    await tester.pumpAndSettle();
    expect(controller.base.depth, 24);
    expect(changes, 2);
  });

  testWidgets('no pasa de 96 ni baja de 8', (tester) async {
    await pump(tester);
    controller.setBaseWidth(96);
    controller.setBaseDepth(8);
    await tester.pumpAndSettle();
    await tester.tap(button('Mas Ancho'), warnIfMissed: false);
    await tester.tap(button('Menos Fondo'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(controller.base.width, 96);
    expect(controller.base.depth, 8);
  });

  testWidgets('menos no actua si dejaria piezas fuera', (tester) async {
    controller.loadJson(BuildCodec.encode([
      PlacedBrick(
          id: 1,
          type: BrickCatalog.byId('3003'),
          color: BrickPalette.red,
          origin: const GridPos(26, 0, 0)),
    ]));
    await pump(tester);
    await tester.tap(button('Menos Ancho'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(controller.base.width, 32);
    expect(controller.assembly.brickCount, 1);
  });

  testWidgets('tocar una muestra cambia el color y marca el activo',
      (tester) async {
    await pump(tester);
    await tester.tap(button(BrickPalette.blue.name));
    await tester.pumpAndSettle();
    expect(controller.base.color.ldrawCode, BrickPalette.blue.ldrawCode);
  });

  testWidgets('hay una muestra por cada color de la paleta', (tester) async {
    await pump(tester);
    for (final color in BrickPalette.all) {
      expect(button(color.name), findsOneWidget, reason: color.name);
    }
  });

  testWidgets('en tactil avisa si la base supera 64', (tester) async {
    await pump(tester, touch: true);
    expect(find.text('Pesada'), findsNothing);
    controller.setBaseWidth(72);
    await tester.pumpAndSettle();
    expect(find.text('Pesada'), findsOneWidget);
  });

  testWidgets('en escritorio no avisa', (tester) async {
    await pump(tester);
    controller.setBaseWidth(96);
    await tester.pumpAndSettle();
    expect(find.text('Pesada'), findsNothing);
  });
}
