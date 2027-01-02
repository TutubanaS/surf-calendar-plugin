// Holds the page's own scoring (docs/index.html) to surfwindows.py: run `node tests/page_parity.mjs`.
// The page re-scores a single wave model in the browser, so its port of the rules must give the same answers.
import {readFileSync} from 'node:fs';
import {execFileSync} from 'node:child_process';
import {dirname, join} from 'node:path';
import {fileURLToPath} from 'node:url';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const html = readFileSync(join(root, 'docs', 'index.html'), 'utf8');

function take(name) {          // the source of `function name(...) {...}` or a one-line `const name = ...;`
  const fn = html.indexOf(`\nfunction ${name}(`);
  if (fn >= 0) {
    let depth = 0, i = html.indexOf('{', fn);
    for (; i < html.length; i++) {
      if (html[i] === '{') depth++;
      else if (html[i] === '}' && --depth === 0) break;
    }
    return html.slice(fn, i + 1);
  }
  const line = html.split('\n').find(l => l.startsWith(`const ${name} = `));
  if (!line) throw new Error(`docs/index.html has no ${name}`);
  return line;
}

const data = JSON.parse(execFileSync(process.env.PYTHON || 'python', [join(root, 'tests', 'export_cases.py')],
  {encoding: 'utf8', maxBuffer: 64 * 1024 * 1024}));
const names = ['mod', 'angDiff', 'inArc', 'TRAINS', 'reach', 'trainsOf', 'behind', 'surfOf', 'curve', 'wayOut', 'scoreHour'];
const page = new Function('D', names.map(take).join('\n') + '\nreturn {reach, trainsOf, surfOf, scoreHour};')(data.page);

let bad = 0;
const fail = (what, got, want, c) => { if (bad++ < 12) console.error(`MISMATCH ${what}: page ${JSON.stringify(got)}, python ${JSON.stringify(want)}\n   ${JSON.stringify(c)}`); };

for (const c of data.cases) {
  const s = data.spots[c.spot], r = page.surfOf(c.trains, s);
  if (Math.abs(r.sf - c.sf) > 0.011) fail('size', r.sf, c.sf, c);
  if (r.wt !== c.dom[0] || r.wd !== c.dom[1]) fail('dominant train', [r.wt, r.wd], c.dom, c);
  const got = page.scoreHour({sf: c.sf, wt: c.wt, wd: c.wd, wsx: c.wind[0], wg: c.wg, wl: c.wl, wdir: c.wind[1], tl: c.tl, tf: c.tf, wc: c.wc}, s);
  if (Math.abs(got.score - c.score) > 0.05) fail('score', got.score, c.score, c);
  if (got.kind !== c.kind) fail('wind kind', got.kind, c.kind, c);
}
for (const b of data.blocks) {
  const col = k => b.hourly[k] || [];
  const got = page.trainsOf(col, 0, b.model);
  const same = got.length === b.trains.length && got.every((t, i) => t.every((v, j) => Math.abs(v - b.trains[i][j]) < 1e-9));
  if (!same) fail('trains', got, b.trains, b.model);
}
const tides = data.cases.filter(c => c.tl != null && data.spots[c.spot].tide_pref).length, storms = data.cases.filter(c => data.page.rules.thunder.includes(c.wc)).length;
console.log(`${data.cases.length} scoring cases (${tides} with a tide that counts, ${storms} in a thunderstorm) and ${data.blocks.length} model blocks: ${bad ? bad + ' MISMATCHES' : 'the page agrees with surfwindows.py'}`);
process.exit(bad ? 1 : 0);
