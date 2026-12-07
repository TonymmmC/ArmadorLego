// LDraw part(s) -> .glb using three.js LDrawLoader + GLTFExporter (Node 22).
// Usage: node convert.mjs [LDRAW_ROOT] [OUT_DIR] [partId ...]
// Defaults: C:/ldraw-lib/ldraw  ./out  and the 8 brick/plate ids.
import { readFile, writeFile, mkdir, access } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import path from 'node:path';
import * as THREE from 'three';
import { LDrawLoader } from 'three/examples/jsm/loaders/LDrawLoader.js';
import { GLTFExporter } from 'three/examples/jsm/exporters/GLTFExporter.js';
import { toCreasedNormals } from 'three/examples/jsm/utils/BufferGeometryUtils.js';

// Node has no ProgressEvent; three's FileLoader needs it.
globalThis.ProgressEvent ??= class ProgressEvent extends Event {
  constructor(type, init = {}) { super(type); this.lengthComputable = !!init.lengthComputable; this.loaded = init.loaded ?? 0; this.total = init.total ?? 0; }
};
// Serve file: URLs from disk (LDrawLoader fetches parts through fetch()).
const realFetch = globalThis.fetch;
globalThis.fetch = async (input, init) => {
  const url = typeof input === 'string' ? input : input.url;
  if (url.startsWith('file:')) {
    const buf = await readFile(fileURLToPath(url)); // throws on missing file -> loader tries next location
    return new Response(buf, { status: 200 });
  }
  return realFetch(input, init);
};
// GLTFExporter reads the binary blob via FileReader (browser API).
globalThis.FileReader ??= class FileReader {
  readAsArrayBuffer(blob) { blob.arrayBuffer().then(buf => { this.result = buf; this.onloadend?.(); }); }
  readAsDataURL(blob) { blob.arrayBuffer().then(buf => { this.result = "data:" + blob.type + ";base64," + Buffer.from(buf).toString("base64"); this.onloadend?.(); }); }
};
// Colors are ignored on purpose; silence the missing-material notices.
const realWarn = console.warn;
console.warn = (...a) => { if (!String(a[0]).includes('Material properties for code')) realWarn(...a); };

const HERE = path.dirname(fileURLToPath(import.meta.url));
const ROOT = process.argv[2] ?? 'C:/ldraw-lib/ldraw';
const OUT = process.argv[3] ?? path.join(path.dirname(fileURLToPath(import.meta.url)), 'out');
const DEFAULT_IDS = ['3003', '3001', '3004', '3005', '3022', '3020', '3023', '3024'];
const ids = process.argv.length > 4 ? process.argv.slice(4) : DEFAULT_IDS;
// Calles: el cuerpo mide 4 LDU y la app cuenta alturas en plates de 8 LDU.
// El cuerpo se estira a un plate entero; los studs quedan arriba.
const STRETCH_BODY = new Set(['44336', '44342', '611', '612']);
const SCALE = 1 / 20; // 20 LDU = 1 stud pitch
const CREASE = Math.PI / 6; // 30 degrees

const loader = new LDrawLoader();
const ROOT_URL = 'file:///' + ROOT.replace(/\\/g, '/').replace(/\/?$/, '/');
loader.setPartsLibraryPath(ROOT_URL);
// LOWPOLY=1: usa las primitivas de baja resolucion (p/8) donde existen. Los
// studs y cilindros pasan de 16-48 segmentos a 8.
if (process.env.LOWPOLY) {
  const { readdirSync } = await import('node:fs');
  const map = {};
  for (const f of readdirSync(path.join(ROOT, 'p', '8'))) map[f] = '8/' + f;
  loader.setFileMap(map);
}

function parseLDraw(text) {
  return new Promise((res, rej) => loader.parse(text, res, rej));
}

// Collect triangle positions (raw LDU, LDraw y-down) from all solid meshes.
function collectTriangles(group) {
  group.updateWorldMatrix(true, true);
  const tris = []; // flat array of xyz, 3 vertices per triangle, non-indexed
  group.traverse(o => {
    if (!o.isMesh || o.isLineSegments) return;
    let g = o.geometry.clone().applyMatrix4(o.matrixWorld);
    if (g.index) g = g.toNonIndexed();
    const p = g.attributes.position.array;
    for (let i = 0; i < p.length; i++) tris.push(p[i]);
  });
  return tris;
}

// Signed volume of a triangle soup. Positive = outward-facing (CCW from outside).
function signedVolume(pos) {
  let v = 0;
  for (let i = 0; i < pos.length; i += 9) {
    const ax = pos[i], ay = pos[i + 1], az = pos[i + 2];
    const bx = pos[i + 3], by = pos[i + 4], bz = pos[i + 5];
    const cx = pos[i + 6], cy = pos[i + 7], cz = pos[i + 8];
    v += ax * (by * cz - bz * cy) - ay * (bx * cz - bz * cx) + az * (bx * cy - by * cx);
  }
  return v / 6;
}

async function convert(id) {
  // Piezas compuestas: tools/ldraw2glb/composite/<id>.ldr, referencian piezas de la biblioteca.
  const own = path.join(HERE, 'composite', `${id}.ldr`);
  const ownExists = await access(own).then(() => true, () => false);
  const file = ownExists ? own : path.join(ROOT, 'parts', `${id}.dat`);
  await access(file);
  const text = await readFile(file, 'utf8');
  const group = await parseLDraw(text);
  const raw = collectTriangles(group);
  if (raw.length === 0) throw new Error(`${id}: no triangles`);
  if (STRETCH_BODY.has(id)) {
    for (let i = 1; i < raw.length; i += 3) if (raw[i] > 0) raw[i] *= 2;
  }

  // Caja en coordenadas LDraw: sirve para importar modelos (origins.json).
  let xMin = Infinity, xMax = -Infinity, zMin = Infinity, zMax = -Infinity;
  for (let i = 0; i < raw.length; i += 3) {
    if (raw[i] < xMin) xMin = raw[i];
    if (raw[i] > xMax) xMax = raw[i];
    if (raw[i + 2] < zMin) zMin = raw[i + 2];
    if (raw[i + 2] > zMax) zMax = raw[i + 2];
  }
  const origin = { cx: (xMin + xMax) / 2, cz: (zMin + zMax) / 2 };

  // Raw LDU: y points down, body spans y in [0, h], studs at negative y.
  // Target: y_up = (yMax - y) / 20 puts body bottom at 0. Map (x, y, z) -> (x, -y, -z):
  // a 180 degree rotation about X, det +1, so winding is preserved.
  let yMax = -Infinity;
  for (let i = 1; i < raw.length; i += 3) if (raw[i] > yMax) yMax = raw[i];
  // Piezas compuestas: `0 BASE_Y <y>` fija el plano inferior (LDU, y hacia abajo).
  // Sirve para un vidrio que flota sobre el piso del marco donde encaja.
  const baseY = ownExists ? text.match(/^0 BASE_Y\s+(-?[\d.]+)/m) : null;
  if (baseY) yMax = Number(baseY[1]);
  const pos = new Float32Array(raw.length);
  for (let i = 0; i < raw.length; i += 3) {
    pos[i] = raw[i] * SCALE;
    pos[i + 1] = (yMax - raw[i + 1]) * SCALE;
    pos[i + 2] = -raw[i + 2] * SCALE;
  }

  // Safety net: the outward winding check. Flip all triangles if the volume is negative.
  let flipped = false;
  if (signedVolume(pos) < 0) {
    flipped = true;
    for (let i = 0; i < pos.length; i += 9) {
      for (let k = 0; k < 3; k++) { // swap vertex 1 and 2 of each triangle
        const t = pos[i + 3 + k]; pos[i + 3 + k] = pos[i + 6 + k]; pos[i + 6 + k] = t;
      }
    }
  }

  const geom = new THREE.BufferGeometry();
  geom.setAttribute('position', new THREE.BufferAttribute(pos, 3));
  const smooth = toCreasedNormals(geom, CREASE);
  smooth.computeBoundingBox();

  const mat = new THREE.MeshStandardMaterial({ name: 'LDrawWhite', color: 0xffffff, roughness: 0.3, metalness: 0 });
  const mesh = new THREE.Mesh(smooth, mat);
  mesh.name = `ldraw-${id}`;
  const scene = new THREE.Scene();
  scene.add(mesh);

  const glb = await new Promise((res, rej) =>
    new GLTFExporter().parse(scene, res, rej, { binary: true })
  );
  const outFile = path.join(OUT, `${id}.glb`);
  await mkdir(OUT, { recursive: true });
  if (!process.env.ORIGINS_ONLY) await writeFile(outFile, Buffer.from(glb));
  return { id, outFile, flipped, tris: pos.length / 9, bbox: smooth.boundingBox,
    origin: { ...origin, yb: yMax, w: xMax - xMin, d: zMax - zMin } };
}

const results = [];
const origins = {};
for (const id of ids) {
  try {
    const r = await convert(id);
    results.push(r);
    origins[r.id] = r.origin;
    console.log(`OK ${r.id} -> ${r.outFile} tris=${r.tris} flippedWinding=${r.flipped}`);
  } catch (e) {
    console.error(`FAIL ${id}: ${e.message}`);
    process.exitCode = 1;
  }
}
// Origen LDraw de cada pieza: centro de la huella y plano inferior, en LDU.
// ORIGINS=ruta.json lo guarda.
if (process.env.ORIGINS) await writeFile(process.env.ORIGINS, JSON.stringify(origins, null, 1));
