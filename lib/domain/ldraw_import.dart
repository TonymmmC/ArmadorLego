import 'dart:math' as math;

import 'assembly.dart';
import 'brick_catalog.dart';
import 'fixed_piece.dart';
import 'grid.dart';
import 'ldraw_colors.dart';
import 'catalog_extra.dart';
import 'ldraw_origins.dart';
import 'ldraw_part_sizes.dart';
import 'placed_brick.dart';

/// Archivo LDraw que no se puede leer.
final class LdrawFormatException implements Exception {
  const LdrawFormatException(this.message);

  final String message;

  @override
  String toString() => 'LdrawFormatException: $message';
}

/// Una pieza del modelo ya sin submodelos: pose absoluta en LDU.
final class LdrawPart {
  const LdrawPart(this.id, this.color, this.pose);

  /// Numero de pieza en minusculas, sin `.dat`.
  final String id;

  /// Codigo LDraw con el color heredado ya resuelto.
  final int color;

  /// `x y z a b c d e f g h i` de la linea tipo 1.
  final List<double> pose;
}

/// Lee `.ldr` y `.mpd` y los aplana: cada submodelo se expande multiplicando
/// matrices y el color 16 se hereda del padre.
abstract final class LdrawParser {
  static const int maxParts = 4000;
  static const int _maxDepth = 24;

  /// Color por defecto de una pieza sin padre que lo defina.
  static const int defaultColor = 71;

  static List<LdrawPart> flatten(String source) {
    final files = _split(source);
    if (files.isEmpty) throw const LdrawFormatException('Archivo no válido');
    final parts = <LdrawPart>[];
    _expand(files, files.keys.first, const [1, 0, 0, 0, 1, 0, 0, 0, 1],
        const [0, 0, 0], defaultColor, 0, parts);
    return parts;
  }

  /// Un `.ldr` es un solo archivo; un `.mpd` trae bloques `0 FILE nombre`.
  /// El primero es el modelo principal.
  static Map<String, List<List<String>>> _split(String source) {
    final files = <String, List<List<String>>>{};
    var current = 'main';
    var started = false;
    for (final raw in source.split(RegExp(r'\r?\n'))) {
      final line = raw.trim();
      if (line.isEmpty) continue;
      final tokens = line.split(RegExp(r'\s+'));
      if (tokens[0] == '0' &&
          tokens.length > 2 &&
          tokens[1].toUpperCase() == 'FILE') {
        current = _normalize(tokens.sublist(2).join(' '));
        files.putIfAbsent(current, () => []);
        started = true;
        continue;
      }
      if (tokens[0] == '0' &&
          tokens.length > 1 &&
          tokens[1].toUpperCase() == 'NOFILE') {
        started = true;
        current = '';
        continue;
      }
      if (tokens[0] != '1') continue;
      if (current.isEmpty) continue;
      files.putIfAbsent(current, () => []).add(tokens);
      started = true;
    }
    if (!started) return {};
    files.removeWhere((_, lines) => lines.isEmpty);
    return files;
  }

  static String _normalize(String name) =>
      name.trim().toLowerCase().replaceAll('\\', '/');

  static void _expand(
    Map<String, List<List<String>>> files,
    String name,
    List<double> rot,
    List<double> pos,
    int inherited,
    int depth,
    List<LdrawPart> out,
  ) {
    if (depth > _maxDepth) {
      throw const LdrawFormatException('Submodelos demasiado anidados');
    }
    for (final tokens in files[name]!) {
      if (tokens.length < 15) continue;
      final n = [for (var i = 2; i < 14; i++) double.tryParse(tokens[i])];
      if (n.any((v) => v == null)) continue;
      final v = [for (final x in n) x!];
      final colorCode = int.tryParse(tokens[1]) ?? 16;
      final color = (colorCode == 16 || colorCode == 24) ? inherited : colorCode;
      final ref = _normalize(tokens.sublist(14).join(' '));
      // t = R * t_hijo + t_padre; R = R_padre * R_hijo.
      final childRot = v.sublist(3, 12);
      final childPos = v.sublist(0, 3);
      final worldRot = _mul(rot, childRot);
      final worldPos = [
        for (var r = 0; r < 3; r++)
          rot[r * 3] * childPos[0] +
              rot[r * 3 + 1] * childPos[1] +
              rot[r * 3 + 2] * childPos[2] +
              pos[r],
      ];
      if (files.containsKey(ref)) {
        _expand(files, ref, worldRot, worldPos, color, depth + 1, out);
        continue;
      }
      // Primitivas y subpartes de la biblioteca no son piezas del modelo.
      if (ref.contains('/')) continue;
      if (!ref.endsWith('.dat')) continue;
      if (out.length >= maxParts) {
        throw const LdrawFormatException('Demasiadas piezas');
      }
      out.add(LdrawPart(
        ref.substring(0, ref.length - 4),
        color,
        [...worldPos, ...worldRot],
      ));
    }
  }

  static List<double> _mul(List<double> a, List<double> b) => [
        for (var r = 0; r < 3; r++)
          for (var c = 0; c < 3; c++)
            a[r * 3] * b[c] + a[r * 3 + 1] * b[3 + c] + a[r * 3 + 2] * b[6 + c],
      ];
}

/// Resultado de llevar un modelo LDraw a la cuadricula.
final class LdrawImport {
  const LdrawImport({
    required this.bricks,
    required this.fixed,
    required this.baseSize,
    required this.total,
    required this.placeholders,
  });

  /// Piezas del catalogo que cayeron en la cuadricula.
  final List<PlacedBrick> bricks;

  /// Piezas dibujadas fuera de la cuadricula: del catalogo con otra
  /// orientacion o posicion, y cajas grises.
  final List<FixedPiece> fixed;
  final int baseSize;

  /// Piezas leidas del archivo.
  final int total;

  /// Piezas que no estan en el catalogo y se dibujan como caja gris.
  final int placeholders;
}

/// Convierte un modelo LDraw en piezas del catalogo.
///
/// Reglas: -Y es arriba, 20 LDU = 1 stud, 8 LDU = 1 plate. Una pieza cae en
/// la cuadricula si solo gira sobre el eje vertical en cuartos de vuelta y
/// su caja queda en medios studs y plates enteros. Si no, queda como pieza
/// fija. El modelo se centra en la placa y su fondo se apoya en y = 0.
abstract final class LdrawImporter {
  /// Variantes de LDraw que apuntan a la misma pieza del catalogo.
  static const Map<String, String> aliases = {
    '3040': '3040b',
    '3040a': '3040b',
    '3070': '3070b',
    '3070a': '3070b',
    '3069': '3069b',
    '3069a': '3069b',
    '3068': '3068b',
    '3068a': '3068b',
    '3062': '3062b',
    '3062a': '3062b',
    '3245': '3245a',
    '3245b': '3245a',
    '3245c': '3245a',
    '3829': '3829c01',
    '3023b': '3023',
    '3660b': '3660',
    '4032a': '4032',
    '3942c': '3942',
    '4865b': '4865a',
    '98138p0y': '98138',
  };

  static const double _gridTolerance = 0.08;

  static LdrawImport import(String source) {
    final parts = LdrawParser.flatten(source);
    if (parts.isEmpty) throw const LdrawFormatException('Modelo vacío');
    final resolved = [for (final p in parts) _resolve(p)];

    // Centro del modelo en studs, en el plano. Se reparte con medios studs
    // pares para no alterar la paridad de las piezas.
    var minX = double.infinity, maxX = -double.infinity;
    var minZ = double.infinity, maxZ = -double.infinity;
    var maxBottom = -double.infinity;
    for (final r in resolved) {
      final c = r.center;
      minX = math.min(minX, c.$1);
      maxX = math.max(maxX, c.$1);
      minZ = math.min(minZ, c.$3);
      maxZ = math.max(maxZ, c.$3);
      maxBottom = math.max(maxBottom, r.bottomLdu);
    }
    final shiftX = -((minX + maxX) / 2 / 20).round() * 20.0;
    final shiftZ = -((minZ + maxZ) / 2 / 20).round() * 20.0;
    // Apoya el fondo en y = 0: el LDU mas bajo (y mayor) pasa a 0.
    final shiftY = -(maxBottom / 8).round() * 8.0;

    final raw = <_Resolved>[
      for (final r in resolved) r.shifted(shiftX, shiftY, shiftZ),
    ];
    var extent = 0;
    for (final r in raw) {
      extent = math.max(extent, r.maxExtentHalfStuds);
    }
    final baseSize = extent <= 32 ? 32 : 48;
    final base = BasePlates.box(baseSize);

    final bricks = <PlacedBrick>[];
    final fixed = <FixedPiece>[];
    var placeholders = 0;
    for (final r in raw) {
      final brick = r.toBrick(bricks.length + 1);
      if (brick != null && _inside(brick, base)) {
        bricks.add(brick);
        continue;
      }
      if (r.type == null) placeholders++;
      fixed.add(r.toFixed());
    }
    return LdrawImport(
      bricks: bricks,
      fixed: fixed,
      baseSize: baseSize,
      total: parts.length,
      placeholders: placeholders,
    );
  }

  static bool _inside(PlacedBrick brick, GridBox base) {
    final b = brick.bounds;
    return b.min.y >= 0 &&
        b.min.x >= base.min.x &&
        b.max.x <= base.max.x &&
        b.min.z >= base.min.z &&
        b.max.z <= base.max.z;
  }

  static _Resolved _resolve(LdrawPart part) {
    final id = aliases[part.id] ?? part.id;
    final type =
        BrickCatalog.all.where((t) => t.id == id).firstOrNull;
    return _Resolved(
      id: id,
      type: type,
      color: colorFor(part.color),
      pose: part.pose,
    );
  }

  /// Codigos LDraw de color transparente.
  static const Set<int> _glassCodes = {
    33, 34, 35, 36, 37, 38, 39, 40, 41, 42, 43, 44, 45, 46, 47, 52, 54, 57,
  };

  /// Color mas cercano de la paleta del catalogo.
  static BrickColor colorFor(int code) {
    for (final c in BrickPalette.every) {
      if (c.ldrawCode == code) return c;
    }
    // Un vidrio de otro tinte va al transparente mas parecido.
    final glass = _glassCodes.contains(code);
    final int rgb;
    if (code >= 0x2000000) {
      rgb = code & 0xFFFFFF;
    } else {
      rgb = ldrawColorRgb[code] ?? BrickPalette.grey.rgb;
    }
    BrickColor best = glass ? BrickPalette.transClear : BrickPalette.grey;
    var bestDistance = double.infinity;
    for (final c in glass ? BrickPalette.transparent : BrickPalette.all) {
      final dr = ((c.rgb >> 16) & 0xFF) - ((rgb >> 16) & 0xFF);
      final dg = ((c.rgb >> 8) & 0xFF) - ((rgb >> 8) & 0xFF);
      final db = (c.rgb & 0xFF) - (rgb & 0xFF);
      final d = (dr * dr + dg * dg + db * db).toDouble();
      if (d < bestDistance) {
        bestDistance = d;
        best = c;
      }
    }
    return best;
  }
}

/// Una pieza del modelo con su pose, antes de decidir si va a la cuadricula.
final class _Resolved {
  const _Resolved({
    required this.id,
    required this.type,
    required this.color,
    required this.pose,
  });

  final String id;
  final BrickType? type;
  final BrickColor color;
  final List<double> pose;

  double get _a => pose[3];
  double get _c => pose[5];
  double get _g => pose[9];
  double get _i => pose[11];

  /// Desplazamiento del origen LDraw al centro de la huella, en LDU locales.
  (double, double, double) get _origin {
    final t = type;
    if (t == null) return (0, 0, 0);
    final o = ldrawOrigins[t.id] ?? ldrawOriginsExtra[t.id];
    if (o == null) return (0, 0, t.heightPlates * 8.0);
    return t.meshAtOrigin ? (0, 0, o.$3) : o;
  }

  /// Centro de la huella en LDU del mundo LDraw: (x, y del fondo, z).
  (double, double, double) get center {
    final (cx, cz, yb) = _origin;
    return (
      pose[0] + _a * cx + _c * cz,
      pose[1] + yb,
      pose[2] + _g * cx + _i * cz,
    );
  }

  /// Fondo de la pieza, en LDU hacia abajo.
  double get bottomLdu => type == null ? pose[1] + _boxHeight : pose[1] + _origin.$3;

  double get _boxHeight => ldrawPartSizes[id]?.$2 ?? 24;

  /// Mayor distancia a la placa, en medios studs, contando la huella.
  int get maxExtentHalfStuds {
    final (x, _, z) = center;
    final t = type;
    final span = t == null ? 1.0 : math.max(t.width, t.depth).toDouble();
    return (math.max(x.abs(), z.abs()) / 10 + span).ceil();
  }

  _Resolved shifted(double dx, double dy, double dz) => _Resolved(
        id: id,
        type: type,
        color: color,
        pose: [pose[0] + dx, pose[1] + dy, pose[2] + dz, ...pose.sublist(3)],
      );

  /// Cuartos de vuelta si la matriz solo gira sobre el eje vertical; null si
  /// no (inclinada, boca abajo o espejada).
  int? get _turns {
    const tol = 0.02;
    bool near(double v, double target) => (v - target).abs() < tol;
    // e = 1 (el eje y se conserva) y b, d, f, h = 0.
    final b = pose[4], d = pose[6], e = pose[7], f = pose[8], h = pose[10];
    if (!near(e, 1) || !near(b, 0) || !near(d, 0) || !near(f, 0) || !near(h, 0)) {
      return null;
    }
    final a = _a, c = _c, g = _g, i = _i;
    if (near(a, 1) && near(c, 0) && near(g, 0) && near(i, 1)) return 0;
    if (near(a, 0) && near(c, 1) && near(g, -1) && near(i, 0)) return 1;
    if (near(a, -1) && near(c, 0) && near(g, 0) && near(i, -1)) return 2;
    if (near(a, 0) && near(c, -1) && near(g, 1) && near(i, 0)) return 3;
    return null;
  }

  /// La pieza en la cuadricula, o null si su pose no cae en ella.
  PlacedBrick? toBrick(int id) {
    final t = type;
    final turns = _turns;
    if (t == null || t.freeform || turns == null) return null;
    final (cx, cz, yb) = _origin;
    final worldX = pose[0] + _a * cx + _c * cz;
    // LDraw z crece hacia el observador; el mundo de la app usa -z.
    final worldZ = -(pose[2] + _g * cx + _i * cz);
    final spanX = turns.isEven ? t.width : t.depth;
    final spanZ = turns.isEven ? t.depth : t.width;
    final halfX = (worldX / 20 - spanX / 2) * 2;
    final halfZ = (worldZ / 20 - spanZ / 2) * 2;
    final level = -(pose[1] + yb) / 8;
    bool onGrid(double v) => (v - v.roundToDouble()).abs() < LdrawImporter._gridTolerance;
    if (!onGrid(halfX) || !onGrid(halfZ) || !onGrid(level)) return null;
    return PlacedBrick(
      id: id,
      type: t,
      color: color,
      origin: GridPos(halfX.round(), level.round(), halfZ.round()),
      quarterTurns: turns,
    );
  }

  FixedPiece toFixed() {
    final t = type;
    if (t != null) return FixedPiece(type: t, color: color, pose: pose);
    final (w, h, d, cx, cz) = ldrawPartSizes[id] ?? (20.0, 24.0, 20.0, 0.0, 0.0);
    return FixedPiece(
      color: BrickPalette.grey,
      pose: pose,
      boxSize: (w, h, d),
      boxCenter: (cx, h / 2, cz),
    );
  }
}
