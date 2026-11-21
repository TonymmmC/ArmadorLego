/// Tipo de pieza del catalogo. El `id` es el numero de pieza LDraw.
final class BrickType {
  const BrickType({
    required this.id,
    required this.name,
    required this.width,
    required this.depth,
    required this.heightPlates,
  });

  final String id;
  final String name;

  /// Studs a lo largo de x sin rotar.
  final int width;

  /// Studs a lo largo de z sin rotar.
  final int depth;
  final int heightPlates;

  String get meshAsset => 'assets/parts/$id.glb';
}

/// Color oficial LDraw (`LDConfig.ldr`).
final class BrickColor {
  const BrickColor(this.ldrawCode, this.name, this.rgb);

  final int ldrawCode;
  final String name;
  final int rgb;

  int get argb => 0xFF000000 | rgb;
}

abstract final class BrickCatalog {
  static const brick1x1 = BrickType(
    id: '3005', name: 'Ladrillo 1x1', width: 1, depth: 1, heightPlates: 3);
  static const brick1x2 = BrickType(
    id: '3004', name: 'Ladrillo 1x2', width: 2, depth: 1, heightPlates: 3);
  static const brick2x2 = BrickType(
    id: '3003', name: 'Ladrillo 2x2', width: 2, depth: 2, heightPlates: 3);
  static const brick2x4 = BrickType(
    id: '3001', name: 'Ladrillo 2x4', width: 4, depth: 2, heightPlates: 3);
  static const plate2x2 = BrickType(
    id: '3022', name: 'Plate 2x2', width: 2, depth: 2, heightPlates: 1);
  static const plate2x4 = BrickType(
    id: '3020', name: 'Plate 2x4', width: 4, depth: 2, heightPlates: 1);

  static const List<BrickType> all = [
    brick2x2, brick2x4, brick1x2, brick1x1, plate2x2, plate2x4,
  ];

  static BrickType byId(String id) => all.firstWhere((type) => type.id == id);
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
