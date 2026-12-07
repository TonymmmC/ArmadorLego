import 'package:brick_assembler/domain/assembly.dart';
import 'package:brick_assembler/rendering/base_ground.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('en calidad Alta toda medida de base lleva studs en relieve', () {
    for (var w = BasePlates.minSide; w <= BasePlates.maxSide; w += BasePlates.step) {
      for (var d = BasePlates.minSide; d <= BasePlates.maxSide; d += BasePlates.step) {
        expect(BaseGround.styleFor(w, d, light: false), isNot(GroundStyle.painted),
            reason: '${w}x$d');
      }
    }
  });

  test('las placas reales solo son de 32 y 48 cuadradas', () {
    expect(BaseGround.styleFor(32, 32, light: false), GroundStyle.plates);
    expect(BaseGround.styleFor(48, 48, light: false), GroundStyle.plates);
    expect(BaseGround.styleFor(48, 40, light: false), GroundStyle.studs);
    expect(BaseGround.styleFor(64, 64, light: false), GroundStyle.studs);
  });

  test('solo la calidad Baja pinta los studs', () {
    expect(BaseGround.styleFor(48, 48, light: true), GroundStyle.painted);
    expect(BaseGround.styleFor(96, 96, light: true), GroundStyle.painted);
  });

  test('un stud por cada stud del piso, dentro de la base y sin repetir', () {
    for (final (w, d) in [(8, 8), (56, 40), (96, 96)]) {
      final c = BaseGround.studCenters(w, d);
      expect(c.length, w * d * 2);
      final seen = <(double, double)>{};
      for (var i = 0; i < c.length; i += 2) {
        expect(c[i].abs(), lessThan(w / 2));
        expect(c[i + 1].abs(), lessThan(d / 2));
        seen.add((c[i], c[i + 1]));
      }
      expect(seen.length, w * d);
    }
  });

  test('con el ojo bajo el piso la base no se dibuja', () {
    expect(BaseGround.visibleFrom(5), isTrue);
    expect(BaseGround.visibleFrom(0), isTrue);
    expect(BaseGround.visibleFrom(-0.01), isFalse);
    expect(BaseGround.visibleFrom(-40), isFalse);
  });
}
