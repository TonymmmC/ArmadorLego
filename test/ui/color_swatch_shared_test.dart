import 'package:brick_assembler/application/assembly_controller.dart';
import 'package:brick_assembler/domain/brick_catalog.dart';
import 'package:brick_assembler/interaction/camera_rig.dart';
import 'package:brick_assembler/interaction/viewport_input.dart';
import 'package:brick_assembler/ui/base_menu.dart';
import 'package:brick_assembler/ui/color_dot.dart';
import 'package:brick_assembler/ui/parts_panel.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

/// El menu de la base y la paleta del panel usan la misma muestra de color,
/// con el mismo tamano visible.
void main() {
  testWidgets('menu de base y panel comparten ColorChoice del mismo tamano',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = AssemblyController();
    final input =
        ViewportInput(controller, CameraRig(), isOverTrash: (_) => false);
    addTearDown(() {
      input.dispose();
      controller.dispose();
    });

    await tester.pumpWidget(ShadApp(
      home: Row(children: [
        SizedBox(
            width: 264,
            child: BaseMenu(controller: controller, touch: false)),
        PartsPanel(controller: controller, input: input, trashKey: GlobalKey()),
      ]),
    ));
    await tester.pumpAndSettle();

    final inMenu = find.descendant(
        of: find.byType(BaseMenu), matching: find.byType(ColorChoice));
    final inPanel = find.descendant(
        of: find.byType(PartsPanel), matching: find.byType(ColorChoice));
    expect(inMenu, findsNWidgets(BrickPalette.all.length));
    expect(inPanel, findsWidgets);
    for (final finder in [inMenu, inPanel]) {
      for (final element in finder.evaluate()) {
        final size = tester.getSize(find.byWidget(element.widget));
        expect(size, const Size(ColorChoice.size, ColorChoice.size));
      }
    }

    // Ocho por fila en el menu.
    final tops = {
      for (final element in inMenu.evaluate())
        tester.getTopLeft(find.byWidget(element.widget)).dy.round()
    };
    expect(tops.length, (BrickPalette.all.length / ColorChoice.perRow).ceil());
  });
}
