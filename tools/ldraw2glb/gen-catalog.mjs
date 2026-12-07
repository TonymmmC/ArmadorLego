// Genera lib/domain/catalog_extra.dart a partir de catalog-spec.tsv y de las
// medidas de analyze.mjs (manifest.json) y convert.mjs (origins.json).
// Uso: node gen-catalog.mjs <glbDir> <origins.json> <spec.tsv> <lib/domain> <assets/parts>
import { readFileSync, writeFileSync, copyFileSync, existsSync } from 'node:fs';
import path from 'node:path';

const [glbDir, originsPath, specPath, outDir, partsDir] = process.argv.slice(2);
const manifest = Object.fromEntries(
  JSON.parse(readFileSync(path.join(glbDir, 'manifest.json'), 'utf8')).map(m => [m.id, m]));
const origins = JSON.parse(readFileSync(originsPath, 'utf8'));
const have = new Set(
  [...readFileSync(path.join(outDir, 'brick_catalog.dart'), 'utf8').matchAll(/id: '([^']+)'/g)].map(m => m[1]));
const MAX_TRIS = 17000;
const MAX_SIDE = 16;
const cats = { bricks: 'bricks', plates: 'plates', tiles: 'tiles', slopes: 'slopes', curves: 'curves',
  round: 'round', windows: 'windows', walls: 'walls', garden: 'garden' };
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
  const [id, name, cat, shape] = raw.split('\t');
  if (have.has(id) || seen.has(id)) continue;
  seen.add(id);
  const m = manifest[id];
  if (!m) { skipped.push(`${id}: sin GLB`); continue; }
  const w = m.bboxMax[0] - m.bboxMin[0], d = m.bboxMax[2] - m.bboxMin[2];
  const h = m.bboxMax[1];
  if (Math.abs(w - Math.round(w)) > 0.45 || Math.abs(d - Math.round(d)) > 0.45) { skipped.push(`${id}: medida ${w.toFixed(2)}x${d.toFixed(2)}`); continue; }
  if (m.widthStuds < 1 || m.depthStuds < 1 || m.bodyHeightPlates < 1) { skipped.push(`${id}: tamano`); continue; }
  if (m.widthStuds > MAX_SIDE || m.depthStuds > MAX_SIDE) { skipped.push(`${id}: grande`); continue; }
  if (m.triangles > MAX_TRIS) { skipped.push(`${id}: ${m.triangles} triangulos`); continue; }
  const full = m.widthStuds * m.depthStuds;
  let cells = '';
  const cl = m.studCells;
  const dup = new Set(cl.map(c => c.join(',')));
  if (!(dup.size === full)) cells = `, studCells: [${cl.map(c => `(${c[0]}, ${c[1]})`).join(', ')}]`;
  let extra = '';
  if (m.boundaryStuds?.length) {
    const pts = m.boundaryStuds.map(([x, z]) =>
      `(${Math.round((x - m.bboxMin[0]) * 2)}, ${Math.round((z - m.bboxMin[2]) * 2)})`);
    extra = `, extraStudPoints: [${pts.join(', ')}]`;
  }
  lines.push(`    BrickType(id: '${id}', name: '${esc(name)}', width: ${m.widthStuds}, depth: ${m.depthStuds}, heightPlates: ${m.bodyHeightPlates}, category: BrickCategory.${cats[cat]}, shape: BrickShape.${shapes[shape]}${cells}${extra}),`);
  const o = origins[id];
  org.push(`  '${id}': (${f(o.cx)}, ${f(o.cz)}, ${f(o.yb)}),`);
  kept.push(id);
  if (existsSync(path.join(glbDir, id + '.glb'))) copyFileSync(path.join(glbDir, id + '.glb'), path.join(partsDir, id + '.glb'));
}
writeFileSync(path.join(outDir, 'catalog_extra.dart'),
`// Piezas agregadas al catalogo. Generado por tools/ldraw2glb/gen-catalog.mjs
// con las medidas de analyze.mjs: no editar a mano.
import 'brick_catalog.dart';

final List<BrickType> extraParts = [
${lines.join('\n')}
];

/// Origen LDraw de estas piezas: (cx, cz, yb) en LDU, como en ldraw_origins.dart.
const ldrawOriginsExtra = <String, (double, double, double)>{
${org.join('\n')}
};
`);
console.log(`piezas: ${kept.length}`);
console.log('omitidas:\n' + skipped.join('\n'));
