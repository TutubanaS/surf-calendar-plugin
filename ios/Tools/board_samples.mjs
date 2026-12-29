// The page's own drawings and verdicts of the book of the boards, for the app's port to be held to: run
//   node ios/Tools/board_samples.mjs
// after a change to docs/design/boards.js or gear.js. It copies boards.js, gear.js and gear-view.js into
// ios/FishForecastTests/Fixtures/, runs them, and writes every line and ellipse of each board's drawing and the
// verdict on a few days to board-samples.json. `BoardBookTests` asks the app for the same.
import {readFileSync, writeFileSync, copyFileSync} from 'node:fs';
import {fileURLToPath} from 'node:url';
import vm from 'node:vm';

const root = fileURLToPath(new URL('../..', import.meta.url)), out = `${root}ios/FishForecastTests/Fixtures/`;
const box = {}; box.window = box; vm.createContext(box);
for (const [from, to] of [['gear.js', 'stage-gear.js'], ['gear-view.js', 'stage-gear-view.js'], ['boards.js', 'boards.js']]) {
  copyFileSync(`${root}docs/design/${from}`, out + to);
  vm.runInContext(readFileSync(out + to, 'utf8'), box);
}
const B = box.BOARDBOOK, numbers = s => (s.match(/-?\d+(\.\d+)?/g) || []).map(Number);
const paths = (svg, kind) => [...svg.matchAll(new RegExp(`<path class="${kind}" d="([^"]*)"`, 'g'))].map(m => numbers(m[1]));
const day = {size: 1.4, period: 7, wind: 14, onshore: 10, cross: 9.8, offshore: 0}, boards = {};
for (const name of Object.keys(B.BOOK)) {
  const html = B.html(name, day), svg = html.slice(html.indexOf('<svg'), html.indexOf('</svg>'));
  const [plan, side] = paths(svg, 'bb-b'), [above, beside] = paths(svg, 'bb-f'), layers = [...svg.matchAll(/<g class="bb-w8[^>]*>(.*?)<\/g>/gs)].map(m => m[1]), does = layers.length / 2;
  boards[name] = {
    plan, side, above, beside, middle: paths(svg, 'bb-k')[0], leads: paths(svg, 'bb-l'),
    numbers: [...svg.matchAll(/<circle class="bb-c" cx="([^"]+)" cy="([^"]+)"/g)].map(m => [+m[1], +m[2]]),
    heat: layers.slice(0, does).map(l => [...l.matchAll(/<ellipse cx="([^"]+)" cy="([^"]+)" rx="([^"]+)" ry="([^"]+)"/g)].map(m => m.slice(1, 5).map(Number))),
    ramp: layers.slice(0, does).map(l => [...l.matchAll(/<radialGradient.*?<\/radialGradient>/g)].map(m => [...m[0].matchAll(/offset="([^"]+)" stop-color="#(\w+)" stop-opacity="([^"]+)"/g)].map(s => [+s[1], parseInt(s[2], 16), +s[3]]))),
    feet: layers.slice(does).map(l => [...l.matchAll(/<ellipse class="bb-foot" cx="([^"]+)" cy="([^"]+)" rx="([^"]+)" ry="([^"]+)"(?: transform="rotate\((-?\d+))?/g)].map(m => [...m.slice(1, 5).map(Number), +(m[5] || 0)])),
    measures: [...html.matchAll(/<dd>(.*?)<\/dd>/g)].map(m => m[1].replace(/<[^>]+>/g, '')),
    question: /<summary>([^<]*)<\/summary>/.exec(html)[1],
    // where the sliders stand to begin with, and how far they go
    sliders: [...html.matchAll(/data-try="(\w+)" min="([^"]+)" max="([^"]+)" step="([^"]+)" value="([^"]+)" aria-valuetext="([^"]+)"/g)].map(m => ({key: m[1], low: +m[2], high: +m[3], step: +m[4], value: +m[5], say: m[6]})),
  };
}
const days = [], verdicts = [];
for (const size of [.3, .9, 1.6, 2.8]) for (const [period, wind, from] of [[5, 20, 0], [9, 6, 180], [13, 12, 90], [7, 30, 130]]) days.push({size, period, wind, from});
for (const one of Object.keys(B.BOOK)) for (const v of days) verdicts.push({one, two: B.ASK[one].with, day: v, html: B.verdict(one, B.ASK[one].with, v)});
writeFileSync(`${out}board-samples.json`, JSON.stringify({day, boards, verdicts}) + '\n');
console.log(`${Object.keys(boards).length} boards, ${verdicts.length} verdicts, ${new Set(verdicts.map(v => /<b>(.*?)<\/b>/.exec(v.html)[1])).size} of them different`);
