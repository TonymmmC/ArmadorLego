import 'brick_catalog.dart';
import 'placed_brick.dart';

/// Linea de la lista de piezas: cuantas piezas de un tipo y color hay.
final class PartsLine {
  const PartsLine({required this.type, required this.color, required this.count});

  final BrickType type;
  final BrickColor color;
  final int count;
}

/// Agrupa las piezas por tipo del catalogo y color.
///
/// Orden: cantidad descendente. A igual cantidad, orden del catalogo y luego
/// codigo de color, para que la lista no salte entre cambios.
List<PartsLine> countParts(Iterable<PlacedBrick> bricks) {
  final counts = <(String, int), int>{};
  final samples = <(String, int), PlacedBrick>{};
  for (final brick in bricks) {
    final key = (brick.type.id, brick.color.ldrawCode);
    counts[key] = (counts[key] ?? 0) + 1;
    samples.putIfAbsent(key, () => brick);
  }
  final order = {
    for (var i = 0; i < BrickCatalog.all.length; i++) BrickCatalog.all[i].id: i,
  };
  int rank(PartsLine line) => order[line.type.id] ?? BrickCatalog.all.length;
  final lines = [
    for (final entry in counts.entries)
      PartsLine(
        type: samples[entry.key]!.type,
        color: samples[entry.key]!.color,
        count: entry.value,
      ),
  ];
  lines.sort((a, b) {
    final byCount = b.count.compareTo(a.count);
    if (byCount != 0) return byCount;
    final byType = rank(a).compareTo(rank(b));
    if (byType != 0) return byType;
    return a.color.ldrawCode.compareTo(b.color.ldrawCode);
  });
  return lines;
}
