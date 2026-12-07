/// Medidas LEGO en unidades de mundo.
///
/// 1 unidad de mundo = 1 paso de stud = 20 LDU (unidad LDraw).
/// Un plate mide 8 LDU de alto y un ladrillo 24 LDU (3 plates).
abstract final class LegoUnits {
  static const double studPitch = 1.0;
  static const double plateHeight = 0.4;
  static const double studHeight = 0.2;
  static const int platesPerBrick = 3;

  /// El grid horizontal cuenta medios studs. Un stud puede caer en el centro
  /// de una celda (coordenadas impares) o en una esquina (pares), como el
  /// stud central de un cono 2x2 o el tubo de un ladrillo 2x2.
  static const int halfStudsPerStud = 2;
}

/// Punto del grid LEGO: `x` y `z` en medios studs, `y` en alturas de plate.
final class GridPos {
  const GridPos(this.x, this.y, this.z);

  static const GridPos zero = GridPos(0, 0, 0);

  final int x;
  final int y;
  final int z;

  GridPos operator +(GridPos other) =>
      GridPos(x + other.x, y + other.y, z + other.z);

  GridPos operator -(GridPos other) =>
      GridPos(x - other.x, y - other.y, z - other.z);

  GridPos withY(int newY) => GridPos(x, newY, z);

  @override
  bool operator ==(Object other) =>
      other is GridPos && other.x == x && other.y == y && other.z == z;

  @override
  int get hashCode => Object.hash(x, y, z);

  @override
  String toString() => 'GridPos($x, $y, $z)';
}

/// Caja alineada al grid. `min` incluido, `max` excluido.
final class GridBox {
  const GridBox(this.min, this.max);

  final GridPos min;
  final GridPos max;

  bool intersects(GridBox other) =>
      overlapsXZ(other) && min.y < other.max.y && other.min.y < max.y;

  /// True si `other` cabe entera dentro de esta caja.
  bool contains(GridBox other) =>
      min.x <= other.min.x &&
      min.y <= other.min.y &&
      min.z <= other.min.z &&
      other.max.x <= max.x &&
      other.max.y <= max.y &&
      other.max.z <= max.z;

  /// True si las huellas en planta se solapan, sin mirar la altura.
  bool overlapsXZ(GridBox other) =>
      min.x < other.max.x &&
      other.min.x < max.x &&
      min.z < other.max.z &&
      other.min.z < max.z;
}
