import 'package:brick_assembler/application/app_settings.dart';
import 'package:brick_assembler/ui/ui_scale.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a escala completa un area de 48 no cambia', () {
    expect(UiScale.targetFor(1, 48), 48);
  });

  test('un area chica sube hasta 44 px reales al achicar', () {
    for (final size in UiSize.values) {
      final base = UiScale.targetFor(size.factor, 30);
      expect(base * size.factor, greaterThanOrEqualTo(minTouchTarget - 1e-9));
    }
  });

  test('un area grande se conserva y se achica con el factor', () {
    expect(UiScale.targetFor(0.72, 72), 72);
    expect(72 * 0.72, greaterThanOrEqualTo(minTouchTarget));
  });

  testWidgets('la capa achica lo que dibuja y traduce los toques',
      (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var taps = 0;
    await tester.pumpWidget(Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: const MediaQueryData(size: Size(400, 800)),
        child: UiScaleLayer(
          factor: 0.5,
          child: Stack(children: [
            Positioned(
              left: 100,
              top: 100,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => taps++,
                child: const SizedBox(width: 100, height: 100),
              ),
            ),
          ]),
        ),
      ),
    ));
    final rect = tester.getRect(find.byType(GestureDetector));
    expect(rect.width, 50);
    expect(rect.topLeft, const Offset(50, 50));
    await tester.tapAt(const Offset(75, 75));
    expect(taps, 1);
    await tester.tapAt(const Offset(150, 150));
    expect(taps, 1);
  });

  testWidgets('el ancho que ve la interfaz es el real dividido por el factor',
      (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Size? seen;
    double? factor;
    await tester.pumpWidget(Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: const MediaQueryData(size: Size(400, 800)),
        child: UiScaleLayer(
          factor: 0.8,
          child: Builder(builder: (context) {
            seen = MediaQuery.sizeOf(context);
            factor = UiScale.of(context);
            return const SizedBox.expand();
          }),
        ),
      ),
    ));
    expect(seen, const Size(500, 1000));
    expect(factor, 0.8);
  });
}
