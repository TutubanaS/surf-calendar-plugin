// The day card in the page's own words, for the app's port to be held to: run
//   node ios/Tools/page_fixtures.mjs
// after a change to `daySummary` or `skiDaySummary` in docs/index.html. It opens the page in a Chrome of its own
// with the fixture's data files in place of the live ones and the clock stopped at the fixture's moment, and writes
// what the page says of every day into ios/FishForecastTests/Fixtures/page.json and lines.json: the headline, the
// lines, and for page.json what to take. The rest of page.json (the lists, the map notes, the camera) stays as it is.
// `later` in lines.json is the same few places at later moments of that day: while a window runs, and after it.
import {createServer} from 'node:http';
import {spawn} from 'node:child_process';
import {readFileSync, writeFileSync, mkdtempSync, rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {dirname, join} from 'node:path';
import {fileURLToPath} from 'node:url';

const root = join(dirname(fileURLToPath(import.meta.url)), '..', '..'), docs = join(root, 'docs');
const fixtures = join(root, 'ios', 'FishForecastTests', 'Fixtures');
const chrome = process.env.CHROME || '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome';

// the functions live inside the page's own closure: a line at its end reads every day of every place out
const mark = "setTimeout(() => document.body.classList.remove('notrans'), 80);";
const reader = `
  const say = {};
  for (const s of D.spots || D.resorts) say[s.id] = getDays(s).map(d => { const x = daySummary(s, d), sport = s.ski ? 'ski' : 'surf';
    return {day: d.key, head: x.head, lines: x.lines.map(l => [l.v, l.text, l.num].join('|')), gearTitle: x.gearPoor ? 'If you go anyway' : GEAR[sport].title, gearWhen: x.gearWhen,
      tiles: x.gear && GEARVIEW.tiles ? GEARVIEW.tiles(sport, x.gear).map(t => t.label + '|' + t.name) : []}; });
  const out = document.createElement('meta'); out.id = 'said'; out.content = btoa(unescape(encodeURIComponent(JSON.stringify(say)))); document.head.append(out);`;

const plain = key => { const [y, m, d] = key.split('-'); return [y, isNaN(m) ? 'JanFebMarAprMayJunJulAugSepOctNovDec'.indexOf(m) / 3 + 1 : +m, +d].join('-'); };      // the page's "2026-Dec-8" and "2026-12-08"

let now = 0, files = {};
const server = createServer((ask, give) => {
  const path = decodeURIComponent(new URL(ask.url, 'http://x').pathname).slice(1) || 'index.html';
  try {
    let body = files[path] ? readFileSync(join(fixtures, files[path])) : path.includes('..') ? null : readFileSync(join(docs, path));
    if (path === 'index.html') {
      const html = body.toString();
      if (html.split(mark).length !== 2) throw new Error('docs/index.html has no single end of its script to read from');
      body = html.replace('<head>', `<head><script>Date.now = () => ${now * 1000};</script>`).replace(mark, () => reader + mark);
    }
    give.writeHead(200, {'Content-Type': path.endsWith('.html') ? 'text/html; charset=utf-8' : path.endsWith('.js') ? 'text/javascript; charset=utf-8' : 'application/octet-stream'});
    give.end(body);
  } catch (e) { if (path === 'index.html') console.error(e.message); give.writeHead(404); give.end(); }
});
await new Promise(ok => server.listen(0, '127.0.0.1', ok));

async function read(world, at, data) {
  now = at; files = {...data, 'design/gear.js': 'gear.js', 'design/gear-view.js': 'gear-view.js', 'design/jokes.js': 'jokes.js'};
  const own = mkdtempSync(join(tmpdir(), 'page-fixtures-'));
  try {
    const html = await new Promise((ok, no) => {
      const p = spawn(chrome, ['--headless=new', `--user-data-dir=${own}`, '--no-first-run', '--disable-gpu', '--host-resolver-rules=MAP * ~NOTFOUND, EXCLUDE 127.0.0.1', '--virtual-time-budget=6000', '--dump-dom', `http://127.0.0.1:${server.address().port}/index.html#mode=${world}`]);
      let s = ''; p.stdout.on('data', d => s += d); p.on('exit', () => ok(s)); p.on('error', no);
    });
    const said = /id="said" content="([^"]+)"/.exec(html);
    if (!said) throw new Error(`the page said nothing for ${world}`);
    return JSON.parse(Buffer.from(said[1], 'base64').toString());
  } finally { rmSync(own, {recursive: true, force: true}); }
}

try {
  const page = JSON.parse(readFileSync(join(fixtures, 'page.json'), 'utf8')), lines = JSON.parse(readFileSync(join(fixtures, 'lines.json'), 'utf8'));
  let heads = 0, changed = 0;
  const first = {'data.js': 'data.js', 'ski.js': 'ski.js'}, second = {'data.js': 'lines-data.js', 'ski.js': 'lines-ski.js'};
  for (const world of ['surf', 'ski']) {
    const said = await read(world, page[world].now, first);
    for (const [id, place] of Object.entries(page[world].places)) place.days.forEach((day, i) => {
      const own = said[id][i];
      if (plain(own.day) !== plain(day.day)) throw new Error(`${id}: ${own.day} is not ${day.day}`);
      heads++; if (own.head !== day.head || own.lines.join() !== day.lines.join()) changed++;
      Object.assign(day, {head: own.head, lines: own.lines, gearTitle: own.gearTitle, gearWhen: own.gearWhen, tiles: own.tiles});
    });
  }
  const card = (said, ids) => Object.fromEntries(ids.map(id => [id, said[id].map(({day, head, lines}) => ({day, head, lines}))]));
  const ids = {surf: Object.keys(lines.surf), ski: Object.keys(lines.ski)};
  for (const world of ['surf', 'ski']) lines[world] = card(await read(world, lines.now, second), ids[world]);
  lines.later = [];
  for (const hours of process.env.LATER ? process.env.LATER.split(',').map(Number) : (lines.hours || [])) {
    const at = lines.now + hours * 3600;
    lines.later.push({now: at, surf: card(await read('surf', at, second), ids.surf), ski: card(await read('ski', at, second), ids.ski)});
  }
  if (process.env.LATER) lines.hours = process.env.LATER.split(',').map(Number);
  writeFileSync(join(fixtures, 'page.json'), JSON.stringify(page, null, 1));
  writeFileSync(join(fixtures, 'lines.json'), JSON.stringify(lines, null, 1));
  console.log(`${heads} day cards in page.json, ${changed} of them say something new; lines.json at ${1 + lines.later.length} moments`);
} finally { server.close(); }
