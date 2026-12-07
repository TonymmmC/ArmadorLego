// Genera las tablas Dart a partir de origins.json (salida de convert.mjs con ORIGINS=...).
// Uso: node gen-dart-tables.mjs <origins.json> <ids-del-catalogo.txt> <lib/domain>
//   ldraw_origins.dart    origen LDraw de las piezas del catalogo
//   ldraw_part_sizes.dart caja de las piezas que no estan en el catalogo (caja gris al importar)
import { readFileSync, writeFileSync } from 'node:fs';
import path from 'node:path';

const [originsPath, catalogPath, outDir] = process.argv.slice(2);
const origins = JSON.parse(readFileSync(originsPath, 'utf8'));
const catalog = new Set(readFileSync(catalogPath, 'utf8').split(/\s+/).filter(Boolean));
catalog.add('chasis-4600');
const f = v => String(+v.toFixed(2));

let a = '// Origen LDraw de cada pieza, medido por tools/ldraw2glb/convert.mjs (ORIGINS=...).\n' +
  '// (cx, cz): centro de la huella en LDU; yb: plano inferior en LDU, con y hacia abajo.\n' +
  'const ldrawOrigins = <String, (double, double, double)>{\n';
let b = '// Caja de piezas fuera del catalogo, para dibujarlas como caja gris al importar.\n' +
  '// (ancho, alto, fondo, cx, cz) en LDU, con el centro de la huella en (cx, cz).\n' +
  'const ldrawPartSizes = <String, (double, double, double, double, double)>{\n';
for (const [id, v] of Object.entries(origins)) {
  if (catalog.has(id)) a += `  '${id}': (${f(v.cx)}, ${f(v.cz)}, ${f(v.yb)}),\n`;
  else b += `  '${id.toLowerCase()}': (${f(v.w)}, ${f(v.yb)}, ${f(v.d)}, ${f(v.cx)}, ${f(v.cz)}),\n`;
}
writeFileSync(path.join(outDir, 'ldraw_origins.dart'), a + '};\n');
writeFileSync(path.join(outDir, 'ldraw_part_sizes.dart'), b + '};\n');
