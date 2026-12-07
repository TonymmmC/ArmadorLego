import 'package:brick_assembler/application/assembly_controller.dart';
import 'package:brick_assembler/ui/help_card.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

void main() {
  testWidgets('los chips del panel no usan tipografia monoespaciada',
      (tester) async {
    for (final touch in [true, false]) {
      await tester.pumpWidget(ShadApp(
        home: Center(
            child: HelpCard(touch: touch, onClaim: () {}, onClose: () {})),
      ));
      await tester.pumpAndSettle();
      final texts = tester.widgetList<Text>(find.descendant(
          of: find.byType(HelpCard), matching: find.byType(Text)));
      for (final text in texts) {
        expect(text.style?.fontFamily ?? '', isNot(contains('Mono')),
            reason: text.data);
      }
    }
  });

  testWidgets('el panel tactil no trae frases', (tester) async {
    await tester.pumpWidget(ShadApp(
      home: Center(
          child: HelpCard(touch: true, onClaim: () {}, onClose: () {})),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Tocar en el panel'), findsNothing);
  });

  group('pista de arrastre en tactil', () {
    Future<double> opacity(WidgetTester tester, AssemblyController c,
        {bool stamping = false}) async {
      await tester.pumpWidget(ShadApp(
        home: Center(
          child: DragHint(
            controller: c,
            stamping: ValueNotifier(stamping),
            adding: ValueNotifier(false),
            touch: true,
          ),
        ),
      ));
      await tester.pumpAndSettle();
      return tester
          .widget<AnimatedOpacity>(find.byType(AnimatedOpacity))
          .opacity;
    }

    testWidgets('colocando varias no muestra frases', (tester) async {
      final c = AssemblyController();
      expect(await opacity(tester, c, stamping: true), 0);
      expect(find.text('Tocar coloca'), findsNothing);
    });

    testWidgets('sin nada que decir queda oculta', (tester) async {
      expect(await opacity(tester, AssemblyController()), 0);
    });
  });
}
