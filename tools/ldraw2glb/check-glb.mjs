// Verify .glb files: node check-glb.mjs [dir]. Parses the GLB container directly (no loader needed).
import { readFile, readdir } from 'node:fs/promises';
import path from 'node:path';
const dir = process.argv[2] ?? path.join(path.dirname(new URL(import.meta.url).pathname.replace(/^\//, '')), 'out');
const files = (await readdir(dir)).filter(f => f.endsWith('.glb')).sort();
for (const f of files) {
  const buf = await readFile(path.join(dir, f));
  if (buf.readUInt32LE(0) !== 0x46546c67) throw new Error(`${f}: bad magic`);
  const jsonLen = buf.readUInt32LE(12);
  const gltf = JSON.parse(buf.subarray(20, 20 + jsonLen).toString('utf8'));
  const binStart = 20 + jsonLen + 8;
  const bin = buf.subarray(binStart);
  const meshes = gltf.meshes?.length ?? 0;
  const prims = gltf.meshes.flatMap(m => m.primitives);
  const mats = gltf.materials ?? [];
  const pos = gltf.accessors[prims[0].attributes.POSITION];
  const mn = [Infinity, Infinity, Infinity], mx = [-Infinity, -Infinity, -Infinity];
  const bv = gltf.bufferViews[pos.bufferView];
  const off = (bv.byteOffset ?? 0) + (pos.byteOffset ?? 0);
  const f32 = new Float32Array(bin.buffer.slice(bin.byteOffset + off, bin.byteOffset + off + pos.count * 12));
  for (let i = 0; i < f32.length; i += 3) for (let k = 0; k < 3; k++) { mn[k] = Math.min(mn[k], f32[i + k]); mx[k] = Math.max(mx[k], f32[i + k]); }
  const tris = prims.reduce((s, p) => s + (p.indices !== undefined ? gltf.accessors[p.indices].count / 3 : gltf.accessors[p.attributes.POSITION].count / 3), 0);
  const m = mats[0]?.pbrMetallicRoughness ?? {};
  console.log(`${f} meshes=${meshes} prims=${prims.length} mats=${mats.length} tris=${tris} ` +
    `base=${JSON.stringify(m.baseColorFactor)} rough=${m.roughnessFactor} metal=${m.metallicFactor} ` +
    `min=[${mn.map(v => v.toFixed(3))}] max=[${mx.map(v => v.toFixed(3))}]`);
}
