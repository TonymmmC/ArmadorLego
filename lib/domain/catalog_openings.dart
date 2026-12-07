// Hojas de puerta y vidrios: piezas que llenan el hueco de un marco del
// catalogo. Cada una declara su marco en `fillsOpeningOf`.
import 'brick_catalog.dart';

final List<BrickType> openingParts = [
  // La hoja 60623 va en el marco 60596, con el pivote en la bisagra izquierda.
  // El marco mide 18 plates; bajo el dintel quedan 17.
  BrickType(id: 'hoja-60623', name: 'Hoja de puerta 1x4x6', width: 4, depth: 1, heightPlates: 17, category: BrickCategory.windows, shape: BrickShape.window, studCells: [], meshAtOrigin: true, fillsOpeningOf: ['60596']),
  // La hoja 3644 va en el marco 30179, girada 90 grados sobre su pivote.
  BrickType(id: 'hoja-3644', name: 'Hoja de puerta 1x4x6 tipo 1', width: 4, depth: 1, heightPlates: 17, category: BrickCategory.windows, shape: BrickShape.window, studCells: [], meshAtOrigin: true, fillsOpeningOf: ['30179']),
];
