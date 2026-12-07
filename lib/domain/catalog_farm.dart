// Piezas de granja y la minifigura. El caballo es la 4493c01 de LDraw; el resto son piezas
// compuestas de tools/ldraw2glb/composite (heno, valla, bebedero).
import 'brick_catalog.dart';

final List<BrickType> farmParts = [
  // La base del caballo son sus cuatro patas: 2 studs de ancho por 6 de largo.
  // Cabeza y cola sobresalen, como las copas de los arboles.
  BrickType(id: '4493c01', name: 'Caballo', width: 2, depth: 6, heightPlates: 18, category: BrickCategory.farm, shape: BrickShape.animal, studCells: [], meshAtOrigin: true),
  // Dos ladrillos de alto con dos cinchos. Nace color paja (Tostado, 19).
  BrickType(id: 'heno-2x4', name: 'Fardo de heno 2x4', width: 4, depth: 2, heightPlates: 6, category: BrickCategory.farm, defaultColorCode: 19),
  // Postes de los extremos con stud y dos travesaños entre ellos.
  BrickType(id: 'valla-1x4', name: 'Valla 1x4', width: 4, depth: 1, heightPlates: 6, category: BrickCategory.farm, studCells: [(0, 0), (3, 0)]),
  // Hueco abierto, sin studs arriba.
  BrickType(id: 'bebedero-2x4', name: 'Bebedero 2x4', width: 4, depth: 2, heightPlates: 3, category: BrickCategory.farm, studCells: []),
  // Figura entera de una pieza, con la huella de sus dos pies. Va con los
  // animales. Cadera, piernas, torso con brazos y cabeza salen de LDraw
  // (tools/ldraw2glb/composite/minifigura.ldr). Un solo color para toda la figura.
  BrickType(id: 'minifigura', name: 'Minifigura', width: 2, depth: 1, heightPlates: 12, category: BrickCategory.nature, shape: BrickShape.animal, studCells: [], meshAtOrigin: true),
];
