import 'package:brick_assembler/application/assembly_controller.dart';
import 'package:brick_assembler/domain/brick_catalog.dart';
import 'package:brick_assembler/domain/grid.dart';
import 'package:brick_assembler/ui/parts_list_panel.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

void _place(AssemblyController c, GridPos at) {
  c.beginSpawn(silent: true);
  c.dragTo([at]);
  c.endDrag();
}

void main() {
  testWidgets('la lista sigue colocar, deshacer y rehacer', (tester) async {
    final controller = AssemblyController();
    await tester.pumpWidget(ShadApp(
      home: Align(
        alignment: Alignment.topRight,
        child: PartsListPanel(controller: controller, onClaim: () {}),
      ),
    ));

    // Plegado por defecto: solo el total.
    expect(find.text('Piezas'), findsOneWidget);
    expect(find.text('0'), findsOneWidget);
    expect(find.text('Sin piezas'), findsNothing);

    await tester.tap(find.text('Piezas'));
    await tester.pump();
    expect(find.text('Sin piezas'), findsOneWidget);

    _place(controller, const GridPos(1, 0, 1));
    controller.selectColor(BrickPalette.blue);
    _place(controller, const GridPos(9, 0, 1));
    _place(controller, const GridPos(17, 0, 1));
    await tester.pump();
    expect(find.text('Sin piezas'), findsNothing);
    expect(find.text('Ladrillo 2x2'), findsNWidgets(2));
    expect(find.text('3'), findsOneWidget);

    controller.undo();
    await tester.pump();
    expect(find.text('2'), findsOneWidget);

    controller.redo();
    await tester.pump();
    expect(find.text('3'), findsOneWidget);
  });
}
