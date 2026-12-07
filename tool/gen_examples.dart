// Genera los modelos de ejemplo de assets/models con el catalogo.
//
//   flutter test tool/gen_examples.dart
//
// Cada pieza se valida con las reglas del encaje antes de escribir el JSON.
import 'dart:io';

import 'package:brick_assembler/domain/assembly.dart';
import 'package:brick_assembler/domain/brick_catalog.dart';
import 'package:brick_assembler/domain/build_codec.dart';
import 'package:brick_assembler/domain/grid.dart';
import 'package:brick_assembler/domain/placed_brick.dart';
import 'package:flutter_test/flutter_test.dart';

/// Pieza en unidades de studs (esquina minima), plates y giro.
final class Spec {
  Spec(this.part, this.color, this.x, this.y, this.z, this.turns);

  final String part;
  final BrickColor color;
  final double x;
  final int y;
  final double z;
  final int turns;
}

/// Acumula piezas con una transformacion (giro de cuartos de vuelta sobre
/// el origen local y traslado), para construir cada modelo en su propio
/// sistema de coordenadas.
final class Scene {
  Scene(this.baseSize);

  final int baseSize;
  final List<Spec> specs = [];

  void put(String part, BrickColor color, double x, int y, double z,
      {int turns = 0, int rot = 0, double dx = 0, double dz = 0}) {
    final type = BrickCatalog.byId(part);
    var sx = turns.isEven ? type.width : type.depth;
    var sz = turns.isEven ? type.depth : type.width;
    var px = x, pz = z;
    var t = turns;
    for (var r = 0; r < rot; r++) {
      // (x, z) -> (-z, x): el minimo nuevo es (-(z + sz), x).
      final nx = -(pz + sz);
      final nz = px;
      px = nx;
      pz = nz;
      final tmp = sx;
      sx = sz;
      sz = tmp;
      t = (t + 1) % 4;
    }
    specs.add(Spec(part, color, px + dx, y, pz + dz, t));
  }

  List<PlacedBrick> bricks() => [
        for (var i = 0; i < specs.length; i++)
          PlacedBrick(
            id: i + 1,
            type: BrickCatalog.byId(specs[i].part),
            color: specs[i].color,
            origin: GridPos((specs[i].x * 2).round(), specs[i].y,
                (specs[i].z * 2).round()),
            quarterTurns: specs[i].turns,
          ),
      ];

  /// Lista los problemas de cada pieza segun el encaje.
  List<String> problems() {
    final list = bricks();
    final assembly = Assembly(baseplate: BasePlates.box(baseSize))
      ..apply(BuildEdit(added: list));
    final out = <String>[];
    for (final b in list) {
      final self = {b.id};
      final name =
          '${b.type.id} (${b.origin.x / 2}, y${b.origin.y}, ${b.origin.z / 2}) t${b.quarterTurns}';
      if (!assembly.fitsBaseplate(b)) out.add('fuera de la placa: $name');
      if (assembly.collides(b, self)) out.add('choca: $name');
      if (!assembly.isConnected(b, self)) out.add('sin encaje: $name');
    }
    return out;
  }

  String json() => BuildCodec.encode(bricks(), base: BaseSpec(baseSize, baseSize, BrickPalette.green));
}

const _brickByLength = {
  1: '3005',
  2: '3004',
  3: '3622',
  4: '3010',
  6: '3009',
  8: '3008',
};

/// Un hueco en un muro: ventana o puerta, con su posicion en cuadricula.
final class Opening {
  Opening(this.part, this.x, this.z, this.alongX, this.length, this.course,
      this.courses);

  final String part;
  final int x, z;
  final bool alongX;
  final int length;
  final int course;
  final int courses;
}

/// Casa de `w` x `d` studs con muros de un stud, ventanas, puerta al sur,
/// losa, piso alto y techo a dos aguas.
void house(
  Scene s, {
  required int w,
  required int d,
  required BrickColor wall,
  required BrickColor roof,
  required BrickColor trim,
  int rot = 0,
  double dx = 0,
  double dz = 0,
  int groundCourses = 6,
  int upperCourses = 4,
  int baseY = 0,
}) {
  void put(String part, BrickColor c, double x, int y, double z, {int turns = 0}) =>
      s.put(part, c, x, y, z, turns: turns, rot: rot, dx: dx, dz: dz);

  final doorX = (w - 4) ~/ 2;
  final openings = <Opening>[
    // Puerta al sur.
    Opening('60596', doorX, d - 1, true, 4, 0, 6),
    // Ventanas de planta baja: norte y lados.
    Opening('60594', doorX, 0, true, 4, 2, 3),
    Opening('60594', 0, 1, false, 4, 2, 3),
    Opening('60594', w - 1, 1, false, 4, 2, 3),
    // Piso alto.
    Opening('60592', 1, d - 1, true, 2, groundCourses + 1, 2),
    Opening('60592', w - 3, d - 1, true, 2, groundCourses + 1, 2),
    Opening('60592', doorX + 1, 0, true, 2, groundCourses + 1, 2),
    Opening('60592', 0, 2, false, 2, groundCourses + 1, 2),
    Opening('60592', w - 1, 2, false, 2, groundCourses + 1, 2),
  ];
  final deckY = baseY + groundCourses * 3;

  int courseY(int course) => course < groundCourses
      ? baseY + course * 3
      : deckY + 1 + (course - groundCourses) * 3;

  bool blocked(int course, int x, int z) {
    for (final o in openings) {
      if (course < o.course || course >= o.course + o.courses) continue;
      for (var k = 0; k < o.length; k++) {
        final ox = o.alongX ? o.x + k : o.x;
        final oz = o.alongX ? o.z : o.z + k;
        if (ox == x && oz == z) return true;
      }
    }
    return false;
  }

  void run(int course, int x, int z, int len, bool alongX) {
    var k = 0;
    while (k < len) {
      final cx = alongX ? x + k : x;
      final cz = alongX ? z : z + k;
      if (blocked(course, cx, cz)) {
        k++;
        continue;
      }
      var free = 0;
      while (k + free < len &&
          !blocked(course, alongX ? x + k + free : x, alongX ? z : z + k + free)) {
        free++;
      }
      var left = free;
      var at = k;
      while (left > 0) {
        final size = [8, 6, 4, 3, 2, 1].firstWhere((v) => v <= left);
        final bx = alongX ? x + at : x;
        final bz = alongX ? z : z + at;
        put(_brickByLength[size]!, wall, bx.toDouble(), courseY(course),
            bz.toDouble(),
            turns: alongX ? 0 : 1);
        at += size;
        left -= size;
      }
      k += free;
    }
  }

  final courses = groundCourses + upperCourses;
  for (var c = 0; c < courses; c++) {
    if (c == groundCourses) {
      // Losa de piso sobre los muros.
      final deck = _plateFor(w, d);
      put(deck.$1, trim, 0, deckY, 0, turns: deck.$2);
    }
    if (c.isEven) {
      run(c, 0, 0, w, true);
      run(c, 0, d - 1, w, true);
      run(c, 0, 1, d - 2, false);
      run(c, w - 1, 1, d - 2, false);
    } else {
      run(c, 0, 0, d, false);
      run(c, w - 1, 0, d, false);
      run(c, 1, 0, w - 2, true);
      run(c, 1, d - 1, w - 2, true);
    }
  }
  for (final o in openings) {
    put(o.part, trim, o.x.toDouble(), courseY(o.course), o.z.toDouble(),
        turns: o.alongX ? 0 : 1);
  }
  // Techo a dos aguas con cumbrera a lo largo de x.
  final roofY = courseY(courses - 1) + 3;
  var x = 0;
  while (x < w) {
    final size = [4, 3, 2].firstWhere((v) => v <= w - x);
    final id = {4: '3037', 3: '3038', 2: '3039'}[size]!;
    // Norte: lado alto hacia el sur; sur: lado alto hacia el norte.
    put(id, roof, x.toDouble(), roofY, 0, turns: 2);
    put(id, roof, x.toDouble(), roofY, (d - 2).toDouble(), turns: 0);
    x += size;
  }
  if (d > 4) {
    final strip = _stripFor(w);
    put(strip, roof, 0, roofY + 3, 1);
  }
}

/// Losa de w x d: plate cuya huella (ancho x fondo) coincide.
(String, int) _plateFor(int w, int d) {
  for (final t in BrickCatalog.inCategory(BrickCategory.plates)) {
    if (t.width == w && t.depth == d) return (t.id, 0);
    if (t.width == d && t.depth == w) return (t.id, 1);
  }
  throw StateError('sin plate de ${w}x$d');
}

String _stripFor(int w) {
  for (final t in BrickCatalog.inCategory(BrickCategory.plates)) {
    if (t.width == w && t.depth == 4) return t.id;
  }
  throw StateError('sin plate de ${w}x4');
}

void tree(Scene s, double x, double z,
        {String part = '3470', BrickColor? color, int y = 0}) =>
    s.put(part, color ?? BrickPalette.green, x, y, z);

/// Farol de calle: columna de ladrillos redondos y una luz arriba.
void lamp(Scene s, double x, double z, {int y = 0}) {
  for (var k = 0; k < 5; k++) {
    s.put('3062b', BrickPalette.black, x, y + k * 3, z);
  }
  s.put('4073', BrickPalette.yellow, x, y + 15, z);
}

/// Auto de 4 de ancho y 12 de largo, frente hacia -z. Chasis con ruedas
/// bajo guardabarros, losa, carroceria, cabina y luces.
void car(
  Scene s, {
  required BrickColor body,
  BrickColor glass = const BrickColor(0, 'Negro', 0x1B2A34),
  int rot = 0,
  double dx = 0,
  double dz = 0,
  int y = 0,
}) {
  void put(String part, BrickColor c, double x, int py, double z, {int turns = 0}) =>
      s.put(part, c, x, py, z, turns: turns, rot: rot, dx: dx, dz: dz);

  // Ejes: chasis 2x2 centrados en x = 0; guardabarros a cada lado.
  for (final z0 in [1.0, 9.0]) {
    put('chasis-4600', BrickPalette.black, -1, y, z0);
    // Guardabarros 2x4 largos en z: izquierdo (x -2..0) y derecho (0..2).
    put('3788', body, -2, y + 3, z0 - 1, turns: 1);
    put('3788', body, 0, y + 3, z0 - 1, turns: 1);
  }
  final deckY = y + 5;
  // Losa: 4x4 al frente, 4x6 en el centro, 4x2 atras.
  put('3031', BrickPalette.darkGrey, -2, deckY, 0);
  put('3032', BrickPalette.darkGrey, -2, deckY, 4, turns: 1);
  put('3020', BrickPalette.darkGrey, -2, deckY, 10);
  final top = deckY + 1;
  // Frente: faros a los lados de la parrilla, capo en pendiente y borde.
  put('4070', BrickPalette.yellow, -2, top, 0, turns: 2);
  put('4070', BrickPalette.yellow, 1, top, 0, turns: 2);
  put('3004', BrickPalette.darkGrey, -1, top, 0);
  put('3037', body, -2, top, 1, turns: 2);
  put('3010', body, -2, top, 3);
  // Cabina: parabrisas, columnas traseras, volante y techo.
  put('3823', glass, -2, top, 4);
  put('3010', body, -2, top, 6, turns: 1);
  put('3010', body, 1, top, 6, turns: 1);
  put('3010', body, -2, top + 3, 6, turns: 1);
  put('3010', body, 1, top + 3, 6, turns: 1);
  put('3829c01', BrickPalette.black, -1, top, 6);
  put('3032', body, -2, top + 6, 4, turns: 1);
  // Atras: luces rojas a los lados y baul.
  put('3010', body, -2, top, 10);
  put('4070', BrickPalette.red, -2, top, 11);
  put('4070', BrickPalette.red, 1, top, 11);
  put('3004', body, -1, top, 11);
  put('3020', body, -2, top + 3, 10);
}

void _write(String name, Scene scene) {
  final problems = scene.problems();
  if (problems.isNotEmpty) {
    fail('$name:\n${problems.take(40).join('\n')}\n(${problems.length} problemas)');
  }
  File('assets/models/$name.json').writeAsStringSync(scene.json());
  // ignore: avoid_print
  print('$name: ${scene.specs.length} piezas');
}

void road(Scene s, String part, {double x = -16, double z = -16}) =>
    s.put(part, BrickPalette.darkGrey, x, 0, z);

void main() {
  test('auto', () {
    final s = Scene(32);
    road(s, '44336');
    car(s, body: BrickPalette.red, dx: -6, dz: -6, y: 1);
    // Aceras: faroles y arboles.
    for (final z in [-12.0, 0.0, 11.0]) {
      lamp(s, -12, z, y: 1);
      lamp(s, 12, z, y: 1);
    }
    tree(s, -15, -3, y: 1);
    tree(s, 13, 5, part: '3471', y: 1);
    tree(s, -15, 6, part: '3778', y: 1);
    _write('auto', s);
  });

  test('ciudad', () {
    final s = Scene(48);
    road(s, '44336');
    const w = BrickColor(15, 'Blanco', 0xF4F4F4);
    final walls = [
      BrickPalette.tan,
      BrickPalette.yellow,
      w,
      BrickPalette.orange,
      BrickPalette.lime,
      BrickPalette.brightPink,
    ];
    final roofs = [
      BrickPalette.red,
      BrickPalette.darkGrey,
      BrickPalette.reddishBrown,
      BrickPalette.blue,
    ];
    var n = 0;
    BrickColor nextWall() => walls[n % walls.length];
    BrickColor nextRoof() => roofs[n % roofs.length];
    void place(int rot, double dx, double dz, {int? upper, int baseY = 1}) {
      house(s,
          w: 8,
          d: 6,
          wall: nextWall(),
          roof: nextRoof(),
          trim: BrickPalette.white,
          rot: rot,
          dx: dx,
          dz: dz,
          baseY: baseY,
          upperCourses: upper ?? 4);
      n++;
    }
    // Aceras oeste y este, de cara a la calle.
    place(3, -16, -6);
    place(3, -16, 10);
    place(1, 16, -12);
    place(1, 16, 6);
    // Franjas norte y sur sobre la placa base.
    place(0, -22, -23, upper: 3, baseY: 0);
    place(2, 22, 22, upper: 3, baseY: 0);
    // Autos en carriles opuestos.
    car(s, body: BrickPalette.red, dx: -6, dz: -12, y: 1);
    car(s, body: BrickPalette.blue, rot: 2, dx: 6, dz: 12, y: 1);
    // Faroles en las aceras libres.
    lamp(s, -12, -2, y: 1);
    lamp(s, 12, 1, y: 1);
    // Arboles en las franjas laterales y entre casas.
    for (final p in [
      (-20.0, -10.0, '3470'),
      (-20.0, 0.0, '3471'),
      (-20.0, 10.0, '3778'),
      (19.0, -10.0, '3471'),
      (19.0, 0.0, '3470'),
      (19.0, 10.0, '3470'),
      (-2.0, -22.0, '3471'),
      (4.0, 20.0, '3778'),
    ]) {
      tree(s, p.$1, p.$2, part: p.$3);
    }
    _write('ciudad', s);
  });
}
