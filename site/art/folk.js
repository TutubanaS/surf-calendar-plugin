// The people in the model, cut from paper like the rest. Every part is one smooth shape: a limb is a curve through its
// joints, as thick at each as a leg or an arm is there. The parts on the far side are a shade darker, each drops a little
// shadow on the one behind it, and a white edge runs round the whole figure. Drawn in a square of 200, going to the
// right. Order in the atlas: rider, rider with a ponytail, one who waits, skier, snowboarder.
export const CELL = 512, KINDS = 5;

// `fill` gets every part as a path, its colour, and whether it lies flat on the one before it; `fine` is how many points a joint gets
const pen = (fill, fine = 16) => ({
  // through the joints [x, y, how thick]
  limb(joints, color, still) {
    const at = [], n = joints.length, J = i => joints[Math.max(0, Math.min(n - 1, i))];
    for (let i = 0; i < n - 1; i++) for (let k = 0; k < fine; k++) { const t = k / fine, a = J(i - 1), b = J(i), c = J(i + 1), d = J(i + 2); at.push([0, 1, 2].map(m => .5 * (2 * b[m] + (c[m] - a[m]) * t + (2 * a[m] - 5 * b[m] + 4 * c[m] - d[m]) * t * t + (3 * b[m] - a[m] - 3 * c[m] + d[m]) * t * t * t))); }
    at.push(J(n - 1)); const L = [], R = [];
    at.forEach((p, i) => { const a = at[Math.max(0, i - 1)], b = at[Math.min(at.length - 1, i + 1)], l = Math.hypot(b[0] - a[0], b[1] - a[1]) || 1, x = -(b[1] - a[1]) / l * p[2] / 2, y = (b[0] - a[0]) / l * p[2] / 2; L.push([p[0] + x, p[1] + y]); R.unshift([p[0] - x, p[1] - y]); });
    const path = new Path2D(), e = at.at(-1), s = at[0], ea = Math.atan2(L.at(-1)[1] - e[1], L.at(-1)[0] - e[0]), sa = Math.atan2(R.at(-1)[1] - s[1], R.at(-1)[0] - s[0]);
    L.forEach((p, i) => i ? path.lineTo(...p) : path.moveTo(...p)); path.arc(e[0], e[1], e[2] / 2, ea, ea - Math.PI, true); R.forEach(p => path.lineTo(...p)); path.arc(s[0], s[1], s[2] / 2, sa, sa - Math.PI, true); path.closePath(); fill(path, color, still);
  },
  shape(d, color, still, m) { let raw = cut.get(d); if (!raw) cut.set(d, raw = new Path2D(d)); let path = raw; if (m) { path = new Path2D(); path.addPath(raw, new DOMMatrix(m)); } fill(path, color, still); },
});
const cut = new Map();
// the pen of the atlas: every part drops a soft shadow on what is behind it
const soft = (g, flat) => pen((path, color, still) => { const on = !flat && !still; g.shadowColor = on ? 'rgba(8,24,32,.34)' : 'transparent'; g.shadowBlur = on ? 7 : 0; g.shadowOffsetX = on ? -2 : 0; g.shadowOffsetY = on ? 3 : 0; g.fillStyle = color; g.fill(path); g.shadowColor = 'transparent'; });
// a head seen from the side, its middle at 0,0, looking right; and hair to go on it
const HEAD = 'M-11 -3C-11 -11 -4 -14.500 3 -14C9.500 -13.500 13 -9 12.600 -4L15.600 1.200C16.200 2.500 15.200 3.300 13.700 3.300C14.200 5 13.700 6 13 6.600C13.300 10.500 10 12.600 5 11.800C3.500 11.500 2.500 11 1.600 10.300L1 17L-9 15L-8 7C-10 4.500 -11 1 -11 -3Z';
const SHORT = 'M-12 4C-15 -7 -10 -17 1 -17.500C9 -18 15 -13.500 14 -7.500C10 -9.500 5 -9 1.500 -6.500C1.500 -3 .500 -1 -2 -.500C-2.500 3 -5 6 -8.500 7.500C-10.500 7 -11.500 5.500 -12 4Z';
const TIED = 'M-11.500 1C-14 -9 -8 -16.500 1.500 -16.800C9 -17 14.300 -12.500 13.300 -7C9 -9 4.500 -8 1.500 -5C.500 -1 -3 1.500 -6 1.800C-8 2.600 -10.500 2.800 -11.500 1Z';
const HELMET = 'M-14 5C-17 -8 -10 -18.500 1.500 -18.500C11 -18.500 16 -12 15.300 -5.500L4 -4.500C2 0 -1 5.500 -6 8C-10 9.500 -13 8.500 -14 5Z', GOGGLE = 'M3 -7.500C8 -9 15 -8.500 16.500 -5C17.500 -1 15.500 3 11 3.200C6.500 3.400 3 1.500 2.500 -2Z', GLASS = 'M6.500 -5.500C10 -6.500 14 -6 15 -4C15.500 -1.500 14 .800 11 1C8 1.200 6 0 5.700 -2Z';
// a hand, its wrist at 0,0, reaching to the right
const HAND = 'M-3 -3.600C1 -5 6 -4.600 10.500 -3.200C13 -2.300 13 -.300 10.800 .100C12 1 11 2.600 9 2.500C6 4.600 0 5 -3 3.400ZM1 -3.500C2.500 -6.500 5 -8.200 6.500 -7.200C7.600 -6.300 6 -4.200 5 -2.500Z', FOOT = 'M-5 -5C-1 -6.500 3 -6 5 -4C10 -2.500 15 -1 16.500 1.500C17.500 4 15 5 12 5L-4 5C-7 4.500 -7.500 -2 -5 -5Z';
const put = (x, y, turn = 0, k = 1) => { const a = turn * Math.PI / 180; return [Math.cos(a) * k, Math.sin(a) * k, -Math.sin(a) * k, Math.cos(a) * k, x, y]; };

function board(p, deck, rail) {
  p.shape('M34 178C32 186 35 193 42 195C43 189 47 184 53 181Z', rail);
  p.shape('M5 164C30 172 70 176 110 174C150 172 182 162 197 147C193 163 172 179 138 184C94 190 36 186 5 164Z', rail);
  p.shape('M5 164C32 161 74 163 112 161C150 159 180 153 197 147C189 160 166 171 134 175C92 180 38 178 5 164Z', deck, true);
}
const FAR = {suit: '#0B222B', teal: '#246A71'};
// Low and driving forward, the leading arm out over the nose. The feet stay on the board; everything above them follows the
// hips and the chest, which `down` (crouched 1, up -1), `on` (weight on the nose 1, on the tail -1) and the two hands move.
function rider(p, {down = 0, on = 0, near = 0, far = 0} = {}) {
  const skin = '#C98A5E', suit = '#17404E', hx = on * 4 - down * 2, hy = down * 7, cx = on * 8 + down * 3, cy = down * 11 + Math.abs(on) * 1.5;
  const limb = (joints, by) => joints.map(([x, y, w], i) => { const [dx, dy] = by(i / (joints.length - 1)); return [x + dx, y + dy, w]; }), lerp = (a, b, t) => a + (b - a) * t;
  const back = t => [lerp(cx, cx * .5 - far * 5, t), lerp(cy, cy * .3 - far * 13, t * t)], front = t => [lerp(cx, cx * .8 - Math.abs(near) * 3, t), lerp(cy, cy * .35 - near * 14, t * t)];
  const leg = (out, t) => [hx * (1 - t) + out * down * 6 * Math.sin(Math.PI * t), hy * (1 - t) ** 1.4], body = t => [lerp(hx, cx, t), lerp(hy, cy, t)], b1 = back(1), f1 = front(1);
  p.shape(HAND, '#B4774D', false, put(37 + b1[0], 62 + b1[1], 214 + far * 14)); p.limb(limb([[98, 87, 15], [80, 83, 14], [62, 80, 12], [48, 70, 9.5], [38, 62, 7.500]], back), FAR.suit);
  board(p, '#FF7A2B', '#C9531A');
  p.shape(FOOT, '#B4774D', false, put(57, 164)); p.limb(limb([[88, 122, 27], [70, 129, 25], [56, 138, 19], [55, 149, 17], [57, 161, 10.500]], t => leg(-1, t)), FAR.suit);
  p.shape(FOOT, skin, false, put(134, 161, -4)); p.limb(limb([[90, 124, 30], [109, 121, 28], [129, 125, 20.500], [133, 140, 18.500], [133, 158, 10.500]], t => leg(1, t)), suit);
  p.limb(limb([[86, 124, 30], [90, 111, 28], [98, 97, 29], [106, 85, 29], [111, 79, 21]], body), suit);
  const head = put(123 + cx * 1.08, 60 + cy * .92, 6 + on * 5 - down * 4);
  p.shape(HEAD, skin, false, head); p.shape(SHORT, '#3B2417', true, head); p.limb(limb([[106, 77, 9], [117, 80, 7]], () => [cx, cy]), '#0B222B', true);
  p.shape(HAND, skin, false, put(168 + f1[0], 85 + f1[1], -10 - near * 16)); p.limb(limb([[107, 87, 17], [122, 96, 15.500], [138, 100, 13], [154, 93, 10.500], [167, 85, 7.500]], front), suit);
}
const DRAW = [
  p => rider(p),
  p => {                                                                    // taller, both arms up for balance, the hair behind
    const skin = '#F0C3A0', suit = '#36939A', hair = '#8A4A22';
    p.shape(HAND, '#DDAA85', false, put(46, 47, 236)); p.limb([[97, 80, 14], [80, 78, 13], [64, 72, 11], [53, 59, 9], [47, 48, 7]], FAR.teal);
    board(p, '#F2B84B', '#C98A1F');
    p.shape(FOOT, '#DDAA85', false, put(65, 164)); p.limb([[90, 119, 26], [74, 128, 24], [63, 139, 18], [63, 150, 16], [65, 161, 10]], FAR.teal);
    p.shape(FOOT, skin, false, put(131, 161, -4)); p.limb([[92, 120, 29], [109, 119, 26], [126, 126, 19], [130, 141, 17], [130, 158, 10]], suit);
    p.limb([[89, 121, 29], [92, 107, 24], [98, 93, 25], [104, 81, 26], [108, 74, 18]], suit);
    p.limb([[108, 49, 9], [96, 45, 12], [84, 50, 11], [74, 47, 7], [66, 51, 2]], hair);
    p.shape(HEAD, skin, false, put(118, 54, 2, .95)); p.shape(TIED, hair, true, put(118, 54, 2, .95)); p.limb([[102, 72, 8], [112, 74, 6.500]], '#246A71', true);
    p.shape(HAND, skin, false, put(162, 65, -44)); p.limb([[105, 82, 15.500], [120, 89, 14], [136, 90, 11.500], [150, 79, 9], [161, 66, 7]], suit);
  },
  p => {                                                                    // sits on the board, legs in the water, and looks out for the next one
    const skin = '#8A5638', suit = '#17404E';
    p.limb([[90, 153, 24], [112, 152, 20], [130, 156, 17]], FAR.suit);
    p.shape('M6 158C34 168 74 172 112 170C150 168 180 158 195 141C192 158 172 174 138 179C94 185 36 181 6 158Z', '#B9C7C8');
    p.shape('M6 158C34 156 76 159 112 157C150 155 178 149 195 141C188 154 166 166 134 170C92 175 38 173 6 158Z', '#F6F8F6', true); p.shape('M168 152C178 149 188 145 195 141C190 150 180 157 166 162C169 159 169 155 168 152Z', '#FF7A2B', true);
    p.limb([[86, 152, 29], [106, 148, 26], [126, 151, 20], [132, 165, 17], [131, 182, 11]], suit);
    p.limb([[84, 150, 31], [82, 133, 27], [86, 116, 29], [92, 102, 28], [96, 95, 19]], suit);
    p.shape(HEAD, skin, false, put(103, 75, -4)); p.shape(SHORT, '#1E1512', true, put(103, 75, -4)); p.limb([[88, 93, 9], [101, 95, 7]], '#0B222B', true);
    p.shape(HAND, skin, false, put(122, 139, 22)); p.limb([[91, 105, 17], [94, 121, 15], [101, 134, 12.500], [112, 138, 10], [122, 139, 7.500]], suit);
  },
  p => {                                                                    // a turn on skis, the poles behind
    const coat = '#2F6FC4', far = '#23539A', legs = '#26345C';
    p.limb([[72, 101, 3], [26, 128, 3]], '#1D2943'); p.limb([[104, 84, 16], [88, 92, 15], [78, 101, 11]], far); p.shape(HAND, '#141C33', false, put(77, 101, 120));
    p.limb([[14, 158, 4], [60, 168, 7], [130, 180, 7], [172, 184, 6], [187, 175, 3]], '#D9486A'); p.limb([[84, 128, 27], [104, 139, 24], [98, 154, 18], [94, 166, 14]], '#1B2646'); p.limb([[92, 168, 15], [106, 173, 13]], '#0E1526');
    p.limb([[20, 146, 4], [66, 156, 7], [138, 169, 7], [180, 173, 6], [195, 164, 3]], '#FF6B8B'); p.limb([[84, 125, 31], [106, 127, 28], [121, 136, 21], [113, 151, 18], [108, 160, 14]], legs); p.limb([[107, 160, 16], [122, 165, 14]], '#141C33');
    p.shape('M66 121C66 103 82 84 102 73C113 68 125 75 125 86C122 101 112 117 105 133C92 139 74 135 66 121Z', coat);
    p.shape(HEAD, '#F0C3A0', false, put(127, 63, 8, .92)); p.shape(HELMET, '#F6F8FB', true, put(127, 63, 8, .95)); p.shape(GOGGLE, '#1D2943', true, put(127, 63, 8, .95)); p.shape(GLASS, '#FF6B8B', true, put(127, 63, 8, .95)); p.limb([[108, 75, 11], [121, 80, 9]], far, true);
    p.limb([[156, 105, 3], [118, 150, 3]], '#1D2943'); p.shape(HAND, '#141C33', false, put(154, 104, 10)); p.limb([[111, 85, 19], [123, 99, 17], [138, 107, 14], [153, 104, 11]], coat);
  },
  p => {                                                                    // leans into the turn on a snowboard, a hand to the snow
    const coat = '#F2B84B', far = '#CF9427', legs = '#33456F';
    p.shape(HAND, '#141C33', false, put(46, 72, 224)); p.limb([[92, 90, 17], [76, 91, 15.500], [61, 85, 13], [48, 74, 10.500]], far);
    p.shape('M8 143C6 136 14 132 22 137C68 163 124 179 172 179C184 178 191 184 184 190C176 195 150 193 126 188C82 180 38 164 8 143Z', '#B7C6DE'); p.shape('M8 143C6 136 14 132 22 137C68 163 124 179 172 179C184 178 189 183 183 186C130 187 60 170 8 143Z', '#F6F8FB', true);
    p.limb([[80, 128, 29], [60, 132, 26], [50, 141, 20], [54, 153, 16]], '#26345C'); p.limb([[53, 153, 17], [67, 160, 14]], '#0E1526');
    p.limb([[82, 129, 31], [106, 130, 29], [124, 140, 22], [122, 156, 18], [120, 168, 15]], legs); p.limb([[119, 170, 17], [134, 175, 14]], '#141C33');
    p.shape('M62 124C61 106 74 89 92 77C104 71 117 77 117 89C115 105 108 122 104 138C90 143 70 139 62 124Z', coat);
    p.shape(HEAD, '#C98A5E', false, put(116, 65, 10, .92)); p.shape(HELMET, '#FF6B8B', true, put(116, 65, 10, .95)); p.shape(GOGGLE, '#1D2943', true, put(116, 65, 10, .95)); p.shape(GLASS, '#79A6E3', true, put(116, 65, 10, .95)); p.limb([[98, 78, 11], [111, 83, 9]], far, true);
    p.shape(HAND, '#141C33', false, put(155, 146, 50)); p.limb([[103, 90, 19], [118, 105, 17], [135, 122, 14], [153, 144, 11]], coat);
  },
];
// The people's paper: a row of cut-outs, those of `who`.
export async function folk(breath, who = DRAW.map((_, i) => i)) {
  const all = document.createElement('canvas'); all.width = CELL * who.length; all.height = CELL; const out = all.getContext('2d');
  for (const [i, n] of who.entries()) {
    await breath(); const draw = DRAW[n];
    const one = () => { const c = document.createElement('canvas'); c.width = c.height = CELL; const g = c.getContext('2d'); return [c, g]; }, k = CELL / 216;
    const [c, g] = one(); g.setTransform(k, 0, 0, k, 8 * k, 6 * k); draw(soft(g));
    const [b, f] = one(); f.setTransform(k, 0, 0, k, 8 * k, 6 * k); draw(soft(f, true));
    const [e, h] = one(), r = 3.8 * k; for (let a = 0; a < 48; a++) h.drawImage(b, Math.cos(a / 24 * Math.PI) * r, Math.sin(a / 24 * Math.PI) * r); h.globalCompositeOperation = 'source-in'; h.fillStyle = '#FBFCFA'; h.fillRect(0, 0, CELL, CELL);
    out.drawImage(e, i * CELL, 0); out.drawImage(c, i * CELL, 0);
  }
  return all;
}
// The surfer on the swell is drawn anew for every frame, so that the body moves and not a picture of it: at `time`, `size`
// points high, `push` (0 to 1) harder at work while the swell carries on. Gives the canvas to lay down, a square of its own.
export function surfer() {
  const c = document.createElement('canvas'), g = c.getContext('2d'), EDGE = 7.6; let parts = [];
  const p = pen((path, color, still) => parts.push([path, color, still]), 7);
  return (time, size, push = 0) => {
    const px = Math.min(1024, Math.ceil(size / 48) * 48), k = px / 216; if (c.width !== px) c.width = c.height = px; else { g.setTransform(1, 0, 0, 1, 0, 0); g.clearRect(0, 0, px, px); }
    // a slow pump of the knees; the chest comes after the hips and the hands after the chest, each a little late
    const w = time * 2.1, down = .5 * Math.sin(w) + .22 * Math.sin(w * .47 + 1) + .3 * push, on = .55 * Math.sin(w * .5 - .6) + .45 * push;
    parts = []; rider(p, {down, on, near: .6 * Math.sin(w - .9) + .35 * Math.sin(w * .63), far: .65 * Math.sin(w - 1.5) + .3 * Math.sin(w * .71 + 2)});
    g.setTransform(k, 0, 0, k, 8 * k, 6 * k); g.lineJoin = 'round'; g.lineWidth = EDGE; g.strokeStyle = '#FBFCFA'; for (const [path] of parts) g.stroke(path);
    for (const [path, color, still] of parts) {
      if (!still) { g.globalCompositeOperation = 'source-atop'; g.fillStyle = 'rgba(8,24,32,.2)'; for (const d of [2.2, 4]) { g.translate(-d * .6, d); g.fill(path); g.translate(d * .6, -d); } g.globalCompositeOperation = 'source-over'; }
      g.fillStyle = color; g.fill(path);
    }
    return c;
  };
}
