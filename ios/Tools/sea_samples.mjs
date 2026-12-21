// The page's own numbers for the wave map, for the app's port to be held to: run
//   node ios/Tools/sea_samples.mjs
// after a change to `seaUnpack` or `seaSolve` in docs/index.html. It evaluates those two functions as the page
// has them (the way tests/page_parity.mjs takes the scoring), solves a few swells over the sea of two spots and
// writes a few dozen cells of each answer to ios/FishForecastTests/Fixtures/sea-samples.json, with the two
// sea files beside it. `SeaTests` in the app's tests then asks the Swift port for the same cells.
import {readFileSync, writeFileSync, copyFileSync} from 'node:fs';
import {dirname, join} from 'node:path';
import {fileURLToPath} from 'node:url';

const root = join(dirname(fileURLToPath(import.meta.url)), '..', '..');
const html = readFileSync(join(root, 'docs', 'index.html'), 'utf8');
const out = join(root, 'ios', 'FishForecastTests', 'Fixtures');

function take(name) {          // the source of `function* name(...) {...}`
  const fn = html.indexOf(`\nfunction* ${name}(`);
  if (fn < 0) throw new Error(`docs/index.html has no ${name}`);
  let depth = 0, i = html.indexOf('{', fn);
  for (; i < html.length; i++) {
    if (html[i] === '{') depth++;
    else if (html[i] === '}' && --depth === 0) break;
  }
  return html.slice(fn, i + 1);
}
const consts = html.split('\n').find(l => l.startsWith('const SEA_KS = '));
if (!consts) throw new Error('docs/index.html has no SEA_KS');
const page = new Function(consts + take('seaUnpack') + take('seaSolve') + '\nreturn {seaUnpack, seaSolve};')();
const run = job => { for (;;) { const step = job.next(); if (step.done) return step.value; } };

const spots = JSON.parse(readFileSync(join(root, 'spots.json'), 'utf8'));
const list = Array.isArray(spots) ? spots : spots.spots;
const cases = [['scheveningen', 315, 7], ['scheveningen', 250, 5], ['imsouane-bay', 315, 14], ['imsouane-bay', 290, 10]];
const result = {from: 'docs/index.html seaUnpack and seaSolve', cases: []};
const fields = new Map();
for (const [id, dir, per] of cases) {
  const spot = list.find(s => s.id === id), lat = spot.beach.lat;
  if (!fields.has(id)) {
    copyFileSync(join(root, 'docs', 'sea', id + '.json'), join(out, `sea-${id}.json`));
    const j = JSON.parse(readFileSync(join(root, 'docs', 'sea', id + '.json'), 'utf8'));
    fields.set(id, run(page.seaUnpack(j, {lat})));
  }
  const F = fields.get(id), sol = run(page.seaSolve(F, dir, per));
  // cells spread over the whole grid, and a row of them through the middle, where the spot and its shore are
  const cells = [], shares = [];
  for (let k = 0; k < 40; k++) cells.push((k * 104729 + 7919) % (F.w * F.h));
  for (let x = 20; x < F.w; x += 40) cells.push((F.h / 2) * F.w + x);
  for (let k = 0; k < 40; k++) shares.push((k * 7919 + 13) % sol.K.length);
  result.cases.push({
    spot: id, lat, dir, per, speed: sol.cmax, cm: F.cm,
    cells: cells.map(i => ({i, mask: F.mask[i], depth: F.depth[i], t: sol.Tx[i] >= 1e30 ? null : sol.Tx[i]})),
    shares: shares.map(i => ({i, k: sol.K[i]})),
    // the whole answer in two numbers, so that a cell nobody sampled cannot differ unseen
    seaCells: F.mask.reduce((n, m) => n + (m ? 0 : 1), 0),
    meanArrival: (() => { let s = 0, n = 0; for (let i = 0; i < sol.Tx.length; i++) if (!F.mask[i] && sol.Tx[i] < 1e30) { s += sol.Tx[i]; n++; } return s / n; })(),
    meanShare: sol.K.reduce((s, v) => s + v, 0) / sol.K.length,
  });
}
writeFileSync(join(out, 'sea-samples.json'), JSON.stringify(result) + '\n');
console.log(`${result.cases.length} swells, ${result.cases.reduce((n, c) => n + c.cells.length + c.shares.length, 0)} samples -> ${join(out, 'sea-samples.json')}`);
