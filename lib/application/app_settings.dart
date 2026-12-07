import 'package:flutter/foundation.dart';

/// Lugar donde persisten los ajustes. En la web es `localStorage`.
abstract interface class SettingsStore {
  String? read(String key);

  /// No lanza: si el medio falla, se pierde solo ese guardado.
  void write(String key, String value);
}

/// Almacenamiento en memoria, para pruebas y fuera del navegador.
final class MemorySettingsStore implements SettingsStore {
  final Map<String, String> values = {};

  @override
  String? read(String key) => values[key];

  @override
  void write(String key, String value) => values[key] = value;
}

/// Calidad de dibujo elegida. `auto` deja decidir a los cuadros medidos.
enum QualityChoice {
  auto('Auto'),
  high('Alta'),
  medium('Media'),
  low('Baja');

  const QualityChoice(this.label);
  final String label;
}

/// Velocidad del armado animado de los ejemplos.
enum BuildSpeed {
  slow('Lenta', 10),
  normal('Normal', 20),
  fast('Rápida', 60);

  const BuildSpeed(this.label, this.piecesPerSecond);
  final String label;
  final double piecesPerSecond;
}

/// Tamano de la interfaz. `large` es el tamano original.
enum UiSize {
  small('Pequeña', 0.72),
  medium('Mediana', 0.85),
  large('Grande', 1.0);

  const UiSize(this.label, this.factor);
  final String label;

  /// Factor de escala global de botones, iconos, barras, paneles y texto.
  final double factor;
}

/// Ajustes del usuario. Se leen al abrir y se guardan en cada cambio.
final class AppSettings extends ChangeNotifier {
  AppSettings(this._store, {required this.touchFirst}) {
    _quality = _readEnum(_qualityKey, QualityChoice.values) ?? QualityChoice.auto;
    _uiSize = _readEnum(_sizeKey, UiSize.values) ?? defaultSize(touchFirst);
    _speed = _readEnum(_speedKey, BuildSpeed.values) ?? BuildSpeed.normal;
    _animate = _store.read(_animateKey) != 'no';
  }

  static const String _qualityKey = 'armador-lego-3d:calidad';
  static const String _sizeKey = 'armador-lego-3d:tamano';
  static const String _speedKey = 'armador-lego-3d:velocidad';
  static const String _animateKey = 'armador-lego-3d:animado';

  /// Mediano en celulares y tablets, Grande en escritorio.
  static UiSize defaultSize(bool touchFirst) =>
      touchFirst ? UiSize.medium : UiSize.large;

  final SettingsStore _store;
  final bool touchFirst;

  late QualityChoice _quality;
  late UiSize _uiSize;
  late BuildSpeed _speed;
  late bool _animate;

  QualityChoice get quality => _quality;
  UiSize get uiSize => _uiSize;

  /// Los ejemplos se arman de a poco (true) o aparecen al instante (false).
  bool get animateBuilds => _animate;
  BuildSpeed get buildSpeed => _speed;

  void setAnimateBuilds(bool value) {
    if (value == _animate) return;
    _animate = value;
    _store.write(_animateKey, value ? 'si' : 'no');
    notifyListeners();
  }

  void setBuildSpeed(BuildSpeed value) {
    if (value == _speed) return;
    _speed = value;
    _store.write(_speedKey, value.name);
    notifyListeners();
  }

  void setQuality(QualityChoice value) {
    if (value == _quality) return;
    _quality = value;
    _store.write(_qualityKey, value.name);
    notifyListeners();
  }

  void setUiSize(UiSize value) {
    if (value == _uiSize) return;
    _uiSize = value;
    _store.write(_sizeKey, value.name);
    notifyListeners();
  }

  T? _readEnum<T extends Enum>(String key, List<T> values) {
    final saved = _store.read(key);
    for (final value in values) {
      if (value.name == saved) return value;
    }
    return null;
  }
}
