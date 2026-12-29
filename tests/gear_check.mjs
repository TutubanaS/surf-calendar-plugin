// docs/design/gear.js is edited by hand. This checks that the file is well formed, that every day gets a sensible pick,
// and that the ranking gives the answers a surfer or skier would expect on a set of known days.
//   node tests/gear_check.mjs
import { createRequire } from 'node:module';
import { readFileSync } from 'node:fs';
import { gunzipSync } from 'node:zlib';
const require = createRequire(import.meta.url);
globalThis.window = globalThis;
require('../docs/design/gear.js');
require('../docs/design/jokes.js');
require('../docs/design/gear-view.js');
require('../docs/design/figure.js');
require('../docs/design/ride.js');

const bad = [];
const check = (ok, text) => { if (!ok) bad.push(text); };
const groupOf = (sport, label) => GEAR[sport].groups.find(g => g.label === label);
const ranked = (sport, label, facts) => GEARVIEW.rank(groupOf(sport, label), GEARVIEW.prep(facts));
const top = (sport, label, facts) => ranked(sport, label, facts)[0].item.name;
const scoreOf = (sport, label, name, facts) => ranked(sport, label, facts).find(r => r.item.name === name).score;
const shown = (sport, facts) => GEARVIEW.pick(sport, facts).map(p => p.label);

/* ---- the file is well formed ---- */
for (const sport of ['surf', 'ski']) {
  for (const g of GEAR[sport].groups) {
    const at = `${sport} / ${g.label}`;
    check(g.label && g.items && g.items.length, `${at}: a group needs a label and items`);
    check(new Set(g.items.map(i => i.name)).size === g.items.length, `${at}: two items with the same name`);
    (g.needs || []).concat(g.show || []).forEach(k => check(GEAR.facts[k], `${at}: unknown fact "${k}"`));
    check(!g.needs || (g.fallback && g.fallback.name && g.fallback.text), `${at}: a group with "needs" must say what to show without them ("fallback")`);
    check(!g.unless || groupOf(sport, g.unless), `${at}: "unless" names a group that does not exist`);
    for (const i of g.items) {
      const it = `${at} / ${i.name}`;
      check(i.name && i.text, `${at}: an item without a name or a text`);
      check(/<svg/.test(GEARVIEW.art(i.art)), `${it}: no drawing`);
      check((i.fit != null) !== (i.level != null), `${it}: give either "fit" or "level"`);
      for (const [k, f] of Object.entries(i.fit || {})) {
        check(GEAR.facts[k], `${it}: unknown fact "${k}"`);
        check(Array.isArray(f) && f.length === 4, `${it}: fit.${k} must be four numbers`);
        if (!Array.isArray(f) || f.length !== 4) continue;
        check((f[0] == null) === (f[1] == null) && (f[2] == null) === (f[3] == null), `${it}: fit.${k}: give both numbers of a side, or leave both null`);
        check(f[1] != null || f[2] != null, `${it}: fit.${k} says nothing`);
        const nums = f.filter(v => v != null);
        check(nums.every((v, n) => !n || v >= nums[n - 1]), `${it}: fit.${k} must go up from left to right`);
        const why = (i.why || {})[k] || [];
        check(f[1] == null || why[0], `${it}: no "why" for ${k} too low`);
        check(f[2] == null || why[1], `${it}: no "why" for ${k} too high`);
      }
    }
  }
  for (const g of GEAR[sport].groups) check(GEARVIEW.optionsHTML(sport, g.label, {}).includes('gear-t') || g.optional, `${sport} / ${g.label}: the pop-up has nothing to show on a day without numbers`);
}
check(groupOf('surf', 'Wetsuit').items.every(i => i.say), 'surf / Wetsuit: every item needs "say" for the day\'s sentence');

/* ---- the stage: on the day a thing is shown at its best it has to be the pick, and nothing goes wrong with it ---- */
for (const sport of ['surf', 'ski']) for (const g of GEAR[sport].groups) {
  const some = g.items.some(i => i.shine);
  for (const i of g.items) {
    const it = `${sport} / ${g.label} / ${i.name}`;
    check(!some || i.level != null || i.shine, `${it}: the others of its group have a "shine", it has none`);
    if (!i.shine) continue;
    check(typeof i.shines === 'string' && i.shines.length < 125, `${it}: "shines" has to say in one line when it is at its best`);
    Object.keys(i.shine).forEach(k => check(GEAR.facts[k], `${it}: unknown fact "${k}" in shine`));
    const s = GEARVIEW.stage(sport, g.label, i.name, {...i.shine, wind: Math.max(i.shine.onshore || 0, i.shine.cross || 0, i.shine.offshore || 0)});
    check(top(sport, g.label, s.best) === i.name, `${it}: on its own best day the pick is ${top(sport, g.label, s.best)}`);
    check(s.trouble === null && s.gauges.every(x => x.best.m >= 0.8 && x.best.say), `${it}: something is wrong with it on its own best day`);
  }
}

/* ---- a thing that throws its rider off on the stage says why, and the drawing has a fall for that ---- */
for (const sport of ['surf', 'ski']) for (const g of GEAR[sport].groups) for (const i of g.items) {
  if (!i.shine) continue;
  const calm = {...i.shine, wind: Math.max(i.shine.onshore || 0, i.shine.cross || 0, i.shine.offshore || 0)};
  for (const [k, far] of [['size', 5], ['period', 18], ['onshore', 30], ['cross', 30], ['offshore', 45], ['fresh', 60], ['fresh', 0], ['temp', 12], ['depth', 5], ['gust', 130], ['rain', 9]]) {
    if (calm[k] == null && !(i.fit || {})[k]) continue;
    const s = GEARVIEW.stage(sport, g.label, i.name, {...calm, [k]: far});
    if (s.trouble === 'wild') check(s.cause.some(c => RIDE.falls[sport][c]), `${sport} / ${i.name}: thrown off by ${k} ${far}, and the stage has no fall for ${s.cause}`);
  }
}

/* ---- the wind as the beach feels it ---- */
const near = (a, b) => Math.abs(a - b) < 0.11;
const wp = (speed, from, facing) => GEARVIEW.windParts(speed, from, facing);
check(near(wp(10, 270, 270).onshore, 10) && wp(10, 270, 270).offshore === 0 && near(wp(10, 270, 270).cross, 0), 'windParts: wind from where the beach faces is wind from the sea');
check(near(wp(10, 90, 270).offshore, 10) && wp(10, 90, 270).onshore === 0, 'windParts: wind from behind the beach is wind from the land');
check(near(wp(10, 0, 270).cross, 10) && near(wp(10, 180, 270).cross, 10), 'windParts: wind at a right angle blows along the beach');
check(near(wp(10, 350, 20).onshore, 8.7) && near(wp(10, 350, 20).cross, 5), 'windParts: works across north');

/* ---- surf days ---- */
// angle: where the wind comes from, measured from where the beach faces (0 from the sea, 90 along the beach, 180 from the land)
const surfDay = d => {
  const w = GEARVIEW.windParts(d.wind || 0, d.angle || 0, 0);
  return {size: d.size, period: d.period, wind: d.wind || 0, onshore: w.onshore, cross: w.cross, offshore: w.offshore, water: d.water, air: d.air, sun: d.sun || 0};
};
const board = d => top('surf', 'Board', surfDay(d));
const expectBoard = (what, d, names) => { const got = board(d); check(names.includes(got), `board, ${what}: expected ${names.join(' or ')}, got ${got}`); };
const NONE = 'Leave the board at home', SUP = 'SUP, or a swim';
// sizes are what breaks at the beach, in metres at sea of an 8-second swell (the page converts ocean coasts to it)
expectBoard('flat and calm', {size: 0.15, period: 4, wind: 4, angle: 180}, [SUP]);
expectBoard('flat and windy', {size: 0.2, period: 3, wind: 20, angle: 20}, [NONE]);
expectBoard('knee high and clean', {size: 0.4, period: 9, wind: 5, angle: 180}, ['Longboard']);
expectBoard('knee high with a sea breeze', {size: 0.45, period: 5, wind: 10, angle: 0}, ['Longboard', 'Mid-length']);
expectBoard('waist high and clean', {size: 0.8, period: 8, wind: 6, angle: 180}, ['Fish']);
expectBoard('waist high, long-period and clean', {size: 0.8, period: 13, wind: 4, angle: 180}, ['Fish', 'Mid-length', 'Longboard']);
expectBoard('chest high wind swell, clean', {size: 1.2, period: 6.5, wind: 5, angle: 180}, ['Fish']);
expectBoard('chest high, long-period and clean', {size: 1.35, period: 14, wind: 4, angle: 180}, ['Shortboard']);
expectBoard('waist high onshore mush', {size: 0.8, period: 5, wind: 15, angle: 20}, ['Groveller', 'Mid-length']);
expectBoard('a mediocre Dutch day', {size: 1.2, period: 6, wind: 16, angle: 10}, ['Groveller', 'Mid-length']);
expectBoard('chest high but bumpy', {size: 1.2, period: 8, wind: 12, angle: 0}, ['Groveller', 'Mid-length']);
expectBoard('chest to head high and clean', {size: 1.5, period: 8, wind: 8, angle: 180}, ['Shortboard']);
expectBoard('a good Atlantic day', {size: 1.9, period: 13, wind: 6, angle: 170}, ['Shortboard']);
expectBoard('head high, onshore wind swell', {size: 1.6, period: 7, wind: 15, angle: 0}, ['Groveller', 'Shortboard']);
expectBoard('well overhead, long-period and clean', {size: 2.6, period: 14, wind: 5, angle: 180}, ['Step-up']);
expectBoard('big and clean', {size: 3.6, period: 16, wind: 8, angle: 180}, ['Gun']);
expectBoard('a storm', {size: 3.0, period: 7, wind: 32, angle: 10}, [NONE]);
expectBoard('good waves in a gale from the land', {size: 1.5, period: 9, wind: 30, angle: 180}, ['Shortboard']);
expectBoard('strong wind along the beach', {size: 1.3, period: 7, wind: 20, angle: 90}, ['Groveller', 'Mid-length', 'Shortboard']);
check(scoreOf('surf', 'Board', 'Shortboard', surfDay({size: 1.2, period: 6, wind: 16, angle: 10})) < 0.5, 'board: a shortboard must rank low on a mediocre onshore day');
check(scoreOf('surf', 'Board', 'Shortboard', surfDay({size: 1.5, period: 9, wind: 30, angle: 180})) < 0.8, 'board: a gale from the land must cost a shortboard something');

// the ladder: in clean waves the pick only ever moves up as the waves get bigger
const LADDER = [SUP, 'Longboard', 'Mid-length', 'Fish', 'Groveller', 'Shortboard', 'Step-up', 'Gun'];
{
  let last = 0; const seen = new Set();
  for (let size = 0.1; size <= 4.5; size += 0.05) {
    const got = board({size, period: 10, wind: 4, angle: 180}), n = LADDER.indexOf(got);
    seen.add(got);
    check(n >= last, `board ladder: at ${size.toFixed(2)} m the pick went back to ${got}`);
    last = Math.max(last, n);
  }
  [SUP, 'Longboard', 'Fish', 'Shortboard', 'Step-up', 'Gun'].forEach(b => check(seen.has(b), `board ladder: ${b} is never the pick in clean waves`));
}
// every day of a wide grid: a pick that makes sense
const THIN = ['Shortboard', 'Step-up', 'Gun'], BIG = ['Longboard', 'Mid-length', SUP];
for (const size of [0, 0.2, 0.4, 0.6, 0.8, 1.0, 1.3, 1.6, 2.0, 2.5, 3.2, 4.5]) for (const period of [3, 5, 7, 9, 12, 16]) for (const wind of [0, 6, 12, 20, 30]) for (const angle of [0, 45, 90, 135, 180]) {
  const d = {size, period, wind, angle}, f = surfDay(d), got = board(d), what = `${size} m, ${period} s, ${wind} kn at ${angle}°`;
  check(scoreOf('surf', 'Board', got, f) >= 0.2, `board, ${what}: the pick (${got}) scores under the "leave it at home" line`);
  check(!(size < 0.7 && THIN.includes(got)), `board, ${what}: ${got} in waves this small`);
  check(!(size >= 2.2 && BIG.includes(got)), `board, ${what}: ${got} in waves this big`);
  check(!(f.onshore >= 16 && size < 2 && THIN.concat('Fish').includes(got) && scoreOf('surf', 'Board', got, f) >= 0.5), `board, ${what}: ${got} as a confident pick in blown-out surf`);
  check(!(got === NONE && shown('surf', f).includes('Also')), `also, ${what}: nothing extra to pack when the board stays at home`);
  check(!(size >= 0.6 && size <= 2 && period >= 7 && wind <= 6 && got === NONE), `board, ${what}: clean surfable waves and no board`);
}

// told to stay ashore, a reader is told why, in numbers of the day (the 28th of December 2026 at Scheveningen came without)
{
  const day = surfDay({size: 2.06, period: 7, wind: 22, angle: 13, water: 8.2, air: 10}), tile = GEARVIEW.tiles('surf', day)[0];
  check(tile.name === NONE && tile.stay && /21 kn from the sea/.test(tile.text) && /overhead/.test(tile.text), `stay ashore: the reasons of a stormy Dutch day are missing: ${tile.text}`);
  for (let size = 0; size <= 5; size += 0.25) for (const period of [3, 5, 7, 9, 12, 16]) for (let wind = 0; wind <= 45; wind += 5) for (let angle = 0; angle <= 180; angle += 15) {
    const f = surfDay({size, period, wind, angle, water: 9, air: 8}), what = `${size} m, ${period} s, ${wind} kn at ${angle}°`, said = GEARVIEW.tiles('surf', f);
    check(!/[{}]|NaN|undefined/.test(said.map(t => t.text).join(' ')), `words, ${what}: a number is missing in ${said.map(t => t.text).join(' ')}`);
    if (said[0].stay) check(!/^(And|Nothing in)/.test(said[0].text), `stay ashore, ${what}: no reason is given: ${said[0].text}`);
  }
}
for (const sport of ['surf', 'ski']) for (const g of GEAR[sport].groups) for (const list of [g.day, ...g.items.map(i => i.day)]) for (const [when, say] of list || []) {
  check(Object.keys(when).every(k => GEAR.facts[k]), `${sport} / ${g.label}: unknown fact in "${say}"`);
  check((say.match(/\{\w+\}/g) || []).length <= 1 && (say.match(/\{(\w+)\}/g) || []).every(k => GEAR.facts[k.slice(1, -1)]), `${sport} / ${g.label}: one number a sentence, and a known one: "${say}"`);
}

/* ---- wetsuits and wax ---- */
const suit = d => top('surf', 'Wetsuit', surfDay(Object.assign({size: 1, period: 8}, d)));
const expectSuit = (what, d, names) => { const got = suit(d); check(names.includes(got), `wetsuit, ${what}: expected ${names.join(' or ')}, got ${got}`); };
expectSuit('Dutch winter with wind', {water: 7, air: 4, wind: 15}, ['6/5 hooded']);
expectSuit('9 °C water and a cold wind', {water: 9, air: 6, wind: 15}, ['6/5 hooded', '5/4 with boots']);
expectSuit('spring, calm', {water: 12, air: 12, wind: 3}, ['5/4 with boots']);
expectSuit('autumn', {water: 15, air: 16, wind: 8}, ['4/3 wetsuit']);
expectSuit('Dutch summer', {water: 18, air: 22, wind: 6, sun: 1}, ['3/2 wetsuit']);
expectSuit('Portugal in autumn', {water: 17, air: 20, wind: 8, sun: 1}, ['3/2 wetsuit', '4/3 wetsuit']);
expectSuit('Morocco in winter', {water: 17, air: 19, wind: 6, sun: 1}, ['3/2 wetsuit']);
expectSuit('warm sea', {water: 22, air: 28, wind: 5, sun: 1}, ['Shorty or 2 mm top']);
expectSuit('tropical', {water: 27, air: 30, wind: 5, sun: 1}, ['Boardshorts']);
check(top('surf', 'Wetsuit', {size: 1, period: 8, wind: 5, air: 15}) === 'Check the water first', 'wetsuit: without a water temperature, say so');
const SUITS = groupOf('surf', 'Wetsuit').items.map(i => i.name);          // thinnest first
const thick = d => SUITS.indexOf(suit(d));
for (const air of [-2, 6, 14, 22, 30]) for (const wind of [0, 10, 25]) for (const sun of [0, 1]) {
  let last = SUITS.length;
  for (let water = 1; water <= 30; water += 0.5) {
    const n = thick({water, air, wind, sun});
    check(n <= last, `wetsuit: warmer water (${water} °C, air ${air}, ${wind} kn) must never ask for a thicker suit`);
    check(scoreOf('surf', 'Wetsuit', suit({water, air, wind, sun}), surfDay({size: 1, period: 8, water, air, wind, sun})) >= 0.5, `wetsuit: no suit really fits water ${water} °C, air ${air} °C, ${wind} kn`);
    last = n;
  }
}
for (const water of [4, 9, 14, 19, 24]) for (const air of [0, 10, 20]) {
  check(thick({water, air, wind: 25}) >= thick({water, air, wind: 0}), `wetsuit: more wind must never ask for a thinner suit (water ${water}, air ${air})`);
  check(thick({water, air: air - 10, wind: 10}) >= thick({water, air, wind: 10}), `wetsuit: colder air must never ask for a thinner suit (water ${water}, air ${air})`);
}
const wax = water => top('surf', 'Wax', {water});
check(wax(8) === 'Cold-water wax' && wax(16.5) === 'Cool-water wax' && wax(21) === 'Warm-water wax' && wax(27) === 'Tropical wax', 'wax: 8, 16.5, 21 and 27 °C must give cold, cool, warm and tropical');
for (let water = 0; water <= 32; water += 0.5) check(scoreOf('surf', 'Wax', wax(water), {water}) >= 0.5, `wax: nothing fits ${water} °C`);

/* ---- the extras ---- */
const also = d => (GEARVIEW.pick('surf', surfDay(d)).find(p => p.label === 'Also') || {item: {}}).item.name;
check(also({size: 2.4, period: 12, wind: 5, angle: 180, water: 16, air: 14}) === 'A thicker leash', 'also: overhead waves ask for a thicker leash');
check(also({size: 1.0, period: 8, wind: 5, angle: 180, water: 20, air: 26, sun: 1}) === 'Sunscreen', 'also: a sunny warm day asks for sunscreen');
check(also({size: 1.0, period: 7, wind: 16, angle: 150, water: 7, air: 3}) === 'Earplugs', 'also: cold water and a cold wind ask for earplugs');
check(also({size: 1.0, period: 8, wind: 5, angle: 180, water: 14, air: 10}) === undefined, 'also: an ordinary grey day needs nothing extra');

/* ---- ski days ---- */
const skiDay = d => Object.assign({fresh: 0, depth: 100, temp: -5, feels: -8, gust: 20, rain: 0, bright: 60}, d);
const expectSki = (label, what, d, names) => { const got = top('ski', label, skiDay(d)); check(names.includes(got), `${label.toLowerCase()}, ${what}: expected ${names.join(' or ')}, got ${got}`); };
expectSki('Skis', 'a powder day', {fresh: 30, temp: -8, depth: 150}, ['Powder skis']);
expectSki('Skis', 'a dusting', {fresh: 12, temp: -3}, ['All-mountain skis']);
expectSki('Skis', 'cold and groomed', {fresh: 0, temp: -5, depth: 80}, ['Piste carvers']);
expectSki('Skis', 'spring slush', {fresh: 0, temp: 7, depth: 80}, ['All-mountain skis']);
expectSki('Skis', 'thin cover', {fresh: 0, depth: 10}, ['Rock skis']);
expectSki('Skis', 'new snow, then rain', {fresh: 30, rain: 4, temp: 2}, ['All-mountain skis']);
expectSki('Skis', 'new snow in a storm', {fresh: 30, gust: 95}, ['All-mountain skis']);
expectSki('Snowboard', 'a powder day', {fresh: 30, temp: -8, depth: 150}, ['Powder board']);
expectSki('Snowboard', 'a dusting', {fresh: 12, temp: -3}, ['Directional all-mountain']);
expectSki('Snowboard', 'cold and groomed', {fresh: 0, temp: -5, depth: 80}, ['Stiff carver']);
expectSki('Snowboard', 'spring slush', {fresh: 0, temp: 7, depth: 80}, ['Soft twin']);
expectSki('Snowboard', 'thin cover', {fresh: 0, depth: 10}, ['Rock board']);
expectSki('Goggles', 'bluebird', {bright: 90}, ['Dark lens']);
expectSki('Goggles', 'mixed sky', {bright: 50}, ['All-round lens']);
expectSki('Goggles', 'flat light', {bright: 10}, ['Low-light lens']);
expectSki('Layers', 'rain', {rain: 3, feels: -2}, ['Your most waterproof shell']);
expectSki('Layers', 'bitter cold', {feels: -24}, ['Everything you own']);
expectSki('Layers', 'cold', {feels: -13}, ['Base, fleece, shell']);
expectSki('Layers', 'a normal winter day', {feels: -5}, ['Base, light mid-layer, shell']);
expectSki('Layers', 'mild', {feels: 3}, ['Shell over a base layer']);
const LAYERS = groupOf('ski', 'Layers').items.map(i => i.name).slice(1);      // warmest first, after the rain shell
{
  let last = 0;
  for (let feels = -35; feels <= 12; feels += 0.5) {
    const got = top('ski', 'Layers', skiDay({feels})), n = LAYERS.indexOf(got);
    check(n >= last, `layers: milder (${feels} °C) must never ask for more clothes`);
    last = Math.max(last, n);
  }
}
for (const fresh of [0, 3, 8, 15, 30, 60]) for (const depth of [0, 10, 25, 60, 200]) for (const temp of [-20, -8, -1, 3, 9]) for (const rain of [0, 1, 5]) for (const gust of [10, 50, 100]) for (const bright of [0, 30, 60, 100]) {
  const f = skiDay({fresh, depth, temp, rain, gust, bright, feels: temp - 4}), what = `${fresh} cm new, ${depth} cm deep, ${temp} °C, ${rain} mm rain, gusts ${gust}, light ${bright}`;
  for (const g of GEAR.ski.groups) check(ranked('ski', g.label, f)[0].score >= 0.5, `${g.label.toLowerCase()}, ${what}: nothing really fits`);
  check(!(depth >= 60 && /Rock/.test(top('ski', 'Skis', f) + top('ski', 'Snowboard', f))), `skis, ${what}: rock skis on a deep base`);
  check(!(fresh <= 3 && /Powder/.test(top('ski', 'Skis', f) + top('ski', 'Snowboard', f))), `skis, ${what}: powder gear without new snow`);
}

/* ---- the pop-up and the words ---- */
{
  const f = surfDay({size: 1.2, period: 8, wind: 12, angle: 0, water: 9, air: 6}), html = GEARVIEW.optionsHTML('surf', 'Board', f);
  const order = [...html.matchAll(/<b>([^<]+)<\/b>/g)].map(m => m[1]), list = ranked('surf', 'Board', f).filter((r, n) => !r.level || n === 0).map(r => r.item.name);
  check(order.join('|') === list.join('|'), 'pop-up: the tiles must come in the order of the ranking');
  check(/chest high/.test(GEARVIEW.factsLine(groupOf('surf', 'Board'), GEARVIEW.prep(f))), 'pop-up: the line of numbers says how big the waves are in words');
  check(!/Made for /.test(html), 'pop-up: every reason must come from the file, not from the numbers');
  for (const g of GEAR.surf.groups) check(!/undefined|NaN/.test(GEARVIEW.optionsHTML('surf', g.label, f)), `pop-up, ${g.label}: something is missing in the text`);
  for (const g of GEAR.ski.groups) check(!/undefined|NaN/.test(GEARVIEW.optionsHTML('ski', g.label, skiDay({}))), `pop-up, ${g.label}: something is missing in the text`);
}

/* ---- the person on the stage: every file is there and whole ---- */
for (const what of ['head', 'suit', 'coat']) {
  const at = name => new URL('../docs/design/rider/' + name, import.meta.url), b = gunzipSync(readFileSync(at(what + '.bin.gz'))), n = b.readUInt32LE(0), m = b.readUInt32LE(4), {STEP, BONES} = FIGURE;
  check(b.length === 8 + n * STEP + m * 2, `rider/${what}.bin.gz: ${b.length} bytes do not fit ${n} points and ${m} corners`);
  let x = 0, most = 0; for (let k = 0; k < m; k++) { x = x + b[8 + n * STEP + k] + (b[8 + n * STEP + m + k] << 8) & 65535; most = Math.max(most, x); } check(most < n, `rider/${what}.bin.gz: a corner names a point that is not there`);
  for (let k = 20; k < 24; k++) { x = most = 0; for (let p = 0; p < n; p++) { x = x + b[8 + k * n + p] & 255; most = Math.max(most, x); } check(most < BONES.length, `rider/${what}.bin.gz: a point hangs on a bone that is not there`); }
  for (const name of [what, what + '-n']) check(readFileSync(at(name + '.webp')).toString('latin1', 8, 12) === 'WEBP', `rider/${name}.webp is no picture`);
  if (what === 'head') {      // the curls grow out of it
    const v = new Uint8Array(n * STEP), i = new Uint16Array(m); for (let k = 0, o = 8; k < STEP; k++) for (let p = 0, y = 0; p < n; p++) v[p * STEP + k] = y = y + b[o++] & 255;
    for (let k = 0, y = 0; k < m; k++) i[k] = y = y + b[8 + n * STEP + k] + (b[8 + n * STEP + m + k] << 8) & 65535; FIGURE.here.head = {v, i};
  }
  if (what === 'suit') {      // the whole foot is in its boot, and the boot hangs on the bones of the leg it is on
    const v = new Uint8Array(n * STEP); for (let k = 0, o = 8; k < STEP; k++) for (let p = 0, y = 0; p < n; p++) v[p * STEP + k] = y = y + b[o++] & 255;
    const at = d => p => [0, 2, 4].map(q => d.getInt16(p * STEP + q, true) / 16384), skin = at(new DataView(v.buffer)); let out = 0; for (let p = 0; p < n; p++) { const a = skin(p); if (a[1] > .004 && a[1] < .176 && Math.abs(a[0]) < .3 && FIGURE.boot(a[0] > 0 ? 1 : -1)(...a) > -.002) out++; } check(!out, `figure.js: ${out} points of the foot are not inside the boot`);
    FIGURE.here.suit = {v}; const g = FIGURE.grow('suit'); let r; do r = g.next(); while (!r.done); const m = r.value, place = at(new DataView(m.v.buffer, m.v.byteOffset)), used = new Set(); let odd = 0;
    const boots = m.i.slice(m.parts.boots[0], m.parts.boots[0] + m.parts.boots[1]), curls = m.i.slice(m.parts.curls[0], m.parts.curls[0] + m.parts.curls[1]);
    check(m.v.length / STEP < 65536, 'figure.js: more points than a corner can name'); check(curls.length > 20000 && curls.every(p => BONES[m.v[p * STEP + 20]] === 'head' && place(p)[1] > 1.58 && place(p)[1] < 1.92), 'figure.js: the curls are not on the head');
    for (const p of new Set(boots)) { const o = p * STEP, side = place(p)[0] > 0 ? 'F' : 'B'; let sum = 0; for (let q = 0; q < 4; q++) { const w = m.v[o + 24 + q]; sum += w; if (w) { const bone = BONES[m.v[o + 20 + q]]; used.add(bone); if (!bone.endsWith(side)) odd++; } } if (sum !== 255) odd++; }
    check(!odd && ['calfF', 'footF', 'toeF', 'calfB', 'footB', 'toeB'].every(k => used.has(k)), `figure.js: the boot does not bend with the leg (${odd} points, ${[...used].join(' ')})`); delete FIGURE.here.suit; delete FIGURE.here.head;
  }
}

{      // what is worn on the snow (tools/wear.mjs): every part is there, every corner names a point and every point a bone
  const b = gunzipSync(readFileSync(new URL('../docs/design/rider/snow.bin.gz', import.meta.url))), n = b.readUInt32LE(0), m = b.readUInt32LE(4), {STEP, BONES, WORN} = FIGURE, count = WORN.map((_, k) => b.readUInt32LE(8 + k * 4)), from = 8 + WORN.length * 4;
  const parts = readFileSync(new URL('../tools/wear.mjs', import.meta.url), 'utf8').match(/export const PARTS = \[([^\]]+)\]/)[1].replace(/['\s]/g, '');
  check(WORN.join() === parts, 'figure.js and tools/wear.mjs do not name the same things in the same order'); check(b.length === from + n * STEP + m * 2, `rider/snow.bin.gz: ${b.length} bytes do not fit ${n} points and ${m} corners`);
  check(count.every(c => c > 0 && c % 3 === 0) && count.reduce((a, c) => a + c, 0) === m, 'rider/snow.bin.gz: the parts do not add up'); check(n * 2 < 65536, 'rider/snow.bin.gz: more points than a corner can name');
  let x = 0, most = 0; for (let k = 0; k < m; k++) { x = x + b[from + n * STEP + k] + (b[from + n * STEP + m + k] << 8) & 65535; most = Math.max(most, x); } check(most < n, 'rider/snow.bin.gz: a corner names a point that is not there');
  for (let k = 20; k < 24; k++) { x = most = 0; for (let p = 0; p < n; p++) { x = x + b[from + k * n + p] & 255; most = Math.max(most, x); } check(most < BONES.length, 'rider/snow.bin.gz: a point hangs on a bone that is not there'); }
}

/* ---- the book of the boards: every board on the stage has a page, and it is the board the stage rides ---- */
{
  require('../docs/design/boards.js'); const {BOOK, SOURCES, WEIGHT, LIKE, ASK, verdict} = window.BOARDBOOK, ride = readFileSync(new URL('../docs/design/ride.js', import.meta.url), 'utf8');
  // the sliders between two boards: a clean day with some push is the fish's, a small one either's, a day blown out from the sea the groveller's, and a flat one nobody's
  for (const [v, want] of [[{size: 1.5, period: 10, wind: 6, from: 180}, 'Take the fish.'], [{size: 0.9, period: 9, wind: 6, from: 180}, 'Either one.'], [{size: 1, period: 7, wind: 14, from: 0}, 'Take the groveller.'], [{size: 0.3, period: 4, wind: 30, from: 0}, 'Neither.']])
    for (const two of [['Fish', 'Groveller'], ['Groveller', 'Fish']]) { const got = verdict(...two, v); check(got.startsWith('<b>' + want), `boards.js, sliders at ${JSON.stringify(v)}: ${got.slice(0, 60)}`); }
  for (const i of groupOf('surf', 'Board').items.filter(i => i.shine)) {
    const b = BOOK[i.name]; if (!b) { check(false, `boards.js: nothing about "${i.name}"`); continue; } const row = ride.split('\n').find(l => l.trim().startsWith(`'${i.name}': {l:`)) || '', num = k => +(row.match(new RegExp(`\\b${k}: ([.\\d]+)`)) || [])[1];
    for (const k of ['l', 'w', 't', 'nose', 'rock', 'fins']) check(b[k] === num(k), `boards.js, ${i.name}: ${k} is ${b[k]}, the stage has ${num(k)}`); check(row.includes(`tail: '${b.tail}'`), `boards.js, ${i.name}: another tail than on the stage`);
    check(b.parts.length === 4 && new Set(b.parts.map(p => p[0])).size === 4 && b.parts.every(p => ['nose', 'rail', 'tail', 'fins', 'rocker'].includes(p[0])), `boards.js, ${i.name}: four parts, each in a place of its own`); check(b.past.length > 1 && b.from.length && b.from.every(k => SOURCES[k]), `boards.js, ${i.name}: history and sources`);
    check((WEIGHT[i.name] || []).length > 1 && WEIGHT[i.name].every(([a, b, s]) => a && b && s.length === 2 && s.every(([, t, side, m]) => t > 0 && t < 1 && Math.abs(side) < 1 && m > 0 && m <= 1)), `boards.js, ${i.name}: where the weight lies`);
    check((LIKE[i.name] || []).length === 4 && ASK[i.name] && BOOK[ASK[i.name].with] && ASK[i.name].with !== i.name && ASK[i.name].more.length > 1 && ASK[i.name].more.every(([q, a]) => q.endsWith('?') && a), `boards.js, ${i.name}: its questions`);
    const page = window.BOARDBOOK.html(i.name), ids = [...page.matchAll(/ id="([^"]+)"/g)].map(m => m[1]); check((page.match(/data-weight=/g) || []).length === WEIGHT[i.name].length && (page.match(/class="bb-w8 on"/g) || []).length === 3 && new Set(ids).size === ids.length, `boards.js, ${i.name}: a button for each thing one does, and one of them on the drawing`);
    check(!/undefined|NaN/.test(window.BOARDBOOK.html(i.name)), `boards.js, ${i.name}: something is missing on its page`);
  }
}

for (const k of ['later', 'earlier']) check((CAM_JOKES[k] || []).length && !CAM_JOKES[k].some(j => !j[0] || !j[1]), `jokes.js: "${k}" needs [title, text] pairs`);
if (bad.length) { console.error(bad.slice(0, 60).join('\n') + (bad.length > 60 ? `\n… and ${bad.length - 60} more` : '')); process.exit(1); }
console.log('gear.js and jokes.js: well formed, every day gets a sensible pick, and the known days get the expected ones');
