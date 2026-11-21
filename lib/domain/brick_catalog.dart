/// Celda local de la huella sin rotar: `i` a lo largo de x, `j` a lo largo de z.
typedef StudCell = (int, int);

enum BrickCategory {
  bricks('Ladrillos'),
  plates('Plates'),
  tiles('Tiles'),
  slopes('Pendientes'),
  round('Redondas');

  const BrickCategory(this.label);

  final String label;
}

/// Forma vista desde arriba. Solo la usa el icono del catalogo.
enum BrickShape { box, tile, slope, round }

/// Tipo de pieza del catalogo. El `id` es el numero de pieza LDraw.
final class BrickType {
  const BrickType({
    required this.id,
    required this.name,
    required this.width,
    required this.depth,
    required this.heightPlates,
    required this.category,
    this.shape = BrickShape.box,
    this.studCells,
  });

  final String id;
  final String name;

  /// Studs a lo largo de x sin rotar.
  final int width;

  /// Studs a lo largo de z sin rotar.
  final int depth;
  final int heightPlates;
  final BrickCategory category;
  final BrickShape shape;

  /// Celdas con stud arriba. Null = todas. Lista vacia = ninguna (tile).
  /// Se mide sobre la malla LDraw con `tools/ldraw2glb/analyze.mjs`.
  final List<StudCell>? studCells;

  String get meshAsset => 'assets/parts/$id.glb';

  List<StudCell> get topStuds =>
      studCells ?? [for (var i = 0; i < width; i++) for (var j = 0; j < depth; j++) (i, j)];
}

/// Color oficial LDraw (`LDConfig.ldr`).
final class BrickColor {
  const BrickColor(this.ldrawCode, this.name, this.rgb);

  final int ldrawCode;
  final String name;
  final int rgb;

  int get argb => 0xFF000000 | rgb;
}

/// Catalogo de piezas LDraw. Medidas y studs salen de `analyze.mjs`.
abstract final class BrickCatalog {
  static const brick2x2 = BrickType(
      id: '3003', name: 'Ladrillo 2x2', width: 2, depth: 2, heightPlates: 3,
      category: BrickCategory.bricks);
  static const brick2x4 = BrickType(
      id: '3001', name: 'Ladrillo 2x4', width: 4, depth: 2, heightPlates: 3,
      category: BrickCategory.bricks);
  static const brick1x2 = BrickType(
      id: '3004', name: 'Ladrillo 1x2', width: 2, depth: 1, heightPlates: 3,
      category: BrickCategory.bricks);

  static const List<BrickType> all = [
    // Ladrillos
    brick2x2,
    brick2x4,
    BrickType(id: '3002', name: 'Ladrillo 2x3', width: 3, depth: 2, heightPlates: 3, category: BrickCategory.bricks),
    BrickType(id: '2456', name: 'Ladrillo 2x6', width: 6, depth: 2, heightPlates: 3, category: BrickCategory.bricks),
    BrickType(id: '3007', name: 'Ladrillo 2x8', width: 8, depth: 2, heightPlates: 3, category: BrickCategory.bricks),
    BrickType(id: '3005', name: 'Ladrillo 1x1', width: 1, depth: 1, heightPlates: 3, category: BrickCategory.bricks),
    brick1x2,
    BrickType(id: '3622', name: 'Ladrillo 1x3', width: 3, depth: 1, heightPlates: 3, category: BrickCategory.bricks),
    BrickType(id: '3010', name: 'Ladrillo 1x4', width: 4, depth: 1, heightPlates: 3, category: BrickCategory.bricks),
    BrickType(id: '3009', name: 'Ladrillo 1x6', width: 6, depth: 1, heightPlates: 3, category: BrickCategory.bricks),
    BrickType(id: '3008', name: 'Ladrillo 1x8', width: 8, depth: 1, heightPlates: 3, category: BrickCategory.bricks),
    // Plates
    BrickType(id: '3024', name: 'Plate 1x1', width: 1, depth: 1, heightPlates: 1, category: BrickCategory.plates),
    BrickType(id: '3023', name: 'Plate 1x2', width: 2, depth: 1, heightPlates: 1, category: BrickCategory.plates),
    BrickType(id: '3623', name: 'Plate 1x3', width: 3, depth: 1, heightPlates: 1, category: BrickCategory.plates),
    BrickType(id: '3710', name: 'Plate 1x4', width: 4, depth: 1, heightPlates: 1, category: BrickCategory.plates),
    BrickType(id: '3666', name: 'Plate 1x6', width: 6, depth: 1, heightPlates: 1, category: BrickCategory.plates),
    BrickType(id: '3022', name: 'Plate 2x2', width: 2, depth: 2, heightPlates: 1, category: BrickCategory.plates),
    BrickType(id: '3021', name: 'Plate 2x3', width: 3, depth: 2, heightPlates: 1, category: BrickCategory.plates),
    BrickType(id: '3020', name: 'Plate 2x4', width: 4, depth: 2, heightPlates: 1, category: BrickCategory.plates),
    BrickType(id: '3795', name: 'Plate 2x6', width: 6, depth: 2, heightPlates: 1, category: BrickCategory.plates),
    BrickType(id: '3034', name: 'Plate 2x8', width: 8, depth: 2, heightPlates: 1, category: BrickCategory.plates),
    BrickType(id: '3031', name: 'Plate 4x4', width: 4, depth: 4, heightPlates: 1, category: BrickCategory.plates),
    BrickType(id: '3958', name: 'Plate 6x6', width: 6, depth: 6, heightPlates: 1, category: BrickCategory.plates),
    // Tiles: cara lisa, sin studs
    BrickType(id: '3070b', name: 'Tile 1x1', width: 1, depth: 1, heightPlates: 1, category: BrickCategory.tiles, shape: BrickShape.tile, studCells: []),
    BrickType(id: '3069b', name: 'Tile 1x2', width: 2, depth: 1, heightPlates: 1, category: BrickCategory.tiles, shape: BrickShape.tile, studCells: []),
    BrickType(id: '3068b', name: 'Tile 2x2', width: 2, depth: 2, heightPlates: 1, category: BrickCategory.tiles, shape: BrickShape.tile, studCells: []),
    // Pendientes: studs solo en la fila alta (j = 0, lado -z)
    BrickType(id: '3039', name: 'Pendiente 45 2x2', width: 2, depth: 2, heightPlates: 3, category: BrickCategory.slopes, shape: BrickShape.slope, studCells: [(0, 0), (1, 0)]),
    BrickType(id: '3040b', name: 'Pendiente 45 2x1', width: 1, depth: 2, heightPlates: 3, category: BrickCategory.slopes, shape: BrickShape.slope, studCells: [(0, 0)]),
    BrickType(id: '3298', name: 'Pendiente 33 3x2', width: 2, depth: 3, heightPlates: 3, category: BrickCategory.slopes, shape: BrickShape.slope, studCells: [(0, 0), (1, 0)]),
    BrickType(id: '3665', name: 'Pendiente invertida 2x1', width: 1, depth: 2, heightPlates: 3, category: BrickCategory.slopes, shape: BrickShape.slope, studCells: [(0, 0), (0, 1)]),
    // Redondas
    BrickType(id: '3062b', name: 'Ladrillo redondo 1x1', width: 1, depth: 1, heightPlates: 3, category: BrickCategory.round, shape: BrickShape.round),
    BrickType(id: '4073', name: 'Plate redondo 1x1', width: 1, depth: 1, heightPlates: 1, category: BrickCategory.round, shape: BrickShape.round),
  ];

  static BrickType byId(String id) => all.firstWhere((type) => type.id == id);

  static List<BrickType> inCategory(BrickCategory category) =>
      [for (final type in all) if (type.category == category) type];
}

abstract final class BrickPalette {
  static const red = BrickColor(4, 'Rojo', 0xB40000);
  static const blue = BrickColor(1, 'Azul', 0x1E5AA8);
  static const yellow = BrickColor(14, 'Amarillo', 0xFAC80A);
  static const green = BrickColor(2, 'Verde', 0x00852B);
  static const white = BrickColor(15, 'Blanco', 0xF4F4F4);
  static const black = BrickColor(0, 'Negro', 0x1B2A34);
  static const orange = BrickColor(25, 'Naranja', 0xD67923);
  static const grey = BrickColor(71, 'Gris claro', 0x969696);

  static const List<BrickColor> all = [
    red, blue, yellow, green, white, black, orange, grey,
  ];

  static BrickColor byCode(int code) =>
      all.firstWhere((color) => color.ldrawCode == code);
}
