import 'brick_catalog.dart';

/// Pieza que no sigue la cuadricula: llega de un modelo LDraw con una
/// posicion o una orientacion que el encaje no representa. Se dibuja tal
/// cual y no se puede mover ni encaja con otras.
///
/// La pose va en coordenadas LDraw (LDU, y hacia abajo): `x y z` y la
/// matriz `a b c d e f g h i` de la linea tipo 1. Una pieza sin `type` es
/// una caja gris de `boxSize` (ancho, alto, fondo en LDU).
final class FixedPiece {
  const FixedPiece({
    required this.color,
    required this.pose,
    this.type,
    this.boxSize,
    this.boxCenter = (0, 0, 0),
  })  : assert(pose.length == 12),
        assert(type != null || boxSize != null);

  final BrickType? type;
  final BrickColor color;
  final List<double> pose;
  final (double, double, double)? boxSize;

  /// Centro de la caja en coordenadas locales de la pieza, en LDU.
  final (double, double, double) boxCenter;

  bool get isBox => type == null;
}
