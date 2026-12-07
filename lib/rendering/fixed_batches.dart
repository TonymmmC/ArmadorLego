import '../domain/fixed_piece.dart';

/// Como se dibujan las piezas fijas con pocas llamadas de dibujo.
///
/// Un tipo con varias piezas va en un grupo instanciado (una llamada, matriz
/// por pieza). Los tipos con pocas piezas se funden en una sola malla con
/// color por vertice. Los vidrios van en grupos aparte, dibujados al final.
/// Las cajas grises (sin tipo) se dibujan sueltas.
final class FixedBatches {
  const FixedBatches({
    required this.instanced,
    required this.glass,
    required this.merged,
    required this.boxes,
  });

  /// Tipo opaco -> piezas del grupo.
  final Map<String, List<FixedPiece>> instanced;

  /// Tipo transparente -> piezas del grupo.
  final Map<String, List<FixedPiece>> glass;

  /// Piezas opacas de tipos poco repetidos, en una sola malla.
  final List<FixedPiece> merged;

  /// Cajas grises: una malla cada una.
  final List<FixedPiece> boxes;

  /// Piezas de un tipo desde las que conviene instanciar.
  static const int minInstances = 3;

  /// Tope de grupos instanciados opacos.
  static const int maxInstancedTypes = 48;

  /// Llamadas de dibujo que piden las piezas fijas.
  int get drawCalls =>
      instanced.length + glass.length + (merged.isEmpty ? 0 : 1) + boxes.length;

  static FixedBatches plan(Iterable<FixedPiece> pieces) {
    final opaque = <String, List<FixedPiece>>{};
    final glass = <String, List<FixedPiece>>{};
    final boxes = <FixedPiece>[];
    for (final piece in pieces) {
      final type = piece.type;
      if (type == null) {
        boxes.add(piece);
      } else if (piece.color.transparent) {
        glass.putIfAbsent(type.id, () => []).add(piece);
      } else {
        opaque.putIfAbsent(type.id, () => []).add(piece);
      }
    }
    final ranked = opaque.keys.toList()
      ..sort((a, b) {
        final byCount = opaque[b]!.length.compareTo(opaque[a]!.length);
        return byCount != 0 ? byCount : a.compareTo(b);
      });
    final instanced = <String, List<FixedPiece>>{};
    final merged = <FixedPiece>[];
    for (final id in ranked) {
      final list = opaque[id]!;
      if (list.length >= minInstances && instanced.length < maxInstancedTypes) {
        instanced[id] = list;
      } else {
        merged.addAll(list);
      }
    }
    return FixedBatches(
        instanced: instanced, glass: glass, merged: merged, boxes: boxes);
  }
}
