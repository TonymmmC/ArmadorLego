// Miniaturas isometricas 3/4 de cada pieza, sin GPU ni navegador.
// Rasteriza la malla del GLB con z-buffer y sombreado suave, y escribe un PNG
// en grises con alfa. La app lo tine con el color de la pieza (multiplicar).
// Uso: node thumbs.mjs <assets/parts> <assets/thumbs> [id ...]
import { readFileSync, writeFileSync, mkdirSync, readdirSync } from 'node:fs';
import { deflateSync } from 'node:zlib';
import path from 'node:path';

const [partsDir, outDir, ...only] = process.argv.slice(2);
mkdirSync(outDir, { recursive: true });
const W = 192, H = 144, SS = 3;
const YAW = (38 * Math.PI) / 180, PITCH = (33 * Math.PI) / 180;
const FILL = 0.8;
const cam = [Math.sin(YAW) * Math.cos(PITCH), Math.sin(PITCH), Math.cos(YAW) * Math.cos(PITCH)];
const norm = v => { const l = Math.hypot(...v) || 1; return v.map(x => x / l); };
const cross = (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
const dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
const fwd = cam.map(x => -x);
const right = norm(cross(fwd, [0, 1, 0]));
const up = cross(right, fwd);
const LIGHT = norm([0.25, 0.9, 0.55]);

function readGlb(file) {
  const buf = readFileSync(file);
  const jl = buf.readUInt32LE(12);
  const gltf = JSON.parse(buf.subarray(20, 20 + jl).toString('utf8'));
  const bin = buf.subarray(20 + jl + 8);
  const dv = new DataView(bin.buffer, bin.byteOffset, bin.byteLength);
  const read = idx => {
    const a = gltf.accessors[idx], bv = gltf.bufferViews[a.bufferView];
    const n = { SCALAR: 1, VEC3: 3 }[a.type];
    const off = (bv.byteOffset ?? 0) + (a.byteOffset ?? 0);
    const stride = bv.byteStride ?? n * (a.componentType === 5126 ? 4 : a.componentType === 5125 ? 4 : 2);
    const out = new Array(a.count * n);
    for (let i = 0; i < a.count; i++) for (let k = 0; k < n; k++) {
      const o = off + i * stride + k * (a.componentType === 5123 ? 2 : 4);
      out[i * n + k] = a.componentType === 5126 ? dv.getFloat32(o, true)
        : a.componentType === 5125 ? dv.getUint32(o, true) : dv.getUint16(o, true);
    }
    return out;
  };
  const pos = [], nor = [];
  for (const prim of gltf.meshes.flatMap(m => m.primitives)) {
    const p = read(prim.attributes.POSITION);
    const n = prim.attributes.NORMAL !== undefined ? read(prim.attributes.NORMAL) : null;
    const idx = prim.indices !== undefined ? read(prim.indices) : [...Array(p.length / 3).keys()];
    for (const i of idx) {
      pos.push(p[i * 3], p[i * 3 + 1], p[i * 3 + 2]);
      nor.push(...(n ? [n[i * 3], n[i * 3 + 1], n[i * 3 + 2]] : [0, 0, 0]));
    }
  }
  return { pos, nor };
}

function render(file) {
  const { pos, nor } = readGlb(file);
  const nv = pos.length / 3;
  // Proyeccion y ajuste al cuadro.
  const sx = new Float64Array(nv), sy = new Float64Array(nv), sd = new Float64Array(nv);
  let x0 = Infinity, x1 = -Infinity, y0 = Infinity, y1 = -Infinity;
  for (let i = 0; i < nv; i++) {
    const v = [pos[i * 3], pos[i * 3 + 1], pos[i * 3 + 2]];
    sx[i] = dot(v, right); sy[i] = dot(v, up); sd[i] = dot(v, cam);
    x0 = Math.min(x0, sx[i]); x1 = Math.max(x1, sx[i]);
    y0 = Math.min(y0, sy[i]); y1 = Math.max(y1, sy[i]);
  }
  const scale = Math.min((W * SS * FILL) / (x1 - x0 || 1), (H * SS * FILL) / (y1 - y0 || 1));
  const cx = (x0 + x1) / 2, cy = (y0 + y1) / 2;
  const PW = W * SS, PH = H * SS;
  const px = i => PW / 2 + (sx[i] - cx) * scale;
  const py = i => PH / 2 - (sy[i] - cy) * scale;
  const depth = new Float32Array(PW * PH).fill(-1e9);
  const shade = new Float32Array(PW * PH);
  const nrm = new Float32Array(PW * PH * 3);
  for (let t = 0; t < nv; t += 3) {
    const a = t, b = t + 1, c = t + 2;
    const ax = px(a), ay = py(a), bx = px(b), by = py(b), qx = px(c), qy = py(c);
    const area = (bx - ax) * (qy - ay) - (qx - ax) * (by - ay);
    if (Math.abs(area) < 1e-9) continue;
    // Normal de cara por si el GLB no trae normales.
    const e1 = [pos[b * 3] - pos[a * 3], pos[b * 3 + 1] - pos[a * 3 + 1], pos[b * 3 + 2] - pos[a * 3 + 2]];
    const e2 = [pos[c * 3] - pos[a * 3], pos[c * 3 + 1] - pos[a * 3 + 1], pos[c * 3 + 2] - pos[a * 3 + 2]];
    const fn = norm(cross(e1, e2));
    const minX = Math.max(0, Math.floor(Math.min(ax, bx, qx))), maxX = Math.min(PW - 1, Math.ceil(Math.max(ax, bx, qx)));
    const minY = Math.max(0, Math.floor(Math.min(ay, by, qy))), maxY = Math.min(PH - 1, Math.ceil(Math.max(ay, by, qy)));
    for (let y = minY; y <= maxY; y++) for (let x = minX; x <= maxX; x++) {
      const X = x + 0.5, Y = y + 0.5;
      const w0 = ((bx - X) * (qy - Y) - (qx - X) * (by - Y)) / area;
      const w1 = ((qx - X) * (ay - Y) - (ax - X) * (qy - Y)) / area;
      const w2 = 1 - w0 - w1;
      if (w0 < 0 || w1 < 0 || w2 < 0) continue;
      const d = w0 * sd[a] + w1 * sd[b] + w2 * sd[c];
      const k = y * PW + x;
      if (d <= depth[k]) continue;
      depth[k] = d;
      let n = [0, 0, 0];
      for (let j = 0; j < 3; j++) n[j] = w0 * nor[a * 3 + j] + w1 * nor[b * 3 + j] + w2 * nor[c * 3 + j];
      n = Math.hypot(...n) < 1e-6 ? fn : norm(n);
      nrm[k * 3] = n[0]; nrm[k * 3 + 1] = n[1]; nrm[k * 3 + 2] = n[2];
    }
  }
  // Sombreado: luz de arriba y de frente, ambiente suave.
  for (let k = 0; k < PW * PH; k++) {
    if (depth[k] <= -1e8) continue;
    const lam = Math.max(0, nrm[k * 3] * LIGHT[0] + nrm[k * 3 + 1] * LIGHT[1] + nrm[k * 3 + 2] * LIGHT[2]);
    const sky = 0.5 + 0.5 * nrm[k * 3 + 1];
    shade[k] = Math.min(1, 0.28 + 0.55 * lam + 0.17 * sky);
  }
  // Bordes: salto de profundidad o de normal.
  const edge = new Uint8Array(PW * PH);
  const thr = 0.35 * (SS / scale) * 12;
  for (let y = 1; y < PH - 1; y++) for (let x = 1; x < PW - 1; x++) {
    const k = y * PW + x;
    if (depth[k] <= -1e8) continue;
    for (const o of [1, PW]) {
      const m = k + o, l = k - o;
      for (const q of [m, l]) {
        if (depth[q] <= -1e8) { edge[k] = 1; continue; }
        const dn = nrm[k * 3] * nrm[q * 3] + nrm[k * 3 + 1] * nrm[q * 3 + 1] + nrm[k * 3 + 2] * nrm[q * 3 + 2];
        if (Math.abs(depth[k] - depth[q]) > thr || dn < 0.35) edge[k] = 1;
      }
    }
  }
  // Reduccion SS x SS con alfa premultiplicado.
  const out = Buffer.alloc(W * H * 2);
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
    let a = 0, g = 0;
    for (let j = 0; j < SS; j++) for (let i = 0; i < SS; i++) {
      const k = (y * SS + j) * PW + x * SS + i;
      if (depth[k] <= -1e8) continue;
      a++;
      g += edge[k] ? shade[k] * 0.55 : shade[k];
    }
    const n = SS * SS;
    out[(y * W + x) * 2] = a ? Math.round((g / a) * 255) : 0;
    out[(y * W + x) * 2 + 1] = Math.round((a / n) * 255);
  }
  return out;
}

const crcTable = new Int32Array(256).map((_, n) => { let c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; return c; });
const crc = b => { let c = -1; for (const x of b) c = crcTable[(c ^ x) & 255] ^ (c >>> 8); return (c ^ -1) >>> 0; };
function png(raw) {
  const chunk = (type, data) => {
    const len = Buffer.alloc(4); len.writeUInt32BE(data.length);
    const td = Buffer.concat([Buffer.from(type), data]);
    const c = Buffer.alloc(4); c.writeUInt32BE(crc(td));
    return Buffer.concat([len, td, c]);
  };
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(W, 0); ihdr.writeUInt32BE(H, 4); ihdr[8] = 8; ihdr[9] = 4;
  const rows = Buffer.alloc((W * 2 + 1) * H);
  for (let y = 0; y < H; y++) raw.copy(rows, y * (W * 2 + 1) + 1, y * W * 2, (y + 1) * W * 2);
  return Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', ihdr),
    chunk('IDAT', deflateSync(rows, { level: 9 })), chunk('IEND', Buffer.alloc(0))]);
}

const ids = only.length ? only : readdirSync(partsDir).filter(f => f.endsWith('.glb')).map(f => f.slice(0, -4));
for (const id of ids) {
  writeFileSync(path.join(outDir, id + '.png'), png(render(path.join(partsDir, id + '.glb'))));
}
console.log(`miniaturas: ${ids.length}`);
