import 'dart:math' as math;

import 'package:three_js/three_js.dart' as three;
import 'package:vector_math/vector_math_64.dart' as vm;

import '../application/assembly_controller.dart';
import '../domain/brick_catalog.dart';
import '../domain/fixed_piece.dart';
import '../domain/catalog_extra.dart';
import '../domain/ldraw_origins.dart';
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

  /// Placa de 16x16: nueve forman la base de 48x48 sin cargar un GLB de 8 MB.
  static const String baseplateTilePart = '3867';

  final three.ThreeJS _three;
  final AssemblyController _controller;
  final PartLibrary _parts = PartLibrary();
  final PlasticMaterials _materials = PlasticMaterials();
  final Map<BrickId, _BrickVisual> _visuals = {};
  final three.Raycaster _raycaster = three.Raycaster();
  final List<three.Mesh> _baseplate = [];
  three.DirectionalLight? _sun;
  int _builtBaseSize = 0;
  final List<three.Mesh> _fixedMeshes = [];
  int _fixedVersion = -1;

  three.Scene get _scene => _three.scene;
  three.Camera get _camera => _three.camera;

  Future<void> build() async {
    _three.scene = three.Scene();
    _three.camera = three.PerspectiveCamera(
        42, _three.width / _three.height, 0.1, 400);
    _addLights();
    await _parts.load([_baseplatePartFor(_controller.baseSize)]);
    sync();
  }

  static String _baseplatePartFor(int size) =>
      size == 32 ? baseplatePart : baseplateTilePart;

  /// Carga bajo demanda las mallas que la escena pide y aun no tiene.
  /// Al terminar vuelve a sincronizar para dibujarlas.
  void _requestParts(Iterable<BrickType> types) {
    final missing = {for (final t in types) if (!_parts.has(t.id)) t};
    if (missing.isEmpty) return;
    _parts
        .load([for (final t in missing) t.id], keepOrigin: {
          for (final t in missing)
            if (t.meshAtOrigin) t.id,
        })
        .then((_) => sync(), onError: (_) {});
  }

  /// Refleja el estado del controlador: crea, quita y reubica mallas.
  void sync() {
    if (_builtBaseSize != _controller.baseSize) {
      final part = _baseplatePartFor(_controller.baseSize);
      if (_parts.has(part)) {
        _buildBaseplate();
      } else {
        _parts.load([part]).then((_) => sync(), onError: (_) {});
      }
    }
    _syncFixed();
    final alive = <BrickId>{};
    final highlighted = _highlightedIds();
    final bricks = _controller.sceneBricks;
    _requestParts([for (final brick in bricks) brick.type]);
    for (final brick in bricks) {
      alive.add(brick.id);
      if (!_parts.has(brick.type.id)) continue;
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
    for (final plate in _baseplate) {
      plate.visible = !_belowFloor;
    }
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
    _sun = sun;
    _scene.add(sun);
    final fill = three.DirectionalLight(0xDDE6FF, 0.35);
    fill.position.setValues(-12, 8, -14);
    _scene.add(fill);
  }

  /// Piezas fuera de la cuadricula: se redibujan solo si cambiaron.
  void _syncFixed() {
    final assembly = _controller.assembly;
    if (assembly.fixedVersion == _fixedVersion) return;
    final needed = [
      for (final piece in assembly.fixed)
        if (piece.type != null) piece.type!,
    ];
    _requestParts(needed);
    if (needed.any((t) => !_parts.has(t.id))) return;
    _fixedVersion = assembly.fixedVersion;
    for (final mesh in _fixedMeshes) {
      mesh.removeFromParent();
    }
    _fixedMeshes.clear();
    for (final piece in assembly.fixed) {
      final mesh = _fixedMesh(piece);
      _fixedMeshes.add(mesh);
      _scene.add(mesh);
    }
  }

  /// Pose LDraw (LDU, y abajo) a mundo (studs, y arriba): el mundo es el
  /// LDraw girado 180 grados sobre x, igual que las mallas convertidas.
  three.Mesh _fixedMesh(FixedPiece piece) {
    final type = piece.type;
    final three.BufferGeometry geometry;
    // Origen de la malla en coordenadas LDraw de la pieza.
    final double ox, oy, oz;
    if (type != null) {
      final o = ldrawOrigins[type.id] ?? ldrawOriginsExtra[type.id];
      final bottom = o?.$3 ?? type.heightPlates * 8.0;
      ox = type.meshAtOrigin ? 0 : (o?.$1 ?? 0);
      oz = type.meshAtOrigin ? 0 : (o?.$2 ?? 0);
      oy = bottom;
      geometry = _parts.geometryOf(type);
    } else {
      final (w, h, d) = piece.boxSize!;
      (ox, oy, oz) = piece.boxCenter;
      geometry = three.BoxGeometry(w / 20, h / 20, d / 20);
    }
    final m = piece.pose;
    // M * o
    final mox = m[3] * ox + m[4] * oy + m[5] * oz;
    final moy = m[6] * ox + m[7] * oy + m[8] * oz;
    final moz = m[9] * ox + m[10] * oy + m[11] * oz;
    final tx = (m[0] + mox) / 20;
    final ty = -(m[1] + moy) / 20;
    final tz = -(m[2] + moz) / 20;
    // S * M * S
    final mesh = three.Mesh(
        geometry, _materials.of(piece.color.rgb, BrickLook.normal));
    mesh.matrixAutoUpdate = false;
    mesh.matrix.setValues(
      m[3], -m[4], -m[5], tx,
      -m[6], m[7], m[8], ty,
      -m[9], m[10], m[11], tz,
      0, 0, 0, 1,
    );
    mesh
      ..castShadow = true
      ..receiveShadow = true;
    return mesh;
  }

  /// 32: la placa 3811. 48: tres por tres placas de 16.
  void _buildBaseplate() {
    for (final plate in _baseplate) {
      plate.removeFromParent();
    }
    _baseplate.clear();
    final size = _controller.baseSize;
    final material = _materials.of(BrickPalette.green.rgb, BrickLook.normal);
    final centers = size == 32 ? [0.0] : [-16.0, 0.0, 16.0];
    for (final cx in centers) {
      for (final cz in centers) {
        final plate = three.Mesh(
          _parts.geometryById(size == 32 ? baseplatePart : baseplateTilePart)!,
          material,
        );
        // La placa mide 0.2 de alto; su cara superior queda en y = 0.
        plate.position.setValues(cx, -0.2, cz);
        plate.receiveShadow = true;
        plate.visible = !_belowFloor;
        _baseplate.add(plate);
        _scene.add(plate);
      }
    }
    _builtBaseSize = size;
    final range = size * 0.62;
    final shadowCam = _sun!.shadow!.camera as three.OrthographicCamera;
    shadowCam
      ..left = -range
      ..right = range
      ..top = range
      ..bottom = -range
      ..near = 1
      ..far = 100
      ..updateProjectionMatrix();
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
    final box = _controller.assembly.baseplate;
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
    final dx = _goal.x - p.x, dy = _goal.y - p.y, dz = _goal.z - p.z;
    final dyaw = _shortestAngle(_goalYaw - mesh.rotation.y);
    // En reposo no se toca la malla: con cientos de piezas ahorra trabajo
    // en cada cuadro.
    if (dx.abs() < 1e-4 && dy.abs() < 1e-4 && dz.abs() < 1e-4 && dyaw.abs() < 1e-4) {
      if (dx != 0 || dy != 0 || dz != 0 || dyaw != 0) _apply(_goal, _goalYaw);
      return;
    }
    mesh.position.setValues(p.x + dx * t, p.y + dy * t, p.z + dz * t);
    mesh.rotation.y += dyaw * t;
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
