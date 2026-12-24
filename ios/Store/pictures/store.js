// The nine pictures, one language at a time. What stands in the world is the website's own (site/art/); what is written is here.
import {bay, load} from '../../../site/art/bay.js';
import {CELL} from '../../../site/art/folk.js';
import {gear} from '../../../site/art/gear.js';
import {flow, band, even} from '../../../site/art/flow.js';
const LANG = new URLSearchParams(location.search).get('lang') || 'en', W = 1320, H = 2868, INK = '#12303A';
const T = {
  en: {
    title: [['Is it'], ['worth'], ['the'], ['trip?', 1]], time: .31,      // (at which moment of the sea its letters stand clear)
    swell: ['Where the swell', '<b>ends up</b>'], swell2: 'Most forecasts stop at the open sea. Our own algorithm follows the waves into the bay.', sea: 'Open sea', bay: 'La Baie',
    score: ['Why it’s', 'a <b>10</b>'], score2: 'Every hour gets a score from 0 to 10, and you can see how it got there.',
    cams: ['See it', '<b>before you go</b>'], cams2: 'Live cameras at the beach and on the slopes.', cam: ['Beach cam', 'Ski cam', 'Pier cam'], live: 'Live',
    both: ['From sunny', 'to <b>snowy</b>'], both2: '143 surf spots, 63 ski resorts, one app.',
    high: ['Snow up here,', '<b>rain down there</b>'], high2: 'The forecast for high up on the lifts, not for the village.', up: 'On the slopes', down: 'Below 1800 m', rain: 'rain',
    gear: ['Gear.', 'Lots of <b>gear.</b>'], gear2: 'Tell it what you own, and it says which of yours to take.',
    days: ['Good days,', '<b>in your calendar</b>'], days2: 'With a reminder at six in the morning.', month: 'December', week: ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'], note: 'The best of your spots today: 10/10.', now: 'now',
    bed: ['Check it', '<b>half asleep</b>'], bed2: 'Today’s best spot, right on your home screen.',
  },
  nl: {
    title: [['Is het'], ['de rit'], ['waard?', 1]], time: .81,
    swell: ['Waar de golven', '<b>uitkomen</b>'], swell2: 'De meeste weerapps stoppen op open zee. Ons eigen algoritme volgt de golven tot in de baai.', sea: 'Open zee', bay: 'La Baie',
    score: ['Waarom het', 'een <b>10</b> is'], score2: 'Elk uur krijgt een score van 0 tot 10, en je ziet precies waarom.',
    cams: ['Eerst', '<b>even kijken</b>'], cams2: 'Livecamera’s op het strand en bij de piste.', cam: ['Strandcam', 'Skicam', 'Piercam'], live: 'Live',
    both: ['Van zon', 'naar <b>sneeuw</b>'], both2: '143 surfspots, 63 skigebieden, één app.',
    high: ['Boven sneeuw,', '<b>beneden regen</b>'], high2: 'De verwachting voor hoog bij de liften, niet voor het dorp.', up: 'Op de piste', down: 'Onder 1800 m', rain: 'regen',
    gear: ['Spullen.', 'Heel veel <b>spullen.</b>'], gear2: 'Vertel wat je hebt, en de app zegt wat je meeneemt.',
    days: ['Goede dagen,', '<b>in je agenda</b>'], days2: 'Met een seintje om zes uur ’s ochtends.', month: 'December', week: ['ma', 'di', 'wo', 'do', 'vr', 'za', 'zo'], note: 'Het beste van je spots vandaag: 10/10.', now: 'nu',
    bed: ['Nog half', '<b>in slaap</b>'], bed2: 'De beste plek van vandaag, gewoon op je beginscherm.',
  },
}[LANG];
document.documentElement.lang = LANG;
const roll = document.getElementById('roll'), mix = (a, b, t) => a + (b - a) * t;
const FISH = 'M3 16C6.6 9.8 12 6.8 17.2 6.8C21.8 6.8 25 10.7 27 16C25 21.3 21.8 25.200 17.2 25.200C12 25.200 6.6 22.200 3 16ZM22.4 16L29.200 9.6C30.100 11.800 30.100 20.200 29.200 22.400Z';
const swim = i => { const y = x => 55 + 13 * Math.sin(x / 26), d = (a, b) => { let s = ''; for (let x = a; x <= b; x += 6) s += (s ? 'L' : 'M') + x + ' ' + y(x).toFixed(1); return s; }, x = 60 + 520 * i / 8;
  return `<svg class="swim" viewBox="0 0 640 110"><path d="${d(6, 634)}" stroke="#fff" stroke-width="20" style="stroke-width:21"/><path d="${d(6, 634)}" stroke="#B9C9CB"/><path d="${d(6, Math.max(12, x - 34))}" stroke="#1F6F7A"/><g transform="translate(${x} ${y(x) - 2}) rotate(${(Math.cos(x / 26) * 14).toFixed(1)}) scale(-3.300 3.300) translate(-16.5 -16)"><path d="${FISH}" style="fill:#FF8E37;stroke:#FAFCFB;stroke-width:3.4;stroke-linejoin:round;paint-order:stroke"/><circle cx="9.600" cy="14.200" r="1.700" fill="#1F4F59"/></g></svg>`; };
const words = (head, sub) => `<div class="words"><h2>${head.map(l => `<span>${l}</span>`).join('')}</h2>${sub ? `<p>${sub}</p>` : ''}</div>`;
const phone = (shot, w, x, y, r, z = 5) => `<div class="phone" style="--w:${w}px;--x:${x}px;--y:${y}px;--r:${r}deg;--z:${z}"><img src="raw/${LANG}/${shot}.webp" alt=""></div>`;
const print = (src, words_, w, x, y, r, z, at = '50% 50%') => `<div class="shot" style="--w:${w}px;--x:${x}px;--y:${y}px;--r:${r}deg;--z:${z}"><img src="raw/${src}.jpg" alt="" style="object-position:${at}"><div>${words_}<em>${T.live}</em></div></div>`;
const page = (i, html, css = '') => { const s = document.createElement('section'); s.className = 'p'; s.id = 'p' + (i + 1); s.style.cssText = css; s.innerHTML = swim(i) + html; roll.append(s); return s; };
const sheet = (s, z = 1) => { const c = document.createElement('canvas'); c.width = W; c.height = H; c.style.zIndex = z; s.append(c); return c.getContext('2d'); };
// sheets of paper sea, one behind the other, from y down
const SEA = [['#7DB7B6', 0, 34, 620], ['#2F7F86', 90, 40, 760], ['#1C5562', 190, 44, 680], ['#143B47', 300, 38, 820]];
const waves = (g, y, tones = SEA, seed = 0) => tones.forEach(([c, dy, a, l], n) => { const p = new Path2D(), at = x => y + dy + a * Math.sin(x / l * 6.283 + seed + n * 1.9) + a * .35 * Math.sin(x / l * 14.3 + n); p.moveTo(-60, H + 60); for (let x = -60; x <= W + 60; x += 8) p.lineTo(x, at(x)); p.lineTo(W + 60, H + 60); g.shadowColor = 'rgba(8,24,32,.42)'; g.shadowBlur = 34; g.shadowOffsetY = -12; g.fillStyle = '#FBFCFA'; g.fill(p); g.shadowColor = 'transparent'; g.save(); g.translate(0, 11); g.fillStyle = c; g.fill(p); g.restore(); });
const rider = (g, cut, x, y, h, turn = 0) => { g.save(); g.translate(x, y); g.rotate(turn); g.shadowColor = 'rgba(8,24,32,.4)'; g.shadowBlur = 26; g.shadowOffsetY = 18; g.drawImage(model.paper, cut * CELL, 0, CELL, CELL, -h / 2, -h * .87, h, h); g.restore(); };

let model;
(async () => {
  const gl = document.createElement('canvas'); gl.id = 'model'; gl.width = W; gl.height = H; document.body.append(gl);
  const [data, home] = await Promise.all([load('../../../site/art/model.bin.gz'), fetch('../../../site/index.html').then(r => r.text()), document.fonts.load('900 100px Archivo'), document.fonts.load('700 40px Archivo')]);
  const discs = [...new DOMParser().parseFromString(home, 'text/html').querySelectorAll('#coin svg')].map(s => s.outerHTML), SUN = [discs[0], discs.at(-2)], FLAKE = [discs[0], discs.at(-1)];
  model = await bay(gl, data); const pour = (g, c, e) => { model.draw(c, e); g.drawImage(gl, 0, 0); };
  const coin = (html, w, x, y, r, z) => `<div class="coin" style="--w:${w}px;--x:${x}px;--y:${y}px;--r:${r}deg;--z:${z}">${html}</div>`;
  // (each coin on the page is two layers, a coloured edge and the picture on it)
  const stack = (list, w, x, y, r, z) => coin(list.map(s => s.replace('<svg', '<svg style="position:absolute;inset:0"')).join(''), w, x, y, r, z);

  // 1: the question lies in the sea, the phone comes up out of it
  { const s = page(0, phone('home', 1010, 155, 1430, -5)), g = sheet(s); await model.title(T.title, '900 $px Archivo', .56, T.title.length > 3 ? 1.12 : 1.16, .9);
    pour(g, {x: -.78, y: -.47, yaw: 135, pitch: 57, d: 1.8, s: W / .78, sx: W * .5, sy: T.title.length > 3 ? 900 : 860}, {mode: 0, rise: 1, swell: 1, title: 1, time: T.time, sec: 3, at: [-.78, -.47, 135]}); waves(sheet(s, 6), 2560, SEA.slice(1), .6); }

  // 2: one swell from the open sea into the bay
  { const s = page(1, words(T.swell, T.swell2) + '<div class="halo" style="--h:1000px"></div>' + phone('map', 1000, 170, 1745, 4) + `<div class="pill" id="sea"><span>${T.sea}</span><b>2.1 m</b></div><div class="pill" id="baie"><span>${T.bay}</span><b class="hot">1.5 m</b></div>`), g = sheet(s), g2 = sheet(s, 2);
    const c = {x: -.02, y: .05, yaw: 21, pitch: 51, d: 1.57, s: W / .98, sx: W * .47, sy: 1230}; pour(g, c, {mode: 0, rise: 1, swell: .2, title: 0, time: .5, sec: 3, at: [-.78, -.47, 135]});
    const at = (x, y) => { const q = model.spot(c, [x, y, .075]); return [q[0], q[1], q[2], c.s * c.d / q[2]]; }; flow(g2.canvas, data.meta.ways)({W, H, k: 1, at, time: 2.2, size: .019, alpha: .4});
    const way = even(data.meta.ways[23], 3), head = band(g2, way, {at, to: .93, time: 2.4, wide: .034, alpha: 1, k: 1, rider: [model.paper, CELL, .23]}), a = at(...head), put = (id, x, y) => { const e = s.querySelector(id); e.style.left = x + 'px'; e.style.top = y + 'px'; };
    put('#baie', a[0] + 30, a[1] - .2 * a[3]); let o; for (let i = 0; i < way.length / 3 && !(o && o[0] > 300); i++) o = at(way[3 * i], way[3 * i + 1]); put('#sea', 300, o[1] - 52); }

  // 3: the sum behind a score, a paper sun behind the phone
  { const s = page(2, words(T.score, T.score2) + '<div class="halo" style="--h:860px;--l:rgba(255,246,226,.0)"></div>' + phone('score', 1030, 145, 860, 4) + stack(SUN, 540, 870, 760, 10, 3), '--g:linear-gradient(#F9E3B8,#F6EFD9 45%,#DDE4E3)'); const g = sheet(s, 6); waves(g, 2440, SEA, 2.2); rider(g, 1, 1000, 2520, 520, -.06); }

  // 4: prints of three cameras
  page(3, words(T.cams, T.cams2) + print('cam', T.cam[0], 890, 70, 780, -3, 5, '50% 60%') + print('cam-lift', T.cam[1], 890, 360, 1470, 3, 6, '40% 40%') + print('cam-pier', T.cam[2], 890, 80, 2160, -3, 7, '70% 60%'));

  // 5: one app for both worlds
  { const s = page(4, words(T.both, T.both2) + phone('place', 850, -60, 960, -6, 5) + phone('ski', 850, 530, 1240, 6, 6) + stack(SUN, 430, 70, 690, -8, 4) + stack(FLAKE, 450, 830, 880, 8, 4), '--g:linear-gradient(115deg,#F9E0AC 12%,#EFE9DC 46%,#DCE6F6 74%)');
    const g = sheet(s, 2), snow = [[.2, .5], [.9, .32], [.72, .37], [.97, .48], [.55, .33], [.86, .43]]; for (let i = 0; i < 60; i++) { const x = W * (.42 + .6 * ((i * 73 % 97) / 97)), y = H * (.2 + .8 * ((i * 41 % 89) / 89)), r = 5 + (i * 31 % 9); g.shadowColor = 'rgba(40,60,110,.3)'; g.shadowBlur = 8; g.shadowOffsetY = 6; g.fillStyle = '#fff'; g.beginPath(); g.arc(x, y, r, 0, 7); g.fill(); } }

  // 6: the mountains round Lech
  { const s = page(5, words(T.high, T.high2) + phone('ski', 960, 180, 1880, -4) + `<div class="pill stem fire" id="up"><span>${T.up}</span><b class="hot">36 cm</b></div><div class="pill stem" id="down"><span>${T.down}</span><b>${T.rain}</b></div>`, '--g:#E3E9F2;--hot:#C12E5A'), g = sheet(s), c = {x: 0, y: 0, z: .24, yaw: 84, pitch: 36, d: 3.4, s: W / 1.98, sx: W * .5, sy: 1430};
    for (let i = 0; i < 24; i++) model.draw(c, {mode: 1, rise: 1, title: 0, swell: 0, time: 4 + i / 30, sec: 24 + i / 30, big: 1.25}); pour(g, c, {mode: 1, rise: 1, title: 0, swell: 0, time: 5, sec: 25, big: 1.25});
    for (const [id, p] of [['#up', [.5, .2, .57]], ['#down', [-.02, .03, .06]]]) { const q = model.spot(c, p), e = s.querySelector(id); e.style.left = q[0] + 'px'; e.style.top = q[1] - 80 + 'px'; } }

  // 7: the racks
  { const s = page(6, words(T.gear, T.gear2) + '<div class="halo" style="--h:1010px;--l:rgba(243,244,244,.99)"></div>' + phone('gear', 800, 260, 1160, -3), '--g:#F3F3F3'), g = sheet(s), draw = await gear(g.canvas, () => 0); draw({W, H, k: 1, run: 1, pick: 0, clear: 0, picks: [[0, 0, 1], [0, 0, 1]], narrow: true, time: 0, still: true, light: false}); }

  // 8: a month on the wall, the good days marked in it
  { const good = {24: 10, 25: 10, 26: 9.5, 27: 8.5, 28: 10, 29: 10, 30: 10}, cells = [...Array(21)].map((_, i) => { const n = i + 14, w = good[n]; return n <= 31 ? `<div${w ? ` class="go${w < 8 ? ' fine' : ''}" data-w="${w.toFixed(1)}"` : ''}>${n}</div>` : `<div class="off">${n - 31}</div>`; }).join('');
    const s = page(7, words(T.days, T.days2) + `<div class="month">${[14, 30, 70, 86].map(x => `<i style="left:${x}%"></i>`).join('')}<h3>${T.month}</h3><div class="grid">${T.week.map(d => `<span>${d}</span>`).join('')}${cells}</div></div>`
      + `<div class="note" style="--y:1850px"><img src="raw/icon.png" alt=""><div><b>Moledo, 08:00–18:00</b>${T.note}</div><u>${T.now}</u></div>`, '--g:linear-gradient(#CFE3E4,#DDE4E3)'); const g = sheet(s, 5); waves(g, 2330, SEA, 4); rider(g, 0, 860, 2450, 460, -.05); }

  // 9: at night, the phone beside the bed
  { const s = page(8, words(T.bed, T.bed2) + phone('widget', 1010, 155, 900, 4), '--g:linear-gradient(#0F252D,#18343F 55%,#1F4A57);--ink:#F1F4F4'), g = sheet(s, 2); s.style.setProperty('--soft', '#A9C2C4'); s.style.setProperty('--hot', '#FF9A5A'); s.querySelector('.words').style.cssText = '--soft:#A9C2C4;--hot:#FF8E45';
    g.shadowColor = 'rgba(0,0,0,.45)'; g.shadowBlur = 30; g.shadowOffsetY = 14; g.fillStyle = '#F7E7BE'; const m = new Path2D(); m.arc(1140, 850, 150, .55, 4.3); m.arc(1210, 780, 150, 3.65, 1.2, true); m.closePath(); g.fill(m); for (let i = 0; i < 46; i++) { const x = W * ((i * 61 % 101) / 101), y = 240 + 1500 * ((i * 37 % 83) / 83), r = y < 800 && x > 130 && x < 1190 ? 0 : 4 + (i * 29 % 7); g.beginPath(); g.fillStyle = i % 5 ? '#DCE9EA' : '#F7E7BE'; g.arc(x, y, r, 0, 7); g.fill(); } waves(sheet(s, 6), 2500, [['#2A6673', 0, 34, 620], ['#1B4652', 100, 40, 760], ['#122E38', 210, 42, 680]], 1); }

  // a headline is as large as its longest line allows
  document.querySelectorAll('.words h2').forEach(h => { let fs = 172; const lines = [...h.children]; do h.style.setProperty('--fs', --fs + 'px'); while (Math.max(...lines.map(l => l.offsetWidth)) > 1190 && fs > 80); });
  await Promise.all([...document.images].map(i => i.decode())); document.body.dataset.ready = 1;
})().catch(e => { document.body.dataset.failed = e.stack; console.error(e); });
