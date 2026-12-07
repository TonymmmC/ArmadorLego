import 'dart:convert';

import 'assembly.dart';
import 'brick_catalog.dart';
import 'fixed_piece.dart';
import 'grid.dart';
import 'placed_brick.dart';

/// Construccion que no se puede leer o no es valida. `message` es corto y
/// apto para mostrar tal cual.
final class BuildFormatException implements Exception {
  const BuildFormatException(this.message);

  final String message;

  @override
  String toString() => 'BuildFormatException: $message';
}

/// Formato JSON versionado de una construccion.
///
/// ```json
/// {"version":1,"bricks":[{"part":"3003","color":4,"x":0,"y":0,"z":0,"turns":0}]}
/// ```
///
/// `base` es opcional: lado de la placa base en studs (32 si falta, 48).
/// `fixed` es opcional: piezas fuera de la cuadricula de un modelo importado,
/// `{"part":"3001","color":4,"m":[x,y,z,a,b,c,d,e,f,g,h,i]}` en LDU, o una
/// caja gris `{"box":[ancho,alto,fondo,cx,cy,cz],"color":71,"m":[...]}`.
///
/// `part` es el id del catalogo (numero LDraw), `color` el codigo LDraw,
/// `x` y `z` van en medios studs, `y` en plates y `turns` en cuartos de
/// vuelta (0 a 3). Los ids de pieza no se guardan: se asignan al cargar.
abstract final class BuildCodec {
  static const int version = 1;

  /// Tope de piezas al leer. Acota el costo de validar.
  static const int maxBricks = 3000;

  /// Una pieza por linea: legible y con diffs utiles en el repositorio.
  static String encode(Iterable<PlacedBrick> bricks,
      {BaseSpec base = BaseSpec.standard,
      Iterable<FixedPiece> fixed = const []}) {
    final sorted = bricks.toList()
      ..sort((a, b) {
        final byY = a.origin.y.compareTo(b.origin.y);
        if (byY != 0) return byY;
        final byZ = a.origin.z.compareTo(b.origin.z);
        if (byZ != 0) return byZ;
        final byX = a.origin.x.compareTo(b.origin.x);
        return byX != 0 ? byX : a.id.compareTo(b.id);
      });
    final lines = [
      for (final brick in sorted)
        jsonEncode({
          'part': brick.type.id,
          'color': brick.color.ldrawCode,
          'x': brick.origin.x,
          'y': brick.origin.y,
          'z': brick.origin.z,
          'turns': brick.quarterTurns,
        }),
    ];
    // Un archivo con base cuadrada y verde se escribe como siempre.
    final baseParts = <String>[
      if (base.width == base.depth && base.width != BasePlates.defaultSize)
        '"base":${base.width}'
      else if (base.width != base.depth)
        '"baseW":${base.width},"baseD":${base.depth}',
      if (base.color.ldrawCode != BrickPalette.green.ldrawCode)
        '"baseColor":${base.color.ldrawCode}',
    ];
    final baseJson = baseParts.isEmpty ? '' : '${baseParts.join(',')},';
    final fixedLines = [for (final piece in fixed) jsonEncode(_fixedToJson(piece))];
    final tail = fixedLines.isEmpty
        ? ''
        : ',"fixed":[\n${fixedLines.join(',\n')}\n]';
    return '{"version":$version,$baseJson"bricks":[\n${lines.join(',\n')}\n]$tail}';
  }

  static Map<String, Object> _fixedToJson(FixedPiece piece) {
    double r(double v) => double.parse(v.toStringAsFixed(2));
    final box = piece.boxSize;
    final c = piece.boxCenter;
    return {
      if (piece.type != null) 'part': piece.type!.id,
      if (box != null)
        'box': [box.$1, box.$2, box.$3, c.$1, c.$2, c.$3].map(r).toList(),
      'color': piece.color.ldrawCode,
      'm': piece.pose.map(r).toList(),
    };
  }

  /// Piezas fijas del texto. Lista vacia si no declara ninguna.
  static List<FixedPiece> readFixed(String source) {
    final Object? root;
    try {
      root = jsonDecode(source);
    } on FormatException {
      throw const BuildFormatException('Archivo no válido');
    }
    final list = root is Map<String, dynamic> ? root['fixed'] : null;
    if (list == null) return const [];
    if (list is! List<dynamic> || list.length > maxBricks) {
      throw const BuildFormatException('Archivo no válido');
    }
    return [for (final raw in list) _readFixed(raw)];
  }

  static FixedPiece _readFixed(Object? raw) {
    if (raw is! Map<String, dynamic>) {
      throw const BuildFormatException('Archivo no válido');
    }
    final m = raw['m'];
    final colorCode = raw['color'];
    if (m is! List<dynamic> ||
        m.length != 12 ||
        m.any((v) => v is! num) ||
        colorCode is! int) {
      throw const BuildFormatException('Archivo no válido');
    }
    final color =
        BrickPalette.every.where((c) => c.ldrawCode == colorCode).firstOrNull;
    if (color == null) {
      throw BuildFormatException('Color desconocido: $colorCode');
    }
    final pose = [for (final v in m) (v as num).toDouble()];
    final part = raw['part'];
    if (part != null) {
      final type = BrickCatalog.all.where((t) => t.id == part).firstOrNull;
      if (type == null) throw BuildFormatException('Pieza desconocida: $part');
      return FixedPiece(type: type, color: color, pose: pose);
    }
    final box = raw['box'];
    if (box is! List<dynamic> || box.length != 6 || box.any((v) => v is! num)) {
      throw const BuildFormatException('Archivo no válido');
    }
    final b = [for (final v in box) (v as num).toDouble()];
    return FixedPiece(
      color: color,
      pose: pose,
      boxSize: (b[0], b[1], b[2]),
      boxCenter: (b[3], b[4], b[5]),
    );
  }

  /// Lado de la placa base declarado en el texto, sin validar las piezas.
  /// 32 si no lo declara. Lanza [BuildFormatException] si no es un tamano
  /// conocido.
  static BaseSpec readBase(String source) {
    final Object? root;
    try {
      root = jsonDecode(source);
    } on FormatException {
      throw const BuildFormatException('Archivo no válido');
    }
    if (root is! Map<String, dynamic>) {
      throw const BuildFormatException('Archivo no válido');
    }
    final map = root;
    int side(String key, int fallback) {
      final value = map[key] ?? fallback;
      if (value is! int || !BasePlates.validSide(value)) {
        throw const BuildFormatException('Tamaño de base no válido');
      }
      return value;
    }

    final square = side('base', BasePlates.defaultSize);
    final width = side('baseW', square);
    final depth = side('baseD', square);
    final colorCode = map['baseColor'];
    var color = BrickPalette.green;
    if (colorCode != null) {
      if (colorCode is! int ||
          !BrickPalette.all.any((c) => c.ldrawCode == colorCode)) {
        throw const BuildFormatException('Color de base no válido');
      }
      color = BrickPalette.byCode(colorCode);
    }
    return BaseSpec(width, depth, color);
  }

  /// Lee y valida. Devuelve piezas con ids provisorios 1..n; quien las
  /// incorpora a una construccion reasigna los ids.
  ///
  /// Lanza [BuildFormatException] si el texto no es JSON, la version no se
  /// conoce, falta un campo, una pieza o un color no existe en el catalogo,
  /// o las piezas quedan fuera de la placa, superpuestas o sin encaje.
  static List<PlacedBrick> decode(String source, {required GridBox baseplate}) {
    final Object? root;
    try {
      root = jsonDecode(source);
    } on FormatException {
      throw const BuildFormatException('Archivo no válido');
    }
    if (root is! Map<String, dynamic>) {
      throw const BuildFormatException('Archivo no válido');
    }
    final fileVersion = root['version'];
    if (fileVersion is! int) {
      throw const BuildFormatException('Archivo no válido');
    }
    if (fileVersion != version) {
      throw BuildFormatException('Versión $fileVersion no compatible');
    }
    final list = root['bricks'];
    if (list is! List<dynamic>) {
      throw const BuildFormatException('Archivo no válido');
    }
    if (list.length > maxBricks) {
      throw const BuildFormatException('Demasiadas piezas');
    }
    final bricks = <PlacedBrick>[
      for (var i = 0; i < list.length; i++) _readBrick(i + 1, list[i]),
    ];
    _validate(bricks, baseplate);
    return bricks;
  }

  static PlacedBrick _readBrick(int id, Object? raw) {
    if (raw is! Map<String, dynamic>) {
      throw const BuildFormatException('Archivo no válido');
    }
    final part = raw['part'];
    final colorCode = raw['color'];
    final x = raw['x'];
    final y = raw['y'];
    final z = raw['z'];
    final turns = raw['turns'] ?? 0;
    if (part is! String ||
        colorCode is! int ||
        x is! int ||
        y is! int ||
        z is! int ||
        turns is! int) {
      throw const BuildFormatException('Archivo no válido');
    }
    final type = BrickCatalog.all.where((type) => type.id == part).firstOrNull;
    if (type == null) throw BuildFormatException('Pieza desconocida: $part');
    final color =
        BrickPalette.every.where((c) => c.ldrawCode == colorCode).firstOrNull;
    if (color == null) {
      throw BuildFormatException('Color desconocido: $colorCode');
    }
    if (turns < 0 || turns > 3) {
      throw const BuildFormatException('Rotación no válida');
    }
    return PlacedBrick(
      id: id,
      type: type,
      color: color,
      origin: GridPos(x, y, z),
      quarterTurns: turns,
    );
  }

  /// Misma regla que el encaje: dentro de la placa, sin choques y cada
  /// pieza con conexion. Un archivo editado a mano no puede dejar piezas
  /// flotando ni encimadas.
  static void _validate(List<PlacedBrick> bricks, GridBox baseplate) {
    final assembly = Assembly(baseplate: baseplate)
      ..apply(BuildEdit(added: bricks));
    for (final brick in bricks) {
      final self = {brick.id};
      if (!assembly.fitsBaseplate(brick)) {
        throw const BuildFormatException('Piezas fuera de la placa');
      }
      if (assembly.collides(brick, self)) {
        throw const BuildFormatException('Piezas superpuestas');
      }
      if (!assembly.isConnected(brick, self)) {
        throw const BuildFormatException('Piezas sin encaje');
      }
    }
  }
}
