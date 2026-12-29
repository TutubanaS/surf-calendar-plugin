/* The person on the stage (ride.js): a real body with a skeleton in it.

   Body, head and the coat of the beach come from Microsoft's Rocketbox avatars (MIT licence: rider/LICENSE.txt), packed small by
   tools/rider.mjs; the wetsuit is painted onto the bare body here, by how cold the day feels. What is worn on the snow is made and
   packed by tools/wear.mjs (rider/snow.bin.gz) and painted here (`worn`). The surfer's boots and the hat of the beach are
   soft shapes (`beanie`, `boot`: each says how far a point is from its skin) that are turned into a surface when they are first needed.
   Everything stands in one rest: arms half out, looking along z, its left side at +x. Every point hangs on up to four of the BONES,
   and `bones(j)` says from the joints of a moment where each bone is. In the joints' names F is the front side of somebody standing
   across a board (the left), B the back one.

     FIGURE.load(what)      a promise of {v, i}: the points (28 bytes each, see tools/rider.mjs) and triangles of 'head', 'suit', 'coat' or 'snow' (that one with its parts)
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
  const beanie = (x, y, z) => { const r = .0022 * sin(Math.atan2(x, z + .02) * 34); let d = ell(x, y, z, 0, .06, -.02, .092, .108, .11) + r; d = smax(d, -(.72 * y - .69 * z) - .006, .016); return smin(d, smax(abs(ell(x, y, z, 0, .045, -.014, .091, .11, .109)) - .008 + r, abs(.72 * y - .69 * z - .022) - .017, .008), .01); };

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
  const turnY = (f, a) => { const c = cos(a), s = sin(a); return {x: add(mul(f.x, c), f.z, -s), z: add(mul(f.z, c), f.x, s)}; };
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
      put(L ? frame(sh, u, outOf(top, carry(L.u, into(top, u), L.uz))) : full); put(full); const elbow = frame(el, f, sub(mul(z, max(c, -.98)), mul(u, n))); let hand = frame(ha, j['hd' + s] || f, j['pm' + s] || add(mul(z, -.2), mul(top.y, -1))); put(elbow);
      // a forearm turns only so far: past that the skin between elbow and wrist would be wrung like a cloth
      if (L) { const z1 = carry(hand.y, f, hand.z), a = Math.atan2(dot(cross(elbow.z, z1), f), dot(elbow.z, z1)) - L.twist, w = Math.atan2(sin(a), cos(a)), most = 1.25, far = abs(w), keep = far < .7 ? far : .7 + (most - .7) * (1 - Math.exp(-(far - .7) / (most - .7))), back = keep * (far > 2.5 ? (PI - far) / (PI - 2.5) : 1) * Math.sign(w) - w; if (far > .7) hand = {...hand, ...turnY(hand, back)}; } put(frame(el, f, carry(hand.y, f, hand.z))); put(hand);
      const t = norm(sub(kn, hi)), h = norm(sub(an, kn)), toe = sub(j['to' + s], an), k = dot(t, h), q = norm(add(sub(mul(t, k), h), sub(toe, mul(t, dot(toe, t))), .6)), whole = frame(hi, t, q);
      put(L ? frame(hi, t, outOf(low, carry(L.t, into(low, t), L.tz))) : whole); put(whole); put(frame(kn, h, add(mul(q, max(k, 0)), t, len(sub(mul(t, k), h)))));
      const y = norm(j['so' + s] || j.sole || add(mul(h, -1), toe, .4)), foot = frame(an, y, toe), bend = j['bend' + s] || 0; put(foot); const ball = add(add(an, foot.z, .138), foot.y, -.0992); put(bend ? turnX(foot, ball, bend) : {...foot, o: ball});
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
    REST = frames(j); LOCAL = {}; const top = REST[ID.spine2], low = REST[ID.pelvis]; for (const [s, g] of [['F', p => p], ['B', flip]]) { const U = REST[ID['upB' + s]], T = REST[ID['thB' + s]], H = REST[ID['hand' + s]]; const E = REST[ID['foA' + s]], Z = REST[ID['foB' + s]].z; LOCAL[s] = {twist: Math.atan2(dot(cross(E.z, Z), E.y), dot(E.z, Z)), u: into(top, U.y), uz: into(top, U.z), t: into(low, T.y), tz: into(low, T.z), fingers: FINGERS.map((l, i) => l.map((p, k) => k ? into(H, g(p)) : into(H, sub(g(p), H.o))))}; for (const l of LOCAL[s].fingers) { const o = into(H, H.o); for (let k = 1; k < 3; k++) l[k] = sub(l[k], o); } }
  }
  const rows = new Float32Array(BONES.length * 12);
  function bones(j) {
    frames(j).forEach((p, i) => { const r = REST[i]; for (let a = 0; a < 3; a++) { let t = p.o[a]; for (let b = 0; b < 3; b++) { const m = p.x[a] * r.x[b] + p.y[a] * r.y[b] + p.z[a] * r.z[b]; rows[i * 12 + a * 4 + b] = m; t -= m * r.o[b]; } rows[i * 12 + a * 4 + 3] = t; } });
    return rows;
  }

  /* ---- what comes over the net ---- */
  const got = {}, here = {}, once = (k, f) => got[k] = got[k] || f().then(v => here[k] = v, e => { delete got[k]; throw e; }), STEP = 28;
  // what is worn on the snow comes from tools/wear.mjs: only its left half, and which of its triangles belong to which thing
  const WORN = ['clothes', 'gloves', 'skiboots', 'softboots', 'pack', 'tube', 'helmet', 'hat', 'goggles', 'bindings'], other = b => b < 6 ? b : b < 32 ? b + 26 : b - 26;
  function whole({v, i}, count) {
    const n = v.length / STEP, w = new Uint8Array(v.length * 2), d = new DataView(w.buffer), j = new Uint16Array(i.length * 2), parts = {}; w.set(v); w.set(v, v.length); for (let p = n; p < 2 * n; p++) { const o = p * STEP; d.setInt16(o, -d.getInt16(o, true), true); d.setInt8(o + 8, -d.getInt8(o + 8)); for (let q = 20; q < 24; q++) w[o + q] = other(w[o + q]); }
    let from = 0, at = 0; WORN.forEach((name, k) => { parts[name] = [at, count[k] * 2]; for (let q = 0; q < count[k]; q++) j[at + q] = i[from + q]; at += count[k]; for (let q = 0; q < count[k]; q += 3) { j[at + q] = i[from + q] + n; j[at + q + 1] = i[from + q + 2] + n; j[at + q + 2] = i[from + q + 1] + n; } at += count[k]; from += count[k]; }); return {v: w, i: j, parts};
  }
  const load = what => once(what, async () => {
    const more = what === 'snow' ? WORN.length : 0, r = await fetch(new URL(what + '.bin.gz', HERE)); if (!r.ok) throw Error('rider ' + r.status); const all = await new Response(r.body.pipeThrough(new DecompressionStream('gzip'))).arrayBuffer(), d = new DataView(all), n = d.getUint32(0, true), m = d.getUint32(4, true), c = new Uint8Array(all, 8 + more * 4), v = new Uint8Array(n * STEP), i = new Uint16Array(m);
    for (let k = 0, o = 0; k < STEP; k++) for (let p = 0, x = 0; p < n; p++) { x = x + c[o++] & 255; v[p * STEP + k] = x; } for (let k = 0, x = 0, o = n * STEP; k < m; k++) { x = x + c[o + k] + (c[o + m + k] << 8) & 65535; i[k] = x; }
    return more ? whole({v, i}, WORN.map((_, k) => d.getUint32(8 + k * 4, true))) : {v, i};
  });
  const maps = what => once('maps ' + what, () => Promise.all([what, what + '-n'].map(async n => { const r = await fetch(new URL(n + '.webp', HERE)); if (!r.ok) throw Error('rider ' + r.status); return createImageBitmap(await r.blob(), {premultiplyAlpha: 'none', colorSpaceConversion: 'none'}); })));
  // what lies close on the body bends where the body bends: every point takes its bones from the skin next to it
  function* clothe(v, first, body) {
    const d = new DataView(body.v.buffer, body.v.byteOffset), near = []; for (let o = 0; o < body.v.length; o += STEP) { const y = d.getInt16(o + 2, true) / 16384; if (y < .3) near.push([d.getInt16(o, true) / 16384, y, d.getInt16(o + 4, true) / 16384, o]); }
    for (let k = first; k < v.length / 9; k++) { const x = v[k * 9], y = v[k * 9 + 1], z = v[k * 9 + 2], sum = {}; for (const [a, b, c, o] of near) if (a * x > 0) { const f = (a - x) ** 2 + (b - y) ** 2 + (c - z) ** 2; if (f > .004) continue; const g = 1 / (f + 1.5e-4) ** 3; for (let q = 0; q < 4; q++) { const w = body.v[o + 24 + q]; if (w) sum[body.v[o + 20 + q]] = (sum[body.v[o + 20 + q]] || 0) + w * g; } }
      const l = Object.entries(sum).sort((a, b) => b[1] - a[1]).slice(0, 4), all = l.reduce((a, b) => a + b[1], 0); if (all) v[k * 9 + 6] = l.map(([b, w]) => [+b, w / all]); if (k % 48 === 0) yield; }
  }
  /* Curly hair, on the head's own skin: under it all a dark layer that lies close to the skull, over it locks, each a thin tube wound like a corkscrew that stands up a little and then falls away from the crown over the next ones. On top they are longer, at the sides and the neck short.
     Dark at the root and open to the light further out (`shut`), which is what makes them stand apart. */
  function* locks(out, head) {
    const d = new DataView(head.v.buffer, head.v.byteOffset), RINGS = 17, ROUND = 4, first = out.i.length, HUB = add(AT.head, [0, .03, -.02]), CROWN = add(AT.head, [.012, .13, -.045]); let seed = 7; const dice = () => (seed = seed * 16807 % 2147483647) / 2147483647;
    const line = z => z > .075 ? .072 : z > .03 ? .024 + (z - .03) * 1.07 : z > -.03 ? .024 : max(-.068, .024 + (z + .03) * 2.4);      // how low the hair comes, from the forehead over the ear to the neck
    const n = head.v.length / STEP, P = [], N = [], high = new Float32Array(n), cap = new Int32Array(n).fill(-1); for (let k = 0; k < n; k++) { const o = k * STEP, p = P[k] = [0, 2, 4].map(q => d.getInt16(o + q, true) / 16384), g = N[k] = norm([8, 9, 10].map(q => d.getInt8(o + q) / 127)), y = p[1] - AT.head[1]; high[k] = dot(g, norm(sub(p, HUB))) > .3 && !(abs(p[0]) > .08 && y < .03 && p[2] - AT.head[2] > -.04) ? y - line(p[2] - AT.head[2]) : -1; }
    yield; const faces = []; let area = 0;
    for (let k = 0; k < head.i.length; k += 3) { const f = [head.i[k], head.i[k + 1], head.i[k + 2]]; if (f.some(q => high[q] < -.004)) continue; for (const q of f) { if (cap[q] < 0) { cap[q] = out.n++; out.v.push(...add(P[q], N[q], .009 * clamp(high[q] / .03 + .1)), ...N[q], ID.head, .12, 8); } out.i.push(cap[q]); } area += len(cross(sub(P[f[1]], P[f[0]]), sub(P[f[2]], P[f[0]]))) / 2; faces.push([area, f]); }
    yield; const roots = [], GAP = .0118; for (let k = 0; k < 6000 && roots.length < 420; k++) { const at = dice() * area; let lo = 0, hi = faces.length - 1; while (lo < hi) { const m = lo + hi >> 1; if (faces[m][0] < at) lo = m + 1; else hi = m; } const f = faces[lo][1]; let a = dice(), b = dice(); if (a + b > 1) { a = 1 - a; b = 1 - b; } const on = V => add(add(mul(V[f[0]], 1 - a - b), V[f[1]], a), V[f[2]], b), p = on(P); if (!roots.some(([r]) => (r[0] - p[0]) ** 2 + (r[1] - p[1]) ** 2 + (r[2] - p[2]) ** 2 < GAP * GAP)) roots.push([p, norm(on(N)), max(0, high[f[0]])]); if (k % 400 === 399) yield; }
    let count = 0; for (const [p, n, h] of roots) {
      const top = clamp(h / .06), long = mix(.02, .05, top) * (.75 + .5 * dice()), wide = mix(.004, .0068, top) * (.8 + .45 * dice()), turns = long / .021 * (.85 + .3 * dice()), hand = dice() < .5 ? 1 : -1, from = dice() * 2 * PI, thick = mix(.0026, .0034, top) * (.85 + .35 * dice());
      const away = sub(p, CROWN), fall = add(add(away, n, -dot(away, n)), [dice() - .5, dice() - .5, dice() - .5], .07), g = norm(add(fall, n, -dot(fall, n))), rise = .45 + .3 * dice(), C = [], base = out.n, w = cross(n, g);
      for (let i = 0; i < RINGS; i++) { const t = i / (RINGS - 1), a = from + hand * turns * 2 * PI * t, r = wide * min(1, .3 + t * 3), b = 1.5 * t, way = norm(add(mul(n, cos(b)), g, sin(b))), u = norm(cross(w, way)), mid = add(add(p, n, .002 + long * rise * sin(b) / 1.5), g, long * .85 * (1 - cos(b)) / 1.5 + long * .25 * t); C.push(add(add(mid, u, r * cos(a)), w, r * sin(a))); }
      for (let i = 0; i < RINGS; i++) { const t = i / (RINGS - 1), T = norm(sub(C[min(RINGS - 1, i + 1)], C[max(0, i - 1)])), x = norm(cross(T, add(n, w, .3))), y = cross(x, T), r = thick * (t < .75 ? 1 : sqrt(max(.03, 1 - ((t - .75) / .25) ** 2)));
        for (let q = 0; q < ROUND; q++) { const a = q / ROUND * 2 * PI, s = add(mul(x, cos(a)), y, sin(a)); out.v.push(...add(C[i], s, r), ...s, ID.head, clamp(.2 + 60 * (dot(sub(C[i], p), n) - .004) + .22 * dot(s, n)), 8); out.n++; if (i) { const A = base + (i - 1) * ROUND + q, B = base + (i - 1) * ROUND + (q + 1) % ROUND; out.i.push(A, B, B + ROUND, A, B + ROUND, A + ROUND); } } }
      if (++count % 12 === 0) yield; }
    return [first, out.i.length - first];
  }
  // the things of soft shapes, in the same 28 bytes a point
  function* grow(what) {
    const out = {v: [], i: [], n: 0}, parts = {}, wide = what === 'coat', swap = f => (x, y, z) => f(-x, y, z), put = function* (name, ...l) { const at = out.i.length; for (const a of l) yield* net(a[0], a[1], a[2], a[3], out, a[4], a[5]); parts[name] = [at, out.i.length - at]; };
    if (wide) { yield* put('beanie', [beanie, [-.12, -.08, -.15], [.12, .19, .13], .009, ['head', AT.head], 5]); }
    else { yield* put('boots', ...[1, -1].map(s => [boot(s), s > 0 ? [.03, -.025, -.13] : [-.25, -.025, -.13], s > 0 ? [.25, .2, .23] : [-.03, .2, .23], .0088, [s > 0 ? 'footF' : 'footB', [0, 0, 0]], 4])); yield* clothe(out.v, 0, here.suit); parts.curls = yield* locks(out, here.head); }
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
  const PAINT = `uniform sampler2D uSkin, uBump; uniform vec3 uC0, uC1, uC2, uC3, uC4, uC5, uC6, uEye; uniform int uWear; uniform float uWet, uDust; ` + CLOTH + `in vec3 vP, vN, vT, vM; in vec4 vQ; in float vF; flat in float vK; out vec4 o;
float ln(float d, float w, float e){ return 1. - smoothstep(w - e, w + e, abs(d)); }
float bell(float x, float w){ x /= w; return exp(-x * x); }
float fish(vec2 p){ return min(length(p * vec2(.62, 1.)) - .3, max(abs(p.y) - (-p.x - .3) * .8, abs(p.x + .58) - .17)); }
vec3 bumped(vec3 N, float h){ vec3 a = dFdx(vP), b = dFdy(vP), r = cross(b, N), s = cross(N, a); float d = dot(a, r); return normalize(abs(d) * N - sign(d) * (dFdx(h) * r + dFdy(h) * s)); }
/* The clothes for the snow, by where a place lies on the body at rest: seams, zips and panels are lines drawn there. uC0 the jacket, uC1 its yoke and hood, uC2 zips and marks, uC3 the pack, uC4 helmet or hat, uC5 trousers and gloves, uC6 boots */
float cloth_(vec2 p){ float x = 1. - abs(2. * vn(p) - 1.), y = 1. - abs(2. * vn(p * 2.3 + 7.) - 1.); return x * x * .65 + y * y * .35; }
void worn(vec3 a, float u, bool arm, float e, inout vec3 c, inout float spec, inout float gloss, inout float rim, inout float soft, inout float h){
  float X = abs(a.x), Y = a.y, Z = a.z, hem = .818 - .026 * smoothstep(.06, -.10, Z); spec = .05; gloss = 16.; soft = .42; rim = .10; float ang = atan(a.x, Z);
  if (vK < 9.5) {
    float top = arm ? 1. : smoothstep(hem - .006 - e, hem - .006 + e, Y); vec3 s = uC0, t = uC5; float seam = 0., zip = 0.;
    float yoke = Y - 1.325 - .22 * X * (Z > 0. ? 1. : .55); if (!arm) { s = mix(s, uC1, smoothstep(-e, e, yoke)); seam += ln(yoke, .0018, e); seam += .7 * ln(X - .150 + .06 * (Y - 1.1), .0012, e) * step(Y, 1.3); }
    else { float low = u - .33 - .16 * (Z + .02); s = mix(s, uC1, smoothstep(-e, e, low)); seam += ln(low, .0018, e) + ln(u - .505, .0016, e); s = mix(s, uC5 * .8, smoothstep(-e, e, u - .515)); s = mix(s, uC1, smoothstep(.012 + e, .012 - e, abs(Z + .02 - .25 * (u - .1))) * step(a.y, 1.5) * 0.); }
    if (!arm && Z > 0.) { zip = ln(X - .0225, .0014, e) * step(X, .03) * .5; seam += zip; float q = X - .075 - .30 * (Y - 1.24); zip = ln(q, .0032, e) * step(1.17, Y) * step(Y, 1.30); s = mix(s, uC2, zip); zip = ln(X - .152 + .16 * (Y - .99), .003, e) * step(.90, Y) * step(Y, 1.03); s = mix(s, uC2, zip); vec2 m = (vec2(-a.x, Y) - vec2(.088, 1.268)) / .046; s = mix(s, uC2, smoothstep(.07, -.07, fish(vec2(-m.x, m.y)))); }
    if (!arm) { seam += .8 * ln(Y - hem - .036, .0016, e); seam += .5 * ln(Y - 1.0, .0014, e); s = mix(s, uC1 * .8, smoothstep(e, -e, Y - hem - .012)); }
    // the trousers: a panel over the knee, a zip down the side, a pocket, and what keeps the edges off the ankles
    float side = abs(ang) - 1.45, knee = max(abs(Y - .47 - .05 * (X - .11)) - .105, .0 - Z); t = mix(t, t * 1.45 + .006, smoothstep(e, -e, knee)); seam += (1. - top) * (ln(abs(Y - .47 - .05 * (X - .11)) - .105, .0016, e) * step(0., Z) + .7 * ln(X - .195 + .02 * sin(Y * 9.), .0016, e)); float gaiter = Y - .262 + .10 * (X - .11); t = mix(t, uC2 * .9, smoothstep(e, -e, gaiter)); seam += (1. - top) * ln(gaiter, .002, e);
    zip = (1. - top) * ln(Z + .012 - .05 * (Y - .7), .0034, e) * step(.13, X) * step(.42, Y) * step(Y, .80); t = mix(t, uC2, zip);
    c = mix(t, s, top); c *= 1. - .42 * clamp(seam, 0., 1.); h = .0006 * clamp(-seam, -1., 0.) + .0022 * cloth_(arm ? vec2(u * 24., (Z + .5 * X) * 9.) : vec2(ang * 3. + Y * 2., Y * 15.)) + .0007 * vn(vec2((X + Z) * 90., Y * 90.));
    // snow that has stuck to them
    float dust = uDust * smoothstep(.60, .14, Y) * (arm ? 0. : 1.); c = mix(c, vec3(.80, .84, .91), dust * (.35 * dust + .65 * smoothstep(.35, .8, vn(vec2(ang * 14., Y * 52.)) * .4 + vn(vec2(ang * 60., Y * 210.)) * .35 + vn(vec2(ang * 130., Y * 400.)) * .25 + .25 * dust - .08)));
  } else if (vK < 10.5) { c = uC5 * .85; float cuff = u - .515; c = mix(c, uC1, smoothstep(e, -e, cuff)); c = mix(c, uC2, ln(u - .553, .005, e)); h = .0008 * vn(a.xy * 120.) + .0008 * vn(vec2(a.z * 70., u * 90.)); spec = .10; gloss = 22.; }
  else if (vK < 11.5) { vec2 q = vec2(X - .117, Z + .0145); float U = q.x * .969 - q.y * .2465, W = q.x * .2465 + q.y * .969, sole = smoothstep(e, -e, Y - .026), strap = (smoothstep(.0095 + e, .0095 - e, abs(W - .052)) + smoothstep(.0095 + e, .0095 - e, abs(W - .108))) * step(.058, Y); c = uC6; c = mix(c, uC6 * .25 + .01, strap); c = mix(c, vec3(.55, .57, .60), strap * smoothstep(.034 - e, .034 + e, U)); c = mix(c, vec3(.02), sole); c = mix(c, uC2, ln(Y - .031, .0022, e)); spec = .34; gloss = 60.; rim = .3; soft = .2; c = mix(c, vec3(.88, .91, .96), uDust * smoothstep(.45, .7, vn(vec2(U * 90., W * 90. + Y * 60.)) + .2 * uDust)); }
  else if (vK < 12.5) { bool strap = Z > -.150; c = uC3; float lid = Y - 1.336; c = mix(c, uC3 * .62, smoothstep(-e, e, lid)); c = mix(c, vec3(.035, .04, .05), smoothstep(.0105 + e, .0105 - e, abs(X - .052)) * step(Z, -.2)); float front = max(abs(X) - .082, abs(Y - 1.145) - .088); c *= 1. - .4 * ln(front, .0016, e) * step(Z, -.27); vec2 m = (vec2(a.x, Y) - vec2(0., 1.18)) / .05; c = mix(c, vec3(.85, .84, .80), smoothstep(.07, -.07, fish(m)) * step(Z, -.27) * .9);
    if (strap) { c = vec3(.045, .05, .062); c = mix(c, uC3 * .8, ln(Y - 1.27, .0035, e) * step(X, .11) * step(0., Z)); } h = .0014 * cloth_(vec2(ang * 3. + X * 6., Y * 13.)) + .0005 * vn(vec2(X * 160., Y * 160.)); spec = .06; }
  else if (vK < 13.5) { c = mix(uC1 * .8, uC2, .85 * ln(fract(Y * 26. + .04 * sin(ang * 20.)) - .5, .16, .05) * step(1.585, Y) * step(Y, 1.625)); h = .0014 * sin(ang * 46.) * smoothstep(1.54, 1.6, Y) + .001 * cloth_(vec2(ang * 2., Y * 40.)); soft = .5; spec = .02; }
  else if (vK < 14.5) { vec2 q = vec2(X - .117, Z + .0145); float U = q.x * .969 - q.y * .2465, W = q.x * .2465 + q.y * .969; c = uC6; float lace = smoothstep(.024 + e, .024 - e, abs(U)) * step(-.0, W) * step(.06, Y); c = mix(c, uC6 * .45, lace); c = mix(c, uC2, lace * ln(fract((W - Y) * 34.) - .5, .10, .05)); c = mix(c, mix(vec3(.62, .58, .50), uC6, .15), smoothstep(e, -e, Y - .034)); c *= 1. - .5 * ln(Y - .035, .0016, e); h = .001 * vn(vec2((U + W) * 60., Y * 70.)); spec = .07; c = mix(c, vec3(.88, .91, .96), uDust * smoothstep(.45, .7, vn(vec2(U * 90., W * 90. + Y * 60.)) + .2 * uDust)); }
  else { float y = Y - 1.687, z = Z - .0207, up_ = .72 * y - .69 * z, an = atan(a.x, z + .02); c = up_ < .048 ? uC4 : mix(uC4, uC1, .75); float zig = up_ - .072 - .007 * abs(fract(an * 3.2) * 2. - 1.); c = mix(c, uC2, ln(zig, .0035, e)); c = mix(c, uC4 * 1.1, ln(up_ - .092, .0025, e)); if (y > .158) c = mix(uC4, uC2, .5); h = .0016 * abs(sin(an * 42.)) + .0006 * sin(y * 900.); soft = .55; spec = .02; }
}
void main(){
  vec3 N = normalize(vN), V = normalize(uEye - vP), a = vM, c; float e = max(fwidth(a.x), fwidth(a.y)) * .8 + 1e-4, X = abs(a.x), Y = a.y, Z = a.z, open = vQ.z, soft = .35, spec = .1, gloss = 30., rim = .05; bool arm = isArm(a); float u = down(a), h = 0.;
  if (uBoot > 0. && uPart == 1 && Y < .15) discard;      // the foot is in its boot
  if (uPart < 3) {
    vec3 T = normalize(vT - N * dot(vT, N)), m = texture(uBump, vQ.xy).xyz * 2. - 1.; m.xy *= uPart == 2 ? 1.5 * (1. - .8 * uBoot * smoothstep(.45, .6, vF)) : 1.; vec3 S = cross(N, T) * vQ.w;
    if (uPart < 2) {
      float in_ = cloth(a), cover = smoothstep(-e, e, in_); vec3 skin = pow(texture(uSkin, vQ.xy).rgb, vec3(2.2)); bool hair = uPart == 0 && dot(skin, vec3(.33)) < .12 && (Y > 1.69 || Z < .03); m.xy *= mix(1., .35, cover); N = normalize(T * m.x + S * -m.y + N * m.z);
      if (hair) { skin *= mix(1., .55, uWet); spec = .08; gloss = 16.; } else { skin *= mix(vec3(1.), vec3(.86, .8, .78), uWet * .6); spec = .16; gloss = 34.; soft = .5; }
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
    else if (vK > 8.5) worn(a, u, arm, e, c, spec, gloss, rim, soft, h);
    else if (vK > 7.5 && uWear == 1) { c = vec3(.035, .04, .05); c = mix(c, uC2 * .8, smoothstep(.205 - e, .205 + e, vM.y)); spec = .2; gloss = 36.; rim = .15; }      // the bindings of a snowboard
    else if (vK > 7.5) { float in2 = smoothstep(.1, .8, open); c = uC4 * mix(.28, 1.2, in2) * mix(1., .78, uWet); spec = .04 + .14 * in2; gloss = 14.; rim = .05; soft = .55; }      // curls
    else if (vK < 5.5) { c = uC4; if (uWear == 1) { c *= mix(1., .16, smoothstep(.55, .25, open)); c = mix(c, uC1 * .6, smoothstep(-e, e, -Y - .012) * smoothstep(.02, .0, Z)); c = mix(c, uC2, ln(X - .083 + .35 * (Z + .02) * (Z + .02) * 8., .0035, e) * step(.03, Y)); } spec = uWear == 1 ? .22 : .03; gloss = 70.; if (uWear != 1) h = .003 * vn(vec2(atan(a.x, Z + .02) * 11., Y * 90.)); }
    else if (vK < 6.5) { float wide = uWear == 1 ? .0345 : .0275; c = mix(vec3(.95, .34, .05), vec3(.10, .16, .45), smoothstep(-.03, .035, Y + .15 * N.x)) * .55; spec = 1.6; gloss = 90.; rim = .9; if (abs(Y - .011 + .11 * X * X) > wide || Z < .056) { c = vec3(.022); spec = .1; rim = .05; } }
    else { c = uWear == 1 ? vec3(.03, .034, .042) : vec3(.03); c = mix(c, uC2, ln(Y - .02 - .12 * max(0., -Z), .003, e)); }
  }
  if (h != 0.) N = bumped(N, h);
  // the light of the scene: the sky all round as far as a place lies open to it, the sun, and what a wet skin throws back
  float d = dot(N, uSun), up = N.y * .5 + .5, ao = mix(.3, 1., smoothstep(0., .9, open)), sun = sunny(vP, normalize(vN)); vec3 amb = mix(uMidL, mix(uLow, vec3(1.), .4), up) * .78 * ao, lit = uSunC * max(0., (d + soft) / (1. + soft)) * (.8 - .52 * uGrey) * mix(.55, 1., ao) * mix(.55, 1., sun); if (soft > .45) lit *= mix(vec3(1.12, .86, .74), vec3(1.), smoothstep(-.1, .55, d));
  vec3 H = normalize(V + uSun), R = reflect(-V, N); float f = pow(1. - max(dot(N, V), 0.), 4.); c = c * (amb + lit + .08 * max(0., dot(N, V)) + mix(uSunC, vec3(1.), .5) * (.26 - .1 * uGrey) * max(0., dot(N, vec3(-.52, .5, .69))) * ao);
  c += uSunC * (pow(max(dot(N, H), 0.), gloss) * spec * max(0., d + .15) + pow(max(dot(N, H), 0.), gloss * 7.) * spec * uWet * 1.4 * max(0., d)) * (1. - .7 * uGrey) * ao * sun; c += sky(vec3(R.x, abs(R.y), R.z)) * (f * (rim + spec * .8) + spec * .05) * ao;
  o = vec4(tone(c), 1.); }`;
  return {load, maps, here, grow, boot, bones, frames, BONES, BODY, STEP, WORN, VS, PAINT};
})();
