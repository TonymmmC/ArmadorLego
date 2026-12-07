// Analyze .glb parts in out/: bbox, footprint, body height in plates, stud cells.
// Usage: node analyze.mjs [outDir]   -> writes out/manifest.json and prints a table.
import { readFile, readdir, writeFile } from 'node:fs/promises';
import path from 'node:path';

const dir = process.argv[2] ?? path.join(path.dirname(new URL(import.meta.url).pathname.replace(/^\//, '')), 'out');
const SKIP = new Set(['3811']);
const STUD_H = 0.2;   // stud height above body top (LDU 4 -> 0.2 stud units)
const PLATE_H = 0.4;  // 1 plate = 0.4 stud units
const EPS = 0.01;

function readPositions(buf) {
  if (buf.readUInt32LE(0) !== 0x46546c67) throw new Error('bad GLB magic');
  const jsonLen = buf.readUInt32LE(12);
  const gltf = JSON.parse(buf.subarray(20, 20 + jsonLen).toString('utf8'));
  const bin = buf.subarray(20 + jsonLen + 8);
  const prims = gltf.meshes.flatMap(m => m.primitives);
  const pos = gltf.accessors[prims[0].attributes.POSITION];
  const bv = gltf.bufferViews[pos.bufferView];
  const off = (bv.byteOffset ?? 0) + (pos.byteOffset ?? 0);
  const stride = bv.byteStride ?? 12;
  const out = new Float32Array(pos.count * 3);
  const dv = new DataView(bin.buffer, bin.byteOffset, bin.byteLength);
  for (let i = 0; i < pos.count; i++) for (let k = 0; k < 3; k++)
    out[i * 3 + k] = dv.getFloat32(off + i * stride + k * 4, true);
  let tris = 0;
  for (const p of prims) tris += (p.indices !== undefined ? gltf.accessors[p.indices].count : pos.count) / 3;
  return { p: out, tris };
}

const files = (await readdir(dir)).filter(f => f.endsWith('.glb')).sort();
const manifest = [];
for (const f of files) {
  const id = f.replace(/\.glb$/, '');
  if (SKIP.has(id)) continue;
  const { p, tris } = readPositions(await readFile(path.join(dir, f)));
  const mn = [Infinity, Infinity, Infinity], mx = [-Infinity, -Infinity, -Infinity];
  for (let i = 0; i < p.length; i += 3) for (let k = 0; k < 3; k++) {
    if (p[i + k] < mn[k]) mn[k] = p[i + k];
    if (p[i + k] > mx[k]) mx[k] = p[i + k];
  }
  const yTop = mx[1];
  // Stud test: a top-level vertex away from the footprint edge with a vertex directly
  // below it at yTop - 0.2 (stud base). Edge rims of tiles are excluded by the edge margin.
  const nV = p.length / 3;
  const EDGE = 0.1;
  const isInterior = (x, z) => x > mn[0] + EDGE && x < mx[0] - EDGE && z > mn[2] + EDGE && z < mx[2] - EDGE;
  const basePts = new Set();
  for (let v = 0; v < nV; v++) if (Math.abs(p[v * 3 + 1] - (yTop - STUD_H)) < EPS)
    basePts.add(p[v * 3].toFixed(2) + ',' + p[v * 3 + 2].toFixed(2));
  const hasStudBase = (() => {
    for (let v = 0; v < nV; v++) {
      const x = p[v * 3], y = p[v * 3 + 1], z = p[v * 3 + 2];
      if (Math.abs(y - yTop) < EPS && isInterior(x, z) && basePts.has(x.toFixed(2) + ',' + z.toFixed(2))) return true;
    }
    return false;
  })();
  const bodyTop = hasStudBase ? yTop - STUD_H : yTop;
  const widthStuds = Math.round(mx[0] - mn[0]);
  const depthStuds = Math.round(mx[2] - mn[2]);
  // Stud vertices: above body top. Map to cell, clamp to footprint.
  // Cluster stud-top vertices into stud centers (single linkage, radius 0.3 stud units).
  // A stud centered on a grid line (e.g. the center of a 2x2 footprint) would otherwise
  // be counted in all four cells it touches; those go to boundaryStuds instead.
  const tops = [];
  for (let i = 0; i < p.length; i += 3)
    if (p[i + 1] > bodyTop + 0.05 && isInterior(p[i], p[i + 2])) tops.push([p[i] - mn[0], p[i + 2] - mn[2]]);
  const parent = tops.map((_, i) => i);
  const find = i => (parent[i] === i ? i : (parent[i] = find(parent[i])));
  // Buckets of 0.3 keep the clustering near-linear on road plates and baseplates.
  const buckets = new Map();
  tops.forEach((t, i) => {
    const key = Math.floor(t[0] / 0.3) + ',' + Math.floor(t[1] / 0.3);
    if (!buckets.has(key)) buckets.set(key, []);
    buckets.get(key).push(i);
  });
  tops.forEach((t, a) => {
    const bx = Math.floor(t[0] / 0.3), bz = Math.floor(t[1] / 0.3);
    for (let dx = -1; dx <= 1; dx++) for (let dz = -1; dz <= 1; dz++)
      for (const b of buckets.get((bx + dx) + ',' + (bz + dz)) ?? [])
        if (b > a && Math.hypot(t[0] - tops[b][0], t[1] - tops[b][1]) < 0.3) parent[find(a)] = find(b);
  });
  const groups = new Map();
  tops.forEach((t, i) => { const r = find(i); if (!groups.has(r)) groups.set(r, []); groups.get(r).push(t); });
  const cells = new Set();
  const boundaryStuds = [];
  const onGrid = v => Math.abs(v - Math.round(v)) < 0.05;
  for (const g of groups.values()) {
    const cx = g.reduce((s, t) => s + t[0], 0) / g.length;
    const cz = g.reduce((s, t) => s + t[1], 0) / g.length;
    if (onGrid(cx) || onGrid(cz)) {
      boundaryStuds.push([+(cx + mn[0]).toFixed(2), +(cz + mn[2]).toFixed(2)]);
      continue;
    }
    const ci = Math.min(Math.max(Math.floor(cx), 0), widthStuds - 1);
    const cj = Math.min(Math.max(Math.floor(cz), 0), depthStuds - 1);
    cells.add(`${ci},${cj}`);
  }
  const studCells = [...cells].map(s => s.split(',').map(Number)).sort((a, b) => a[1] - b[1] || a[0] - b[0]);
  manifest.push({
    id,
    bboxMin: mn.map(v => +v.toFixed(3)),
    bboxMax: mx.map(v => +v.toFixed(3)),
    triangles: tris,
    widthStuds,
    depthStuds,
    bodyHeightPlates: Math.round(bodyTop / PLATE_H),
    studCells,
    ...(boundaryStuds.length ? { boundaryStuds } : {}),
    centered: Math.abs(mn[0] + mx[0]) <= 0.05 && Math.abs(mn[2] + mx[2]) <= 0.05,
  });
}

await writeFile(path.join(dir, 'manifest.json'), JSON.stringify(manifest, null, 2) + '\n');
console.log('id\tw x d\th(plates)\tstuds\ttris\tcentered\tstudCells');
for (const m of manifest) {
  console.log([m.id, `${m.widthStuds}x${m.depthStuds}`, m.bodyHeightPlates, m.studCells.length, m.triangles,
    m.centered, JSON.stringify(m.studCells)].join('\t'));
}
