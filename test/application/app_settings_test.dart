import 'package:brick_assembler/application/app_settings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('por defecto: Auto y Mediana en celular', () {
    final s = AppSettings(MemorySettingsStore(), touchFirst: true);
    expect(s.quality, QualityChoice.auto);
    expect(s.uiSize, UiSize.medium);
  });

  test('por defecto: Auto y Grande en escritorio', () {
    final s = AppSettings(MemorySettingsStore(), touchFirst: false);
    expect(s.quality, QualityChoice.auto);
    expect(s.uiSize, UiSize.large);
  });

  test('la calidad elegida se recuerda en la siguiente apertura', () {
    final store = MemorySettingsStore();
    AppSettings(store, touchFirst: true).setQuality(QualityChoice.medium);
    expect(AppSettings(store, touchFirst: true).quality, QualityChoice.medium);
  });

  test('el tamano elegido se recuerda y gana al valor por defecto', () {
    final store = MemorySettingsStore();
    AppSettings(store, touchFirst: true).setUiSize(UiSize.small);
    expect(AppSettings(store, touchFirst: true).uiSize, UiSize.small);
    expect(AppSettings(store, touchFirst: false).uiSize, UiSize.small);
  });

  test('un valor guardado que ya no existe se ignora', () {
    final store = MemorySettingsStore()
      ..values['armador-lego-3d:calidad'] = 'ultra'
      ..values['armador-lego-3d:tamano'] = '???';
    final s = AppSettings(store, touchFirst: true);
    expect(s.quality, QualityChoice.auto);
    expect(s.uiSize, UiSize.medium);
  });

  test('cada cambio avisa y repetir la misma opcion no', () {
    final s = AppSettings(MemorySettingsStore(), touchFirst: false);
    var calls = 0;
    s.addListener(() => calls++);
    s.setQuality(QualityChoice.low);
    s.setQuality(QualityChoice.low);
    s.setUiSize(UiSize.medium);
    expect(calls, 2);
  });

  test('los factores de escala son 1.0, 0.85 y 0.72', () {
    expect(UiSize.large.factor, 1.0);
    expect(UiSize.medium.factor, 0.85);
    expect(UiSize.small.factor, 0.72);
  });

  test('las etiquetas son las del menu', () {
    expect([for (final q in QualityChoice.values) q.label],
        ['Auto', 'Alta', 'Media', 'Baja']);
    expect([for (final u in UiSize.values) u.label],
        ['Pequeña', 'Mediana', 'Grande']);
  });
}
