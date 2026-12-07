import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vector_math/vector_math_64.dart' as vm;

import '../application/assembly_controller.dart';
import '../domain/brick_catalog.dart';
import '../domain/grid.dart';
import '../domain/placed_brick.dart';
import '../rendering/brick_scene.dart';
import 'camera_rig.dart';
import 'touch_gestures.dart';

enum _Mode {
  idle,
  pressingBrick,
  erasePress,
  draggingBrick,
  orbiting,
  panning,
  stampPress,
  panelPress,
  pinching,
  ignored,
}

/// Traduce mouse, tactil y teclado a camara y casos de uso.
///
/// Esquema tipo constructor (LEGO Digital Designer, Bricklink Studio):
/// arrastrar pieza la mueve, arrastrar vacio gira, boton derecho desplaza.
///
/// Colocacion continua: un clic en una pieza del panel la deja elegida. La
/// pieza guia sigue al cursor y cada clic en la escena coloca una copia.
/// Arrastrar sigue girando la camara. Esc, clic derecho o otro clic en la
/// misma pieza del panel terminan el modo.
///
/// Tactil (entrada paralela, mismos casos de uso): un dedo en vacio gira,
/// dos dedos acercan y desplazan, tocar una pieza la selecciona, arrastrarla
/// la mueve sosteniendola sobre el dedo. En el panel, un toque activa la
/// colocacion continua y cada toque en la escena coloca una copia.
final class ViewportInput {
  ViewportInput(this._controller, this.rig, {required this.isOverTrash}) {
    _controller.addListener(_syncSelection);
  }

  static const double _dragThreshold = 4;
  static const Duration _doubleClick = Duration(milliseconds: 350);

  final AssemblyController _controller;
  final CameraRig rig;
  final bool Function(Offset globalPosition) isOverTrash;

  ScenePicker? scene;
  Size viewport = Size.zero;

  _Mode _mode = _Mode.idle;
  int? _pointer;
  bool _spawnArmed = false;
  Offset _downAt = Offset.zero;
  Offset _lastAt = Offset.zero;
  BrickId? _pressedId;
  vm.Vector2 _grabDelta = vm.Vector2.zero();
  BrickId? _lastClickedId;
  DateTime _lastClickAt = DateTime(0);

  bool _uiClaimed = false;
  bool _dragPending = false;
  bool _hoverPending = false;
  bool _pinchPending = false;
  vm.Vector3? _pinchAnchor;

  // Estado tactil.
  final Map<int, Offset> _touches = {};
  List<int> _pinchIds = const [];
  PinchTracker? _pinch;
  PinchFilter _pinchFilter = PinchFilter();

  /// Pieza en el aire cuando entro el segundo dedo: sigue en la mano.
  bool _pinchCarried = false;
  double _twist = 0;
  bool _touch = false;
  double _lift = 0;
  BrickType? _pendingType;
  Axis _spawnAxis = Axis.vertical;

  /// True cuando la ultima entrada fue un dedo. La UI muestra los botones
  /// flotantes que reemplazan R, Supr y Ctrl+Z.
  final ValueNotifier<bool> touchMode = ValueNotifier(false);

  /// Pieza seleccionada con un toque. Comparte el resaltado con `hovered`.
  final ValueNotifier<BrickId?> selection = ValueNotifier(null);

  /// True mientras un dedo sostiene una pieza en el aire.
  final ValueNotifier<bool> carrying = ValueNotifier(false);

  /// True mientras dura la colocacion continua. La UI muestra la pista.
  final ValueNotifier<bool> stamping = ValueNotifier(false);

  /// Modo Borrar: cada toque o clic quita la pieza tocada (con lo que tiene
  /// encima). Arrastrar sigue girando la camara.
  final ValueNotifier<bool> erasing = ValueNotifier(false);

  /// Entra o sale del modo Borrar. Al entrar termina cualquier otro modo.
  void toggleErase() {
    if (erasing.value) {
      erasing.value = false;
      return;
    }
    stopStamping();
    _controller.cancelDrag();
    _deselect();
    erasing.value = true;
  }

  /// True mientras una construccion agregada espera lugar. El grupo sigue al
  /// cursor; un clic o `confirmAdding` lo fija, Esc lo cancela.
  final ValueNotifier<bool> adding = ValueNotifier(false);
  int _stampTurns = 0;
  bool _reclickedStampType = false;
  bool _middlePressed = false;
  Offset _lastGlobal = Offset.zero;

  /// El panel de piezas arma un spawn; el siguiente pointer down lo usa.
  /// Si el clic termina sin arrastrar, empieza la colocacion continua.
  ///
  /// Con un dedo la pieza se elige al soltar o al sacarla del panel: un
  /// arrastre a lo largo de la lista la desplaza y no elige nada.
  /// `spawnAxis` es el eje en que se saca la pieza del panel.
  void pickFromPanel(BrickType type,
      {bool touch = false, Axis spawnAxis = Axis.vertical}) {
    erasing.value = false;
    _reclickedStampType =
        stamping.value && _controller.selectedType == type;
    if (_mode == _Mode.idle) _controller.cancelDrag();
    if (touch) {
      _pendingType = type;
      _spawnAxis = spawnAxis;
    } else {
      _controller.selectType(type);
    }
    _spawnArmed = true;
  }

  void dispose() {
    _controller.removeListener(_syncSelection);
    touchMode.dispose();
    selection.dispose();
    carrying.dispose();
    stamping.dispose();
    adding.dispose();
    erasing.dispose();
  }

  /// La seleccion vive mientras `hovered` apunte a la misma pieza: deshacer,
  /// quitar y mover la limpian sin codigo extra.
  void _syncSelection() {
    if (selection.value != null && _controller.hovered != selection.value) {
      selection.value = null;
    }
  }

  /// Color de la pieza seleccionada, o null sin seleccion.
  BrickColor? get selectedBrickColor {
    final id = selection.value;
    return id == null ? null : _controller.assembly.brickById(id)?.color;
  }

  /// Toque en la paleta: con una pieza seleccionada la recolorea; sin ella,
  /// elige el color de las piezas nuevas.
  void pickColor(BrickColor color) {
    final id = selection.value;
    if (id != null && _controller.assembly.brickById(id) != null) {
      _controller.recolor(id, color);
    } else {
      _controller.selectColor(color);
    }
  }

  void _select(BrickId id) {
    _controller.setHovered(id);
    selection.value = id;
  }

  void _deselect() {
    _controller.setHovered(null);
    selection.value = null;
  }

  /// Boton rotar: la pieza en el aire o la seleccionada.
  void rotateCurrent() => _rotate(turns: 1);

  /// Boton quitar: la pieza en el aire (con su pila) o la seleccionada.
  void removeCurrent() {
    if (adding.value) {
      stopStamping();
      return;
    }
    final drag = _controller.drag;
    if (drag != null) {
      _controller.cancelDrag();
      if (!drag.isSpawn) _controller.removeStack(drag.group.anchorId);
      return;
    }
    _removeHovered();
  }

  /// Deshacer y rehacer desde botones: igual que el teclado.
  void undo() => _withoutGuide(_controller.undo);

  void redo() => _withoutGuide(_controller.redo);

  /// Empieza a ubicar el grupo preparado con `beginAddBuild`: parte del
  /// centro de la vista y sigue al cursor.
  void beginAdding() {
    if (_controller.drag == null) return;
    erasing.value = false;
    stamping.value = false;
    adding.value = true;
    _lift = 0;
    _grabDelta = vm.Vector2.zero();
    _dragAt(Offset(viewport.width / 2, viewport.height / 2));
  }

  /// Fija el grupo si su lugar es valido; si no, sigue en el aire.
  void confirmAdding() {
    if (!adding.value) return;
    if (_controller.confirmAdd()) adding.value = false;
  }

  void stopStamping() {
    if (adding.value) {
      adding.value = false;
      _controller.cancelDrag();
      return;
    }
    if (!stamping.value) return;
    stamping.value = false;
    _stampTurns = 0;
    if (_mode == _Mode.idle) _controller.cancelDrag();
  }

  /// Un panel de la UI recibio el clic: la escena no lo usa para la camara.
  void claimUi() => _uiClaimed = true;

  /// Enfoca el campo de busqueda de piezas (atajos `/` y Ctrl+F).
  VoidCallback? focusSearch;

  void onPointerDown(PointerDownEvent event) {
    final isTouch = event.kind == PointerDeviceKind.touch;
    final claimedByUi = _uiClaimed && !_spawnArmed;
    _uiClaimed = false;
    touchMode.value = isTouch;
    if (claimedByUi || scene == null) return;
    if (isTouch) _touches[event.pointer] = event.localPosition;
    if (isTouch && _mode != _Mode.idle) {
      _secondFinger();
      return;
    }
    if (isTouch && _touches.length > 1) return;
    if (_mode != _Mode.idle) return;
    _touch = isTouch;
    _pointer = event.pointer;
    _downAt = _lastAt = event.localPosition;
    _middlePressed = event.buttons & kMiddleMouseButton != 0;
    if (event.buttons & (kSecondaryButton | kMiddleMouseButton) != 0) {
      _mode = _Mode.panning;
    } else if (_spawnArmed) {
      if (_touch) {
        _mode = _Mode.panelPress;
      } else {
        _startSpawn(event.localPosition);
      }
    } else if (stamping.value || adding.value) {
      _mode = _Mode.stampPress;
    } else {
      _pressAt(event.localPosition);
    }
  }

  /// Segundo dedo: cancela limpio lo que hacia el primero (toque pendiente,
  /// orbita) y pasa a pellizco, desplazamiento y giro. Una pieza en el aire
  /// no se cancela: se queda donde esta, el giro de los dedos la rota de a
  /// 90 grados y se coloca al soltar los dos. Un tercer dedo se ignora. Si se suelta un dedo y vuelve a apoyarse, el pellizco
  /// retoma sin saltos.
  void _secondFinger() {
    if (_touches.length != 2) return;
    if (_mode == _Mode.draggingBrick) {
      _pinchCarried = true;
      _dragPending = false;
    } else if (_mode != _Mode.pinching) {
      _cancelOneFingerAction();
    }
    _twist = 0;
    _pinchIds = _touches.keys.toList();
    final a = _touches[_pinchIds[0]]!, b = _touches[_pinchIds[1]]!;
    _pinch = PinchTracker(a, b);
    _pinchFilter = PinchFilter();
    // El zoom se ancla a un punto fijo del suelo bajo los dedos al empezar:
    // si el ancla cambiara con cada lectura, la camara saltaria.
    final mid = (a + b) / 2;
    _pinchAnchor = viewport.isEmpty
        ? null
        : scene?.groundAt(mid.dx / viewport.width * 2 - 1,
            -(mid.dy / viewport.height * 2 - 1));
    _mode = _Mode.pinching;
  }

  /// Deshace lo que el primer dedo habia empezado, sin dejar rastro.
  void _cancelOneFingerAction() {
    _spawnArmed = false;
    _pendingType = null;
    _pressedId = null;
    _dragPending = false;
    _lift = 0;
    carrying.value = false;
    // Con una construccion por agregar, el grupo se conserva: el segundo dedo
    // solo mueve la camara.
    if (_controller.drag != null && !adding.value) _controller.cancelDrag();
  }

  void _updatePinch() {
    final a = _touches[_pinchIds[0]];
    final b = _touches[_pinchIds[1]];
    if (a == null || b == null) return;
    final step = _pinch?.update(a, b);
    if (step == null) return;
    final out = _pinchFilter.apply(step);
    if (out.scroll != 0) rig.zoomAt(out.scroll, _pinchAnchor);
    if (out.pan != Offset.zero) {
      rig.pan(out.pan.dx, out.pan.dy, viewport.height);
    }
    if (out.rotation != 0) {
      if (_controller.drag != null) {
        _twistPiece(out.rotation);
      } else {
        rig.twist(out.rotation);
      }
    }
  }

  /// El giro de los dedos rota la pieza en el aire de a 90 grados: acumula
  /// hasta 45 grados y da un paso; la pieza encaja sola al soltar.
  void _twistPiece(double radians) {
    _twist += radians;
    const step = math.pi / 4;
    while (_twist >= step) {
      _rotate(turns: 1);
      _twist -= math.pi / 2;
    }
    while (_twist <= -step) {
      _rotate(turns: 3);
      _twist += math.pi / 2;
    }
  }

  /// Los dos dedos se soltaron: una pieza que seguia en la mano se coloca.
  void _endPinch() {
    if (_pinchCarried) {
      final anchorId = _controller.drag?.group.anchorId;
      _controller.endDrag();
      if (anchorId != null) _selectIfPlaced(anchorId);
    }
    _reset();
  }

  /// Aplica lo pendiente del cuadro: un solo calculo de punteria por cuadro
  /// aunque lleguen varios eventos de movimiento. Lo llama la escena.
  void flush() {
    if (_pinchPending) {
      _pinchPending = false;
      if (_mode == _Mode.pinching) _updatePinch();
    }
    if (_dragPending) {
      _dragPending = false;
      if (_mode == _Mode.draggingBrick) _dragAt(_lastAt);
    }
    if (_hoverPending) {
      _hoverPending = false;
      if (_mode == _Mode.idle) _hoverAt(_lastAt);
    }
  }

  void onPointerMove(PointerMoveEvent event) {
    if (_touches.containsKey(event.pointer)) {
      _touches[event.pointer] = event.localPosition;
    }
    if (_mode == _Mode.pinching) {
      // Cada dedo manda su evento por separado: se espera al cuadro para
      // leer los dos juntos y no confundir el avance de uno con un zoom.
      _pinchPending = true;
      return;
    }
    if (event.pointer != _pointer) return;
    final delta = event.localPosition - _lastAt;
    _lastAt = event.localPosition;
    _lastGlobal = event.position;
    switch (_mode) {
      case _Mode.stampPress:
        if (_movedPastThreshold) _mode = _Mode.orbiting;
      case _Mode.panelPress:
        _resolvePanelPress();
      case _Mode.erasePress:
        if (_movedPastThreshold) {
          _mode = _Mode.orbiting;
          _controller.setHovered(null);
          rig.orbit(_lastAt.dx - _downAt.dx, _lastAt.dy - _downAt.dy);
        }
      case _Mode.pressingBrick:
        if (_movedPastThreshold) _startMove();
      case _Mode.draggingBrick:
        _dragPending = true;
      case _Mode.orbiting:
        rig.orbit(delta.dx, delta.dy);
      case _Mode.panning:
        rig.pan(delta.dx, delta.dy, viewport.height);
      case _Mode.idle:
      case _Mode.pinching:
      case _Mode.ignored:
        break;
    }
  }

  void onPointerHover(PointerHoverEvent event) {
    _lastAt = event.localPosition;
    _lastGlobal = event.position;
    if (_mode == _Mode.idle) _hoverPending = true;
  }

  void onPointerUp(PointerUpEvent event) {
    _touches.remove(event.pointer);
    if (_mode == _Mode.pinching) {
      if (_touches.isEmpty) _endPinch();
      return;
    }
    if (event.pointer != _pointer) return;
    _lastGlobal = event.position;
    final wasClick = !_movedPastThreshold;
    flush();
    switch (_mode) {
      case _Mode.draggingBrick:
        final anchorId = _controller.drag?.group.anchorId;
        _finishDrag(event.position, wasClick: wasClick);
        if (_touch && anchorId != null) _selectIfPlaced(anchorId);
      case _Mode.stampPress:
        _stampAt(event.localPosition);
      case _Mode.panelPress:
        if (wasClick) _tapPanelPiece();
      case _Mode.erasePress:
        if (wasClick) _eraseBrick(_pressedId!);
      case _Mode.pressingBrick:
        if (wasClick) _select(_pressedId!);
      case _Mode.orbiting:
        if (wasClick) _deselect();
      case _Mode.panning:
        if (wasClick && _middlePressed) {
          _copyBrickAt(event.localPosition);
        } else if (wasClick) {
          stopStamping();
        }
      default:
        break;
    }
    _reset();
    if (!_touch) _hoverAt(event.localPosition);
  }

  void onPointerCancel(PointerCancelEvent event) {
    _touches.remove(event.pointer);
    if (_mode == _Mode.pinching) {
      if (_touches.isEmpty) {
        if (_pinchCarried && !adding.value) _controller.cancelDrag();
        _reset();
      }
      return;
    }
    if (event.pointer != _pointer) return;
    if (_mode == _Mode.erasePress) _controller.setHovered(null);
    if (!adding.value) _controller.cancelDrag();
    _reset();
  }

  /// Rueda y touchpad. En web el pellizco llega como escala (ctrl + rueda) y
  /// el deslizamiento de dos dedos como rueda con deltas finos.
  ///
  /// El `Listener` de la escena envuelve tambien los paneles. Por eso la
  /// camara se registra en el resolutor de senales: si un panel con scroll
  /// ya reclamo la rueda, la camara no la recibe.
  void onPointerSignal(PointerSignalEvent event) {
    GestureBinding.instance.pointerSignalResolver
        .register(event, _handleSignal);
  }

  void _handleSignal(PointerSignalEvent event) {
    if (event is PointerScaleEvent) {
      touchMode.value = false;
      _zoomAtCursor(
          TouchGestures.pinchScrollDelta(event.scale), event.localPosition);
      return;
    }
    if (event is! PointerScrollEvent) return;
    touchMode.value = false;
    final delta = event.scrollDelta;
    switch (TouchGestures.classifyScroll(event.kind,
        shift: HardwareKeyboard.instance.isShiftPressed)) {
      case WheelIntent.wheelZoom:
        _zoomAtCursor(delta.dy, event.localPosition);
      case WheelIntent.touchpadOrbit:
        // El delta va contra el movimiento de los dedos: se invierte para
        // que la escena siga a los dedos, como al arrastrar con el mouse.
        rig.orbit(-delta.dx, -delta.dy);
      case WheelIntent.touchpadPan:
        rig.pan(-delta.dx, -delta.dy, viewport.height);
    }
  }

  void _zoomAtCursor(double scrollDelta, Offset position) {
    final pick = _pick(position);
    rig.zoomAt(scrollDelta, pick?.point ?? scene?.rayAtHeight(0));
  }

  KeyEventResult onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    // Con un campo de texto enfocado las teclas son del texto: R, Supr y
    // Esc no actuan sobre la escena.
    if (_typing()) return KeyEventResult.ignored;
    final keys = HardwareKeyboard.instance;
    final command = keys.isControlPressed || keys.isMetaPressed;
    final key = event.logicalKey;
    if ((command && key == LogicalKeyboardKey.keyF ||
            key == LogicalKeyboardKey.slash) &&
        focusSearch != null) {
      focusSearch!();
    } else if (command && key == LogicalKeyboardKey.keyZ) {
      _withoutGuide(keys.isShiftPressed ? _controller.redo : _controller.undo);
    } else if (command && key == LogicalKeyboardKey.keyY) {
      _withoutGuide(_controller.redo);
    } else if (key == LogicalKeyboardKey.keyR) {
      _rotate(turns: keys.isShiftPressed ? 3 : 1);
    } else if (key == LogicalKeyboardKey.delete ||
        key == LogicalKeyboardKey.backspace) {
      _removeHovered();
    } else if (key == LogicalKeyboardKey.enter && adding.value) {
      confirmAdding();
    } else if (key == LogicalKeyboardKey.escape) {
      erasing.value = false;
      stopStamping();
      _controller.cancelDrag();
      _reset();
    } else if (key == LogicalKeyboardKey.keyF) {
      rig.focus(vm.Vector3.zero());
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  static bool _typing() =>
      FocusManager.instance.primaryFocus?.context
          ?.findAncestorWidgetOfExactType<EditableText>() !=
      null;

  void _pressAt(Offset position) {
    final hit = _pick(position);
    final id = hit?.brickId;
    if (id == null) {
      _mode = _Mode.orbiting;
      return;
    }
    if (erasing.value) {
      // Una base de cientos de piezas no se borra de un toque.
      if (_touch && _isBase(id)) {
        _mode = _Mode.orbiting;
        return;
      }
      _pressedId = id;
      _mode = _Mode.erasePress;
      // Se marca en rojo mientras el dedo esta encima.
      _controller.setHovered(id);
      return;
    }
    // Con un dedo, una base de cientos de piezas no se toma: gira la camara.
    if (_touch && _isBase(id)) {
      _mode = _Mode.orbiting;
      return;
    }
    if (_isDoubleClick(id)) _focusOn(id);
    _pressedId = id;
    _pressedClock
      ..reset()
      ..start();
    _grabDelta = _centerOf(_controller.assembly.brickById(id)!) - _xz(hit!.point);
    _mode = _Mode.pressingBrick;
  }

  /// Pieza que sostiene una construccion entera: ver `maxGrabStack`.
  bool _isBase(BrickId id) =>
      _controller.assembly.stackFrom(id).length > TouchGestures.maxGrabStack;

  bool get _movedPastThreshold => _touch
      ? TouchGestures.exceedsSlop(_lastAt - _downAt)
      : (_lastAt - _downAt).distance > _dragThreshold;

  /// Dedo sobre una pieza del panel: decide entre sacarla a la escena,
  /// desplazar la lista o tocar.
  void _resolvePanelPress() {
    switch (TouchGestures.classifyPanelDrag(_lastAt - _downAt,
        spawnAxis: _spawnAxis)) {
      case PanelDragIntent.pending:
        break;
      case PanelDragIntent.spawn:
        _applyPendingType();
        _startSpawn(_lastAt);
      case PanelDragIntent.scroll:
        _spawnArmed = false;
        _pendingType = null;
        _mode = _Mode.ignored;
    }
  }

  void _applyPendingType() {
    final type = _pendingType;
    _pendingType = null;
    if (type != null) _controller.selectType(type);
  }

  /// Toque en una pieza del panel: inicia o termina la colocacion continua.
  void _tapPanelPiece() {
    _applyPendingType();
    _controller.cancelDrag();
    _reclickedStampType ? stopStamping() : _startStamping();
  }

  void _selectIfPlaced(BrickId id) {
    if (_controller.assembly.brickById(id) != null) _select(id);
  }

  /// Sin boton apretado: en colocacion continua mueve la guia; si no,
  /// resalta la pieza bajo el cursor.
  void _hoverAt(Offset position) {
    if (adding.value) {
      if (_controller.drag != null) {
        _grabDelta = vm.Vector2.zero();
        _dragAt(position);
      }
      return;
    }
    if (!stamping.value) {
      _updateHover(position);
      return;
    }
    if (isOverTrash(_lastGlobal)) {
      _controller.cancelDrag();
      return;
    }
    if (_controller.drag == null) {
      _controller.beginSpawn(quarterTurns: _stampTurns, silent: true);
    }
    _grabDelta = vm.Vector2.zero();
    _dragAt(position);
  }

  /// Clic sin arrastre en colocacion continua: fija una copia de la guia.
  void _stampAt(Offset position) {
    if (adding.value) {
      // Con mouse un clic fija el grupo; con un dedo el toque lo mueve y
      // el boton Colocar lo fija.
      _grabDelta = vm.Vector2.zero();
      _lift = 0;
      _dragAt(position);
      if (!_touch) confirmAdding();
      return;
    }
    if (_controller.drag == null) {
      _controller.beginSpawn(quarterTurns: _stampTurns, silent: true);
    }
    _grabDelta = vm.Vector2.zero();
    _lift = 0;
    _dragAt(position);
    final id = _controller.drag?.group.anchorId;
    _controller.endDrag();
    if (_touch && id != null) _selectIfPlaced(id);
  }

  /// Deshacer no corre con una pieza en el aire: se quita la guia antes.
  void _withoutGuide(VoidCallback action) {
    if (_mode != _Mode.idle || adding.value) return;
    _controller.cancelDrag();
    action();
    _hoverAt(_lastAt);
  }

  void _startSpawn(Offset position) {
    _spawnArmed = false;
    if (!_reclickedStampType) _stampTurns = 0;
    _controller.beginSpawn(quarterTurns: _stampTurns);
    _grabDelta = vm.Vector2.zero();
    _mode = _Mode.draggingBrick;
    _beginCarry();
    _dragAt(position);
  }

  /// Mantener el dedo quieto sobre una pieza antes de arrastrar la toma sola.
  static const Duration holdForSingle = Duration(milliseconds: 450);

  final Stopwatch _pressedClock = Stopwatch();

  void _startMove() {
    _controller.setHovered(null);
    // Un clic con Alt, o una pulsacion larga en tactil, toma solo la pieza,
    // sin lo que cuelga de ella.
    final single = _touch
        ? _pressedClock.elapsed >= holdForSingle
        : HardwareKeyboard.instance.isAltPressed;
    _controller.beginMove(_pressedId!, single: single);
    _mode = _Mode.draggingBrick;
    if (_touch) _grabDelta = vm.Vector2.zero();
    _beginCarry();
    _dragAt(_lastAt);
  }

  /// Con un dedo la pieza se sostiene por encima para no taparla.
  void _beginCarry() {
    if (!_touch) return;
    _lift = TouchGestures.liftPixels;
    carrying.value = true;
  }

  /// Convierte la posicion del cursor en el origen deseado del ancla.
  void _dragAt(Offset touched) {
    final drag = _controller.drag;
    if (drag == null) return;
    // Desde abajo del piso no se coloca: la pieza vuelve a su sitio.
    if (scene?.belowFloor ?? false) {
      _controller.cancelDrag();
      return;
    }
    final position = touched.translate(0, -_lift);
    final anchor = drag.group.anchor;
    final hit = _pick(position, ignore: drag.group.ids);
    final topFace = _topFaceUnderRay(drag.group.ids);
    final _Surface? surface;
    if (topFace != null && _isAbove(topFace, hit)) {
      surface = topFace;
    } else if (hit == null) {
      surface = _freeSurface(anchor.origin.y);
    } else {
      surface = _surfaceOf(hit, anchor);
    }
    if (surface == null) return;
    _controller.dragTo(_candidateOrigins(surface, anchor),
        exactTargets: _hangTargets(hit, anchor));
  }

  /// Apuntar a la mitad baja de la cara lateral de una pieza elevada ofrece
  /// colgar la pieza debajo, encajada en su base. Se prueba antes que
  /// ponerla al lado; si choca o no encaja, queda el comportamiento normal.
  List<GridPos> _hangTargets(ScenePick? hit, PlacedBrick anchor) {
    final id = hit?.brickId;
    if (hit == null || id == null) return const [];
    final brick = _controller.assembly.brickById(id);
    if (brick == null || brick.origin.y == 0) return const [];
    final bottom = brick.origin.y * LegoUnits.plateHeight;
    final half = brick.type.heightPlates * LegoUnits.plateHeight / 2;
    if (hit.point.y >= bottom + half) return const [];
    final level = brick.origin.y - anchor.type.heightPlates;
    if (level < 0) return const [];
    final box = brick.bounds;
    double clamp(double v, int lo, int hi) {
      final low = lo / 2 + 0.5;
      final high = hi / 2 - 0.5;
      return v.clamp(low, high < low ? low : high).toDouble();
    }
    final center = vm.Vector2(clamp(hit.point.x, box.min.x, box.max.x),
        clamp(hit.point.z, box.min.z, box.max.z));
    final base = _candidateOrigins(_Surface(center, level), anchor);
    return [
      for (final origin in base)
        for (final (dx, dz) in const [(0, 0), (2, 0), (-2, 0), (0, 2), (0, -2)])
          GridPos(origin.x + dx, origin.y, origin.z + dz),
    ];
  }

  /// Origenes candidatos en medios studs.
  ///
  /// Una base 1x1 prueba tambien el corrido medio stud: asi se centra en el
  /// stud central de un cono 2x2, o entre cuatro studs si es redonda. Va
  /// primero el candidato mas cercano al cursor. Una base mayor tambien
  /// encajaria corrida, pero quedaria descentrada sin que el usuario lo pida.
  static List<GridPos> _candidateOrigins(_Surface surface, PlacedBrick anchor) {
    final x = (surface.center.x - anchor.spanX / 2) * 2;
    final z = (surface.center.y - anchor.spanZ / 2) * 2;
    final level = surface.level;
    final aligned = GridPos(_nearestEven(x), level, _nearestEven(z));
    final isSingleStud = anchor.spanX == 1 && anchor.spanZ == 1;
    if (!isSingleStud) return [aligned];
    double distance(GridPos p) => (p.x - x).abs() + (p.z - z).abs();
    final offset = GridPos(_nearestOdd(x), level, _nearestOdd(z));
    return distance(offset) < distance(aligned)
        ? [offset, aligned]
        : [aligned, offset];
  }

  static int _nearestEven(double v) => 2 * (v / 2).round();

  static int _nearestOdd(double v) => 2 * ((v - 1) / 2).round() + 1;

  /// True si la cara superior queda a la altura del golpe o por encima: un
  /// rayo hacia abajo la cruza antes. Si el golpe esta mas arriba, es la
  /// cara lateral de una pieza alta y manda el golpe.
  static bool _isAbove(_Surface face, ScenePick? hit) =>
      hit == null ||
      face.level * LegoUnits.plateHeight >= hit.point.y - 0.02;

  /// Tolerancia de punteria: el rayo cruza la cara superior de una pieza
  /// dentro de su huella, aunque no toque su malla. Pasa al apuntar justo
  /// por encima de un borde, a las esquinas vacias de una pieza redonda o
  /// al agujero central de un plate redondo 2x2.
  /// Gana la cara mas alta, que es la primera que cruza un rayo hacia abajo.
  _Surface? _topFaceUnderRay(Set<BrickId> ignore) {
    const margin = 0.15;
    PlacedBrick? best;
    vm.Vector3? bestPoint;
    for (final brick in _controller.assembly.bricks) {
      if (ignore.contains(brick.id) || brick.worldStudPoints.isEmpty) continue;
      if (best != null && brick.top <= best.top) continue;
      final p = scene!.rayAtHeight(brick.top * LegoUnits.plateHeight);
      if (p == null) continue;
      final box = brick.bounds;
      final inside = p.x >= box.min.x / 2 - margin &&
          p.x <= box.max.x / 2 + margin &&
          p.z >= box.min.z / 2 - margin &&
          p.z <= box.max.z / 2 + margin;
      if (!inside) continue;
      best = brick;
      bestPoint = p;
    }
    if (best == null) return null;
    return _Surface(_xz(bestPoint!) + _grabDelta, best.top);
  }

  /// Sin nada bajo el cursor: plano horizontal a la altura actual.
  _Surface? _freeSurface(int level) {
    final point = scene!.rayAtHeight(level * LegoUnits.plateHeight);
    if (point == null) return null;
    return _Surface(_xz(point) + _grabDelta, level);
  }

  _Surface _surfaceOf(ScenePick hit, PlacedBrick anchor) {
    final id = hit.brickId;
    if (id == null) return _Surface(_xz(hit.point) + _grabDelta, 0);
    final brick = _controller.assembly.brickById(id)!;
    final topY = brick.top * LegoUnits.plateHeight;
    if (hit.point.y >= topY - 0.02) {
      return _Surface(_xz(hit.point) + _grabDelta, brick.top);
    }
    return _Surface(_besideFace(brick, hit.point, anchor), brick.origin.y);
  }

  /// Golpe en una cara lateral: centro del ancla pegado a esa cara.
  static vm.Vector2 _besideFace(PlacedBrick brick, vm.Vector3 p, PlacedBrick anchor) {
    final box = brick.bounds;
    final gaps = <(double, vm.Vector2)>[
      (p.x - box.min.x / 2, vm.Vector2(-1, 0)),
      (box.max.x / 2 - p.x, vm.Vector2(1, 0)),
      (p.z - box.min.z / 2, vm.Vector2(0, -1)),
      (box.max.z / 2 - p.z, vm.Vector2(0, 1)),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    final normal = gaps.first.$2;
    final half = vm.Vector2(anchor.spanX / 2, anchor.spanZ / 2);
    return vm.Vector2(p.x, p.z) +
        vm.Vector2(normal.x * half.x, normal.y * half.y);
  }

  /// Con un dedo la pieza va sobre el dedo y no puede llegar a la barra: se
  /// quita con el boton, no soltandola.
  bool _overTrash(Offset globalPosition) =>
      !_touch && isOverTrash(globalPosition);

  void _finishDrag(Offset globalPosition, {required bool wasClick}) {
    final drag = _controller.drag;
    if (drag != null && drag.isSpawn && wasClick && _overTrash(globalPosition)) {
      _controller.cancelDrag();
      _reclickedStampType ? stopStamping() : _startStamping();
      return;
    }
    if (drag != null && _overTrash(globalPosition)) {
      _controller.cancelDrag();
      if (!drag.isSpawn) _controller.removeStack(drag.group.anchorId);
      return;
    }
    _controller.endDrag();
  }

  /// Clic con la rueda sobre una pieza: copia su tipo, color y giro, y deja
  /// lista la colocacion continua. Es el cuentagotas de los constructores.
  void _copyBrickAt(Offset position) {
    final id = _pick(position, ignore: _controller.draggedIds)?.brickId;
    final brick = id == null ? null : _controller.assembly.brickById(id);
    if (brick == null) return;
    _controller.cancelDrag();
    _controller.selectType(brick.type);
    _controller.selectColor(brick.color);
    _stampTurns = brick.quarterTurns;
    _startStamping();
  }

  void _startStamping() {
    stamping.value = true;
    _controller.setHovered(null);
    // Con un dedo no hay cursor: la huella aparece en el centro de la vista
    // y cada toque en el tablero la lleva ahi y la coloca.
    if (_touch && !viewport.isEmpty && _controller.drag == null) {
      _controller.beginSpawn(quarterTurns: _stampTurns, silent: true);
      _grabDelta = vm.Vector2.zero();
      _lift = 0;
      _dragAt(Offset(viewport.width / 2, viewport.height * 0.4));
    }
  }

  void _rotate({required int turns}) {
    if (stamping.value) _stampTurns = (_stampTurns + turns) % 4;
    if (_controller.drag != null) {
      for (var i = 0; i < turns; i++) {
        _controller.rotateDrag();
      }
      _grabDelta = vm.Vector2.zero();
      _dragAt(_lastAt);
      return;
    }
    final hovered = _controller.hovered;
    if (hovered == null) return;
    for (var i = 0; i < turns; i++) {
      _controller.rotateInPlace(hovered);
    }
  }

  void _eraseBrick(BrickId id) {
    if (_controller.assembly.brickById(id) == null) return;
    _controller.removeStack(id);
  }

  void _removeHovered() {
    final hovered = _controller.hovered;
    if (hovered != null && _controller.drag == null) {
      _controller.removeStack(hovered);
    }
  }

  /// Con una pieza seleccionada el resalte no sigue al cursor: la seleccion
  /// sobrevive al paso por la paleta.
  void _updateHover(Offset position) {
    if (selection.value != null) return;
    _controller.setHovered(_pick(position)?.brickId);
  }

  bool _isDoubleClick(BrickId id) {
    final now = DateTime.now();
    final isDouble =
        id == _lastClickedId && now.difference(_lastClickAt) < _doubleClick;
    _lastClickedId = id;
    _lastClickAt = now;
    return isDouble;
  }

  void _focusOn(BrickId id) {
    final brick = _controller.assembly.brickById(id)!;
    final center = _centerOf(brick);
    rig.focus(vm.Vector3(center.x, brick.top * LegoUnits.plateHeight, center.y));
  }

  ScenePick? _pick(Offset position, {Set<BrickId> ignore = const {}}) {
    if (viewport.isEmpty) return null;
    return scene?.pick(
      position.dx / viewport.width * 2 - 1,
      -(position.dy / viewport.height * 2 - 1),
      ignore: ignore,
    );
  }

  void _reset() {
    _mode = _Mode.idle;
    _pointer = null;
    _pressedId = null;
    _spawnArmed = false;
    _pendingType = null;
    _pinch = null;
    _pinchIds = const [];
    _pinchAnchor = null;
    _pinchPending = false;
    _pinchCarried = false;
    _dragPending = false;
    _lift = 0;
    carrying.value = false;
  }

  static vm.Vector2 _centerOf(PlacedBrick brick) => vm.Vector2(
        brick.origin.x / 2 + brick.spanX / 2,
        brick.origin.z / 2 + brick.spanZ / 2,
      );

  static vm.Vector2 _xz(vm.Vector3 v) => vm.Vector2(v.x, v.z);
}

/// Superficie destino: centro deseado del ancla en planta y nivel en plates.
final class _Surface {
  const _Surface(this.center, this.level);

  final vm.Vector2 center;
  final int level;
}
