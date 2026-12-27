// The model on the home page, made once and committed as site/art/model.bin.gz: run
//   node site/bake.mjs
// The bay is Imsouane's: its coastline and sea floor from docs/sea/imsouane-bay.json, the swell worked out by the
// page's own seaUnpack and seaSolve (docs/index.html), so the paper waves bend where the forecast's do. The heights of
// the land and of the mountains (round Lech, in Vorarlberg) come from the Terrain Tiles of the Registry
// of Open Data on AWS (SRTM and others). Needs the network.
import {readFileSync, writeFileSync} from 'node:fs';
import {gzipSync, inflateSync} from 'node:zlib';
import {tidy} from './pack.mjs';
import {dirname, join} from 'node:path';
import {fileURLToPath} from 'node:url';
const root = join(dirname(fileURLToPath(import.meta.url)), '..'), html = readFileSync(join(root, 'docs/index.html'), 'utf8');
const take = name => { const fn = html.indexOf(`\nfunction* ${name}(`); let d = 0, i = html.indexOf('{', fn); for (; i < html.length; i++) { if (html[i] === '{') d++; else if (html[i] === '}' && --d === 0) break; } return html.slice(fn, i + 1); };
const {seaUnpack, seaSolve} = new Function(html.split('\n').find(l => l.startsWith('const SEA_KS = ')) + take('seaUnpack') + take('seaSolve') + '\nreturn {seaUnpack, seaSolve};')();
const run = job => { for (;;) { const s = job.next(); if (s.done) return s.value; } };

function png(buf) {                     // 8-bit RGB or RGBA, not interlaced: all these tiles are
  let at = 8, w, h, n, idat = [];
  while (at < buf.length) { const len = buf.readUInt32BE(at), type = buf.toString('latin1', at + 4, at + 8), d = buf.subarray(at + 8, at + 8 + len); if (type === 'IHDR') { w = d.readUInt32BE(0); h = d.readUInt32BE(4); n = d[9] === 6 ? 4 : 3; } if (type === 'IDAT') idat.push(d); at += 12 + len; }
  const raw = inflateSync(Buffer.concat(idat)), out = new Uint8Array(w * h * n), row = w * n;
  for (let y = 0; y < h; y++) {
    const f = raw[y * (row + 1)];
    for (let x = 0; x < row; x++) {
      const v = raw[y * (row + 1) + 1 + x], a = x >= n ? out[y * row + x - n] : 0, b = y ? out[(y - 1) * row + x] : 0, c = x >= n && y ? out[(y - 1) * row + x - n] : 0;
      let p = 0;
      if (f === 1) p = a; else if (f === 2) p = b; else if (f === 3) p = (a + b) >> 1; else if (f === 4) { const q = a + b - c, pa = Math.abs(q - a), pb = Math.abs(q - b), pc = Math.abs(q - c); p = pa <= pb && pa <= pc ? a : pb <= pc ? b : c; }
      out[y * row + x] = v + p;
    }
  }
  return {w, h, n, out};
}
const tiles = new Map(), again = async (url, n = 4) => { try { return await fetch(url); } catch (e) { if (!n) throw e; await new Promise(r => setTimeout(r, 800)); return again(url, n - 1); } };      // (the server drops one now and then)
async function tile(z, x, y) {
  const k = `${z}/${x}/${y}`;
  if (!tiles.has(k)) tiles.set(k, again(`https://s3.amazonaws.com/elevation-tiles-prod/terrarium/${k}.png`).then(async r => { if (!r.ok) throw new Error(k + ' ' + r.status); return png(Buffer.from(await r.arrayBuffer())); }));
  return tiles.get(k);
}
const web = (lat, lon, z) => { const n = 256 * 2 ** z, s = Math.sin(lat * Math.PI / 180); return [(lon + 180) / 360 * n, (0.5 - Math.log((1 + s) / (1 - s)) / (4 * Math.PI)) * n]; };
async function heights(z, x0, y0, step, w, h) {       // metres, on a grid of web-map pixels
  const out = new Float32Array(w * h);
  const px = async (X, Y) => { const t = await tile(z, Math.floor(X / 256), Math.floor(Y / 256)), i = ((((Y % 256) + 256) % 256) * t.w + ((X % 256) + 256) % 256) * t.n; return t.out[i] * 256 + t.out[i + 1] + t.out[i + 2] / 256 - 32768; };
  for (let j = 0; j < h; j++) for (let i = 0; i < w; i++) {
    const X = x0 + i * step - .5, Y = y0 + j * step - .5, a = Math.floor(X), b = Math.floor(Y), u = X - a, v = Y - b;
    out[j * w + i] = (await px(a, b)) * (1 - u) * (1 - v) + (await px(a + 1, b)) * u * (1 - v) + (await px(a, b + 1)) * (1 - u) * v + (await px(a + 1, b + 1)) * u * v;
  }
  return out;
}
function blur(a, w, h, r) {
  for (let pass = 0; pass < 2; pass++) for (const [n, m, si, sj] of [[h, w, w, 1], [w, h, 1, w]]) for (let j = 0; j < n; j++) {
    const line = new Float32Array(m); let s = 0, c = 0;
    for (let i = -r; i < m; i++) { const q = i + r; if (q < m) { s += a[j * si + q * sj]; c++; } const p = i - r - 1; if (p >= 0) { s -= a[j * si + p * sj]; c--; } if (i >= 0) line[i] = s / c; }
    for (let i = 0; i < m; i++) a[j * si + i * sj] = line[i];
  }
  return a;
}

// ---- the bay: 240 x 160 cells of the field, the spot at (150, 80) of them
const spot = JSON.parse(readFileSync(join(root, 'spots.json'), 'utf8')).find(s => s.id === 'imsouane-bay');
const F = run(seaUnpack(JSON.parse(readFileSync(join(root, 'docs/sea/imsouane-bay.json'), 'utf8')), {lat: spot.beach.lat}));
const DIR = 315, sol = run(seaSolve(F, DIR, 15));
const CW = 240, CH = 160, CX = F.w / 2 - 150, CY = F.h / 2 - 80, GW = 720, GH = 480, k = CW / GW;
const lerp = (a, w, h, x, y) => { x = Math.max(0, Math.min(w - 1.001, x)); y = Math.max(0, Math.min(h - 1.001, y)); const i = x | 0, j = y | 0, u = x - i, v = y - j, o = j * w + i; return (a[o] * (1 - u) + a[o + 1] * u) * (1 - v) + (a[o + w] * (1 - u) + a[o + w + 1] * u) * v; };
// how far to the coastline, in cells: more than zero at sea (OpenStreetMap keeps the sea on its right)
const segs = []; for (let i = 0; i < F.seg.length; i += 4) { const s = F.seg.slice(i, i + 4); if (Math.max(s[0], s[2]) > CX - 40 && Math.min(s[0], s[2]) < CX + CW + 40 && Math.max(s[1], s[3]) > CY - 40 && Math.min(s[1], s[3]) < CY + CH + 40) segs.push(s); }
const shore = new Float32Array(GW * GH);
for (let j = 0; j < GH; j++) for (let i = 0; i < GW; i++) {
  const px = CX + (i + .5) * k, py = CY + (j + .5) * k; let best = 1e18, bi = 0;
  for (let n = 0; n < segs.length; n++) { const [ax, ay, bx, by] = segs[n], ex = bx - ax, ey = by - ay, l = ex * ex + ey * ey, u = l ? Math.max(0, Math.min(1, ((px - ax) * ex + (py - ay) * ey) / l)) : 0, dx = px - ax - u * ex, dy = py - ay - u * ey, d = dx * dx + dy * dy; if (d < best) { best = d; bi = n; } }
  const cell = F.mask[Math.min(F.h - 1, py | 0) * F.w + Math.min(F.w - 1, px | 0)] !== 0, [ax, ay, bx, by] = segs[bi], side = (bx - ax) * (py - ay) - (by - ay) * (px - ax);
  shore[j * GW + i] = Math.sqrt(best) * ((best > 4 ? !cell : side > 0) ? 1 : -1);
}
// arrival in waves of the swell's own period, share of the height, depth
const T = new Float32Array(GW * GH), K = new Float32Array(GW * GH), D = new Float32Array(GW * GH), Tx = sol.Tx.map(v => v >= 1e29 ? NaN : v);
for (let pass = 0; pass < 60; pass++) { let any = false; const next = Tx.slice(); for (let j = CY - 2; j < CY + CH + 2; j++) for (let i = CX - 2; i < CX + CW + 2; i++) if (Number.isNaN(Tx[j * F.w + i])) { let s = 0, n = 0; for (const o of [-1, 1, -F.w, F.w]) { const v = Tx[j * F.w + i + o]; if (!Number.isNaN(v)) { s += v; n++; } } if (n) { next[j * F.w + i] = s / n; any = true; } } Tx.set(next); if (!any) break; }
for (let n = 0; n < Tx.length; n++) if (Number.isNaN(Tx[n])) Tx[n] = 0;
const KW = 120, KH = 64, kx0 = F.w / 2 - KW * 2, ky0 = F.h / 2 - KH * 2;
for (let j = 0; j < GH; j++) for (let i = 0; i < GW; i++) {
  const x = CX + (i + .5) * k, y = CY + (j + .5) * k, o = j * GW + i;
  T[o] = lerp(Tx, F.w, F.h, x - .5, y - .5) / 15; K[o] = lerp(sol.K, KW, KH, (x - kx0) / 4 - .5, (y - ky0) / 4 - .5); D[o] = lerp(F.depth, F.w, F.h, x - .5, y - .5);
}
blur(T, GW, GH, 3); blur(K, GW, GH, 6); blur(D, GW, GH, 5);
const [wx, wy] = web(spot.beach.lat, spot.beach.lon, 14), zoom = 13;
const land = await heights(zoom, (wx - 150 * 4) / 2, (wy - 80 * 4) / 2, CW * 4 / 2 / GW, GW, GH);
blur(land, GW, GH, 3);
// ---- the mountains: round Lech, the place on the second phone's map, north up like the map, its pin in the middle
const lech = JSON.parse(readFileSync(join(root, 'resorts.json'), 'utf8')).find(r => r.id === 'lech');
const [mx, my] = web(lech.lat, lech.lon, 12), MW = 720, MH = 480, across = 400;      // so many pixels of zoom 12 are the model's 2.4 units
const alps = blur(await heights(12, mx - across * .5, my - across * MH / MW * .5, across / MW, MW, MH), MW, MH, 2);

const range = a => { let lo = 1e9, hi = -1e9; for (const v of a) { if (v < lo) lo = v; if (v > hi) hi = v; } return [lo, hi]; };
// the ways the swell takes over the bay, for the arrows: up the arrival time, with the share of the height that is left
// (model units: 100 cells, the spot at 0, 0), a way ends where it would run into another one
const ways = [];
{
  const w = F.w, h = F.h, a = DIR * Math.PI / 180, ux = -Math.sin(a), uy = Math.cos(a), mx = CX + CW / 2, my = CY + CH / 2, half = 175, taken = new Uint8Array((w >> 2) * (h >> 2) + 1), Tn = (x, y) => lerp(sol.Tx, w, h, x, y);
  const wet = (x, y) => x > 2 && y > 2 && x < w - 3 && y < h - 3 && !F.mask[(y | 0) * w + (x | 0)];
  for (let o = -half; o < half; o += 8) {
    let x = mx - ux * half - uy * o, y = my - uy * half + ux * o, vx = ux, vy = uy, hits = 0; const way = [], own = new Set();
    for (let n = 0; n < 420 && wet(x, y); n++) {
      const c = (y >> 2) * (w >> 2) + (x >> 2); if (!own.has(c) && taken[c]) { if (++hits > 3) break; } else hits = 0; own.add(c);
      if (n % 3 === 0) way.push(+((x - CX - 150) / 100).toFixed(4), +((y - CY - 80) / 100).toFixed(4), Math.round(100 * Math.min(1, lerp(sol.K, 120, 64, (x - (F.w / 2 - 240)) / 4 - .5, (y - (F.h / 2 - 128)) / 4 - .5))));
      const gx = Tn(x + 1.5, y) - Tn(x - 1.5, y), gy = Tn(x, y + 1.5) - Tn(x, y - 1.5), l = Math.hypot(gx, gy); if (l > 0 && l < 1e6) { vx += (gx / l - vx) * .3; vy += (gy / l - vy) * .3; const m = Math.hypot(vx, vy); vx /= m; vy /= m; }
      x += vx; y += vy;
    }
    own.forEach(c => { taken[c] = 1; }); if (way.length > 30) ways.push(way);
  }
}
// the same ways, close together, for the streaks on the phone's map as the page opens (site/art/app.js): 5 of the app's points
// apart, a point being a quarter of a cell there; x and y in points from the pin, the arrival time in points of travel over
// deep water, and how much of the height is left. Only what the map's card shows, and a little round it.
{
  const w = F.w, h = F.h, a = DIR * Math.PI / 180, ux = -Math.sin(a), uy = Math.cos(a), sx = w / 2, sy = h / 2, half = 90, taken = new Uint8Array(w * h), Tn = (x, y) => lerp(sol.Tx, w, h, x, y), rays = [];
  const wet = (x, y) => !F.mask[(y | 0) * w + (x | 0)];
  for (let o = -half; o < half; o += 1.25) {
    let x = sx - ux * half - uy * o, y = sy - uy * half + ux * o, vx = ux, vy = uy, hits = 0; const ray = [], own = new Set();
    for (let n = 0; n < 700 && wet(x, y); n++) {
      const c = (y | 0) * w + (x | 0); if (!own.has(c) && taken[c]) { if (++hits > 6) break; } else hits = 0; own.add(c);
      const X = (x - sx) * 4, Y = (y - sy) * 4;
      if (n % 3 === 0 && Math.abs(X) < 245 && Y > -160 && Y < 180) ray.push(+X.toFixed(1), +Y.toFixed(1), +(Tn(x, y) * sol.cmax / F.cm * 4).toFixed(1), Math.round(100 * Math.min(1, lerp(sol.K, 120, 64, (x - (w / 2 - 240)) / 4 - .5, (y - (h / 2 - 128)) / 4 - .5))));
      const gx = Tn(x + 1, y) - Tn(x - 1, y), gy = Tn(x, y + 1) - Tn(x, y - 1), l = Math.hypot(gx, gy); if (l > 0 && l < 1e6) { vx += (gx / l - vx) * .25; vy += (gy / l - vy) * .25; const m = Math.hypot(vx, vy); vx /= m; vy /= m; }
      x += vx * .7; y += vy * .7;
    }
    own.forEach(c => { taken[c] = 1; });
    // where the swell is squeezed together ways run into each other: one that has come within 2.5 points of an earlier one ends there
    const off = (x, y) => rays.some(q => { for (let i = 0; i + 7 < q.length; i += 4) { const ex = q[i + 4] - q[i], ey = q[i + 5] - q[i + 1], u = Math.max(0, Math.min(1, ((x - q[i]) * ex + (y - q[i + 1]) * ey) / (ex * ex + ey * ey || 1))); if (Math.hypot(x - q[i] - u * ex, y - q[i + 1] - u * ey) < 2.5) return true; } return false; });
    let end = ray.length; for (let i = 0; i + 4 < ray.length; i += 4) if (off(ray[i], ray[i + 1]) && off(ray[i + 4], ray[i + 5])) { end = i + 4; break; }
    if (end > 24) rays.push(ray.slice(0, end));
  }
  writeFileSync(join(root, 'site/art/swell.json.gz'), gzipSync(JSON.stringify(rays), {level: 9})); console.log('streaks', rays.length, 'rays', rays.reduce((n, r) => n + r.length / 4, 0), 'points');
}
const meta = {ways, bay: {w: GW, h: GH, cells: [CW, CH], spot: [150, 80], dir: DIR}, alps: {w: MW, h: MH}, parts: []}, bins = [];
const put = (name, a, w, bits, lo, hi) => { const out = bits === 16 ? new Uint16Array(a.length) : new Uint8Array(a.length), top = bits === 16 ? 65535 : 255; a.forEach((v, i) => { out[i] = Math.round(Math.max(0, Math.min(1, (v - lo) / (hi - lo))) * top); }); meta.parts.push({name, bits, lo, hi, n: a.length, w}); bins.push(tidy(out, w)); };
const small = (a, w, h, f) => { const W = w / f, H = h / f, o = new Float32Array(W * H); for (let j = 0; j < H; j++) for (let i = 0; i < W; i++) { let s = 0; for (let v = 0; v < f; v++) for (let u = 0; u < f; u++) s += a[(j * f + v) * w + i * f + u]; o[j * W + i] = s / f / f; } return o; };
put('T', small(T, GW, GH, 3), GW / 3, 16, ...range(T)); put('K', small(K, GW, GH, 3), GW / 3, 8, 0, 1.4); put('D', small(D, GW, GH, 3), GW / 3, 8, 0, 51);
put('shore', shore, GW, 16, -60, 60); put('land', small(land, GW, GH, 2), GW / 2, 8, 0, range(land)[1]); put('alps', small(alps, MW, MH, 2), MW / 2, 16, ...range(alps));
const head = Buffer.from(JSON.stringify(meta)), pad = Buffer.alloc((4 - (head.length + 4) % 4) % 4, 32), len = Buffer.alloc(4); len.writeUInt32LE(head.length + pad.length);
const file = gzipSync(Buffer.concat([len, head, pad, ...bins]), {level: 9});
writeFileSync(join(root, 'site/art/model.bin.gz'), file);
console.log(file.length, JSON.stringify(meta.parts), 'speed', sol.cmax, 'cm', F.cm);

