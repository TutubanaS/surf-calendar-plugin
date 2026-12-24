// The racks of the home page's last scene: boards, wetsuits, snowboards, skis and jackets, cut from paper like the rest.
// They come out of the distance on both sides, run past and stand still, the sea's things on the left, the snow's on the right.
// Everything is drawn here, in units of which 640 are the height of a long board: the outline as points along one side, the
// artwork as sheets that lie on each other and throw a little shadow, and on top the things that make it real (pad, plug and
// stringer; bindings and steel edge; zip, seams and cuffs).
const EDGE = '#FBFCFA', INK = '#12303A', NIGHT = '#17213A', CREAM = '#F7F3E8', SNOW_ = '#F5F8FC', FIRE = '#FF7A2B', SUN = '#F5B841', TEAL = '#2B8790', DEEP = '#174654', MINT = '#A5D6CE', CORAL = '#E4573D', BLUE = '#3D67B8', SKY = '#9FC0EE', PINK = '#FF6B8B';

// a smooth line through points [x, y]; a third value makes that point a corner
function through(pts, closed) {
  const n = pts.length, at = i => closed ? pts[(i + n) % n] : pts[Math.max(0, Math.min(n - 1, i))], len = (a, b) => Math.hypot(b[0] - a[0], b[1] - a[1]) || 1e-6, dir = i => { const a = at(i - 1), b = at(i), c = at(i + 1); if (b[2]) return null; const l = len(a, b) + len(b, c); return [(c[0] - a[0]) / l, (c[1] - a[1]) / l]; };
  let d = `M${pts[0][0]} ${pts[0][1]}`; for (let i = 0; i < (closed ? n : n - 1); i++) { const a = at(i), b = at(i + 1), l = len(a, b) / 3, u = dir(i) || [(b[0] - a[0]) / l / 3, (b[1] - a[1]) / l / 3], v = dir(i + 1) || [(b[0] - a[0]) / l / 3, (b[1] - a[1]) / l / 3]; d += `C${(a[0] + u[0] * l).toFixed(2)} ${(a[1] + u[1] * l).toFixed(2)} ${(b[0] - v[0] * l).toFixed(2)} ${(b[1] - v[1] * l).toFixed(2)} ${b[0]} ${b[1]}`; }
  return closed ? d + 'Z' : d;
}
// the whole thing from its right half, the points running from the top down; the ends lie on the middle line
const whole = half => through([...half, ...half.slice().reverse().filter(q => q[0] > .01).map(q => [-q[0], q[1], q[2]])], true);
const FISH = 'M3 16C6.600 9.800 12 6.800 17.200 6.800C21.800 6.800 25 10.700 27 16C25 21.300 21.800 25.200 17.200 25.200C12 25.200 6.600 22.200 3 16ZM22.400 16L29.200 9.600C30.100 11.800 30.100 20.200 29.200 22.400Z';

function cut(w, h, draw, Q) {                 // one thing: its layers, a white edge round it and a little shadow under every layer
  const M = 16, X = w + 2 * M, Y = h + 2 * M, one = (q = Q) => { const c = document.createElement('canvas'); c.width = Math.ceil(X * q); c.height = Math.ceil(Y * q); const g = c.getContext('2d'); g.setTransform(q, 0, 0, q, (M + w / 2) * q, M * q); return [c, g]; };
  const paint = (g, flat) => { const lift = on => { on = flat ? 0 : on; g.shadowColor = on ? 'rgba(8,24,32,.38)' : 'transparent'; g.shadowBlur = 7 * on * Q; g.shadowOffsetX = -1.5 * on * Q; g.shadowOffsetY = 3 * on * Q; }, path = d => d instanceof Path2D ? d : new Path2D(d);
    const p = {g, fill(d, color, up = 1) { lift(+up); g.fillStyle = color; g.fill(path(d)); lift(0); }, line(d, color, width, up = 0) { lift(+up); g.strokeStyle = color; g.lineWidth = width; g.lineCap = 'round'; g.lineJoin = 'round'; g.stroke(path(d)); lift(0); },
      dot(x, y, r, color, up = 0) { lift(+up); g.fillStyle = color; g.beginPath(); g.arc(x, y, r, 0, 7); g.fill(); lift(0); }, inside(d, f) { g.save(); g.clip(path(d)); f(); g.restore(); }, at(x, y, turn, f, sx = 1, sy = sx) { g.save(); g.translate(x, y); g.rotate(turn); g.scale(sx, sy); f(); g.restore(); },
      // light across it: the sides fall away, the middle catches a little
      round(d, hw, y0, y1, dark = .2) { p.inside(d, () => { const s = g.createLinearGradient(-hw, 0, hw, 0); s.addColorStop(0, `rgba(8,24,32,${dark})`); s.addColorStop(.14, `rgba(8,24,32,${dark * .3})`); s.addColorStop(.36, 'rgba(255,255,255,.12)'); s.addColorStop(.6, 'rgba(255,255,255,0)'); s.addColorStop(.88, `rgba(8,24,32,${dark * .35})`); s.addColorStop(1, `rgba(8,24,32,${dark * 1.15})`); g.fillStyle = s; g.fillRect(-hw, y0, 2 * hw, y1 - y0); }); },
      logo(x, y, size, color, eye, turn = 0) { p.at(x, y, turn, () => { g.translate(-16.500, -16); p.fill(FISH, color, 0); p.dot(9.600, 14.200, 1.700, eye); }, size / 27); }};
    draw(p); };
  const [a, ga] = one(), [b, gb] = one(), [c, gc] = one(), [out, go] = one(); paint(ga); paint(gb, true);
  gc.setTransform(1, 0, 0, 1, 0, 0); for (let i = 0; i < 28; i++) gc.drawImage(b, Math.cos(i / 14 * Math.PI) * 5.5 * Q, Math.sin(i / 14 * Math.PI) * 5.5 * Q); gc.globalCompositeOperation = 'source-in'; gc.fillStyle = EDGE; gc.fillRect(0, 0, c.width, c.height);
  go.setTransform(1, 0, 0, 1, 0, 0); go.shadowColor = 'rgba(16,40,52,.36)'; go.shadowBlur = 9 * Q; go.shadowOffsetX = -3 * Q; go.shadowOffsetY = 6 * Q; go.drawImage(c, 0, 0); go.shadowColor = 'transparent'; go.drawImage(a, 0, 0);
  // the same small, for where it stands far off: a chip that shrinks a large picture leaves it ragged
  const small = document.createElement('canvas'); small.width = Math.ceil(X * .5); small.height = Math.ceil(Y * .5); const gs = small.getContext('2d'); gs.imageSmoothingQuality = 'high'; gs.drawImage(out, 0, 0, small.width, small.height);
  return {big: out, small, tall: h, wide: X, high: Y, M};
}

// sheets with a wavy or a jagged upper edge, down to `end`
const swell = (hw, y, amp, count, phase, end) => { let d = `M${-hw - 2} ${end}`; for (let i = 0; i <= 40; i++) { const x = -hw - 2 + (2 * hw + 4) * i / 40; d += `L${x.toFixed(1)} ${(y - amp * Math.sin(i / 40 * Math.PI * 2 * count + phase)).toFixed(1)}`; } return d + `L${hw + 2} ${end}Z`; };
const ridge = (hw, end, peaks) => `M${-hw - 2} ${end}` + peaks.map(([x, y]) => `L${(x * hw).toFixed(1)} ${y}`).join('') + `L${hw + 2} ${end}Z`;

// ---- surfboards, from above. How wide each is, as shares of its half width, from the nose to the tail
const OUTLINE = {
  short: [[0, 0], [.018, .13], [.06, .33], [.13, .57], [.24, .81], [.38, .965], [.5, 1], [.63, .965], [.76, .85], [.87, .67], [.95, .51], [.985, .44], [1, .37, 1], [1, 0, 1]],
  wide: [[0, 0], [.008, .19], [.035, .42], [.09, .65], [.18, .85], [.32, .98], [.45, 1], [.62, .97], [.77, .87], [.89, .71], [.965, .57], [.992, .5], [1, .42, 1], [1, 0, 1]],
  long: [[0, 0], [.004, .24], [.02, .48], [.055, .68], [.12, .85], [.24, .96], [.42, 1], [.62, .98], [.78, .88], [.9, .7], [.965, .54], [.994, .45], [1, .38, 1], [1, 0, 1]],
  egg: [[0, 0], [.006, .24], [.028, .49], [.07, .69], [.15, .87], [.28, .98], [.43, 1], [.6, .97], [.75, .86], [.87, .66], [.95, .42], [.988, .2], [1, 0]],
  gun: [[0, 0], [.02, .1], [.08, .31], [.18, .59], [.32, .86], [.47, 1], [.6, .96], [.73, .79], [.85, .52], [.94, .25], [.985, .09], [1, 0, 1]],
  fish: [[0, 0], [.012, .18], [.045, .4], [.11, .64], [.21, .85], [.34, .975], [.46, 1], [.62, .975], [.76, .9], [.88, .78], [.96, .69], [1, .62, 1], [.905, 0, 1]],
};
const pad = (p, L, hw, color, dark, from = .83, to = .955) => { const y = k => L * k, a = hw * .5, b = hw * .44, m = (to - from) * .5 + from;      // a tail pad in three pieces, the kick at its end
  const piece = d => { p.fill(d, color, .6); p.inside(d, () => { for (let v = y(from) + 5; v < y(to); v += 6.5) p.line(`M${-hw} ${v}H${hw}`, dark, 1.6); }); };
  piece(`M${-a * .3} ${y(from)}Q0 ${y(from) - 7} ${a * .3} ${y(from)}V${y(to)}H${-a * .3}Z`); for (const s of [-1, 1]) piece(`M${s * a * .4} ${y(from) + 2}L${s * a * .95} ${y(from) + 9}Q${s * a * 1.12} ${y(m)} ${s * b} ${y(to)}H${s * a * .4}Z`);
  p.fill(`M${-b} ${y(to) - 11}Q0 ${y(to) - 17} ${b} ${y(to) - 11}L${b * .96} ${y(to) + 1}H${-b * .96}Z`, dark, .8); };
const plug = (p, y) => { p.dot(0, y, 6.5, '#E8ECEA', .4); p.dot(0, y, 4, '#26343A'); p.line(`M-4 ${y}H4`, '#B9C4C6', 1.6); };
const stringer = (p, L, to = .985, x = 0, w = 3.4) => { p.line(`M${x} ${L * .012}V${L * to}`, '#B98B4E', w); p.line(`M${x + w * .3} ${L * .012}V${L * to}`, 'rgba(255,236,200,.55)', w * .3); };
function board(kind, L, hw, base, art, over) {
  const half = OUTLINE[kind].map(([y, x, c]) => [+(x * hw).toFixed(2), +(y * L).toFixed(2), c]), d = whole(half);
  return Q => cut(hw * 2, L, p => { p.fill(d, base); p.inside(d, () => art(p, L, hw, d)); p.round(d, hw, 0, L); p.inside(d, () => p.line(d, 'rgba(255,255,255,.4)', 3)); if (over) p.inside(d, () => over(p, L, hw)); }, Q);
}
// a fine line that follows the rail, so far inside it
const pin = (p, d, L, k, ky, color, w) => p.at(0, L * (1 - ky) / 2, 0, () => p.line(d, color, w), k, ky);
const SURF = [
  board('short', 590, 78, CREAM, (p, L, hw) => {                             // everyday board: a set of waves rolls down from the nose
    stringer(p, L); const up = (y, amp, ph, c) => p.g.save() || p.g.transform(1, 0, 0, -1, 0, 0) || p.fill(swell(hw, -y, amp, 1.25, ph, 4), c, .9) || p.g.restore();
    up(L * .4, 15, .4, INK); up(L * .365, 15, .9, TEAL); up(L * .325, 14, 1.5, SUN); up(L * .285, 13, 2.1, FIRE); p.logo(0, L * .175, 50, CREAM, INK);
  }, (p, L, hw) => { p.line(`M${-hw * .5} ${L * .52}H${hw * .5}M${-hw * .32} ${L * .535}H${hw * .32}`, 'rgba(18,48,58,.55)', 2.2); pad(p, L, hw, '#24505D', '#143844'); plug(p, L * .976); }),
  board('long', 720, 84, SUN, (p, L, hw, d) => {                             // a log: resin tint with its cutlap, pinlines, three stringers
    p.inside(d, () => p.line(d, '#DE962A', 26)); for (const x of [-hw * .32, hw * .32]) stringer(p, L, .99, x, 2.4); stringer(p, L, .99, 0, 7); pin(p, d, L, .82, .965, CREAM, 3); pin(p, d, L, .76, .95, '#B5471D', 2);
    p.fill(`M${-hw} ${L * .3}H${hw}V${L * .335}H${-hw}ZM${-hw} ${L * .41}H${hw}V${L * .445}H${-hw}Z`, CREAM, .7); p.fill(`M${-hw} ${L * .335}H${hw}V${L * .41}H${-hw}Z`, '#B5471D', .7); p.logo(0, L * .3725, 44, CREAM, '#7A2C10', 0);
  }, (p, L) => plug(p, L * .955)),
  board('fish', 520, 92, TEAL, (p, L, hw) => {                               // a twin fish lying on its deck: seventies arches, two keels
    for (const [r, c] of [[1.62, DEEP], [1.36, FIRE], [1.1, SUN], [.84, CREAM], [.58, TEAL]]) p.fill(`M${-hw * r} ${L * .3}A${hw * r} ${hw * r * 1.15} 0 0 1 ${hw * r} ${L * .3}V${L * .3 + 4}H${-hw * r}Z`, c, .8); p.fill(`M${-hw} ${L * .3}H${hw}V${L}H${-hw}Z`, TEAL, .8); p.fill(`M${-hw} ${L * .315}H${hw}V${L * .327}H${-hw}Z`, CREAM, 0); stringer(p, L, .905);
    p.logo(0, L * .5, 62, CREAM, DEEP);
  }, (p, L, hw) => { for (const s of [-1, 1]) p.at(s * hw * .52, L * .8, s * .09, () => { p.fill('M0 -52C9 -34 11 16 7 48L-7 48C-11 16 -9 -34 0 -52Z', '#C98A3C', 1); p.line('M0 -42V44', '#8F5A1E', 2); p.line('M-4 -20C-6 0 -5 24 -4 40', 'rgba(255,230,180,.6)', 2); }); }),
  board('gun', 700, 68, CORAL, (p, L, hw, d) => {                            // a gun: long tapers, a pinline, a fade towards the tail
    const f = p.g.createLinearGradient(0, L * .3, 0, L); f.addColorStop(0, CORAL); f.addColorStop(1, SUN); p.g.fillStyle = f; p.g.fillRect(-hw, 0, 2 * hw, L); for (const s of [-1, 1]) { p.fill(`M${s * hw * 1.02} ${L * .1}L${s * hw * .2} ${L * .64}L${s * hw * 1.02} ${L * .88}Z`, INK, .8); p.fill(`M${s * hw * 1.02} ${L * .2}L${s * hw * .46} ${L * .6}L${s * hw * 1.02} ${L * .76}Z`, CREAM, .8); } stringer(p, L, .985, 0, 5); pin(p, d, L, .9, .975, 'rgba(255,255,255,.75)', 1.8); p.logo(0, L * .235, 40, CREAM, INK);
  }, (p, L) => plug(p, L * .93)),
  board('egg', 640, 88, MINT, (p, L, hw) => {                                // a mid-length: the evening over a quiet sea
    p.dot(0, L * .33, hw * .5, CREAM, .8); p.dot(0, L * .33, hw * .36, SUN, .6); p.fill(swell(hw, L * .4, 9, 1, .6, L), '#7CC0BA', .9); p.fill(swell(hw, L * .47, 11, 1.4, 2.2, L), '#4FA3A6', .9); p.fill(swell(hw, L * .56, 13, 1.1, 4, L), TEAL, .9); p.fill(swell(hw, L * .67, 14, 1.3, .4, L), DEEP, .9); p.fill(swell(hw, L * .8, 13, 1, 2.6, L), INK, .9); p.line(`M${-hw * .42} ${L * .16}q9 -9 17 0q8 -9 17 0M${hw * .1} ${L * .115}q7 -7 13 0q6 -7 13 0`, INK, 3);
  }, (p, L) => { stringer(p, L, .985, 0, 2.6); plug(p, L * .945); }),
  board('wide', 540, 90, INK, (p, L, hw) => {                                // a groveller: chequers and a broad stripe
    p.fill(`M${-hw} ${L * .2}L${hw} ${L * .08}V${L * .2}L${-hw} ${L * .32}Z`, FIRE, .8); p.fill(`M${-hw} ${L * .33}L${hw} ${L * .21}V${L * .25}L${-hw} ${L * .37}Z`, CREAM, .8); p.fill(`M${-hw} ${L * .56}H${hw}V${L * .8}H${-hw}Z`, CREAM, .8); const n = 7, c = 2 * hw / n; for (let j = 0; j < 5; j++) for (let i = 0; i < n; i++) if ((i + j) % 2) p.fill(`M${-hw + i * c} ${L * .56 + j * L * .048}h${c}v${L * .048}h${-c}Z`, INK, 0); p.logo(0, L * .46, 56, CREAM, INK, 0);
  }, (p, L, hw) => { pad(p, L, hw, FIRE, '#C4531A', .84, .955); plug(p, L * .976); }),
];

// ---- what hangs over them
const hanger = p => { p.line('M0 20V0C0 -6 12 -7 11 -14C10 -21 -3 -21 -5 -13', '#8C9BA0', 4.5); p.fill('M0 14C22 18 48 28 68 44C72 50 66 54 60 51C40 41 20 34 0 33C-20 34 -40 41 -60 51C-66 54 -72 50 -68 44C-48 28 -22 18 0 14Z', '#C99A5B', .6); };
const seam = (p, d, color) => { p.line(d, color, 2.2); p.g.setLineDash([4, 4.500]); p.line(d, 'rgba(255,255,255,.28)', 1.1); p.g.setLineDash([]); };
const mirror = (p, f) => { f(1); p.g.save(); p.g.scale(-1, 1); f(-1); p.g.restore(); };
const FULL = [[0, 24, 1], [25, 19, 1], [48, 26], [70, 38], [84, 58], [96, 98], [110, 158], [122, 214], [129, 262, 1], [101, 268, 1], [92, 222], [80, 172], [67, 128, 1], [63, 176], [62, 214], [67, 262], [72, 312], [70, 366], [66, 420], [64, 478], [60, 548, 1], [27, 551, 1], [23, 486], [18, 416], [10, 350], [0, 312, 1]];
const SHORTY = [[0, 24, 1], [25, 19, 1], [48, 26], [70, 38], [86, 60], [99, 104], [106, 138, 1], [72, 150, 1], [65, 128, 1], [62, 176], [62, 214], [67, 262], [72, 312], [72, 372, 1], [16, 378, 1], [10, 350], [0, 312, 1]];
const suit = (half, body, dark, light, mark, hood) => Q => cut(272, 584, p => { p.g.translate(0, 28); hanger(p); const d = whole(half);
  if (hood) { p.fill(whole([[0, -4], [20, -1], [31, 11], [31, 30], [26, 42, 1], [0, 48, 1]]), dark, 1); p.fill(whole([[0, 5], [13, 8], [18, 17], [14, 28], [0, 32]]), '#071217', 0); }
  p.fill(d, body); p.inside(d, () => {
    p.fill(whole([[0, 10, 1], [150, 10, 1], [150, 300, 1], [112, 180], [84, 108], [54, 82], [24, 92], [0, 104, 1]]), dark, .9);                                                                 // shoulders and arms, for paddling
    p.fill(whole([[0, 176, 1], [22, 170], [44, 150], [90, 118, 1], [90, 330, 1], [52, 300], [40, 246], [20, 226], [0, 222, 1]]), light, .8); p.fill(whole([[0, 236, 1], [18, 240], [32, 262], [44, 312], [30, 348], [0, 330, 1]]), dark, .8);
    mirror(p, () => { const k = through([[25, 398, 1], [46, 388], [67, 396, 1], [68, 432], [63, 466, 1], [44, 474], [27, 464, 1], [24, 430]], true); p.fill(k, dark, .8); p.inside(k, () => { for (let y = 390; y < 480; y += 9) p.line(`M18 ${y}l8 5l8 -5l8 5l8 -5l8 5l8 -5l8 5`, 'rgba(255,255,255,.16)', 1.8); }); p.fill('M20 530H72V537H20Z', mark, 0); seam(p, 'M70 300C62 330 60 356 64 392', 'rgba(8,24,32,.4)'); seam(p, 'M63 474C62 500 60 520 59 546', 'rgba(8,24,32,.4)'); p.fill('M99 246L128 240L130 251L101 257Z', mark, 0); });
  });
  p.round(d, 132, 0, 556, .16); p.fill(whole([[0, 16, 1], [22, 13, 1], [25, 28, 1], [0, 36, 1]]), dark, .8);
  p.line('M-34 62C-14 74 14 74 40 58', '#0A181E', 5); p.line('M-34 62C-14 74 14 74 40 58', '#C9D3D6', 1.6); p.fill('M38 54L48 52L52 66L43 68Z', mark, .6);                                    // the chest zip and its tab
  p.logo(0, 128, 40, mark, dark, 0); }, Q);
const SUITS = [suit(FULL, '#1B4A58', '#0E2A34', '#24606F', FIRE), suit(FULL, '#2B8790', '#17404E', '#49A6A8', CREAM), suit(SHORTY, '#24363E', '#111E24', FIRE, SUN), suit(FULL, '#2A3A42', '#14222A', '#3B525C', SUN, true)];
const COAT = [[0, 34, 1], [34, 24, 1], [62, 32], [88, 46], [104, 70], [120, 118], [138, 178], [152, 232], [160, 276, 1], [118, 286, 1], [108, 238], [96, 192], [84, 160, 1], [87, 220], [90, 290], [92, 366, 1], [60, 374], [0, 377, 1]];
const jacket = (body, dark, light, trim, mark) => Q => cut(336, 408, p => { p.g.translate(0, 28); hanger(p); const d = whole(COAT);
  p.fill(whole([[0, -1], [27, 3], [45, 17], [49, 40], [42, 58, 1], [0, 68, 1]]), dark, 1);                                                                                                       // the hood, and the dark in it
  p.fill(d, body); p.inside(d, () => {                                                                                                                                                             // the yoke is a range, sheet on sheet
    p.fill('M-170 0H170V196L140 214L112 170L88 196L58 142L30 178L4 148L-24 186L-54 140L-82 188L-110 160L-140 212L-170 190Z', light, .9); p.fill('M-170 0H170V150L140 176L110 128L84 158L54 108L26 142L0 112L-28 148L-58 104L-86 152L-112 122L-140 172L-170 150Z', dark, .9);
    p.fill('M-100 350H100V380H-100Z', dark, .8); mirror(p, () => { p.fill('M112 254L166 244L168 290L116 296Z', dark, .8); p.line('M126 268L150 263', trim, 5); p.fill('M32 268L78 262L80 276L34 283Z', dark, .9); p.line('M36 283L78 277', trim, 2.4); seam(p, 'M84 160C70 120 66 90 70 40', 'rgba(8,18,40,.32)'); });
  });
  p.round(d, 164, 0, 380, .17); p.fill('M-26 40C-28 22 -16 11 0 11C16 11 28 22 26 40C24 56 12 64 0 68C-12 64 -24 56 -26 40Z', '#10182C', .4); p.fill('M-34 40C-30 59 -14 70 0 76C14 70 30 59 34 40L41 53C36 74 16 88 0 92C-16 88 -36 74 -41 50Z', light, .9);
  p.fill('M-6 80H6V376H-6Z', dark, .8); p.line('M0 82V372', trim, 2.6); p.fill('M-3.500 118H3.500V138H-3.500Z', trim, .6); p.line('M-66 196L-34 188', trim, 3); p.fill('M-36 184h7v13h-7Z', trim, .4); p.logo(48, 212, 34, mark, dark, 0);
  p.at(-139, 222, .28, () => { p.fill('M-13 -17H13V17H-13Z', SNOW_, .9); p.fill('M-13 -17H13V-8H-13Z', FIRE, 0); p.line('M-7 0H7M-7 7H4', '#8794AD', 2); }); }, Q);      // (the lift pass on the sleeve)
const bibs = (body, dark, light, trim) => Q => cut(220, 470, p => { p.g.translate(0, 28); hanger(p); p.line('M-34 96L-44 34M34 96L44 34', trim, 9, .6); const d = whole([[0, 104, 1], [30, 98], [44, 92, 1], [52, 128], [64, 158], [78, 176, 1], [82, 230], [90, 320], [96, 432, 1], [36, 438, 1], [26, 340], [14, 270], [0, 246, 1]]);
  p.fill(d, body); p.inside(d, () => { p.fill('M-110 160H110V182H-110Z', dark, .8); mirror(p, () => { p.fill('M26 306L48 292L70 312L96 296V350L62 366L26 350Z', light, .8); p.fill('M20 402H110V440H20Z', dark, .8); p.line('M48 190L40 236', trim, 3); p.fill('M56 222L88 218L90 252L58 256Z', dark, .8); seam(p, 'M60 260C66 320 68 380 66 432', 'rgba(8,18,40,.3)'); }); p.line('M0 108V240', dark, 5); p.line('M0 108V240', trim, 1.8); });
  p.round(d, 100, 90, 442, .17); p.logo(-20, 134, 24, trim, dark, 0); }, Q);
const COATS = [jacket(BLUE, '#22386F', SKY, SNOW_, SNOW_), jacket(SUN, NIGHT, '#D98E22', CREAM, NIGHT), bibs(NIGHT, '#0E1529', BLUE, SUN), jacket(PINK, '#7E2347', '#FFB3C2', SNOW_, SNOW_), bibs('#E9EEF6', '#9DB0D0', SKY, FIRE)];

// ---- snowboards and skis, from above, with the steel edge and the bindings
const strap = (p, x, w, y, h, color, dark) => { p.fill(`M${x - w / 2} ${-h / 2 - y}C${x - w * .8} ${-h * .1} ${x - w * .8} ${h * .1} ${x - w / 2} ${h / 2 + y}H${x + w / 2}C${x + w * .4} ${h * .1} ${x + w * .4} ${-h * .1} ${x + w / 2} ${-h / 2 - y}Z`, color, 1); p.fill(`M${x - w * .5} ${h * .12}h${w * .8}v${h * .2}h${-w * .8}Z`, dark, .5); };
const binding = (p, y, turn, hw, base, strapColor, dark) => p.at(0, y, turn, () => { const w = hw * .98;
  p.fill(`M${-w * .95} -25C${-w * 1.06} -14 ${-w * 1.06} 14 ${-w * .95} 25H${w * .82}V-25Z`, base, 1.1); for (let x = -w * .82; x < w * .7; x += 8) p.line(`M${x} -17V17`, 'rgba(255,255,255,.13)', 2.4); p.dot(-w * .06, 0, 17, dark, .5); for (const [a, b] of [[-6, -6], [6, -6], [6, 6], [-6, 6]]) p.dot(-w * .06 + a, b, 2.3, '#C9D3E2');
  p.fill(`M${w * .7} -29C${w * 1.12} -26 ${w * 1.12} 26 ${w * .7} 29C${w * .88} 14 ${w * .88} -14 ${w * .7} -29Z`, strapColor, 1.2); strap(p, w * .34, 22, 3, 52, strapColor, dark); strap(p, -w * .6, 17, 3, 50, strapColor, dark); });
const DECK = {twin: [[0, 0], [.004, .3], [.016, .58], [.045, .85], [.1, .995], [.16, .985], [.32, .87], [.5, .825], [.68, .87], [.84, .985], [.9, .995], [.955, .85], [.984, .58], [.996, .3], [1, 0]],
  powder: [[0, 0], [.004, .28], [.018, .56], [.05, .83], [.115, 1], [.2, .985], [.38, .87], [.55, .81], [.72, .82], [.86, .85], [.95, .8], [.99, .68], [1, .56, 1], [.885, 0, 1]]};
const snowboard = (kind, L, hw, base, art, plate, straps, dark) => { const d = whole(DECK[kind].map(([y, x, c]) => [+(x * hw).toFixed(2), +(y * L).toFixed(2), c]));
  return Q => cut(hw * 2 + 14, L, p => { p.fill(d, base); p.inside(d, () => art(p, L, hw)); p.round(d, hw, 0, L, .22); p.inside(d, () => { p.line(d, '#C3CDDB', 5); p.line(d, 'rgba(255,255,255,.75)', 1.8); }); for (const y of [.31, .37, .6, .66]) for (const x of [-9, 9]) p.dot(x, L * y + (y < .5 ? -8 : 8) * 3.4, 2, 'rgba(10,20,40,.45)'); binding(p, L * .335, .2, hw, plate, straps, dark); binding(p, L * .655, -.2, hw, plate, straps, dark); }, Q); };
const SKI = [[0, 0], [.004, .26], [.014, .54], [.036, .84], [.075, 1], [.12, .985], [.24, .86], [.42, .735], [.55, .71], [.7, .75], [.86, .86], [.95, .91], [.985, .86], [1, .68, 1], [1, 0, 1]];
const skis = (L, w, base, art, plate, trim, poles) => { const hw = w / 2, gap = 7, d = whole(SKI.map(([y, x, c]) => [+(x * hw).toFixed(2), +(y * L).toFixed(2), c])), P = poles ? 44 : 0, wide = w * 2 + gap * 2;
  return Q => cut(wide + 2 * P, L, p => {
    if (poles) for (const s of [-1, 1]) p.at(s * (wide / 2 + 20), L * .16, s * .02, () => { const H = L * .8; p.line(`M0 40V${H}`, trim, 5.5, .8); p.line(`M0 ${H * .3}V${H * .5}`, plate, 5.5); p.fill('M-7 0C-9 14 -8 40 -5 48H5C8 40 9 14 7 0C4 -5 -4 -5 -7 0Z', plate, 1); p.line('M-3 5C-22 14 -20 48 -4 40', plate, 4); p.fill(`M-17 ${H - 34}C-8 ${H - 42} 8 ${H - 42} 17 ${H - 34}C8 ${H - 28} -8 ${H - 28} -17 ${H - 34}Z`, plate, .8); p.fill(`M-3 ${H - 4}H3L0 ${H + 16}Z`, '#8C9BA0', 0); });
    for (const s of [-1, 1]) p.at(s * (hw + gap), 0, 0, () => { p.fill(d, base); p.inside(d, () => p.at(-s * (hw + gap), 0, 0, () => art(p, L, w + gap, s))); p.round(d, hw, 0, L, .24); p.inside(d, () => { p.line(d, '#C3CDDB', 4); p.line(d, 'rgba(255,255,255,.75)', 1.5); });
      // toe and heel, the plate between them, and the brake's two arms beside the heel
      const y = L * .545, b = hw * .62; p.line(`M${-hw - 1} ${y + 46}L${-hw * .5} ${y + 18}M${hw + 1} ${y + 46}L${hw * .5} ${y + 18}`, '#59647A', 4, .5); p.fill(`M${-b * .85} ${y - 58}H${b * .85}V${y + 62}H${-b * .85}Z`, '#2A3452', .8);
      p.fill(`M${-b * .7} ${y - 78}Q0 ${y - 90} ${b * .7} ${y - 78}L${b * 1.12} ${y - 44}L${b * .62} ${y - 50}H${-b * .62}L${-b * 1.12} ${y - 44}Z`, plate, 1.1); p.fill(`M${-b * .4} ${y - 78}H${b * .4}V${y - 66}H${-b * .4}Z`, trim, .4); p.fill(`M${-b * .5} ${y - 38}H${b * .5}V${y - 26}H${-b * .5}Z`, '#8F9CB6', 0);
      p.fill(`M${-b} ${y + 20}Q0 ${y + 10} ${b} ${y + 20}L${b * .86} ${y + 66}Q0 ${y + 78} ${-b * .86} ${y + 66}Z`, plate, 1.1); p.fill(`M${-b * .45} ${y + 40}H${b * .45}V${y + 60}Q0 ${y + 66} ${-b * .45} ${y + 60}Z`, trim, .5); });
  }, Q); };
const SNOW = [
  snowboard('twin', 540, 68, SKY, (p, L, hw) => {                            // a range under a pale moon
    p.dot(hw * .28, L * .13, 20, SNOW_, .7); p.fill(ridge(hw, L, [[-1.1, L * .3], [-.55, L * .19], [-.2, L * .27], [.25, L * .17], [.7, L * .26], [1.1, L * .21]]), '#7BA3E0', .9); p.fill(ridge(hw, L, [[-1.1, L * .42], [-.6, L * .47], [-.1, L * .39], [.45, L * .48], [1.1, L * .41]]), BLUE, .9); p.fill(ridge(hw, L, [[-1.1, L * .56], [-.5, L * .5], [.1, L * .57], [.6, L * .5], [1.1, L * .55]]), '#2A4688', .9); p.fill(ridge(hw, L, [[-1.1, L * .77], [-.4, L * .72], [.2, L * .79], [.7, L * .73], [1.1, L * .77]]), NIGHT, .9); p.logo(0, L * .885, 44, SNOW_, NIGHT, 0);
  }, '#1B2440', FIRE, '#8E3E10'),
  skis(640, 46, PINK, (p, L, hw) => { p.fill(`M${-hw} 0H${hw}V${L * .14}L0 ${L * .2}L${-hw} ${L * .14}Z`, SNOW_, .7); p.fill(`M${-hw} ${L * .15}L0 ${L * .21}L${hw} ${L * .15}V${L * .185}L0 ${L * .245}L${-hw} ${L * .185}Z`, NIGHT, .7); p.fill(ridge(hw, L, [[-1.1, L * .82], [-.6, L * .76], [-.2, L * .83], [.2, L * .83], [.6, L * .76], [1.1, L * .82]]), '#A92F57', .8); p.fill(ridge(hw, L, [[-1.1, L * .89], [-.5, L * .85], [0, L * .92], [.5, L * .85], [1.1, L * .89]]), NIGHT, .8); }, '#1B2440', SNOW_, false),
  snowboard('powder', 570, 74, SUN, (p, L, hw) => {                          // a powder board: the lines of a map
    const hill = (x, y, k, a) => through([[0, -66], [40, -34], [47, 12], [24, 50], [-14, 58], [-46, 26], [-40, -30]].map(([u, v]) => [x + (u * Math.cos(a) - v * Math.sin(a)) * k, y + (u * Math.sin(a) + v * Math.cos(a)) * k]), true);
    p.fill(hill(hw * .12, L * .16, 1.25, .3), '#F0A530', .8); p.fill(hill(-hw * .2, L * .5, 1.2, 2.2), '#F0A530', .8); for (const [x, y, a] of [[.12, .16, .3], [-.2, .5, 2.2], [.5, .74, 1]]) for (let k = .18; k < 2.1; k += .19) p.line(hill(hw * x, L * y, k, a), 'rgba(120,66,6,.5)', 2); p.fill(`M${hw * .12 - 13} ${L * .165 + 11}L${hw * .12} ${L * .165 - 13}L${hw * .12 + 13} ${L * .165 + 11}Z`, NIGHT, .6); p.fill(`M${-hw} ${L * .84}H${hw}V${L}H${-hw}Z`, NIGHT, .8); p.fill(`M${-hw} ${L * .815}H${hw}V${L * .828}H${-hw}Z`, NIGHT, 0);
  }, NIGHT, SNOW_, '#8895AF'),
  skis(620, 42, SNOW_, (p, L, hw) => { for (const [y, c] of [[.05, FIRE], [.09, SUN], [.13, TEAL], [.17, NIGHT]]) p.fill(`M${-hw} ${L * (y + .05)}L${hw} ${L * y}V${L * (y + .028)}L${-hw} ${L * (y + .078)}Z`, c, .6); p.fill(`M${-hw} ${L * .8}L${hw} ${L * .75}V${L}H${-hw}Z`, NIGHT, .8); p.fill(`M${-hw} ${L * .77}L${hw} ${L * .72}V${L * .736}L${-hw} ${L * .786}Z`, FIRE, .6); }, NIGHT, FIRE, true),
  snowboard('twin', 520, 70, '#1D2A4E', (p, L, hw) => {                      // night, and a big flake
    const flake = (x, y, r, c, w) => p.at(x, y, .2, () => { for (let i = 0; i < 6; i++) p.at(0, 0, i * Math.PI / 3, () => p.line(`M0 0V${-r}M0 ${-r * .55}L${r * .28} ${-r * .82}M0 ${-r * .55}L${-r * .28} ${-r * .82}`, c, w, .5)); }); flake(0, L * .165, 40, SNOW_, 6); flake(0, L * .5, 26, PINK, 5); flake(0, L * .845, 40, SNOW_, 6); for (const [x, y, r] of [[-.6, .07, 3], [.62, .1, 4], [-.62, .25, 4], [.55, .27, 3], [-.45, .46, 3], [.5, .54, 4], [-.5, .75, 4], [.6, .77, 3], [-.62, .92, 3], [.5, .94, 4]]) p.dot(x * hw, y * L, r, SKY);
  }, PINK, '#F3F6FB', '#A3375A'),
  skis(660, 56, BLUE, (p, L, hw) => {                                        // the powder pair: one picture over both
    p.fill(`M${-hw} 0H${hw}V${L * .3}H${-hw}Z`, SUN, 0); p.dot(hw * .06, L * .1, 26, CREAM, .7); p.fill(ridge(hw, L, [[-1.1, L * .2], [-.62, L * .125], [-.3, L * .18], [.1, L * .13], [.55, L * .2], [1.1, L * .14]]), SNOW_, .9); p.fill(ridge(hw, L, [[-1.1, L * .27], [-.6, L * .2], [-.2, L * .26], [.3, L * .2], [.7, L * .27], [1.1, L * .22]]), SKY, .9); p.fill(ridge(hw, L, [[-1.1, L * .32], [-.5, L * .29], [0, L * .34], [.5, L * .28], [1.1, L * .33]]), BLUE, .9); p.fill(ridge(hw, L, [[-1.1, L * .8], [-.55, L * .75], [-.05, L * .81], [.5, L * .74], [1.1, L * .8]]), '#2A4688', .9); p.fill(ridge(hw, L, [[-1.1, L * .88], [-.5, L * .84], [.05, L * .9], [.55, L * .85], [1.1, L * .89]]), NIGHT, .9); p.logo(-hw * .5, L * .385, 27, SNOW_, BLUE); p.logo(hw * .5, L * .385, 27, SNOW_, BLUE);
  }, NIGHT, FIRE, false),
];
export const THINGS = [...SURF, ...SUITS, ...SNOW, ...COATS];
export async function gear(canvas, breath) {
  const g = canvas.getContext('2d'), Q = Math.min(2, Math.max(1.4, canvas.width / 900)), made = async list => { const all = []; for (const f of list) { await breath(); const it = f(Q); all.push(it); await breath(); g.drawImage(it.big, 0, 0, 4, 4); g.drawImage(it.small, 0, 0, 4, 4); } return all; };      // (points a unit: enough for the two that are shown large; each is drawn once unseen, or the chip fetches it in the middle of the way)
  const low = [await made(SURF), await made(SNOW)], high = [await made(SUITS), await made(COATS)]; g.imageSmoothingQuality = 'high';
  let drawn = '';
  const PICKED = [[30, 0], [33, 5]], ease = t => { t = Math.max(0, Math.min(1, t)); return t * t * (3 - 2 * t); };      // (which place in the front row, and what stands there: the everyday board and the powder skis)
  const DZ = .5, N = 58, SIZE = 1 / 640;                                   // a sheet of 640 is one high; the racks' things stand half a step apart
  // `run` 0..1: from far off to standing still; `pick` 0..1: the two that step out, and where to (x, y and how tall, in pixels)
  return ({W, H, k, run, pick, picks, narrow, time, still, clear = 0, light = true}) => {      // `clear`: how far the racks have stepped back from the two that were picked
    const as = [W, H, k, run, pick, clear, picks.flat().map(Math.round)].join(); if (as === drawn) return; drawn = as;      // standing still costs nothing
    g.setTransform(k, 0, 0, k, 0, 0); g.clearRect(0, 0, W, H);
    const F = H * (narrow ? .66 : .92), eye = H * .5, wide = (narrow ? .47 : 1.18) * (1 + clear * .5), gone = 1 - Math.pow(1 - run, 3.2), z0 = 30 - 43.3 * gone, fast = Math.pow(1 - run, 2.2) * Math.min(1, run * 6), at = (x, y, z) => [W / 2 + x / z * F, eye - y / z * F];
    const rows = narrow ? [wide] : [wide, wide + 1.05], paint = (img, x, y, h, turn, alpha) => { const s = h / img.tall, w = img.wide * s, t = img.high * s; g.globalAlpha = alpha; g.translate(x, y); if (turn) g.rotate(turn); g.drawImage(h * k > img.small.height * 1.1 ? img.big : img.small, -w / 2, -img.M * s, w, t); g.setTransform(k, 0, 0, k, 0, 0); };
    // the rails the suits and jackets hang on, and the floor's edge the boards stand on
    for (const s of [-1, 1]) for (const x of rows) { const near = Math.max(.7, z0), far = Math.min(26, z0 + N * DZ); if (far <= near) continue; for (const [y, t] of [[1.02, .022], [-.74, .035]]) { const a = at(s * x, y, near), b = at(s * x, y - t, near), c = at(s * x, y - t, far), d = at(s * x, y, far); g.globalAlpha = Math.min(1, run * 8) * (1 - clear); g.fillStyle = '#B9C6C8'; g.beginPath(); g.moveTo(...a); g.lineTo(...b); g.lineTo(...c); g.lineTo(...d); g.fill(); } }
    if (clear < 1) for (let n = N - 1; n >= 0; n--) for (let r = rows.length - 1; r >= 0; r--) for (const s of [-1, 1]) {
      const z = z0 + n * DZ + r * DZ * .5; if (z < .82 || z > 15) continue;
      const set = s > 0 ? 1 : 0, fade = Math.min(1, (15 - z) / 7, (z - .82) / .3) * (1 - clear), x = s * rows[r], i = n * 7 + r * 3 + (s > 0 ? 2 : 0);
      const top = high[set][i % high[set].length], sway = still ? 0 : (Math.sin(n * 1.7 + r) * .02 + fast * .28 * s), [hx, hy] = at(x, 1.05, z); paint(top, hx, hy, top.tall * SIZE * .86 / z * F, sway, fade);
      if (pick > .1 && !r && n === PICKED[set][0]) continue;
      const img = low[set][i % low[set].length], [bx, by] = at(x + s * .04, -.72 + img.tall * SIZE * .98, z); paint(img, bx, by, img.tall * SIZE * .98 / z * F, 0, fade);
    }
    // light in the middle, where the words stand (the store's picture has its own)
    if (light) { const rx = narrow ? W * .62 : Math.max(W * .34, H * .42), ry = narrow ? H * .17 : rx, glow = g.createRadialGradient(0, 0, 0, 0, 0, rx); glow.addColorStop(0, 'rgba(242,245,245,1)'); glow.addColorStop(.62, 'rgba(242,245,245,.9)'); glow.addColorStop(1, 'rgba(242,245,245,0)'); g.globalAlpha = 1; g.fillStyle = glow; g.translate(W / 2, H * (narrow ? .47 : .42)); g.scale(1, ry / rx); g.fillRect(-rx, -rx, 2 * rx, 2 * rx); g.setTransform(k, 0, 0, k, 0, 0); }
    // The two that were picked are the very ones that stand in the rack (PICKED): each is drawn out into the aisle, tilts, and
    // goes to its place beside the phones. The gap it leaves stays.
    if (pick > 0) for (const s of [-1, 1]) {
      const [n, i] = PICKED[s > 0 ? 1 : 0], to = picks[s > 0 ? 1 : 0], img = low[s > 0 ? 1 : 0][i], a = ease(pick / .42), b = ease((pick - .3) / .7), z = (z0 + n * DZ) * (1 - .16 * a), [fx, fy] = at((s * rows[0] + s * .04) * (1 - .34 * a), -.72 + img.tall * SIZE * .98 + .07 * a, z), fh = img.tall * SIZE * .98 / z * F, m = (u, v) => u + (v - u) * b;
      paint(img, m(fx, to[0]), m(fy, to[1]) - Math.sin(b * Math.PI) * H * .05, m(fh, to[2]), s * (.07 * a + .06 * b), Math.min(1, pick * 9));      // (it stood in the light of the middle: it comes out of that too)
    }
    g.globalAlpha = 1;
  };
}
