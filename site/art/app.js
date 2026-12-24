import {even} from './flow.js';
// The app in the phone as the page opens. Not a film: a film's streaks and flakes came out in steps, however it was made.
// The screens are pictures of the app with nothing moving on them, and what moves in the app is drawn here for every frame
// of the reader's own screen: the swell over the map, along the ways worked out for this bay (site/bake.mjs), and the snow
// falling on the day card. Everything is counted in the app's points; its screen is 440 of them wide.
const clamp = v => Math.max(0, Math.min(1, v)), ease = t => t * t * (3 - 2 * t), step = (v, a, b) => ease(clamp((v - a) / (b - a)));
const spin = n => { const v = Math.sin(n) * 43758.5453; return v - Math.floor(v); };
// the map's card and its pin, the day card, and how far the mountain's page is scrolled to show its map
const MAP = {x: 16.33, y: 180, w: 407.33, h: 259.67}, PIN = [219.83, 309.67], CARD = {w: 408, h: 365}, SCROLL = 2237 / 3;
// seconds: two of the sea and two of the snow, by turns (the owner's measure: the words beside it never stand longer). The
// snow shows its day card one time and its map the next.
export const MELT = .4; const SEA = 2, ROUND = 4;      // (a round begins with the snow going)
const PACE = 24, GAP = 66.6, TAIL = 38, CUT = 11;
// what lies over the streaks on the app's map: the labels, the arrows, the pin [from x, y to x, y, how wide, how much is taken away]
const OVER = [[44, 236, 124, 236, 34, .85], [236, 200, 312, 200, 34, .85], [170, 216, 214, 296, 20, .8], [204, 208, 213, 256, 18, .8], [219.8, 309.7, 219.9, 309.7, 26, 1], [398, 206, 398.1, 206, 40, 1]];
const FLAKES = Array.from({length: 70}, (_, i) => { const near = spin(i * 12.9 + 1); return {x: spin(i * 78.2 + 3) * 1.15 - .05, near, period: 7 - near * 3.4, delay: spin(i * 37.7 + 5) * 7}; });

export async function app(box) {
  const [map, page, sky] = ['.sea', '.page', '.sky'].map(q => box.querySelector(q)), snow = box.querySelector('.snowy_'), g = map.getContext('2d'), s = sky.getContext('2d');
  const rays = (await new Response((await fetch('art/swell.json.gz')).body.pipeThrough(new DecompressionStream('gzip'))).json()).map(q => even(q, 4)); let k = 0, had = '';
  // where along a ray the swell is at a time: x, y and what is left of it
  const at = (r, t, from) => { let i = from; while (i > 0 && r[4 * i + 2] > t) i--; const o = 4 * i, d = r[o + 6] - r[o + 2], u = d > 0 ? clamp((t - r[o + 2]) / d) : 0; return [r[o] + (r[o + 4] - r[o]) * u, r[o + 1] + (r[o + 5] - r[o + 1]) * u, r[o + 3] + (r[o + 7] - r[o + 3]) * u, i, u]; };
  const swell = time => {
    const STRONG = 12, paths = Array.from({length: STRONG}, () => Array.from({length: CUT}, () => new Path2D())), on = time * PACE;
    rays.forEach((r, n) => {
      const last = r.length / 4 - 1, T0 = r[2], T1 = r[4 * last + 2], off = n * .618034 % 1;
      for (let m = Math.ceil((T0 - on) / GAP - 1.5); (m - .5) * GAP + on < T1; m++) {
        const T = (m + off + .55 * (spin(n * 12.9898 + m * 78.233) - .5)) * GAP + on; if (T <= T0 || T >= T1) continue;
        let i = last - 1; while (i > 0 && r[4 * i + 2] > T) i--;
        let p = at(r, T, i); const place = p[3] + p[4], left = step(p[2] / 100, .3, .8) * step(place, 0, 12) * step(last - place, 0, 12.8), strong = step(left, 0, .5) * (.42 + .58 * Math.min(1, left + 1 / 6)); if (strong < .01) continue;
        const to = paths[Math.min(STRONG - 1, Math.sqrt(strong) * STRONG | 0)];
        for (let j = 1; j <= CUT; j++) { const t = T - TAIL * j / CUT; if (t < T0) break; const q = at(r, t, p[3]); to[j - 1].moveTo(p[0], p[1]); to[j - 1].lineTo(q[0], q[1]); p = q; }
      }
    });
    g.setTransform(k, 0, 0, k, 0, 0); g.clearRect(0, 0, MAP.w, MAP.h); g.translate(PIN[0] - MAP.x, PIN[1] - MAP.y); g.strokeStyle = '#fff';
    paths.forEach((row, b) => row.forEach((path, j) => { const f = 1 - (j + .5) / CUT, v = ((b + 1) / STRONG) ** 2; g.lineCap = j ? 'butt' : 'round'; g.lineWidth = (.5 + 1.8 * Math.pow(Math.min(.875, f + .06), 1.4)) * (.6 + .4 * v); g.globalAlpha = (.22 + .78 * Math.pow(Math.min(1, f + .125), .8)) * clamp(f * 8) * v; g.stroke(path); }));
    // the labels, the arrows and the pin lie on top of the swell, as in the app
    g.setTransform(k, 0, 0, k, -MAP.x * k, -MAP.y * k); g.globalCompositeOperation = 'destination-out'; g.strokeStyle = '#000'; g.lineCap = 'round';
    for (const [x, y, X, Y, wide, much] of OVER) for (const [more, part] of [[8, .35], [4, .5], [0, 1]]) { g.globalAlpha = much * part; g.lineWidth = wide + more; g.beginPath(); g.moveTo(x, y); g.lineTo(X, Y); g.stroke(); }
    g.globalCompositeOperation = 'source-over'; g.globalAlpha = 1;
  };
  const fall = time => {
    s.setTransform(k, 0, 0, k, 0, 0); s.clearRect(0, 0, CARD.w, CARD.h); s.fillStyle = '#fff';
    for (const f of FLAKES) { const u = (time + f.delay) / f.period % 1, d = 2 + f.near * 4; s.globalAlpha = .45 + f.near * .5; s.beginPath(); s.arc(f.x * CARD.w - 85 * u + d / 2, -16 + (CARD.h + 24) * u + d / 2, d / 2, 0, 7); s.fill(); }
  };
  return {
    // wide: how wide the phone's screen is on the page; res: device pixels to one of the page's
    size(wide, res) { const n = Math.min(3, Math.max(1, wide / 440 * res)); if (n === k) return; k = n; map.width = Math.round(MAP.w * k); map.height = Math.round(MAP.h * k); sky.width = Math.round(CARD.w * k); sky.height = Math.round(CARD.h * k); },
    // the moment t; says whether the snow is on
    // (`much`: how much of the snow there is, for the film, which has turns of its own)
    draw(t, much) {
      const u = t % ROUND, on = much ?? (u < MELT ? 1 - step(u, 0, MELT) : step(u, SEA, SEA + MELT)), y = much == null && Math.floor((t - MELT) / ROUND) % 2 ? SCROLL : 0, as = `${on.toFixed(3)} ${y.toFixed(2)}`;
      if (as !== had) { had = as; snow.style.opacity = on.toFixed(3); snow.style.visibility = on ? 'visible' : 'hidden'; page.style.transform = `translateY(${(-y / 1521.5 * 100).toFixed(4)}%)`; }
      if (on < 1) swell(t); if (on > 0 && y < 400) fall(t); return on > .5 ? 1 : 0;
    },
  };
}
