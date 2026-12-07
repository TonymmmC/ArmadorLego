import 'dart:math' as math;

/// Calidad de dibujo. Baja sola si los cuadros tardan demasiado. En celulares
/// empieza en baja y sube una vez si sobran cuadros.
enum RenderQuality {
  /// Densidad del equipo (tope 2), antialias, sombras y materiales completos.
  high,

  /// Densidad 1.5, geometria normal, sin sombras, nitida en reposo.
  medium,

  /// Densidad 1, sin sombras, piezas livianas y menor escala durante el
  /// gesto: para celulares lentos.
  low,
}

/// Decide cuando dibujar y con que calidad. Lógica pura, sin motor 3D.
///
/// - Dibujo bajo demanda: solo se dibuja si la vista o la escena cambiaron,
///   y un cuadro de respaldo cada [heartbeat] segundos.
/// - Las sombras se recalculan solo cuando cambia la escena, no la cámara.
/// - Mide el tiempo entre cuadros seguidos y baja la calidad si el promedio
///   se mantiene bajo [minFps].
/// - En calidad baja, en pantallas táctiles, dibuja a menor escala mientras
///   hay un gesto ([gestureScale]) y a escala completa al soltar. En reposo la
///   escala es siempre 1. Si aun asi los cuadros son lentos, el gesto baja
///   mas, de a pasos.
/// - Solo Auto se adapta: arranca en media (alta en escritorio), baja si los
///   cuadros son lentos y sube de a un nivel tras [upSeconds] segundos
///   sobre [upFps]. Si baja, no vuelve a subir: evita el vaivén.
/// - Una eleccion manual fija el nivel y apaga la medicion.
final class RenderGovernor {
  RenderGovernor({
    required this.touchFirst,
    this.minFps = 28,
    this.heartbeat = 3,
    this.upFps = 52,
    this.upSeconds = 6,
    RenderQuality? forced,
    RenderQuality? chosen,
  })  : _urlLocked = forced != null,
        _quality = forced ?? chosen ?? autoStart(touchFirst),
        _locked = (forced ?? chosen) != null,
        lightGeometry = geometryLight(forced ?? chosen, touchFirst),
        antialias = antialiasFor(forced ?? chosen, touchFirst);

  /// Nivel con el que arranca Auto.
  static RenderQuality autoStart(bool touchFirst) =>
      touchFirst ? RenderQuality.medium : RenderQuality.high;

  /// Si el nivel usa mallas livianas. `null` es Auto: en táctil arranca
  /// liviano porque puede bajar y las mallas no se cambian en caliente.
  static bool geometryLight(RenderQuality? choice, bool touchFirst) =>
      choice == RenderQuality.low || (choice == null && touchFirst);

  /// Si el nivel pide antialias: Alta, y Auto en escritorio. El contexto se
  /// crea una vez y no se puede cambiar despues.
  static bool antialiasFor(RenderQuality? choice, bool touchFirst) =>
      choice == RenderQuality.high || (choice == null && !touchFirst);

  /// Celulares y tablets: dedo como entrada principal.
  final bool touchFirst;

  /// Mallas de baja resolución. Se decide al arrancar: cambiar de malla con
  /// la escena armada obligaría a recargar todas las piezas.
  final bool lightGeometry;

  /// Antialias del contexto. Se decide al crearlo.
  final bool antialias;

  /// Hay que recargar la página para aplicar `choice` (`null` es Auto): la
  /// geometría o el antialias del arranque no coinciden con el nuevo nivel.
  bool needsReload(RenderQuality? choice) =>
      _urlLocked
          ? false
          : geometryLight(choice, touchFirst) != lightGeometry ||
              antialiasFor(choice, touchFirst) != antialias;
  final double minFps;
  final double heartbeat;

  /// Cuadros por segundo desde los que se considera que sobra rendimiento.
  final double upFps;

  /// Segundos de dibujo continuo sobre [upFps] antes de subir la calidad.
  final double upSeconds;

  /// Escala de dibujo mientras hay un gesto en calidad baja, en táctil.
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
    if (!touchFirst || _quality != RenderQuality.low) return 1;
    if (now - _lastGesture >= gestureHold) return 1;
    return gestureScale * _baseScale;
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
      RenderQuality.medium => 1.5,
      RenderQuality.high => 2.0,
    };
    return math.max(_renderScale, math.min(deviceDpr, cap) * _renderScale);
  }

  /// Tamaño del mapa de sombras. 0 = sin sombras.
  int get shadowMapSize => switch (_quality) {
        RenderQuality.low => 0,
        RenderQuality.medium => 0,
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
      _setIfChanged(autoStart(touchFirst));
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
    if (_fps < minFps) {
      _spareSeconds = 0;
      _slowWindows++;
      // Dos ventanas seguidas lentas: evita bajar por un tirón aislado.
      if (_slowWindows >= 2) {
        _slowWindows = 0;
        _demoted = true;
        _setQuality(RenderQuality.low);
      }
      return;
    }
    _slowWindows = 0;
    if (_quality == RenderQuality.medium) _climb(seconds);
  }

  /// En calidad baja: baja la escala del gesto si los cuadros siguen lentos y
  /// la sube de a pasos cuando sobran, antes de pensar en subir la calidad.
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
      _setQuality(_quality == RenderQuality.low
          ? RenderQuality.medium
          : RenderQuality.high);
    }
  }

  void _setQuality(RenderQuality value) {
    _quality = value;
    markScene();
    onQuality?.call(value);
  }
}
