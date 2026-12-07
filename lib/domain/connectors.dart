import 'grid.dart';

/// Cara hacia la que apunta un conector. `up` es +y; `south` es +z.
enum Facing {
  up,
  down,
  east,
  west,
  south,
  north;

  Facing get opposite => switch (this) {
        up => down,
        down => up,
        east => west,
        west => east,
        south => north,
        north => south,
      };

  /// El mismo giro que el grid: (x, z) -> (-z, x), cuartos de vuelta.
  Facing rotated(int quarterTurns) {
    var facing = this;
    for (var i = 0; i < quarterTurns % 4; i++) {
      facing = switch (facing) {
        east => south,
        south => west,
        west => north,
        north => east,
        _ => facing,
      };
    }
    return facing;
  }
}

enum ConnectorKind {
  /// Saliente: stud.
  stud,

  /// Hueco que recibe un stud: base de la pieza.
  socket,
}

/// Punto de union de una pieza, en coordenadas de la construccion.
///
/// `position` va en medios studs (x, z) y plates (y). Un stud lateral queda
/// sobre el limite de la pieza; su y es la fila de plate que ocupa.
final class Connector {
  const Connector(this.kind, this.position, this.facing);

  final ConnectorKind kind;
  final GridPos position;
  final Facing facing;

  /// Dos conectores encajan si son de tipo opuesto, miran hacia lados
  /// opuestos y estan en el mismo punto.
  bool mates(Connector other) =>
      kind != other.kind &&
      facing == other.facing.opposite &&
      position == other.position;

  @override
  bool operator ==(Object other) =>
      other is Connector &&
      other.kind == kind &&
      other.facing == facing &&
      other.position == position;

  @override
  int get hashCode => Object.hash(kind, facing, position);

  @override
  String toString() => 'Connector($kind, $position, $facing)';
}

/// Stud en una cara lateral de una pieza, sin girar.
///
/// `cell` es la celda de la huella a la que pertenece; `row` la fila de
/// plate sobre la base; `facing` la cara (este = +x, sur = +z).
final class SideStud {
  const SideStud(this.cell, this.row, this.facing);

  final (int, int) cell;
  final int row;
  final Facing facing;
}
