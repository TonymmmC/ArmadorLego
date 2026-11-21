import 'package:three_js/three_js.dart' as three;

import '../domain/brick_catalog.dart';

/// Geometrias de las piezas, cargadas una vez desde los GLB de `assets/parts`.
///
/// Los GLB salen de la biblioteca oficial LDraw (`tools/ldraw2glb`).
/// Todas las piezas de un mismo tipo comparten la geometria.
final class PartLibrary {
  final Map<String, three.BufferGeometry> _geometries = {};

  three.BufferGeometry geometryOf(BrickType type) => _geometries[type.id]!;

  Future<void> load(Iterable<String> partIds) async {
    for (final id in partIds) {
      _geometries[id] = await _loadGeometry('assets/parts/$id.glb');
    }
  }

  three.BufferGeometry? geometryById(String id) => _geometries[id];

  static Future<three.BufferGeometry> _loadGeometry(String asset) async {
    final data = await three.GLTFLoader().fromAsset(asset);
    three.BufferGeometry? geometry;
    data!.scene.traverse((node) {
      if (node is three.Mesh && geometry == null) geometry = node.geometry;
    });
    return geometry!;
  }
}

/// Estado visual de una pieza. Cada estado tiene su material.
enum BrickLook { normal, hovered, dragging, invalid }

/// Materiales de plastico compartidos por color y estado.
final class PlasticMaterials {
  final Map<(int, BrickLook), three.Material> _cache = {};

  three.Material of(int rgb, BrickLook look) =>
      _cache.putIfAbsent((rgb, look), () => _create(rgb, look));

  static three.Material _create(int rgb, BrickLook look) {
    if (look == BrickLook.invalid) {
      return three.MeshPhongMaterial.fromMap({
        'color': 0xE53935,
        'transparent': true,
        'opacity': 0.55,
        'depthWrite': false,
      });
    }
    return three.MeshPhongMaterial.fromMap({
      'color': rgb,
      'shininess': 90.0,
      'specular': 0x3A3A3A,
      'emissive': _emissiveFor(look),
    });
  }

  static int _emissiveFor(BrickLook look) => switch (look) {
        BrickLook.hovered => 0x2A2A2A,
        BrickLook.dragging => 0x1C1C1C,
        _ => 0x000000,
      };
}
