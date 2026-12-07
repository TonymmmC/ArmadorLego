// Mide cuadros por segundo durante un gesto en Chrome sin ventana, con
// emulacion de celular y CPU lenta. Uso:
//   node measure.mjs <carpeta-que-contiene-ArmadorLego> <consulta> [cpu=4] [modelo.json]
// La GPU es por software, asi que el valor sirve para comparar versiones,
// no como cifra absoluta de un celular.
import { spawn } from 'node:child_process';
import { createServer } from 'node:http';
import { readFileSync, existsSync, statSync, mkdtempSync } from 'node:fs';
import { tmpdir } from 'node:os';
import path from 'node:path';

const [root, query = '', cpu = '4', model = 'assets/models/ciudad.json'] = process.argv.slice(2);
const PORT = 8099, DEBUG = 9333;
const CHROME = 'C:/Program Files/Google/Chrome/Application/chrome.exe';
const MIME = { '.html': 'text/html', '.js': 'text/javascript', '.json': 'application/json',
  '.wasm': 'application/wasm', '.png': 'image/png', '.glb': 'model/gltf-binary', '.css': 'text/css' };

const server = createServer((req, res) => {
  const url = decodeURIComponent(req.url.split('?')[0]);
  let file = path.join(root, url);
  if (existsSync(file) && statSync(file).isDirectory()) file = path.join(file, 'index.html');
  if (!existsSync(file)) { res.writeHead(404); res.end(); return; }
  res.writeHead(200, { 'content-type': MIME[path.extname(file)] ?? 'application/octet-stream' });
  res.end(readFileSync(file));
}).listen(PORT);

const profile = mkdtempSync(path.join(tmpdir(), 'perf-'));
spawn('cmd', ['/c', 'start', '/low', '/affinity', '3', '""', `"${CHROME}"`,
  '--headless=new', `--remote-debugging-port=${DEBUG}`, `--user-data-dir="${profile}"`,
  '--enable-unsafe-swiftshader', '--use-angle=swiftshader', '--ignore-gpu-blocklist',
  '--disable-background-timer-throttling', '--disable-renderer-backgrounding',
  '--window-size=412,915', 'about:blank'], { shell: true, stdio: 'ignore', windowsHide: true });

const sleep = ms => new Promise(r => setTimeout(r, ms));
let target;
for (let i = 0; i < 60 && !target; i++) {
  await sleep(500);
  try {
    const list = await (await fetch(`http://127.0.0.1:${DEBUG}/json/list`)).json();
    target = list.find(t => t.type === 'page');
  } catch {}
}
if (!target) throw new Error('Chrome no abrio');
const ws = new WebSocket(target.webSocketDebuggerUrl);
await new Promise(r => ws.addEventListener('open', r));
let id = 0; const pending = new Map(); const logs = [];
ws.addEventListener('message', e => {
  const m = JSON.parse(e.data);
  if (m.id && pending.has(m.id)) { pending.get(m.id)(m.result ?? m.error); pending.delete(m.id); }
  if (m.method === 'Runtime.consoleAPICalled')
    logs.push(m.params.args.map(a => a.value ?? a.description).join(' '));
});
const send = (method, params = {}) => new Promise(r => {
  pending.set(++id, r); ws.send(JSON.stringify({ id, method, params }));
});
const evaluate = async expr => (await send('Runtime.evaluate', { expression: expr, returnByValue: true })).result?.value;

await send('Runtime.enable'); await send('Page.enable');
await send('Emulation.setDeviceMetricsOverride', { width: 412, height: 915, deviceScaleFactor: 2.625, mobile: true });
await send('Emulation.setUserAgentOverride', { userAgent:
  'Mozilla/5.0 (Linux; Android 11; SM-T220) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0 Safari/537.36' });
await send('Emulation.setTouchEmulationEnabled', { enabled: true, maxTouchPoints: 5 });
await send('Page.addScriptToEvaluateOnNewDocument', { source:
  `window.__raf=[];(function t(n){window.__raf.push(n);requestAnimationFrame(t)})(0);` });

const base = `http://127.0.0.1:${PORT}/ArmadorLego/`;
await send('Page.navigate', { url: base + 'version.json' });
await sleep(1000);
const json = readFileSync(path.resolve(model), 'utf8');
await evaluate(`localStorage.setItem('armador-lego-3d:construccion', ${JSON.stringify(json)})`);
await send('Emulation.setCPUThrottlingRate', { rate: Number(cpu) });
await send('Page.navigate', { url: base + '?' + query });
await sleep(30000);

const touch = (type, pts) => send('Input.dispatchTouchEvent', { type,
  touchPoints: pts.map((p, i) => ({ x: p[0], y: p[1], id: i })) });
async function gesture(name, fingers, ms) {
  await evaluate('window.__raf.length=0');
  const t0 = Date.now();
  const cx = 206, cy = 420;
  const pos = k => fingers === 1
    ? [[cx + 90 * Math.sin(k), cy + 60 * Math.cos(k)]]
    : [[cx - 60 - 40 * Math.sin(k), cy], [cx + 60 + 40 * Math.sin(k), cy + 20 * Math.cos(k)]];
  await touch('touchStart', pos(0));
  for (let k = 0; Date.now() - t0 < ms; k += 0.05) {
    await touch('touchMove', pos(k)); await sleep(16);
  }
  await touch('touchEnd', []);
  const raf = await evaluate('window.__raf.slice()');
  const secs = (raf.at(-1) - raf[0]) / 1000;
  const gaps = raf.slice(1).map((v, i) => v - raf[i]).sort((a, b) => a - b);
  console.log(`${name}: ${(raf.length / secs).toFixed(1)} fps, p95 ${gaps[Math.floor(gaps.length * 0.95)]?.toFixed(0)} ms`);
}
await evaluate('window.__raf.length=0'); await sleep(3000);
const idle = await evaluate('window.__raf.length');
console.log(`reposo: ${(idle / 3).toFixed(1)} fps`);
await gesture('un dedo', 1, 6000);
await sleep(1500);
await gesture('dos dedos', 2, 6000);
const stats = logs.filter(l => l.startsWith('STATS')).slice(-3);
if (stats.length) console.log(stats.join('\n'));
await send('Browser.close').catch(() => {});
server.close(); process.exit(0);
