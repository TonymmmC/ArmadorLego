import 'dart:math' as math;
import 'dart:typed_data';

import 'package:three_js/three_js.dart' as three;
import 'package:vector_math/vector_math_64.dart' as vm;

import '../application/assembly_controller.dart';
import '../domain/assembly.dart';
import '../domain/brick_catalog.dart';
import '../domain/fixed_piece.dart';
import '../domain/catalog_extra.dart';
import '../domain/ldraw_origins.dart';
import '../domain/grid.dart';
import '../domain/placed_brick.dart';
import 'base_ground.dart';
import 'fixed_batches.dart';
import 'instance_slots.dart';
import 'part_library.dart';
import 'render_governor.dart';

/// Resultado de un rayo desde la pantalla.
final class ScenePick {
  const ScenePick(this.point, {this.brickId});

  final vm.Vector3 point;

  /// Null cuando el rayo toco la placa base.
  final BrickId? brickId;
}

/// Lo que la interaccion necesita de la escena. Permite probar los gestos
/// sin motor 3D.
abstract interface class ScenePicker {
  /// Rayo desde la pantalla (coordenadas normalizadas) contra piezas y placa.
  ScenePick? pick(double ndcX, double ndcY, {Set<BrickId> ignore});

  /// Punto del plano `y = 0` bajo un punto de la pantalla, sin tocar las piezas.
  vm.Vector3? groundAt(double ndcX, double ndcY);

  /// Punto donde el ultimo rayo cruza el plano horizontal `y`.
  vm.Vector3? rayAtHeight(double y);

  /// True si la camara esta bajo el piso.
  bool get belowFloor;
}

/// Adaptador entre el estado del armador y three_js.
///
/// Es la unica clase que conoce el motor 3D. Cambiar de motor implica
/// reescribir esta capa, no el dominio ni la interaccion.
final class BrickScene implements ScenePicker {
  BrickScene(this._three, this._controller, this.governor);

  /// Decide cuando se dibuja y con que calidad.
  final RenderGovernor governor;

  static const double _followSharpness = 22;
  static const String baseplatePart = '3811';

  /// Placa de 16x16: nueve forman la base de 48x48 sin cargar un GLB de 8 MB.
  static const String baseplateTilePart = '3867';

  final three.ThreeJS _three;
  final AssemblyController _controller;
  late final PartLibrary _parts = PartLibrary(light: governor.lightGeometry);
  late final PlasticMaterials _materials =
      PlasticMaterials(simple: governor.simpleMaterials);
  final Map<BrickId, _BrickVisual> _visuals = {};
  final three.Raycaster _raycaster = three.Raycaster();
  final List<three.Mesh> _baseplate = [];
  three.DirectionalLight? _sun;
  three.DirectionalLight? _fill;
  three.HemisphereLight? _hemi;
  BaseSpec? _builtBase;
  final List<three.Mesh> _fixedMeshes = [];
  final List<_InstanceGroup> _fixedGroups = [];
  three.Mesh? _fixedMerged;

  /// Todas las piezas se dibujan por grupos de (tipo, aspecto): una llamada
  /// de dibujo por grupo, sin importar cuantas piezas tenga. La malla de cada
  /// pieza no entra a la escena: guarda la pose y sirve para apuntar.
  final InstanceSlots _slots = InstanceSlots();
  final Map<String, _InstanceGroup> _groups = {};

  /// Piezas que aun se acercan a su pose. Con la escena quieta esta vacio y
  /// el cuadro no recorre las piezas.
  final Set<_BrickVisual> _moving = {};

  /// Un dedo sostiene una pieza: el grupo tomado se eleva sobre su destino y
  /// una huella marca donde caera.
  bool get carrying => _carrying;
  set carrying(bool value) {
    if (value == _carrying) return;
    _carrying = value;
    sync();
  }

  bool _carrying = false;

  /// La ultima entrada fue un dedo: el grupo tomado o seleccionado se tine
  /// con un color fuerte en vez del resalte suave del mouse.
  bool get touchMode => _touchMode;
  set touchMode(bool value) {
    if (value == _touchMode) return;
    _touchMode = value;
    sync();
  }

  bool _touchMode = false;

  /// Modo Borrar: la pieza bajo el dedo o el cursor se marca en rojo.
  set erasing(bool value) {
    if (value == _erasing) return;
    _erasing = value;
    sync();
  }

  bool _erasing = false;

  /// Altura desde la que cae cada pieza al armar un ejemplo.
  static const double revealDrop = 5;

  /// Alto, en studs, al que flota el grupo tomado con un dedo.
  static const double carryLift = 0.8;
  _InstanceGroup? _footprint;

  /// Geometrias sin uso que se toleran antes de liberar memoria.
  static const int _spareParts = 8;
  int _fixedVersion = -1;

  three.Scene get _scene => _three.scene;
  three.Camera get _camera => _three.camera;

  Future<void> build() async {
    _three.scene = three.Scene();
    // La escena no se mueve: sin esto cada cuadro recalcula las matrices
    // de todas las piezas aunque esten quietas.
    _three.scene.matrixAutoUpdate = false;
    _three.camera = three.PerspectiveCamera(
        42, _three.width / _three.height, 0.1, 400);
    _addLights();
    if (_realBaseplate) {
      await _parts.load([_baseplatePartFor(_controller.base.width)]);
    }
    _three.renderer?.shadowMap.autoUpdate = false;
    applyQuality();
    sync();
  }

  GroundStyle get _groundStyle => BaseGround.styleFor(
      _controller.base.width, _controller.base.depth,
      light: governor.lightGeometry);

  /// La placa con studs en relieve solo existe cuadrada de 32 o 48. Las demas
  /// medidas llevan studs instanciados; en calidad Baja, studs pintados.
  bool get _realBaseplate => _groundStyle == GroundStyle.plates;

  three.Material? _flatGround;

  /// Material del suelo: verde liso, o con studs pintados en la version plana.
  three.Material _groundMaterial() {
    if (_groundStyle != GroundStyle.painted) {
      return _materials.of(_controller.base.color.rgb, BrickLook.normal);
    }
    return _flatGround ??= _buildFlatGround();
  }

  three.Material _buildFlatGround() {
    const stud = 16, cells = 8, side = stud * cells;
    final data = Uint8List(side * side * 4);
    final base = _controller.base.color;
    final r = (base.rgb >> 16) & 0xFF, g = (base.rgb >> 8) & 0xFF, b = base.rgb & 0xFF;
    for (var y = 0; y < side; y++) {
      for (var x = 0; x < side; x++) {
        final dx = (x % stud) + 0.5 - stud / 2, dy = (y % stud) + 0.5 - stud / 2;
        final d = math.sqrt(dx * dx + dy * dy);
        // Tope claro, borde oscuro y fondo liso: se lee como stud a distancia.
        final k = d < 4.6 ? 1.18 : (d < 6.2 ? 0.72 : 1.0);
        final i = (y * side + x) * 4;
        data[i] = (r * k).clamp(0, 255).round();
        data[i + 1] = (g * k).clamp(0, 255).round();
        data[i + 2] = (b * k).clamp(0, 255).round();
        data[i + 3] = 255;
      }
    }
    final texture = three.DataTexture(data, side, side, three.RGBAFormat,
        three.UnsignedByteType, null, three.RepeatWrapping, three.RepeatWrapping,
        three.LinearFilter, three.LinearMipmapLinearFilter, null, three.SRGBColorSpace);
    texture.generateMipmaps = true;
    texture.repeat.setValues(
        _controller.base.width / cells, _controller.base.depth / cells);
    texture.needsUpdate = true;
    final material = _materials.simple
        ? three.MeshLambertMaterial.fromMap({'map': texture})
        : three.MeshPhongMaterial.fromMap(
            {'map': texture, 'shininess': 20.0, 'specular': 0x222222});
    return material;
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
    if (_builtBase != _controller.base) {
      governor.markScene();
      final part = _baseplatePartFor(_controller.base.width);
      if (!_realBaseplate || _parts.has(part)) {
        _buildBaseplate();
      } else {
        _parts.load([part]).then((_) => sync(), onError: (_) {});
      }
    }
    _syncFixed();
    var changed = false;
    final alive = <BrickId>{};
    final highlighted = _highlightedIds();
    final dragged = _controller.draggedIds;
    final bricks = _controller.sceneBricks;
    _requestParts([for (final brick in bricks) brick.type]);
    for (final brick in bricks) {
      alive.add(brick.id);
      if (!_parts.has(brick.type.id)) continue;
      final created = !_visuals.containsKey(brick.id);
      final visual = _visualFor(brick);
      // Armado animado: la pieza nueva cae desde arriba hasta su lugar.
      if (created && _controller.revealing) visual.dropFrom(revealDrop);
      final lift = _carrying && dragged.contains(brick.id) ? carryLift : 0.0;
      final moved = visual.retarget(brick, _lookOf(brick, highlighted), lift);
      if (moved || created) {
        _place(visual);
        if (!visual.frozen) _moving.add(visual);
      }
      changed |= created || moved;
    }
    final gone = _visuals.keys.where((id) => !alive.contains(id)).toList();
    gone.forEach(_drop);
    if (changed || gone.isNotEmpty) governor.markScene();
    _syncFootprint(bricks);
    _trimParts(bricks);
  }

  /// Huella del destino exacto del grupo tomado: un rectangulo plano por
  /// pieza de la capa mas baja, sobre la superficie donde caera.
  void _syncFootprint(Iterable<PlacedBrick> bricks) {
    final drag = _controller.drag;
    final held = _carrying && drag != null
        ? [for (final b in bricks) if (drag.group.ids.contains(b.id)) b]
        : const <PlacedBrick>[];
    final group = _footprint;
    if (held.isEmpty) {
      if (group != null && group.mesh.count != 0) {
        group.count = 0;
        governor.markScene();
      }
      return;
    }
    final base = held.map((b) => b.origin.y).reduce(math.min);
    final footprint = _footprint ??= _InstanceGroup(
        _scene,
        three.BoxGeometry(1, 1, 1),
        three.MeshBasicMaterial.fromMap({
          'color': 0xFFFFFF,
          'transparent': true,
          'opacity': 0.85,
          'depthWrite': false,
        }),
        BrickLook.normal)
      ..mesh.castShadow = false
      ..mesh.receiveShadow = false;
    final color = (drag?.placement.isValid ?? false) ? 0x00E5FF : 0xFF1744;
    final matrix = three.Matrix4();
    var i = 0;
    for (final brick in held) {
      if (brick.origin.y != base) continue;
      final box = brick.bounds;
      footprint.ensure(i + 1);
      matrix.compose(
        three.Vector3((box.min.x + box.max.x) / 4,
            base * LegoUnits.plateHeight + 0.03, (box.min.z + box.max.z) / 4),
        three.Quaternion(),
        three.Vector3((box.max.x - box.min.x) / 2, 0.04,
            (box.max.z - box.min.z) / 2),
      );
      footprint.write(i, matrix, color);
      i++;
    }
    footprint.count = i;
    governor.markScene();
  }

  /// Libera las geometrias que ninguna pieza usa, cuando sobran varias.
  void _trimParts(Iterable<PlacedBrick> bricks) {
    if (_parts.loadedCount <= _spareParts) return;
    final inUse = <String>{
      baseplatePart,
      baseplateTilePart,
      for (final brick in bricks) brick.type.id,
      for (final piece in _controller.assembly.fixed)
        if (piece.type != null) piece.type!.id,
    };
    if (_parts.loadedCount - inUse.length <= _spareParts) return;
    _parts.release(inUse);
  }

  /// Deja la pieza en el grupo de su tipo y aspecto y escribe su pose y color.
  void _place(_BrickVisual visual) {
    final key = '${visual.type.id}|${visual.look.index}|${visual.glass ? 'v' : 'o'}';
    if (visual.groupKey != key) {
      if (visual.groupKey != null) _unslot(visual);
      final slot = _slots.add(visual.id, key);
      final group = _groups.putIfAbsent(
          key,
          () => _InstanceGroup(_scene, _parts.geometryOf(visual.type),
              _groupMaterial(visual.glass, visual.look), visual.look,
              glass: visual.glass));
      group.ensure(slot + 1);
      visual.groupKey = key;
      _write(visual);
      group.count = _slots.countOf(key);
    } else {
      _write(visual);
    }
  }

  three.Material _groupMaterial(bool glass, BrickLook look) =>
      glass && look != BrickLook.invalid
          ? _materials.glass(look)
          : _materials.of(0xFFFFFF, look);

  void _unslot(_BrickVisual visual) {
    final key = visual.groupKey;
    if (key == null) return;
    final slot = _slots.slotOf(visual.id);
    final move = _slots.remove(visual.id);
    visual.groupKey = null;
    final group = _groups[key];
    if (group == null || slot < 0) return;
    if (move != null) group.copy(move.from, move.to);
    final left = _slots.countOf(key);
    group.count = left;
    if (left == 0) {
      group.dispose();
      _groups.remove(key);
    }
  }

  /// Solo la pose: el color no cambia mientras la pieza se mueve.
  void _writeMatrix(_BrickVisual visual) {
    _groups[visual.groupKey]!
        .writeMatrix(_slots.slotOf(visual.id), visual.mesh.matrix);
  }

  void _write(_BrickVisual visual) {
    // La pieza invalida se pinta toda de rojo: el color propio no cuenta.
    final rgb = visual.look == BrickLook.invalid ? 0xFFFFFF : visual.rgb;
    _groups[visual.groupKey]!
        .write(_slots.slotOf(visual.id), visual.mesh.matrix, rgb);
  }

  /// Llamadas de dibujo y triangulos del ultimo cuadro, para `?fps=1`.
  (int calls, int triangles)? drawStats() {
    try {
      final info = (_three.renderer as dynamic).info;
      final render = info.render as Map;
      return ((render['calls'] as num).toInt(), (render['triangles'] as num).toInt());
    } catch (_) {
      return null;
    }
  }

  /// Aplica la calidad vigente: sombras, materiales y mapa de sombras. La
  /// densidad de pixeles la aplica el lienzo (`fitCanvas`).
  void applyQuality() {
    final renderer = _three.renderer;
    final sun = _sun;
    final size = governor.shadowMapSize;
    if (renderer != null) renderer.shadowMap.enabled = size > 0;
    if (sun != null) {
      sun.castShadow = size > 0;
      final shadow = sun.shadow!;
      if (size > 0 && shadow.mapSize.x != size) {
        shadow.mapSize.setValues(size.toDouble(), size.toDouble());
        shadow.map?.dispose();
        shadow.map = null;
      }
    }
    _materials.simple = governor.simpleMaterials;
    // Una luz menos por pixel en calidad baja.
    _fill?.visible = governor.fillLight;
    // Sin sombras ni brillo, el volumen sale del contraste entre la luz
    // direccional y la ambiente: mas sol y menos ambiente en calidad baja.
    final flat = governor.quality == RenderQuality.low;
    _hemi?.intensity = flat ? 0.45 : 0.75;
    _sun?.intensity = flat ? 1.75 : 1.25;
    _flatGround = null;
    final ground = _groundMaterial();
    for (final plate in _baseplate) {
      plate.receiveShadow = size > 0;
      plate.material = ground;
    }
    for (final group in _groups.values) {
      group.mesh.material = _groupMaterial(group.glass, group.look);
    }
    _fixedVersion = -1;
    governor.markScene();
    sync();
  }

  /// Llamar justo antes de dibujar: recalcula sombras solo si la escena cambio.
  void prepareFrame() {
    _three.renderer?.shadowMap.needsUpdate = governor.consumeSceneDirty();
  }

  void tick(double dt) {
    if (_moving.isEmpty) return;
    final t = 1 - math.exp(-_followSharpness * dt);
    for (final visual in _moving) {
      if (visual.follow(t)) _writeMatrix(visual);
    }
    _moving.removeWhere((visual) => visual.frozen);
    governor.markScene();
  }

  /// True si la camara esta bajo el piso: desde ahi no se coloca nada.
  @override
  bool get belowFloor => _belowFloor;
  bool _belowFloor = false;

  vm.Vector3? _lastEye;
  vm.Vector3? _lastTarget;

  void placeCamera(vm.Vector3 eye, vm.Vector3 target) {
    final last = _lastEye;
    final lastTarget = _lastTarget;
    if (last != null &&
        lastTarget != null &&
        (last - eye).length2 < 1e-10 &&
        (lastTarget - target).length2 < 1e-10) {
      return;
    }
    _lastEye = eye.clone();
    _lastTarget = target.clone();
    governor.markView();
    _belowFloor = eye.y < 0;
    _camera.position.setValues(eye.x, eye.y, eye.z);
    _camera.lookAt(three.Vector3(target.x, target.y, target.z));
    _camera.updateMatrixWorld(true);
  }

  @override
  vm.Vector3? groundAt(double ndcX, double ndcY) {
    _raycaster.setFromCamera(three.Vector2(ndcX, ndcY), _camera);
    return rayAtHeight(0);
  }

  /// Rayo contra las piezas fijas; si no toca ninguna, contra la placa base.
  @override
  ScenePick? pick(double ndcX, double ndcY, {Set<BrickId> ignore = const {}}) {
    _raycaster.setFromCamera(three.Vector2(ndcX, ndcY), _camera);
    // Descarte barato por caja: solo las piezas que el rayo cruza pasan al
    // trazado triangulo a triangulo.
    final ray = _raycaster.ray;
    final targets = <three.Mesh>[];
    for (final entry in _visuals.entries) {
      if (ignore.contains(entry.key)) continue;
      final visual = entry.value;
      if (!visual.crossedBy(ray.origin, ray.direction)) continue;
      // Sin dibujar aun, la matriz de mundo puede estar vieja.
      visual.mesh.updateMatrixWorld();
      targets.add(visual.mesh);
    }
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
  @override
  vm.Vector3? rayAtHeight(double y) {
    final ray = _raycaster.ray;
    if (ray.origin.y < 0) return null;
    if (ray.direction.y.abs() < 1e-6) return null;
    final t = (y - ray.origin.y) / ray.direction.y;
    if (t <= 0) return null;
    return _toVm(ray.origin) + _toVm(ray.direction) * t;
  }

  void _addLights() {
    final hemi = three.HemisphereLight(0xFFFFFF, 0x7D8590, 0.75);
    _hemi = hemi;
    _scene.add(hemi);
    final sun = three.DirectionalLight(0xFFFFFF, 1.25);
    sun.position.setValues(14, 30, 10);
    sun.castShadow = true;
    sun.shadow!.mapSize.setValues(1024, 1024);
    _sun = sun;
    _scene.add(sun);
    final fill = three.DirectionalLight(0xDDE6FF, 0.35);
    fill.position.setValues(-12, 8, -14);
    _fill = fill;
    _scene.add(fill);
  }

  /// Piezas fuera de la cuadricula: se redibujan solo si cambiaron.
  ///
  /// Se dibujan por lotes (ver [FixedBatches]): grupos instanciados por tipo,
  /// una malla fundida con las piezas poco repetidas y los vidrios al final.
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
    _clearFixed();
    final batches = FixedBatches.plan(assembly.fixed);
    for (final list in batches.instanced.values) {
      _addFixedGroup(list, glass: false);
    }
    if (batches.merged.isNotEmpty) _addFixedMerged(batches.merged);
    for (final piece in batches.boxes) {
      final mesh = _fixedBox(piece);
      _fixedMeshes.add(mesh);
      _scene.add(mesh);
    }
    for (final list in batches.glass.values) {
      _addFixedGroup(list, glass: true);
    }
    governor.markScene();
  }

  void _clearFixed() {
    for (final mesh in _fixedMeshes) {
      mesh.removeFromParent();
    }
    _fixedMeshes.clear();
    for (final group in _fixedGroups) {
      group.dispose();
    }
    _fixedGroups.clear();
    final merged = _fixedMerged;
    if (merged != null) {
      merged.removeFromParent();
      merged.geometry?.dispose();
      _fixedMerged = null;
    }
  }

  /// Un grupo instanciado con las piezas fijas de un mismo tipo.
  void _addFixedGroup(List<FixedPiece> pieces, {required bool glass}) {
    final group = _InstanceGroup(_scene, _parts.geometryOf(pieces.first.type!),
        _groupMaterial(glass, BrickLook.normal), BrickLook.normal,
        glass: glass)
      ..ensure(pieces.length);
    final matrix = three.Matrix4();
    for (var i = 0; i < pieces.length; i++) {
      final m = _fixedPose(pieces[i]);
      matrix.setValues(m[0], m[1], m[2], m[3], m[4], m[5], m[6], m[7], m[8],
          m[9], m[10], m[11], 0, 0, 0, 1);
      group.write(i, matrix, pieces[i].color.rgb);
    }
    group.count = pieces.length;
    _fixedGroups.add(group);
  }

  /// Una sola malla con todas las piezas dadas, ya en su pose y con el color
  /// por vertice: una llamada de dibujo sin importar cuantas piezas sean.
  void _addFixedMerged(List<FixedPiece> pieces) {
    var vertices = 0;
    for (final piece in pieces) {
      final g = _parts.geometryOf(piece.type!);
      final position = g.getAttributeFromString('position');
      vertices += (g.index?.count ?? position.count) as int;
    }
    final positions = Float32List(vertices * 3);
    final normals = Float32List(vertices * 3);
    final colors = Float32List(vertices * 3);
    var at = 0;
    for (final piece in pieces) {
      final g = _parts.geometryOf(piece.type!);
      final pos = g.getAttributeFromString('position');
      final nor = g.getAttributeFromString('normal');
      final index = g.index;
      final count = (index?.count ?? pos.count) as int;
      final m = _fixedPose(piece);
      final (r, gr, b) = PlasticMaterials.linearComponents(piece.color.rgb);
      for (var k = 0; k < count; k++) {
        final v = index == null ? k : index.getX(k)!.toInt();
        final x = pos.getX(v).toDouble();
        final y = pos.getY(v).toDouble();
        final z = pos.getZ(v).toDouble();
        positions[at * 3] = m[0] * x + m[1] * y + m[2] * z + m[3];
        positions[at * 3 + 1] = m[4] * x + m[5] * y + m[6] * z + m[7];
        positions[at * 3 + 2] = m[8] * x + m[9] * y + m[10] * z + m[11];
        if (nor != null) {
          final nx = nor.getX(v).toDouble();
          final ny = nor.getY(v).toDouble();
          final nz = nor.getZ(v).toDouble();
          normals[at * 3] = m[0] * nx + m[1] * ny + m[2] * nz;
          normals[at * 3 + 1] = m[4] * nx + m[5] * ny + m[6] * nz;
          normals[at * 3 + 2] = m[8] * nx + m[9] * ny + m[10] * nz;
        }
        colors[at * 3] = r;
        colors[at * 3 + 1] = gr;
        colors[at * 3 + 2] = b;
        at++;
      }
    }
    final geometry = three.BufferGeometry()
      ..setAttributeFromString(
          'position', three.Float32BufferAttribute.fromList(positions, 3))
      ..setAttributeFromString(
          'normal', three.Float32BufferAttribute.fromList(normals, 3))
      ..setAttributeFromString(
          'color', three.Float32BufferAttribute.fromList(colors, 3));
    final mesh = three.Mesh(geometry, _materials.vertexColored())
      ..matrixAutoUpdate = false
      ..castShadow = true
      ..receiveShadow = true
      ..frustumCulled = false;
    _fixedMerged = mesh;
    _scene.add(mesh);
  }

  /// Origen de la malla de la pieza en coordenadas LDraw de la pieza.
  (double, double, double) _fixedOrigin(FixedPiece piece) {
    final type = piece.type;
    if (type == null) return piece.boxCenter;
    final o = ldrawOrigins[type.id] ?? ldrawOriginsExtra[type.id];
    final bottom = o?.$3 ?? type.heightPlates * 8.0;
    return type.meshAtOrigin
        ? (0, bottom, 0)
        : (o?.$1 ?? 0, bottom, o?.$2 ?? 0);
  }

  /// Pose LDraw (LDU, y abajo) a mundo (studs, y arriba): el mundo es el
  /// LDraw girado 180 grados sobre x, igual que las mallas convertidas.
  /// Devuelve la matriz 3x4 por filas: S * M * S.
  List<double> _fixedPose(FixedPiece piece) {
    final (ox, oy, oz) = _fixedOrigin(piece);
    final m = piece.pose;
    // M * o
    final mox = m[3] * ox + m[4] * oy + m[5] * oz;
    final moy = m[6] * ox + m[7] * oy + m[8] * oz;
    final moz = m[9] * ox + m[10] * oy + m[11] * oz;
    return [
      m[3], -m[4], -m[5], (m[0] + mox) / 20,
      -m[6], m[7], m[8], -(m[1] + moy) / 20,
      -m[9], m[10], m[11], -(m[2] + moz) / 20,
    ];
  }

  /// Caja gris de una pieza que no esta en el catalogo.
  three.Mesh _fixedBox(FixedPiece piece) {
    final (w, h, d) = piece.boxSize!;
    final m = _fixedPose(piece);
    final mesh = three.Mesh(three.BoxGeometry(w / 20, h / 20, d / 20),
        _materials.of(piece.color.rgb, BrickLook.normal));
    mesh.matrixAutoUpdate = false;
    mesh.matrix.setValues(m[0], m[1], m[2], m[3], m[4], m[5], m[6], m[7],
        m[8], m[9], m[10], m[11], 0, 0, 0, 1);
    mesh
      ..castShadow = true
      ..receiveShadow = true;
    return mesh;
  }

  /// 32: la placa 3811. 48: tres por tres placas de 16.
  void _buildBaseplate() {
    for (final plate in _baseplate) {
      plate.removeFromParent();
      if (plate is three.InstancedMesh) plate.dispose();
    }
    _baseplate.clear();
    final spec = _controller.base;
    final size = _controller.baseSize;
    if (!_realBaseplate) {
      _flatGround = null;
      final plate = three.Mesh(
          three.BoxGeometry(spec.width.toDouble(), 0.2, spec.depth.toDouble()),
          _groundMaterial());
      plate.position.setValues(0, -0.1, 0);
      plate.receiveShadow = true;
      _baseplate.add(plate);
      _scene.add(plate);
      if (_groundStyle == GroundStyle.studs) _addReliefStuds(spec);
      _builtBase = spec;
      _fitShadowCamera(size);
      return;
    }
    final material = _materials.of(spec.color.rgb, BrickLook.normal);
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
          _baseplate.add(plate);
        _scene.add(plate);
      }
    }
    // Cara inferior simple: desde abajo la base se ve como una superficie
    // opaca, sin depender de las caras traseras del modelo.
    final underside = three.Mesh(
        three.PlaneGeometry(spec.width.toDouble(), spec.depth.toDouble()),
        material)
      ..rotation.x = math.pi / 2
      ..position.setValues(0, -0.2, 0);
    _baseplate.add(underside);
    _scene.add(underside);
    _builtBase = spec;
    _fitShadowCamera(size);
  }

  /// Un solo grupo instanciado con un stud por cada stud del piso: una
  /// llamada de dibujo sea cual sea la medida de la base.
  three.BufferGeometry? _studGeometry;

  void _addReliefStuds(BaseSpec spec) {
    final centers = BaseGround.studCenters(spec.width, spec.depth);
    final count = centers.length ~/ 2;
    final studs = three.InstancedMesh(
        _studGeometry ??=
            three.CylinderGeometry(0.3, 0.3, LegoUnits.studHeight, 8),
        _materials.of(spec.color.rgb, BrickLook.normal),
        count)
      ..frustumCulled = false
      ..matrixAutoUpdate = false
      ..receiveShadow = true;
    final matrix = three.Matrix4();
    for (var i = 0; i < count; i++) {
      matrix.identity();
      matrix.setPosition(
          centers[i * 2], LegoUnits.studHeight / 2, centers[i * 2 + 1]);
      studs.setMatrixAt(i, matrix);
    }
    studs.instanceMatrix!.needsUpdate = true;
    _baseplate.add(studs);
    _scene.add(studs);
  }

  void _fitShadowCamera(int size) {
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
        _materials.of(0xFFFFFF, BrickLook.normal));
    return _visuals[brick.id] = visual;
  }

  BrickLook _lookOf(PlacedBrick brick, Set<BrickId> highlighted) {
    final drag = _controller.drag;
    if (drag != null && _controller.draggedIds.contains(brick.id)) {
      if (!drag.placement.isValid) return BrickLook.invalid;
      return _touchMode ? BrickLook.carried : BrickLook.dragging;
    }
    if (!highlighted.contains(brick.id)) return BrickLook.normal;
    if (_erasing) return BrickLook.erase;
    return _touchMode ? BrickLook.carried : BrickLook.hovered;
  }

  /// Al pasar el mouse se resalta la pieza y lo que se levantaria con ella.
  Set<BrickId> _highlightedIds() {
    final hovered = _controller.hovered;
    if (hovered == null || _controller.drag != null) return const {};
    if (_controller.assembly.brickById(hovered) == null) return const {};
    return _controller.assembly.stackFrom(hovered);
  }

  void _drop(BrickId id) {
    final visual = _visuals.remove(id);
    if (visual == null) return;
    _moving.remove(visual);
    _unslot(visual);
  }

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
        id = brick.id,
        mesh = three.Mesh(geometry, material) {
    mesh
      ..castShadow = true
      ..receiveShadow = true
      ..userData['brickId'] = brick.id;
    geometry.boundingBox ?? geometry.computeBoundingBox();
    final box = geometry.boundingBox!;
    _minY = box.min.y;
    _maxY = box.max.y;
    // Radio en planta: vale para cualquier giro de la pieza.
    _radius = math.sqrt(math.max(
        math.max(box.min.x * box.min.x, box.max.x * box.max.x) +
            math.max(box.min.z * box.min.z, box.max.z * box.max.z),
        0));
    _goal.setFrom(worldPositionOf(brick));
    _goalYaw = yawOf(brick);
    _apply(_goal, _goalYaw);
    _freeze();
  }

  final BrickType type;
  final BrickId id;
  final three.Mesh mesh;
  final vm.Vector3 _goal = vm.Vector3.zero();
  double _goalYaw = 0;
  double _minY = 0, _maxY = 0, _radius = 0;

  /// Color de la pieza (sRGB) para el grupo de instancias.
  int rgb = 0;

  /// Vidrio: va a un grupo aparte, dibujado despues de los opacos.
  bool glass = false;
  BrickLook look = BrickLook.normal;

  /// Grupo de instancias que la dibuja ahora; null si ninguno.
  String? groupKey;

  /// Quieta: la matriz se fija y no hay nada que recomponer en cada cuadro.
  bool get frozen => _frozen;
  bool _frozen = false;

  /// Devuelve true si la pose, el color o el aspecto cambiaron.
  bool retarget(PlacedBrick brick, BrickLook newLook, [double lift = 0]) {
    final goal = worldPositionOf(brick)..y += lift;
    final yaw = yawOf(brick);
    final posed = (goal - _goal).length2 > 1e-10 || yaw != _goalYaw;
    final changed = posed ||
        newLook != look ||
        brick.color.rgb != rgb ||
        brick.color.transparent != glass;
    if (!changed) return false;
    if (posed) _frozen = false;
    rgb = brick.color.rgb;
    glass = brick.color.transparent;
    look = newLook;
    _goal.setFrom(goal);
    _goalYaw = yaw;
    return true;
  }

  /// Avanza hacia la pose objetivo. Devuelve true si la malla se movio.
  bool follow(double t) {
    final p = mesh.position;
    final dx = _goal.x - p.x, dy = _goal.y - p.y, dz = _goal.z - p.z;
    final dyaw = _shortestAngle(_goalYaw - mesh.rotation.y);
    // En reposo no se toca la malla: con cientos de piezas ahorra trabajo
    // en cada cuadro.
    if (dx.abs() < 1e-4 && dy.abs() < 1e-4 && dz.abs() < 1e-4 && dyaw.abs() < 1e-4) {
      if (dx != 0 || dy != 0 || dz != 0 || dyaw != 0) {
        _apply(_goal, _goalYaw);
        _freeze();
        return true;
      }
      if (!_frozen) {
        _freeze();
        return true;
      }
      return false;
    }
    _frozen = false;
    mesh.matrixAutoUpdate = true;
    mesh.position.setValues(p.x + dx * t, p.y + dy * t, p.z + dz * t);
    mesh.rotation.y += dyaw * t;
    // La malla no esta en la escena: nadie mas recompone su matriz.
    mesh.updateMatrix();
    return true;
  }

  /// Coloca la malla `height` por encima de su lugar; `follow` la baja.
  void dropFrom(double height) {
    _apply(_goal + vm.Vector3(0, height, 0), _goalYaw);
    mesh.matrixAutoUpdate = true;
    mesh.updateMatrix();
    _frozen = false;
  }

  void _freeze() {
    mesh.updateMatrix();
    mesh.matrixWorldNeedsUpdate = true;
    mesh.matrixAutoUpdate = false;
    _frozen = true;
  }

  void _apply(vm.Vector3 position, double yaw) {
    mesh.position.setValues(position.x, position.y, position.z);
    mesh.rotation.y = yaw;
  }

  /// Prueba rapida rayo-caja contra la caja de la pieza. Es conservadora:
  /// nunca descarta una pieza que el rayo toca.
  bool crossedBy(three.Vector3 origin, three.Vector3 direction) {
    final p = mesh.position;
    final lo = [p.x - _radius - 0.05, p.y + _minY - 0.05, p.z - _radius - 0.05];
    final hi = [p.x + _radius + 0.05, p.y + _maxY + 0.05, p.z + _radius + 0.05];
    final o = [origin.x, origin.y, origin.z];
    final d = [direction.x, direction.y, direction.z];
    var tMin = 0.0;
    var tMax = double.infinity;
    for (var i = 0; i < 3; i++) {
      if (d[i].abs() < 1e-12) {
        if (o[i] < lo[i] || o[i] > hi[i]) return false;
        continue;
      }
      var t1 = (lo[i] - o[i]) / d[i];
      var t2 = (hi[i] - o[i]) / d[i];
      if (t1 > t2) {
        final tmp = t1;
        t1 = t2;
        t2 = tmp;
      }
      if (t1 > tMin) tMin = t1;
      if (t2 < tMax) tMax = t2;
      if (tMin > tMax) return false;
    }
    return true;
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

/// Todas las piezas quietas de un tipo, dibujadas con una sola llamada.
final class _InstanceGroup {
  _InstanceGroup(
      this._scene, this._geometry, three.Material material, this.look,
      {this.glass = false})
      : _capacity = 16 {
    mesh = _create(material, _capacity);
    _scene.add(mesh);
  }

  /// Vidrio: se dibuja despues de los opacos.
  final bool glass;

  final three.Scene _scene;
  final three.BufferGeometry _geometry;
  final BrickLook look;
  int _capacity;
  late three.InstancedMesh mesh;

  set count(int value) {
    mesh.count = value;
    mesh.visible = value > 0;
    mesh.instanceMatrix!.needsUpdate = true;
    mesh.instanceColor!.needsUpdate = true;
  }

  three.InstancedMesh _create(three.Material material, int capacity) {
    final instanced = three.InstancedMesh(_geometry, material, capacity)
      ..instanceColor = three.InstancedBufferAttribute(
          Float32List(capacity * 3), 3, false)
      // El vidrio no hace sombra y se ordena despues de los opacos.
      ..castShadow = !glass
      ..receiveShadow = true
      ..renderOrder = glass ? 10 : 0
      // Sin esfera envolvente propia: el motor la tomaria de la geometria.
      ..frustumCulled = false
      ..matrixAutoUpdate = false;
    return instanced;
  }

  /// Garantiza espacio para `needed` piezas, duplicando la capacidad.
  void ensure(int needed) {
    if (needed <= _capacity) return;
    var capacity = _capacity;
    while (capacity < needed) {
      capacity *= 2;
    }
    final old = mesh;
    final next = _create(old.material!, capacity);
    next.instanceMatrix!.array.setRange(
        0, old.instanceMatrix!.array.length, old.instanceMatrix!.array);
    next.instanceColor!.array.setRange(
        0, old.instanceColor!.array.length, old.instanceColor!.array);
    next.count = old.count;
    old.removeFromParent();
    mesh = next;
    _capacity = capacity;
    _scene.add(mesh);
  }

  void writeMatrix(int slot, three.Matrix4 matrix) {
    mesh.setMatrixAt(slot, matrix);
    mesh.instanceMatrix!.needsUpdate = true;
  }

  void write(int slot, three.Matrix4 matrix, int rgb) {
    writeMatrix(slot, matrix);
    mesh.instanceColor!.needsUpdate = true;
    final (r, g, b) = PlasticMaterials.linearComponents(rgb);
    final color = mesh.instanceColor!.array;
    color[slot * 3] = r;
    color[slot * 3 + 1] = g;
    color[slot * 3 + 2] = b;
  }

  /// Copia los datos de la ranura `from` a la ranura `to`.
  void copy(int from, int to) {
    mesh.instanceMatrix!.needsUpdate = true;
    mesh.instanceColor!.needsUpdate = true;
    final m = mesh.instanceMatrix!.array;
    m.setRange(to * 16, to * 16 + 16, m, from * 16);
    final c = mesh.instanceColor!.array;
    c.setRange(to * 3, to * 3 + 3, c, from * 3);
  }

  void dispose() => mesh.removeFromParent();
}
