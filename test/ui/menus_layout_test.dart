import 'package:brick_assembler/application/assembly_controller.dart';
import 'package:brick_assembler/application/example_models.dart';
import 'package:brick_assembler/domain/grid.dart';
import 'package:brick_assembler/ui/parts_list_panel.dart';
import 'package:brick_assembler/ui/toolbar.dart';
import 'package:brick_assembler/ui/touch_controls.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

/// Archivo, Ejemplos y Piezas accesibles en barra compacta y de escritorio.
void main() {
  late AssemblyController controller;
  late ValueNotifier<bool> sound;
  var newCalls = 0;
  var imports = 0;
  var exports = 0;
  var adds = 0;
  ExampleModel? example;

  setUp(() {
    controller = AssemblyController();
    sound = ValueNotifier(true);
    newCalls = imports = exports = adds = 0;
    example = null;
  });

  tearDown(() {
    controller.dispose();
    sound.dispose();
  });

  void place() {
    controller.beginSpawn(silent: true);
    controller.dragTo([const GridPos(1, 0, 1)]);
    controller.endDrag();
  }

  Future<void> pumpCompact(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var partsOpen = false;
    await tester.pumpWidget(ShadApp(
      home: StatefulBuilder(
        builder: (context, setState) => Stack(children: [
          Positioned(
            right: 12,
            top: 12,
            child: CompactBar(
              controller: controller,
              soundEnabled: sound,
              partsOpen: partsOpen,
              onClaim: () {},
              onToggleHelp: () {},
              onToggleParts: () => setState(() => partsOpen = !partsOpen),
              onNew: () {
                newCalls++;
                controller.clearAll();
              },
              onImport: () => imports++,
              onExport: () => exports++,
              onAddBuild: () => adds++,
              onExample: (model) => example = model,
            ),
          ),
          if (partsOpen)
            Positioned(
              right: 12,
              top: 72,
              child: PartsListPanel(
                controller: controller,
                onClaim: () {},
                initiallyOpen: true,
              ),
            ),
        ]),
      ),
    ));
    await tester.pumpAndSettle();
  }

  for (final size in const [Size(390, 844), Size(820, 1180)]) {
    group('barra compacta a ${size.width.toInt()} px', () {
      testWidgets('cabe en el ancho y sin desborde', (tester) async {
        await pumpCompact(tester, size);
        final bar = tester.getRect(find.byType(CompactBar));
        expect(bar.left, greaterThanOrEqualTo(0));
        expect(bar.right, lessThanOrEqualTo(size.width));
        expect(tester.takeException(), isNull);
      });

      testWidgets('Archivo ofrece Nueva, Importar y Exportar', (tester) async {
        place();
        await pumpCompact(tester, size);
        await tester.tap(find.byIcon(LucideIcons.folderOpen));
        await tester.pumpAndSettle();
        expect(find.text('Nueva'), findsOneWidget);
        expect(find.text('Importar'), findsOneWidget);
        expect(find.text('Exportar'), findsOneWidget);
        for (final label in ['Nueva', 'Importar', 'Exportar']) {
          final rect = tester.getRect(find.text(label));
          expect(rect.left, greaterThanOrEqualTo(0));
          expect(rect.right, lessThanOrEqualTo(size.width));
          expect(rect.top, greaterThanOrEqualTo(0));
          expect(rect.bottom, lessThanOrEqualTo(size.height));
        }
        await tester.tap(find.text('Exportar'));
        await tester.pumpAndSettle();
        expect(exports, 1);
        expect(tester.takeException(), isNull);
      });

      testWidgets('Archivo ofrece Agregar construccion dentro de pantalla',
          (tester) async {
        await pumpCompact(tester, size);
        await tester.tap(find.byIcon(LucideIcons.folderOpen));
        await tester.pumpAndSettle();
        final rect = tester.getRect(find.text('Agregar construcción'));
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(size.width));
        await tester.tap(find.text('Agregar construcción'));
        await tester.pumpAndSettle();
        expect(adds, 1);
        expect(tester.takeException(), isNull);
      });

      testWidgets('Nueva vacia sin confirmar y se deshace', (tester) async {
        place();
        await pumpCompact(tester, size);
        await tester.tap(find.byIcon(LucideIcons.folderOpen));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Nueva'));
        await tester.pumpAndSettle();
        expect(newCalls, 1);
        expect(controller.assembly.brickCount, 0);
        expect(find.byType(ShadDialog), findsNothing);
        controller.undo();
        expect(controller.assembly.brickCount, 1);
      });

      testWidgets('Ejemplos lista los modelos', (tester) async {
        await pumpCompact(tester, size);
        await tester.tap(find.byIcon(LucideIcons.shapes));
        await tester.pumpAndSettle();
        for (final model in ExampleModel.all) {
          expect(find.text(model.name), findsOneWidget);
        }
        await tester.tap(find.text(ExampleModel.all.last.name));
        await tester.pumpAndSettle();
        expect(example, ExampleModel.all.last);
        expect(tester.takeException(), isNull);
      });

      testWidgets('Piezas abre la lista bajo la barra sin tapar la barra',
          (tester) async {
        place();
        await pumpCompact(tester, size);
        await tester.tap(find.byIcon(LucideIcons.list));
        await tester.pumpAndSettle();
        final panel = tester.getRect(find.byType(PartsListPanel));
        final bar = tester.getRect(find.byType(CompactBar));
        expect(panel.top, greaterThanOrEqualTo(bar.bottom));
        expect(panel.right, lessThanOrEqualTo(size.width));
        expect(find.text('Ladrillo 2x2'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('el total no se repite en la barra', (tester) async {
        place();
        await pumpCompact(tester, size);
        expect(find.byType(ShadBadge), findsNothing);
      });
    });
  }

  testWidgets('barra de escritorio: Archivo y Ejemplos sin Vaciar',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ShadApp(
      home: Align(
        alignment: Alignment.topRight,
        child: Toolbar(
          controller: controller,
          soundEnabled: sound,
          helpVisible: false,
          onToggleHelp: () {},
          onClaim: () {},
          onDone: () {},
          onNew: () {},
          onImport: () {},
          onExport: () {},
          onExample: (_) {},
          erasing: ValueNotifier(false),
          onToggleErase: () {},
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.byIcon(LucideIcons.folderOpen), findsOneWidget);
    expect(find.byIcon(LucideIcons.shapes), findsOneWidget);
    expect(find.byIcon(LucideIcons.trash2), findsNothing);
    expect(find.byType(ShadBadge), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
