import 'package:brick_assembler/rendering/render_governor.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  RenderGovernor make({bool touch = true, RenderQuality? chosen}) =>
      RenderGovernor(touchFirst: touch, chosen: chosen);

  /// Dibuja `frames` cuadros a `fps` y devuelve el tiempo final.
  double run(RenderGovernor g, double from, int frames, double fps) {
    var t = from;
    for (var i = 0; i < frames; i++) {
      t += 1 / fps;
      g.rendered(t);
    }
    return t;
  }

  test('dibuja si algo cambio y luego espera', () {
    final g = make();
    expect(g.shouldRender(0), isTrue);
    g.consumeSceneDirty();
    g.rendered(0);
    expect(g.shouldRender(0.5), isFalse);
    g.markView();
    expect(g.shouldRender(0.5), isTrue);
  });

  test('un cuadro de respaldo cada pocos segundos', () {
    final g = make();
    g.consumeSceneDirty();
    g.rendered(0);
    expect(g.shouldRender(2.9), isFalse);
    expect(g.shouldRender(3.1), isTrue);
  });

  test('las sombras solo se marcan con cambios de escena', () {
    final g = make();
    g.consumeSceneDirty();
    g.rendered(0);
    g.markView();
    expect(g.consumeSceneDirty(), isFalse);
    g.markScene();
    expect(g.consumeSceneDirty(), isTrue);
    expect(g.consumeSceneDirty(), isFalse);
  });

  group('configuracion de cada nivel', () {
    test('Alta: densidad del equipo hasta 2, antialias, sombras y Phong', () {
      final g = make(touch: true, chosen: RenderQuality.high);
      expect(g.quality, RenderQuality.high);
      expect(g.dprFor(3), 2.0);
      expect(g.dprFor(1.5), 1.5);
      expect(g.antialias, isTrue);
      expect(g.lightGeometry, isFalse);
      expect(g.shadowMapSize, greaterThan(0));
      expect(g.simpleMaterials, isFalse);
      expect(g.fillLight, isTrue);
    });

    test('Media: densidad 1.5, geometria normal, sin sombras, sin antialias',
        () {
      final g = make(touch: true, chosen: RenderQuality.medium);
      expect(g.dprFor(3), 1.5);
      expect(g.dprFor(1), 1.0);
      expect(g.antialias, isFalse);
      expect(g.lightGeometry, isFalse);
      expect(g.shadowMapSize, 0);
      expect(g.fillLight, isTrue);
    });

    test('Baja: densidad 1, piezas livianas, sin sombras ni relleno', () {
      final g = make(touch: true, chosen: RenderQuality.low);
      expect(g.dprFor(3), 1.0);
      expect(g.antialias, isFalse);
      expect(g.lightGeometry, isTrue);
      expect(g.shadowMapSize, 0);
      expect(g.simpleMaterials, isTrue);
      expect(g.fillLight, isFalse);
    });

    test('los tres niveles dan densidades distintas en un equipo de 3', () {
      final dprs = [
        for (final q in RenderQuality.values)
          make(chosen: q).dprFor(3),
      ];
      expect(dprs.toSet().length, 3);
    });

    test('Auto: celular arranca en Media y escritorio en Alta', () {
      expect(make(touch: true).quality, RenderQuality.medium);
      expect(make(touch: false).quality, RenderQuality.high);
      expect(make(touch: false).antialias, isTrue);
      expect(make(touch: true).antialias, isFalse);
      expect(make(touch: true).lightGeometry, isTrue);
      expect(make(touch: false).lightGeometry, isFalse);
    });
  });

  group('nitidez en reposo', () {
    test('la escala en reposo es 1 en todos los niveles', () {
      for (final q in RenderQuality.values) {
        final g = make(chosen: q);
        g.markGesture(0);
        g.updateScale(10);
        expect(g.renderScale, 1.0, reason: q.name);
        expect(g.dprFor(3), g.dprFor(3));
      }
    });

    test('solo Baja baja la escala durante el gesto', () {
      for (final q in RenderQuality.values) {
        final g = make(chosen: q);
        g.markGesture(10);
        g.updateScale(10.1);
        expect(g.renderScale, q == RenderQuality.low ? 0.6 : 1.0,
            reason: q.name);
      }
    });

    test('Baja vuelve a escala 1 al soltar y no baja en reposo', () {
      final g = make(chosen: RenderQuality.low);
      g.markGesture(5);
      expect(g.updateScale(5.1), isTrue);
      expect(g.renderScale, 0.6);
      g.consumeSceneDirty();
      g.rendered(5.1);
      expect(g.shouldRender(5.2), isFalse);
      expect(g.shouldRender(5.5), isTrue);
      expect(g.updateScale(5.5), isTrue);
      expect(g.renderScale, 1.0);
    });

    test('en escritorio el gesto no cambia la escala', () {
      final g = make(touch: false, chosen: RenderQuality.low);
      g.markGesture(5);
      expect(g.updateScale(5.1), isFalse);
      expect(g.renderScale, 1.0);
    });

    test('en Baja con cuadros lentos el gesto baja mas, el reposo no', () {
      final g = make(chosen: RenderQuality.low);
      expect(g.baseScale, 1.0);
      final auto = make();
      var t = 0.0;
      for (var i = 0; i < 200; i++) {
        t += 0.066;
        auto.rendered(t);
      }
      expect(auto.quality, RenderQuality.low);
      t = run(auto, t, 200, 15);
      expect(auto.baseScale, lessThan(1.0));
      auto.updateScale(t + 100);
      expect(auto.renderScale, 1.0);
      auto.markGesture(t + 100);
      auto.updateScale(t + 100.1);
      expect(auto.renderScale, lessThan(0.6));
    });
  });

  group('eleccion manual y Auto', () {
    test('una eleccion manual no se adapta aunque los cuadros sean lentos',
        () {
      for (final q in RenderQuality.values) {
        final g = make(chosen: q);
        run(g, 0, 400, 10);
        expect(g.quality, q, reason: q.name);
      }
    });

    test('una eleccion manual no sube aunque sobren cuadros', () {
      final g = make(chosen: RenderQuality.low);
      run(g, 0, 1500, 60);
      expect(g.quality, RenderQuality.low);
      final m = make(chosen: RenderQuality.medium);
      run(m, 0, 1500, 60);
      expect(m.quality, RenderQuality.medium);
    });

    test('choose con un nivel apaga el gobernador y con null lo enciende', () {
      final g = make(touch: false);
      g.choose(RenderQuality.high);
      run(g, 0, 400, 10);
      expect(g.quality, RenderQuality.high);
      g.choose(null);
      expect(g.quality, RenderQuality.high);
      run(g, 100, 100, 10);
      expect(g.quality, RenderQuality.low);
    });

    test('Auto baja tras dos ventanas lentas', () {
      final g = make(touch: false);
      RenderQuality? seen;
      g.onQuality = (q) => seen = q;
      var t = run(g, 0, 20, 15);
      expect(g.quality, RenderQuality.high);
      run(g, t, 25, 15);
      expect(g.quality, RenderQuality.low);
      expect(seen, RenderQuality.low);
      expect(g.fps, closeTo(15, 1));
    });

    test('un tiron aislado no baja la calidad', () {
      final g = make(touch: false);
      var t = 0.0;
      for (var i = 0; i < 20; i++) {
        t += i == 5 ? 0.2 : 0.016;
        g.rendered(t);
      }
      run(g, t, 60, 62);
      expect(g.quality, RenderQuality.high);
    });

    test('las pausas sin cambios no cuentan como lentitud', () {
      final g = make(touch: false);
      run(g, 0, 100, 1);
      expect(g.quality, RenderQuality.high);
    });

    test('Auto en celular sube de Media a Alta tras varios segundos', () {
      final g = make();
      RenderQuality? seen;
      g.onQuality = (q) => seen = q;
      var t = run(g, 0, 300, 60);
      expect(g.quality, RenderQuality.medium);
      t = run(g, t, 100, 60);
      expect(g.quality, RenderQuality.high);
      expect(seen, RenderQuality.high);
    });

    test('Auto: un cuadro lento reinicia la cuenta para subir', () {
      final g = make();
      var t = 0.0;
      for (var round = 0; round < 4; round++) {
        t = run(g, t, 200, 60);
        t = run(g, t, 20, 20);
      }
      expect(g.quality, isNot(RenderQuality.high));
    });

    test('Auto: tras bajar por lentitud no vuelve a subir', () {
      final g = make();
      var t = run(g, 0, 60, 15);
      expect(g.quality, RenderQuality.low);
      run(g, t, 3000, 60);
      expect(g.quality, RenderQuality.low);
    });

    test('Auto en celular se vuelve a arrancar en Media', () {
      final g = make(chosen: RenderQuality.high);
      g.choose(null);
      expect(g.quality, RenderQuality.medium);
    });

    test('cada cambio avisa una vez', () {
      final g = make(touch: false);
      final seen = <RenderQuality>[];
      g.onQuality = seen.add;
      g.choose(RenderQuality.low);
      g.choose(RenderQuality.low);
      g.choose(RenderQuality.medium);
      expect(seen, [RenderQuality.low, RenderQuality.medium]);
    });

    test('con ?q= en la direccion el menu no cambia nada', () {
      final g = RenderGovernor(touchFirst: true, forced: RenderQuality.low);
      g.choose(RenderQuality.high);
      expect(g.quality, RenderQuality.low);
      g.choose(null);
      expect(g.quality, RenderQuality.low);
      expect(g.needsReload(RenderQuality.high), isFalse);
    });
  });

  group('recarga al cambiar geometria o antialias', () {
    test('de Media a Alta pide recargar por el antialias', () {
      final g = make(chosen: RenderQuality.medium);
      expect(g.needsReload(RenderQuality.high), isTrue);
    });

    test('de Alta a Media pide recargar', () {
      expect(make(chosen: RenderQuality.high).needsReload(RenderQuality.medium),
          isTrue);
    });

    test('de Media a Baja pide recargar por las piezas livianas', () {
      expect(make(chosen: RenderQuality.medium).needsReload(RenderQuality.low),
          isTrue);
    });

    test('repetir el nivel de arranque no recarga', () {
      for (final q in RenderQuality.values) {
        expect(make(chosen: q).needsReload(q), isFalse, reason: q.name);
      }
    });

    test('Auto en celular desde Baja no recarga: ya tiene piezas livianas', () {
      expect(make(chosen: RenderQuality.low).needsReload(null), isFalse);
    });
  });
}
