/* What somebody wears on the snow, made here and packed for docs/design/figure.js: jacket and trousers (one skin, so that the one never comes
   through the other), hood, gloves, boots, a pack, a neck tube, helmet, hat and goggles.

     node tools/wear.mjs            writes docs/design/rider/snow.bin.gz

   Everything is a soft shape: a rule that says how far a point is from the skin of the thing (`jacket`, `boot` ...), over the skeleton of
   figure.js at rest (arms half out, looking along z, metres). A net is laid where that distance changes its sign. The bones of every point are those of the
   bare body next to it (docs/design/rider/suit.bin.gz), so the cloth bends where the body bends. Only the left half is made and kept: the page mirrors it.
   The file: how many points, how many corners, how many of the corners belong to each of PARTS (all u32), then the points a byte at a time, each as its
   difference from the one before, then the triangles the same way. */
import {readFileSync, writeFileSync} from 'node:fs';
import {gzipSync, gunzipSync} from 'node:zlib';
const {abs, min, max, sqrt, sin, cos, floor, ceil, hypot, exp, atan2, PI} = Math, dir = new URL('../docs/design/rider/', import.meta.url), STEP = 28;
export const PARTS = ['clothes', 'gloves', 'skiboots', 'softboots', 'pack', 'tube', 'helmet', 'hat', 'goggles', 'bindings'];
const mix = (a, b, t) => a + (b - a) * t, clamp = (x, a = 0, b = 1) => min(b, max(a, x)), step3 = (a, b, x) => { const t = clamp((x - a) / (b - a)); return t * t * (3 - 2 * t); }, bell = (x, w) => exp(-(x / w) * (x / w));
const add = (a, b, k = 1) => [a[0] + b[0] * k, a[1] + b[1] * k, a[2] + b[2] * k], sub = (a, b) => add(a, b, -1), dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2], len = a => sqrt(dot(a, a)), norm = a => { const l = len(a) || 1; return [a[0] / l, a[1] / l, a[2] / l]; };
const smin = (a, b, k) => { const h = max(k - abs(a - b), 0) / k; return min(a, b) - h * h * k * .25; }, smax = (a, b, k) => -smin(-a, -b, k);

/* ---- the shapes ---- */
const ell = (x, y, z, cx, cy, cz, rx, ry, rz) => { x = (x - cx) / rx; y = (y - cy) / ry; z = (z - cz) / rz; const a = sqrt(x * x + y * y + z * z), b = sqrt(x * x / rx / rx + y * y / ry / ry + z * z / rz / rz); return b < 1e-6 ? -min(rx, ry, rz) : a * (a - 1) / b; };
const cone = (p, a, b, r0, r1) => { const ab = sub(b, a), ap = sub(p, a), t = clamp(dot(ap, ab) / dot(ab, ab)); return len(add(ap, ab, -t)) - mix(r0, r1, t); };
const box = (x, y, z, cx, cy, cz, hx, hy, hz, r) => { x = abs(x - cx) - hx + r; y = abs(y - cy) - hy + r; z = abs(z - cz) - hz + r; return hypot(max(x, 0), max(y, 0), max(z, 0)) + min(max(x, y, z), 0) - r; };
const hash = (i, j, k) => { const s = sin(i * 127.1 + j * 311.7 + k * 74.7) * 43758.5453; return s - floor(s); };
const vn = (x, y, z) => { const i = floor(x), j = floor(y), k = floor(z); x -= i; y -= j; z -= k; x = x * x * (3 - 2 * x); y = y * y * (3 - 2 * y); z = z * z * (3 - 2 * z); const f = (a, b, c) => hash(i + a, j + b, k + c); return mix(mix(mix(f(0, 0, 0), f(1, 0, 0), x), mix(f(0, 1, 0), f(1, 1, 0), x), y), mix(mix(f(0, 0, 1), f(1, 0, 1), x), mix(f(0, 1, 1), f(1, 1, 1), x), y), z); };
const crease = (x, y, z) => { const a = 1 - abs(2 * vn(x, y, z) - 1), b = 1 - abs(2 * vn(x * 2.1 + 5, y * 2.1, z * 2.1 + 3) - 1); return a * a * .7 + b * b * .3; };      // cloth lies in soft valleys between sharper folds
// a body of rings: for every height how wide, how far to the front and to the back
const rings = T => (x, y, z, p = 2.35) => { let i = 0; while (i < T.length - 2 && y > T[i + 1][0]) i++; const a = T[i], b = T[i + 1], t = step3(0, 1, clamp((y - a[0]) / (b[0] - a[0]))) * .5 + .5 * clamp((y - a[0]) / (b[0] - a[0])), w = mix(a[1], b[1], t), f = mix(a[2], b[2], t), k = mix(a[3], b[3], t), c = (f + k) / 2, h = (f - k) / 2; return (((abs(x) / w) ** p + (abs(z - c) / h) ** p) ** (1 / p) - 1) * min(w, h) * .92; };

const SH = [.192, 1.418, -.026], EL = [.4161, 1.2299, -.0192], WR = [.5876, 1.0456, .0809], HI = [.093, .872, 0], KN = [.1115, .497, .018], AN = [.119, .10, -.012], ALONG = norm(sub(WR, EL));
const trunk = rings([[.76, .186, .158, -.150], [.86, .190, .168, -.152], [.95, .184, .164, -.142], [1.05, .175, .158, -.134], [1.15, .177, .160, -.140], [1.25, .186, .162, -.152], [1.34, .192, .156, -.158], [1.41, .178, .138, -.150], [1.465, .135, .112, -.128], [1.52, .098, .094, -.106], [1.60, .092, .090, -.100]]);
const hemAt = z => .818 - .026 * step3(.06, -.10, z);
function jacket(x, y, z) {
  const X = abs(x), p = [X, y, z], ang = atan2(x, z);
  let body = trunk(x, y, z); if (y > 1.35) { const roll = ell(X, y, z, 0, 1.502, -.132, .128, .05, .058), drop = ell(X, y, z, 0, 1.438, -.166, .102, .088, .034); body = smin(body, smin(roll, drop, .02) + .004 * crease(X * 14, y * 20, 3), .022); }      // the hood lies on the shoulders
  const tuck = bell(y - 1.0, .07), hang = step3(1.2, .95, y) * step3(.80, .87, y); body -= .0065 * (crease(ang * 1.7 + 4, y * 26, 1) - .4) * (tuck + .25) + .005 * hang * sin(ang * 11 + 3 * vn(ang * 2, y * 3, 5)) * .6; body += .004 * bell(y - hemAt(z) - .036, .006);      // gathered at the waist, hanging in folds to the hem, a cord in the hem
  if (z > 0) body -= .0045 * step3(.024, .018, X) * step3(.80, .84, y) * step3(1.56, 1.5, y) + .0035 * step3(.052, .046, abs(X - .112)) * step3(.052, .046, abs(y - .952));      // the flap over the zip, the pockets
  if (y > 1.54) body = max(body, y - 1.585);
  const t1 = clamp(dot(sub(p, SH), sub(EL, SH)) / dot(sub(EL, SH), sub(EL, SH))), t2 = clamp(dot(sub(p, EL), ALONG) / len(sub(WR, EL))), u = t1 < 1 ? t1 * .286 : .286 + t2 * .271; let arm = smin(cone(p, SH, EL, .083, .071), cone(p, EL, add(EL, ALONG, .262), .071, .052), .04);
  const bend = bell(u - .286, .07), inner = clamp(-.5 + 14 * dot(sub(p, EL), norm([-.05, .05, .97])), 0, 1); arm -= .0075 * (crease(u * 34, atan2(z + .02, y - 1.25) * .8, 2) - .4) * (.35 + .9 * bend * (.4 + .6 * inner)); arm += .004 * bell(u - .515, .006);
  arm = smax(arm, dot(sub(p, WR), ALONG) - .012, .008); let d = smin(body, arm, .055); return smax(d, hemAt(z) - y, .010);
}
function trousers(x, y, z) {
  const leg = s => { const p = [s * x, y, z], back = step3(.02, -.05, z), fold = .006 * (crease(p[0] * 9, y * 30 + z * 14, 7) - .4) * (.45 + 1.1 * bell(y - .50, .07) * (.3 + .7 * back) + 1.3 * bell(y - .19, .07) + .8 * bell(y - .82, .07)); return smin(cone(p, HI, KN, .108, .090), cone(p, KN, [AN[0], .10, AN[2]], .090, .092), .05) - fold; };
  let d = smin(leg(1), leg(-1), .045); d = smin(d, ell(x, y, z, 0, .905, -.004, .165, .13, .128), .06); if (z > 0) d -= .003 * step3(.05, .04, abs(y - .48)) * step3(.055, .045, abs(abs(x) - .112)); return smax(d, .118 - y - .01 * step3(.0, .1, z), .008);
}
const clothes = (x, y, z) => min(y < .76 ? 1 : jacket(x, y, z), y > .98 ? 1 : trousers(x, y, z));
const FINGERS = [[[.5886, 1.0267, .1186], [.587, 1.0058, .1375], [.5886, .9792, .1533]], [[.6381, .9812, .1331], [.6513, .9544, .1424], [.6575, .9323, .1485]], [[.6464, .9765, .1112], [.6602, .9425, .121], [.6668, .9158, .1284]], [[.647, .9746, .0886], [.6566, .9436, .0977], [.6611, .9205, .1043]], [[.6395, .9727, .0684], [.6428, .9446, .0754], [.6439, .9298, .0792]]];
function glove(x, y, z) {
  const p = [x, y, z]; let palm = 1, d; FINGERS.forEach((f, i) => { palm = smin(palm, cone(p, add(WR, ALONG, .012), f[0], .029, i ? .0195 : .019), .02); }); d = palm; for (const f of FINGERS) { const tip = add(f[2], norm(sub(f[2], f[1])), .016); d = smin(d, min(cone(p, f[0], f[1], .0168, .0155), cone(p, f[1], f[2], .0155, .0145), cone(p, f[2], tip, .0145, .0125)), .007); }
  const u = dot(sub(p, WR), ALONG); d = smin(d, smax(cone(p, add(WR, ALONG, -.055), add(WR, ALONG, .03), .049, .036), -u - .05, .006), .012); return d + .0025 * bell(u - .004, .005) - .0012 * crease(x * 40, y * 40, z * 40);
}
// boots are seen from the ankle: u to the outside, y up from the ground, w along the foot
const TURN = [cos(.249), sin(.249)], foot = f => (x, y, z) => { x -= .117; z += .0145; return f(x * TURN[0] - z * TURN[1], y, x * TURN[1] + z * TURN[0]); };
const skiboot = foot((u, y, w) => {
  const front = step3(.02, .2, w), wide = mix(.050, .046, step3(-.02, -.09, w)) - .008 * step3(.13, .21, w); let d = box(u, y, w, .002, mix(.066, .050, front), .058, wide, mix(.054, .040, front), .142, .030);
  d = smin(d, cone([u, y, w], [.001, .085, .085], [0, .17, .008], .043, .058), .03); d = smin(d, cone([u, y, w], [0, .07, -.012], [0, .30, .022], .060, .070), .02); d = smin(d, box(u, y, w, .002, .014, .060, .035, .014, .158, .008), .006);      // the sole reaches out at toe and heel
  const slot = abs(w - .02 + .55 * (y - .1)); d += .003 * bell(slot - .035, .004) * step3(.06, .08, y); for (const [a, h] of [[.052, .1], [.108, .083]]) d = min(d, smax(abs(d - .002) - .0045, smax(abs(w - a) - .0085, .06 - y, .004), .003)), d = min(d, box(u, y, w, .047, h - .012, a, .011, .016, .012, .004));      // where shell and cuff meet, and the buckles
  return y > .29 ? max(d, y - .3) : d; });
const softboot_ = (u, y, w) => { const front = step3(.0, .2, w); let d = box(u, y, w, .002, mix(.066, .058, front), .056, .053 - .008 * step3(.12, .21, w), mix(.056, .046, front), .148, .044); d = smin(d, cone([u, y, w], [.001, .085, .075], [0, .19, -.004], .046, .062), .04); d = smin(d, cone([u, y, w], [0, .07, -.012], [0, .30, .012], .062, .070), .02);
  const sole = box(u, y, w, .002, .016, .057, .055 - .007 * step3(.12, .21, w), .018, .153, .014); d = min(d, sole); return y > .29 ? max(d, y - .3) : d - .0015 * crease(u * 30, y * 40, w * 30) * step3(.04, .06, y); }, softboot = foot(softboot_);
// what holds the boot on a snowboard: a plate under it, a tall back behind the calf, a strap over the instep and one over the toes
const binding = foot((u, y, w) => { let d = box(u, y, w, .002, .006, .045, .064, .010, .125, .008); const back = hypot(u, w - .012 - .10 * (y - .1)) - .094; d = min(d, smax(smax(abs(back) - .006, w + .030 + .12 * abs(u) - .06 * (y - .1), .006), smax(y - .245 + 9 * u * u, .012 - y, .01), .006)); d = min(d, smax(smax(abs(back - .001) - .010, w - .05, .006), max(y - .055, .006 - y), .006));
  const shell = softboot_(u, y, w); for (const [a, b, h, l] of [[.030, .56, .105, .0205], [.142, .1, .05, .0145]]) d = min(d, smax(abs(shell - .004) - .006, smax(abs((w - a) * cos(b) + (y - h) * sin(b)) - l, .022 - y, .004), .005)); return min(d, box(u, y, w, .058, .075, .012, .010, .014, .018, .005)); });
function pack(x, y, z) {
  const X = abs(x), lean = -.02 * (y - 1.2), cz = -.222 + lean, taper = 1 - .16 * step3(1.22, 1.0, y); let d = box(x, y, z, 0, 1.195, cz, .124 * taper, .190, .070, .05); d = smin(d, box(x, y, z, 0, 1.372, cz - .004, .116, .038, .078, .03), .012); d = smin(d, box(x, y, z, 0, 1.145, cz - .052, .086, .095, .040, .03), .012); d = smin(d, box(X, y, z, .118, 1.10, cz, .022, .075, .045, .02), .012);
  d += .003 * bell(y - 1.335, .005) - .004 * (crease(x * 13, y * 15, z * 9 + 4) - .4) * step3(1.36, 1.3, y); for (const a of [.052]) d = min(d, smax(abs(d - .001) - .004, smax(abs(X - a) - .0095, -(cz - .02 - z), .004), .003));      // two straps over it
  const t = trunk(x, y, z), way = .098 + .10 * step3(1.36, 1.05, y) * step3(1.36, 1.05, y) - .012 * step3(1.38, 1.48, y); d = min(d, smax(t - .0135, smax(abs(X - way) - .023, max(1.06 - y, y - 1.475), .008), .008));      // over the shoulders and round under the arms, a belt, and one across the chest
  d = min(d, smax(t - .0125, abs(y - .985 + .02 * z) - .019, .008)); if (z > 0) d = min(d, smax(t - .0125, max(abs(y - 1.27) - .008, X - .10), .004)); return d; }
// about the middle of the skull
const HEAD = [0, 1.687, .0207], skull = f => (x, y, z) => f(x - HEAD[0], y - HEAD[1], z - HEAD[2]);
const tube = rings([[1.46, .090, .080, -.092], [1.53, .078, .072, -.084], [1.57, .074, .088, -.080], [1.60, .076, .116, -.076], [1.635, .081, .126, -.074], [1.665, .083, .132, -.076], [1.70, .084, .128, -.078]]);
const neck = (x, y, z) => smax(tube(x, y, z, 2.05) - .0035 * (crease(atan2(x, z) * 1.4 + 9, y * 34, 6) - .3), y - 1.654 - .012 * step3(.05, .12, z) + .06 * step3(.03, -.06, z), .008);
const helmet = skull((x, y, z) => { const X = abs(x); let d = ell(x, y, z, 0, .040, -.024, .110, .112, .136); d = smax(d, -(.62 * y - .78 * z) - .040, .014); d = smin(d, smax(ell(x, y, z, 0, .012, -.026, .104, .088, .082), abs(z + .02) - .038, .02), .018); d = smin(d, smax(abs(d - .001) - .0045, smax(abs(.62 * y - .78 * z + .030) - .007, .02 - z, .004), .004), .004);      // the brim
  for (const [a, b, l] of [[.022, .0, .034], [.055, -.012, .030]]) d = smax(d, -(box(X, 0, z, a + .05 * (z - b), 0, b, .0062, 1, l, .006) + (y < .07 ? .05 : 0)), .004); d -= .0035 * bell(X - .038, .012) * step3(.09, .12, y); return smax(d, -.070 - y, .012); });      // vents, and a rib between them
const hat = skull((x, y, z) => { const a = atan2(x, z + .02), r = .0026 * abs(sin(a * 21)); let d = ell(x, y, z, 0, .062, -.022, .096, .108, .115) - r * .8; d = smax(d, -(.72 * y - .69 * z) - .006, .016); d = smin(d, smax(abs(ell(x, y, z, 0, .045, -.016, .098, .114, .118)) - .009 - r, abs(.72 * y - .69 * z - .024) - .021, .01), .006); return d; });
const pom = skull((x, y, z) => ell(x, y, z, 0, .186, -.034, .034, .032, .034) - .008 * vn(x * 170, y * 170, z * 170));
const goggles = skull((x, y, z) => { const X = abs(x), mid = y - .010 + .10 * x * x, face = ell(x, y, z, 0, .004, .006, .098, .10, .118); return smax(smax(face, abs(mid) - .042 + .010 * bell(X, .016) * (mid < 0 ? 1 : 0), .016), .040 - z, .02); });
const band = skull((x, y, z) => smax(ell(x, y, z, 0, .036, -.022, .1155, .117, .1415), smax(abs(y - .016 - .12 * max(0, -z)) - .0165, z - .058, .004), .005));

/* ---- from shapes to a surface ---- */
const out = {v: [], i: [], parts: []}, all = [];
function net(sd, lo, hi, h, kind, bones, tone = () => 0) {
  const [nx, ny, nz] = [0, 1, 2].map(i => ceil((hi[i] - lo[i]) / h) + 1), d = new Float32Array(nx * ny * nz), at = new Int32Array(nx * ny * nz).fill(-1), S = [1, nx, nx * ny], first = out.v.length;
  for (let k = 0, q = 0; k < nz; k++) for (let j = 0; j < ny; j++) for (let i = 0; i < nx;) { const v = sd(lo[0] + i * h, lo[1] + j * h, lo[2] + k * h), n = min(nx - i, max(1, floor(abs(v) / h * .4))); for (let m = 0; m < n; m++) d[q++] = v; i += n; }
  const E = [[0, 1], [2, 3], [4, 5], [6, 7], [0, 2], [1, 3], [4, 6], [5, 7], [0, 4], [1, 5], [2, 6], [3, 7]], e = h * .35;
  for (let k = 0; k < nz - 1; k++) for (let j = 0; j < ny - 1; j++) for (let i = 0; i < nx - 1; i++) {
    const o = i + j * S[1] + k * S[2], c = [0, 1, 2, 3, 4, 5, 6, 7].map(b => d[o + (b & 1) + (b >> 1 & 1) * S[1] + (b >> 2) * S[2]]); let s = 0; for (const v of c) if (v < 0) s++; if (!s || s === 8) continue;
    let p = [0, 0, 0], n = 0; for (const [a, b] of E) if ((c[a] < 0) !== (c[b] < 0)) { const t = c[a] / (c[a] - c[b]); for (let q = 0; q < 3; q++) { const u = a >> q & 1, v = b >> q & 1; p[q] += u + (v - u) * t; } n++; }
    p = [lo[0] + (i + p[0] / n) * h, lo[1] + (j + p[1] / n) * h, lo[2] + (k + p[2] / n) * h]; let g; for (let r = 0; r < 3; r++) { const [x, y, z] = p; g = norm([sd(x + e, y, z) - sd(x - e, y, z), sd(x, y + e, z) - sd(x, y - e, z), sd(x, y, z + e) - sd(x, y, z - e)]); if (r < 2) p = add(p, g, -clamp(sd(x, y, z), -h, h) * .8); }
    at[o] = out.v.length; out.v.push({p, n: g, kind, bones, tone: tone(...p)}); }
  for (let k = 1; k < nz - 1; k++) for (let j = 1; j < ny - 1; j++) for (let i = 1; i < nx - 1; i++) { const o = i + j * S[1] + k * S[2];
    for (let a = 0; a < 3; a++) if ((d[o] < 0) !== (d[o + S[a]] < 0)) { const u = S[(a + 1) % 3], v = S[(a + 2) % 3], q = [at[o], at[o - u], at[o - u - v], at[o - v]]; if (q.includes(-1)) continue; const t = [[q[0], q[1], q[2]], [q[0], q[2], q[3]]]; for (const [A, B, C] of t) { const m = [0, 1, 2].map(x => out.v[A].n[x] + out.v[B].n[x] + out.v[C].n[x]), P = out.v; const face = (() => { const a = sub(P[B].p, P[A].p), b = sub(P[C].p, P[A].p); return [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]]; })(); dot(face, m) >= 0 ? out.i.push(A, B, C) : out.i.push(A, C, B); } } }
  return out.v.length - first;
}
// (what always lies under something else is left out: `under` says how deep a point lies in what covers it)
const part = (name, under, ...l) => { const at = out.i.length, v0 = out.v.length; for (const a of l) net(...a); const tri = out.i.splice(at), pts = out.v.splice(v0), hid = pts.map(q => under(...q.p) > 0), id = new Int32Array(pts.length).fill(-1);
  for (let k = 0; k < tri.length; k += 3) { const t = [tri[k] - v0, tri[k + 1] - v0, tri[k + 2] - v0]; if (t.every(q => hid[q])) continue; for (const q of t) { if (id[q] < 0) { id[q] = 1; } } out.i.push(...t); } let n = v0; pts.forEach((q, k) => { if (id[k] > 0) { id[k] = n++; out.v.push(q); } }); for (let k = at; k < out.i.length; k++) out.i[k] = id[out.i[k]]; out.parts.push(out.i.length - at); console.log(name.padEnd(10), n - v0, 'points', (out.i.length - at) / 3, 'triangles'); };

/* ---- the bones: those of the bare body next to a point ---- */
const NAMES = ['pelvis', 'spine', 'spine1', 'spine2', 'neck', 'head', ...['F', 'B'].flatMap(s => ['clav', 'upA', 'upB', 'foA', 'foB', 'hand', 'thA', 'thB', 'calf', 'foot', 'toe', ...[0, 1, 2, 3, 4].flatMap(f => [0, 1, 2].map(k => 'f' + f + k))].map(b => b + s))], ID = Object.fromEntries(NAMES.map((n, i) => [n, i]));
const skin = (() => { const z = gunzipSync(readFileSync(new URL('suit.bin.gz', dir))), n = z.readUInt32LE(0), c = z.subarray(8), v = Buffer.alloc(n * STEP); for (let k = 0, o = 0; k < STEP; k++) for (let p = 0, x = 0; p < n; p++) { x = x + c[o++] & 255; v[p * STEP + k] = x; } return Array.from({length: n}, (_, p) => ({p: [0, 2, 4].map(q => v.readInt16LE(p * STEP + q) / 16384), b: [0, 1, 2, 3].filter(q => v[p * STEP + 24 + q]).map(q => [v[p * STEP + 20 + q], v[p * STEP + 24 + q] / 255])})); })();
const close = (r0, only = () => true) => { const S = skin.filter(s => only(s.p)); return p => { const sum = {}; let r = r0; for (let go = 0; go < 4; go++, r *= 1.6) { let any = 0; for (const s of S) { const f = (s.p[0] - p[0]) ** 2 + (s.p[1] - p[1]) ** 2 + (s.p[2] - p[2]) ** 2; if (f > r * r) continue; const g = (1 - f / r / r) ** 2 / (f + 4e-4); any += g; for (const [b, w] of s.b) sum[b] = (sum[b] || 0) + w * g; } if (any) break; } return sum; }; };
const near = close(.085), nearHand = close(.03, p => p[0] > .5), blend = (a, b, t) => { const o = {}; for (const [m, k] of [[a, 1 - t], [b, t]]) { const s = Object.values(m).reduce((x, y) => x + y, 0) || 1; for (const q in m) o[q] = (o[q] || 0) + m[q] / s * k; } return o; }, one = n => () => ({[ID[n]]: 1});
const dressed = p => { const y = p[1], w = near(p), low = trousers(...p) > .004 && y < .96 && p[0] < .25; return low ? blend(w, {[ID.pelvis]: 1}, .35 * step3(.96, .88, y)) : w; };      // the hem hangs from the hips, half and half
const onBack = p => p[2] < -.155 || p[2] < -.13 && p[1] < 1.4 && p[0] < .14 ? blend({[ID.spine1]: 1}, {[ID.spine2]: 1}, step3(1.0, 1.32, p[1])) : near(p), shaft = p => blend({[ID.footF]: 1}, {[ID.calfF]: 1}, step3(.12, .2, p[1])), scarf = p => blend({[ID.neck]: 1}, {[ID.head]: 1}, step3(1.52, 1.6, p[1]));

const H = .0165, L = -.024, never = () => 0;
part('clothes', (x, y, z) => y > .95 && y < 1.5 && z < -.05 ? -.012 - pack(x, y, z) : y > 1.5 ? -.012 - neck(x, y, z) : 0, [clothes, [L, .10, -.24], [.62, 1.62, .22], H, 9, dressed]);
part('gloves', never, [glove, [.52, .88, .03], [.70, 1.11, .19], .0082, 10, nearHand]);
part('skiboots', (x, y, z) => -.022 - trousers(x, y, z), [skiboot, [.03, -.012, -.12], [.23, .20, .24], .0105, 11, shaft]);
part('softboots', (x, y, z) => -.022 - trousers(x, y, z), [softboot, [.03, -.012, -.12], [.23, .20, .24], .0115, 14, shaft]);
part('pack', (x, y, z) => -.007 - jacket(x, y, z), [pack, [L, .94, -.36], [.24, 1.50, .20], .0150, 12, onBack]);
part('tube', never, [neck, [L, 1.49, -.12], [.12, 1.69, .17], .0120, 13, scarf]);
part('helmet', never, [helmet, [L, 1.60, -.17], [.13, 1.86, .17], .0105, 5, one('head')]);
part('hat', never, [hat, [L, 1.62, -.15], [.13, 1.88, .17], .0112, 15, one('head')], [pom, [L, 1.82, -.07], [.05, 1.93, .05], .008, 15, one('head')]);
part('goggles', never, [goggles, [L, 1.62, .03], [.12, 1.77, .17], .0092, 6, one('head')], [band, [L, 1.66, -.16], [.14, 1.76, .10], .0098, 7, one('head')]);
part('bindings', never, [binding, [.02, -.012, -.15], [.25, .27, .24], .0098, 8, one('footF')]);

/* ---- how much of the sky a point sees: a few looks outwards through everything that is always there ---- */
const world = (x, y, z) => { let d = clothes(x, y, z); if (y > .9 && y < 1.55) d = min(d, pack(abs(x), y, z)); if (y > 1.45) d = min(d, neck(x, y, z), helmet(x, y, z)); if (y < .35) d = min(d, skiboot(abs(x), y, z)); if (abs(x) > .48) d = min(d, glove(abs(x), y, z)); return d; };
const UP = []; for (let i = 0; i < 14; i++) { const h = 1 - (i + .5) / 14, a = i * 2.39996, r = sqrt(1 - h * h); UP.push([cos(a) * r, h, sin(a) * r]); }
for (const q of out.v) { const n = q.n, t = norm(abs(n[1]) < .9 ? [n[2], 0, -n[0]] : [1, 0, 0]), b = [n[1] * t[2] - n[2] * t[1], n[2] * t[0] - n[0] * t[2], n[0] * t[1] - n[1] * t[0]]; let s = 0, w = 0; for (const u of UP) { const g = [0, 1, 2].map(i => t[i] * u[0] + n[i] * u[1] + b[i] * u[2]); let open = 1; for (const r of [.016, .036, .075, .14]) { const p = add(add(q.p, n, .004), g, r); open = min(open, world(...p) / (r * .55)); } s += clamp(open) * u[1]; w += u[1]; } q.open = s / w; }

/* ---- packed ---- */
const n = out.v.length, m = out.i.length; if (n > 32000) throw Error('too many points for the mirrored half'); const v = Buffer.alloc(n * STEP);
out.v.forEach((q, k) => { const o = k * STEP, w = Object.entries(q.bones(q.p)).sort((a, b) => b[1] - a[1]).slice(0, 4), sum = w.reduce((a, b) => a + b[1], 0); q.p.forEach((x, i) => v.writeInt16LE(Math.round(x * 4096) * 4, o + i * 2)); v[o + 6] = Math.round(q.open * 31) * 8; v[o + 7] = q.kind * 16; q.n.forEach((x, i) => v.writeInt8(Math.round(x * 42) * 3, o + 8 + i)); let left = 255; w.forEach(([b, k], i) => { k = Math.round(k / sum * 25) * 10; v[o + 20 + i] = +b; if (i) { v[o + 24 + i] = k; left -= k; } }); v[o + 24] = left; });
const head = Buffer.alloc(8 + 4 * PARTS.length); head.writeUInt32LE(n, 0); head.writeUInt32LE(m, 4); out.parts.forEach((x, i) => head.writeUInt32LE(x, 8 + i * 4));
const col = Buffer.alloc(n * STEP), tri = Buffer.alloc(m * 2); for (let k = 0, o = 0; k < STEP; k++) for (let p = 0, was = 0; p < n; p++) { const x = v[p * STEP + k]; col[o++] = x - was & 255; was = x; } for (let k = 0, was = 0; k < m; k++) { const x = out.i[k] - was & 65535; was = out.i[k]; tri[k] = x & 255; tri[m + k] = x >> 8; }
const z = gzipSync(Buffer.concat([head, col, tri]), {level: 9}); writeFileSync(new URL('snow.bin.gz', dir), z); console.log(n, 'points of the half,', m / 3, 'triangles,', z.length, 'bytes');
