// The texts that reach the iPhone app from docs/design/gear.js, jokes.js and boards.js, written to
// ios/FishForecast/Lang/extra.json so that tools/lang_keys.py counts them among the texts to translate.
// The app looks them up whole (`tr(word:)`), sentence by sentence, or with a number taken out ("%@ s apart").
//   node tools/lang_extra.mjs
import {readFileSync, writeFileSync} from 'node:fs';
import {fileURLToPath} from 'node:url';
import vm from 'node:vm';

const root = fileURLToPath(new URL('..', import.meta.url));
const box = {window: {}};
vm.createContext(box);
for (const f of ['gear.js', 'jokes.js', 'boards.js']) vm.runInContext(readFileSync(`${root}docs/design/${f}`, 'utf8'), box);
const {GEAR, CAM_JOKES, BOARDBOOK} = box.window, out = new Set();
const add = s => { if (typeof s === 'string' && /[A-Za-z]/.test(s)) out.add(s); };
// a text of several sentences is also looked up sentence by sentence (the app glues reasons together)
const sentences = s => { add(s); if (typeof s === 'string') s.split(/(?<=[.!?]) (?=[A-Z0-9])/).forEach(add); };

for (const [k, f] of Object.entries(GEAR.facts)) {
  add(f[0]);
  (f[2] || []).forEach(w => { add(w[1]); if (f[3]) add(f[3].replace('%', w[1])); });
  if (f[3]) add(f[3].replace('%', '%@' + (f[1] ? ' ' + f[1].replace('%', '%%') : '')));      // "12 s apart" is looked up as "%@ s apart"
}
for (const sport of ['surf', 'ski']) {
  add(GEAR[sport].title);
  for (const g of GEAR[sport].groups) {
    add(g.label); add(g.label + ', at a stretch');
    // what a pick says about the day, with its number taken out
    for (const list of [g.day, ...g.items.map(i => i.day)]) (list || []).forEach(([, say]) => add(say.replace(/\{\w+\}/, '%@')));
    for (const item of [...g.items, ...(g.fallback ? [g.fallback] : [])]) {
      add(item.name); add(item.say); sentences(item.text); sentences(item.shines);      // (`shines`: what the stage says of it at its best)
      Object.values(item.why || {}).forEach(pair => pair.forEach(sentences));
    }
  }
}
["The least bad today", "Today's pick", "Just as good", "Would also do", "A stretch", "Not today", "no wind"].forEach(add);
for (const list of Object.values(CAM_JOKES)) for (const [title, line] of list) { add(title); [line].flat().forEach(add); }

// the book of the boards: every text of it is looked up whole. Years and numbers alone are texts too ("1956")
const whole = s => { if (typeof s === 'string' && s) out.add(s); };
for (const [name, b] of Object.entries(BOARDBOOK.BOOK)) {
  whole(name); whole(name.split(',')[0]); whole(b.sum); whole(b.use);
  for (const [, title, why] of b.parts) { whole(title); whole(why); }
  for (const [year, text] of b.past) { whole(year); whole(text); }
  for (const [what, how] of BOARDBOOK.WEIGHT[name]) { whole(what); whole(how); }
  BOARDBOOK.LIKE[name].forEach(whole);
  const ask = BOARDBOOK.ASK[name]; whole(ask.says); ask.more.flat().forEach(whole);
}
// words with another meaning in the book than elsewhere in the app (`tr(word:in:)`), and what its verdict calls a fit
['board|Feels', 'SUP|Paddling', 'Made for it', 'Would do', 'Not on this day'].forEach(whole);

writeFileSync(`${root}ios/FishForecast/Lang/extra.json`, JSON.stringify([...out].sort(), null, 1) + '\n');
console.log(`${out.size} texts from gear.js, jokes.js and boards.js`);
