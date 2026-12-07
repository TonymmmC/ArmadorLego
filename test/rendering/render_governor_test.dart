import 'package:brick_assembler/rendering/render_governor.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  RenderGovernor make({bool touch = true}) => RenderGovernor(touchFirst: touch);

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

  test('la densidad se limita en celular y en escritorio', () {
    final high =
        RenderGovernor(touchFirst: true, forced: RenderQuality.high);
    expect(high.dprFor(3), 1.5);
    expect(high.dprFor(1), 1.0);
    expect(make(touch: false).dprFor(3), 2.0);
    expect(make(touch: false).dprFor(1.25), 1.25);
  });

  test('baja la calidad tras dos ventanas lentas seguidas', () {
    final g = make(touch: false);
    RenderQuality? seen;
    g.onQuality = (q) => seen = q;
    var t = 0.0;
    // 15 fps sostenidos: 66 ms entre cuadros.
    for (var i = 0; i < 20; i++) {
      t += 0.066;
      g.rendered(t);
    }
    expect(g.quality, RenderQuality.high);
    for (var i = 0; i < 25; i++) {
      t += 0.066;
      g.rendered(t);
    }
    expect(g.quality, RenderQuality.low);
    expect(seen, RenderQuality.low);
    expect(g.dprFor(3), 1.0);
    expect(g.shadowMapSize, 0);
    expect(g.simpleMaterials, isTrue);
    expect(g.fps, closeTo(15, 1));
  });

  test('un tiron aislado no baja la calidad', () {
    final g = make(touch: false);
    var t = 0.0;
    for (var i = 0; i < 20; i++) {
      t += i == 5 ? 0.2 : 0.016;
      g.rendered(t);
    }
    for (var i = 0; i < 60; i++) {
      t += 0.016;
      g.rendered(t);
    }
    expect(g.quality, RenderQuality.high);
  });

  test('las pausas sin cambios no cuentan como lentitud', () {
    final g = make(touch: false);
    var t = 0.0;
    for (var i = 0; i < 100; i++) {
      t += 1.0;
      g.rendered(t);
    }
    expect(g.quality, RenderQuality.high);
  });

  test('una calidad forzada no cambia', () {
    final g = RenderGovernor(touchFirst: true, forced: RenderQuality.low);
    var t = 0.0;
    for (var i = 0; i < 80; i++) {
      t += 0.1;
      g.rendered(t);
    }
    expect(g.quality, RenderQuality.low);
  });

  test('en celular arranca en calidad baja y en escritorio en alta', () {
    expect(make(touch: true).quality, RenderQuality.low);
    expect(make(touch: false).quality, RenderQuality.high);
    expect(make(touch: true).shadowMapSize, 0);
    expect(make(touch: true).dprFor(3), 1.0);
  });

  test('sube a alta solo tras varios segundos con cuadros de sobra', () {
    final g = make();
    RenderQuality? seen;
    g.onQuality = (q) => seen = q;
    var t = 0.0;
    // 60 fps: cinco segundos no alcanzan.
    for (var i = 0; i < 300; i++) {
      t += 1 / 60;
      g.rendered(t);
    }
    expect(g.quality, RenderQuality.low);
    for (var i = 0; i < 100; i++) {
      t += 1 / 60;
      g.rendered(t);
    }
    expect(g.quality, RenderQuality.high);
    expect(seen, RenderQuality.high);
    expect(g.shadowMapSize, 1024);
  });

  test('un cuadro lento reinicia la cuenta para subir', () {
    final g = make();
    var t = 0.0;
    for (var round = 0; round < 4; round++) {
      for (var i = 0; i < 200; i++) {
        t += 1 / 60;
        g.rendered(t);
      }
      // Una ventana a 30 fps rompe la racha.
      for (var i = 0; i < 20; i++) {
        t += 1 / 30;
        g.rendered(t);
      }
    }
    expect(g.quality, RenderQuality.low);
  });

  test('tras bajar por lentitud no vuelve a subir', () {
    final g = make();
    var t = 0.0;
    for (var i = 0; i < 500; i++) {
      t += 1 / 60;
      g.rendered(t);
    }
    expect(g.quality, RenderQuality.high);
    for (var i = 0; i < 45; i++) {
      t += 0.066;
      g.rendered(t);
    }
    expect(g.quality, RenderQuality.low);
    for (var i = 0; i < 1200; i++) {
      t += 1 / 60;
      g.rendered(t);
    }
    expect(g.quality, RenderQuality.low);
  });

  test('con un gesto baja la escala y la restaura al soltar', () {
    final g = make();
    expect(g.renderScale, 1);
    g.markGesture(10);
    expect(g.updateScale(10.01), isTrue);
    expect(g.renderScale, RenderGovernor.gestureScale);
    expect(g.dprFor(3), closeTo(0.6, 1e-9));
    // Dentro del margen sigue baja: no hay cambio.
    expect(g.updateScale(10.2), isFalse);
    // Pasado el margen pide volver a dibujar sin otro cambio de escena.
    g.consumeSceneDirty();
    g.rendered(10.3);
    expect(g.shouldRender(10.4), isTrue);
    expect(g.updateScale(10.4), isTrue);
    expect(g.renderScale, 1);
    expect(g.dprFor(3), 1.0);
  });

  test('en escritorio el gesto no cambia la escala', () {
    final g = make(touch: false);
    g.markGesture(5);
    expect(g.updateScale(5.1), isFalse);
    expect(g.renderScale, 1);
  });

  test('si en calidad baja siguen lentos, baja la escala base de a pasos', () {
    final g = make();
    var t = 0.0;
    for (var i = 0; i < 45; i++) {
      t += 0.066;
      g.rendered(t);
    }
    expect(g.baseScale, closeTo(0.85, 1e-9));
    for (var i = 0; i < 200; i++) {
      t += 0.066;
      g.rendered(t);
    }
    expect(g.baseScale, closeTo(0.5, 1e-9));
    g.updateScale(t + 5);
    expect(g.renderScale, closeTo(0.5, 1e-9));
    expect(g.quality, RenderQuality.low);
  });

  test('la escala base se recupera antes de subir la calidad', () {
    final g = make();
    var t = 0.0;
    for (var i = 0; i < 45; i++) {
      t += 0.066;
      g.rendered(t);
    }
    expect(g.baseScale, lessThan(1));
    for (var i = 0; i < 400; i++) {
      t += 1 / 60;
      g.rendered(t);
    }
    expect(g.baseScale, 1);
    expect(g.quality, RenderQuality.low);
    for (var i = 0; i < 400; i++) {
      t += 1 / 60;
      g.rendered(t);
    }
    expect(g.quality, RenderQuality.high);
  });

  test('una calidad forzada no ajusta la escala base', () {
    final g = RenderGovernor(touchFirst: true, forced: RenderQuality.low);
    var t = 0.0;
    for (var i = 0; i < 100; i++) {
      t += 0.1;
      g.rendered(t);
    }
    expect(g.baseScale, 1);
  });

  group('eleccion del menu', () {
    test('Baja y Alta fijan la calidad aunque los cuadros digan otra cosa', () {
      final g = make(touch: false);
      g.choose(RenderQuality.low);
      expect(g.quality, RenderQuality.low);
      var t = 0.0;
      for (var i = 0; i < 1000; i++) {
        t += 1 / 60;
        g.rendered(t);
      }
      expect(g.quality, RenderQuality.low);
      g.choose(RenderQuality.high);
      for (var i = 0; i < 100; i++) {
        t += 0.1;
        g.rendered(t);
      }
      expect(g.quality, RenderQuality.high);
    });

    test('Media tiene sombras, materiales simples y menos densidad que Alta', () {
      final g = make(touch: false);
      g.choose(RenderQuality.medium);
      expect(g.shadowMapSize, greaterThan(0));
      expect(g.simpleMaterials, isTrue);
      expect(g.dprFor(3), lessThan(2.0));
      expect(g.dprFor(3), greaterThan(1.0));
    });

    test('Auto en celular vuelve a arrancar en baja y sube con los cuadros', () {
      final g = make();
      g.choose(RenderQuality.high);
      g.choose(null);
      expect(g.quality, RenderQuality.low);
      var t = 0.0;
      for (var i = 0; i < 500; i++) {
        t += 1 / 60;
        g.rendered(t);
      }
      expect(g.quality, RenderQuality.high);
    });

    test('Auto en escritorio vuelve a alta', () {
      final g = make(touch: false);
      g.choose(RenderQuality.low);
      g.choose(null);
      expect(g.quality, RenderQuality.high);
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
    });

    test('la luz de relleno se apaga solo en baja', () {
      final g = make(touch: false);
      expect(g.fillLight, isTrue);
      g.choose(RenderQuality.medium);
      expect(g.fillLight, isTrue);
      g.choose(RenderQuality.low);
      expect(g.fillLight, isFalse);
    });
  });
}

