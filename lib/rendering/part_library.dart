import 'dart:math' as math;

import 'package:three_js/three_js.dart' as three;

import '../domain/brick_catalog.dart';

/// Geometrias de las piezas, cargadas una vez desde los GLB de `assets/parts`.
///
/// Los GLB salen de la biblioteca oficial LDraw (`tools/ldraw2glb`).
/// Todas las piezas de un mismo tipo comparten la geometria.
///
/// Con `light` usa las mallas de `assets/parts_lo`: las mismas piezas con
/// primitivas LDraw de baja resolucion (menos de la mitad de triangulos).
final class PartLibrary {
  PartLibrary({this.light = false});

  final bool light;

  final Map<String, three.BufferGeometry> _geometries = {};

  final Map<String, Future<void>> _pending = {};

  three.BufferGeometry geometryOf(BrickType type) => _geometries[type.id]!;

  bool has(String id) => _geometries.containsKey(id);

  /// Carga solo las piezas que faltan. Las cargas en curso se comparten: pedir
  /// dos veces la misma pieza no descarga dos veces el GLB.
  ///
  /// `keepOrigin` lista las piezas cuya malla se ancla en el origen LDraw
  /// (plantas y animales) en vez de centrar su caja.
  Future<void> load(Iterable<String> partIds, {Set<String> keepOrigin = const {}}) {
    return Future.wait([
      for (final id in partIds.toSet())
        if (!_geometries.containsKey(id))
          _pending[id] ??= _loadOne(id, center: !keepOrigin.contains(id)),
    ]);
  }

  Future<void> _loadOne(String id, {required bool center}) async {
    try {
      _geometries[id] =
          await _loadGeometry('${light ? lightDir : fullDir}/$id.glb',
              center: center);
    } finally {
      _pending.remove(id);
    }
  }

  static const String fullDir = 'assets/parts';
  static const String lightDir = 'assets/parts_lo';

  three.BufferGeometry? geometryById(String id) => _geometries[id];

  /// Piezas cargadas en memoria.
  int get loadedCount => _geometries.length;

  /// Libera las geometrias que ya no usa la escena. Una pieza liberada se
  /// vuelve a cargar si se pide de nuevo.
  int release(Set<String> inUse) {
    final unused = [
      for (final id in _geometries.keys)
        if (!inUse.contains(id) && !_pending.containsKey(id)) id,
    ];
    for (final id in unused) {
      _geometries.remove(id)?.dispose();
    }
    return unused.length;
  }

  static Future<three.BufferGeometry> _loadGeometry(String asset,
      {required bool center}) async {
    final data = await three.GLTFLoader().fromAsset(asset);
    three.BufferGeometry? geometry;
    data!.scene.traverse((node) {
      if (node is three.Mesh && geometry == null) geometry = node.geometry;
    });
    return center ? _centerFootprint(geometry!) : geometry!;
  }

  /// Algunas piezas LDraw (pendientes) traen el origen corrido un stud.
  /// Se centra la huella en x/z para que todas compartan la convencion.
  static three.BufferGeometry _centerFootprint(three.BufferGeometry geometry) {
    geometry.computeBoundingBox();
    final box = geometry.boundingBox!;
    final cx = (box.min.x + box.max.x) / 2;
    final cz = (box.min.z + box.max.z) / 2;
    if (cx.abs() > 1e-3 || cz.abs() > 1e-3) geometry.translate(-cx, 0, -cz);
    return geometry;
  }
}

/// Estado visual de una pieza. Cada estado tiene su material.
/// `carried` es el aspecto del grupo tomado o seleccionado con un dedo: un
/// tinte azul fuerte que se distingue sobre cualquier color de pieza.
enum BrickLook { normal, hovered, dragging, invalid, carried, erase }

/// Materiales de plastico compartidos por color y estado.
///
/// Con `simple` usa Lambert (sin brillo especular): mas barato por pixel,
/// para equipos lentos.
final class PlasticMaterials {
  PlasticMaterials({bool simple = false}) {
    _simple = simple;
  }

  final Map<(int, BrickLook), three.Material> _cache = {};
  final Map<BrickLook, three.Material> _glass = {};
  three.Material? _vertexColored;
  bool _simple = false;

  bool get simple => _simple;

  set simple(bool value) {
    if (value == _simple) return;
    _simple = value;
    _cache.clear();
    _glass.clear();
    _vertexColored = null;
  }

  /// Material de los vidrios: blanco, con opacidad parcial y sin escribir
  /// profundidad, para que se vea lo que hay detras. El color de cada pieza
  /// llega por instancia. Se dibujan despues de los opacos.
  three.Material glass(BrickLook look) =>
      _glass.putIfAbsent(look, () => _createGlass(look));

  three.Material _createGlass(BrickLook look) {
    final map = <String, dynamic>{
      'color': _linear(0xFFFFFF),
      'emissive': _linear(_emissiveFor(look)),
      'transparent': true,
      'opacity': BrickPalette.glassOpacity,
      'depthWrite': false,
    };
    if (_simple) return three.MeshLambertMaterial.fromMap(map);
    return three.MeshPhongMaterial.fromMap({
      ...map,
      'shininess': 90.0,
      'specular': _linear(0x6A6A6A),
    });
  }

  /// Material blanco que toma el color de cada vertice: para fundir muchas
  /// piezas de colores distintos en una sola malla.
  three.Material vertexColored() => _vertexColored ??= _simple
      ? three.MeshLambertMaterial.fromMap({'vertexColors': true})
      : three.MeshPhongMaterial.fromMap({
          'vertexColors': true,
          'shininess': 55.0,
          'specular': _linear(0x4A4A4A),
        });

  three.Material of(int rgb, BrickLook look) =>
      _cache.putIfAbsent((rgb, look), () => _create(rgb, look));

  three.Material _create(int rgb, BrickLook look) {
    if (look == BrickLook.invalid) {
      return three.MeshPhongMaterial.fromMap({
        'color': _linear(0xE53935),
        'transparent': true,
        'opacity': 0.55,
        'depthWrite': false,
      });
    }
    if (_simple) {
      return three.MeshLambertMaterial.fromMap({
        'color': _linear(rgb),
        'emissive': _linear(_emissiveFor(look)),
      });
    }
    return three.MeshPhongMaterial.fromMap({
      'color': _linear(rgb),
      'shininess': 55.0,
      'specular': _linear(0x4A4A4A),
      'emissive': _linear(_emissiveFor(look)),
    });
  }

  static int _emissiveFor(BrickLook look) => switch (look) {
        BrickLook.hovered => 0x303030,
        BrickLook.dragging => 0x202020,
        BrickLook.carried => 0x1F4FBF,
        BrickLook.erase => 0xFF6B6B,
        _ => 0x000000,
      };

  /// Componentes lineales (0 a 1) de un color sRGB, para el color por instancia.
  static (double, double, double) linearComponents(int rgb) {
    final l = _linear(rgb);
    return (
      ((l >> 16) & 0xFF) / 255,
      ((l >> 8) & 0xFF) / 255,
      (l & 0xFF) / 255,
    );
  }

  /// three_js toma el hex como lineal y codifica la salida en sRGB.
  /// Sin esta conversion, los colores oficiales LDraw salen lavados.
  static int _linear(int rgb) =>
      _channel(rgb >> 16) << 16 | _channel(rgb >> 8) << 8 | _channel(rgb);

  static int _channel(int value) {
    final c = (value & 0xFF) / 255;
    final linear =
        c <= 0.04045 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
    return (linear * 255).round();
  }
}
