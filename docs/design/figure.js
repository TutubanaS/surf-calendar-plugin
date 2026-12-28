/* The person on the stage (ride.js): a real body with a skeleton in it.

   Body, head and winter clothes come from Microsoft's Rocketbox avatars (MIT licence: rider/LICENSE.txt), packed small by
   tools/rider.mjs; the wetsuit is painted onto the bare body here, by how cold the day feels. Helmet, hat, goggles and boots are
   soft shapes (`helmet`, `boot` ...: each says how far a point is from its skin) that are turned into a surface when they are first needed.
   Everything stands in one rest: arms half out, looking along z, its left side at +x. Every point hangs on up to four of the BONES,
   and `bones(j)` says from the joints of a moment where each bone is. In the joints' names F is the front side of somebody standing
   across a board (the left), B the back one.

     FIGURE.load(what)      a promise of {v, i}: the points (28 bytes each, see tools/rider.mjs) and triangles of 'head', 'suit' or 'coat'
     FIGURE.maps(what)      a promise of its pictures, as image bitmaps
     FIGURE.here            what has come so far, by its name ('head', 'maps head' ...)
     FIGURE.grow(what)      a generator that makes the things worn with 'suit' or 'coat', a little at a time: {v, i, parts}, parts[name] = [first, count]
     FIGURE.bones(j)        where the bones are, three rows of four numbers each
     FIGURE.BODY            how long arms, legs and back are
     FIGURE.VS, FIGURE.PAINT   the program: where a point goes, and what its place on the body looks like */
window.FIGURE = (() => {
  const {abs, min, max, sqrt, sin, cos, floor, ceil, PI} = Math, HERE = typeof document === 'undefined' ? null : new URL('rider/', document.currentScript && document.currentScript.src || window.RIDER || location.href);
  const add = (a, b, k = 1) => [a[0] + b[0] * k, a[1] + b[1] * k, a[2] + b[2] * k], sub = (a, b) => [a[0] - b[0], a[1] - b[1], a[2] - b[2]], mul = (a, k) => [a[0] * k, a[1] * k, a[2] * k], mix = (a, b, t) => a + (b - a) * t;
  const dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2], cross = (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
  const len = a => sqrt(dot(a, a)), norm = a => mul(a, 1 / (len(a) || 1)), clamp = (x, a = 0, b = 1) => min(b, max(a, x)), lerp = (a, b, t) => add(mul(a, 1 - t), b, t);

  /* ---- what is worn: soft shapes, about the middle of the skull. A surfer's boot is one too, but it hangs on the same bones as the foot in it (`clothe`): on one bone alone it was stiff, and the leg came out through its side as soon as the ankle bent. ---- */
  const smin = (a, b, k) => { const h = max(k - abs(a - b), 0) / k; return min(a, b) - h * h * k * .25; }, smax = (a, b, k) => -smin(-a, -b, k);
  const ell = (x, y, z, cx, cy, cz, rx, ry, rz) => { x = (x - cx) / rx; y = (y - cy) / ry; z = (z - cz) / rz; const a = sqrt(x * x + y * y + z * z), b = sqrt(x * x / rx / rx + y * y / ry / ry + z * z / rz / rz); return b < 1e-6 ? -min(rx, ry, rz) : a * (a - 1) / b; };
  const cone = (x, y, z, ax, ay, az, bx, by, bz, r0, r1) => { x -= ax; y -= ay; z -= az; bx -= ax; by -= ay; bz -= az; const t = clamp((x * bx + y * by + z * bz) / (bx * bx + by * by + bz * bz)); x -= bx * t; y -= by * t; z -= bz * t; return sqrt(x * x + y * y + z * z) - r0 - (r1 - r0) * t; };
  const helmet = (x, y, z) => { let d = ell(x, y, z, 0, .036, -.022, .104, .106, .128); d = smax(d, -(.6 * y - .8 * z) - .04, .016); d = smin(d, smax(ell(x, y, z, 0, .02, -.02, .099, .075, .08), abs(z + .012) - .034, .02), .02); return smax(d, -.052 - y, .012); };
  const beanie = (x, y, z) => { const r = .0022 * sin(Math.atan2(x, z + .02) * 34); let d = ell(x, y, z, 0, .06, -.02, .092, .108, .11) + r; d = smax(d, -(.72 * y - .69 * z) - .006, .016); return smin(d, smax(abs(ell(x, y, z, 0, .045, -.014, .091, .11, .109)) - .008 + r, abs(.72 * y - .69 * z - .022) - .017, .008), .01); };
  const lens = (x, y, z) => smax(smax(ell(x, y, z, 0, .006, .012, .09, .09, .13), abs(y - .012 + .12 * x * x) - .034, .014), .036 - z, .02);
  const strap = (x, y, z) => smax(ell(x, y, z, 0, .034, -.018, .108, .11, .133), abs(y - .014 - .2 * max(0, -z)) - .013, .006);

  // the boot, seen from the ankle: u to the outside, y up from the ground, w along the foot. The toes are one cap, there is a sole under it all, and the top is open where the leg goes in
  const disc = (u, w, cu, cw, r) => sqrt((u - cu) * (u - cu) + (w - cw) * (w - cw)) - r, TURN = [cos(.249), sin(.249)];
  const last = (u, y, w) => {
    const fore = smin(smin(disc(u, w, .008, .116, .061), disc(u, w, -.016, .172, .045), .02), min(disc(u, w, .02, .152, .046), disc(u, w, .01, .072, .054)), .02), t = clamp((.215 - w) / .155, 0, 1.2), top = .034 + .06 * Math.pow(t, 1.7) - 3.4 * (u - .002) * (u - .002);
    let d = smax(fore, y - top, .024); d = smin(d, smax(smin(fore, disc(u, w, .007, -.022, .05), .09), y - .02, .012), .012);
    d = smin(d, ell(u, y, w, .007, .042, -.02, .049, .058, .057), .02); d = smin(d, cone(u, y, w, .001, .098, .006, .008, .044, .1, .046, .042), .03);
    d = smin(d, cone((u + .001) * 1.24, y, w, 0, .22, -.01, 0, .06, -.012, .05, .051), .025); return smax(smax(d, -.004 - y, .008), y - .178, .006); };
  const boot = s => (x, y, z) => { x = s * x - AT.an[0]; z -= AT.an[2]; return last(x * TURN[0] - z * TURN[1], y, x * TURN[1] + z * TURN[0]); };

  /* ---- from shapes to a surface: a net is laid over the places where the distance changes sign, and drawn onto the skin ---- */
  function* net(sd, lo, hi, h, out, hang, mat) {
    const [nx, ny, nz] = [0, 1, 2].map(i => ceil((hi[i] - lo[i]) / h) + 1), d = new Float32Array(nx * ny * nz), at = new Int32Array(nx * ny * nz).fill(-1), first = out.i.length, S = [1, nx, nx * ny];
    for (let k = 0, q = 0; k < nz; k++, yield) for (let j = 0; j < ny; j++) for (let i = 0; i < nx; ) {      // far from the skin the next few places need no asking
      const v = sd(lo[0] + i * h, lo[1] + j * h, lo[2] + k * h), n = min(nx - i, max(1, floor(abs(v) / h * .6))); for (let m = 0; m < n; m++) d[q++] = v; i += n; }
    const E = [[0, 1], [2, 3], [4, 5], [6, 7], [0, 2], [1, 3], [4, 6], [5, 7], [0, 4], [1, 5], [2, 6], [3, 7]], e = h * .4;
    for (let k = 0; k < nz - 1; k++) for (let j = 0; j < ny - 1; j++, j % 8 || (yield)) for (let i = 0; i < nx - 1; i++) {
      const o = i + j * S[1] + k * S[2], c = [0, 1, 2, 3, 4, 5, 6, 7].map(b => d[o + (b & 1) + (b >> 1 & 1) * S[1] + (b >> 2) * S[2]]); let s = 0; for (const v of c) if (v < 0) s++; if (!s || s === 8) continue;
      let p = [0, 0, 0], n = 0; for (const [a, b] of E) if ((c[a] < 0) !== (c[b] < 0)) { const t = c[a] / (c[a] - c[b]); for (let q = 0; q < 3; q++) { const u = a >> q & 1, v = b >> q & 1; p[q] += u + (v - u) * t; } n++; }
      p = [lo[0] + (i + p[0] / n) * h, lo[1] + (j + p[1] / n) * h, lo[2] + (k + p[2] / n) * h]; let g;
      for (let r = 0; r < 2; r++) { const [x, y, z] = p; g = norm([sd(x + e, y, z) - sd(x - e, y, z), sd(x, y + e, z) - sd(x, y - e, z), sd(x, y, z + e) - sd(x, y, z - e)]); p = add(p, g, -clamp(sd(x, y, z), -h, h) * .9); }
      const q1 = add(p, g, .035), q2 = add(p, g, .09), shut = clamp(min(sd(...q1) / .035, sd(...q2) / .09 + .1));      // how open to the light it lies
      at[o] = out.n++; out.v.push(...add(p, hang[1]), ...g, ID[hang[0]], shut, mat); }
    for (let k = 1; k < nz - 1; k++, yield) for (let j = 1; j < ny - 1; j++) for (let i = 1; i < nx - 1; i++) { const o = i + j * S[1] + k * S[2];
      for (let a = 0; a < 3; a++) if ((d[o] < 0) !== (d[o + S[a]] < 0)) { const u = S[(a + 1) % 3], v = S[(a + 2) % 3], q = [at[o], at[o - u], at[o - u - v], at[o - v]]; if (q.includes(-1)) continue; out.i.push(q[0], q[1], q[2], q[0], q[2], q[3]); } }
    return [first, out.i.length - first];
  }

  /* ---- the skeleton: where its joints are when it stands at rest, metres ---- */
  const FINGERS = [[[.5886, 1.0267, .1186], [.587, 1.0058, .1375], [.5886, .9792, .1533]], [[.6381, .9812, .1331], [.6513, .9544, .1424], [.6575, .9323, .1485]], [[.6464, .9765, .1112], [.6602, .9425, .121], [.6668, .9158, .1284]], [[.647, .9746, .0886], [.6566, .9436, .0977], [.6611, .9205, .1043]], [[.6395, .9727, .0684], [.6428, .9446, .0754], [.6439, .9298, .0792]]];
  const AT = {hip: [0, .8952, 0], chest: [0, 1.3212, -.0197], neck: [0, 1.5208, -.0122], head: [0, 1.687, .0207], clav: [.0728, 1.4594, -.0236], sh: [.2104, 1.4281, -.0254], el: [.4161, 1.2299, -.0192], ha: [.5876, 1.0456, .0809], hi: [.0884, .8952, 0], kn: [.1095, .497, .0163], an: [.117, .1016, -.0145], to: [.1511, .0024, .1193]};
  const BODY = {back: AT.chest[1] - AT.hip[1], neck: AT.neck[1] - AT.chest[1], head: len(sub(AT.head, AT.neck)), across: AT.sh[0], up: AT.sh[1] - AT.chest[1], hips: AT.hi[0], upper: len(sub(AT.el, AT.sh)), fore: len(sub(AT.ha, AT.el)), thigh: len(sub(AT.kn, AT.hi)), shin: len(sub(AT.an, AT.kn)), ankle: AT.an[1]};
  const BONES = ['pelvis', 'spine', 'spine1', 'spine2', 'neck', 'head', ...['F', 'B'].flatMap(s => ['clav', 'upA', 'upB', 'foA', 'foB', 'hand', 'thA', 'thB', 'calf', 'foot', 'toe', ...[0, 1, 2, 3, 4].flatMap(f => [0, 1, 2].map(k => 'f' + f + k))].map(b => b + s))], ID = Object.fromEntries(BONES.map((b, i) => [b, i]));
  const flip = p => [-p[0], p[1], p[2]];
  // where a bone is and which way it lies: y along it, z the side that looks ahead
  const frame = (o, y, z) => { y = norm(y); z = norm(sub(z, mul(y, dot(z, y)))); return {o, x: cross(y, z), y, z}; };
  const across = (o, x, y) => { y = norm(y); x = norm(sub(x, mul(y, dot(x, y)))); return {o, x, y, z: cross(x, y)}; };
  const into = (f, v) => [dot(f.x, v), dot(f.y, v), dot(f.z, v)], outOf = (f, v) => add(add(mul(f.x, v[0]), f.y, v[1]), f.z, v[2]), at = (f, v) => add(f.o, outOf(f, v));
  // v carried along by the shortest turn that takes a to b
  const carry = (a, b, v) => { const k = cross(a, b), c = dot(a, b); if (c < -.999) return v; const d = dot(k, v) / (1 + c); return add(add(mul(v, c), cross(k, v)), k, d); };
  const turnX = (f, o, a) => { const c = cos(a), s = sin(a); return {o, x: f.x, y: add(mul(f.y, c), f.z, s), z: add(mul(f.z, c), f.y, -s)}; };
  let REST = null, LOCAL = null;
  function frames(j) {
    const P = [], put = f => P.push(f), spine = norm(sub(j.chest, j.hip)), hx = norm(sub(j.hiF, j.hiB)), sx = j.side || norm(sub(j.shF, j.shB)), seat = norm(j.seat || spine), rib = norm(j.rib || lerp(spine, norm(sub(j.neck, j.chest)), .5));
    // the back is one curve from the pelvis to the ribs, and what the shoulders turn against the hips is spread along it
    const reach = len(sub(j.chest, j.hip)), a = mul(seat, reach), b = mul(rib, reach), low = across(j.hip, hx, seat), top = across(j.chest, sx, rib); put(low);
    for (const [t, w] of [[.282, .28], [.641, .66]]) { const t2 = t * t, t3 = t2 * t; put(across(add(add(add(mul(j.hip, 2 * t3 - 3 * t2 + 1), a, t3 - 2 * t2 + t), j.chest, 3 * t2 - 2 * t3), b, t3 - t2), lerp(hx, sx, w), add(add(add(mul(j.hip, 6 * t2 - 6 * t), a, 3 * t2 - 4 * t + 1), j.chest, 6 * t - 6 * t2), b, 3 * t2 - 2 * t))); } put(top);
    const up = norm(sub(j.head, j.neck)), ahead = j.look || cross(sx, up), skull = across(j.head, cross(up, ahead), up); put(across(j.neck, lerp(sx, skull.x, .45), lerp(rib, up, .55))); put(skull);
    for (const s of ['F', 'B']) {
      const m = s === 'F' ? 1 : -1, sh = j['sh' + s], el = j['el' + s], ha = j['ha' + s], hi = j['hi' + s], kn = j['kn' + s], an = j['an' + s], clav = add(add(add(j.chest, top.x, m * AT.clav[0]), top.y, AT.clav[1] - AT.chest[1]), top.z, AT.clav[2] - AT.chest[2]); put(frame(clav, sub(sh, clav), top.z));
      const u = norm(sub(el, sh)), f = norm(sub(ha, el)), c = clamp(dot(u, f), -1, 1), e = sub(f, mul(u, c)), n = len(e), z = norm(add(e, sub(top.z, mul(u, dot(top.z, u))), .12 * (1 - n))), full = frame(sh, u, z), L = LOCAL && LOCAL[s];
      put(L ? frame(sh, u, outOf(top, carry(L.u, into(top, u), L.uz))) : full); put(full); const elbow = frame(el, f, sub(mul(z, max(c, -.98)), mul(u, n))), hand = frame(ha, j['hd' + s] || f, j['pm' + s] || add(mul(z, -.2), mul(top.y, -1))); put(elbow); put(frame(el, f, carry(hand.y, f, hand.z))); put(hand);
      const t = norm(sub(kn, hi)), h = norm(sub(an, kn)), toe = sub(j['to' + s], an), k = dot(t, h), q = norm(add(sub(mul(t, k), h), sub(toe, mul(t, dot(toe, t))), .6)), whole = frame(hi, t, q);
      put(L ? frame(hi, t, outOf(low, carry(L.t, into(low, t), L.tz))) : whole); put(whole); put(frame(kn, h, add(mul(q, max(k, 0)), t, len(sub(mul(t, k), h)))));
      const y = norm(j.sole || add(mul(h, -1), toe, .4)), foot = frame(an, y, toe), bend = j['bend' + s] || 0; put(foot); const ball = add(add(an, foot.z, .138), foot.y, -.0992); put(bend ? turnX(foot, ball, bend) : {...foot, o: ball});
      // the fingers: how far each is closed (0 straight, 1 a fist), the little one a bit more than the first
      const curl = j['curl' + s] == null ? .3 : j['curl' + s], F = L && L.fingers; for (let i = 0; i < 5; i++) { if (!F) { FINGERS[i].forEach(p => put({...hand, o: m > 0 ? p : flip(p)})); continue; }
        if (!i) { const w = curl * .9, r = (g, o, a, b) => { const v = g; let q = turnX(v, o, a); const c = cos(b), d = sin(b); return {o, y: q.y, x: add(mul(q.x, c), q.z, -d * m), z: add(mul(q.z, c), q.x, d * m)}; }; let g = r(hand, at(hand, F[0][0]), w * .5, w * .75); put(g); for (let k = 1; k < 3; k++) { g = r(g, at(g, sub(F[0][k], F[0][k - 1])), w * .5, w * .45); put(g); } continue; }
        const w = clamp(curl * (.86 + .09 * i), 0, 1.02); let g = turnX(hand, at(hand, F[i][0]), w * 1.35); put(g); g = turnX(g, at(g, sub(F[i][1], F[i][0])), w * 1.7); put(g); put(turnX(g, at(g, sub(F[i][2], F[i][1])), w * 1.1)); }
    }
    return P;
  }
  {      // the same sums on the body at rest say how every bone lies there
    const j = {hip: AT.hip, chest: AT.chest, neck: AT.neck, head: AT.head, side: [1, 0, 0], seat: [0, 1, 0], rib: [0, 1, 0], look: [0, 0, 1], sole: [0, 1, 0], curlF: 0, curlB: 0}, hd = norm(sub(FINGERS[2][0], AT.ha)), pm = norm(cross(hd, sub(FINGERS[1][0], FINGERS[4][0])));
    for (const [s, g] of [['F', p => p], ['B', flip]]) { for (const k of ['sh', 'el', 'ha', 'hi', 'kn', 'an', 'to']) j[k + s] = g(AT[k]); j['hd' + s] = g(hd); j['pm' + s] = g(pm[0] < 0 ? pm : mul(pm, -1)); }
    REST = frames(j); LOCAL = {}; const top = REST[ID.spine2], low = REST[ID.pelvis]; for (const [s, g] of [['F', p => p], ['B', flip]]) { const U = REST[ID['upB' + s]], T = REST[ID['thB' + s]], H = REST[ID['hand' + s]]; LOCAL[s] = {u: into(top, U.y), uz: into(top, U.z), t: into(low, T.y), tz: into(low, T.z), fingers: FINGERS.map((l, i) => l.map((p, k) => k ? into(H, g(p)) : into(H, sub(g(p), H.o))))}; for (const l of LOCAL[s].fingers) { const o = into(H, H.o); for (let k = 1; k < 3; k++) l[k] = sub(l[k], o); } }
  }
  const rows = new Float32Array(BONES.length * 12);
  function bones(j) {
    frames(j).forEach((p, i) => { const r = REST[i]; for (let a = 0; a < 3; a++) { let t = p.o[a]; for (let b = 0; b < 3; b++) { const m = p.x[a] * r.x[b] + p.y[a] * r.y[b] + p.z[a] * r.z[b]; rows[i * 12 + a * 4 + b] = m; t -= m * r.o[b]; } rows[i * 12 + a * 4 + 3] = t; } });
    return rows;
  }

  /* ---- what comes over the net ---- */
  const got = {}, here = {}, once = (k, f) => got[k] = got[k] || f().then(v => here[k] = v, e => { delete got[k]; throw e; }), STEP = 28;
  const load = what => once(what, async () => {
    const r = await fetch(new URL(what + '.bin.gz', HERE)); if (!r.ok) throw Error('rider ' + r.status); const all = await new Response(r.body.pipeThrough(new DecompressionStream('gzip'))).arrayBuffer(), d = new DataView(all), n = d.getUint32(0, true), m = d.getUint32(4, true), c = new Uint8Array(all, 8), v = new Uint8Array(n * STEP), i = new Uint16Array(m);
    for (let k = 0, o = 0; k < STEP; k++) for (let p = 0, x = 0; p < n; p++) { x = x + c[o++] & 255; v[p * STEP + k] = x; } for (let k = 0, x = 0, o = n * STEP; k < m; k++) { x = x + c[o + k] + (c[o + m + k] << 8) & 65535; i[k] = x; }
    return {v, i};
  });
  const maps = what => once('maps ' + what, () => Promise.all([what, what + '-n'].map(async n => { const r = await fetch(new URL(n + '.webp', HERE)); if (!r.ok) throw Error('rider ' + r.status); return createImageBitmap(await r.blob(), {premultiplyAlpha: 'none', colorSpaceConversion: 'none'}); })));
  // what lies close on the body bends where the body bends: every point takes its bones from the skin next to it
  function* clothe(v, first, body) {
    const d = new DataView(body.v.buffer, body.v.byteOffset), near = []; for (let o = 0; o < body.v.length; o += STEP) { const y = d.getInt16(o + 2, true) / 16384; if (y < .3) near.push([d.getInt16(o, true) / 16384, y, d.getInt16(o + 4, true) / 16384, o]); }
    for (let k = first; k < v.length / 9; k++) { const x = v[k * 9], y = v[k * 9 + 1], z = v[k * 9 + 2], sum = {}; for (const [a, b, c, o] of near) if (a * x > 0) { const f = (a - x) ** 2 + (b - y) ** 2 + (c - z) ** 2; if (f > .004) continue; const g = 1 / (f + 1.5e-4) ** 3; for (let q = 0; q < 4; q++) { const w = body.v[o + 24 + q]; if (w) sum[body.v[o + 20 + q]] = (sum[body.v[o + 20 + q]] || 0) + w * g; } }
      const l = Object.entries(sum).sort((a, b) => b[1] - a[1]).slice(0, 4), all = l.reduce((a, b) => a + b[1], 0); if (all) v[k * 9 + 6] = l.map(([b, w]) => [+b, w / all]); if (k % 48 === 0) yield; }
  }
  // the things of soft shapes, in the same 28 bytes a point
  function* grow(what) {
    const out = {v: [], i: [], n: 0}, parts = {}, wide = what === 'coat', swap = f => (x, y, z) => f(-x, y, z), put = function* (name, ...l) { const at = out.i.length; for (const a of l) yield* net(a[0], a[1], a[2], a[3], out, a[4], a[5]); parts[name] = [at, out.i.length - at]; };
    if (wide) { yield* put('helmet', [helmet, [-.12, -.08, -.16], [.12, .18, .13], .0095, ['head', AT.head], 5]); yield* put('beanie', [beanie, [-.12, -.08, -.15], [.12, .19, .13], .009, ['head', AT.head], 5]); yield* put('goggles', [lens, [-.11, -.05, .01], [.11, .07, .17], .0075, ['head', AT.head], 6], [strap, [-.12, -.03, -.16], [.12, .1, .13], .009, ['head', AT.head], 7]); }
    else { yield* put('boots', ...[1, -1].map(s => [boot(s), s > 0 ? [.03, -.025, -.13] : [-.25, -.025, -.13], s > 0 ? [.25, .2, .23] : [-.03, .2, .23], .0088, [s > 0 ? 'footF' : 'footB', [0, 0, 0]], 4])); yield* clothe(out.v, 0, here.suit); }
    const n = out.n, b = new ArrayBuffer(n * STEP), d = new DataView(b); for (let k = 0; k < n; k++) { const [x, y, z, a, b, c, bone, shut, kind] = out.v.slice(k * 9, k * 9 + 9), o = k * STEP; [x, y, z].forEach((v, q) => d.setInt16(o + q * 2, Math.round(v * 16384), true)); d.setUint8(o + 6, Math.round(shut * 255)); d.setUint8(o + 7, kind * 16); [a, b, c].forEach((v, q) => d.setInt8(o + 8 + q, Math.round(v * 127))); d.setInt8(o + 12, 127); d.setInt8(o + 15, 127); if (bone.length) { let left = 255; bone.forEach(([b, w], q) => { w = q ? Math.round(w * 255) : 0; d.setUint8(o + 20 + q, b); if (q) d.setUint8(o + 24 + q, w); left -= w; }); d.setUint8(o + 24, left); } else { d.setUint8(o + 20, bone); d.setUint8(o + 24, 255); } }
    return {v: new Uint8Array(b), i: new Uint16Array(out.i), parts};
  }

  /* ---- the program ---- */
  // how far inside the cloth a place on the body lies (metres; under zero it is bare): uCut says how far arms and legs are covered, from the shoulder and from the hip
  const CLOTH = `uniform vec2 uCut; uniform float uGlove, uBoot; uniform int uPart;
float down(vec3 a){ return dot(vec3(abs(a.x), a.yz) - vec3(.2104, 1.4281, -.0254), vec3(.69, -.697, .193)); }
bool isArm(vec3 a){ return abs(a.x) > .2 && a.y > .86; }
float cloth(vec3 a){ if (isArm(a)) { float u = down(a); return uGlove > 0. && u > .5 ? .01 : uCut.x - u; } float leg = a.y - (.895 - uCut.y); return uCut.x < 0. ? min(leg, .99 + .02 * a.z / .1 - a.y) : a.y > 1.2 ? 1.522 - .3 * (a.z + .02) - a.y : leg; }
`;
  const VS = `layout(location = 0) in vec3 a; layout(location = 1) in vec2 k; layout(location = 2) in vec4 n; layout(location = 3) in vec4 t; layout(location = 4) in vec2 q; layout(location = 5) in vec4 b; layout(location = 6) in vec4 w;
uniform mat4 uVP; uniform vec4 uB[${BONES.length * 3}]; uniform int uWear; ` + CLOTH + `out vec3 vP, vN, vT, vM; out vec4 vQ; out float vF; flat out float vK;
float onFoot(vec4 b, vec4 w){ return dot(w, vec4(float(b.x == 15. || b.x == 16. || b.x == 41. || b.x == 42.), float(b.y == 15. || b.y == 16. || b.y == 41. || b.y == 42.), float(b.z == 15. || b.z == 16. || b.z == 41. || b.z == 42.), float(b.w == 15. || b.w == 16. || b.w == 41. || b.w == 42.))); }
void main(){ ivec4 i = ivec4(b) * 3; vec4 r0 = uB[i.x] * w.x + uB[i.y] * w.y + uB[i.z] * w.z + uB[i.w] * w.w, r1 = uB[i.x + 1] * w.x + uB[i.y + 1] * w.y + uB[i.z + 1] * w.z + uB[i.w + 1] * w.w, r2 = uB[i.x + 2] * w.x + uB[i.y + 2] * w.y + uB[i.z + 2] * w.z + uB[i.w + 2] * w.w;
  vec3 m = a / 16384.; vM = m; if (uPart < 2) { float c = cloth(m); m += n.xyz * smoothstep(-.002, .012, c) * (uCut.x < 0. ? .012 * smoothstep(.98, .8, m.y) + .002 : .0025); } if (uPart == 2 && uGlove > 0. && down(m) > .5 && isArm(m)) m += n.xyz * .005;
  // on snow the shoe grows into a boot's shell
  vF = onFoot(b, w); if (uBoot > 0. && uPart == 2) m += n.xyz * (uWear == 1 ? .021 : .006) * smoothstep(.25, .9, vF);
  vec4 p = vec4(m, 1.); vP = vec3(dot(r0, p), dot(r1, p), dot(r2, p)); vN = vec3(dot(r0.xyz, n.xyz), dot(r1.xyz, n.xyz), dot(r2.xyz, n.xyz)); vT = vec3(dot(r0.xyz, t.xyz), dot(r1.xyz, t.xyz), dot(r2.xyz, t.xyz)); vQ = vec4(q, k.x, t.w); vK = floor(k.y * 255. / 16. + .5); gl_Position = uVP * vec4(vP, 1.); }`;
  // uPart: 0 head, 1 body, 2 winter clothes, 3 what is worn on top. uC0 the suit, uC1 its arms, uC2 the thin lines, uC4 helmet or hat, uC5 trousers, gloves and boots
  const PAINT = `uniform sampler2D uSkin, uBump; uniform vec3 uC0, uC1, uC2, uC4, uC5, uEye; uniform int uWear; uniform float uWet; ` + CLOTH + `in vec3 vP, vN, vT, vM; in vec4 vQ; in float vF; flat in float vK; out vec4 o;
float ln(float d, float w, float e){ return 1. - smoothstep(w - e, w + e, abs(d)); }
float bell(float x, float w){ x /= w; return exp(-x * x); }
float fish(vec2 p){ return min(length(p * vec2(.62, 1.)) - .3, max(abs(p.y) - (-p.x - .3) * .8, abs(p.x + .58) - .17)); }
vec3 bumped(vec3 N, float h){ vec3 a = dFdx(vP), b = dFdy(vP), r = cross(b, N), s = cross(N, a); float d = dot(a, r); return normalize(abs(d) * N - sign(d) * (dFdx(h) * r + dFdy(h) * s)); }
void main(){
  vec3 N = normalize(vN), V = normalize(uEye - vP), a = vM, c; float e = max(fwidth(a.x), fwidth(a.y)) * .8 + 1e-4, X = abs(a.x), Y = a.y, Z = a.z, open = vQ.z, soft = .35, spec = .1, gloss = 30., rim = .05; bool arm = isArm(a); float u = down(a), h = 0.;
  if (uBoot > 0. && uPart == 1 && Y < .15) discard;      // the foot is in its boot
  if (uPart < 3) {
    vec3 T = normalize(vT - N * dot(vT, N)), m = texture(uBump, vQ.xy).xyz * 2. - 1.; m.xy *= uPart == 2 ? 1.5 * (1. - .8 * uBoot * smoothstep(.45, .6, vF)) : 1.; vec3 S = cross(N, T) * vQ.w;
    if (uPart < 2) {
      float in_ = cloth(a), cover = smoothstep(-e, e, in_); vec3 skin = pow(texture(uSkin, vQ.xy).rgb, vec3(2.2)); bool hair = uPart == 0 && dot(skin, vec3(.33)) < .12 && (Y > 1.69 || Z < .03); m.xy *= mix(1., .35, cover); N = normalize(T * m.x + S * -m.y + N * m.z);
      if (hair) { skin *= mix(1., .55, uWet); spec = .3; gloss = 26.; } else { skin *= mix(vec3(1.), vec3(.86, .8, .78), uWet * .6); spec = .16; gloss = 34.; soft = .5; }
      c = skin;
      if (cover > 0.) {
        vec3 s = uC0; float r = 0.;
        if (uCut.x < 0.) { s = mix(uC1, uC0, smoothstep(-e, e, Y - .84 + .5 * (X - .1) + .02 * sin(Z * 30.))); s = mix(s, uC2, ln(Y - .84 + .5 * (X - .1) + .02 * sin(Z * 30.) + .012, .004, e)); s = mix(s, uC2, ln(Y - .965, .003, e)); h = .0016 * vn(vec2(X * 60. + Z * 50., Y * 16.)) ; }
        else {
          // sleeves cut like a real suit's: a seam from the neck to under the arm, and the colour down to below the elbow
          float seam = X - .062 - (1.5 - Y) * .66, sleeve = arm ? 1. : smoothstep(-e, e, seam) * step(1.27, Y), end = u - .36 - .25 * (Z + .02); s = mix(s, uC1, sleeve * (arm ? smoothstep(e, -e, end) : 1.)); if (!arm) s = mix(s, uC2, ln(seam, .0022, e) * step(1.29, Y)); else s = mix(s, uC2, ln(end, .0025, e));
          if (Z > 0. && !arm) { vec2 q = (vec2(a.x, Y) - vec2(.078, 1.37)) / .06; s = mix(s, uC2, smoothstep(.06, -.06, fish(vec2(-q.x, q.y)))); float knee = length((vec2(X, Y) - vec2(.11, .49)) * vec2(1.5, .8)) - .07; r = smoothstep(e, -e, knee); s = mix(s, s * 1.5 + .006, r); h += r * .0006 * sin((Y + .3 * X) * 420.); }
          if (Z < -.02 && !arm) { vec2 q = (vec2(a.x, Y) - vec2(0., 1.4)) / .085; s = mix(s, uC2, smoothstep(.06, -.06, fish(q))); }
          s *= 1. - .5 * ln(X - .12 - .012 * sin(Y * 8.), .0016, e) * step(Y, .8) * step(Z, .0) - .35 * ln(Y - .93 - .1 * Z, .0018, e) * (arm ? 0. : 1.);
          // the rubber gathers where the body bends
          float on = smoothstep(.17, .23, X) * step(.86, Y), at = mix(bell(Y - .5, .075) * smoothstep(.04, .0, Z) + .8 * bell(Y - .875, .06) + .75 * bell(Y - 1.09, .08) + .8 * bell(Y - .15, .05) + .5 * bell(Y - 1.33, .06) * smoothstep(.1, .16, X), bell(u - .29, .06) + .7 * bell(u - .04, .06) + .5 * bell(u - .5, .04), on);
          vec2 q = vec2((X + Z) * 15., Y * 66. + X * 12.), q2 = vec2(Z * 26. + Y * 9., u * 74.); h += (.0011 * at + .0001) * 2.4 * mix(vn(q) + .5 * vn(q * 2.1 + 3.), vn(q2) + .5 * vn(q2 * 2.1 + 3.), on);
        }
        if (arm && uGlove > 0.) { float g = smoothstep(-e, e, u - .5); s = mix(s, uC5, g); s *= 1. - .4 * ln(u - .5, .002, e); }
        s *= 1. - .55 * ln(in_ - .004, .003, e); c = mix(c, s, cover); spec = mix(spec, uCut.x < 0. ? .05 : .07 + .05 * uWet + .1 * uWet * smoothstep(.5, .8, vn(vec2(X * 30. + Z * 22., Y * 24.))), cover); gloss = mix(gloss, 13., cover); rim = mix(rim, .13, cover); soft = mix(soft, .3, cover);
      }
      if (cover < 1.) c *= 1. - .45 * smoothstep(-.014, -.001, in_) * (uCut.x < 0. && Y < .9 ? 1. : .5);
    } else {
      N = normalize(T * m.x + S * -m.y + N * m.z); vec3 t = texture(uSkin, vQ.xy).rgb; float hand = arm ? smoothstep(-e, e, u - (uGlove > 0. ? .5 : .545)) : 0., jacket = arm ? 1. : smoothstep(-e, e, Y - .84); c = mix(uC5, uC0, jacket);
      if (uWear == 1) { float yoke = Y - 1.36 - .2 * X; if (!arm) { c = mix(c, uC1, smoothstep(-e, e, yoke)); c = mix(c, uC2, ln(yoke, .004, e)); } else { c = mix(c, uC1, smoothstep(e, -e, u - .1)); c = mix(c, uC2, ln(u - .1, .004, e)); } }
      float blue = smoothstep(.12, .3, t.b - t.r); c *= mix(1., clamp(t.b * 1.45, .45, 1.25), blue); c = mix(c, uGlove > 0. ? uC5 * .8 : pow(t, vec3(2.2)), hand); spec = .06; gloss = 18.; soft = .4; rim = .1; h = .0012 * vn(vec2((X + Z) * 24., Y * 30.));
      if (uBoot > 0. && vF > .01) { float on = smoothstep(.45, .6, vF), sole = smoothstep(.03 + e, .03 - e, Y); vec3 s = uWear == 1 ? uC5 * .5 + .004 : uC5 * .62; s = mix(s, vec3(.012), sole);
        if (uWear == 1) { float top = step(.045, Y) * step(0., Z); vec2 q = vec2(X - .117, Z + .0145); float U = q.x * .969 - q.y * .2465, W = q.x * .2465 + q.y * .969, on2 = (ln(W - .055, .0065, e) + ln(W - .115, .0065, e)) * top; s = mix(s, uC2 * .3 + uC5 * .3, on2); s = mix(s, uC2 * .85, on2 * smoothstep(.022 - e, .022 + e, U) * smoothstep(.042 + e, .042 - e, U)); }
        c = mix(c, s, on); spec = mix(spec, uWear == 1 ? .28 : .14, on); gloss = mix(gloss, uWear == 1 ? 50. : 20., on); h *= 1. - on; }
    }
  } else {
    if (vK < 4.5) {      // the boot: a sole that comes up round the toes, a strap over the instep, a hem
      vec2 q = vec2(X - .117, Z + .0145); float U = q.x * .969 - q.y * .2465, W = q.x * .2465 + q.y * .969, sole = Y - .012 - .012 * smoothstep(.12, .2, W) - .006 * smoothstep(-.03, -.07, W), strap = .28 * (W - .04) + .96 * (Y - .103);
      c = uC5 * (1. + .5 * smoothstep(.1, .0, Y)); c = mix(c, uC1 * .8, smoothstep(.0095 + e, .0095 - e, abs(strap))); c *= 1. - .5 * ln(abs(strap) - .0095, .0014, e); c *= 1. - .4 * ln(U - .004, .0013, e) * step(.0095, strap) * step(W, 0.); c *= 1. - .4 * ln(W - .1 + 6. * U * U, .0013, e);
      c = mix(c, uC5 * .45, smoothstep(e, -e, sole)); c = mix(c, uC5 * 3. + .02, .7 * ln(sole, .0016, e)); c = mix(c, uC2 * .8, ln(Y - .167, .0016, e)); spec = .1 + .05 * uWet; gloss = 16.; rim = .13; soft = .3;
      h = .0004 * vn(vec2((X + Z) * 160., Y * 160.)) + .0011 * bell(Y - .115, .035) * smoothstep(.01, .016, abs(strap)) * vn(vec2((X + Z) * 24., Y * 95.)) + .0009 * smoothstep(.0115, .0085, abs(strap)); }
    Y -= 1.687; Z -= .0207;
    if (vK < 4.5) ;
    else if (vK < 5.5) { c = uC4; spec = uWear == 1 ? .3 : .03; gloss = 70.; if (uWear != 1) h = .003 * vn(vec2(atan(a.x, Z + .02) * 11., Y * 90.)); }
    else if (vK < 6.5) { c = mix(vec3(.9, .28, .05), vec3(.35, .06, .3), smoothstep(-.02, .045, Y)) * .6; spec = 1.6; gloss = 90.; rim = .9; if (abs(Y - .012 + .12 * X * X) > .0275 || Z < .052) { c = vec3(.02); spec = .1; rim = .05; } }
    else { c = vec3(.03); c = mix(c, uC2, ln(Y - .02, .003, e)); }
  }
  if (h != 0.) N = bumped(N, h);
  // the light of the scene: the sky all round as far as a place lies open to it, the sun, and what a wet skin throws back
  float d = dot(N, uSun), up = N.y * .5 + .5, ao = mix(.3, 1., smoothstep(0., .9, open)), sun = sunny(vP, normalize(vN)); vec3 amb = mix(uMidL, mix(uLow, vec3(1.), .4), up) * .78 * ao, lit = uSunC * max(0., (d + soft) / (1. + soft)) * (.8 - .52 * uGrey) * mix(.55, 1., ao) * mix(.55, 1., sun); if (soft > .45) lit *= mix(vec3(1.12, .86, .74), vec3(1.), smoothstep(-.1, .55, d));
  vec3 H = normalize(V + uSun), R = reflect(-V, N); float f = pow(1. - max(dot(N, V), 0.), 4.); c = c * (amb + lit + .08 * max(0., dot(N, V)) + mix(uSunC, vec3(1.), .5) * (.26 - .1 * uGrey) * max(0., dot(N, vec3(-.52, .5, .69))) * ao);
  c += uSunC * (pow(max(dot(N, H), 0.), gloss) * spec * max(0., d + .15) + pow(max(dot(N, H), 0.), gloss * 7.) * spec * uWet * 1.4 * max(0., d)) * (1. - .7 * uGrey) * ao * sun; c += sky(vec3(R.x, abs(R.y), R.z)) * (f * (rim + spec * .8) + spec * .05) * ao;
  o = vec4(tone(c), 1.); }`;
  return {load, maps, here, grow, boot, bones, frames, BONES, BODY, STEP, VS, PAINT};
})();
