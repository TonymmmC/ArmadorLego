import 'dart:math' as math;

/// Calidad de dibujo. Baja sola si los cuadros tardan demasiado. En celulares
/// empieza en baja y sube una vez si sobran cuadros.
enum RenderQuality {
  /// Sombras y la densidad que el equipo soporte.
  high,

  /// Sombras y materiales simples, con menos densidad.
  medium,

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
/// - En pantallas táctiles dibuja a menor escala mientras hay un gesto
///   ([gestureScale]) y a escala completa al soltar. Si aun asi los cuadros
///   son lentos, baja la escala base de a pasos.
/// - En pantallas táctiles arranca en calidad baja y sube a alta solo tras
///   [upSeconds] segundos de dibujo continuo sobre [upFps]. Si luego baja,
///   no vuelve a subir: evita el vaivén.
final class RenderGovernor {
  RenderGovernor({
    required this.touchFirst,
    this.minFps = 28,
    this.heartbeat = 3,
    this.upFps = 52,
    this.upSeconds = 6,
    RenderQuality? forced,
  })  : _urlLocked = forced != null,
        _quality = forced ??
            (touchFirst ? RenderQuality.low : RenderQuality.high),
        _locked = forced != null,
        lightGeometry = touchFirst || forced == RenderQuality.low;

  /// Celulares y tablets: menos densidad de píxeles y sin antialias.
  final bool touchFirst;
  /// Mallas de baja resolución. Se decide al arrancar: cambiar de malla con
  /// la escena armada obligaría a recargar todas las piezas.
  final bool lightGeometry;
  final double minFps;
  final double heartbeat;

  /// Cuadros por segundo desde los que se considera que sobra rendimiento.
  final double upFps;

  /// Segundos de dibujo continuo sobre [upFps] antes de subir la calidad.
  final double upSeconds;

  /// Escala de dibujo mientras hay un gesto en pantallas táctiles.
  static const double gestureScale = 0.6;

  /// Segundos sin gesto antes de volver a la escala completa.
  static const double gestureHold = 0.3;
  static const double _scaleStep = 0.15;
  static const double _minScale = 0.5;

  double _baseScale = 1;
  double _renderScale = 1;
  double _lastGesture = -1e9;

  /// Escala de dibujo vigente (1 = densidad completa).
  double get renderScale => _renderScale;

  /// Escala base sin contar el gesto.
  double get baseScale => _baseScale;

  /// Hay un gesto en curso o recién terminado, en `now` segundos.
  void markGesture(double now) => _lastGesture = now;

  double _desiredScale(double now) {
    if (!touchFirst) return 1;
    final gesture = now - _lastGesture < gestureHold ? gestureScale : 1.0;
    return _baseScale * gesture;
  }

  /// Aplica la escala que corresponde a `now`. True si cambió.
  bool updateScale(double now) {
    final next = _desiredScale(now);
    if ((next - _renderScale).abs() < 1e-9) return false;
    _renderScale = next;
    return true;
  }

  RenderQuality _quality;
  bool _locked;

  /// La calidad viene fija desde la direccion (`?q=`): el menu no la cambia.
  final bool _urlLocked;
  RenderQuality get quality => _quality;

  bool _viewDirty = true;
  bool _sceneDirty = true;
  double _lastRender = -1e9;
  double _lastFrameTime = -1e9;

  // Ventana de medida: tiempos entre cuadros seguidos.
  double _windowSum = 0;
  int _windowCount = 0;
  int _slowWindows = 0;
  double _spareSeconds = 0;
  bool _demoted = false;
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
      RenderQuality.medium => touchFirst ? 1.25 : 1.5,
      RenderQuality.high => touchFirst ? 1.5 : 2.0,
    };
    return math.max(_renderScale, math.min(deviceDpr, cap) * _renderScale);
  }

  /// Tamaño del mapa de sombras. 0 = sin sombras.
  int get shadowMapSize => switch (_quality) {
        RenderQuality.low => 0,
        RenderQuality.medium => 1024,
        RenderQuality.high => touchFirst ? 1024 : 2048,
      };

  /// Lambert en vez de Phong: mas barato por pixel.
  bool get simpleMaterials => _quality != RenderQuality.high;

  /// La luz de relleno se apaga en calidad baja.
  bool get fillLight => _quality != RenderQuality.low;

  /// Aplica la eleccion del menu. `null` es Auto: arranca como un equipo
  /// nuevo y vuelve a medir. Con la calidad fija en la direccion no hace nada.
  void choose(RenderQuality? choice) {
    if (_urlLocked) return;
    _slowWindows = 0;
    _spareSeconds = 0;
    if (choice == null) {
      _locked = false;
      _demoted = false;
      _baseScale = 1;
      _setIfChanged(touchFirst ? RenderQuality.low : RenderQuality.high);
      return;
    }
    _locked = true;
    _baseScale = 1;
    _setIfChanged(choice);
  }

  void _setIfChanged(RenderQuality value) {
    if (value != _quality) _setQuality(value);
  }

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
      _viewDirty ||
      _sceneDirty ||
      now - _lastRender >= heartbeat ||
      (_desiredScale(now) - _renderScale).abs() > 1e-9;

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
    final seconds = _windowSum;
    _fps = mean > 0 ? 1 / mean : 0;
    _windowSum = 0;
    _windowCount = 0;
    if (_locked) return;
    if (_quality == RenderQuality.low) {
      _lowWindow(seconds);
      return;
    }
    _slowWindows = _fps < minFps ? _slowWindows + 1 : 0;
    // Dos ventanas seguidas lentas: evita bajar por un tirón aislado.
    if (_slowWindows >= 2) {
      _slowWindows = 0;
      _demoted = true;
      _setQuality(RenderQuality.low);
    }
  }

  /// En calidad baja: baja la escala base si los cuadros siguen lentos y la
  /// sube de a pasos cuando sobran, antes de pensar en subir la calidad.
  void _lowWindow(double seconds) {
    if (_fps < minFps) {
      _spareSeconds = 0;
      _slowWindows++;
      if (_slowWindows >= 2) {
        _slowWindows = 0;
        _baseScale = math.max(_minScale, _baseScale - _scaleStep);
      }
      return;
    }
    _slowWindows = 0;
    if (_baseScale < 1) {
      _spareSeconds = _fps >= upFps ? _spareSeconds + seconds : 0;
      if (_spareSeconds >= upSeconds) {
        _spareSeconds = 0;
        _baseScale = math.min(1, _baseScale + _scaleStep);
      }
      return;
    }
    _climb(seconds);
  }

  /// Acumula tiempo con cuadros de sobra; un cuadro lento reinicia la cuenta.
  void _climb(double seconds) {
    if (_demoted) return;
    _spareSeconds = _fps >= upFps ? _spareSeconds + seconds : 0;
    if (_spareSeconds >= upSeconds) {
      _spareSeconds = 0;
      _slowWindows = 0;
      _setQuality(RenderQuality.high);
    }
  }

  void _setQuality(RenderQuality value) {
    _quality = value;
    markScene();
    onQuality?.call(value);
  }
}
