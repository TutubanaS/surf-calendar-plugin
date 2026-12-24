// The arrows on the bay: each travels along the way the swell takes there, worked out in site/bake.mjs from the forecast's
// own sums. They lie on the model, so they turn and shrink with it: a tapering shaft and a head, white paper with a small shadow. Fewer and fainter where less of the swell gets in.
// A way as it is kept is a row of points, `n` numbers each. What runs along it as it is turns and changes its pace at every
// point, which reads as stuttering however many frames there are. So it is evened out and laid through as one curve, four
// points for each of the old ones.
export function even(way, n) {
  const last = way.length / n - 1, at = (w, i) => w[Math.max(0, Math.min(w.length - 1, i))]; let rows = Array.from({length: last + 1}, (_, i) => way.slice(i * n, i * n + n));
  for (let pass = 0; pass < 6; pass++) rows = rows.map((p, i) => i && i < last ? p.map((v, k) => (rows[i - 1][k] + 2 * v + rows[i + 1][k]) / 4) : p);
  const out = []; for (let i = 0; i < last; i++) for (let k = 0; k < 4; k++) { const t = k / 4, [a, b, c, d] = [at(rows, i - 1), rows[i], rows[i + 1], at(rows, i + 2)]; for (let m = 0; m < n; m++) out.push(.5 * (2 * b[m] + (c[m] - a[m]) * t + (2 * a[m] - 5 * b[m] + 4 * c[m] - d[m]) * t * t + (3 * b[m] - a[m] - 3 * c[m] + d[m]) * t * t * t)); }
  out.push(...rows[last]); return out;
}
export function flow(canvas, kept) {
  const ways = kept.map(w => even(w, 3)), FINE = 4;
  const g = canvas.getContext('2d'), GAP = 14, LONG = 5.5, spin = n => { const v = Math.sin(n * 127.1 + 3.7) * 43758.5453; return v - Math.floor(v); };      // in points of a way, .03 of the model apart
  // at: from the model to the page, [x, y, how deep, pixels a unit]; keep: circles [x, y, r] the arrows stay out of (the people)
  return ({W, H, k, at, time, size, alpha, keep = []}) => {
    g.setTransform(k, 0, 0, k, 0, 0); g.clearRect(0, 0, W, H); if (alpha <= 0) return;
    ways.forEach((way, n) => {
      const last = (way.length / 3 - 1) / FINE, point = q => { let f = q * FINE; const last = way.length / 3 - 1; f = Math.max(0, Math.min(last - .001, f)); const i = f | 0, u = f - i, o = 3 * i; return [way[o] + (way[o + 3] - way[o]) * u, way[o + 1] + (way[o + 4] - way[o + 1]) * u, way[o + 2] + (way[o + 5] - way[o + 2]) * u]; };
      for (let h = (time * 4.6 + spin(n) * GAP) % GAP; h < last; h += GAP) {
        const tip = point(h), share = tip[2] / 100, ink = alpha * Math.min(1, h / 5, (last - h) / 2) * Math.max(0, Math.min(1, (share - .2) / .35)); if (ink < .02) continue;
        const pts = []; let near = true; for (let i = 0; i <= 8 && near; i++) { const q = point(h - LONG * (1 - i / 8)), s = at(q[0], q[1]); near = s[2] > .18; pts.push(s); }
        if (!near) continue; const [x, y, , unit] = pts[8]; if (x < -80 || y < -80 || x > W + 80 || y > H + 80) continue;
        const [px, py] = pts[5], a = Math.atan2(y - py, x - px), w = size * unit * (.6 + .4 * share), L = [], R = [];
        pts.forEach((q, i) => { const b = pts[Math.min(8, i + 1)], c = pts[Math.max(0, i - 1)], l = Math.hypot(b[0] - c[0], b[1] - c[1]) || 1, t = w * .5 * (.15 + .85 * i / 8); L.push([q[0] - (b[1] - c[1]) / l * t, q[1] + (b[0] - c[0]) / l * t]); R.unshift([q[0] + (b[1] - c[1]) / l * t, q[1] - (b[0] - c[0]) / l * t]); });
        const head = [[x + Math.cos(a + 1.75) * w * 1.35, y + Math.sin(a + 1.75) * w * 1.35], [x + Math.cos(a) * w * 2.3, y + Math.sin(a) * w * 2.3], [x + Math.cos(a - 1.75) * w * 1.35, y + Math.sin(a - 1.75) * w * 1.35]];
        const path = new Path2D(); [...L, ...head, ...R].forEach((q, i) => i ? path.lineTo(q[0], q[1]) : path.moveTo(q[0], q[1])); path.closePath();
        g.globalAlpha = ink * .5; g.translate(-1.5, 3); g.fillStyle = '#081E28'; g.fill(path); g.translate(1.5, -3); g.globalAlpha = ink; g.fillStyle = '#FBFCFA'; g.fill(path);
      }
    });
    g.globalAlpha = 1; g.globalCompositeOperation = 'destination-out';
    for (const [x, y, r] of keep) { const s = g.createRadialGradient(x, y, r * .7, x, y, r); s.addColorStop(0, '#000'); s.addColorStop(1, 'rgba(0,0,0,0)'); g.fillStyle = s; g.fillRect(x - r, y - r, 2 * r, 2 * r); }
    g.globalCompositeOperation = 'source-over';
  };
}

// The one swell the words are about: a band of paper laid along its way as far as it has come, with its own water running in
// it, and a surfer on its front. `to`: how far, 0 to 1 of the way; `rider`: a drawing to put there. Says where the front is.
export function band(g, way, {at, to, time, wide, alpha, rider, tip, k}) {
  const last = way.length / 3 - 1, point = f => { f = Math.max(0, Math.min(last - .001, f)); const i = f | 0, u = f - i, o = 3 * i; return [way[o] + (way[o + 3] - way[o]) * u, way[o + 1] + (way[o + 4] - way[o + 1]) * u]; }, end = to * last;
  const strip = (from, till, w0, w1, color, up = 0) => {
    const n = Math.max(6, Math.ceil((till - from) / 3)), L = [], R = []; let pts = []; for (let i = 0; i <= n; i++) { const q = point(from + (till - from) * i / n), s = at(q[0], q[1]); if (s[2] > .2) pts.push([...s, i / n]); } if (pts.length < 3) return;
    pts.forEach((q, i) => { const b = pts[Math.min(pts.length - 1, i + 1)], c = pts[Math.max(0, i - 1)], l = Math.hypot(b[0] - c[0], b[1] - c[1]) || 1, t = (w0 + (w1 - w0) * q[4]) * q[3] / 2; L.push([q[0] - (b[1] - c[1]) / l * t, q[1] + (b[0] - c[0]) / l * t + up]); R.unshift([q[0] + (b[1] - c[1]) / l * t, q[1] - (b[0] - c[0]) / l * t + up]); });
    const e = pts.at(-1), d = pts.at(-2), a = Math.atan2(e[1] - d[1], e[0] - d[0]), t = w1 * e[3] / 2, p = new Path2D(); L.forEach((q, i) => i ? p.lineTo(...q) : p.moveTo(...q)); p.arc(e[0], e[1] + up, t, a + Math.PI / 2, a - Math.PI / 2, true); R.forEach(q => p.lineTo(...q)); p.closePath(); g.fillStyle = color; g.fill(p);
  };
  if (alpha <= 0 || to <= .02) return null; g.setTransform(k, 0, 0, k, 0, 0); g.globalAlpha = alpha;
  strip(0, end, wide * .5, wide * 1.45, 'rgba(6,24,32,.3)', 6); strip(0, end, wide * .5, wide * 1.4, '#FBFCFA'); strip(0, end - .4, wide * .25, wide, '#FF7A2B');
  const GAP = 26, LONG = 17; for (let h = time * 20 % GAP; h < end - 2; h += GAP) { g.globalAlpha = alpha * Math.min(1, h / 20, (end - h) / 14); strip(Math.max(0, h - LONG), h, 0, wide * .34, '#FFD9BC'); }
  g.globalAlpha = alpha; const f = point(end), s = at(f[0], f[1]);
  if (tip && s[2] > .2) {      // the wind has no surfer: its front is an arrow's
    const b = point(end - 5), q = at(b[0], b[1]), a = Math.atan2(s[1] - q[1], s[0] - q[0]), t = wide * s[3]; for (const [grow, color, down] of [[1.36, 'rgba(6,24,32,.3)', 6], [1.36, '#FBFCFA', 0], [1, '#FF7A2B', 0]]) { const p = new Path2D(); [[2.5 + (grow - 1) * 1.6, 0], [-.35 - (grow - 1), -1.35 * grow], [-.35 - (grow - 1), 1.35 * grow]].forEach(([u, v], i) => { const x = s[0] + (u * Math.cos(a) - v * Math.sin(a)) * t, y = s[1] + (u * Math.sin(a) + v * Math.cos(a)) * t + down; i ? p.lineTo(x, y) : p.moveTo(x, y); }); p.closePath(); g.fillStyle = color; g.fill(p); }
  }
  if (rider && s[2] > .2) { const [img, cell, size] = rider, h = size * s[3]; g.translate(s[0], s[1]); g.rotate(Math.sin(time * 1.7) * .06); g.drawImage(img, 0, 0, cell, cell, -h * .5, -h * .87 + Math.sin(time * 2.1) * h * .012, h, h); }
  g.globalAlpha = 1; return f;
}
