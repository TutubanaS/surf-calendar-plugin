/* Picks and draws the recommendations in gear.js. Used by the forecast page and by design/index.html. */
window.GEARVIEW = (() => {
  const esc = t => String(t).replace(/[&<>"]/g, c => ({'&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;'}[c]));
  const F = () => (window.GEAR || {}).facts || {};
  const groups = sport => ((window.GEAR || {})[sport] || {groups: []}).groups;
  const prep = facts => (window.GEAR && GEAR.derive ? GEAR.derive(Object.assign({}, facts)) : Object.assign({}, facts));
  // how well one number suits an item: 1 inside "at its best", 0 outside "does not work", a straight line between
  function member(v, f) {
    if (f[1] != null && v < f[1]) return f[0] == null || f[0] >= f[1] ? 0 : Math.max(0, (v - f[0]) / (f[1] - f[0]));
    if (f[2] != null && v > f[2]) return f[3] == null || f[3] <= f[2] ? 0 : Math.max(0, (f[3] - v) / (f[3] - f[2]));
    return 1;
  }
  // one item against the day: the parts multiplied, and the numbers that cost it something, worst first
  function rate(item, facts) {
    if (item.level != null) return {item, score: item.level, miss: 0, costs: [], level: true};
    const costs = Object.keys(item.fit || {}).filter(k => facts[k] != null).map(k => {
      const f = item.fit[k], v = facts[k], side = f[1] != null && v < f[1] ? 0 : 1;
      // how far past "does not work" the number is, in widths of the slope: it orders the items that all score nothing
      const miss = side === 0 ? (f[0] != null && v < f[0] ? (f[0] - v) / Math.max(0.01, f[1] - f[0]) : 0) : (f[3] != null && v > f[3] ? (v - f[3]) / Math.max(0.01, f[3] - f[2]) : 0);
      return {key: k, m: member(v, f), side, miss};
    });
    return {item, score: costs.reduce((a, c) => a * c.m, 1), miss: costs.reduce((a, c) => a + c.miss, 0), costs: costs.filter(c => c.m < 1).sort((x, y) => x.m - y.m || y.miss - x.miss)};
  }
  // a whole group, best first (equal scores keep the order of the file); facts must have been through prep()
  function rank(g, facts) {
    if ((g.needs || []).some(k => facts[k] == null)) return g.fallback ? [{item: g.fallback, score: null, costs: []}] : [];
    return g.items.map((item, n) => Object.assign(rate(item, facts), {n})).sort((x, y) => y.score - x.score || x.miss - y.miss || x.n - y.n);
  }
  // the tiles on the card: the best of every group. An optional group needs its best to reach one half, and a group
  // with "unless" is left out when that other group's pick is its "level" item (nothing to pack when the board stays home)
  const pick = (sport, raw) => {
    const facts = prep(raw), tops = {};
    groups(sport).forEach(g => { tops[g.label] = rank(g, facts)[0]; });
    return groups(sport).filter(g => tops[g.label] && !(g.optional && tops[g.label].score < 0.5) && !(g.unless && tops[g.unless] && tops[g.unless].level))
      .map(g => ({label: g.label, item: tops[g.label].item, score: tops[g.label].score, row: tops[g.label], facts}));
  };
  // what the day has to do with it: the sentences of a "day" list whose numbers hold, the first `most` of them
  const holds = (when, facts) => Object.keys(when).every(k => facts[k] != null && (when[k][0] == null || facts[k] >= when[k][0]) && (when[k][1] == null || facts[k] < when[k][1]));
  const ofDay = (list, facts, most = 1) => (list || []).filter(([when]) => holds(when, facts)).slice(0, most)
    .map(([, say]) => say.replace(/\{(\w+)\}/g, (_, k) => String(Math.round(facts[k])).replace('-', '−'))).join(' ');
  // a pick in words: why it is this one today, and what it is (`brief`: on a tile, where the first is enough). Told to leave
  // the board at home, a reader gets the reasons and nothing else.
  function told(g, item, facts, brief) {
    const today = ofDay(item.day, facts, item.level != null ? 2 : 1), all = ofDay(g && g.day, facts);
    if (item.level != null || brief && today) return today || item.text;
    return [all, today, item.text].filter(Boolean).join(' ');
  }
  // a pick that only half fits: the best there is, and the day's tile should say so
  const shaky = r => !r.level && r.score != null && r.score < 0.5;
  // a number in words, for the facts that have a scale of them ("chest high")
  const words = (k, v) => { const sc = (F()[k] || [])[2]; return sc ? (sc.find(w => w[0] == null || v < w[0]) || sc[sc.length - 1])[1] : null; };
  const num = (k, v) => (k === 'size' ? v.toFixed(1) : String(Math.round(v))).replace('-', '−') + ((F()[k] || [])[1] ? ' ' + F()[k][1] : '');
  const rangeText = (k, f) => {
    const best = f[1] != null && f[2] != null ? `${num(k, f[1])} to ${num(k, f[2])}` : f[1] != null ? `${num(k, f[1])} or more` : `up to ${num(k, f[2])}`;
    const off = [f[0] != null && f[1] != null ? `below ${num(k, f[0])}` : '', f[3] != null && f[2] != null ? `above ${num(k, f[3])}` : ''].filter(Boolean).join(' or ');
    return `${(F()[k] || [k])[0]} ${best}` + (off ? ` (no use ${off})` : '');
  };
  // "at its best with waves at the beach 0.6 to 1.1 m (no use below 0.4 m or above 1.9 m); …": an item's rules in words
  const fitText = item => item.level != null ? 'the pick when nothing else reaches ' + Math.round(item.level * 100) + ' %'
    : 'at its best with ' + Object.keys(item.fit || {}).map(k => rangeText(k, item.fit[k])).join('; ');
  // why an item is not the pick: what its worst number costs it, and a second one when that also hurts
  function whyNot(r, facts) {
    if (r.level) return r.item.text;
    const say = c => (r.item.why && r.item.why[c.key] && r.item.why[c.key][c.side]) || `Made for ${rangeText(c.key, r.item.fit[c.key])}.`;
    if (!r.costs.length) return r.item.text;
    const first = say(r.costs[0]), second = r.costs[1] && r.costs[1].m < 0.5 ? say(r.costs[1]) : '';
    return first + (second && second !== first ? ' ' + second : '');
  }
  // the numbers a group was judged on, as one line for the pop-up: "waves chest high · 12 s apart · solid push · 4 kn from the land"
  function factsLine(g, facts) {
    const keys = g.show || [...new Set(g.items.flatMap(i => Object.keys(i.fit || {})))], parts = /^(onshore|cross|offshore)$/;
    const out = keys.filter(k => facts[k] != null && F()[k] && F()[k][3] && (facts[k] >= 0.5 || !parts.test(k))).map(k => F()[k][3].replace('%', words(k, facts[k]) || num(k, facts[k])));
    if (keys.some(k => parts.test(k) && facts[k] != null) && !keys.some(k => parts.test(k) && facts[k] >= 0.5)) out.push('no wind');
    return out.join(' · ');
  }
  const grade = (r, n, top) => n === 0 ? (shaky(r) ? 'The least bad today' : "Today's pick") : r.score >= Math.min(0.8, top) && r.score >= 0.8 ? 'Just as good' : r.score >= 0.5 ? 'Would also do' : r.score >= 0.2 ? 'A stretch' : 'Not today';
  // The whole group from best to worst, as data: what each row is called today, its text (the pick keeps its own,
  // with what holds it back when it is not a full fit; the others say why they lost) and its score. When the pick
  // is "leave it at home", nothing below it is offered as a second choice: every other row reads "Not today".
  function options(sport, label, raw) {
    const g = groups(sport).find(x => x.label === label), facts = prep(raw);
    if (!g) return null;
    const list = rank(g, facts).filter((r, n) => !r.level || n === 0), top = list.length ? list[0].score : 0, home = !!(list[0] && list[0].level);
    return {label, facts: factsLine(g, facts), rows: list.map((r, n) => {
      const text = n === 0 && !shaky(r) ? told(g, r.item, facts) + (r.level ? '' : r.costs.length && r.score < 0.8 ? ' ' + whyNot(r, facts) : '') : r.score >= 0.8 && !r.costs.length ? r.item.text : whyNot(r, facts);
      return {grade: n > 0 && home ? 'Not today' : grade(r, n, top), name: r.item.name, text, art: r.item.art, score: r.score, on: n === 0, off: n > 0 && (home || r.score < 0.2)};
    })};
  }
  // the pop-up: that list, each row with a bar. `own` ({name of a kind: what the reader calls theirs}) marks what they have
  // (`stage`: the rows whose thing has a day to be shown on are buttons that open the stage, see stage() below)
  function optionsHTML(sport, label, raw, own = {}, stage) {
    const o = options(sport, label, raw);
    if (!o) return '';
    return `<p class="gear-f">${esc(o.facts)}</p><div class="gear-o">` + o.rows.map(r => {
      const bar = r.score == null ? '' : `<i class="gear-m" aria-hidden="true"><i style="width:${Math.round(r.score * 100)}%"></i></i>`;
      return tile(r.grade, r).replace('</b>', own[r.name] ? `</b><em class="gear-y">Yours: ${esc(own[r.name])}</em>` : '</b>').replace('class="gear-t"', `class="gear-t${r.on ? ' on' : r.off ? ' off' : ''}"`).replace('</p></div></div>', `</p>${bar}</div></div>`);
    }).map((row, n) => stage && staged(sport, label, o.rows[n].name) ? row.replace('<div', `<button type="button" data-ride="${esc(o.rows[n].name)}"`).replace(/<\/div>$/, '<svg class="gear-go" viewBox="0 0 24 24" aria-hidden="true"><path d="M9 6l6 6-6 6"/></svg></button>') : row).join('') + '</div>';
  }
  // ---- the stage beside the ranking (design/ride.js draws it): one thing on the day it was made for ("shine"), and on this one
  const find = (sport, label, name) => (groups(sport).find(g => g.label === label) || {items: []}).items.find(i => i.name === name);
  const staged = (sport, label, name) => { const g = groups(sport).find(x => x.label === label), i = find(sport, label, name); return !!(g && i && (i.shine || i.level != null && g.items.some(x => x.shine))); };
  const ENDS = {size: [0, 3], push: [0, 2.6], period: [2, 18], onshore: [0, 30], cross: [0, 30], offshore: [0, 40], wind: [0, 40], fresh: [0, 50], depth: [0, 120], temp: [-15, 12], gust: [0, 120], rain: [0, 10]};
  // what goes wrong with it on a day, for the drawing: 'weak' (it never gets going), 'wild' (it throws you off), null when it would do
  function trouble(r, facts) {
    if (r.level) return 'empty';
    if (r.score >= 0.5 || !r.costs.length) return null;
    const c = r.costs[0];
    if (facts.size != null) return facts.size < 0.35 || c.side === 0 && (c.key !== 'period' || facts.size < 1.5) ? 'weak' : 'wild';
    return c.key === 'depth' ? (c.side ? null : 'wild') : c.key === 'fresh' || c.key === 'temp' ? (c.side ? 'wild' : 'weak') : c.key === 'gust' ? 'wild' : 'weak';
  }
  // and the numbers behind it, worst first, with a sign for too much or too little: the drawing picks the fall that belongs to them
  const cause = r => r.costs.filter(c => c.m < 0.5 || c === r.costs[0]).map(c => c.key + (c.side ? '+' : '-'));
  function stage(sport, label, name, raw) {
    const g = groups(sport).find(x => x.label === label), item = find(sport, label, name), facts = prep(raw), r = rate(item, facts);
    if (r.level) return {name, facts, trouble: 'empty', cause: [], text: told(g, item, facts), gauges: []};
    const s = item.shine, best = prep({onshore: 0, cross: 0, offshore: 0, wind: Math.max(s.onshore || 0, s.cross || 0, s.offshore || 0), ...s});
    const say = (k, v) => k === 'push' ? words(k, v) : k === 'size' ? `${num(k, v)}, ${words(k, v)}` : num(k, v);
    // the wind is told once: from the sea or as a whole, whichever suits the thing less on this day
    const spare = !item.fit.wind || !item.fit.onshore ? null : member(facts.wind, item.fit.wind) < member(facts.onshore, item.fit.onshore) ? 'onshore' : 'wind';
    const gauges = Object.keys(item.fit).filter(k => k !== spare && facts[k] != null && best[k] != null).map(k => {
      const f = item.fit[k], [lo, top] = ENDS[k], hi = k === 'size' && (f[2] || f[1]) > 2 ? 5 : top, at = v => Math.max(0, Math.min(1, (v - lo) / (hi - lo)));
      return {key: k, label: F()[k][0], fit: [lo, ...f.filter(v => v != null && v > lo && v < hi), hi].map(v => [at(v), member(v, f)]), best: {at: at(best[k]), say: say(k, best[k]), m: member(best[k], f)}, day: {at: at(facts[k]), say: say(k, facts[k]), m: member(facts[k], f)}};
    });
    return {name, best, facts, trouble: trouble(r, facts), cause: cause(r), text: item.shines || item.text, why: r.costs.length && r.score < 0.8 ? whyNot(r, facts) : [ofDay(g.day, facts), ofDay(item.day, facts)].filter(Boolean).join(' ') || item.text, gauges};
  }

  // the wind as the beach feels it: what blows from the sea, along the beach and from the land (same units as the speed)
  function windParts(speed, from, facing) {
    const rel = (((from - facing) % 360) + 540) % 360 - 180, c = Math.cos(rel * Math.PI / 180), r = x => Math.round(x * 10) / 10;
    return {onshore: r(Math.max(0, speed * c)), offshore: r(Math.max(0, -speed * c)), cross: r(Math.abs(speed * Math.sin(rel * Math.PI / 180)))};
  }

  // a board seen from above: length and width 0..1, a tail shape, and a blunt nose for snowboards
  function outline(len, wide, tail, blunt) {
    const L = 16 + 28 * len, hw = 3 + 7.5 * wide, t = 24 - L / 2, b = 24 + L / 2, f = n => n.toFixed(1);
    const nose = blunt ? `M24 ${f(t)}C${f(24 + hw * 0.9)} ${f(t)} ${f(24 + hw)} ${f(t + L * 0.12)} ${f(24 + hw)} ${f(t + L * 0.3)}L${f(24 + hw * 0.92)} ${f(t + L * 0.62)}`
      : `M24 ${f(t)}C${f(24 + hw * 0.75)} ${f(t + L * 0.14)} ${f(24 + hw)} ${f(t + L * 0.34)} ${f(24 + hw * 0.96)} ${f(t + L * 0.62)}`;
    const end = tail === 'pin' ? `C${f(24 + hw * 0.8)} ${f(t + L * 0.86)} ${f(24 + hw * 0.25)} ${f(b - 1)} 24 ${f(b)}`
      : tail === 'swallow' ? `C${f(24 + hw * 0.9)} ${f(t + L * 0.84)} ${f(24 + hw * 0.7)} ${f(b - 1)} ${f(24 + hw * 0.6)} ${f(b)}L24 ${f(b - L * 0.1)}`
      : tail === 'squash' ? `C${f(24 + hw * 0.92)} ${f(t + L * 0.84)} ${f(24 + hw * 0.75)} ${f(b - 1)} ${f(24 + hw * 0.55)} ${f(b)}L24 ${f(b)}`
      : `C${f(24 + hw * 0.92)} ${f(t + L * 0.86)} ${f(24 + hw * 0.7)} ${f(b)} 24 ${f(b)}`;
    const half = nose + end + `L24 ${f(t)}Z`;
    return `<path d="${half}"/><path d="${half}" transform="translate(48) scale(-1 1)"/>`;
  }
  const ICONS = {
    suit: 'M9 3l3 2 3-2 4 3-2 4-2-1v5l1 7h-3l-1-6-1 6H8l1-7V9l-2 1-2-4Z',
    shorts: 'M6 5h12l1 13h-5l-2-7-2 7H5ZM6 8h12',
    wax: 'M5 9a7 3 0 0 1 14 0v6a7 3 0 0 1-14 0ZM5 9a7 3 0 0 0 14 0',
    leash: 'M7 4a2.5 2.5 0 1 0 .1 0M8 9c1 7 8 1 9 7M17 16a2.5 2.5 0 1 0 .1 0',
    sun: 'M12 8a4 4 0 1 0 .1 0M12 2v2.5M12 19.5V22M2 12h2.5M19.5 12H22M5 5l1.8 1.8M17.2 17.2 19 19M19 5l-1.8 1.8M6.8 17.2 5 19',
    ear: 'M8 14c-2-6 1-10 5-10s6 4 4 8c-1 2-3 3-3 5a3 3 0 0 1-6 0M10.5 11a2.5 2.5 0 0 1 4.5-1',
    bottle: 'M10 3h4v3l2 3v11a1 1 0 0 1-1 1H9a1 1 0 0 1-1-1V9l2-3ZM8 13h8',
    smile: 'M12 3a9 9 0 1 0 .1 0M8.5 14.5a4.5 4.5 0 0 0 7 0M9 9.5v.5M15 9.5v.5',
    goggles: 'M3 10a4 4 0 0 1 4-4h10a4 4 0 0 1 4 4v2a4 4 0 0 1-4 4h-2l-3-2-3 2H7a4 4 0 0 1-4-4ZM7 10h4',
    jacket: 'M9 3l3 3 3-3 5 3v13h-4V10M4 19V6l5-3M4 19h4M8 10v11h8v-2M12 6v15',
    none: 'M12 3a9 9 0 1 0 .1 0M5.6 5.6l12.8 12.8'
  };
  function art(a) {
    a = a || {};
    if (a.board) return `<svg viewBox="0 0 48 48" class="gear-shape" aria-hidden="true">${outline(a.board[0], a.board[1], a.board[2])}<path class="line" d="M24 ${(26 - 14 * a.board[0]).toFixed(0)}V${(22 + 14 * a.board[0]).toFixed(0)}"/></svg>`;
    if (a.snowboard) {
      const s = a.snowboard === 'powder' ? outline(0.86, 1, 'swallow', true) : a.snowboard === 'directional' ? outline(0.86, 0.9, 'squash', true) : outline(0.82, 0.9, 'round', true);
      return `<svg viewBox="0 0 48 48" class="gear-shape" aria-hidden="true">${s}<path class="line" d="M18 19h12M18 29h12"/></svg>`;
    }
    if (a.skis != null) {
      const w = 3 + 4.5 * a.skis, one = x => `<path d="M${x} 9a${w / 2} ${w / 2} 0 0 1 ${w} 0V42h${-w}Z"/>`;
      return `<svg viewBox="0 0 48 48" class="gear-shape" aria-hidden="true">${one(23 - w)}${one(25)}<path class="line" d="M${22 - w} 26h${w + 2}M24 26h${w + 2}"/></svg>`;
    }
    return `<svg viewBox="0 0 24 24" class="gear-icon" aria-hidden="true"><path d="${ICONS[a.icon] || ICONS.smile}"/></svg>`;
  }
  const tile = (label, item) => `<div class="gear-t"><span class="gear-a">${art(item.art)}</span><div class="gear-x"><small>${esc(label)}</small><b>${esc(item.name)}</b><p>${esc(item.text)}</p></div></div>`;
  // the tiles on the card, as data: the best of every group, said to be "at a stretch" when it only half fits
  const tiles = (sport, raw) => pick(sport, raw).map(p => shaky(p.row) ? {group: p.label, label: p.label + ', at a stretch', name: p.item.name, text: whyNot(p.row, p.facts), art: p.item.art}
    : {group: p.label, label: p.label, name: p.item.name, text: p.score == null ? p.item.text : told(groups(sport).find(g => g.label === p.label), p.item, p.facts, true), art: p.item.art, stay: !!p.row.level});
  // (`own`, {group: what the reader calls theirs}: a pick that one of their own covers is named as theirs)
  const html = (sport, facts, own = {}) => tiles(sport, facts).map(t => (own[t.group] ? tile(t.group, {...t, name: own[t.group]}) : tile(t.label, t)).replace('<div class="gear-t">', `<button type="button" class="gear-t${t.stay ? ' stay' : ''}" data-geargroup="${esc(t.group)}">`).replace(/<\/div>$/, '</button>')).join('');
  return {pick, tiles, options, art, tile, html, prep, rank, rate, member, groups, fitText, factsLine, whyNot, optionsHTML, windParts, words, stage, staged, trouble};
})();
