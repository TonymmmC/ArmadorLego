import 'dart:math' as math;

import 'package:three_js/three_js.dart' as three;
import 'package:vector_math/vector_math_64.dart' as vm;

import '../application/assembly_controller.dart';
import '../domain/brick_catalog.dart';
import '../domain/grid.dart';
import '../domain/placed_brick.dart';
import 'part_library.dart';

/// Resultado de un rayo desde la pantalla.
final class ScenePick {
  const ScenePick(this.point, {this.brickId});

  final vm.Vector3 point;

  /// Null cuando el rayo toco la placa base.
  final BrickId? brickId;
}

/// Adaptador entre el estado del armador y three_js.
///
/// Es la unica clase que conoce el motor 3D. Cambiar de motor implica
/// reescribir esta capa, no el dominio ni la interaccion.
final class BrickScene {
  BrickScene(this._three, this._controller);

  static const double _followSharpness = 22;
  static const String baseplatePart = '3811';

  final three.ThreeJS _three;
  final AssemblyController _controller;
  final PartLibrary _parts = PartLibrary();
  final PlasticMaterials _materials = PlasticMaterials();
  final Map<BrickId, _BrickVisual> _visuals = {};
  final three.Raycaster _raycaster = three.Raycaster();
  three.Mesh? _baseplate;

  three.Scene get _scene => _three.scene;
  three.Camera get _camera => _three.camera;

  Future<void> build() async {
    _three.scene = three.Scene();
    _three.camera = three.PerspectiveCamera(
        42, _three.width / _three.height, 0.1, 400);
    _addLights();
    await _parts.load(
      [for (final type in BrickCatalog.all) type.id, baseplatePart],
      keepOrigin: {
        for (final type in BrickCatalog.all)
          if (type.meshAtOrigin) type.id,
      },
    );
    _addBaseplate();
    sync();
  }

  /// Refleja el estado del controlador: crea, quita y reubica mallas.
  void sync() {
    final alive = <BrickId>{};
    final highlighted = _highlightedIds();
    for (final brick in _controller.sceneBricks) {
      alive.add(brick.id);
      _visualFor(brick).retarget(brick, _lookOf(brick, highlighted), _materials);
    }
    _visuals.keys.where((id) => !alive.contains(id)).toList().forEach(_drop);
  }

  void tick(double dt) {
    final t = 1 - math.exp(-_followSharpness * dt);
    for (final visual in _visuals.values) {
      visual.follow(t);
    }
  }

  /// True si la camara esta bajo el piso: desde ahi no se coloca nada.
  bool get belowFloor => _belowFloor;
  bool _belowFloor = false;

  void placeCamera(vm.Vector3 eye, vm.Vector3 target) {
    _belowFloor = eye.y < 0;
    _camera.position.setValues(eye.x, eye.y, eye.z);
    _camera.lookAt(three.Vector3(target.x, target.y, target.z));
    _camera.updateMatrixWorld(true);
    // Desde abajo la placa taparia las piezas: solo se dibuja desde arriba.
    _baseplate?.visible = !_belowFloor;
  }

  /// Rayo contra las piezas fijas; si no toca ninguna, contra la placa base.
  ScenePick? pick(double ndcX, double ndcY, {Set<BrickId> ignore = const {}}) {
    _raycaster.setFromCamera(three.Vector2(ndcX, ndcY), _camera);
    final targets = [
      for (final entry in _visuals.entries)
        if (!ignore.contains(entry.key)) entry.value.mesh,
    ];
    final hits = _raycaster.intersectObjects(targets, false);
    if (hits.isNotEmpty) {
      final hit = hits.first;
      return ScenePick(_toVm(hit.point!),
          brickId: hit.object!.userData['brickId'] as BrickId);
    }
    // Con la camara bajo el piso no hay placa que tocar.
    final ground = rayAtHeight(0);
    if (ground == null || !_onBaseplate(ground)) return null;
    return ScenePick(ground);
  }

  /// Punto donde el ultimo rayo cruza el plano horizontal `y`.
  /// Null si la camara esta bajo el piso: nada se coloca desde abajo.
  vm.Vector3? rayAtHeight(double y) {
    final ray = _raycaster.ray;
    if (ray.origin.y < 0) return null;
    if (ray.direction.y.abs() < 1e-6) return null;
    final t = (y - ray.origin.y) / ray.direction.y;
    if (t <= 0) return null;
    return _toVm(ray.origin) + _toVm(ray.direction) * t;
  }

  void _addLights() {
    _scene.add(three.HemisphereLight(0xFFFFFF, 0x7D8590, 0.75));
    final sun = three.DirectionalLight(0xFFFFFF, 1.25);
    sun.position.setValues(14, 30, 10);
    sun.castShadow = true;
    sun.shadow!.mapSize.setValues(2048, 2048);
    final shadowCam = sun.shadow!.camera as three.OrthographicCamera;
    shadowCam
      ..left = -20
      ..right = 20
      ..top = 20
      ..bottom = -20
      ..near = 1
      ..far = 80
      ..updateProjectionMatrix();
    _scene.add(sun);
    final fill = three.DirectionalLight(0xDDE6FF, 0.35);
    fill.position.setValues(-12, 8, -14);
    _scene.add(fill);
  }

  void _addBaseplate() {
    final plate = three.Mesh(
      _parts.geometryById(baseplatePart)!,
      _materials.of(BrickPalette.green.rgb, BrickLook.normal),
    );
    // La placa mide 0.2 de alto; su cara superior queda en y = 0.
    plate.position.setValues(0, -0.2, 0);
    plate.receiveShadow = true;
    _baseplate = plate;
    _scene.add(plate);
  }

  _BrickVisual _visualFor(PlacedBrick brick) {
    final existing = _visuals[brick.id];
    if (existing != null && existing.type == brick.type) return existing;
    if (existing != null) _drop(brick.id);
    final visual = _BrickVisual(brick, _parts.geometryOf(brick.type),
        _materials.of(brick.color.rgb, BrickLook.normal));
    _scene.add(visual.mesh);
    return _visuals[brick.id] = visual;
  }

  BrickLook _lookOf(PlacedBrick brick, Set<BrickId> highlighted) {
    final drag = _controller.drag;
    if (drag != null && _controller.draggedIds.contains(brick.id)) {
      return drag.placement.isValid ? BrickLook.dragging : BrickLook.invalid;
    }
    return highlighted.contains(brick.id) ? BrickLook.hovered : BrickLook.normal;
  }

  /// Al pasar el mouse se resalta la pieza y lo que se levantaria con ella.
  Set<BrickId> _highlightedIds() {
    final hovered = _controller.hovered;
    if (hovered == null || _controller.drag != null) return const {};
    if (_controller.assembly.brickById(hovered) == null) return const {};
    return _controller.assembly.stackFrom(hovered);
  }

  void _drop(BrickId id) => _visuals.remove(id)?.mesh.removeFromParent();

  bool _onBaseplate(vm.Vector3 p) {
    final box = AssemblyController.baseplateBox;
    return p.x >= box.min.x / 2 &&
        p.x <= box.max.x / 2 &&
        p.z >= box.min.z / 2 &&
        p.z <= box.max.z / 2;
  }

  static vm.Vector3 _toVm(three.Vector3 v) => vm.Vector3(v.x, v.y, v.z);
}

/// Malla de una pieza y la pose a la que se acerca con suavizado.
final class _BrickVisual {
  _BrickVisual(PlacedBrick brick, three.BufferGeometry geometry,
      three.Material material)
      : type = brick.type,
        mesh = three.Mesh(geometry, material) {
    mesh
      ..castShadow = true
      ..receiveShadow = true
      ..userData['brickId'] = brick.id;
    _goal.setFrom(worldPositionOf(brick));
    _goalYaw = yawOf(brick);
    _apply(_goal, _goalYaw);
  }

  final BrickType type;
  final three.Mesh mesh;
  final vm.Vector3 _goal = vm.Vector3.zero();
  double _goalYaw = 0;

  void retarget(PlacedBrick brick, BrickLook look, PlasticMaterials materials) {
    _goal.setFrom(worldPositionOf(brick));
    _goalYaw = yawOf(brick);
    mesh.material = materials.of(brick.color.rgb, look);
  }

  void follow(double t) {
    final p = mesh.position;
    final current = vm.Vector3(p.x, p.y, p.z);
    current.add((_goal - current) * t);
    final yaw = mesh.rotation.y + _shortestAngle(_goalYaw - mesh.rotation.y) * t;
    _apply(current, yaw);
  }

  void _apply(vm.Vector3 position, double yaw) {
    mesh.position.setValues(position.x, position.y, position.z);
    mesh.rotation.y = yaw;
  }

  /// Centro de la base de la pieza en coordenadas de mundo.
  static vm.Vector3 worldPositionOf(PlacedBrick brick) => vm.Vector3(
        brick.origin.x / 2 + brick.spanX / 2,
        brick.origin.y * LegoUnits.plateHeight,
        brick.origin.z / 2 + brick.spanZ / 2,
      );

  /// El grid gira (x, z) -> (-z, x); en three.js eso es un yaw negativo.
  static double yawOf(PlacedBrick brick) => -brick.quarterTurns * math.pi / 2;

  static double _shortestAngle(double a) =>
      (a + math.pi) % (2 * math.pi) - math.pi;
}
