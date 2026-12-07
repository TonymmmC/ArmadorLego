import 'catalog_extra.dart';
import 'catalog_farm.dart';
import 'catalog_openings.dart';
import 'connectors.dart';
import 'road_studs.dart';

/// Celda local de la huella sin rotar: `i` a lo largo de x, `j` a lo largo de z.
typedef StudCell = (int, int);

enum BrickCategory {
  bricks('Ladrillos'),
  plates('Placas'),
  tiles('Lisas'),
  slopes('Pendientes'),
  curves('Curvas'),
  round('Redondas'),
  windows('Ventanas y puertas'),
  walls('Paredes y arcos'),
  garden('Cercas y señales'),
  special('Especiales'),
  articulations('Articulaciones'),
  nature('Naturaleza'),
  farm('Granja'),
  city('Ciudad'),
  vehicles('Vehículos'),
  lateral('Laterales');

  const BrickCategory(this.label);

  final String label;
}

/// Forma vista desde arriba. Solo la usa el icono del catalogo.
enum BrickShape { box, tile, slope, round, window, plant, animal }

/// Tipo de pieza del catalogo. El `id` es el numero de pieza LDraw.
final class BrickType {
  const BrickType({
    required this.id,
    required this.name,
    required this.width,
    required this.depth,
    required this.heightPlates,
    required this.category,
    this.shape = BrickShape.box,
    this.studCells,
    this.extraStudPoints = const [],
    this.meshAtOrigin = false,
    this.rolls = false,
    this.sideStuds = const [],
    this.freeform = false,
    this.fillsOpeningOf = const [],
    this.defaultColorCode,
  });

  final String id;
  final String name;

  /// Studs a lo largo de x sin rotar.
  final int width;

  /// Studs a lo largo de z sin rotar.
  final int depth;
  final int heightPlates;
  final BrickCategory category;
  final BrickShape shape;

  /// Celdas con stud arriba. Null = todas. Lista vacia = ninguna (tile).
  /// Se mide sobre la malla LDraw con `tools/ldraw2glb/analyze.mjs`.
  final List<StudCell>? studCells;

  /// Studs fuera de la grilla de celdas, en medios studs locales: entre celdas
  /// (el stud central de un cono 2x2 esta en (2, 2)) o en voladizo fuera de
  /// la base (las hojas de una planta).
  final List<(int, int)> extraStudPoints;

  /// Plantas y animales: la base es solo el punto de enganche y la malla
  /// sobresale. El origen LDraw de la pieza marca el centro de esa base,
  /// asi que la malla no se recentra por su caja.
  final bool meshAtOrigin;

  /// Marcos (ids) cuyo hueco llena esta pieza: hoja de puerta o vidrio. Se
  /// aloja dentro de un marco con su misma huella sin chocar con el. Fuera de
  /// esa posicion exacta choca como cualquier pieza.
  final List<String> fillsOpeningOf;

  /// Codigo LDraw del color que toma la paleta al elegir la pieza: un vidrio
  /// nace transparente y el heno color paja. Null = no cambia el color.
  final int? defaultColorCode;

  /// Pieza con ruedas: se apoya en cualquier superficie plana, no solo en
  /// studs. El chasis rueda sobre la placa base o sobre una calle.
  final bool rolls;

  /// Studs en las caras laterales (piezas SNOT), medidos sobre la malla.
  final List<SideStud> sideStuds;

  /// Su caja no mide studs enteros (rotulas, bisagras, brazos). Al importar un
  /// modelo LDraw queda como pieza fija, en su posicion exacta.
  final bool freeform;

  String get meshAsset => 'assets/parts/$id.glb';

  /// Las piezas redondas 1x1 tienen abajo un anillo del diametro del tubo de
  /// un 2x2. Ese anillo calza entre cuatro studs: la pieza queda corrida
  /// medio stud. Las cuadradas 1x1 no calzan ahi.
  bool get gripsBetweenStuds =>
      shape == BrickShape.round && width == 1 && depth == 1;

  List<StudCell> get topStuds =>
      studCells ?? [for (var i = 0; i < width; i++) for (var j = 0; j < depth; j++) (i, j)];

  static final Expando<List<(int, int)>> _studPointsCache = Expando();

  /// Todos los studs de arriba en medios studs locales. Se calcula una vez
  /// por tipo: las calles tienen cientos.
  List<(int, int)> get topStudPoints =>
      _studPointsCache[this] ??= [
        for (final (i, j) in topStuds) (2 * i + 1, 2 * j + 1),
        ...extraStudPoints,
      ];
}

/// Color oficial LDraw (`LDConfig.ldr`).
final class BrickColor {
  const BrickColor(this.ldrawCode, this.name, this.rgb,
      {this.transparent = false});

  final int ldrawCode;
  final String name;
  final int rgb;

  /// Vidrio: se dibuja con opacidad parcial y sin escribir profundidad.
  final bool transparent;

  int get argb => 0xFF000000 | rgb;
}

/// Catalogo de piezas LDraw. Medidas y studs salen de `analyze.mjs`.
abstract final class BrickCatalog {
  static const brick2x2 = BrickType(
      id: '3003', name: 'Ladrillo 2x2', width: 2, depth: 2, heightPlates: 3,
      category: BrickCategory.bricks);
  static const brick2x4 = BrickType(
      id: '3001', name: 'Ladrillo 2x4', width: 4, depth: 2, heightPlates: 3,
      category: BrickCategory.bricks);
  static const brick1x2 = BrickType(
      id: '3004', name: 'Ladrillo 1x2', width: 2, depth: 1, heightPlates: 3,
      category: BrickCategory.bricks);

  static final List<BrickType> all = [
    // Ladrillos
    brick2x2,
    brick2x4,
    BrickType(id: '3002', name: 'Ladrillo 2x3', width: 3, depth: 2, heightPlates: 3, category: BrickCategory.bricks),
    BrickType(id: '2456', name: 'Ladrillo 2x6', width: 6, depth: 2, heightPlates: 3, category: BrickCategory.bricks),
    BrickType(id: '3007', name: 'Ladrillo 2x8', width: 8, depth: 2, heightPlates: 3, category: BrickCategory.bricks),
    BrickType(id: '3005', name: 'Ladrillo 1x1', width: 1, depth: 1, heightPlates: 3, category: BrickCategory.bricks),
    brick1x2,
    BrickType(id: '3622', name: 'Ladrillo 1x3', width: 3, depth: 1, heightPlates: 3, category: BrickCategory.bricks),
    BrickType(id: '3010', name: 'Ladrillo 1x4', width: 4, depth: 1, heightPlates: 3, category: BrickCategory.bricks),
    BrickType(id: '3009', name: 'Ladrillo 1x6', width: 6, depth: 1, heightPlates: 3, category: BrickCategory.bricks),
    BrickType(id: '3008', name: 'Ladrillo 1x8', width: 8, depth: 1, heightPlates: 3, category: BrickCategory.bricks),
    // Plates
    BrickType(id: '3024', name: 'Placa 1x1', width: 1, depth: 1, heightPlates: 1, category: BrickCategory.plates),
    BrickType(id: '3023', name: 'Placa 1x2', width: 2, depth: 1, heightPlates: 1, category: BrickCategory.plates),
    BrickType(id: '3623', name: 'Placa 1x3', width: 3, depth: 1, heightPlates: 1, category: BrickCategory.plates),
    BrickType(id: '3710', name: 'Placa 1x4', width: 4, depth: 1, heightPlates: 1, category: BrickCategory.plates),
    BrickType(id: '3666', name: 'Placa 1x6', width: 6, depth: 1, heightPlates: 1, category: BrickCategory.plates),
    BrickType(id: '3022', name: 'Placa 2x2', width: 2, depth: 2, heightPlates: 1, category: BrickCategory.plates),
    BrickType(id: '3021', name: 'Placa 2x3', width: 3, depth: 2, heightPlates: 1, category: BrickCategory.plates),
    BrickType(id: '3020', name: 'Placa 2x4', width: 4, depth: 2, heightPlates: 1, category: BrickCategory.plates),
    BrickType(id: '3795', name: 'Placa 2x6', width: 6, depth: 2, heightPlates: 1, category: BrickCategory.plates),
    BrickType(id: '3034', name: 'Placa 2x8', width: 8, depth: 2, heightPlates: 1, category: BrickCategory.plates),
    BrickType(id: '3031', name: 'Placa 4x4', width: 4, depth: 4, heightPlates: 1, category: BrickCategory.plates),
    BrickType(id: '3958', name: 'Placa 6x6', width: 6, depth: 6, heightPlates: 1, category: BrickCategory.plates),
    BrickType(id: '3460', name: 'Placa 1x8', width: 8, depth: 1, heightPlates: 1, category: BrickCategory.plates),
    BrickType(id: '3832', name: 'Placa 2x10', width: 10, depth: 2, heightPlates: 1, category: BrickCategory.plates),
    BrickType(id: '3032', name: 'Placa 4x6', width: 6, depth: 4, heightPlates: 1, category: BrickCategory.plates),
    BrickType(id: '3035', name: 'Placa 4x8', width: 8, depth: 4, heightPlates: 1, category: BrickCategory.plates),
    BrickType(id: '3030', name: 'Placa 4x10', width: 10, depth: 4, heightPlates: 1, category: BrickCategory.plates),
    BrickType(id: '3036', name: 'Placa 6x8', width: 8, depth: 6, heightPlates: 1, category: BrickCategory.plates),
    BrickType(id: '41539', name: 'Placa 8x8', width: 8, depth: 8, heightPlates: 1, category: BrickCategory.plates),
    // Tiles: cara lisa, sin studs
    BrickType(id: '3070b', name: 'Lisa 1x1', width: 1, depth: 1, heightPlates: 1, category: BrickCategory.tiles, shape: BrickShape.tile, studCells: []),
    BrickType(id: '3069b', name: 'Lisa 1x2', width: 2, depth: 1, heightPlates: 1, category: BrickCategory.tiles, shape: BrickShape.tile, studCells: []),
    BrickType(id: '3068b', name: 'Lisa 2x2', width: 2, depth: 2, heightPlates: 1, category: BrickCategory.tiles, shape: BrickShape.tile, studCells: []),
    BrickType(id: '63864', name: 'Lisa 1x3', width: 3, depth: 1, heightPlates: 1, category: BrickCategory.tiles, shape: BrickShape.tile, studCells: []),
    BrickType(id: '2431', name: 'Lisa 1x4', width: 4, depth: 1, heightPlates: 1, category: BrickCategory.tiles, shape: BrickShape.tile, studCells: []),
    BrickType(id: '6636', name: 'Lisa 1x6', width: 6, depth: 1, heightPlates: 1, category: BrickCategory.tiles, shape: BrickShape.tile, studCells: []),
    BrickType(id: '26603', name: 'Lisa 2x3', width: 3, depth: 2, heightPlates: 1, category: BrickCategory.tiles, shape: BrickShape.tile, studCells: []),
    BrickType(id: '87079', name: 'Lisa 2x4', width: 4, depth: 2, heightPlates: 1, category: BrickCategory.tiles, shape: BrickShape.tile, studCells: []),
    // Pendientes: studs solo en la fila alta (j = 0, lado -z)
    BrickType(id: '3039', name: 'Pendiente 45 2x2', width: 2, depth: 2, heightPlates: 3, category: BrickCategory.slopes, shape: BrickShape.slope, studCells: [(0, 0), (1, 0)]),
    BrickType(id: '3040b', name: 'Pendiente 45 2x1', width: 1, depth: 2, heightPlates: 3, category: BrickCategory.slopes, shape: BrickShape.slope, studCells: [(0, 0)]),
    BrickType(id: '3298', name: 'Pendiente 33 3x2', width: 2, depth: 3, heightPlates: 3, category: BrickCategory.slopes, shape: BrickShape.slope, studCells: [(0, 0), (1, 0)]),
    BrickType(id: '3665', name: 'Pendiente invertida 2x1', width: 1, depth: 2, heightPlates: 3, category: BrickCategory.slopes, shape: BrickShape.slope, studCells: [(0, 0), (0, 1)]),
    BrickType(id: '3038', name: 'Pendiente 45 2x3', width: 3, depth: 2, heightPlates: 3, category: BrickCategory.slopes, shape: BrickShape.slope, studCells: [(0, 0), (1, 0), (2, 0)]),
    BrickType(id: '3037', name: 'Pendiente 45 2x4', width: 4, depth: 2, heightPlates: 3, category: BrickCategory.slopes, shape: BrickShape.slope, studCells: [(0, 0), (1, 0), (2, 0), (3, 0)]),
    BrickType(id: '4286', name: 'Pendiente 33 3x1', width: 1, depth: 3, heightPlates: 3, category: BrickCategory.slopes, shape: BrickShape.slope, studCells: [(0, 0)]),
    BrickType(id: '60481', name: 'Pendiente 65 2x1x2', width: 1, depth: 2, heightPlates: 6, category: BrickCategory.slopes, shape: BrickShape.slope, studCells: [(0, 0)]),
    BrickType(id: '3660', name: 'Pendiente invertida 2x2', width: 2, depth: 2, heightPlates: 3, category: BrickCategory.slopes, shape: BrickShape.slope),
    // Redondas y conos
    BrickType(id: '3062b', name: 'Ladrillo redondo 1x1', width: 1, depth: 1, heightPlates: 3, category: BrickCategory.round, shape: BrickShape.round),
    BrickType(id: '4073', name: 'Placa redondo 1x1', width: 1, depth: 1, heightPlates: 1, category: BrickCategory.round, shape: BrickShape.round),
    BrickType(id: '3941', name: 'Ladrillo redondo 2x2', width: 2, depth: 2, heightPlates: 3, category: BrickCategory.round, shape: BrickShape.round),
    BrickType(id: '4032', name: 'Placa redondo 2x2', width: 2, depth: 2, heightPlates: 1, category: BrickCategory.round, shape: BrickShape.round),
    BrickType(id: '4589', name: 'Cono 1x1', width: 1, depth: 1, heightPlates: 3, category: BrickCategory.round, shape: BrickShape.round),
    // El stud del cono 2x2 cae en el centro, entre celdas.
    BrickType(id: '3942', name: 'Cono 2x2x2', width: 2, depth: 2, heightPlates: 6, category: BrickCategory.round, shape: BrickShape.round, studCells: [], extraStudPoints: [(2, 2)]),
    // Especiales: altos, Technic, ventanas y puertas
    BrickType(id: '3245a', name: 'Ladrillo 1x2x2', width: 2, depth: 1, heightPlates: 6, category: BrickCategory.special),
    BrickType(id: '2453', name: 'Ladrillo 1x1x5', width: 1, depth: 1, heightPlates: 15, category: BrickCategory.special),
    BrickType(id: '2454', name: 'Ladrillo 1x2x5', width: 2, depth: 1, heightPlates: 15, category: BrickCategory.special),
    BrickType(id: '3700', name: 'Viga 1x2 con agujero', width: 2, depth: 1, heightPlates: 3, category: BrickCategory.special),
    BrickType(id: '3701', name: 'Viga 1x4 con agujeros', width: 4, depth: 1, heightPlates: 3, category: BrickCategory.special),
    BrickType(id: '3894', name: 'Viga 1x6 con agujeros', width: 6, depth: 1, heightPlates: 3, category: BrickCategory.special),
    BrickType(id: '60592', name: 'Ventana 1x2x2', width: 2, depth: 1, heightPlates: 6, category: BrickCategory.windows, shape: BrickShape.window),
    BrickType(id: '60593', name: 'Ventana 1x2x3', width: 2, depth: 1, heightPlates: 9, category: BrickCategory.windows, shape: BrickShape.window),
    BrickType(id: '60594', name: 'Ventana 1x4x3', width: 4, depth: 1, heightPlates: 9, category: BrickCategory.windows, shape: BrickShape.window),
    BrickType(id: '60596', name: 'Marco de puerta 1x4x6', width: 4, depth: 1, heightPlates: 18, category: BrickCategory.windows, shape: BrickShape.window),
    // Naturaleza. La base es el punto de enganche (1x1, o 2x2 con tubo en los
    // arboles); hojas, alas y copas sobresalen. Studs leidos de las primitivas
    // stud*.dat del .dat, relativos a esa base.
    BrickType(id: '3742', name: 'Flor', width: 1, depth: 1, heightPlates: 1, category: BrickCategory.nature, shape: BrickShape.plant, studCells: [], meshAtOrigin: true),
    BrickType(id: '35473', name: 'Flor 4x4', width: 1, depth: 1, heightPlates: 3, category: BrickCategory.nature, shape: BrickShape.plant, meshAtOrigin: true),
    BrickType(id: '2423', name: 'Hojas 4x3', width: 1, depth: 1, heightPlates: 1, category: BrickCategory.nature, shape: BrickShape.plant, studCells: [], meshAtOrigin: true, extraStudPoints: [(1, 1), (-1, 3), (3, 3), (-1, 5), (3, 5), (1, 7)]),
    BrickType(id: '2417', name: 'Hojas 6x5', width: 1, depth: 1, heightPlates: 1, category: BrickCategory.nature, shape: BrickShape.plant, studCells: [], meshAtOrigin: true, extraStudPoints: [(5, -3), (3, -3), (-1, -3), (-3, -3), (5, -1), (-3, -1), (5, 1), (1, 1), (-3, 1), (3, 3), (-1, 3), (3, 5), (-1, 5), (1, 7)]),
    BrickType(id: '3470', name: 'Arbol ovalado', width: 2, depth: 2, heightPlates: 18, category: BrickCategory.nature, shape: BrickShape.plant, studCells: [], meshAtOrigin: true),
    BrickType(id: '3471', name: 'Pino', width: 2, depth: 2, heightPlates: 20, category: BrickCategory.nature, shape: BrickShape.plant, studCells: [], meshAtOrigin: true),
    BrickType(id: '3778', name: 'Arbol columnar', width: 2, depth: 2, heightPlates: 35, category: BrickCategory.nature, shape: BrickShape.plant, studCells: [], meshAtOrigin: true),
    BrickType(id: '33320', name: 'Rana', width: 1, depth: 1, heightPlates: 3, category: BrickCategory.nature, shape: BrickShape.animal, studCells: [], meshAtOrigin: true),
    BrickType(id: '2546', name: 'Loro', width: 1, depth: 1, heightPlates: 9, category: BrickCategory.nature, shape: BrickShape.animal, studCells: [], meshAtOrigin: true),
    BrickType(id: '30115', name: 'Serpiente', width: 1, depth: 1, heightPlates: 1, category: BrickCategory.nature, shape: BrickShape.animal, studCells: [], meshAtOrigin: true),
    BrickType(id: '11602', name: 'Gato', width: 1, depth: 1, heightPlates: 7, category: BrickCategory.nature, shape: BrickShape.animal, studCells: [], meshAtOrigin: true),
    BrickType(id: '12888', name: 'Perro chihuahua', width: 1, depth: 1, heightPlates: 5, category: BrickCategory.nature, shape: BrickShape.animal, studCells: [], meshAtOrigin: true),
    BrickType(id: '35757', name: 'Raton', width: 1, depth: 1, heightPlates: 3, category: BrickCategory.nature, shape: BrickShape.animal, studCells: [], meshAtOrigin: true),
    BrickType(id: '30103', name: 'Murcielago', width: 1, depth: 1, heightPlates: 5, category: BrickCategory.nature, shape: BrickShape.animal, studCells: [], meshAtOrigin: true),
    BrickType(id: '12891', name: 'Gaviota', width: 1, depth: 1, heightPlates: 6, category: BrickCategory.nature, shape: BrickShape.animal, studCells: [], meshAtOrigin: true),
    // Ciudad: placas de calle de 32x32 con un plate de alto. Los studs estan
    // en las aceras; el asfalto es liso. Medidos con analyze.mjs.
    BrickType(id: '44336', name: 'Calle recta', width: 32, depth: 32, heightPlates: 1, category: BrickCategory.city, shape: BrickShape.tile, studCells: studCellsFromRows(straightRoadStuds)),
    BrickType(id: '44342', name: 'Calle curva', width: 32, depth: 32, heightPlates: 1, category: BrickCategory.city, shape: BrickShape.tile, studCells: studCellsFromRows(curveRoadStuds)),
    BrickType(id: '611', name: 'Cruce', width: 32, depth: 32, heightPlates: 1, category: BrickCategory.city, shape: BrickShape.tile, studCells: studCellsFromRows(crossRoadStuds)),
    BrickType(id: '612', name: 'Calle en T', width: 32, depth: 32, heightPlates: 1, category: BrickCategory.city, shape: BrickShape.tile, studCells: studCellsFromRows(tRoadStuds)),
    BrickType(id: '98138', name: 'Lisa redondo 1x1', width: 1, depth: 1, heightPlates: 1, category: BrickCategory.city, shape: BrickShape.round, studCells: []),
    BrickType(id: '25269', name: 'Lisa esquina redonda 1x1', width: 1, depth: 1, heightPlates: 1, category: BrickCategory.city, shape: BrickShape.tile, studCells: []),
    BrickType(id: '54200', name: 'Pendiente 31 1x1', width: 1, depth: 1, heightPlates: 2, category: BrickCategory.city, shape: BrickShape.slope, studCells: []),
    // El stud del jumper cae en el centro de la pieza, entre dos celdas.
    BrickType(id: '15573', name: 'Placa 1x2 con stud central', width: 2, depth: 1, heightPlates: 1, category: BrickCategory.city, studCells: [], extraStudPoints: [(2, 1)]),
    BrickType(id: '3185', name: 'Cerca 1x4x2', width: 4, depth: 1, heightPlates: 6, category: BrickCategory.city, studCells: []),
    BrickType(id: '3633', name: 'Cerca 1x4x1', width: 4, depth: 1, heightPlates: 3, category: BrickCategory.city, studCells: []),
    BrickType(id: '3659', name: 'Arco 1x4', width: 4, depth: 1, heightPlates: 3, category: BrickCategory.city),
    BrickType(id: '6111', name: 'Ladrillo 1x10', width: 10, depth: 1, heightPlates: 3, category: BrickCategory.bricks),
    BrickType(id: '6112', name: 'Ladrillo 1x12', width: 12, depth: 1, heightPlates: 3, category: BrickCategory.bricks),
    BrickType(id: '60479', name: 'Placa 1x12', width: 12, depth: 1, heightPlates: 1, category: BrickCategory.plates),
    BrickType(id: '4162', name: 'Lisa 1x8', width: 8, depth: 1, heightPlates: 1, category: BrickCategory.tiles, shape: BrickShape.tile, studCells: []),
    // Vehiculos. El chasis es 4600 con dos ruedas (tools/ldraw2glb/composite):
    // la huella es 2x2 y las ruedas sobresalen a los lados.
    BrickType(id: 'chasis-4600', name: 'Chasis con ruedas', width: 2, depth: 2, heightPlates: 3, category: BrickCategory.vehicles, rolls: true),
    BrickType(id: '3787', name: 'Guardabarros 2x4', width: 4, depth: 2, heightPlates: 2, category: BrickCategory.vehicles, studCells: []),
    BrickType(id: '3788', name: 'Guardabarros 2x4 con studs', width: 4, depth: 2, heightPlates: 2, category: BrickCategory.vehicles, studCells: [(0, 0), (3, 0), (0, 1), (3, 1)]),
    BrickType(id: '3823', name: 'Parabrisas 2x4x2', width: 4, depth: 2, heightPlates: 6, category: BrickCategory.vehicles, shape: BrickShape.window, studCells: [(0, 0), (3, 0)]),
    BrickType(id: '3829c01', name: 'Volante', width: 2, depth: 1, heightPlates: 6, category: BrickCategory.vehicles, studCells: []),
    // Laterales: studs en una cara. El origen LDraw es el centro de la huella.
    BrickType(id: '87087', name: 'Ladrillo 1x1 con stud lateral', width: 1, depth: 1, heightPlates: 3, category: BrickCategory.lateral, meshAtOrigin: true, sideStuds: [SideStud((0, 0), 1, Facing.south)]),
    BrickType(id: '4070', name: 'Ladrillo 1x1 con faro', width: 1, depth: 1, heightPlates: 3, category: BrickCategory.lateral, meshAtOrigin: true),
    BrickType(id: '30414', name: 'Ladrillo 1x4 con studs laterales', width: 4, depth: 1, heightPlates: 3, category: BrickCategory.lateral, meshAtOrigin: true, sideStuds: [SideStud((0, 0), 1, Facing.south), SideStud((1, 0), 1, Facing.south), SideStud((2, 0), 1, Facing.south), SideStud((3, 0), 1, Facing.south)]),
    BrickType(id: '11211', name: 'Ladrillo 1x2, 2 studs laterales', width: 2, depth: 1, heightPlates: 3, category: BrickCategory.lateral, meshAtOrigin: true, sideStuds: [SideStud((0, 0), 1, Facing.south), SideStud((1, 0), 1, Facing.south)]),
    ...extraParts,
    ...farmParts,
    ...openingParts,
  ];

  static BrickType byId(String id) => all.firstWhere((type) => type.id == id);

  static List<BrickType> inCategory(BrickCategory category) =>
      [for (final type in all) if (type.category == category) type];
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
  static const darkGrey = BrickColor(72, 'Gris oscuro', 0x646464);
  static const reddishBrown = BrickColor(70, 'Cafe', 0x5F3109);
  static const tan = BrickColor(19, 'Tostado', 0xD7BA8C);
  static const darkGreen = BrickColor(288, 'Verde oscuro', 0x00451A);
  static const lime = BrickColor(27, 'Lima', 0xA5CA18);
  static const brightPink = BrickColor(29, 'Rosado', 0xFF9ECD);
  static const magenta = BrickColor(26, 'Magenta', 0x901F76);
  static const mediumBlue = BrickColor(73, 'Celeste', 0x7396C8);
  static const darkRed = BrickColor(320, 'Rojo oscuro', 0x720E0F);
  static const darkTan = BrickColor(28, 'Tostado oscuro', 0x958A73);
  static const darkBlue = BrickColor(272, 'Azul oscuro', 0x19325A);
  static const darkOrange = BrickColor(484, 'Naranja oscuro', 0xA95500);
  static const brightGreen = BrickColor(10, 'Verde brillante', 0x58AB41);
  static const sandGreen = BrickColor(378, 'Verde arena', 0x708E7C);
  static const yellowishGreen = BrickColor(326, 'Verde amarillento', 0xE2F99A);
  static const lightYellow = BrickColor(226, 'Amarillo claro', 0xFFEC6C);
  static const gold = BrickColor(297, 'Dorado', 0xAA7F2E);

  // Transparentes LDraw (LDConfig.ldr).
  static const transClear =
      BrickColor(47, 'Cristal', 0xFCFCFC, transparent: true);
  static const transLightBlue =
      BrickColor(43, 'Vidrio celeste', 0xAEE9EF, transparent: true);
  static const transRed =
      BrickColor(36, 'Vidrio rojo', 0xC91A09, transparent: true);
  static const transYellow =
      BrickColor(46, 'Vidrio amarillo', 0xF5CD2F, transparent: true);
  static const transGreen =
      BrickColor(34, 'Vidrio verde', 0x237841, transparent: true);
  static const transBlack =
      BrickColor(40, 'Vidrio humo', 0x635F52, transparent: true);

  /// Grupo "Transparentes" de la paleta.
  static const List<BrickColor> transparent = [
    transClear, transLightBlue, transRed, transYellow, transGreen, transBlack,
  ];

  /// Opacidad con la que se dibujan los transparentes.
  static const double glassOpacity = 0.5;

  /// Colores opacos. Los transparentes van aparte, en [transparent].
  static const List<BrickColor> all = [
    red, orange, yellow, lime, green, darkGreen,
    mediumBlue, blue, brightPink, magenta, reddishBrown, tan,
    white, grey, darkGrey, black,
    darkRed, darkTan, darkBlue, darkOrange,
    brightGreen, sandGreen, yellowishGreen, lightYellow, gold,
  ];

  /// Opacos y transparentes.
  static List<BrickColor> get every => [...all, ...transparent];

  static BrickColor byCode(int code) =>
      every.firstWhere((color) => color.ldrawCode == code);
}
