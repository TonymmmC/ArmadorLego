// Hojas de puerta y vidrios: piezas que llenan el hueco de un marco del
// catalogo. Cada una declara su marco en `fillsOpeningOf`.
import 'brick_catalog.dart';

final List<BrickType> openingParts = [
  // La hoja 60623 va en el marco 60596, con el pivote en la bisagra izquierda.
  // El marco mide 18 plates; bajo el dintel quedan 17.
  BrickType(id: 'hoja-60623', name: 'Hoja de puerta 1x4x6', width: 4, depth: 1, heightPlates: 17, category: BrickCategory.windows, shape: BrickShape.window, studCells: [], meshAtOrigin: true, fillsOpeningOf: ['60596']),
  // La hoja 3644 va en el marco 30179, girada 90 grados sobre su pivote.
  BrickType(id: 'hoja-3644', name: 'Hoja de puerta 1x4x6 tipo 1', width: 4, depth: 1, heightPlates: 17, category: BrickCategory.windows, shape: BrickShape.window, studCells: [], meshAtOrigin: true, fillsOpeningOf: ['30179']),
  // Vidrios. Cada uno tiene la huella y la altura de su ventana, y nace
  // transparente (Cristal, 47). La malla flota sobre el piso del marco.
  BrickType(id: '60601', name: 'Vidrio 1x2x2', width: 2, depth: 1, heightPlates: 6, category: BrickCategory.windows, shape: BrickShape.window, studCells: [], meshAtOrigin: true, fillsOpeningOf: ['60592'], defaultColorCode: 47),
  BrickType(id: '60602', name: 'Vidrio 1x2x3', width: 2, depth: 1, heightPlates: 9, category: BrickCategory.windows, shape: BrickShape.window, studCells: [], meshAtOrigin: true, fillsOpeningOf: ['60593'], defaultColorCode: 47),
  BrickType(id: '86210', name: 'Vidrio 1x4x3', width: 4, depth: 1, heightPlates: 9, category: BrickCategory.windows, shape: BrickShape.window, studCells: [], meshAtOrigin: true, fillsOpeningOf: ['60594'], defaultColorCode: 47),
  BrickType(id: '2494', name: 'Vidrio 1x4x5', width: 4, depth: 1, heightPlates: 15, category: BrickCategory.windows, shape: BrickShape.window, studCells: [], meshAtOrigin: true, fillsOpeningOf: ['2493b'], defaultColorCode: 47),
  BrickType(id: 'vidrio-30186', name: 'Vidrio ventana saliente 3x8x6', width: 8, depth: 3, heightPlates: 18, category: BrickCategory.windows, shape: BrickShape.window, studCells: [], meshAtOrigin: true, fillsOpeningOf: ['30185'], defaultColorCode: 47),
];
