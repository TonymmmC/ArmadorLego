// Genera lib/domain/catalog_extra.dart a partir de catalog-spec.tsv y de las
// medidas de analyze.mjs (manifest.json) y convert.mjs (origins.json).
// Uso: node gen-catalog.mjs <glbDir> <origins.json> <spec.tsv> <lib/domain> <assets/parts>
import { readFileSync, writeFileSync, copyFileSync, existsSync } from 'node:fs';
import path from 'node:path';

const [glbDir, originsPath, specPath, outDir, partsDir] = process.argv.slice(2);
const manifest = Object.fromEntries(
  JSON.parse(readFileSync(path.join(glbDir, 'manifest.json'), 'utf8')).map(m => [m.id, m]));
const origins = JSON.parse(readFileSync(originsPath, 'utf8'));
const extraFile = path.join(outDir, 'catalog_extra.dart');
const previous = existsSync(extraFile) ? readFileSync(extraFile, 'utf8') : null;
// Las piezas que ya estan en el catalogo se conservan: solo se suman las nuevas.
const have = new Set(
  [...(readFileSync(path.join(outDir, 'brick_catalog.dart'), 'utf8') + (previous ?? '')).matchAll(/id: '([^']+)'/g)].map(m => m[1]));
const MAX_TRIS = 17000;
const MAX_SIDE = 16;
const cats = { bricks: 'bricks', plates: 'plates', tiles: 'tiles', slopes: 'slopes', curves: 'curves',
  round: 'round', windows: 'windows', walls: 'walls', garden: 'garden', special: 'special',
  vehicles: 'vehicles', articulations: 'articulations' };
const shapes = { box: 'box', tile: 'tile', slope: 'slope', round: 'round', window: 'window' };
const f = v => String(+v.toFixed(2));
const esc = s => s.replace(/'/g, "\'");

const lines = [];
const org = [];
const kept = [];
const skipped = [];
const seen = new Set();
for (const raw of readFileSync(specPath, 'utf8').split(/\r?\n/)) {
  if (!raw.trim() || raw.startsWith('#')) continue;
  const [id, name, cat, shape, flag] = raw.trim().split('\t');
  // "libre": pieza que no calza en la cuadricula (articulaciones, soportes,
  // minifiguras). La caja se redondea y no se filtra por medida.
  const libre = flag === 'libre';
  if (have.has(id) || seen.has(id)) continue;
  seen.add(id);
  const m = manifest[id];
  if (!m) { skipped.push(`${id}: sin GLB`); continue; }
  const w = m.bboxMax[0] - m.bboxMin[0], d = m.bboxMax[2] - m.bboxMin[2];
  const h = m.bboxMax[1];
  if (!libre && (Math.abs(w - Math.round(w)) > 0.45 || Math.abs(d - Math.round(d)) > 0.45)) { skipped.push(`${id}: medida ${w.toFixed(2)}x${d.toFixed(2)}`); continue; }
  if (!libre && (m.widthStuds < 1 || m.depthStuds < 1 || m.bodyHeightPlates < 1)) { skipped.push(`${id}: tamano`); continue; }
  if (m.widthStuds > MAX_SIDE || m.depthStuds > MAX_SIDE) { skipped.push(`${id}: grande`); continue; }
  if (m.triangles > MAX_TRIS) { skipped.push(`${id}: ${m.triangles} triangulos`); continue; }
  const ws = Math.max(1, m.widthStuds), ds = Math.max(1, m.depthStuds), hp = Math.max(1, m.bodyHeightPlates);
  const full = ws * ds;
  let cells = '';
  const cl = m.studCells;
  const dup = new Set(cl.map(c => c.join(',')));
  if (!(dup.size === full)) cells = `, studCells: [${cl.map(c => `(${c[0]}, ${c[1]})`).join(', ')}]`;
  let extra = '';
  // Si la caja no mide studs enteros, la pieza solo se importa como pieza fija.
  if (libre && (Math.abs(w - Math.round(w)) > 0.05 || Math.abs(d - Math.round(d)) > 0.05)) extra += ', freeform: true';
  if (m.boundaryStuds?.length) {
    const pts = m.boundaryStuds.map(([x, z]) =>
      `(${Math.round((x - m.bboxMin[0]) * 2)}, ${Math.round((z - m.bboxMin[2]) * 2)})`);
    extra += `, extraStudPoints: [${pts.join(', ')}]`;
  }
  lines.push(`    BrickType(id: '${id}', name: '${esc(name)}', width: ${ws}, depth: ${ds}, heightPlates: ${hp}, category: BrickCategory.${cats[cat]}, shape: BrickShape.${shapes[shape]}${cells}${extra}),`);
  const o = origins[id];
  org.push(`  '${id}': (${f(o.cx)}, ${f(o.cz)}, ${f(o.yb)}),`);
  kept.push(id);
  if (existsSync(path.join(glbDir, id + '.glb'))) copyFileSync(path.join(glbDir, id + '.glb'), path.join(partsDir, id + '.glb'));
}
const body = `final List<BrickType> extraParts = [
${lines.join('\n')}
];

/// Origen LDraw de estas piezas: (cx, cz, yb) en LDU, como en ldraw_origins.dart.
const ldrawOriginsExtra = <String, (double, double, double)>{
${org.join('\n')}
};
`;
if (previous === null) {
  writeFileSync(extraFile,
`// Piezas agregadas al catalogo. Generado por tools/ldraw2glb/gen-catalog.mjs
// con las medidas de analyze.mjs: no editar a mano.
import 'brick_catalog.dart';

` + body);
} else if (kept.length) {
  // Suma las piezas nuevas al final de cada lista, sin tocar las que ya estaban.
  const eol = previous.includes('\r\n') ? '\r\n' : '\n';
  let out = previous.replace(/\r\n/g, '\n');
  const o = out.lastIndexOf('\n};');
  out = out.slice(0, o) + '\n' + org.join('\n') + out.slice(o);
  const l = out.lastIndexOf('\n];');
  out = out.slice(0, l) + '\n' + lines.join('\n') + out.slice(l);
  writeFileSync(extraFile, out.replace(/\n/g, eol));
}
console.log(`piezas: ${kept.length}`);
console.log('omitidas:\n' + skipped.join('\n'));
