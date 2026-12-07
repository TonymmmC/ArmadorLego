// Triangulos de cada GLB de un directorio. Uso: node tricount.mjs <dir> [id...]
import { readFileSync, readdirSync } from 'node:fs';
import path from 'node:path';
const [dir, ...only] = process.argv.slice(2);
const out = {};
for (const f of readdirSync(dir).filter(f => f.endsWith('.glb'))) {
  const id = f.slice(0, -4);
  if (only.length && !only.includes(id)) continue;
  const b = readFileSync(path.join(dir, f));
  const j = JSON.parse(b.subarray(20, 20 + b.readUInt32LE(12)).toString());
  let n = 0;
  for (const p of j.meshes.flatMap(m => m.primitives)) {
    n += (p.indices !== undefined ? j.accessors[p.indices].count : j.accessors[p.attributes.POSITION].count) / 3;
  }
  out[id] = n;
}
console.log(JSON.stringify(out));
