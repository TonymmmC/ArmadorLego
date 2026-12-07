import 'brick_catalog.dart';

/// Busqueda de piezas por nombre, numero LDraw o medidas.
///
/// El indice se arma una vez. Ignora mayusculas y tildes, y trata "2x4",
/// "2×4" y "4x2" como la misma medida. Todas las palabras de la consulta
/// deben aparecer en la pieza.
final class PartSearch {
  PartSearch._(this._entries);

  /// Indice del catalogo completo, armado en el primer uso.
  static final PartSearch catalog = PartSearch.of(BrickCatalog.all);

  factory PartSearch.of(List<BrickType> types) => PartSearch._([
        for (final type in types)
          _Entry(type, normalize(type.name), type.id.toLowerCase()),
      ]);

  final List<_Entry> _entries;

  /// Minusculas, sin tildes, con `×` como `x` y espacios simples.
  static String normalize(String text) {
    final out = StringBuffer();
    for (final unit in text.toLowerCase().runes) {
      final char = String.fromCharCode(unit);
      out.write(_folded[char] ?? char);
    }
    return out
        .toString()
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAllMapped(
            RegExp(r'(\d) ?x ?(?=\d)'), (m) => '${m.group(1)}x')
        .trim();
  }

  static const _folded = {
    'á': 'a', 'à': 'a', 'ä': 'a', 'â': 'a',
    'é': 'e', 'è': 'e', 'ë': 'e', 'ê': 'e',
    'í': 'i', 'ì': 'i', 'ï': 'i', 'î': 'i',
    'ó': 'o', 'ò': 'o', 'ö': 'o', 'ô': 'o',
    'ú': 'u', 'ù': 'u', 'ü': 'u', 'û': 'u',
    'ñ': 'n', '×': 'x',
  };

  static final _measure = RegExp(r'^(\d+(?:\.\d+)?)x(\d+(?:\.\d+)?)$');

  /// Piezas que cumplen la consulta, en orden de catalogo. Primero las que
  /// tienen ese numero exacto. Consulta vacia: lista vacia.
  List<BrickType> search(String query) {
    final tokens = normalize(query).split(' ').where((t) => t.isNotEmpty);
    if (tokens.isEmpty) return const [];
    final wanted = [for (final token in tokens) _alternatives(token)];
    final exact = <BrickType>[];
    final rest = <BrickType>[];
    for (final entry in _entries) {
      final matches = wanted.every((options) => options.any(
          (option) => entry.name.contains(option) || entry.id.contains(option)));
      if (!matches) continue;
      (wanted.length == 1 && wanted.first.contains(entry.id) ? exact : rest)
          .add(entry.type);
    }
    return [...exact, ...rest];
  }

  /// La medida "2x4" tambien se busca como "4x2".
  static List<String> _alternatives(String token) {
    final match = _measure.firstMatch(token);
    if (match == null) return [token];
    return [token, '${match.group(2)}x${match.group(1)}'];
  }
}

final class _Entry {
  const _Entry(this.type, this.name, this.id);

  final BrickType type;
  final String name;
  final String id;
}
