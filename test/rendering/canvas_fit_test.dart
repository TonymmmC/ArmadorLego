import 'dart:ui';

import 'package:brick_assembler/rendering/canvas_fit.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const desktop = Size(1280, 720);
  const phone = Size(390, 850);

  test('no redimensiona si tamano y densidad no cambian', () {
    expect(canvasNeedsResize(desktop, 1, desktop, 1), isFalse);
  });

  test('redimensiona al pasar de escritorio a celular', () {
    expect(canvasNeedsResize(desktop, 1, phone, 3), isTrue);
  });

  test('redimensiona si solo cambia la densidad', () {
    expect(canvasNeedsResize(phone, 1, phone, 3), isTrue);
  });

  test('redimensiona si solo cambia el tamano (rotacion)', () {
    expect(canvasNeedsResize(phone, 3, const Size(850, 390), 3), isTrue);
  });

  test('ignora tamanos vacios y densidad invalida', () {
    expect(canvasNeedsResize(phone, 3, Size.zero, 3), isFalse);
    expect(canvasNeedsResize(phone, 3, phone, 0), isFalse);
  });

  test('redimensiona la primera vez sin tamano previo', () {
    expect(canvasNeedsResize(null, 1, phone, 3), isTrue);
  });
}
