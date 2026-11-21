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

enum _Mode { idle, pressingBrick, draggingBrick, orbiting, panning, stampPress }

/// Traduce mouse, tactil y teclado a camara y casos de uso.
///
/// Esquema tipo constructor (LEGO Digital Designer, Bricklink Studio):
/// arrastrar pieza la mueve, arrastrar vacio gira, boton derecho desplaza.
///
/// Colocacion continua: un clic en una pieza del panel la deja elegida. La
/// pieza guia sigue al cursor y cada clic en la escena coloca una copia.
/// Arrastrar sigue girando la camara. Esc, clic derecho o otro clic en la
/// misma pieza del panel terminan el modo.
final class ViewportInput {
  ViewportInput(this._controller, this.rig, {required this.isOverTrash});

  static const double _dragThreshold = 4;
  static const Duration _doubleClick = Duration(milliseconds: 350);

  final AssemblyController _controller;
  final CameraRig rig;
  final bool Function(Offset globalPosition) isOverTrash;

  BrickScene? scene;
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

  /// True mientras dura la colocacion continua. La UI muestra la pista.
  final ValueNotifier<bool> stamping = ValueNotifier(false);
  int _stampTurns = 0;
  bool _reclickedStampType = false;
  bool _middlePressed = false;
  Offset _lastGlobal = Offset.zero;

  /// El panel de piezas arma un spawn; el siguiente pointer down lo usa.
  /// Si el clic termina sin arrastrar, empieza la colocacion continua.
  void pickFromPanel(BrickType type) {
    _reclickedStampType =
        stamping.value && _controller.selectedType == type;
    if (_mode == _Mode.idle) _controller.cancelDrag();
    _controller.selectType(type);
    _spawnArmed = true;
  }

  void stopStamping() {
    if (!stamping.value) return;
    stamping.value = false;
    _stampTurns = 0;
    if (_mode == _Mode.idle) _controller.cancelDrag();
  }

  /// Un panel de la UI recibio el clic: la escena no lo usa para la camara.
  void claimUi() => _uiClaimed = true;

  void onPointerDown(PointerDownEvent event) {
    final claimedByUi = _uiClaimed && !_spawnArmed;
    _uiClaimed = false;
    if (claimedByUi || _mode != _Mode.idle || scene == null) return;
    _pointer = event.pointer;
    _downAt = _lastAt = event.localPosition;
    _middlePressed = event.buttons & kMiddleMouseButton != 0;
    if (event.buttons & (kSecondaryButton | kMiddleMouseButton) != 0) {
      _mode = _Mode.panning;
    } else if (_spawnArmed) {
      _startSpawn(event.localPosition);
    } else if (stamping.value) {
      _mode = _Mode.stampPress;
    } else {
      _pressAt(event.localPosition);
    }
  }

  void onPointerMove(PointerMoveEvent event) {
    if (event.pointer != _pointer) return;
    final delta = event.localPosition - _lastAt;
    _lastAt = event.localPosition;
    _lastGlobal = event.position;
    switch (_mode) {
      case _Mode.stampPress:
        if (_movedPastThreshold) _mode = _Mode.orbiting;
      case _Mode.pressingBrick:
        if (_movedPastThreshold) _startMove();
      case _Mode.draggingBrick:
        _dragAt(_lastAt);
      case _Mode.orbiting:
        rig.orbit(delta.dx, delta.dy);
      case _Mode.panning:
        rig.pan(delta.dx, delta.dy, viewport.height);
      case _Mode.idle:
        break;
    }
  }

  void onPointerHover(PointerHoverEvent event) {
    _lastAt = event.localPosition;
    _lastGlobal = event.position;
    if (_mode == _Mode.idle) _hoverAt(event.localPosition);
  }

  void onPointerUp(PointerUpEvent event) {
    if (event.pointer != _pointer) return;
    _lastGlobal = event.position;
    final wasClick = !_movedPastThreshold;
    switch (_mode) {
      case _Mode.draggingBrick:
        _finishDrag(event.position, wasClick: wasClick);
      case _Mode.stampPress:
        _stampAt(event.localPosition);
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
    _hoverAt(event.localPosition);
  }

  void onPointerCancel(PointerCancelEvent event) {
    if (event.pointer != _pointer) return;
    _controller.cancelDrag();
    _reset();
  }

  void onPointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    final pick = _pick(event.localPosition);
    rig.zoomAt(event.scrollDelta.dy, pick?.point ?? scene?.rayAtHeight(0));
  }

  KeyEventResult onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final keys = HardwareKeyboard.instance;
    final command = keys.isControlPressed || keys.isMetaPressed;
    final key = event.logicalKey;
    if (command && key == LogicalKeyboardKey.keyZ) {
      _withoutGuide(keys.isShiftPressed ? _controller.redo : _controller.undo);
    } else if (command && key == LogicalKeyboardKey.keyY) {
      _withoutGuide(_controller.redo);
    } else if (key == LogicalKeyboardKey.keyR) {
      _rotate(turns: keys.isShiftPressed ? 3 : 1);
    } else if (key == LogicalKeyboardKey.delete ||
        key == LogicalKeyboardKey.backspace) {
      _removeHovered();
    } else if (key == LogicalKeyboardKey.escape) {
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

  void _pressAt(Offset position) {
    final hit = _pick(position);
    final id = hit?.brickId;
    if (id == null) {
      _mode = _Mode.orbiting;
      return;
    }
    if (_isDoubleClick(id)) _focusOn(id);
    _pressedId = id;
    _grabDelta = _centerOf(_controller.assembly.brickById(id)!) - _xz(hit!.point);
    _mode = _Mode.pressingBrick;
  }

  bool get _movedPastThreshold => (_lastAt - _downAt).distance > _dragThreshold;

  /// Sin boton apretado: en colocacion continua mueve la guia; si no,
  /// resalta la pieza bajo el cursor.
  void _hoverAt(Offset position) {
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
    if (_controller.drag == null) {
      _controller.beginSpawn(quarterTurns: _stampTurns, silent: true);
    }
    _grabDelta = vm.Vector2.zero();
    _dragAt(position);
    _controller.endDrag();
  }

  /// Deshacer no corre con una pieza en el aire: se quita la guia antes.
  void _withoutGuide(VoidCallback action) {
    if (_mode != _Mode.idle) return;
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
    _dragAt(position);
  }

  void _startMove() {
    _controller.setHovered(null);
    _controller.beginMove(_pressedId!);
    _mode = _Mode.draggingBrick;
    _dragAt(_lastAt);
  }

  /// Convierte la posicion del cursor en el origen deseado del ancla.
  void _dragAt(Offset position) {
    final drag = _controller.drag;
    if (drag == null) return;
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
    _controller.dragTo(_candidateOrigins(surface, anchor));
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

  void _finishDrag(Offset globalPosition, {required bool wasClick}) {
    final drag = _controller.drag;
    if (drag != null && drag.isSpawn && wasClick && isOverTrash(globalPosition)) {
      _controller.cancelDrag();
      _reclickedStampType ? stopStamping() : _startStamping();
      return;
    }
    if (drag != null && isOverTrash(globalPosition)) {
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

  void _removeHovered() {
    final hovered = _controller.hovered;
    if (hovered != null && _controller.drag == null) {
      _controller.removeStack(hovered);
    }
  }

  void _updateHover(Offset position) =>
      _controller.setHovered(_pick(position)?.brickId);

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
