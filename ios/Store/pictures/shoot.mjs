// Takes the store pictures out of index.html, in a Chrome of its own: node ios/Store/pictures/shoot.mjs [en nl]   (English alone unless asked)
// They go to ../screenshots/<language>/, 1320 x 2868, as the App Store wants them for a 6.9-inch iPhone.
import {spawn} from 'node:child_process';
import {createServer} from 'node:http';
import {mkdirSync, mkdtempSync, readFileSync, writeFileSync, rmSync} from 'node:fs';
import {dirname, join, extname} from 'node:path';
import {fileURLToPath} from 'node:url';
import {tmpdir} from 'node:os';
const here = dirname(fileURLToPath(import.meta.url)), root = join(here, '../../..'), W = 1320, H = 2868, langs = process.argv.slice(2).length ? process.argv.slice(2) : ['en'];
const NAMES = ['trip', 'swell', 'score', 'cameras', 'sun-and-snow', 'mountain', 'gear', 'calendar', 'widget'];
const TYPES = {'.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css', '.webp': 'image/webp', '.jpg': 'image/jpeg', '.png': 'image/png', '.woff2': 'font/woff2'};
const server = createServer((q, r) => { try { const f = join(root, decodeURIComponent(q.url.split('?')[0])); if (!f.startsWith(root)) throw 0; const b = readFileSync(f); r.writeHead(200, {'content-type': TYPES[extname(f)] || 'application/octet-stream'}); r.end(b); } catch { r.writeHead(404); r.end(); } });
await new Promise(r => server.listen(0, '127.0.0.1', r));
const own = mkdtempSync(join(tmpdir(), 'store-')), chrome = spawn(process.env.CHROME || '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', ['--headless=new', '--remote-debugging-port=0', `--user-data-dir=${own}`, '--use-angle=metal', '--hide-scrollbars', '--no-first-run', 'about:blank'], {stdio: ['ignore', 'ignore', 'pipe']});
const base = await new Promise((ok, no) => { let s = ''; chrome.stderr.on('data', d => { s += d; const m = /ws:\/\/([^/]+)\//.exec(s); if (m) ok('http://' + m[1]); }); chrome.on('exit', () => no(new Error(s))); });
const tab = (await (await fetch(base + '/json')).json()).find(t => t.type === 'page'), ws = new WebSocket(tab.webSocketDebuggerUrl); await new Promise(r => ws.addEventListener('open', r));
let id = 0; const wait = new Map(); ws.addEventListener('message', e => { const m = JSON.parse(e.data); if (m.id) { const [ok, no] = wait.get(m.id); wait.delete(m.id); m.error ? no(new Error(m.error.message)) : ok(m.result); } });
const send = (method, params = {}) => new Promise((ok, no) => { wait.set(++id, [ok, no]); ws.send(JSON.stringify({id, method, params})); }), run = async code => (await send('Runtime.evaluate', {expression: code, returnByValue: true})).result.value;
try {
  await send('Emulation.setDeviceMetricsOverride', {width: W, height: H, deviceScaleFactor: 1, mobile: false});
  for (const lang of langs) {
    const out = join(here, '../screenshots', lang); rmSync(out, {recursive: true, force: true}); mkdirSync(out, {recursive: true});
    await send('Page.navigate', {url: `http://127.0.0.1:${server.address().port}/ios/Store/pictures/index.html?lang=${lang}`}); await new Promise(r => setTimeout(r, 500));
    for (let i = 0; !(await run('document.body && document.body.dataset.ready')); i++) { const bad = await run('document.body && document.body.dataset.failed'); if (bad || i > 300) throw new Error(bad || 'the page did not get ready'); await new Promise(r => setTimeout(r, 200)); }
    for (const [i, name] of NAMES.entries()) {      // (each is shown alone in the window: what lies outside it is not always drawn)
      await run(`document.getElementById('roll').style.marginLeft = '${-i * W}px'`); await new Promise(r => setTimeout(r, 350));
      const {data} = await send('Page.captureScreenshot', {format: 'png', clip: {x: 0, y: 0, width: W, height: H, scale: 1}}); writeFileSync(join(out, `0${i + 1}-${name}.png`), Buffer.from(data, 'base64'));
    }
    console.log(lang, NAMES.length, 'pictures');
  }
} finally { ws.close(); chrome.kill(); server.close(); await new Promise(r => setTimeout(r, 400)); rmSync(own, {recursive: true, force: true}); }
process.exit(0);
