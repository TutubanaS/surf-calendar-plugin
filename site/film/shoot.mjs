// Shoots the film: every frame of site/film/ as a picture, in a Chrome of its own, then site/film/join.swift makes the
// .mp4 (Apple's own encoder; nothing to install). Run on a Mac:
//   node site/film/shoot.mjs [out.mp4] [voice.m4a] [--at 3,9.5,24]      (--at only takes those moments, as .jpg)
import {spawn, execFileSync} from 'node:child_process';
import {createServer} from 'node:http';
import {mkdirSync, mkdtempSync, readFileSync, writeFileSync, rmSync} from 'node:fs';
import {dirname, join, extname} from 'node:path';
import {fileURLToPath} from 'node:url';
import {tmpdir} from 'node:os';
const here = dirname(fileURLToPath(import.meta.url)), site = join(here, '..'), FPS = 30, W = 432, H = 768, SCALE = 2.5;
const args = process.argv.slice(2), only = args.includes('--at') ? args.splice(args.indexOf('--at'), 2)[1].split(',').map(Number) : null, out = args[0] || join(here, 'out', 'fish-forecast.mp4'), voice = args[1];
const TYPES = {'.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css', '.json': 'application/json', '.webp': 'image/webp', '.jpg': 'image/jpeg', '.mp4': 'video/mp4', '.woff2': 'font/woff2'};
const server = createServer((q, r) => { try { const p = decodeURIComponent(q.url.split('?')[0]), f = join(site, p.endsWith('/') ? p + 'index.html' : p); if (!f.startsWith(site)) throw 0; const b = readFileSync(f); r.writeHead(200, {'content-type': TYPES[extname(f)] || 'application/octet-stream'}); r.end(b); } catch { r.writeHead(404); r.end(); } });
await new Promise(r => server.listen(0, '127.0.0.1', r));
const own = mkdtempSync(join(tmpdir(), 'film-')), frames = join(own, 'frames'); mkdirSync(frames); mkdirSync(dirname(out), {recursive: true});
const chrome = spawn(process.env.CHROME || '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', ['--headless=new', '--remote-debugging-port=0', `--user-data-dir=${join(own, 'chrome')}`, '--use-angle=metal', '--hide-scrollbars', '--no-first-run', 'about:blank'], {stdio: ['ignore', 'ignore', 'pipe']});
const base = await new Promise((ok, no) => { let s = ''; chrome.stderr.on('data', d => { s += d; const m = /ws:\/\/([^/]+)\//.exec(s); if (m) ok('http://' + m[1]); }); chrome.on('exit', () => no(new Error(s))); });
const tab = (await (await fetch(base + '/json')).json()).find(t => t.type === 'page'), ws = new WebSocket(tab.webSocketDebuggerUrl); await new Promise(r => ws.addEventListener('open', r));
let id = 0; const wait = new Map(); ws.addEventListener('message', e => { const m = JSON.parse(e.data); if (m.id) { const [ok, no] = wait.get(m.id); wait.delete(m.id); m.error ? no(new Error(m.error.message)) : ok(m.result); } });
const send = (method, params = {}) => new Promise((ok, no) => { wait.set(++id, [ok, no]); ws.send(JSON.stringify({id, method, params})); });
const run = async code => { const r = await send('Runtime.evaluate', {expression: code, awaitPromise: true, returnByValue: true}); if (r.exceptionDetails) throw new Error(r.exceptionDetails.exception?.description || r.exceptionDetails.text); return r.result.value; };
try {
  await send('Emulation.setDeviceMetricsOverride', {width: W, height: H, deviceScaleFactor: SCALE, mobile: false});
  await send('Page.navigate', {url: `http://127.0.0.1:${server.address().port}/film/#still`});
  for (let i = 0; !(await run('!!window.film').catch(() => false)); i++) { if (i > 200) throw new Error('the film page did not start'); await new Promise(r => setTimeout(r, 100)); }
  const long = await run('film.length'), n = only ? only.length : Math.round(long * FPS), t0 = Date.now();
  // the skiers turn a little with every drawing: a few before the first, so that they stand as they will
  for (let i = 0; i < n; i++) {
    const t = only ? only[i] : i / FPS;
    await run(`new Promise(r => { ${only ? `for (let k = 24; k > 0; k--) film.at(${t} - k / 30);` : ''} film.at(${t}).then(() => requestAnimationFrame(() => requestAnimationFrame(r))); })`);
    const {data} = await send('Page.captureScreenshot', {format: 'jpeg', quality: 97}); writeFileSync(only ? out.replace(/\.mp4$/, '') + `-${t}.jpg` : join(frames, String(i).padStart(5, '0') + '.jpg'), Buffer.from(data, 'base64'));
    if (!only && i % 150 === 149) console.log(`${i + 1} of ${n}, ${Math.round((Date.now() - t0) / 1000)} s`);
  }
  if (!only) execFileSync('swift', [join(here, 'join.swift'), frames, String(FPS), out, ...(voice ? [voice] : [])], {stdio: 'inherit'});
} finally { ws.close(); chrome.kill(); server.close(); await new Promise(r => setTimeout(r, 400)); rmSync(own, {recursive: true, force: true}); }
process.exit(0);
