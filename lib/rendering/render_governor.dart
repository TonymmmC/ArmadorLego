import 'dart:math' as math;

/// Calidad de dibujo. Baja sola si los cuadros tardan demasiado.
enum RenderQuality {
  /// Sombras y la densidad que el equipo soporte.
  high,

  /// Sin sombras, materiales simples y densidad 1: para celulares lentos.
  low,
}

/// Decide cuando dibujar y con que calidad. Lógica pura, sin motor 3D.
///
/// - Dibujo bajo demanda: solo se dibuja si la vista o la escena cambiaron,
///   y un cuadro de respaldo cada [heartbeat] segundos.
/// - Las sombras se recalculan solo cuando cambia la escena, no la cámara.
/// - Mide el tiempo entre cuadros seguidos y baja la calidad si el promedio
///   se mantiene bajo [minFps].
final class RenderGovernor {
  RenderGovernor({
    required this.touchFirst,
    this.minFps = 28,
    this.heartbeat = 3,
    RenderQuality? forced,
  })  : _quality = forced ?? RenderQuality.high,
        _locked = forced != null;

  /// Celulares y tablets: menos densidad de píxeles y sin antialias.
  final bool touchFirst;
  final double minFps;
  final double heartbeat;

  RenderQuality _quality;
  final bool _locked;
  RenderQuality get quality => _quality;

  bool _viewDirty = true;
  bool _sceneDirty = true;
  double _lastRender = -1e9;
  double _lastFrameTime = -1e9;

  // Ventana de medida: tiempos entre cuadros seguidos.
  double _windowSum = 0;
  int _windowCount = 0;
  int _slowWindows = 0;
  double _fps = 0;
  int _frames = 0;

  /// Cuadros por segundo de la última ventana con dibujo continuo. 0 si nada
  /// se dibujó de corrido.
  double get fps => _fps;

  /// Cuadros dibujados desde el inicio.
  int get frames => _frames;

  /// Llamado con cada cambio de calidad.
  void Function(RenderQuality quality)? onQuality;

  /// Tope de densidad de píxeles según calidad y dispositivo.
  double dprFor(double deviceDpr) {
    final cap = switch (_quality) {
      RenderQuality.low => 1.0,
      RenderQuality.high => touchFirst ? 1.5 : 2.0,
    };
    return math.max(1.0, math.min(deviceDpr, cap));
  }

  /// Tamaño del mapa de sombras. 0 = sin sombras.
  int get shadowMapSize => switch (_quality) {
        RenderQuality.low => 0,
        RenderQuality.high => touchFirst ? 1024 : 2048,
      };

  bool get simpleMaterials => _quality == RenderQuality.low;

  /// La cámara u otra cosa visible cambió: hay que dibujar.
  void markView() => _viewDirty = true;

  /// Una pieza se movió o cambió: hay que dibujar y recalcular sombras.
  void markScene() {
    _sceneDirty = true;
    _viewDirty = true;
  }

  bool get sceneDirty => _sceneDirty;

  /// True si toca dibujar ahora. `now` en segundos.
  bool shouldRender(double now) =>
      _viewDirty || _sceneDirty || now - _lastRender >= heartbeat;

  /// Entrega y limpia la marca de escena (para `shadowMap.needsUpdate`).
  bool consumeSceneDirty() {
    final value = _sceneDirty;
    _sceneDirty = false;
    return value;
  }

  /// Registra un cuadro dibujado en `now` (segundos).
  void rendered(double now) {
    _frames++;
    _viewDirty = false;
    final gap = now - _lastFrameTime;
    _lastRender = now;
    _lastFrameTime = now;
    // Solo cuentan los cuadros seguidos: una pausa sin cambios no es lentitud.
    if (gap > 0.25) return;
    _windowSum += gap;
    _windowCount++;
    if (_windowCount >= 20) _closeWindow();
  }

  void _closeWindow() {
    final mean = _windowSum / _windowCount;
    _fps = mean > 0 ? 1 / mean : 0;
    _windowSum = 0;
    _windowCount = 0;
    if (_locked || _quality == RenderQuality.low) return;
    _slowWindows = _fps < minFps ? _slowWindows + 1 : 0;
    // Dos ventanas seguidas lentas: evita bajar por un tirón aislado.
    if (_slowWindows >= 2) {
      _slowWindows = 0;
      _quality = RenderQuality.low;
      markScene();
      onQuality?.call(_quality);
    }
  }
}
