import 'package:brick_assembler/rendering/canvas_fit.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('el tamano pedido al renderer sigue al de la escena', (tester) async {
    Size? applied;
    double appliedDpr = 0;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: const MediaQueryData(),
          child: CanvasFitObserver(
            currentSize: () => applied,
            currentDpr: () => appliedDpr,
            onFit: (size, dpr) {
              applied = size;
              appliedDpr = dpr;
            },
            child: const SizedBox.expand(),
          ),
        ),
      ),
    );

    Future<void> resize(Size logical, double dpr) async {
      tester.view.devicePixelRatio = dpr;
      tester.view.physicalSize = logical * dpr;
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: MediaQuery(
            data: MediaQueryData.fromView(tester.view),
            child: CanvasFitObserver(
              currentSize: () => applied,
              currentDpr: () => appliedDpr,
              onFit: (size, dpr) {
                applied = size;
                appliedDpr = dpr;
              },
              child: const SizedBox.expand(),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    addTearDown(tester.view.reset);
    const casos = <(Size, double)>[
      (Size(1280, 720), 1),
      (Size(390, 850), 3),
      (Size(820, 1180), 2),
      (Size(1180, 820), 2),
      (Size(1024, 768), 2),
      (Size(899, 700), 2),
      (Size(901, 700), 2),
      (Size(899, 700), 2),
      (Size(1280, 720), 1),
      (Size(900, 600), 1),
    ];
    for (final (size, dpr) in casos) {
      await resize(size, dpr);
      expect(applied, size, reason: '$size');
      expect(appliedDpr, dpr, reason: '$size');
    }
  });
}
