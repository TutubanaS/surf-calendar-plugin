/* The stage beside "What to take": a board or a pair of skis on the day it was made for, or on the day at hand.
   Nothing here is a film. The surf side is a wave that stands still while its water runs through it, as a surfer sees it, and
   the board on it is moved by its weight, the slope under it, the water's drag and the grip of its rail; what throws a rider
   off is the wind's chop, the size or too little push, by the numbers gear.js ranks the board on. The ski side is a slope
   that runs towards the eye, with snow as deep and as firm as the day's. Drawn with WebGL2; loaded when a row is first opened.

     RIDE.can()                              whether this browser can draw it
     RIDE.open(element, {sport, name, facts, trouble, cause, still, play})     show it in there, or change what is shown (still: only the picture after so many seconds; play: the reader rides it, see `helm`)
     RIDE.rides({sport, name, facts})        whether there is anything to ride on such a day
     RIDE.steer(degrees)                     how far the phone is tilted to the right; RIDE.say is called some eight times a second with {m, down, how, left}: metres, fallen, by what, seconds since a hand moved
     RIDE.calm = true                        thirty pictures a second, for a phone that is hot
     RIDE.warm({sport, name, facts})         make everything ready for the first ride, out of sight
     RIDE.close()                            stop, and leave the element
   facts: the numbers of gear.js (size, period, onshore, cross, offshore / fresh, depth, temp, gust, rain)
   trouble: what goes wrong, null for nothing: 'weak' (the wave leaves it behind), 'wild' (it throws the rider off), 'empty' (nobody out)
   cause: the numbers behind it with a sign for too much or too little ('onshore+', 'depth-'): the fall is one of those that belong to them (WET, WHITE) */
window.RIDE = (() => {
  const {sin, cos, sqrt, abs, min, max, exp, PI, atan2, asin, acos, floor, random, hypot} = Math, G = 9.81;
  const clamp = (x, a = 0, b = 1) => min(b, max(a, x)), mix = (a, b, t) => a + (b - a) * t, step3 = (a, b, x) => { const t = clamp((x - a) / (b - a)); return t * t * (3 - 2 * t); };
  const add = (a, b, k = 1) => [a[0] + b[0] * k, a[1] + b[1] * k, a[2] + b[2] * k], sub = (a, b) => [a[0] - b[0], a[1] - b[1], a[2] - b[2]], mul = (a, k) => [a[0] * k, a[1] * k, a[2] * k];
  const dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2], cross = (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
  const len = a => hypot(a[0], a[1], a[2]), norm = a => mul(a, 1 / (len(a) || 1)), lerp = (a, b, t) => [mix(a[0], b[0], t), mix(a[1], b[1], t), mix(a[2], b[2], t)];
  const near = (dt, rate) => 1 - exp(-dt * rate), rnd = (a, b) => a + (b - a) * random();
  const rgb = h => [1, 3, 5].map(i => Math.pow(parseInt(h.slice(i, i + 2), 16) / 255, 2.2));
  // turns v about the unit axis k
  const spin = (v, k, a) => { const c = cos(a), s = sin(a), d = dot(k, v) * (1 - c), x = cross(k, v); return [v[0] * c + x[0] * s + k[0] * d, v[1] * c + x[1] * s + k[1] * d, v[2] * c + x[2] * s + k[2] * d]; };

  /* ---- what is ridden: length, width and thickness in metres, how far nose and tail come up, how quickly it turns, how it is painted;
     slip: how far its tail slides out in a turn, and loose: how long that swings on; keep: how well it runs on where the wave gives little;
     snap: how sudden its turns are; pump: how much the rider works it for speed, up and down with the legs ---- */
  const BOARDS = {
    'Gun': {l: 2.9, w: .47, t: .075, tail: 'pin', nose: .5, rock: .2, turn: 1.3, foot: -.62, line: .22, beat: 6.4, slip: .03, keep: .5, paint: ['#F4EBDB', '#E5522C', '#16323D'], fins: 3},
    'Step-up': {l: 2.06, w: .47, t: .063, tail: 'pin', nose: .5, rock: .17, turn: 2.2, foot: -.62, line: .34, beat: 4.6, slip: .05, keep: .6, snap: .12, pump: .6, paint: ['#F3EFE6', '#2F6FB0', '#FF7A2B'], fins: 3},
    'Shortboard': {l: 1.85, w: .48, t: .06, tail: 'squash', nose: .5, rock: .15, turn: 3.3, foot: -.62, line: .5, beat: 2.9, slip: .1, keep: .5, snap: .3, pump: 1, paint: ['#F6F1E7', '#FF7A2B', '#14606A'], fins: 3},
    'Fish': {l: 1.73, w: .55, t: .064, tail: 'swallow', nose: .74, rock: .09, turn: 2.6, foot: -.56, line: .42, beat: 3.5, slip: .34, loose: 1, keep: 1.5, pump: .85, paint: ['#F2C14B', '#14606A', '#F6F1E7'], fins: 2},
    'Groveller': {l: 1.75, w: .54, t: .066, tail: 'squash', nose: .78, rock: .09, turn: 3, foot: -.57, line: .42, beat: 3, slip: .17, loose: .4, keep: 1.7, snap: .12, pump: .9, paint: ['#EDF3EC', '#5FB3A1', '#FF7A2B'], fins: 3},
    'Longboard': {l: 2.78, w: .58, t: .078, tail: 'round', nose: .9, rock: .1, turn: 1, foot: -.72, line: .12, beat: 7.5, walk: 1, slip: .02, keep: 1.5, paint: ['#E9C98D', '#B5532A', '#F6EBD3'], fins: 1},
    'Mid-length': {l: 2.26, w: .55, t: .07, tail: 'round', nose: .8, rock: .1, turn: 1.6, foot: -.62, line: .28, beat: 5, slip: .06, keep: 1.2, pump: .5, paint: ['#F6F1E7', '#1F8A86', '#F2C14B'], fins: 3},
    'SUP, or a swim': {l: 3.2, w: .8, t: .12, tail: 'round', nose: .9, rock: .1, turn: .8, foot: -.2, line: 0, beat: 8, paddle: 1, slip: .02, keep: 1, paint: ['#EAF3F4', '#3A8FB7', '#FF7A2B'], fins: 1}
  };

  /* ---- the wave: how it is cut, from the flat water in front (first) over the face and the lip to the back (last), in wave heights;
     one line for each stage of breaking. z runs towards the beach, y up. ---- */
  const HOLLOW = [
    [0, [[6, 0], [3.4, 0], [2.3, .03], [1.6, .12], [1.05, .3], [.6, .55], [.2, .78], [-.25, .88], [-.8, .82], [-1.6, .58], [-2.8, .26], [-4.4, .06], [-7, 0]]],
    [.38, [[6, 0], [2.7, 0], [1.6, 0], [1, .07], [.6, .24], [.32, .5], [.12, .77], [-.12, .97], [-.55, .98], [-1.4, .72], [-2.7, .32], [-4.4, .07], [-7, 0]]],
    [.62, [[6, 0], [2.4, 0], [1.35, -.02], [.78, .03], [.36, .16], [.1, .42], [.02, .74], [.12, 1], [-.32, 1.05], [-1.3, .78], [-2.7, .34], [-4.4, .07], [-7, 0]]],
    [.82, [[6, 0], [2.4, 0], [1.5, -.02], [.88, 0], [.3, .08], [-.08, .4], [.04, .8], [.62, .8], [.16, 1.05], [-1.2, .8], [-2.7, .34], [-4.4, .07], [-7, 0]]],
    [1, [[6, 0], [2.5, 0], [1.75, -.01], [1.1, 0], [.32, .04], [-.1, .4], [.2, .8], [1.08, .28], [.55, .93], [-1.05, .8], [-2.7, .34], [-4.4, .07], [-7, 0]]],
    [1.22, [[6, 0], [3, 0], [2.3, .02], [1.9, .1], [1.62, .3], [1.4, .5], [1.1, .62], [.75, .68], [.3, .74], [-1, .68], [-2.6, .3], [-4.4, .07], [-7, 0]]],
    [2.4, [[6, 0], [3.4, 0], [2.7, .02], [2.3, .08], [2.02, .22], [1.75, .36], [1.4, .44], [.95, .46], [.3, .46], [-1, .36], [-2.6, .17], [-4.4, .05], [-7, 0]]]];
  // a wave without power only crumbles from its top
  const SOFT = [
    [0, HOLLOW[0][1]],
    [.4, [[6, 0], [3, 0], [1.95, .02], [1.3, .11], [.84, .3], [.48, .54], [.18, .78], [-.15, .92], [-.6, .92], [-1.5, .66], [-2.8, .3], [-4.4, .07], [-7, 0]]],
    [.75, [[6, 0], [3, 0], [1.9, .02], [1.25, .11], [.82, .29], [.55, .52], [.36, .74], [.08, .9], [-.5, .92], [-1.5, .67], [-2.8, .3], [-4.4, .07], [-7, 0]]],
    [1.1, [[6, 0], [3, 0], [2, .02], [1.4, .1], [1.1, .28], [.92, .5], [.66, .67], [.25, .77], [-.45, .78], [-1.5, .6], [-2.8, .28], [-4.4, .07], [-7, 0]]],
    [2.4, HOLLOW[6][1]]];
  const NS = 96, NB = 48, BMAX = 2.4;
  const curve = (pts, u) => { const n = pts.length - 1, x = clamp(u) * n, i = min(n - 1, floor(x)), f = x - i, p = k => pts[clamp(k, 0, n)]; const [a, b, c, d] = [p(i - 1), p(i), p(i + 1), p(i + 2)];
    return [0, 1].map(k => .5 * (2 * b[k] + (c[k] - a[k]) * f + (2 * a[k] - 5 * b[k] + 4 * c[k] - d[k]) * f * f + (3 * b[k] - a[k] - 3 * c[k] + d[k]) * f * f * f)); };
  const TABLE = (() => {
    const out = new Float32Array(NS * NB * 4);
    [HOLLOW, SOFT].forEach((keys, w) => { for (let j = 0; j < NB; j++) { const b = j / (NB - 1) * BMAX; let k = 0; while (k < keys.length - 2 && keys[k + 1][0] < b) k++;
      const t = clamp((b - keys[k][0]) / (keys[k + 1][0] - keys[k][0])), pts = keys[k][1].map((p, i) => [mix(p[0], keys[k + 1][1][i][0], t), mix(p[1], keys[k + 1][1][i][1], t)]);
      for (let i = 0; i < NS; i++) { const p = curve(pts, i / (NS - 1)); out[(j * NS + i) * 4 + w * 2] = p[0]; out[(j * NS + i) * 4 + w * 2 + 1] = p[1]; } } });
    return out;
  })();
  // how far along its own way the water is, in wave heights (measured on the steep face)
  const ARC = (() => { const a = new Float32Array(NS), row = floor(.4 / BMAX * (NB - 1)); for (let i = 1; i < NS; i++) { const o = (row * NS + i) * 4; a[i] = a[i - 1] + hypot(TABLE[o] - TABLE[o - 4], TABLE[o + 1] - TABLE[o - 3]); } return a; })();
  const look = (s, b, hollow) => { const x = clamp(s) * (NS - 1), y = clamp(b / BMAX) * (NB - 1), i = min(NS - 2, floor(x)), j = min(NB - 2, floor(y)), f = x - i, g = y - j, o = (j * NS + i) * 4;
    const v = k => { const at = n => mix(TABLE[n + 2 + k], TABLE[n + k], hollow); return mix(mix(at(o), at(o + 4), f), mix(at(o + NS * 4), at(o + NS * 4 + 4), f), g); }; return [v(0), v(1)]; };
  // the bumps the wind makes: [how many to the metre along the wave, and across, how they run, where they start, how high]
  const CHOP = [[1.9, .9, 2.1, 0, 1], [-1.2, 2.3, 2.6, 1.7, .8], [3.6, -1.5, 3.4, 4.1, .5], [2.2, 4.4, 4.2, 2.6, .38], [-5.1, 3.2, 5.3, .9, .26], [7.3, 2.1, 6.2, 5.2, .17]];

  // and the longer lumps a wind from the sea leaves in the face, in the same numbers
  const LUMP = [[.62, .5, .9, .4, 1], [-1.05, .85, 1.2, 2.2, .7], [1.5, -1.2, 1.7, 5, .45]];

  /* What the surfer's way of moving is made of, in one place: tools/rider-lab.html has a slider for each and copies them out again.
     twist, hips: how far shoulders and hips turn into a turn (radians); ahead: how early they are told of it (seconds more or less);
     arms: how much the arms change with a turn (0 not at all); lift, fore: how high they are held and how far to the front (degrees more or less); loose: how softly they hang on the shoulders (0 stiff, 1 slack);
     low: how deep the knees are bent; bend: how far the back is; stance: metres between the feet; heel: how far the back heel comes up; bumps: how much of the water's bumps the board takes over; turns: how long a turn lasts */
  const TUNE = {twist: .68, hips: .3, ahead: -.02, arms: .5, lift: 0, fore: 0, loose: .3, low: 0, bend: 1, stance: .66, heel: .4, bumps: 1, turns: 1.3};
  // the hand of whoever is testing: {speed, near, yaw, tilt, bare}. Empty on the page
  const hand = {};
  /* ---- The reader rides (`play` in what `open` is given). Where it goes comes from how far the phone is tilted (`steer`, in degrees, to the right is more), a finger drawn across the picture or the
     arrow keys. Nobody turns the moment they think of it: `at` comes after it as a body that has to lean first, on a spring that does not swing past, and skis and boards come after that by their own sums. ---- */
  const helm = {on: false, tilt: 0, zero: null, finger: null, keys: 0, at: 0, v: 0, told: 0, moved: 0, was: 0};
  const lean = dt => { const d = helm.tilt - (helm.zero || 0), a = min(1, max(0, abs(d) - 2) / 22), to = helm.finger != null ? helm.finger : helm.keys || (d < 0 ? -1 : 1) * Math.pow(a, 1.2), w = 5.2; dt = min(dt, .05); helm.v += (w * w * (to - helm.at) - 2 * w * helm.v) * dt; helm.at = clamp(helm.at + helm.v * dt, -1, 1); };
  const SEA = {pace: 1, lift: .74, pump: 2.4, kick: 1.05, charge: .28, harder: .0006}, SET = .8, DROP = 2.5;      // when the hands go down for the pop-up, and when the board is down the drop: the rider is up by then, and the first turn waits for it

  const HULL = 24;      // points along a board where its width is known to the water

  /* ---- shaders ---- */
  const NOISE = `
float h1(vec2 p){ vec3 q = fract(vec3(p.xyx) * .1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
vec2 h2(vec2 p){ vec3 q = fract(vec3(p.xyx) * vec3(.1031, .1030, .0973)); q += dot(q, q.yzx + 33.33); return fract((q.xx + q.yz) * q.zy); }
float vn(vec2 p){ vec2 i = floor(p), f = p - i; f = f * f * (3. - 2. * f); return mix(mix(h1(i), h1(i + vec2(1, 0)), f.x), mix(h1(i + vec2(0, 1)), h1(i + vec2(1, 1)), f.x), f.y); }
float fbm(vec2 p){ return vn(p) * .5 + vn(p * 2.03 + 7.1) * .27 + vn(p * 4.1 + 3.7) * .15 + vn(p * 8.3 + 1.3) * .08; }
// how far a point is from the edge between two bubbles
float web(vec2 p){ vec2 i = floor(p), f = p - i; float a = 9., b = 9.; for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) { vec2 g = vec2(x, y), o = g + h2(i + g) - f; float d = dot(o, o); if (d < a) { b = a; a = d; } else if (d < b) b = d; } return sqrt(b) - sqrt(a); }`;
  const LIGHT = `
uniform vec3 uSun, uSunC, uLow, uHigh; uniform float uGrey;
vec3 sky(vec3 d){ float h = max(d.y, 0.); vec3 c = mix(uLow, uHigh, 1. - exp(-h * 6.5)); float s = max(dot(d, uSun), 0.); return c + uSunC * (pow(s, 6.) * .16 + pow(s, 60.) * .3) * (1. - uGrey); }
vec3 tone(vec3 c){ c = max(mix(vec3(dot(c, vec3(.25, .6, .15))), c, 1.14), 0.) * 1.05; c = c / (1. + max(c - .75, 0.) * .55); return pow(max(c, 0.), vec3(1. / 2.2)); }`;
  /* The air: what is far takes the colour of the sky behind it, until sea and sky are one, and all of it glows where the sun stands. `air` is
     the sky with that glow, `haze` how much of it lies between the eye and a place: far, and `back` metres behind the wave or up the slope. */
  const AIR = `
vec3 air(vec3 d){ float h = max(d.y, 0.), low = exp(-h * 13.), s = max(dot(d, uSun), 0.), a = max(dot(normalize(d.xz + 1e-5), normalize(uSun.xz)), 0.); return sky(d) + uSunC * (low * (pow(a, 14.) * .12 + pow(a, 90.) * .1) + pow(s, 22.) * .13 + pow(s, 260.) * .7) * (1. - uGrey); }
float haze(float far, float back, float thick){ return 1. - exp(-pow(max(far - 9., 0.) * .0125 * thick + max(back, 0.) * .021 * thick, 1.3)); }
`;
  const HEAD = '#version 300 es\nprecision highp float; precision highp int;\n';
  const waves = (l, f) => l.map(([a, b, w, p, h]) => f(a, b, h, `p.x * ${a.toFixed(2)} + p.y * ${b.toFixed(2)} + uT * ${w.toFixed(2)} + ${p.toFixed(2)}`)).join(' + '), high = (a, b, h, q) => `${h.toFixed(2)} * sin(${q})`, steep = (a, b, h, q) => `vec2(${(a * h).toFixed(3)}, ${(b * h).toFixed(3)}) * cos(${q})`;
  // uM: how much the wind has broken the sea up (0 clean, 1 blown out); uRx, uCl: where the rider is, and how much of the wave is left whole there
  const WAVE = `
uniform sampler2D tW; uniform float uH, uHol, uPx, uLs, uT, uC, uA, uM, uL, uRx, uCl;
float part(float x){ float u = x / uLs, a = sin(u * 1.15 + uT * .32 + 1.) + .62 * sin(u * 2.35 - uT * .47), r = (x - uRx - .4) / (1.1 + .9 * uLs); return uM * smoothstep(.3, 1.15, a) * (1. - uCl * exp(-r * r)); }
// a surfer picks the smooth piece of a rough sea, and a board planes over the small bumps: the water under it is calmer than the rest
float ease(float x){ float r = (x - uRx - .4) / (1.8 + 1.2 * uLs); return 1. - .75 * uCl * exp(-r * r); }
float peel(float x){ float d = (x - uPx) / uLs, c = d > 0. ? .5 / (1. + .2 * d + .035 * d * d) : .5 - .8 * d; return c < 1.1 ? mix(c, 1.1, part(x)) : c; }
// how long a place has been broken (in lengths of the break), and what is left there: the white water rolls on for a while, sinks, falls behind and goes out
float gone(float x){ return max((uPx - x) / uLs - 1.5, 0.); }
float spent(float x){ return smoothstep(.3, 7.5, gone(x)); }
float lag(float x){ float u = gone(x); return uH * (.06 * u * u / (1. + .08 * u) + .16 * smoothstep(0., 2.5, u) * (sin(x * .8 / uLs + 1.) + .6 * sin(x * 1.9 / uLs))); }
float tall(float x){ float d = max((x - uPx) / uLs - 1.5, 0.) * .13, k = .6 + .5 * uH; return (1. - .86 * smoothstep(0., 5., gone(x)) - .11 * smoothstep(4., 9., gone(x))) * (.45 + .55 / (1. + d * d)) * (1. + .04 * sin(x * .9 / k) + .022 * sin(x * 2.1 / k + 1.) + uM * ease(x) * (.1 * sin(x * 1.5 / k + uT * .5) + .06 * sin(x * 3.7 / k - uT * .8))); }
float chop(vec2 p){ return ease(p.x) * (uA * (${waves(CHOP, high)}) + uL * (${waves(LUMP, high)})); }
vec2 chopD(vec2 p){ return mix(1., ease(p.x), .5) * (uA * (${waves(CHOP, steep)}) + uL * (${waves(LUMP, steep)})); }
// the waves that come after this one
float next(vec2 p){ float g = mix(25., 13., uM), b = -7. * uH - p.y, y = 0.; for (int i = 1; i < 6; i++) { float n = float(i), k = fract(n * .618), x = p.x + n * 37., d = b - g * n - g * .55 * sin(n * 5.1) - (3.6 * sin(x * .041 + n) + 1.5 * sin(x * .097 + n * 2.3) + .6 * sin(x * .23)) - uM * sin(x * .31 + n), runs = smoothstep(-.35, .75, sin(x * (.05 + .035 * k) + uT * .06) + .45 * sin(x * .117 - uT * .04)); y += exp(-pow(d / (d > 0. ? 2.6 + 2.6 * k : 1.9 + k), 2.)) * (.2 + .34 * k) * runs * (.85 + .2 * uM * sin(x * .3)); }
  float c = b + p.x * .42; y += .1 * smoothstep(3., 12., b) * (sin(c * .36 + 1.6 * sin(p.x * .06)) * .6 + sin(c * .83 - p.x * .3 + 2. * sin(p.x * .11)) * .4) * (.5 + .5 * sin(p.x * .07 + b * .05)); return y * smoothstep(.15, .5, uH); }
vec3 surf(float x, float s, float far){ vec4 t = texture(tW, vec2((s * ${NS - 1}. + .5) / ${NS}., (clamp(peel(x) / ${BMAX}, 0., 1.) * ${NB - 1}. + .5) / ${NB}.)); vec2 p = mix(t.zw, t.xy, uHol) * uH * tall(x); return vec3(x, p.y, p.x + far - lag(x)); }`;
  const VS_WATER = HEAD + NOISE + WAVE + `
layout(location = 0) in vec3 a; layout(location = 1) in float aArc; uniform mat4 uVP; uniform float uX, uShore; uniform sampler2D tB;
out vec3 vP, vN, vQ; out vec2 vW, vF; out float vB, vS, vR, vK;
void main(){
  float wide = max(-a.z - 20., 0.), x = uX + a.x * (1. + wide * .025), s = a.y; vec3 p = surf(x, s, a.z * (1. + wide * .0035));      // (far out it is wider and longer than the net it is made of: it has to reach the land)
  vec3 px = surf(x + .06, s, a.z) - surf(x - .06, s, a.z), ps = surf(x, min(1., s + .006), a.z) - surf(x, max(0., s - .006), a.z); bool lies = a.z != 0. || uH < .15; if (lies || dot(ps, ps) < 1e-9) ps = vec3(0, 0, -1); if (lies) px = vec3(1, 0, 0);
  vec3 n = normalize(mix(normalize(cross(px, ps)), vec3(0, 1, 0), smoothstep(4., 9., gone(x)))); vW = vec2(x, aArc * uH - a.z); vB = peel(x); vS = s;
  vec2 q = vec2(vW.x, vW.y - uC * uT); float calm = 1. - smoothstep(8., 40., abs(a.z)), white = smoothstep(1.02, 1.3, vB) * smoothstep(.16, .3, s) * smoothstep(.95, .7, s) * (1. - spent(x)); calm *= 1. - smoothstep(uShore - 4.5, uShore - .5, p.z);
  // where the lip has come down the water it hit is thrown up again: a white wall that keeps boiling, highest there and lower the further the wave has rolled on
  float k1 = 1. / (uH * .5 + .5), lump = .7 * vn(vec2(x * 1.7 * k1, s * 9. - uT * 1.9)) + .3 * vn(vec2(x * 3.1 * k1, s * 15. - uT * 2.3)), hit = exp(-pow((vB - 1.24) / (vB < 1.24 ? .13 : .4), 2.)) * smoothstep(.2, .32, s) * smoothstep(.66, .5, s) * (.4 + .6 * uHol), boil = pow(.55 * vn(vec2(x * 1.5 * k1 + uT * .7, uT * 2.3)) + .45 * vn(vec2(x * 2.4 * k1, uT * 3.1 + s * 4.)), 1.2);
  // (white water is measured along the ground and the height together: along the wave's own way it would be drawn out like chewing gum where the wave has come down)
  vF = vec2(p.x, p.y - p.z); float heap = mix(textureLod(tB, vec2(vF.x, vF.y - uC * uT) * .3 * k1 * 1.5, 5.).b, textureLod(tB, vec2(vF.x + .4 * uT, vF.y + 1.5 * uT) * .3 * k1 * 1.5, 5.).b, smoothstep(.62, .5, s));
  vK = (lump - .44) * white + hit * (boil - .2) * .8;
  p += n * (chop(q) * calm + white * uH * (.26 * (lump - .44) + .36 * (heap - .5))); p += vec3(0., 1., .35) * hit * boil * uH * .5;
  vR = 0.; if (a.z < 0.) { vec2 b = vec2(p.x, p.z); vR = next(b); n = normalize(vec3((next(b - vec2(.3, 0)) - next(b + vec2(.3, 0))) * uH / .6, 1., (next(b - vec2(0, .3)) - next(b + vec2(0, .3))) * uH / .6)); p.y += vR * uH; }
  vP = p; vN = n; vQ = normalize(ps); gl_Position = uVP * vec4(p, 1.);
}`;
  const FS_WATER = HEAD + NOISE + LIGHT + AIR + WAVE + `
in vec3 vP, vN, vQ; in vec2 vW, vF; in float vB, vS, vR, vK; uniform vec3 uEye, uB0, uB1, uB2, uDeep, uMid, uThin; uniform float uWind, uGone, uDry, uLen, uNotch; uniform vec3 uO, uF, uB; uniform vec2 uHull[${HULL}]; uniform sampler2D tR, tF, tB; out vec4 o;
float seg(vec3 p, vec3 a, vec3 b){ vec3 d = b - a; return length(p - a - d * clamp(dot(p - a, d) / dot(d, d), 0., 1.)); }
// what is left of the light after so many metres of water: red goes first, then blue, green stays longest
vec3 left_(float m){ return exp(-m * vec3(2.3, .62, .74)); }
// how many metres of water the light has come through at a height on the face (0 the foot, 1 the crest)
float deep_(float y){ float k = 1. - clamp(y, 0., 1.); return uH * (.05 + 1.5 * k * sqrt(k)); }
// how a small mirror of water spreads the sun: tight near by, wide where many ripples lie in one point (GGX)
float glint(vec3 n, vec3 V, float a){ vec3 h = normalize(uSun + V); float d = max(dot(n, h), 0.), k = d * d * (a * a - 1.) + 1.; return a * a / (3.1416 * k * k) * (.02 + .98 * pow(1. - max(dot(h, V), 0.), 5.)) * .25; }
void main(){
  // the board opens the water: what would run over it is pressed aside (the collar is that water)
  if (uDry > 0.) { vec3 d = vP - uO; float t = .5 - dot(d, uF) / uLen; if (t > .01 && t < .985) { float k = t * ${HULL - 1}., w = abs(dot(d, cross(uF, uB))); vec2 e = mix(uHull[int(k)], uHull[min(int(k) + 1, ${HULL - 1})], fract(k)); float h = dot(d, uB) - e.y; if (w < e.x - .008 && h > -.03 && h < .3 * uDry && t < 1. - uNotch * clamp(1. - w / e.x / .62, 0., 1.)) discard; } }
  // and the lip comes apart as it falls: strings and holes, more of them the nearer it is to the water
  if (vB > .7 && vB < 1.12 && uH > .3) { float k = smoothstep(.74, 1.04, vB) * smoothstep(.085, .015, abs(vS - .572)) * smoothstep(1.1, 1.03, vB) * smoothstep(.3, .65, uHol); if (k > .02) { vec2 t = vec2(vW.x * .55 - uT * .1, (vS - .57) * 2.4 - uT * .55); if (texture(tF, t).b * .55 + texture(tF, t * 2.7 + .4).b * .45 < k * .62) discard; } }
  vec3 V = normalize(uEye - vP), Q = normalize(vQ), N = normalize(vN), X = normalize(cross(Q, N)); float far = length(uEye - vP), y = clamp(vP.y / max(uH, .3), 0., 1.2), fine = exp(-far * .035), behind = -vP.z - 1.6 * uH, thick = 1. + .5 * uM + .35 * uGrey, veil = haze(far, behind, thick * (.7 + .75 * vn(vP.xz * vec2(.045, .08) + vec2(uT * .05, uT * .09)))); { float az = atan(-V.x, V.z); veil *= 1. - .42 * smoothstep(150., 45., far) * (smoothstep(.05, -.3, az) + smoothstep(.5, .8, az)); }      /* before the rocks the air is clearer, or they stand in it to the waist */ 
  if (dot(N, V) < 0. && vB > .55) N = -N;
  vec2 q = vec2(vW.x, vW.y - uC * uT), g = chopD(q) * exp(-far * .02 - max(behind, 0.) * .03);
  // small ripples in three sizes that run through each other; on the face the water draws them out into long lines
  float wall = (1. - smoothstep(4., 9., gone(vP.x))) * smoothstep(.17, .33, vS) * smoothstep(.68, .52, vS) * smoothstep(.12, .4, uH);
  vec4 r1 = texture(tR, q * .19 + uT * vec2(.013, .021)), r2 = texture(tR, mat2(.8, .6, -.6, .8) * q * .47 - uT * vec2(.031, .017)), r3 = texture(tR, mat2(.28, -.96, .96, .28) * q * 1.27 + uT * vec2(.05, -.06));
  float f0 = r1.b * .6 + r2.b * .4, rough = .5 + .75 * uWind + .5 * uM;
  g += ((r1.xy - .5) * .34 + (r2.xy - .5) * .32 + (r3.xy - .5) * .3 * fine) * rough * mix(1., .8, wall) * exp(-max(behind, 0.) * .022);
  float turn = smoothstep(.3, .7, vn(q * vec2(.42, .16) + 11.)), some = .35 + .95 * vn(q * vec2(.27, .3) + 5.), bent = .5 * vn(q * vec2(.3, .5)); vec4 l0 = mix(texture(tR, vec2(q.x * .5 + bent, q.y * .06)), texture(tR, vec2(q.x * .29 - bent, q.y * .09 + .4)), turn), l9 = mix(texture(tR, vec2(q.x * 1.3 + .3 + bent, q.y * .13)), texture(tR, vec2(q.x * .81 - bent, q.y * .17 + .2)), turn); l0 = mix(vec4(.5), l0, some); l9 = mix(vec4(.5), l9, some); g.x += ((l0.x - .5) * .32 + (l9.x - .5) * .3 * fine) * wall;      // (one scale of its own for the long lines: a scale that changes along the wave would tear the picture)
  float near_ = exp(-far * .09); vec4 r6 = texture(tR, mat2(.92, .39, -.39, .92) * q * vec2(2.6, mix(2.6, .8, wall)) + uT * vec2(-.07, .05)); g += (r6.xy - .5) * .34 * near_ * rough;
  vec3 n = normalize(N - X * g.x - Q * g.y);
  float up = clamp(N.y, 0., 1.), face = (1. - smoothstep(4., 9., gone(vP.x))) * smoothstep(.12, .3, vS) * smoothstep(.66, .52, vS) * smoothstep(.12, .4, uH), high = smoothstep(.3, 1., y);
  float fres = .02 + .98 * pow(1. - max(dot(n, V), 0.), 5.); vec3 R = reflect(-V, n); R.y = abs(R.y) + .22 * (1. - clamp(N.y, 0., 1.));
  // the light that comes through where the wave is thin
  float thin = face * high * (.45 + .55 * smoothstep(.2, .55, vB)) * (1. - .55 * uGrey) * (1. - .55 * uM) * smoothstep(.12, .5, uH);
  vec3 body = mix(uDeep, uMid, .25 + .6 * high * face + .15 * up); float met = deep_(y + (f0 - .5) * .07 + (l0.b - .5) * .06 + (r6.b - .5) * .04); vec3 pass = left_(met); body = mix(body, uThin * (.2 + .84 * pass), thin * clamp(pass.g * 1.25, 0., 1.));
  body *= 1. + ((f0 - .5) * .14 + (l0.b * .3 + l9.b * .3 + r6.b * .4 - .5) * .2 * wall) * (.6 + .4 * fine);
  vec3 c = body * (.62 + .38 * max(dot(n, uSun), 0.)) + body * max(0., dot(n, V)) * .16;
  // the sun stands behind the wave: it shines through the crest, and through every small ridge on it
  float through = pow(max(dot(uSun, -V), 0.), 3.) * high * face * (1. - uGrey) * (1. - .6 * uM); c += uThin * pass * uSunC * through * (.1 + .5 * pow(clamp(.5 - .5 * dot(uSun, n), 0., 1.), 3.) + .35 * max(r2.b * .5 + r1.b * .5 - .5, 0.));
  // the water before the wave is a mirror: the wave stands in it, dark at the foot, green where the sun comes through, white where it has broken, and only over its crest the sky
  vec3 seen = air(R); R = reflect(-V, normalize(mix(N, n, .35))); R.y = abs(R.y);      // (the wave in it is large and near: only the long ripples bend that)
  if (R.z < -.03 && vP.z > -1. * uH && vS < .4 && uH > .3) { vec3 t = surf(vP.x, .5, 0.); float go = max(vP.z - t.z, .02) / -R.z; float x = vP.x + clamp(R.x * go, -9., 9.); t = surf(x, .5, 0.); go = max(vP.z - t.z, .02) / -R.z; float h = (vP.y + R.y * go) / max(t.y, .1), b = peel(x), wh = smoothstep(.95, 1.2, b);
    wh *= 1. - spent(x); vec3 w = mix(mix(uDeep, uMid, .2 + .6 * clamp(h, 0., 1.)) * .8, uThin, left_(deep_(h)).g * .62 * (1. - .6 * uGrey) * (1. - .5 * uM)); w = mix(w, mix(uLow, vec3(1.), .5) * .8, wh * .6 * smoothstep(.1, .9, h)); seen = mix(seen, w, (1. - smoothstep(.62, 1.4, h)) * smoothstep(.42, .3, vS) * smoothstep(-.03, -.4, R.z)); }
  c = mix(c, seen, fres * (.95 - .2 * uWind));
  // ripples that lean to the sky are lighter than those that lean away: that is what makes the face look wet
  c *= 1. + clamp(n.y - N.y, -.3, .3) * (.6 + .75 * wall) * (.35 + .65 * fine);
  // light that the ripples gather draws thin bright lines in the clear part of the wave
  float net = smoothstep(.56, .8, r2.a * .5 + r3.a * .5) + .8 * smoothstep(.58, .82, r6.a * .6 + r2.a * .4) * near_; c += uThin * (.25 + .75 * pass) * net * thin * .16 * fine;
  float a_ = mix(.05, .2, 1. - exp(-far * .022)) + .06 * uWind; c += uSunC * min(glint(n, V, a_) * 2., 1.3) * (1. - uGrey);
  // the way of light on the sea under the sun: a sheen, and the glints of single ripples in it
  float way = pow(max(dot(normalize(-V.xz), normalize(uSun.xz)), 0.), 14.) * up * (1. - face) * (1. - uGrey); vec4 r4 = texture(tR, mat2(.6, .8, -.8, .6) * q * 2.7 + uT * vec2(.13, -.09)), r5 = texture(tR, q * 5.1 - uT * vec2(.12, .21));
  vec3 m = normalize(N - X * (g.x + (r4.x - .5) * .5 + (r5.x - .5) * .42) - Q * (g.y + (r4.y - .5) * .5 + (r5.y - .5) * .42)); float gl = max(dot(reflect(-uSun, m), V), 0.); c += uSunC * (way * .1 + (pow(gl, 260.) * 3.2 + pow(gl, 40.) * .16) * (1. - uGrey) * (.35 + .65 * fine));
  // foam: a net of bubbles that closes the more of it there is
  float torn_ = vn(q * vec2(.34, .42) + 21.) * .65 + vn(q * vec2(1.1, 1.3)) * .35, vA = vB + (torn_ - .5) * (.35 + .75 * uM) * smoothstep(.36, .16, vS);      // (the foot of the white water has no straight edge)
  float live = smoothstep(.12, .4, uH), white = smoothstep(.93, 1.2, vA) * smoothstep(.085, .27, vS) * smoothstep(.9, .62, vS), lip = smoothstep(.62, .85, vB) * smoothstep(.09 + .09 * smoothstep(.78, 1.02, vB), .0, abs(vS - .575)) * (1. - smoothstep(1., 1.2, vB)) * (1. + .5 * smoothstep(.8, 1., vB));
  float crumb = (1. - uHol) * smoothstep(.4, .75, vB) * smoothstep(.42 - .2 * smoothstep(.5, 1.1, vB), .54, vS) * smoothstep(.72, .6, vS);
  float life = 1. - smoothstep(.22, .9, spent(vP.x) + (torn_ - .5) * .75 * smoothstep(0., 1.5, gone(vP.x))), ahead = vP.z + lag(vP.x) - uH * tall(vP.x) * 1.15, apron = 1. - smoothstep(.2, 1., ahead / (.7 + 1.5 * uH) + (torn_ - .5) * 1.1);
  float back = smoothstep(.8, 1.2, vB) * smoothstep(.55, .7, vS) * (1. - .8 * smoothstep(-1., 9., vW.y - 6. * uH)) * (1. - smoothstep(6., 16., vW.y - 9. * uH)), front = smoothstep(.75, 1.3, vA) * smoothstep(.3, .1, vS) * apron; white *= life; front *= life; back *= life * (1. - .75 * smoothstep(0., 1., (vW.y - 5. * uH) / (5. + 3. * uH) + (torn_ - .5) * .9));
  float streak = face * (.1 + .64 * smoothstep(.35, .8, vB)) * smoothstep(.5, .78, texture(tF, vec2(q.x * .13, q.y * .045)).b * .65 + .35 * texture(tF, q * .29 + .3).b);
  crumb *= life; streak *= life; lip *= life;
  // and what is left of it lies about in rags for a while, the more of it the nearer to where the wave went
  float age = gone(vP.x), rags = smoothstep(.5, 3., age) * (1. - smoothstep(3.5, 13., age)) * smoothstep(.4, .72, torn_ + .12 * (1. - smoothstep(2., 9., age))) * smoothstep(-6. - 3. * uH, -1., vP.z + lag(vP.x)) * apron * .62;
  float caps = smoothstep(.45, 1., uWind) * smoothstep(.6, .85, fbm(q * vec2(.55, .8) + 3.)) * .8 * fine;
  // what the wind makes of it: a crest that crumbles all along, foam that runs down the face and lies about in front, and caps on every wave behind
  float torn = 0., spill = 0., old = 0., next_ = 0.;
  if (uM > .02) {
    if (vS > .46 && vS < .74) torn = uM * smoothstep(.46, .56, vS) * smoothstep(.74, .6, vS) * smoothstep(.36, .66, .6 * vn(vec2(q.x * .9, uT * .4)) + .4 * vn(q * 1.9 + uT * .5));
    if (vS > .17 && vS < .62) spill = uM * smoothstep(.17, .34, vS) * smoothstep(.62, .5, vS) * smoothstep(.5 - .1 * uM, .78, fbm(vec2(q.x * .85, q.y * .17 + 3.)) + .16 * high);
    if (face < .99 && fine > .02) old = uM * .62 * smoothstep(.5, .7, fbm(q * vec2(.33, .5) + 9.)) * (1. - face) * fine;
  }
  if (vR > .22) next_ = smoothstep(.22, .42, vR) * smoothstep(.62 - .34 * uM, .8 - .2 * uM, fbm(vec2(vP.x * .28, vP.z * .5 + uT * .2))) * (.15 + .85 * uM);
  float D = clamp(max(max(max(torn, spill * .8), max(old, next_)), max(max(white * 1.1, lip * (.5 + .4 * uHol)), max(max(crumb, back * .62), max(front * .72, max(rags, streak * .62))))), 0., 1.1) * live + caps * (1. - .6 * uM);
  // the foam itself: a thick white sheet that opens into holes, then a net, then loose strings, the less of it there is
  vec2 w0 = vec2(vF.x, vF.y - uC * uT), fq = w0 / (.62 + .2 * uH); fq += (vec2(r2.b, r1.b) - .5) * .09;
  vec4 l1 = texture(tF, fq * .21), l2 = texture(tF, mat2(.8, -.6, .6, .8) * fq * .57 + .3); float froth = .46 * l1.r + .22 * l1.g + .32 * l2.r, bub = .5 * l1.b + .3 * l2.b + .2 * l2.a;
  // white water: what lies behind the wave stays where it is, what rolls before it tumbles down its own front. Two sizes of the same heaps, lit from the sky and the sun, dark between them
  float D0 = D, roll = smoothstep(.64, .5, vS), k1 = .3 * 1.5 / (uH * .5 + .5); vec4 h1_ = vec4(.5), h2_ = vec4(.5); float over = 0.; vec2 lean = vec2(0.);
  if (D > .03) { vec2 a = w0 * k1, b = (vF + uT * vec2(.4, 1.5)) * k1; mat2 m = mat2(.8, .6, -.6, .8);
    h1_ = mix(texture(tB, a), texture(tB, b), roll); vec4 s2 = mix(texture(tB, m * a * 2.9 + .4), texture(tB, m * b * 2.9 + .4), roll); h2_ = s2; lean = (h1_.xy - .5) * 1.7 + (s2.xy - .5) * m * 1.3 * fine;
    over = mix(texture(tB, a + vec2(.012, .05)).b, texture(tB, b + vec2(.012, .05)).b, roll) - h1_.b; }
  float hh = h1_.b * .62 + h2_.b * .38, bulk = smoothstep(.5, .95, D);
  D = clamp(D + ((hh - .5) * .75 + (froth - .5) * .55) * smoothstep(.05, .5, D) * (1. - .45 * bulk), 0., 1.1);
  float solid = smoothstep(.66, 1.02, D + (h2_.b - .5) * .35), open_ = 1.02 - D * .98, foam = smoothstep(open_, open_ + .1 + .16 * D, froth * .8 + .2 * l2.g) * smoothstep(.06, .4, D); foam = max(foam * (.6 + .4 * smoothstep(.2, .7, D)), solid);
  // where foam lies the water under it is full of air: milky and light, further out than the foam itself
  float milk = smoothstep(.08, .95, D0) * (.55 + .45 * l1.b); c = mix(c, mix(uMid, uLow, .42) * (.62 + .3 * max(dot(N, uSun), 0.) + .12 * up), milk * .62 * (1. - .3 * uGrey));
  vec3 fn = normalize(N - (X * lean.x + Q * lean.y) * (.4 + .75 * bulk)); float cave = mix(1., smoothstep(.12, .78, h1_.a * .55 + h2_.a * .45), .35 + .5 * bulk);
  vec3 toS = normalize(uSun + vec3(0., .35, 0.)); float sunl = max(0., (dot(fn, toS) + .35) / 1.35) * (1. - .85 * smoothstep(-.02, .2, over) * bulk), skyl = .5 + .5 * fn.y;
  vec3 dim = mix(vec3(.27, .46, .56), vec3(.36, .45, .5), uGrey), snow = mix(dim, mix(vec3(.93, .97, 1.), uLow, .3) * mix(1., .84, uGrey), clamp((.18 + .5 * skyl + .22 * clamp(vK, -.6, .8)) * (.3 + .7 * cave) + .12, 0., 1.)) * .84 + uSunC * .34 * sunl * (.3 + .7 * cave);
  // light comes through the thin rims against the sun
  snow += uSunC * pow(max(dot(uSun, -V), 0.), 3.) * (1. - cave * .6) * .1 * (1. - uGrey); snow *= .97 + (bub - .5) * .22 * fine;
  c = mix(c, snow, clamp(foam, 0., 1.) * (.5 + .5 * exp(-far * .01)) * (.86 + .14 * D));
  // the board and the rider keep the light off the water under them
  float sh = exp(-pow(seg(vP, uB0, uB1), 2.) * 14.) * .55 + exp(-pow(seg(vP, .5 * (uB0 + uB1), uB2), 2.) * 5.) * .24; c *= 1. - sh * (1. - uGone) * (1. - .5 * uGrey);
  float edge_ = (1. - smoothstep(.0, .34, abs(dot(normalize(vN), V)))) * smoothstep(.5, .56, vS) * smoothstep(.2, .5, uH) * smoothstep(-.3, .05, V.y + .3); veil = max(veil, edge_ * (.38 + .3 * texture(tF, vec2(vW.x * .3 - uT * .2, uT * .05)).b));
  c = mix(c, air(normalize(vec3(-V.x, .002, -V.z))), veil);
  o = vec4(tone(c), 1.);
}`;
  /* Two pictures that repeat without a seam, drawn once by the chip and read at several sizes at a time, as games do it: they stay sharp near by and calm far off, and cost less than noise.
     RIPPLE: how the water leans (r, g), how high it is (b) and how sharp its crests are (a), out of forty small waves of all directions.
     LACE: foam. How near the edge between two bubbles is, large and small (r, g), how high the foam stands (b), and the finest froth (a). */
  const RIPPLES = (() => { const l = [], hash = n => { const x = sin(n * 127.1 + 3.7) * 43758.5453; return x - floor(x); }; for (let i = 0; i < 40; i++) { const k = 2 + 30 * Math.pow((i + .5) / 40, 1.7), a = (hash(i * 3.1) - .5) * 2.7 + (i % 5 === 0 ? 1.5 : 0), x = Math.round(k * sin(a)), y = Math.round(k * cos(a)) || 1, n = hypot(x, y); l.push([x, y, 1 / Math.pow(n, 1.15), hash(i * 7.7) * 6.283]); } return l; })();
  const FS_RIPPLE = HEAD + `in vec2 v; out vec4 o; void main(){ vec2 p = (v * .5 + .5) * 6.2831853, g = vec2(0.); float h = 0., s = 0., c; ${RIPPLES.map(([x, y, a, f]) => `c = dot(p, vec2(${x}., ${y}.)) + ${f.toFixed(3)}; h += ${a.toFixed(4)} * sin(c); g += ${a.toFixed(4)} * cos(c) * vec2(${x}., ${y}.); s -= ${(a * (x * x + y * y)).toFixed(3)} * sin(c);`).join(' ')} o = vec4(clamp(g / 9. , -1., 1.) * .5 + .5, clamp(h * .55 + .5, 0., 1.), clamp(.5 - s / 260., 0., 1.)); }`;
  const FS_LACE = HEAD + NOISE + `in vec2 v; out vec4 o;
float pv(vec2 p, float n){ vec2 i = floor(p), f = p - i; f = f * f * (3. - 2. * f); vec2 a = mod(i, n), b = mod(i + 1., n); return mix(mix(h1(a), h1(vec2(b.x, a.y)), f.x), mix(h1(vec2(a.x, b.y)), h1(b), f.x), f.y); }
float pf(vec2 p, float n){ return pv(p * n, n) * .5 + pv(p * n * 2., n * 2.) * .27 + pv(p * n * 4., n * 4.) * .15 + pv(p * n * 8., n * 8.) * .08; }
float pw(vec2 p, float n){ p *= n; vec2 i = floor(p), f = p - i; float a = 9., b = 9.; for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) { vec2 g = vec2(x, y), q = g + h2(mod(i + g, n)) - f; float d = dot(q, q); if (d < a) { b = a; a = d; } else if (d < b) b = d; } return 1. - clamp((sqrt(b) - sqrt(a)) * 1.5, 0., 1.); }
void main(){ vec2 p = v * .5 + .5, w = p + (vec2(pf(p, 5.), pf(p + .37, 5.)) - .5) * .16; float big = pw(w, 7.), mid = pw(w + .2, 17.), fine = pw(p, 44.); o = vec4(big, .6 * mid + .4 * fine, pf(w, 9.) * .75 + .25 * mid, .5 * fine + .5 * pw(p + .5, 71.)); }`;
  /* FROTH: white water that stands up: heaps of round lumps with smaller ones on them, like a cauliflower. How it leans (r, g), how high it is (b), how open to the light it lies (a). */
  const FS_FROTH = HEAD + NOISE + `in vec2 v; out vec4 o;
float lump(vec2 p, float n){ p *= n; vec2 i = floor(p), f = p - i; float a = 9.; for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) { vec2 g = vec2(x, y), q = g + .1 + .8 * h2(mod(i + g, n) + n) - f; float d = dot(q, q) * (1. + .8 * h1(mod(i + g, n) + 5.)); a = a < d - .06 ? a : d < a - .06 ? d : min(a, d) - .06 * .25 * pow(1. - abs(a - d) / .06, 2.); } return clamp(1. - a * 1.55, 0., 1.); }
float soft(vec2 p, float n){ vec2 i = floor(p * n), f = p * n - i; f = f * f * (3. - 2. * f); vec2 a = mod(i, n), b = mod(i + 1., n); return mix(mix(h1(a), h1(vec2(b.x, a.y)), f.x), mix(h1(vec2(a.x, b.y)), h1(b), f.x), f.y); }
vec2 hi(vec2 p){ vec2 w = p + (vec2(soft(p, 7.) + .5 * soft(p, 15.), soft(p + .4, 7.) + .5 * soft(p + .7, 15.)) - .75) * .022; float a = lump(w, 4.), b = lump(w + .31, 9.), c = lump(w + .17, 21.), d = lump(w + .53, 47.), k = soft(p + .2, 6.); float h = a * .42 + b * .3 + (c * .2 + d * .1) * (.5 + k); return vec2(clamp(h * 1.25 - .12, 0., 1.), clamp((a * .2 + b * .35 + c * .3 + d * .15) * 1.3 - .15, 0., 1.)); }
void main(){ vec2 p = v * .5 + .5; float e = 1. / 512.; vec2 h = hi(p); o = vec4(clamp((hi(p + vec2(e, 0.)).x - hi(p - vec2(e, 0.)).x) / e * .02 + .5, 0., 1.), clamp((hi(p + vec2(0., e)).x - hi(p - vec2(0., e)).x) / e * .02 + .5, 0., 1.), h); }`;
  const VS_FULL = HEAD + `out vec2 v; void main(){ vec2 p = vec2(gl_VertexID == 1 ? 3. : -1., gl_VertexID == 2 ? 3. : -1.); v = p; gl_Position = vec4(p, .99999, 1.); }`;
  /* Land behind the wave: a rocky point with stacks before it on the side the wave breaks from (that is what makes a wave peel), and another at the end of the beach.
     Looked at once, a ray for every point of two long pictures that lie on top of each other in one (`x`: where each begins, in radians from straight out to sea; `w`, `h`: how much of the round and of the height it covers).
     Lengths are hundreds of metres. What stays: how light a place is (r), how flat, so that something grows on it (g), how far it is (b), and whether there is land (a) */
  const CRAG = {x: [-1.2, .55], w: 1.1, h: .125, W: 2048, H: 512, parts: 16};
  const FS_CRAG = HEAD + NOISE + `in vec2 v; out vec4 o;
vec2 along(vec2 p, vec2 a, vec2 b){ vec2 d = b - a; float t = clamp(dot(p - a, d) / dot(d, d), 0., 1.); return vec2(length(p - a - d * t), t); }
float cliff(float d, float top, float k){ return top * (.52 * smoothstep(.02, -.035, d) + .3 * smoothstep(-.05 * k, -.1 * k, d) + .18 * smoothstep(-.13 * k, -.3 * k, d)); }
float rise(vec2 p, int n){ float c = 0., b = .13, f = 4.3; vec2 q = p + 7.; for (int i = 0; i < n; i++) { float m = vn(q * f); c += b * (i > 1 ? abs(m - .5) * 1.7 - .42 : m - .5); q = mat2(.8, .6, -.6, .8) * q + 3.1; f *= 2.15; b *= .5; }
  float jag = 1. - abs(vn(p * 7.3 + 2.) * 2. - 1.), hill = .5 + .42 * vn(p * 2.3 + 1.7) + .42 * jag * jag + .3 * (1. - abs(vn(p * 17. + 5.) * 2. - 1.)) + c * .9, h = -.02; vec2 k = along(p, vec2(-4.1, -3.2), vec2(-1.12, -2.45)); h = max(h, cliff(k.x - mix(.62, .13, k.y) + c, mix(.285, .105, pow(k.y, .8)) * hill, 1.));
  k = along(p, vec2(3.5, 1.4), vec2(2.35, -1.45)); h = max(h, cliff(k.x - mix(.6, .16, k.y) + c, mix(.46, .15, pow(k.y, .9)) * hill, 1.)); float e = c * .42;
  h = max(h, cliff(length(p - vec2(-.80, -2.42)) - .09 + e, .15 * hill, 1.)); h = max(h, cliff(length(p - vec2(-.63, -2.5)) - .055 + e, .095 * hill, .8)); h = max(h, cliff(length(p - vec2(-.44, -2.62)) - .05 + e, .03 * hill, .7)); h = max(h, cliff(length(p - vec2(2.08, -1.72)) - .09 + e, .16 * hill, 1.)); return max(h, cliff(length(p - vec2(1.86, -1.86)) - .05 + e, .07 * hill, .8)); }
void main(){ float low = step(v.y, 0.), az = mix(${CRAG.x[1].toFixed(2)}, ${CRAG.x[0].toFixed(2)}, low) + (v.x * .5 + .5) * ${CRAG.w.toFixed(2)}, el = (v.y + low) * ${CRAG.h.toFixed(3)}, t = 1.5, was = t; vec2 a = vec2(sin(az), -cos(az)); bool hit = false;
  for (int i = 0; i < 190; i++) { if (rise(a * t, 4) > el * t + .004) { hit = true; break; } was = t; t *= 1.0066; if (t > 5.2) break; } if (!hit) { o = vec4(.4, 0., 1., 0.); return; }
  for (int i = 0; i < 6; i++) { float m = (was + t) * .5; if (rise(a * m, 6) > el * m + .004) t = m; else was = m; } vec2 p = a * t; float y = el * t, e = .0022 * t, h = rise(p, 7); vec3 n = normalize(vec3(rise(p - vec2(e, 0), 7) - rise(p + vec2(e, 0), 7), 2. * e, rise(p - vec2(0, e), 7) - rise(p + vec2(0, e), 7)));
  // the light of the open sky from the sea side, less of it in the clefts; and the beds the rock was laid down in
  float open_ = 0.; for (int i = 1; i < 7; i++) { float k = .012 * float(i * i); open_ += smoothstep(.03, -.05, rise(p - a * k, 5) - y - k * .55) + smoothstep(.03, -.05, rise(p + vec2(a.y, -a.x) * k, 5) - y - k * .8) + smoothstep(.03, -.05, rise(p - vec2(a.y, -a.x) * k, 5) - y - k * .8); } open_ /= 18.;
  float bed = y * 170. + dot(p, vec2(7., -4.)) + 9. * vn(p * 3.) + 4. * vn(p * 11.), beds = vn(vec2(bed, 3.)) * .6 + vn(vec2(bed * 2.7, dot(p, vec2(9., 4.)))) * .4, crack = vn(vec2(az * 150. + 2.5 * vn(vec2(az * 60., y * 50.)), y * 22.)) * .55 + vn(vec2(az * 390. + y * 90., y * 70. + 9.)) * .45, steep = smoothstep(.8, .45, n.y);
  float l = .16 + .62 * max(0., dot(n, normalize(vec3(-.62, .55, .5)))) + .24 * n.y; l *= mix(1., .62 + .34 * beds + .7 * (crack - .5), steep) * (.35 + .65 * open_); o = vec4(clamp(l * 1.25, 0., 1.), smoothstep(.72, .93, n.y + .25 * (vn(p * 40.) - .5)) * smoothstep(.1, .19, y), clamp((t - 1.5) / 3.7, 0., 1.), 1.); }`;
  const FS_SKY = HEAD + NOISE + LIGHT + AIR + `in vec2 v; uniform vec3 uF, uR, uU; uniform vec2 uTan; uniform float uT, uLand, uPast; uniform sampler2D tM; out vec4 o;
void main(){ vec3 d = normalize(uF + uR * v.x * uTan.x + uU * v.y * uTan.y); vec3 c = air(d); float s = dot(d, uSun);
  c += uSunC * smoothstep(.99955, .99975, s) * 1.6 * (1. - uGrey);
  if (d.y > 0.) { vec2 p = d.xz / (d.y + .12) * 1.3 + uT * .012; float k = smoothstep(.5 - .22 * uGrey, .85 - .2 * uGrey, fbm(p * vec2(.6, 1.5))) * smoothstep(.0, .16, d.y); c = mix(c, mix(vec3(1.), uLow * .8, uGrey * .7) * (.96 + .1 * fbm(p * 3.)), k * .6); }
  if (uLand > 0. && d.y < ${CRAG.h}) { float az = atan(d.x, -d.z) + uPast, el = max(d.y / length(d.xz), 0.), two = step(${((CRAG.x[0] + CRAG.w + CRAG.x[1]) / 2).toFixed(3)}, az); vec2 q = vec2((az - mix(${CRAG.x[0].toFixed(2)}, ${CRAG.x[1].toFixed(2)}, two)) / ${CRAG.w.toFixed(2)}, el / ${CRAG.h.toFixed(3)});
    if (q.x > 0. && q.x < 1. && q.y < .99) { vec4 m = texture(tM, vec2(q.x, (clamp(q.y, .006, .994) + two) * .5)); m.rgb /= max(m.a, .01);
      // rock in the shade of its own cliff, grass where it is flat, the sun along its upper edge, and the air between: most of it at the foot, where the sea breaks on it
      vec3 rock = mix(mix(vec3(.035, .05, .062), vec3(.36, .30, .25), m.r * m.r * .6 + m.r * .4), mix(vec3(.05, .065, .07), vec3(.30, .32, .32), m.r), uGrey), h = mix(rock, mix(vec3(.06, .095, .045), vec3(.30, .34, .16), m.r) * mix(1., .75, uGrey), m.g * .75); h += uSunC * m.g * .1 * (1. - uGrey);
      float foot = vn(vec2(az * 42., uT * .22)) * .6 + vn(vec2(az * 110., uT * .4 + 4.)) * .4, thick = 1. - exp(-(.03 + .24 * m.b) * (1. + .5 * uGrey)); thick = max(thick, exp(-max(el - .001, 0.) * (150. - 70. * foot))); c = mix(c, mix(h, air(normalize(vec3(d.x, .02, d.z))), thick), m.a * uLand * smoothstep(0., .008, el)); } }
  o = vec4(tone(c), 1.); }`;
  // boards, skis, people: lit the same way
  // the shadow of the rider and of what they ride, on both of them: how much of the sun gets to a place
  const SHADOW = `uniform highp sampler2DShadow uCast; uniform mat4 uFrom;
float sunny(vec3 p, vec3 n){ vec3 q = (uFrom * vec4(p + n * .014, 1.)).xyz * .5 + .5; q.z -= .0012; if (q.x < 0. || q.y < 0. || q.x > 1. || q.y > 1. || q.z > 1.) return 1.; float s = 0.; for (int i = 0; i < 7; i++) { float a = float(i) * 2.4, r = .0021 * sqrt(float(i)); s += texture(uCast, q + vec3(cos(a) * r, sin(a) * r, 0.)); } return s / 7.; }
`;
  const SHADE = `uniform vec3 uEye; float sunlit = 1.; vec3 shade(vec3 base, vec3 n, vec3 p, float gloss){ vec3 V = normalize(uEye - p); float d = dot(n, uSun), h = n.y * .5 + .5; vec3 amb = mix(uMidL, mix(uLow, vec3(1.), .4), h) * .74 * (.72 + .28 * sunlit), c = base * (amb + uSunC * sunlit * max(0., (d + .35) / 1.35) * (.75 - .5 * uGrey) + .16 * max(0., dot(n, V)));
  float rim = pow(1. - max(dot(n, V), 0.), 3.); c += uSunC * rim * max(0., .3 + d) * .22 * (1. - uGrey * .7); vec3 r = reflect(-V, n); c += (sky(vec3(r.x, abs(r.y), r.z)) * (.012 + .1 * rim) + uSunC * sunlit * pow(max(dot(r, uSun), 0.), 60.) * 1.3) * gloss; return tone(c); }`;
  const VS_BODY = HEAD + `layout(location = 0) in vec3 a; layout(location = 1) in vec3 n; layout(location = 2) in vec3 m; uniform mat4 uVP; uniform vec3 uO, uX, uY, uZ, uEye; uniform float uNear; out vec3 vP, vN, vM; void main(){ vec3 p = uO + uX * a.x + uY * a.y + uZ * a.z; vP = p; vN = uX * n.x + uY * n.y + uZ * n.z; vM = m; gl_Position = uVP * vec4(p, 1.); if (uNear > 0.) { vec4 q = uVP * vec4(p + normalize(uEye - p) * uNear, 1.); gl_Position.z = q.z / q.w * gl_Position.w; } }`;
  const FS_BODY = HEAD + LIGHT + `uniform vec3 uMidL, uC0, uC1, uC2; uniform int uPaint; ` + SHADOW + SHADE + `in vec3 vP, vN, vM; out vec4 o;
void main(){ vec3 c = uC0; sunlit = sunny(vP, normalize(vN)); float u = vM.x, t = vM.y, k = vM.z, aa = fwidth(t) * 1.2, ax = fwidth(u) * 1.2;      // u across -1..1, t from nose (0) to tail (1), k: 0 deck, 1 bottom, 2 fin
  if (k > 1.5) c = uC2; else if (uPaint == 1) { float w = t - .3 - .07 * sin(u * 2.6 + .7); c = mix(uC1, c, smoothstep(-aa, aa, w)); w = abs(w - .035) - .012; c = mix(uC2, c, smoothstep(-aa, aa, w));
    if (k < .5) { vec2 q = vec2(u * .62, (t - .5) * 3.6); float body = length(q * vec2(1., .55)) - .11, tail = max(abs(q.x) - (q.y - .16) * .75, abs(q.y - .24) - .07); c = mix(c, uC1, 1. - smoothstep(-.01, .01, min(body, tail))); }
    if (k < .5 && t > .8) c = mix(c, c * .62, smoothstep(.8, .81, t) * step(abs(u), .8) * (.6 + .4 * step(.5, fract(t * 90.)))); }
  else if (uPaint == 3) { vec2 q = vec2(u * .31, (t - .5) * .44); float fish = max(length(vec2(q.x * .62, q.y + sign(q.y) * .055)) - .125, abs(q.x) - .16), tail = max(abs(q.y) - (q.x - .10) * .8, abs(q.x - .155) - .05), e = fwidth(q.x) * 1.2; c = mix(c, uC1, 1. - smoothstep(-e, e, min(fish, tail))); }      // a flag with the fish on it
  else if (uPaint == 2) { c = mix(uC1, uC0, smoothstep(-aa, aa, t - .3 - .1 * u)); c = mix(uC2, c, smoothstep(-aa, aa, abs(t - .72 - .1 * u) - .05)); if (k > .5) c = mix(uC2, uC1, .5); }
  o = vec4(shade(c, normalize(gl_FrontFacing ? vN : -vN), vP, k > 1.5 ? .5 : 1.), 1.); }`;
  // the beach: ripples the wind left, wet sand that shines, and the last of a wave running up it
  const VS_SAND = HEAD + `layout(location = 0) in vec2 a; uniform mat4 uVP; uniform float uEdge; out vec3 vP; void main(){ float d = a.y - 2.; vP = vec3(a.x, d * .075 + .02 * max(0., d - 6.), uEdge + d); gl_Position = uVP * vec4(vP, 1.); }`;
  const FS_SAND = HEAD + NOISE + LIGHT + `in vec3 vP; uniform vec3 uEye, uMidL, uB0, uB1, uB2; uniform float uT, uEdge; uniform sampler2D tF; out vec4 o;
float seg(vec3 p, vec3 a, vec3 b){ vec3 d = b - a; return length(p - a - d * clamp(dot(p - a, d) / dot(d, d), 0., 1.)); }
void main(){ float d = vP.z - uEdge, far = length(vP - uEye); vec2 q = vP.xz; float run = .75 + .8 * sin(uT * .5) + .35 * sin(q.x * .55 + uT * .21) + .2 * (fbm(q * vec2(1.1, .5)) - .5), wet = smoothstep(3.1, 1.6, d + .7 * fbm(q * .7)), fine = exp(-far * .09);
  float warp = fbm(q * .8) * 3.; vec2 r = vec2(q.x * .5 + warp, q.y * 6.5 + warp * 1.7 + q.x * .8); float h = sin(r.y * 1.6) * .5 + .5; vec3 n = normalize(vec3((vn(q * 9.) - .5) * .25, 1., -cos(r.y * 1.6) * .26 * (1. - wet) * fine + (vn(q * 8. + 5.) - .5) * .2 - .075));
  vec3 dry = mix(vec3(.62, .49, .33), vec3(.74, .61, .43), fbm(q * 1.7)), c = mix(dry, vec3(.27, .215, .155), wet * .85); c *= .93 + .14 * h1(floor(q * 260.)) * fine; vec3 V = normalize(uEye - vP); float l = max(0., dot(n, uSun));
  c *= mix(uMidL, mix(uLow, vec3(1.), .4), .9) * .66 + uSunC * l * (.62 - .35 * uGrey); vec3 m = reflect(-V, normalize(mix(n, vec3(0., 1., 0.), .85))); c = mix(c, sky(m) * .82, wet * (.12 + .5 * pow(1. - max(V.y, 0.), 4.)));
  float film = smoothstep(run + .03, run - .03, d), edge = smoothstep(.16, .0, abs(d - run + .06)), much = .2 + .62 * smoothstep(run - 2.6, run, d) * (.5 + fbm(q * .9 + 4.)); vec2 fq = q * .3 + vec2(0., .1 * sin(uT * .5)) + (fbm(q * .8) - .5) * .12; float lace = smoothstep(1. - much, 1.22 - much, .6 * texture(tF, fq).r + .4 * texture(tF, fq * 2.3 + .3).g); c = mix(c, mix(sky(m), vec3(.45, .52, .5), .55), film * .5); c = mix(c, vec3(.93, .95, .94) * (.72 + .28 * (1. - uGrey)), clamp(edge * .85 + film * lace * .85, 0., .92));
  c *= 1. - .5 * exp(-pow(seg(vP, uB0, uB1), 2.) * 26.) * (1. - .3 * uGrey) - .2 * exp(-pow(seg(vP, uB0, uB2), 2.) * 9.) * (1. - .6 * uGrey); o = vec4(tone(c), 1.); }`;
  const VS_LIMB = HEAD + `layout(location = 0) in vec4 a; uniform mat4 uVP; uniform vec3 uP, uQ; uniform vec2 uRad; out vec3 vP, vN; void main(){ vec3 d = uQ - uP; float l = length(d); vec3 y = l > 1e-4 ? d / l : vec3(0, 1, 0), x = normalize(abs(y.y) < .95 ? cross(y, vec3(0, 1, 0)) : cross(y, vec3(1, 0, 0))), z = cross(x, y); vec3 n = x * a.x + y * a.y + z * a.z; vN = n; vP = mix(uP, uQ, a.w) + n * mix(uRad.x, uRad.y, a.w); gl_Position = uVP * vec4(vP, 1.); }`;
  const FS_LIMB = HEAD + LIGHT + `uniform vec3 uMidL, uC0; ` + SHADE + `uniform float uGloss; in vec3 vP, vN; out vec4 o; void main(){ o = vec4(shade(uC0, normalize(vN), vP, uGloss), 1.); }`;
  // a drop is drawn as an eye sees it, as long as the way it flies in uSh seconds; mist stays round
  const VS_DROP = HEAD + `layout(location = 0) in vec4 a; layout(location = 1) in float al; layout(location = 2) in vec3 go; uniform mat4 uVP; uniform float uPx1, uSh, uBefore; uniform vec2 uHalf; out float vA, vR; out vec2 vD;
void main(){ vec4 c = uVP * vec4(a.xyz, 1.), b = uVP * vec4(a.xyz - go * uSh * step(a.w, .11), 1.); vec2 d = (c.xy / c.w - b.xy / b.w) * uHalf; float r = clamp(a.w * uPx1 / c.w, 1.7, 160.), l = min(length(d), 60.), z = min(r + l, 160.); d *= l / max(length(d), 1e-3); gl_Position = c; gl_Position.xy -= d * .5 / uHalf * c.w; gl_PointSize = z; vD = d / z; vR = r / z; vA = al * mix(1., smoothstep(2., 4.9, c.w), uBefore) * min(1., a.w * uPx1 / c.w / 1.7) * mix(1., .55, min(1., l / r * .1)); }`;
  const FS_DROP = HEAD + `in float vA, vR; in vec2 vD; uniform vec3 uC0; out vec4 o; void main(){ vec2 p = vec2(gl_PointCoord.x - .5, .5 - gl_PointCoord.y); float l = dot(vD, vD), t = l > 1e-6 ? clamp(dot(p, vD) / l, -.5, .5) : 0., d = length(p - vD * t) * 2. / vR; float a = vA * smoothstep(1., .1, d / (l > 1e-6 ? .72 + .5 * t : 1.)) * (l > 1e-6 ? .75 + .5 * t : 1.); o = vec4(uC0 * a, a); }`;
  // mist: what is left of the spray when the drops have fallen. A soft, uneven cloud that opens and goes; it hangs a little before the place it belongs to, so that the water does not cut it off
  const VS_MIST = HEAD + `layout(location = 0) in vec4 a; layout(location = 1) in float al; layout(location = 3) in vec2 e; uniform mat4 uVP; uniform vec3 uEye; uniform float uPx1, uBefore; out vec3 v;      // uBefore: how far the rider is; what hangs before that is let through
void main(){ vec4 c = uVP * vec4(a.xyz, 1.), b = uVP * vec4(a.xyz + normalize(uEye - a.xyz) * a.w * .8, 1.); gl_Position = vec4(c.xy / c.w * b.w, b.z, b.w); gl_PointSize = clamp(2. * a.w * uPx1 / c.w, 2., 500.); v = vec3(al * smoothstep(.42 * uBefore, 1.04 * uBefore, c.w), e); }`;
  const FS_MIST = HEAD + `in vec3 v; uniform sampler2D tF; uniform vec3 uC0, uC1; uniform vec2 uS; out vec4 o; void main(){ vec2 p = (vec2(gl_PointCoord.x, 1. - gl_PointCoord.y) - .5) * 2.; float l = length(p); if (l > 1.) discard; float t = v.z * 6.283 + v.y * .5, n; vec2 q = mat2(cos(t), sin(t), -sin(t), cos(t)) * p; n = texture(tF, q * .16 + v.z * vec2(3.7, 1.9)).b * .6 + texture(tF, q * .41 + v.z * vec2(7.3, 5.1)).b * .4;
  float a = v.x * pow(1. - l * l, 1.6) * smoothstep(.3 + .2 * v.y, .85, n + .4 * (1. - l)); o = vec4(mix(uC1, uC0, clamp(.55 + .45 * dot(p, uS) + (n - .5) * .7, 0., 1.)) * a, a); }`;
  // the light in the air between the eye and all of it: a glow from where the sun stands, long rays in it, and the edge of the picture a little quieter
  /* The last look over the finished picture, on both sides, as a camera has it: what flies past at the edges is drawn out along the way (`uGo`: the
     point it all comes from, `uRush`: how fast), light spills over a little from what is bright, the light is warm and the shade cool, and the corners
     are quieter than the middle. It reads the picture at a size that fits the length of the smear, so it is smooth and never a row of copies */
  const FS_FINISH = HEAD + `in vec2 v; uniform sampler2D tS; uniform vec2 uGo; uniform float uRush, uAsp, uGrey, uCold; out vec4 o;
vec3 at(vec2 p, float l){ return textureLod(tS, clamp(p, vec2(.003), vec2(.997)), l).rgb; }
vec3 soft(vec2 p, float l){ vec2 s = exp2(l) / vec2(textureSize(tS, 0)) * .7; return .5 * (at(p + s, l) + at(p - s, l)); }
void main(){ vec2 p = v * .5 + .5, sz = vec2(textureSize(tS, 0)); float wide = max(uAsp, 1.), r = length(v * vec2(uAsp, 1.) / mix(1., wide, .6)), e = smoothstep(.34, 1.3, r); vec2 way = (v - uGo) * .5 * e * e * uRush * .06 * mix(1., .22, smoothstep(-.02, .4, v.y - uGo.y));      /* what lies over the point the camera goes to is far away and stands */
   float l = clamp(log2(length(way * sz) / 8. + .001), 0., 4.);
  // where nothing is drawn out by the speed the same nine looks go along an edge instead, so that a ridge against the sky, which is painted from whole points, has no steps
  const vec3 Y = vec3(.3, .59, .11); vec2 one = 1. / sz; float a = dot(at(p - one, 0.), Y), b = dot(at(p + vec2(one.x, -one.y), 0.), Y), d = dot(at(p + vec2(-one.x, one.y), 0.), Y), f = dot(at(p + one, 0.), Y), hi = max(max(a, b), max(d, f)), lo = min(min(a, b), min(d, f)); vec2 run = vec2(d + f - a - b, a + d - b - f); run = clamp(run / (min(abs(run.x), abs(run.y)) + max((a + b + d + f) * .03, .008)), -4., 4.) * one * smoothstep(.07, .2, hi - lo);
  float moves = smoothstep(1.5, 5., length(way * sz)), edge = length(run * sz); vec3 c = at(p, 0.);
  // what is finer than an edge is brought out again, never past what stands beside it
  vec3 n1 = at(p + vec2(one.x, 0.), 0.), n2 = at(p - vec2(one.x, 0.), 0.), n3 = at(p + vec2(0., one.y), 0.), n4 = at(p - vec2(0., one.y), 0.), top = max(max(n1, n2), max(n3, n4)), foot = min(min(n1, n2), min(n3, n4)); c = clamp(c + (c - .25 * (n1 + n2 + n3 + n4)) * .9, min(foot, c), max(top, c));
  if (edge > .5) { vec3 a_ = vec3(0.); for (int i = 0; i < 4; i++) a_ += at(p + run * (float(i) / 3. - .5), 0.); c = mix(c, a_ * .25, .75 * smoothstep(.5, 1.5, edge)); }
  if (moves > .01) { vec3 a_ = vec3(0.); for (int i = 0; i < 9; i++) a_ += at(p - way * (float(i) / 8. - .35), l); c = mix(c, a_ / 9., moves); }
  vec3 g = soft(p, 3.) * .3 + soft(p, 4.6) * .4 + soft(p, 6.) * .3; c = mix(c, max(c, g), mix(.2, .1, uCold)) + max(g - .74, 0.) * mix(mix(vec3(.2, .15, .09), vec3(.12, .11, .10), uCold), vec3(.12), uGrey);
  float y = dot(c, vec3(.3, .59, .11)); c = mix(vec3(y), c, mix(.93, 1., uGrey)); c += mix(mix(vec3(-.012, .002, .03), vec3(-.004, .004, .022), uCold), mix(vec3(.022, .006, -.022), vec3(.008, .0, -.002), uCold), smoothstep(.12, .85, y)) * (1. - .7 * uGrey);
  c = mix(c, c * c * (3. - 2. * c), mix(.12, .34, uCold)); c -= max(c - .8, 0.) * .3 * (1. - uCold) * (1. - uGrey); c *= 1. - .22 * smoothstep(.6, 1.8, r); o = vec4(c, 1.); }`;
  const FS_VEIL = HEAD + NOISE + LIGHT + `in vec2 v; uniform vec3 uF, uR, uU; uniform vec2 uTan; uniform float uT, uVeil; out vec4 o; void main(){ vec3 d = normalize(uF + uR * v.x * uTan.x + uU * v.y * uTan.y), x = normalize(cross(uSun, vec3(0, 1, 0))), y = cross(x, uSun); float s = max(dot(d, uSun), 0.), a = atan(dot(d, x), dot(d, y)), ray = vn(vec2(cos(a), sin(a)) * 6. + vec2(40., uT * .09)) * .6 + vn(vec2(cos(a), sin(a)) * 15. + vec2(80., uT * .13 + 5.)) * .4;
  float g = (pow(s, 7.) * .13 + pow(s, 18.) * .24 * smoothstep(.25, .8, ray)) * (1. - uGrey) * uVeil, e = smoothstep(.5, 1.7, v.x * v.x * .75 + v.y * v.y * .7) * .2; o = vec4(mix(vec3(1.), uSunC / max(uSunC.x, .01), .7) * g, g * .55 + e); }`;
  // torn water: lumps that are thick and white when they are thrown, are drawn out along their way and come apart as they get older. uS: where the sun stands in the picture
  const VS_CLOT = HEAD + `layout(location = 0) in vec4 a; layout(location = 1) in float al; layout(location = 2) in vec3 go; layout(location = 3) in vec2 e; uniform mat4 uVP; uniform float uPx1, uSea, uBefore; uniform vec2 uHalf; out vec4 v; out vec2 vD; out float vR;
void main(){ vec4 c = uVP * vec4(a.xyz, 1.), b = uVP * vec4(a.xyz - go * .05, 1.); vec2 d = (c.xy / c.w - b.xy / b.w) * uHalf; float r = clamp(a.w * uPx1 / c.w, 2., 200.), m = length(d), l = min(m, r * 1.3), z = min(r + l, 256.); vD = m > .01 ? d / m : vec2(1, 0); vR = r / (r + l); gl_Position = c; float w = max(c.w - a.w * .9, .2); gl_Position.z = (w * 700.15 - 210.) / 699.85 / w * c.w; gl_PointSize = z; v = vec4(al * mix(1., smoothstep(2., 4.9, c.w), uBefore) * mix(1., smoothstep(-.1, 1.1, a.y / a.w), uSea), e, r); }`;
  const FS_CLOT = HEAD + NOISE + `in vec4 v; in vec2 vD; in float vR; uniform vec3 uC0, uC1; uniform vec2 uS; out vec4 o;
float thick(vec2 e){ vec2 q = e * vec2(1.5, 2.1) + v.z * vec2(37., 91.); return 1. - length(e) + (vn(q) * .5 + vn(q * 2.6 + 5.) * .3 + vn(q * 6.1 + 2.) * .2 - .5) * 1.25; }
void main(){ vec2 p = (vec2(gl_PointCoord.x, 1. - gl_PointCoord.y) - .5) * 2.; vec2 e = vec2(dot(p, vD), dot(p, vec2(-vD.y, vD.x)) / vR); float l = length(e); if (l > 1.) discard; float h = thick(e), th = mix(.04, .78, v.y), a = smoothstep(th, th + .5, h) * smoothstep(1., .72, l) * v.x; if (a < .01) discard;
  vec2 s = vec2(dot(uS, vD), dot(uS, vec2(-vD.y, vD.x))); float lit = clamp(.68 + (h - thick(e + s * .22)) * .5 + .22 * dot(e, s) + .25 * (1. - smoothstep(0., .5, h - th)), 0., 1.); o = vec4(mix(uC1, uC0, lit) * a, a); }`;
  // foam that a splash leaves lying on the water. v: across and along (-1 to 1), how much, how old
  const FS_FOAM = HEAD + NOISE + `in vec4 v; uniform vec3 uC0; out vec4 o; void main(){ float l = length(v.xy), g = fract(v.z), k = floor(v.z); vec2 q = v.xy * 2.2 + k * 3.7; float r = fbm(q), r2 = fbm(q * 3.4 + r * 2.5); l += (r - .5) * .85 + (r2 - .5) * .3; float ring = exp(-pow((l - .22 - .42 * sqrt(v.w)) * 3.6, 2.)), much = max(ring * .85, exp(-l * l * 6.) * (1. - 1.1 * v.w)) * smoothstep(.95, .55, l) * smoothstep(1., .8, max(abs(v.x), abs(v.y))) * g * (1. - v.w * v.w);
  float a = max(smoothstep(.8 - .5 * much, 1.06 - .45 * much, r2 * .75 + r * .5) * .95, (1. - smoothstep(much * .34, much * .34 + .22, web(q * 2.7 + vec2(r, r2) * 2.))) * .6) * smoothstep(.03, .4, much); o = vec4(uC0 * (.84 + .3 * (r2 - .3)) * a, a) * .9; }`;
  // the sheet of water a rail throws up: clear where it leaves the board, white and full of holes further out. v: how far out, how old, where along the way, how much
  const VS_FAN = HEAD + `layout(location = 0) in vec3 a; layout(location = 1) in vec4 m; uniform mat4 uVP; out vec4 v; void main(){ v = m; gl_Position = uVP * vec4(a, 1.); gl_Position.z -= .0004 * gl_Position.w; }`;
  const FS_FAN = HEAD + NOISE + `in vec4 v; uniform vec3 uC0, uC1; out vec4 o; void main(){ float n = .5 * fbm(vec2(v.z * 5., v.x * 2.4 - v.y * 2.2)) + .5 * vn(vec2(v.z * 17., v.x * 8. - v.y * 7.)), thin = .2 + .62 * sqrt(v.y) + .22 * v.x * v.x * v.x - .2 * v.w, a = smoothstep(thin - .1, thin + .12, n) * smoothstep(.02, .3, v.w) * (1. - v.y * v.y) * smoothstep(0., .2, v.x + .5 * v.w);
  float fine = smoothstep(.35, .7, vn(vec2(v.z * 46., v.x * 9. - v.y * 9.))), white = clamp(.15 + .75 * v.x * v.x + .7 * v.y + .5 * smoothstep(.2, 0., n - thin), 0., 1.); a *= mix(.16, .9, white) * (.62 + .38 * fine) * (.4 + .6 * v.w); o = vec4(mix(uC1, uC0, .35 + .65 * white) * a, a); }`;
  // the track: churned white behind the tail, two lines of foam where the rails were, and all of it coming to pieces as it gets older. v: across, along, how much, how old
  const VS_WAKE = HEAD + `layout(location = 0) in vec3 a; layout(location = 1) in vec4 m; uniform mat4 uVP; out vec4 v; void main(){ v = m; gl_Position = uVP * vec4(a, 1.); gl_Position.z -= .0006 * gl_Position.w; }`;
  // the water itself is pushed up beside the board and lies open behind it: the strip has that shape (n) and is lit like the sea, with the foam on top
  const VS_TRACK = HEAD + `layout(location = 0) in vec3 a; layout(location = 1) in vec4 m; layout(location = 2) in vec4 n; uniform mat4 uVP; out vec4 v, vN; out vec3 vP; void main(){ v = m; vN = n; vP = a; gl_Position = uVP * vec4(a, 1.); gl_Position.z -= .0006 * gl_Position.w; }`;
  const FS_WAKE = HEAD + LIGHT + `in vec4 v, vN; in vec3 vP; uniform vec3 uC0, uEye, uDeep, uMid; uniform sampler2D tF, tB; out vec4 o; void main(){ vec2 q = vec2(v.x * .5, v.y * .62); mat2 m = mat2(.8, .6, -.6, .8);
  vec4 l1 = texture(tF, q * vec2(.62, .4)), l2 = texture(tF, m * q * 1.3 + .3), b1 = texture(tB, q * .4), b2 = texture(tB, m * q * 1.15 + .4); float froth = .46 * l1.r + .22 * l1.g + .32 * l2.r, hh = b1.b * .6 + b2.b * .4, x = abs(v.x) + (l1.b - .5) * .55, young = 1. - v.w;
  // white all across where the board has just been; then the middle opens into a net and strings, and what the rails threw aside stays longest
  float line = exp(-pow((v.x - .12 + (l1.b - .5) * .1) * 9., 2.)), D0 = v.z * smoothstep(1., .7, abs(v.x)) * max(max(smoothstep(1.02, .2, x) * mix(.86, .62, smoothstep(-.1, .5, v.x)) * young, 1.05 * smoothstep(.7, .1, x) * smoothstep(.2, .0, v.w)), line * .95 * sqrt(young)), D = clamp(D0 + ((hh - .5) * .8 + (froth - .5) * .55) * smoothstep(.04, .45, D0), 0., 1.1);
  float open_ = 1.02 - D * .98, foam = max(smoothstep(open_, open_ + .1 + .16 * D, froth * .8 + .2 * l2.g) * smoothstep(.06, .4, D) * (.6 + .4 * smoothstep(.2, .7, D)), smoothstep(.62, .98, D + (b2.b - .5) * .35));
  vec2 lean = (b1.xy - .5) * 1.5 + (b2.xy - .5) * m * 1.1; vec3 V = normalize(uEye - vP), n = normalize(vN.xyz + vec3(-lean.y, 0., -lean.x) * .55); float cave = smoothstep(.1, .75, b1.a * .55 + b2.a * .45), sun = max(0., (dot(n, normalize(uSun + vec3(0., .35, 0.))) + .35) / 1.35);
  vec3 snow = mix(mix(vec3(.34, .54, .62), vec3(.42, .5, .54), uGrey), uC0, clamp(.3 + .3 * n.y + .55 * cave, 0., 1.)) + uSunC * .16 * sun * (.3 + .7 * cave) * (1. - uGrey);
  // the water under it is full of air: milky, further out than the foam; and it is pushed up beside the board, lit like the sea
  vec3 R = reflect(-V, n); R.y = abs(R.y); float fr = .03 + .97 * pow(1. - max(dot(n, V), 0.), 5.), milk = smoothstep(.03, .7, D0) * (.5 + .5 * l1.b) * .5; vec3 c = mix(uDeep, uMid, .45 + .4 * n.y) * (.55 + .55 * max(dot(n, uSun), 0.)); c = mix(c, sky(R), fr * .8) + uSunC * pow(max(dot(R, uSun), 0.), 40.) * .35 * (1. - uGrey);
  float w = clamp(vN.w * smoothstep(1., .55, abs(v.x)) * .8, 0., 1.), a = max(w, milk); c = tone(mix(c, mix(uMid, uLow, .5) * .92, milk / max(a, .001) * .8)) * a; foam *= .97; o = vec4(mix(c, snow, foam), mix(a, 1., foam)); }`;
  /* White water that is thrown up: what a board leaves behind it is no line but a heap, as high as a knee, that falls back a few metres on.
     Each is a round heap with the lumps of FROTH on it, two looks at a picture that is there already; as it gets older it opens from its edge and its hollows and comes to pieces. */
  const VS_SURGE = HEAD + `layout(location = 0) in vec4 a; layout(location = 1) in float al; layout(location = 2) in vec3 go; layout(location = 3) in vec2 e; uniform mat4 uVP; uniform vec3 uEye; uniform vec2 uHalf; uniform float uPx1, uBefore; out vec4 v; out vec2 vD;
void main(){ vec4 c = uVP * vec4(a.xyz, 1.), b = uVP * vec4(a.xyz + normalize(uEye - a.xyz) * a.w * .15, 1.), d = uVP * vec4(a.xyz - go * .06, 1.); vec2 w = (c.xy / c.w - d.xy / d.w) * uHalf; float r = max(a.w * uPx1 / c.w, 1.), m = length(w), l = min(m, r * 1.9), z = min(2. * r + l, 300.); vD = m > .01 ? w / m : vec2(1, 0); gl_Position = vec4(c.xy / c.w * b.w, b.z, b.w); gl_PointSize = z; v = vec4(al * mix(1., smoothstep(2., 4.9, c.w), uBefore), e, 2. * r / (2. * r + l)); }`;
  const FS_SURGE = HEAD + `in vec4 v; in vec2 vD; uniform sampler2D tB; uniform vec3 uC0, uC1; uniform vec2 uS; uniform float uSnow; out vec4 o; void main(){ vec2 p = (vec2(gl_PointCoord.x, 1. - gl_PointCoord.y) - .5) * 2., e = vec2(dot(p, vD), dot(p, vec2(-vD.y, vD.x)) / v.w); float l = dot(e, e); if (l > 1.) discard;
  vec4 a = texture(tB, e * vec2(.16, .24) + v.z * vec2(3.7, 1.9)), b = texture(tB, e * vec2(.4, .72) + v.z * vec2(7.3, 5.1)); float h = a.b * .4 + b.b * .6, d = (1. - l) * .85 + (h - .5) * 1.9 - .06, th = mix(.0, .95 - .3 * uSnow, v.y), f = smoothstep(th, th + .36 + .3 * uSnow, d) * v.x * smoothstep(1., .5, l); if (f < .01) discard;
  float lit = clamp(.62 + .16 * dot(e.x * vD + e.y * vec2(-vD.y, vD.x), uS) + .55 * (a.a * .4 + b.a * .6 - .4), 0., 1.); if (uSnow > .5) lit = clamp(.36 + .5 * dot(e.x * vD + e.y * vec2(-vD.y, vD.x), uS) + .95 * (a.a * .4 + b.a * .6 - .4) + .5 * (1. - smoothstep(.0, .5, f)), 0., 1.); o = vec4(mix(uC1, uC0, lit) * f, f); }`;

  // the water at the board's edge: pushed up into a small wall, glassy outside, white where it breaks along the rail and runs off to the tail
  const FS_COLLAR = HEAD + NOISE + LIGHT + `in vec4 v, vN; in vec3 vP; uniform vec3 uC0, uEye, uDeep, uMid; out vec4 o; void main(){ float m = v.x, k = v.z; vec2 q = vec2(v.y, m * .34 - vP.y * .8); float r = fbm(q * vec2(5., 9.) + 3.), r2 = fbm(q * vec2(16., 26.) + r * 2.2), r3 = vn(q * vec2(46., 70.) + r2 * 3.);
  // white along the rail, white on the crest where it tips over, and a net that the water draws out behind it
  float a = abs(m) * (m < 0. ? 1.7 : 1.) + (r - .5) * .34, rail = exp(-pow(a / .07, 2.)), crest = exp(-pow((a - .2) / .15, 2.)), tail = smoothstep(.1, .3, a) * smoothstep(.35 + .75 * k, .15, a), much = clamp(k * (.75 * rail + 1.05 * crest + .7 * tail), 0., 1.);
  float churn = smoothstep(.8 - .52 * much, 1.02 - .42 * much, r2 * .72 + r * .38 + r3 * .12), lace = 1. - smoothstep(much * .3, much * .3 + .2, web(q * 15. + vec2(r, r2) * 1.6)), f = clamp(max(churn, lace * .62 * tail), 0., 1.) * smoothstep(.03, .25, much) * smoothstep(1., .72, abs(m));
  vec3 V = normalize(uEye - vP), n = normalize(vN.xyz + vec3(r2 - .5, 0., r - .5) * .4), R = reflect(-V, n); R.y = abs(R.y); float fr = .03 + .97 * pow(1. - max(dot(n, V), 0.), 5.); vec3 c = mix(uDeep, uMid, .4 + .4 * n.y + .3 * vN.w) * (.55 + .5 * max(dot(n, uSun), 0.)); c = mix(c, sky(R), fr * .75) + uSunC * pow(max(dot(R, uSun), 0.), 40.) * .4 * (1. - uGrey);
  float w = m < -.02 ? 0. : max(v.w * smoothstep(.16, .06, m), smoothstep(1., .3, m) * smoothstep(0., .3, k) * .75); o = vec4(mix(tone(c) * w, uC0 * (.7 + .3 * r2 + .2 * r3), f), w * (1. - f) + f); }`;

  /* ---- meshes ---- */
  const wideOf = (b, t) => { const n = Math.pow(sin(min(1, t / .56) * PI / 2), mix(1.05, .5, b.nose)), k = clamp((t - .5) / .5), end = {pin: .06, round: .1, squash: .56, swallow: .7}[b.tail]; return n * (t < .5 ? 1 : mix(1, end, Math.pow(k, b.tail === 'pin' ? 1.9 : b.tail === 'round' ? 3.2 : 2.7))) * (b.tail === 'round' ? sqrt(max(0, 1 - Math.pow(max(0, k * 1.0 - .62) / .385, 2))) : 1); };
  const rockOf = (b, t) => b.rock * (Math.pow(clamp((.42 - t) / .42), 2.3) + .38 * Math.pow(clamp((t - .6) / .4), 2));
  const hullOf = b => { const a = new Float32Array(HULL * 2); for (let i = 0; i < HULL; i++) { const t = i / (HULL - 1); a[i * 2] = b.w / 2 * wideOf(b, t); a[i * 2 + 1] = rockOf(b, t); } return a; };
  // does a ball at `p` touch the board that lies at `o`? If so: the way out of it, and how far
  const clash = (b, o, F, N, p, rad) => { const v = sub(p, o), a = dot(v, F); if (abs(a) > b.l / 2 + rad) return null; const h0 = dot(v, N); if (abs(h0) > .3 + rad) return null; const X = cross(F, N), u = dot(v, X), t = clamp(.5 - a / b.l, .01, .99), h = h0 - rockOf(b, t) - .08 * b.t, d = [abs(a) - b.l / 2, abs(u) - b.w / 2 * wideOf(b, t), abs(h) - b.t / 2], q = d.map(x => max(x, 0)), m = hypot(...q);
    if (m >= rad) return null; const up = h < 0 ? -1 : 1; return m < 1e-5 ? [mul(N, up), rad - d[2]] : [norm(add(add(mul(F, q[0] * (a < 0 ? -1 : 1)), X, q[1] * (u < 0 ? -1 : 1)), N, q[2] * up)), rad - m]; };
  const FLESH = [['hip', 'chest', .13], ['chest', 'head', .1], ['hiF', 'knF', .075], ['hiB', 'knB', .075], ['knF', 'anF', .055], ['knB', 'anB', .055], ['anF', 'toF', .045], ['anB', 'toB', .045], ['shF', 'elF', .05], ['shB', 'elB', .05], ['elF', 'haF', .045], ['elB', 'haB', .045]];      // how thick a body is between its joints
  // the edge of a board, once round from the nose: along it, across it, and which way is out
  const EDGE = 76, edgeOf = b => { const n = 34, side = o => Array.from({length: n}, (_, i) => { const t = Math.pow(i / (n - 1), 1.3) * .995 + .002; return [(.5 - t) * b.l, o * b.w / 2 * wideOf(b, t), rockOf(b, t)]; }), r = side(1), l = side(-1).reverse(), e = r[n - 1], tail = Array.from({length: EDGE - 2 * n}, (_, i) => [e[0], e[1] * (1 - 2 * (i + 1) / (EDGE - 2 * n + 1)), e[2]]), at = [...r, ...tail, ...l]; let run = 0;
    return at.map((p, i) => { const a = at[max(0, i - 1)], c = at[min(EDGE - 1, i + 1)], d = hypot(c[0] - a[0], c[1] - a[1]) || 1; if (i) run += hypot(p[0] - at[i - 1][0], p[1] - at[i - 1][1]); return {a: p[0], u: p[1], y: p[2], na: (c[1] - a[1]) / d, nu: -(c[0] - a[0]) / d, run}; }); };
  function boardMesh(b) {      // the outline from nose to tail, domed on top, with rocker, and the fins under it
    const NL = 44, NW = 14, pos = [], idx = [], notch = b.tail === 'swallow' ? .085 : 0;
    const wide = t => wideOf(b, t);
    const rock = t => rockOf(b, t), put = (p, n, m) => { pos.push(...p, ...n, ...m); return pos.length / 9 - 1; };
    const point = (i, j, side) => { const t = i / NL, u = -1 + 2 * j / NW, end = 1 - notch * clamp(1 - abs(u) / .62), hw = b.w / 2 * wide(t), x = (.5 - t * end) * b.l, thick = b.t * Math.pow(sin(PI * clamp(t * .94 + .03)), .55), round = sqrt(max(0, 1 - u * u));
      return [x, rock(t) + (side ? -.42 : .58) * thick * Math.pow(round, side ? .5 : .75), u * hw]; };
    for (const side of [0, 1]) { const at = []; for (let i = 0; i <= NL; i++) for (let j = 0; j <= NW; j++) { const p = point(i, j, side), a = sub(point(min(NL, i + 1), j, side), point(max(0, i - 1), j, side)), c = sub(point(i, min(NW, j + 1), side), point(i, max(0, j - 1), side)); let n = norm(cross(c, a)); if (!isFinite(n[0]) || len(cross(c, a)) < 1e-9) n = [0, 1, 0]; if ((n[1] < 0) !== !!side) n = mul(n, -1); if (j === 0 || j === NW) n = norm([n[0], 0, j ? 1 : -1]); at.push(put(p, n, [-1 + 2 * j / NW, i / NL, side])); }
      for (let i = 0; i < NL; i++) for (let j = 0; j < NW; j++) { const q = i * (NW + 1) + j; idx.push(at[q], at[q + 1], at[q + NW + 1], at[q + 1], at[q + NW + 2], at[q + NW + 1]); } }
    const fin = (t, u, h, l, cant) => { const x = (.5 - t) * b.l, z = u * b.w / 2 * wide(t), y = rock(t) - .3 * b.t, q = [[l / 2, 0], [l * .1, -.55], [-l * .75, -1], [-l * .62, -.5], [-l / 2, 0]].map(([a, k]) => [x + a, y + k * h, z + cant * -k * h]); const n = norm([0, cant, 1]), at = q.map(p => put(p, n, [0, t, 2])); idx.push(at[0], at[1], at[4], at[1], at[3], at[4], at[1], at[2], at[3]); };
    if (b.fins === 2) { fin(.86, -.62, .13, .19, -.12); fin(.86, .62, .13, .19, .12); } else if (b.fins === 1) fin(.9, 0, .23, .19, 0); else { fin(.82, -.72, .11, .11, -.14); fin(.82, .72, .11, .11, .14); fin(.92, 0, .11, .11, 0); }
    return {v: new Float32Array(pos), i: new Uint16Array(idx)};
  }
  function capsule() { const v = [], idx = [], N = 14, M = 5; for (const half of [0, 1]) for (let i = 0; i <= M; i++) { const a = (half ? i : i - M) / M * PI / 2; for (let j = 0; j <= N; j++) { const b = j / N * 2 * PI; v.push(cos(a) * cos(b), sin(a), cos(a) * sin(b), half); } } const R = N + 1; for (let i = 0; i < 2 * M + 1; i++) for (let j = 0; j < N; j++) { const q = i * R + j; idx.push(q, q + R, q + 1, q + 1, q + R, q + R + 1); } return {v: new Float32Array(v), i: new Uint16Array(idx)}; }
  function sheet() {      // the water: close together where the board is, and out to the horizon
    const xs = [], rows = []; for (let i = 0; i <= 150; i++) { const u = i / 75 - 1; xs.push(u * 12 + Math.pow(u, 5) * 110); }
    for (let k = 8; k > 0; k--) rows.push([0, k * k * .32]); for (let i = 0; i < NS; i++) rows.push([i / (NS - 1), 0]); for (let k = 1; k <= 8; k++) rows.push([1, -.5 * k]); for (let k = 1; k <= 46; k++) rows.push([1, -4 - 1.15 * k]); for (let k = 1; k <= 8; k++) rows.push([1, -57 - Math.pow(k / 8, 2) * 250]);
    const v = [], idx = [], bands = []; rows.forEach(([s, far]) => xs.forEach(x => v.push(x, s, far, ARC[Math.round(s * (NS - 1))]))); const W = xs.length, cuts = [0, 8, 56, 8 + NS, 28 + NS, 44 + NS, 62 + NS, rows.length - 1];
    // in pieces, because most of it lies beside the picture: `bands` has for every row of pieces how far away it is and where each piece begins
    for (let b = 0; b < cuts.length - 1; b++) { const near_ = rows[cuts[b]][1], far = rows[cuts[b + 1]][1], out = z => { const w = max(-z - 20, 0); return [1 + w * .025, z * (1 + w * .0035)]; }, band = {front: b === 0, back: b > 2, k: max(out(near_)[0], out(far)[0]), z0: out(far)[1], z1: out(near_)[1], x: [], at: [], n: 0}; for (let c = 0; c < W - 1; c += 10) { band.x.push(xs[c]); band.at.push(idx.length); for (let j = cuts[b]; j < cuts[b + 1]; j++) for (let i = c; i < min(W - 1, c + 10); i++) { const q = j * W + i; idx.push(q, q + 1, q + W, q + 1, q + W + 1, q + W); } } band.x.push(xs[W - 1]); band.at.push(idx.length); bands.push(band); } return {v: new Float32Array(v), i: new Uint32Array(idx), bands};
  }
  const view = (eye, at, tan, asp, roll = 0) => { const f = norm(sub(at, eye)), r0 = norm(cross(f, [0, 1, 0])), u0 = cross(r0, f), r = add(mul(r0, cos(roll)), u0, sin(roll)), u = add(mul(u0, cos(roll)), r0, -sin(roll)), n = .15, z = 700, A = -(z + n) / (z - n), B = -2 * z * n / (z - n), sx = 1 / (tan * asp), sy = 1 / tan, row = [[r, sx], [u, sy]].map(([v, k]) => [v[0] * k, v[1] * k, v[2] * k, -dot(v, eye) * k]), w = [f[0], f[1], f[2], -dot(f, eye)], d = [-A * f[0], -A * f[1], -A * f[2], A * dot(f, eye) + B];
    const m = new Float32Array(16); for (let c = 0; c < 4; c++) { m[c * 4] = row[0][c]; m[c * 4 + 1] = row[1][c]; m[c * 4 + 2] = d[c]; m[c * 4 + 3] = w[c]; } return {m, f, r, u}; };

  /* ---- a person: where the joints want to be, and the bones between them ---- */
  const L = FIGURE.BODY, knee = (a, b, l1, l2, pole) => { const d = sub(b, a), l = clamp(len(d), .05, l1 + l2 - .002), k = (l1 * l1 - l2 * l2 + l * l) / (2 * l), h = sqrt(max(0, l1 * l1 - k * k)), n = norm(d), p = norm(sub(pole, mul(n, dot(pole, n)))); return add(add(a, n, k), p, h); };

  /* ---- how a body moves. Hands and elbows are weights on springs that are carried along: they come after when the body speeds up,
     and swing past when it stops. Where they want to be is said in angles from the shoulder, as a body does it. ---- */
  const DEG = PI / 180, between = (a, b, t) => a.map((v, i) => mix(v, b[i], t)), square = (a, n) => norm(sub(a, mul(n, dot(a, n))));
  function swing(S, k, to, hz, damp, dt) {
    const s = S.soft[k]; if (!s) { S.soft[k] = {p: to, v: null, was: to}; return to; } if (!dt) return s.p;
    const n = Math.ceil(dt / .009), h = dt / n, w = 2 * PI * hz, go = mul(sub(to, s.was), 1 / dt); if (!s.v) s.v = go;
    for (let i = 1; i <= n; i++) { const t = lerp(s.was, to, i / n); s.v = add(s.v, add(mul(sub(t, s.p), w * w), sub(go, s.v), 2 * damp * w), h); s.p = add(s.p, s.v, h); } s.was = to; return s.p;
  }
  const spring = (S, k, to, hz, damp, dt) => swing(S, k, [to, 0, 0], hz, damp, dt)[0];
  // the angles of an arm: up (0 hanging, 90 level), fore (0 out to the side, 90 straight ahead), the bend of the elbow, and where the forearm goes from there (0 ahead, 90 up)
  function reach(sh, out, ch, T, [up, fore, bend, roll]) {
    up *= DEG; fore *= DEG; bend *= DEG; roll *= DEG; const u = add(mul(T, -cos(up)), add(mul(out, cos(fore)), ch, sin(fore)), sin(up)), p = square(add(add(mul(ch, cos(roll)), T, sin(roll)), out, -.12), u), el = add(sh, u, L.upper);
    return [el, add(el, add(mul(u, cos(bend)), p, sin(bend)), L.fore)];
  }
  // the hand goes where it is wanted if the arm gets there, and the shoulder goes along with a raised or a reaching arm, as shoulder blades do
  function hold(j, s, hand, elbow) {
    const set = j['s0' + s] || j['sh' + s], far = L.upper + L.fore - .01, at = sh => { const d = sub(hand, sh), m = len(d), h = m > far ? add(sh, d, far / m) : m < .14 ? add(sh, d, .14 / (m || 1)) : hand; return [h, knee(sh, h, L.upper, L.fore, sub(elbow, lerp(sh, h, .5)))]; };
    let sh = set, [h, e] = at(sh); if (j.side && j.rib) { const u = norm(sub(e, sh)), up = step3(-.75, .75, dot(u, j.rib)), ahead = dot(u, cross(j.side, j.rib)); sh = add(add(add(set, j.rib, .058 * up), j.side, (s === 'F' ? -1 : 1) * .024 * up), cross(j.side, j.rib), .04 * ahead); [h, e] = at(sh); }
    j['sh' + s] = sh; j['ha' + s] = h; j['el' + s] = e;
  }
  /* An arm hangs on its shoulder: when the shoulders turn it goes round with them at once, and only what it does besides (another pose, a jolt) comes softly after.
     So its springs are reckoned in the frame of the shoulders. In the frame of the world each arm came along by itself, a moment late, as if it were somebody else's. */
  const into = (j, s, p) => { const d = sub(p, j['s0' + s]), z = cross(j.side, j.rib); return [dot(d, j.side), dot(d, j.rib), dot(d, z)]; }, from = (j, l) => add(add(mul(j.side, l[0]), j.rib, l[1]), cross(j.side, j.rib), l[2]);
  function arm(S, j, s, out, ch, T, how, hz, dt) {
    const soft = (k, p, hz, d) => add(j['s0' + s], from(j, swing(S, k + s, into(j, s, p), hz, d, dt))), [el, ha] = reach(j['sh' + s], out, ch, T, how), h = soft('ha', ha, hz, .9), go = from(j, S.soft['ha' + s].v || [0, 0, 0]), e = soft('el', el, hz * 1.2, .95); hold(j, s, h, add(add(e, T, -.05), ch, -.05));
    const f = norm(sub(j['ha' + s], j['el' + s])), lag = min(.5, len(go) * .07); j['hd' + s] = norm(add(add(f, T, -.1), norm(go), -lag)); j['pm' + s] = add(add(mul(T, -1), ch, -.25), out, -.35);
  }
  // an arm that would go into the wave or the snow turns at the shoulder until its hand slides along it, fingertips just under. `under(p)` says how deep a point lies and which way is out; the answer is where it touches and how hard
  function skim(j, s, under) {
    let hit = null; const sh = j['sh' + s];
    for (let i = 0; i < 3; i++) {
      const ha = j['ha' + s], hd = j['hd' + s], [a, n] = under(add(ha, hd, .15)), [b] = under(ha), d = min(.7, max(a - .02, b + .045)); if (d <= .001) break;
      const v = sub(ha, sh), l = len(v), up = dot(v, n), flat = sub(v, mul(n, up)), r = len(flat), h = min(up + d, l * .96), to = add(mul(flat, mix(r, sqrt(l * l - h * h), step3(.02, .14, r)) / (r || 1)), n, h), ax = cross(v, to), w = len(ax), t = atan2(w, dot(v, to)), turn = q => w > 1e-6 ? spin(q, mul(ax, 1 / w), t) : q;
      const el = turn(sub(j['el' + s], sh)); hold(j, s, add(sh, to), add(sh, el)); const f = turn(hd); j['pm' + s] = turn(j['pm' + s]); j['hd' + s] = norm(add(f, n, max(0, -dot(f, n)) * step3(0, .1, d))); hit = [add(j['ha' + s], j['hd' + s], .15), n, max(hit ? hit[2] : 0, step3(0, .1, d))];
    }
    return hit;
  }
  // a fist round a rod: `at` lies in it and `up` is the way its thumb points
  function grip(j, s, at, up, elbow) { const y = square(sub(at, j['el' + s] || elbow), up), x = s === 'B' ? up : mul(up, -1), z = cross(x, y); hold(j, s, add(add(at, y, -.09), z, -.03), elbow); j['hd' + s] = y; j['pm' + s] = z; }
  /* Somebody who stands across a board. `right` is the side the toes point to, `f` the way the board goes, `tau` how hard it turns (-1 up
     the face or onto the heels, 1 the other way): eyes and shoulders go first, the hips follow, the board last. */
  function across(S, j, o, dt) {
    const {U, f, right, B, ab, af, tau} = o, seatT = o.seatT == null ? tau : o.seatT, way = a => add(mul(right, cos(a)), f, sin(a)), side = a => add(mul(f, cos(a)), right, -sin(a)), cr = clamp(spring(S, 'cr', o.cr, 2.1, .6, dt), .02, .98), press = o.press || 0;
    const ah = o.open - TUNE.hips * seatT, as = o.open + .32 - TUNE.twist * tau, ch = way(as), low = way(ah), front = norm(add(low, ch)), flex = (20 + 32 * cr + 9 * max(0, tau) - 22 * press * cr) * DEG * (o.flex == null ? TUNE.bend : o.flex), ahead = (.1 + .1 * cr) * (1 - .5 * press), bow = (d, a) => add(mul(U, cos(a)), d, sin(a));
    // hips behind the heels' line as far as the chest is over the toes; the back is round, not a plank
    const mid = lerp(ab, af, .47 + (o.trim || 0)); j.hip = add(add(add(mid, U, mix(.7, .33, cr) - (o.sink || 0)), low, .035 + (o.over || 0) - (.05 + .2 * cr) * (1 - 1.3 * press)), [0, 1, 0], o.soak || 0);
    const T = norm(add(add(bow(front, flex * .82), f, ahead), [0, 1, 0], .5 * press)); j.seat = norm(bow(low, flex * .45)); j.rib = norm(add(bow(ch, flex * 1.16), f, ahead * 1.2)); j.chest = add(j.hip, T, L.back);
    j.look = o.gaze; return {ch, low, ah, as, out: norm(add(side(as), U, -.1 - .16 * tau)), wide: side(ah), cr};
  }
  // what follows from hips and chest: shoulders, neck, head and the tops of the legs
  function frameOf(S, j, o, dt) {
    const x = j.side = square(o.out, j.rib), z = cross(x, j.rib), sh = m => add(add(add(j.chest, j.rib, L.up), x, m * L.across), z, -.006); j.s0F = j.shF = sh(1); j.s0B = j.shB = sh(-1); const w = square(o.wide, j.seat); j.hiF = add(j.hip, w, L.hips); j.hiB = add(j.hip, w, -L.hips);
    /* The head is held by the eyes and not by the body: `look` is a way in the world that stays the same while board, hips and shoulders turn under it, and the crown points at the sky. The neck takes up what lies
       between, as far as a neck goes (55 degrees to a side freely and some 80 at most, 40 and 60 against a bent back); only what is beyond that takes the head along, softly. */
    const soft = (x, free, more) => x < free ? x : free + more * (1 - exp(-(x - free) / more)), sky = norm(add([0, 1, 0], o.head || o.U, .15)), lie = cross(j.rib, sky), tip = atan2(len(lie), dot(j.rib, sky)), nape = soft(tip, .72, .36);
    const crown = norm(swing(S, 'crown', tip > .001 ? spin(j.rib, norm(lie), nape) : sky, 1, 1, dt)), front = square(z, crown); let a = atan2(dot(cross(front, j.look), crown), dot(front, j.look)); if (abs(a) > 2.2 && S.soft.nk * a < 0) a += 2 * PI * S.soft.nk; S.soft.nk = Math.sign(a) || 1;      // (past half a turn the head stays on the side it is on)
    const far = abs(a); j.look = norm(swing(S, 'look', far > .95 ? spin(j.look, crown, (soft(far, .95, .5) - far) * S.soft.nk) : j.look, o.quick ? 2.4 : 1.4, 1, dt)); j.neck = add(j.chest, j.rib, L.neck); j.head = add(j.neck, norm(add(crown, j.look, .3)), L.head);
  }
  /* An ankle gives: the foot rolls a little to the side the shin leans to, and the heel comes up when the knee goes far over the toes. The ball of the foot stays where it is.
     `give`: how much of that (0 a foot nailed flat to the deck), `heel`: how far the heel is up besides, in radians. */
  const tread = (j, s, an, toe, sole, pole, give, heel, up) => {
    foot(j, s, an, toe, sole, pole, up); const ball = j['to' + s], sh = norm(sub(j['kn' + s], j['an' + s])), out = cross(sole, toe), far = asin(clamp(dot(sh, toe), -1, 1)), roll = give * clamp(dot(sh, out) * .42, -.26, .26), lift = give * TUNE.heel * (heel + .22 * step3(.3, .8, far));
    let more = 0; for (let n = 0; n < 5; n++) {      // an ankle bends some 35 degrees and no further: past that the heel comes up, and the foot stands on its ball
      const a = min(1.25, lift + more), y0 = norm(add(add(mul(sole, cos(a)), out, roll), toe, sin(a))), t = square(add(mul(toe, cos(a)), sole, -sin(a)), y0), at = add(add(add(ball, t, -.138), y0, .0992), sole, abs(roll) * .03);
      foot(j, s, at, t, y0, pole, up); j['so' + s] = y0; j['bend' + s] = -a; const over = asin(clamp(dot(norm(sub(j['kn' + s], j['an' + s])), t), -1, 1)) - .62; more = max(0, more + .8 * (over + sqrt(over * over + .004)) * .5 - .012); }
  };
  const foot = (j, s, an, toe, sole, pole, up = 1) => { pole = add(pole, sole, 1.6 * up * step3(.4, .95, dot(norm(sub(an, j['hi' + s])), norm(pole))));      // (a leg stretched out the way its toes point has its knee up: without that the knee has no side to go to, and flips)
    j['an' + s] = an; j['kn' + s] = knee(j['hi' + s], an, L.thigh, L.shin, pole); j['to' + s] = add(add(an, toe, .138), sole, -.0992); };

  /* ---- the stage itself ---- */
  let gl = null, cv = null, P = {}, M = {}, want = null, raf = 0, last = 0, W = null, tex = null, drops = null, clots = null, mists = null, surge = null; const over = {yaw: 0, tilt: 0, ty: 0, tt: 0}, STEP = 1 / 120; let rate = 1;      // rate: how fast the time runs, under one in slow motion
  // the chip's programs are made while the page goes on: asking after one that is not ready would hold everything still
  let slow = null; const program = (vs, fs) => { const p = gl.createProgram(), parts = [[gl.VERTEX_SHADER, vs], [gl.FRAGMENT_SHADER, fs]].map(([t, x]) => { const h = gl.createShader(t); gl.shaderSource(h, x); gl.compileShader(h); gl.attachShader(p, h); return h; }); gl.linkProgram(p); return {p, parts, u: null}; };
  const made = (q, now) => { if (q.u) return true; if (!now && slow && !gl.getProgramParameter(q.p, slow.COMPLETION_STATUS_KHR)) return false; if (!gl.getProgramParameter(q.p, gl.LINK_STATUS)) { if (gl.isContextLost()) return false; throw Error(q.parts.map(h => gl.getShaderInfoLog(h)).join(' ') + gl.getProgramInfoLog(q.p)); }
    q.u = {}; const n = gl.getProgramParameter(q.p, gl.ACTIVE_UNIFORMS); for (let i = 0; i < n; i++) { const a = gl.getActiveUniform(q.p, i); q.u[a.name.replace('[0]', '')] = [gl.getUniformLocation(q.p, a.name), a.type]; } return true; };
  const ready = now => { const there = grown(W && W.snow ? 'snow' : W && W.S.mode === 'empty' ? 'coat' : 'suit', now); return Object.values(W && W.snow ? {...P, ...hill.progs} : P).every(q => made(q, now)) && there && (!W || !W.snow || drifts() && cliffs() && range(now) && firs(now)); };
  // (a program keeps what it was told, so only what has changed is said again: on a phone every word of it goes to another process. `uPart` is also set by hand, see `person`)
  const same = (a, b) => { if (typeof b === 'number' || typeof b === 'boolean') return a === b; if (!a || a.length !== b.length) return false; for (let i = 0; i < b.length; i++) if (a[i] !== b[i]) return false; return true; };
  const use = (p, vals) => { gl.useProgram(p.p); for (const k in vals) { const q = p.u[k]; if (!q) continue; const v = vals[k]; if (k !== 'uPart' && v != null) { if (same(q[2], v)) continue; if (typeof v === 'number' || typeof v === 'boolean') q[2] = v; else { const o = q[2] && q[2].length === v.length ? q[2] : q[2] = new Array(v.length); for (let i = 0; i < v.length; i++) o[i] = v[i]; } } switch (q[1]) { case gl.FLOAT: gl.uniform1f(q[0], v); break; case gl.FLOAT_VEC2: gl.uniform2fv(q[0], v); break; case gl.FLOAT_VEC3: gl.uniform3fv(q[0], v); break; case gl.FLOAT_VEC4: gl.uniform4fv(q[0], v); break; case gl.FLOAT_MAT4: gl.uniformMatrix4fv(q[0], false, v); break; default: gl.uniform1i(q[0], v); } } };
  const mesh = (m, parts) => { const a = gl.createVertexArray(); gl.bindVertexArray(a); const b = gl.createBuffer(); gl.bindBuffer(gl.ARRAY_BUFFER, b); gl.bufferData(gl.ARRAY_BUFFER, m.v, gl.STATIC_DRAW); const st = parts.reduce((x, y) => x + y, 0) * 4; let o = 0; parts.forEach((n, i) => { gl.enableVertexAttribArray(i); gl.vertexAttribPointer(i, n, gl.FLOAT, false, st, o); o += n * 4; }); const e = gl.createBuffer(); gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, e); gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, m.i, gl.STATIC_DRAW); gl.bindVertexArray(null); return {a, n: m.i.length, t: m.i.BYTES_PER_ELEMENT === 4 ? gl.UNSIGNED_INT : gl.UNSIGNED_SHORT}; };
  const flow = parts => { const a = gl.createVertexArray(), b = gl.createBuffer(); gl.bindVertexArray(a); gl.bindBuffer(gl.ARRAY_BUFFER, b); const st = parts.reduce((x, y) => x + y, 0) * 4; let o = 0; parts.forEach((n, i) => { gl.enableVertexAttribArray(i); gl.vertexAttribPointer(i, n, gl.FLOAT, false, st, o); o += n * 4; }); gl.bindVertexArray(null); return {a, b}; };
  const draw = m => { gl.bindVertexArray(m.a); gl.drawElements(gl.TRIANGLES, m.n, m.t, 0); };

  // what flies: drops, foam, snow. Each has a place, a speed, a size, how long it lives and how much of it is seen
  const MAX = 5400;
  // what the eye sees: `sight` is the last picture's camera, `at` how far it has gone since. What is thrown up out of sight, and does not fly into it, is not made (its place in the row is used up all the same, so that a ride stays the same ride from every side)
  let sight = null; const seen = (p, v, life) => { const {m, x, go, at, dy = 0, dz = 0} = sight, q = p[0] - at + x; for (let i = 0; i < 2; i++) { const a = q + i * (v[0] * .6 - go) * life * .8, y = p[1] - dy + i * v[1] * life * .3, z = p[2] - dz + i * v[2] * life * .6, w = m[3] * a + m[7] * y + m[11] * z + m[15], r = w * 1.2 + 1.6; if (w > -1 && abs(m[0] * a + m[4] * y + m[8] * z + m[12]) < r && abs(m[1] * a + m[5] * y + m[9] * z + m[13]) < r) return true; } return false; };
  // is anything of a box in the picture
  const boxed = (m, x0, x1, y0, y1, z0, z1) => { let a = 0, b = 0, c = 0, d = 0, e = 0; for (let i = 0; i < 8; i++) { const x = i & 1 ? x1 : x0, y = i & 2 ? y1 : y0, z = i & 4 ? z1 : z0, w = m[3] * x + m[7] * y + m[11] * z + m[15], u = m[0] * x + m[4] * y + m[8] * z + m[12], v = m[1] * x + m[5] * y + m[9] * z + m[13]; if (u > w) a++; if (u < -w) b++; if (v > w) c++; if (v < -w) d++; if (w < 0) e++; } return a < 8 && b < 8 && c < 8 && d < 8 && e < 8; };
  function Drops(MAX, grow) { const d = new Float32Array(MAX * 10), out = new Float32Array(MAX * 10); let n = 0;
    return {add(p, v, size, life, ink) { const o = n++ % MAX * 10; if (sight && !seen(p, v, life)) { d[o + 7] = 0; return; } d.set([p[0], p[1], p[2], v[0], v[1], v[2], size, life, life, ink], o); },
      step(dt, wind, drag, fall, low) { for (let i = 0; i < MAX; i++) { const o = i * 10; if (d[o + 7] <= 0) continue; d[o + 7] -= dt; const s = clamp(.05 / d[o + 6], .15, 4) * drag, k = near(dt, s); for (let c = 0; c < 3; c++) d[o + 3 + c] += (wind[c] - d[o + 3 + c]) * k; d[o + 4] -= G * fall * dt * (d[o + 6] > .2 ? .35 : 1); d[o] += d[o + 3] * dt; d[o + 1] += d[o + 4] * dt; d[o + 2] += d[o + 5] * dt; if (fall && low != null && d[o + 1] < low) d[o + 7] = 0; } },
      list(ground) { let k = 0; for (let i = 0; i < MAX; i++) { const o = i * 10; if (d[o + 7] <= 0) continue; if (ground && d[o + 4] < 0 && d[o + 1] < ground - .1) { d[o + 7] = 0; continue; } const t = d[o + 7] / d[o + 8]; out.set([d[o], d[o + 1], d[o + 2], d[o + 6] * (1 + grow * (1 - t)), d[o + 9] * min(1, t * 2.5) * min(1, (1 - t) * 12 + .3), d[o + 3], d[o + 4], d[o + 5], 1 - t, i * .6180339 % 1], k++ * 10); } return [out, k]; },
      clear() { d.fill(0); }}; }

  /* ---- a fall. The trunk is one weight that flies, turns and is slowed down by water or snow; arms and legs belong to somebody who is awake:
     they go from where they were into the way that fall is taken (FLY), close up over the head when it hits (GUARD), and swim when it is
     over (TREAD). Every joint is said in angles a body has, so a knee bends one way only and a foot always goes with its shin.
     (Weights tied together with strings, which this was before, let feet and knees go round and round.) ---- */
  // the angles of a leg: how far the thigh is lifted, how far it is out to the side, the bend of the knee, how far the toes point. The answer: thigh, shin, toes, and the way up out of the foot
  function leg(out, ch, T, [lift, wide, bend, point]) {
    lift *= DEG; wide *= DEG; bend *= DEG; point *= DEG; const u = norm(add(mul(add(mul(T, -cos(lift)), ch, sin(lift)), cos(wide)), out, sin(wide))), n = square(add(mul(T, sin(lift)), ch, cos(lift)), u), h = add(mul(u, cos(bend)), n, -sin(bend)), q = add(mul(n, cos(bend)), u, sin(bend));
    return [u, h, add(mul(q, cos(point)), h, sin(point)), add(mul(h, -cos(point)), q, sin(point))];
  }
  // round: how far the back is bent, nod: how far the eyes go down; then the arms (as in `reach`) and the legs, front and back
  const FLY = {
    dive: {round: 6, nod: -12, arms: [[128, 66, 34, 30], [118, 52, 44, 34]], legs: [[14, 12, 38, 26], [34, 8, 62, 22]]},        // forward: the hands go first
    sit: {round: 34, nod: 16, arms: [[78, 22, 26, 20], [66, 6, 34, 24]], legs: [[66, 13, 44, 4], [48, 11, 58, 8]]},             // backwards: seat first, the feet come up
    side: {round: 18, nod: 6, arms: [[104, 30, 30, 30], [58, 26, 48, 22]], legs: [[34, 20, 48, 12], [44, 6, 70, 16]]},          // over the side
    ball: {round: 46, nod: 26, arms: [[70, 58, 84, 24], [62, 52, 92, 28]], legs: [[84, 11, 92, 12], [74, 9, 100, 16]]}          // taken along by the lip
  }, GUARD = {round: 38, nod: 24, arms: [[112, 62, 112, 70], [104, 60, 118, 72]], legs: [[62, 12, 82, 20], [50, 10, 92, 22]]}, TREAD = {round: 9, nod: -6, arms: [[50, 36, 40, -14], [46, 32, 46, -14]], legs: [[28, 13, 46, 30], [22, 11, 52, 30]]},
    REST = {round: 30, nod: 4, arms: [[40, -30, 22, -10], [48, -38, 18, -10]], legs: [[74, 13, 78, 4], [60, 12, 66, 6]]};      // on the snow, when it is over: they sit up, a hand behind them
  const blendIn = (a, b, t) => ({round: mix(a.round, b.round, t), nod: mix(a.nod, b.nod, t), arms: a.arms.map((v, i) => between(v, b.arms[i], t)), legs: a.legs.map((v, i) => between(v, b.legs[i], t))});
  const slerp = (a, b, k) => { const x = cross(a, b), s = len(x); return s < 1e-4 ? norm(lerp(a, b, k)) : spin(a, mul(x, 1 / s), atan2(s, dot(a, b)) * k); };
  const TRUNK = .35, WEIGH = [['chest', .36, .17], ['hip', .3, .15], ['head', .1, .12], ['knF', .08, .06], ['knB', .08, .06], ['anF', .04, .07], ['anB', .04, .07]];      // what weighs how much of it all, and how thick it is there
  const toLocal = (r, v) => [dot(v, r.x), dot(v, r.y), dot(v, r.z)], toWorld = (r, v) => add(add(mul(r.x, v[0]), r.y, v[1]), r.z, v[2]);
  // `fly`: how it is taken; `strap`: a snowboard on the feet; `ground(p)`: how far a point is above the snow (at sea nothing holds the limbs up)
  function limp(j, v, w, at, {fly, strap, over, out}) {
    const y = norm(j.rib), x = square(j.side, y), r = {x, y, z: cross(x, y), t: 0, fly, strap, over, out, lag: [0, 0, 0], guard: 0, tread: 0, wet: {}, soft: {}, seed: rnd(0, 6), rods: j.shaft ? [j.shaft] : j.poles || [], paddle: !!j.shaft}, l = q => toLocal(r, q), T = norm(sub(j.chest, j.hip));
    r.o = add(j.hip, T, L.back * TRUNK); r.v = add(v, cross(w, sub(r.o, at))); r.w = w; r.at = {T: l(T), rib: [0, 1, 0], seat: l(norm(j.seat || T)), wide: l(norm(sub(j.hiF, j.hiB))), look: l(norm(j.look)), up: l(norm(sub(j.head, j.neck))), curlF: j.curlF == null ? .3 : j.curlF, curlB: j.curlB == null ? .3 : j.curlB};
    for (const s of ['F', 'B']) { const d = (a, b) => l(norm(sub(j[b + s], j[a + s]))), f = d('el', 'ha'), up = norm(j['so' + s] || j.sole); Object.assign(r.at, {['u' + s]: d('sh', 'el'), ['f' + s]: f, ['hd' + s]: j['hd' + s] ? l(norm(j['hd' + s])) : f, ['pm' + s]: j['pm' + s] ? l(norm(j['pm' + s])) : [0, -1, 0], ['th' + s]: d('hi', 'kn'), ['h' + s]: d('kn', 'an'), ['so' + s]: l(up), ['to' + s]: l(norm(add(sub(j['to' + s], j['an' + s]), up, .0992))), ['bend' + s]: j['bend' + s] || 0}); }
    if (strap) { const m = lerp(j.anF, j.anB, .5), F = norm(sub(j.anF, j.anB)); r.at.bF = l(F); r.at.bN = l(square(j.sole, F)); r.at.bO = l(sub(m, j.hip)); }
    if (r.rods.length) r.at.rods = r.rods.map(([a, b], i) => [a, b, norm(sub(b, a)), i]).map(([a, b, d, i]) => [l(d), len(sub(b, a)), len(sub(a, j[i ? 'haB' : 'haF'])) * (dot(sub(a, j[i ? 'haB' : 'haF']), d) < 0 ? -1 : 1)]);
    r.p = j; stand(r, 0); return r;
  }
  // where every joint is now
  function stand(r, dt) {
    const {at: A, t} = r, k = step3(0, .42, t), e = t * 2 * PI + r.seed, calm = 1 - r.guard; let q = blendIn(blendIn(FLY[r.fly], GUARD, r.guard), r.over ? REST : TREAD, r.tread), arms = q.arms, legs = q.legs;
    if (!r.over) { const s = r.tread; arms = arms.map(([a, b, c, d], i) => { const p = e * .62 + i * .9; return [a + 9 * s * sin(p) + 7 * calm * (1 - s) * sin(e * 1.1 + i * 2), b + 24 * s * sin(p + 1.2), c + 10 * s * cos(p), d + 14 * s * cos(p)]; }); legs = legs.map(([a, b, c, d], i) => { const p = e * .6 + i * PI; return [a + 17 * s * sin(p) + 6 * calm * (1 - s) * sin(e * .9 + i * PI), b, c + 17 * s * sin(p - 1.1), d]; }); }
    const n = q.round * DEG / 2, to = {T: [0, cos(n), -sin(n) * .55], rib: [0, 1, 0], seat: [0, cos(2 * n), -sin(2 * n)], wide: [1, 0, 0]}, nod = q.nod * DEG, X = [1, 0, 0], Y = [0, 1, 0], Z = [0, 0, 1]; 
    to.look = norm([0, -sin(nod), cos(nod)]); to.up = norm([0, 1, .15 + .45 * max(0, sin(nod))]); const D = {}, go = (key, b) => D[key] = slerp(A[key], norm(b), k), sz = square(Z, to.seat);
    for (const key of ['T', 'rib', 'seat', 'wide', 'look', 'up']) go(key, to[key]);
    // whatever moves through water or air trails a little, the ends more than the roots
    const lag = r.lag, trail = (v, f) => norm(add(v, lag, -f)), p = {}, W3 = v => toWorld(r, v), dir = {}; ['F', 'B'].forEach((s, i) => {
      const o = i ? [-1, 0, 0] : X, [el, ha] = reach([0, 0, 0], o, Z, Y, arms[i]), [u, h, toe, so] = leg(o, sz, to.seat, legs[i]), a = dir[s] = {}; a.u = trail(go('u' + s, norm(el)), .22 * k); a.f = trail(go('f' + s, norm(sub(ha, el))), .4 * k); const hn = norm(add(norm(sub(ha, el)), Y, -.1)); a.hd = go('hd' + s, hn); a.pm = norm(lerp(A['pm' + s], norm(add(add([0, -1, 0], Z, .5), o, -.35)), k));
      a.th = trail(go('th' + s, u), .12 * k); a.h = trail(go('h' + s, h), .26 * k); const front = square(cross(cross(a.h, a.th), a.h), a.h), fore = square(add(a.th, sz, .6), a.h), open = dot(a.h, square(sz, a.th)); if (open > -.06) a.h = norm(add(a.h, square(sz, a.th), (-.06 - open) * k));      // a knee never bends the other way
      a.toe = go('to' + s, toe); a.so = go('so' + s, so); a.bend = A['bend' + s] * (1 - k); });
    // from here on in the world
    p.side = r.x; p.rib = W3(D.rib); p.seat = W3(D.seat); p.look = W3(D.look); p.hip = add(r.o, W3(D.T), -L.back * TRUNK); p.chest = add(p.hip, W3(D.T), L.back); p.neck = add(p.chest, p.rib, L.neck); const ahead = norm([r.z[0], 0, r.z[2]]); r.gaze = r.gaze ? norm(lerp(r.gaze, ahead, near(dt, .9))) : ahead; p.look = norm(lerp(p.look, r.gaze, r.tread)); p.head = add(p.neck, norm(lerp(W3(D.up), add([0, 1, 0], r.gaze, .2), .85 * r.tread)), L.head);      // once they swim or sit, the head is held by the eyes again
    const wide = square(W3(D.wide), p.seat); p.sole = r.y;
    const over = r.over, lift = (a, d, l, thick) => { const e = add(a, d, l); if (!over || !k) return e; const deep = (thick - over(e)) * k; if (deep <= 0) return e; const n = r.out, v = sub(e, a), up = dot(v, n), flat = sub(v, mul(n, up)), h = min(up + deep, l * .97), m = len(flat); const side = add(flat, square(add(r.y, r.x, .3), n), .25 * l * step3(.3 * l, 0, m)); return add(add(a, side, sqrt(max(0, l * l - h * h)) / (len(side) || 1)), n, h); };      // a limb that would go into the snow lies on it
    // no limb turns faster than somebody can move it, whatever it hits
    const calmly = (key, a, e, l) => { const to = toLocal(r, norm(sub(e, a))), was = r.soft[key]; if (!was) { r.soft[key] = to; return e; } const far = acos(clamp(dot(was, to), -1, 1)); r.soft[key] = norm(slerp(was, to, far < 1e-4 ? 1 : min(near(dt, 22), 9 * dt / far))); return add(a, W3(r.soft[key]), l); };
    let bd = null; if (r.strap) { const f = mix(r.fly === 'sit' ? 1 : 0, 1, r.tread), a = legs[0][0] * DEG, b = legs[0][2] * DEG, tk = add(mul(to.seat, -cos(a)), sz, sin(a)), sh = add(mul(to.seat, -cos(a - b)), sz, sin(a - b)), o = add(mul(tk, L.thigh * .98), sh, L.shin * .98), N = norm(add(mul(sh, -1), to.seat, .15 * f)); bd = {o: add(p.hip, W3(lerp(A.bO, o, k))), F: W3(norm(lerp(A.bF, X, k)))}; bd.N = square(W3(norm(lerp(A.bN, N, k))), bd.F); if (over) { const down = min(...[-.72, 0, .72].map(q => over(add(add(bd.o, bd.F, q), bd.N, -.13)))); if (down < 0) bd.o = add(bd.o, r.out, -down * k); } p.board = bd; }
    ['F', 'B'].forEach((s, i) => { const m = i ? -1 : 1, a = dir[s]; p['s0' + s] = p['sh' + s] = add(add(add(p.chest, p.rib, L.up), r.x, m * L.across), cross(r.x, p.rib), -.006); const sh = p['s0' + s], el = calmly('u' + s, sh, lift(sh, W3(a.u), L.upper, .05), L.upper), ha = calmly('f' + s, el, lift(el, W3(a.f), L.fore, .05), L.fore); hold(p, s, ha, el); const turned = carry(W3(a.f), norm(sub(p['ha' + s], p['el' + s])), W3(a.hd)); p['hd' + s] = turned; p['pm' + s] = W3(a.pm); p['curl' + s] = r.rods.length ? 1 : mix(A['curl' + s], .22 + .5 * r.guard * (1 - r.tread), k);
      const hi = p['hi' + s] = add(p.hip, wide, m * L.hips);
      if (bd) { const an = add(bd.o, bd.F, m * .26), toe = square(add(cross(bd.F, bd.N), bd.F, m * .1), bd.N), v = sub(an, hi), far = (L.thigh + L.shin) * .995, d = len(v); foot(p, s, d > far ? add(hi, v, far / d) : an, toe, bd.N, add(W3(a.th), toe, .5)); p['so' + s] = bd.N; p['bend' + s] = a.bend; return; }
      const kn = p['kn' + s] = calmly('th' + s, hi, lift(hi, W3(a.th), L.thigh, .06), L.thigh), an = p['an' + s] = calmly('h' + s, kn, lift(kn, W3(a.h), L.shin, .07), L.shin), was = W3(a.h), is = norm(sub(an, kn)), so = carry(was, is, W3(a.so)); p['so' + s] = so; p['to' + s] = add(add(an, square(carry(was, is, W3(a.toe)), so), .138), so, -.0992); p['bend' + s] = a.bend; });
    if (A.rods) { const rods = A.rods.map(([d, l, back], i) => { const s = i ? 'B' : 'F', g = add(p['ha' + s], p['hd' + s], .07 * k), free = norm(add(add([0, -.5, 0], r.v, -.1), p['fo' + s] || [0, 0, 0], .1)), want = norm(lerp(W3(d), free, step3(0, .5, t))), a = add(g, want, back); let b = add(a, want, l); if (r.level) { const h = r.level(b); if (h > 0) b = add(b, [0, 1, 0], h); } if (over) { const h = .02 - over(b); if (h > 0) b = add(b, r.out, h); } const e = norm(sub(b, a)); return [a, add(a, e, l), e]; }); if (r.paddle) p.shaft = rods[0]; else p.poles = rods; }
    p.go = r.v; r.p = p; return p;
  }
  const carry = (a, b, v) => { const k = cross(a, b), c = dot(a, b); if (c < -.999) return v; return add(add(mul(v, c), cross(k, v)), k, dot(k, v) / (1 + c)); };
  // the trunk goes on for a moment: `force(p, v, thick)` is what pushes at a place that moves with v, for each share of the weight; `aim` turns it (cross products of where it is and where it should be)
  function tumble(r, dt, force, aim, still) {
    let F = [0, -G, 0], M = aim; for (const [k, m, thick] of WEIGH) { const q = sub(r.p[k], r.o), f = force(k, r.p[k], add(r.v, cross(r.w, q)), thick); if (!f) continue; F = add(F, f, m); M = add(M, cross(q, f), m / .2); }
    r.v = add(r.v, F, dt); r.w = mul(add(r.w, M, dt), exp(-still * dt)); const fast = len(r.w); if (fast > 7) r.w = mul(r.w, 7 / fast); r.o = add(r.o, r.v, dt);
    if (fast > 1e-4) { const k = mul(r.w, 1 / fast), a = min(fast, 7) * dt; r.y = norm(spin(r.y, k, a)); r.x = square(spin(r.x, k, a), r.y); r.z = cross(r.x, r.y); } r.t += dt; stand(r, dt);
  }
  // which fall it is: one that belongs to what is wrong with the day, and not the same one twice
  const oneOf = (pool, last) => { const p = pool.filter(k => k !== last), q = p.length ? p : pool; return q[floor(random() * q.length)]; };

  /* ---- the sea ---- */
  // how it goes wrong: [seconds from the first sign until they are off, nose up or down, where the body is thrown before that (ahead, to the beach)],
  // then how the body leaves (share of the speed, up, out to the beach, how it turns over: ahead, to the beach; about which height) and the board (the same, and how it spins)
  const FALLS = {
    catch: [[.45, -.32, .24, .03], [.5, 1.5, .3, 2.7, .3, 0], [.12, 1, -.2, 4, .5, 1.5], 'dive'],        // the nose digs into a bump and the board stops
    pearl: [[1.45, -.5, .2, .05], [.6, 1.3, 1, 2.6, .5, 0], [.3, 4.4, .4, 7, 1, 1.5], 'dive'],             // too steep: the nose goes under on the way down, and the board stands up behind
    over: [[1.35, .14, -.05, .16], [.55, 1.6, 4, -.4, 3.4, .9], [.6, 2.2, 4.9, 2, 6, 2], 'ball'],           // the lip takes them along
    lift: [[.75, .62, -.26, -.05], [.5, 1.5, -1.5, -1.7, -.8, .7], [.4, 4, -3, -7, -2, 3], 'sit'],     // the wind from the land gets under the board
    white: [[1, .05, -.14, .1], [.75, 1.6, 2.4, -1.8, .9, .8], [1.1, 1.8, 2.8, 2, 1.5, 3], 'sit'],     // the white water comes from behind and takes the feet
    slide: [[.6, .03, -.08, -.2], [.85, .9, -.3, -.5, -2.2, .8], [.8, .7, 2.2, 0, 1.5, 9], 'side']        // the tail lets go in the turn
  };
  const WET = {'onshore+': ['catch', 'white', 'catch'], 'cross+': ['catch', 'slide'], 'wind+': ['catch', 'white'], 'offshore+': ['lift'], 'size+': ['over', 'pearl'], 'push+': ['pearl', 'over'], 'period+': ['pearl', 'over'], 'period-': ['white', 'catch'], 'push-': ['white'], 'size-': ['white']};
  function sea(name) {
    const S = {b: BOARDS[name] || BOARDS.Shortboard, name, t: 0, T: 0, H: 1, hol: .5, c: 3, amp: .02, wind: .2, grey: 0, wx: 0, wz: 0, px: -2, cam: 0, trouble: null, mode: 'go', soft: {}, trail: [], fade: 1, camH: 1, mess: 0, lump: 0, clear: 1};
    let goal = null, rag = null, free = null, steps = null, spat = 0;
    const Ls = () => S.H * .8 + .8, part = x => { const u = x / Ls(), a = sin(u * 1.15 + S.T * .32 + 1) + .62 * sin(u * 2.35 - S.T * .47); return S.mess * step3(.3, 1.15, a) * (1 - S.clear * exp(-(((x - R.x - .4) / (1.1 + .9 * Ls())) ** 2))); };
    const peel = x => { const d = (x - S.px) / Ls(), c = d > 0 ? .5 / (1 + .2 * d + .035 * d * d) : .5 - .8 * d; return c < 1.1 ? mix(c, 1.1, part(x)) : c; };
    const ease = x => 1 - .75 * S.clear * exp(-(((x - R.x - .4) / (1.8 + 1.2 * Ls())) ** 2));
    const gone = x => max((S.px - x) / Ls() - 1.5, 0), spent = x => step3(.3, 7.5, gone(x)), lag = x => { const u = gone(x); return u ? S.H * (.06 * u * u / (1 + .08 * u) + .16 * step3(0, 2.5, u) * (sin(x * .8 / Ls() + 1) + .6 * sin(x * 1.9 / Ls()))) : 0; };      // (the same as in WAVE)
    const tall = x => { const d = max((x - S.px) / Ls() - 1.5, 0) * .13, k = .6 + .5 * S.H; return (1 - .86 * step3(0, 5, gone(x)) - .11 * step3(4, 9, gone(x))) * (.45 + .55 / (1 + d * d)) * (1 + .04 * sin(x * .9 / k) + .022 * sin(x * 2.1 / k + 1) + S.mess * ease(x) * (.1 * sin(x * 1.5 / k + S.T * .5) + .06 * sin(x * 3.7 / k - S.T * .8))); };
    const sum = (l, x, q) => l.reduce((a, [k, m, w, f, h]) => a + h * sin(x * k + q * m + S.T * w + f), 0), bump = (x, q) => S.amp * sum(CHOP, x, q) + S.lump * sum(LUMP, x, q);
    const zAt = (x, s) => look(s, peel(x), S.hol)[0] * S.H * tall(x) - lag(x);
    const sOf = (x, z) => { z += lag(x); const h = S.H * tall(x), b = min(.6, peel(x)); let a = 0, c = 1; for (let i = 0; i < 13; i++) { const m = (a + c) / 2; if (look(m, b, S.hol)[0] * h > z) a = m; else c = m; } return (a + c) / 2; };
    const ground = (x, z, rough = 1) => { const s = sOf(x, z); z += lag(x); const h = S.H * tall(x), i = s * (NS - 1), k = min(NS - 2, floor(i)), arc = mix(ARC[k], ARC[k + 1], i - k) * S.H, over = z > look(0, .3, S.hol)[0] * h ? z - look(0, .3, S.hol)[0] * h : 0; return look(s, min(.6, peel(x)), S.hol)[1] * h + (rough ? bump(x, arc - over - S.c * S.T) * ease(x) * rough : 0); };
    // the water where the wave has broken too, as it is drawn: whoever fell and the loose board lie in that
    const level = (x, z) => { const b = peel(x), t = step3(.6, 1.25, b), g = ground(x, z); if (!t) return g; z += lag(x); const h = S.H * tall(x), c = max(b, 1.25); let a = 0, e = 1; for (let i = 0; i < 11; i++) { const m = (a + e) / 2; if (look(m, c, S.hol)[0] * h > z) a = m; else e = m; } return mix(g, look((a + e) / 2, c, S.hol)[1] * h, t); };
    const arcAt = (x, z) => { const i = sOf(x, z) * (NS - 1), k = min(NS - 2, floor(i)); return mix(ARC[k], ARC[k + 1], i - k) * S.H; };
    const flat = () => S.H < .22;
    const aim = f => { const on = f.onshore || 0, cr = f.cross || 0, off = f.offshore || 0, p = f.period == null ? 9 : f.period, H = (f.size || 0) < .2 ? .02 : clamp(f.size * 1.05, .05, 5.4), mess = H < .1 ? 0 : clamp((on + cr * .6 - 4.5) / 15 + (on > 5 ? clamp((8 - p) / 5) * .16 : 0));
      return {H, mess, lump: mess * .052 * (.4 + .6 * min(1.7, H)), hol: clamp((p - 6.5) / 6) * clamp(1 - on / 13) * clamp(.35 + H * .5) * .95, wind: clamp((on + cr * .75 + off * .22) / 22), grey: clamp(max((on + cr * .6 - 5) / 9, (on + cr + off - 15) / 7)), wx: -cr * .5, wz: (on - off) * .5, amp: (.006 + .05 * clamp((on + cr * .75 + off * .15) / 22) + .04 * mess) * (.45 + .55 * min(1.3, H))}; };
    const R = {x: 0, z: 0, th: .5, S: 3, w: 0, y: 0, vy: 0, vx: 3, vz: 0, pit: 0, vp: 0, rol: 0, vr: 0, N: [0, 1, 0], U: [0, 1, 0], F: [1, 0, 0], B: [0, 1, 0], O: [0, 0, 0], crouch: .3, stand: 0, air: 0, load: 1, stroke: 0};
    const beach = h => { S.edge = 5.2 + 1.7 * h; S.stand = [0, .7 * .075 + .075 * 2, S.edge + 2.7]; };      // where the sand begins, and who stands on it
    function begin() {
      S.t = 0; beach(goal.H); S.mode = S.trouble === 'empty' ? 'empty' : S.b.paddle && flat() ? 'glide' : S.trouble === 'weak' || flat() ? 'weak' : 'go'; S.fell = 0; S.set = 1; S.clear = S.mode === 'empty' ? 0 : 1; rag = free = null; S.pw = null; S.pv = 0; S.trail = []; S.surge = S.cling = 0; S.fans = [[], []]; S.crowns = []; S.lap = null; S.az = null; S.sink = 0; S.foams = []; S.jets = []; S.soft = {}; drops.clear(); clots.clear(); surge.clear(); mists.clear(); S.falls = rnd(3.7, 5.3); S.hit = null; S.high = S.near = S.kick = S.flew = S.power = 0; S.fly = null; S.full = 0; S.swung = {side: 0, at: -9}; S.how = oneOf(S.pool || ['catch'], S.how); S.k = S.tip = S.slow = S.slowed = 0; S.lean = [0, 0]; spat = foam = 0; S.side = 1; S.top = 6; S.ph = rnd(-.7, .7); S.wh = rnd(0, 6);
      Object.assign(R, {x: 0, th: .5, S: 3, w: 0, vy: 0, vx: 3, vz: 0, pit: 0, vp: 0, rol: 0, vr: 0, crouch: .3, stand: S.b.paddle ? 1 : 0, air: 0, load: 1, stroke: 0, lead: 0, slip: 0, pump: 0, sinks: 0, was: null, mean: null, reach: 0, work: 0, press: 0});
      S.px = -Ls() * (S.mode === 'weak' ? 4.4 : S.mode === 'empty' ? 1.2 : 3); S.c = .62 * sqrt(G * 1.35 * S.H) + .6; if (flat()) S.c = .15;
      R.z = S.mode === 'weak' ? S.H * 2.4 + 1.2 : S.mode === 'glide' ? 1.5 : zAt(0, 5.7 / 12); R.y = ground(R.x, R.z); S.cam = R.x; S.camH = S.H; S.off = S.mode === 'weak' || flat() ? 0 : 1.05; const a = S.b.foot; steps = [{a, from: a, k: 1}, {a: a + TUNE.stance, from: a + TUNE.stance, k: 1}];
      settle(); S.from = R.x; S.airs = 0; S.pace = SEA.pace * (3.3 + sqrt(S.H));
    }
    // the board finds its place on the water before anybody looks: set down by a sum it came up out of the sea and dropped back in the first half second
    function settle() {
      if (S.mode === 'empty') return; const far = S.px - R.x; Object.assign(R, {lift: 0, vg: 0, yg: null, N: [0, 1, 0], U: [0, 1, 0], F: [1, 0, 0], B: [0, 1, 0]});
      for (let i = 0; i < 60; i++) { S.t = 0; step(STEP); S.px = R.x + far; } S.t = 0; R.stroke = 0; R.run = 0; S.over = 0; S.cam = R.x; S.trail = []; S.fans = [[], []]; S.crowns = []; S.foams = []; S.jets = []; S.surge = S.cling = 0; S.soft = {}; for (const all of [drops, clots, surge, mists]) all.clear();
    }
    function fall() {
      const [, [keep, up, out, a, b, pin], [keep2, up2, out2, a2, b2, turn], fly] = FALLS[S.how], f = [cos(R.th), 0, sin(R.th)], r = () => rnd(.8, 1.25), big = .55 + .45 * sqrt(S.H), over = (x, y) => add(mul(cross([0, 1, 0], f), x * r()), [y * r(), 0, 0]);
      rag = limp(pose(0), [R.vx * keep, up * big * r(), R.vz * .4 + out * big * r()], over(a, b), add(R.O, [0, pin, 0]), {fly}); rag.face = fly === 'dive' ? f : fly === 'sit' ? mul(f, -.9) : null; rag.level = p => level(p[0], p[2]) - p[1]; S.fell = S.t; S.mode = 'down';
      free = {o: R.O, v: [R.vx * keep2, up2 * big * r(), R.vz * .4 + out2 * big * r()], F: R.F, N: R.B, w: add(over(a2, b2), [0, turn * r() * S.side, 0])}; burst(add(R.O, R.F, S.b.l * .3), S.how === 'pearl' || S.how === 'catch' ? 130 : 70, 2.8, .032);
    }
    const burst = (p, n, v, size) => {      // fine drops with a few heavy ones in it, the lumps they tear off, and mist
      for (let i = 0; i < n * 1.6; i++) { const a = rnd(0, 6.28), k = random(), r = (.25 + .5 * k) * v, big = random() ** 5; drops.add(add(p, [cos(a) * .25, .03, sin(a) * .25]), [R.vx * .25 + cos(a) * r, (.35 + 1.1 * k) * v, sin(a) * r - S.c * .3], size * (.3 + 1.5 * big), rnd(.35, .9), .5 + .45 * big); }
      for (let i = 0; i < n * .22; i++) { const a = rnd(0, 6.28), k = random(), r = (.2 + .45 * k) * v; clots.add(add(p, [cos(a) * .2, .02, sin(a) * .2]), [R.vx * .25 + cos(a) * r, (.3 + .8 * k) * v, sin(a) * r - S.c * .3], rnd(.07, .2), rnd(.3, .7), .9); } };
    /* A body goes into the water: a crown stands up round it and leans the way it came, the hole it made closes about a third of a second
       later in truth, but on the stage that column looked like a splash that came too late: it goes up with the crown, and white water is left lying. `how`: 1 for a trunk at five metres a second */
    function splash(p, v, how) {
      const go = [v[0] * .32, 0, v[2] * .32]; if (how > .3) { S.crowns.push({p, go, how, t: .035, seed: rnd(0, 9)}); if (S.crowns.length > 5) S.crowns.shift(); S.foams.push({x: p[0], z: p[2], vx: v[0] * .15, r: .35 + .75 * how, t: 0, seed: floor(rnd(1, 40))}); if (S.foams.length > 6) S.foams.shift(); }
      if (how > .65) S.jets.push({p, go, how, t: 0, n: 12});
      for (let i = 0; i < 75 * how; i++) { const a = rnd(0, 6.28), k = random(), up = (1 + 3.1 * k) * sqrt(how), r = (.5 + 1.3 * random()) * sqrt(how); clots.add(add(p, [cos(a) * .24 * how, .02, sin(a) * .24 * how]), [go[0] + cos(a) * r, up, go[2] + sin(a) * r - S.c * .25], rnd(.08, .26) * (.6 + .4 * how), rnd(.35, .85), .95); }
      for (let i = 0; i < 230 * how; i++) { const a = rnd(0, 6.28), k = random(), up = (1.2 + 4.4 * k) * sqrt(how), r = (.5 + 2 * random()) * sqrt(how); drops.add(add(p, [cos(a) * .3 * how, .03, sin(a) * .3 * how]), [go[0] + cos(a) * r, up, go[2] + sin(a) * r - S.c * .25], random() < .08 ? rnd(.03, .06) : rnd(.008, .026), rnd(.5, 1.2), rnd(.6, .95)); }
      for (let i = 0; i < 14 * how; i++) mists.add(add(p, [rnd(-.4, .4), rnd(.1, .5), rnd(-.4, .4)]), [go[0] + rnd(-.8, .8), rnd(.6, 2.4), go[2] + rnd(-.8, .8) - S.c * .25], rnd(.22, .5), rnd(.8, 1.8), rnd(.2, .42));
    }
    function settleWater(dt) {
      for (const c of S.crowns) { c.t += dt; c.p = add(c.p, [0, 0, -S.c * .25 * dt]); } S.crowns = S.crowns.filter(c => c.t < .72);
      for (const f of S.foams) { f.t += dt; f.x += f.vx * dt; f.z -= S.c * .25 * dt; f.vx *= 1 - dt; } S.foams = S.foams.filter(f => f.t < 3.4);
      for (const q of S.jets) { q.t += dt; q.p = add(q.p, [0, 0, -S.c * .25 * dt]); if (q.t < 0) continue; for (q.n += dt * 620; q.n > 1; q.n--) { const w = 1 - q.t / .28, up = (2.6 + 2.6 * Math.pow(random(), .6)) * sqrt(q.how) * (.35 + .65 * w), at = [q.p[0] + q.go[0] * .2 + rnd(-.09, .09), ground(q.p[0], q.p[2]), q.p[2] + rnd(-.09, .09)], go = [q.go[0] * .3 + rnd(-.3, .3), up, rnd(-.3, .3) - S.c * .25]; random() < .55 ? clots.add(at, go, rnd(.07, .19), rnd(.4, .8), .95) : drops.add(at, add(go, [rnd(-.6, .6), rnd(0, 1.2), rnd(-.6, .6)]), rnd(.01, .04), rnd(.5, 1.1), .9); } } S.jets = S.jets.filter(q => q.t < .28);
    }

    /* Pumping: the board is swung up and down the face in a rhythm, and every swing that comes in time gives a push. `S.power`, 0 to 1, is what has been pumped up: once it is full the next way up goes over the lip. It leaks away slowly */
    function rhythm(dt, st) {
      const w = S.swung, side = st > .16 ? 1 : st < -.16 ? -1 : 0; if (side && side !== w.side) { const d = S.t - w.at; if (w.side && d > .22 && d < 1.7) { const good = 1 - .5 * step3(1, 1.7, d); S.kick = min(2.4, S.kick + SEA.kick * good); S.power = min(1, S.power + SEA.charge * good); } w.side = side; w.at = S.t; }
      const k = min(S.kick, dt * 3.4); S.kick -= k; R.S = min(11, R.S + k); if (S.power < 1) S.power = max(0, S.power - .05 * dt); else if ((S.full = (S.full || 0) + dt) > 6) S.power = S.full = 0;
    }
    // over the lip with that speed: the board leaves the water, and comes down on the face again a little ahead of where it broke
    function takeOff() {
      const up = clamp(4.6 + .4 * (R.S - 5), 4.6, 6); S.power = S.full = 0; S.fly = {t: 0, th: -.35, z: R.z, long: 2 * up / 7.6, k: 0, twist: 0, way: 1}; R.vy = up; S.slowed = S.t; S.slow = S.fly.long * .5; S.slowTo = .7; burst([R.x, R.y, R.z], 46, 2.4, .03);
    }
    function flies(dt, st) {      // left (or nothing) and the board stays where it points, right and its nose comes down; on the way down it helps a little
      const f = S.fly; f.t += dt; const v = f.t / f.long; f.twist = 2 * PI * step3(.1, .88, v); f.k = step3(.08, .26, v) * (1 - step3(.66, .86, v));      // (once round, towards the beach, with the board pulled up under them)
      f.th = clamp(f.th + (2.4 * step3(.3, .7, v) + (st > 0 ? 1.7 : 1.3) * st) * dt, -1.1, 1); R.z = mix(f.z, zAt(R.x, 4.75 / 12), step3(.2, 1.05, v)) - .5 * S.H * v * (1 - v);
    }
    function lands() { const f = S.fly; S.fly = null; S.slowTo = null; S.flew = f.t; S.airs = (S.airs || 0) + 1; burst([R.x, R.y, R.z], 60, 2.2, .032); if (f.th < -.3) { S.hit = S.how = 'over'; S.falls = S.t - .55; S.held = 5.2; } else { R.S = max(R.S * .92, 5.4); R.th = max(R.th, .1); } }
    function step(dt) {
      if (sight) { sight.at = S.cam; } S.t += dt; S.T += dt; const e = near(dt, 2.4), f = goal; for (const k of ['H', 'hol', 'wind', 'grey', 'wx', 'wz', 'amp', 'mess', 'lump']) S[k] = mix(S[k], f[k], e); S.camH = mix(S.camH, S.H, near(dt, 1.6)); S.off = mix(S.off, S.mode === 'down' ? .25 : S.mode === 'weak' || flat() ? 0 : 1.05, near(dt, 4));
      if (!flat()) S.c = mix(S.c, .62 * sqrt(G * 1.35 * S.H) + .6, e);
      const h = S.H, uw = S.c * (1 - .5 * clamp(R.y / max(h, .3)));
      if (S.mode === 'empty') {      // the waves come in sets: one breaks along the beach, goes down, and the next one is there
        R.vx = 0; S.px += dt * 2.3; const v = S.px / 24; S.set = v > .62 ? 1 - .72 * step3(.62, .95, v) : mix(S.set, 1, near(dt, .7)); if (v > 1) S.px = -Ls() * 3.2; S.H = f.H * S.set; beach(f.H); R.x = 0; R.z = h; }
      else if (S.mode === 'glide') { R.stroke += dt * .62; const pull = max(0, sin(R.stroke * 2 * PI)); R.S = mix(R.S, 1.1 + pull * 1.1, near(dt, 1.6)); R.th = .16 * sin(S.t * .35) + .12; R.w = .056 * cos(S.t * .35); R.vx = R.S * cos(R.th); R.vz = -(R.z - 1.5) * .3; R.x += R.vx * dt; R.z += R.vz * dt; }
      else if (S.mode === 'weak') {      // it paddles for the wave, and the wave goes by under it
        const eager = step3(-1.6 * h - .8, .4 * h, R.z); R.stroke += dt * (.35 + 1.15 * eager); R.S = 1 + .9 * eager; const lift = clamp(-(ground(R.x, R.z + .3, 0) - ground(R.x, R.z - .3, 0)) / .6, 0, 1); R.vx = .9 + .5 * eager; R.vz = flat() ? 0 : -(S.c - .55) * (1 - lift * .52); R.x += R.vx * dt; R.z += R.vz * dt; R.th = mix(R.th, .75, near(dt, 1)); R.w = 0; S.px += dt * 1.5;
        if (R.z < -3 * h - 1.6 || R.x > 400) S.over = 1; }
      else if (S.mode === 'go') {
        const t = S.t; R.stroke += dt * 1.5; R.stand = S.b.paddle ? 1 : step3(DROP + .1, DROP + .65, t); const tx = R.x;
        if (t < DROP) { R.vx = mix(2.6, 4.6 + h * .5, step3(0, DROP, t)); R.S = R.vx + 1; R.x += R.vx * dt; const z = zAt(R.x, mix(6.1, 5.35, step3(0, DROP, t)) / 12); R.vz = (z - R.z) / dt; R.z = z; R.th = mix(.75, .62, t / DROP); S.zt = z; }
        else {
          // one lap: a long turn at the bottom, up the face, round under the lip, and down again with the speed for the next one; not every one goes as high
          const u = t - DROP, first = 1 - step3(.7, 2, u), mid = mix(4.75, 4.3, S.b.line * 2), beat = S.b.beat * (TUNE.turns + .3 * S.mess) * (.92 + .16 * min(2.5, h)), q = S.lap = (S.lap == null ? .08 + .04 * sin(S.ph) : S.lap) + (u > .7 ? dt / beat : 0), lap = q % 1, k = S.k = (S.trouble === 'wild' || S.hit) && t > S.falls ? clamp((t - S.falls) / FALLS[S.how][0][0]) : 0, mine = helm.on && !k, st = mine ? helm.at * step3(.1, 1.3, u) : 0, hi = mine ? sOf(R.x, R.z) * 12 : 0;
          /* Every third lap is worked for speed instead: a few short ups and downs in the upper half of the face, some 1.3 s each. What the legs do then goes by where the board
             is on the wave (`low` further down): bent at the top, straight by as much as it has come down, bent again on the way up. */
          const works = q => S.b.pump && floor(q) % 3 === 1, goes = q => { const l = q % 1; return works(q) ? step3(0, .2, l) * (1 - step3(.84, 1, l)) * (.5 - .4 * cos(2 * PI * max(2, Math.round(beat / 1.3)) * l)) : [1, .62, .9, .74][floor(q) % 4] * step3(.16, .56, l) * (1 - step3(.6, 1, l)); };
          /* The body goes first: eyes and shoulders turn to where the line is going next, the hips follow, and the board comes round after them.
             So the body is told the turn that is still to come: how fast the line ahead changes its way, `ahead` seconds from now. */
          const plan = v => { const u2 = u + v, q2 = q + (max(0, u2 - .7) - max(0, u - .7)) / beat; return zAt(R.x, clamp(mix(mid + S.b.line * (-2.1 + 4.4 * goes(q2)) * (1 - .3 * S.mess), 3.3, 1 - step3(.7, 2, u2)), 2.9, 5.85) / 12); };
          const ahead = TUNE.ahead - .5 * S.mess, way = v => asin(clamp(((.95 - .6 * S.mess) * (plan(v + .08) - plan(v - .08)) / .16 + uw) / max(R.S, 2), -.6, .97)), coming = (way(ahead + .14) - way(ahead - .14)) / .28;
          let s = mix(mid + S.b.line * (-2.1 + 4.4 * goes(q)) * (1 - .3 * S.mess), 3.3, first), top = 5.85, low = 2.9, quick = 0;
          // on the way to a fall the line is the fall's: up to the lip and straight down, up to where the lip takes them, or on until the white water is there
          if (S.hit) s = S.held; if (!k) S.side = R.w < 0 ? -1 : 1; else { const [, tip, ahead, out] = FALLS[S.how][0], go = step3(.35, 1, k); S.tip = tip * (S.how === 'pearl' ? step3(.66, 1, k) : go); S.lean = [ahead * go, out * go];
            if (S.how === 'pearl') { s = mix(s, mix(5.9, 2.5, step3(.46, .6, k)), step3(0, .2, k)); top = 5.9; low = 2.5; quick = 2.4 * step3(.4, .6, k); } else if (S.how === 'over') { s = mix(s, 6.5, step3(0, .3, k)); top = 6.5; quick = 1.5; } else if (S.how === 'lift') s = mix(s, 5.7, step3(0, .5, k)); else if (S.how === 'white') s = mix(s, 3.4, step3(0, .5, k));
            if (S.how === 'over' || S.how === 'white') { S.px = mix(S.px, R.x + Ls() * (S.how === 'over' ? .55 : 1.25), near(dt, 7 * k)); S.clear = 1 - .9 * step3(.2, .9, k); } if (S.how === 'catch') R.S *= 1 - 2.6 * go * dt; if (!S.slowed && k > 1 - .13 / FALLS[S.how][0][0]) { S.slowed = 1; S.slow = 1.25; } }
          const zt = mine ? R.z : mix(S.zt, zAt(R.x, clamp(s, low, top) / 12), near(dt, k ? 30 : 14 - 7 * S.mess)), vt = clamp((zt - S.zt) / dt, -6, 6); S.zt = zt;
          const d = .22, hx = (ground(R.x + d, R.z, 0) - ground(R.x - d, R.z, 0)) / (2 * d), hz = (ground(R.x, R.z + d, 0) - ground(R.x, R.z - d, 0)) / (2 * d), drag = .034 + .04 / (h + .3), keep = S.b.keep * clamp((7.5 - R.S) / 3);
          const pull = -G * (hx * cos(R.th) + hz * sin(R.th)) / (1 + hx * hx + hz * hz); R.S = clamp(R.S + (pull - drag * R.S * R.S + keep) * dt, 1.8, 13);
          const wild = S.trouble === 'wild' ? clamp(u / 2) : 0, to = S.fly ? S.fly.th : mine ? asin(clamp((uw * mix(mix(.97, SEA.lift, step3(1, 8, u)), 1, max(step3(0, .3, abs(st)), step3(5.2, 5.7, hi))) + st * .86 * R.S * (st > 0 ? clamp((hi - 2.95) / .8) : S.power >= 1 ? 1 : clamp((5.8 - hi) / .7))) / max(R.S, 2), -.86, .97)) : asin(clamp((2.2 * (zt - R.z) + (.95 - .6 * S.mess * (k ? 0 : 1)) * vt + uw) / max(R.S, 2), -.6, .97)) + wild * .05 * sin(t * 2.9 + S.wh), w = clamp((to - R.th) * (k ? 5 : 4 - 1.9 * S.mess), -S.b.turn - quick, S.b.turn + quick) ;  if (mine) rhythm(dt, st); R.pump = mix(R.pump, k || S.trouble === 'wild' && t > S.falls - .8 ? 0 : mine ? (.55 + .45 * (S.b.pump || 0)) * step3(.12, .5, abs(st)) : works(q) ? S.b.pump * step3(0, .16, lap) * (1 - step3(.84, 1, lap)) : 0, near(dt, 6)); R.S = min(13, R.S + (mine ? SEA.pump : 1.5) * R.pump * clamp(-(R.sinks || 0) / 1.2) * dt); R.w = mix(R.w, w, near(dt, S.fly ? 10 : k ? 7 : 5)); R.lead = mix(R.lead || 0, clamp(mix(coming * (1 + .8 * S.mess) / 1.5, (.55 * w + .45 * R.w) / 2.1, mine ? 1 : step3(0, .4, k)), -1, 1), near(dt, 9)); R.th += R.w * dt;
          R.vx = R.S * cos(R.th) + R.w * R.S * .035 * sin(R.th); R.vz = R.S * sin(R.th) - uw - R.w * R.S * .035 * cos(R.th); R.x += R.vx * dt; R.z += R.vz * dt; if (!S.fly) R.z = clamp(R.z, zAt(R.x, max(6.05, top) / 12), zAt(R.x, min(2.6, low) / 12)); if (!mine) S.px = max(S.px, mix(S.px + R.vx * dt * step3(0, .6, u), R.x - Ls() * mix(1.1, .84, S.hol), near(dt, 2.2)));
          /* Whoever rides it themselves has a wave that breaks at its own pace behind them. The foot of the wave and the lip turn the board round by themselves (`to` above), so it can be thrown from one to
             the other as hard as anybody likes. What ends a ride: the white water, which comes to whoever is slow, standing at the lip where it throws, and coming down from the air with the nose still up. */
          if (mine) { const gap = (R.x - S.px) / Ls(), ran = R.x - S.from; S.px += dt * step3(0, 1, u) * max(0, S.pace * (1 + .10 * sin(t * .37) + .06 * sin(t * .91 + 2) + min(.4, ran * SEA.harder)) + 2.6 * max(0, gap - 1.75)); S.near = gap < .5 && !S.fly ? S.near + dt : 0; S.high = hi > 5.4 && !S.fly && gap < 2.5 && st < .12 && S.power < 1 ? S.high + dt : max(0, S.high - 2 * dt);
            if (S.fly) flies(dt, st); else if (hi > 5.45 && st < -.12 && S.power >= 1 && u > 2) takeOff();
            if (u > 1.5 && !S.hit) { S.hit = S.near > .35 ? 'white' : S.high > 2 ? 'over' : null; if (S.hit) { S.how = S.hit; S.falls = t - dt; S.held = hi; } } }
          if (R.x > (helm.on ? 9000 : 2500)) S.over = 1; if (k >= 1) fall();
          // the best turn of a while, or the toes over the nose, is worth a second look
          const hard = abs(R.w * R.S); S.top = max(S.top * (1 - .06 * dt), hard); if (!S.trouble && !helm.on && t > 4.2 && t > S.slowed && (S.b.walk ? steps[1].a > .6 && steps[1].k >= 1 : hard > S.top * .93 && hard > 7)) { S.slow = S.b.walk ? 1.2 : .95; S.slowed = t + 8.5; }
        }
        if (t < DROP) S.px = mix(S.px, R.x - Ls() * 1.75, near(dt, 1.6));
      } else if (S.mode === 'down') { S.px += dt * 3.6; S.clear = mix(S.clear, 0, near(dt, 2)); ragdoll(dt); if (S.t - S.fell > (helm.on ? 3 : 3.6)) S.over = 1; }

      if (S.mode !== 'down' && S.mode !== 'empty') {      // the board on the water: it is carried, falls when the water drops away, and pitches over the bumps
        const wild = S.trouble === 'wild' ? 1.15 : .8, d = S.b.l * .3, slips = S.k && S.how === 'slide' ? S.side * 1.5 * step3(.1, 1, S.k) : S.mode === 'go' ? S.b.slip * clamp(R.w * R.S / 8, -1.4, 1.4) * R.stand : 0; R.slip = spring(S, 'slip', slips, 1.9 - .7 * (S.b.loose || 0), .62 - .4 * (S.b.loose || 0), dt); const seen = R.th + R.slip + (S.fly ? S.fly.twist : 0), c0 = cos(seen), s0 = sin(seen), base = ground(R.x, R.z, .12) + .012, a = ground(R.x + c0 * d, R.z + s0 * d) - ground(R.x - c0 * d, R.z - s0 * d), a0 = ground(R.x + c0 * d, R.z + s0 * d, 0) - ground(R.x - c0 * d, R.z - s0 * d, 0), o = ground(R.x - s0 * .22, R.z + c0 * .22) - ground(R.x + s0 * .22, R.z - c0 * .22), o0 = ground(R.x - s0 * .22, R.z + c0 * .22, 0) - ground(R.x + s0 * .22, R.z - c0 * .22, 0);
        // where the water stands higher along the board than the board does (a hollow face, a chop under the tail), it carries it up
        let over = 0; for (const e of [-.46, -.33, -.2, .33, .46]) { const l = e * S.b.l, w = ground(R.x + R.F[0] * l, R.z + R.F[2] * l) - base - R.F[1] * l - R.B[1] * rockAt(l); if (w > over) over = w; }
        R.lift = mix(R.lift || 0, clamp(over - .025, 0, .45), near(dt, 4)); const at = base + R.lift - (S.tip < 0 ? -S.tip * S.b.l * .22 : 0);
        const was = R.vg || 0, vg = (at - (R.yg == null ? at : R.yg)) / dt; R.yg = at; R.vg = abs(vg) > 14 ? was : vg; const deep = at - R.y; let ay = -G; if (deep > -.02) ay = -G + (deep + .045) / .045 * G * 1.6 + (R.vg - R.vy) * 24; else R.air = .12; if (S.fly) { ay = -7.6; R.air = .12; } R.vy += ay * dt; R.y += R.vy * dt; if (S.fly && S.fly.t > .18 && R.y < at + .02) { R.y = at; R.vy = min(R.vg, .4); lands(); } if (R.y < at - .07) { if (R.vg - R.vy > 1.4) burst([R.x, at, R.z], 16, 1.5, .04); R.y = at - .07; R.vy = R.vg; } if (!S.fly) R.y = min(R.y, at + .5); R.air = max(0, R.air - dt);
        const heavy = 1.6 / S.b.l; R.vp += ((a - a0) / (2 * d) * (1.25 - .5 * S.mess) * TUNE.bumps * wild - R.pit) * 130 * heavy * dt - R.vp * 18 * dt; R.pit = clamp(R.pit + R.vp * dt, -.4, .4); R.vr += ((o0 - o) / .44 * .7 * TUNE.bumps * wild - R.rol) * 100 * heavy * dt - R.vr * 16 * dt; R.rol = clamp(R.rol + R.vr * dt, -.5, .5);
        const g = .3, N = norm([-(ground(R.x + g, R.z, 0) - ground(R.x - g, R.z, 0)) / (2 * g), 1, -(ground(R.x, R.z + g, 0) - ground(R.x, R.z - g, 0)) / (2 * g)]); R.N = norm(lerp(R.N, S.fly ? [0, 1, .35] : N, near(dt, S.fly ? 5 : 16 - 7 * S.mess)));
        const f0 = [c0, 0, s0], side = [-s0, 0, c0], acc = R.S * R.w, load = sqrt(1 + (acc / G) ** 2); R.load = mix(R.load, load, near(dt, 7));
        let F = norm(sub(f0, mul(R.N, dot(f0, R.N)))); const trim = S.mode === 'go' ? .05 + .035 * clamp(R.S / 8) - .05 * (R.press || 0) : .015; S.nose = mix(S.nose || 0, S.fly ? clamp(R.vy * .13, -.42, .5) : 0, near(dt, 9)); F = norm(add(F, R.N, trim + (S.fly ? 0 : R.pit) + S.tip + S.nose)); const right = norm(cross(F, R.N)), up = norm(cross(right, F)), bank = clamp(atan2(acc, G) * .85, -.8, .8) * R.stand + R.rol; R.F = F; R.B = norm(add(mul(up, cos(bank)), right, sin(bank)));
        R.U = norm(lerp(R.U, norm(add(add([0, G, 0], side, S.mode === 'go' && !S.k ? acc * .3 + 4.6 * (R.lead || 0) : acc * .8), R.N, 2.2)), near(dt, 9))); /* how high the board is against the last second or two, -1 to 1: that is what the legs work with */
        R.sinks = mix(R.sinks || 0, (base - (R.was == null ? base : R.was)) / dt, near(dt, 8)); R.was = base; R.mean = R.mean == null ? base : mix(R.mean, base, near(dt, .8)); const off = base - R.mean; R.reach = max((R.reach || 0) * (1 - .15 * dt), abs(off), .07 * S.H); R.work = off / R.reach; const pumps = S.mode === 'go' && !S.k ? R.pump || 0 : 0;
        R.crouch = spring(S, 'low', mix(clamp(.36 + .34 * step3(.0, .55, R.load - 1) + .26 * step3(.35, 1.6, R.load - 1) + S.wind * .12 + (S.b.walk ? -.1 : S.b.l > 2.2 && S.b.l < 2.5 ? -.07 : 0) + (S.trouble === 'wild' ? .12 : 0) + .3 * step3(.12, .35, R.y - at) + (S.fly ? .25 : 0), .06, .95), .48 + .36 * R.work, pumps), .62 + 1.5 * pumps, 1, dt); R.press = spring(S, 'feet', -pumps * clamp((R.sinks || 0) / (.5 + .5 * S.H), -1, 1), 1.6, 1, dt);      // press: 1 the weight goes onto the front foot on the way down, -1 onto the back one on the way up
        R.O = [R.x, R.y + (S.fly ? .3 * S.fly.k : 0), R.z]; R.run = (R.run || 0) + (S.mode === 'glide' ? R.vx : R.S) * dt;
        // the line it leaves: it stays in the water, which runs on up the face
        const s = sOf(R.x, R.z); if (S.mode === 'go' && !S.fly && S.t > DROP - .2) { const l = S.trail[0], e = add(R.O, R.F, -S.b.l * .4), x = e[0], a = arcAt(x, e[2]); if (!l || hypot(x - l.x, a - l.a) > .17) S.trail.unshift({x, a, w: S.b.w * 2.7 + abs(R.w) * .3, o: clamp(-acc / 8, -1, 1), at: R.run, k: clamp(.5 + .4 * clamp((R.S - 2) / 3.5) + abs(acc) * .035, 0, 1) * below(), t: 0}); }
        if (!S.fly) { wash(dt, acc, side); spray(dt, acc, side, c0, s0); fringe(dt, c0, s0); } trickle(dt); if (!S.fly) peelOff(dt, acc, side, c0, s0);
      }
      for (const l of S.fans) { for (const p of l) { p.t += dt; p.a += S.c * dt * .72; } while (l.length && l[l.length - 1].t > .62) l.pop(); }
      S.trail = S.trail.filter(p => { p.t += dt; p.a += S.c * dt * (S.mode === 'glide' ? 0 : .72); return p.t < 3 && p.a < ARC[Math.round(.585 * (NS - 1))] * S.H; }).slice(0, 110);
      breaking(dt); drops.step(dt, [S.wx, 0, S.wz - S.c], 1, 1, -.15); clots.step(dt, [S.wx * .5, 0, S.wz * .5 - S.c * .5], 1.5, 1.6, -.1); surge.step(dt, [S.wx * .4, 0, S.wz * .4 - S.c * .5], 1.6, .85, -.1); mists.step(dt, [S.wx * .6, .12, S.wz * .6 - S.c * .55], 9, 0); settleWater(dt); walk(dt);
      const aside = rag ? clamp(mix(rag.p.hip[2], free.o[2], .15), -1.2 * h - 1, 3.4 * h + 1.5) * .8 : clamp(R.z, -1.2 * h - 1, 1.8 * h + .8) * .55; S.az = S.az == null ? aside : rag ? mix(S.az, aside, near(dt, 4)) : aside; S.sink = mix(S.sink || 0, rag ? clamp((.3 + .62 * h - rag.p.hip[1]) * .45, -.2, .3 * h + .2) : 0, near(dt, 3));
      const lead = S.mode === 'weak' ? 0 : S.mode === 'down' ? 0 : R.vx * .07, tx = R.x + lead; S.cam = S.mode === 'down' ? mix(S.cam, mix(rag.p.hip[0], free.o[0], .25) + .3, near(dt, 11)) : mix(S.cam, tx, near(dt, 7)) + (S.mode === 'empty' ? 0 : R.vx * dt * (1 - near(dt, 7)) * .98); film(dt);
    }
    function walk(dt) {      // on a long board the feet go to the nose and back, one after the other
      if (!steps) return; const u = S.t - 3.4, far = S.b.walk && S.mode === 'go' ? .98 * step3(0, 1.6, u % 9) * (1 - step3(5.4, 7, u % 9)) * (u > 0) : 0, base = S.b.foot + far, gap = S.b.paddle ? 0 : far > .3 ? .42 : TUNE.stance;
      steps.forEach((f, i) => { const to = base + i * gap; f.k = min(1, f.k + dt * 3.4); if (f.k >= 1 && abs(to - f.a) > .14 && steps[1 - i].k >= .75) { f.from = f.a; f.a = f.a + clamp(to - f.a, -.55, .55); f.k = 0; } });
    }
    function spray(dt, acc, side, c0, s0) {
      const begun = below(); if (S.mode !== 'go' || !begun) return; const turn = max(0, abs(acc) - 1.5) * 1.35 * begun, hard = turn * (.4 + .6 * min(1.6, S.H)), out = acc > 0 ? -1 : 1;
      // in a turn it leaves the rail all the way from where the board goes in to the tail: slow and low in front, thrown hardest under the back foot
      const off = (k, w) => { const v = min(5.6, 1 + turn * .42) * (.35 + .65 * k) * w, p = add(add(R.O, R.F, S.b.l * mix(.2, -.44, k)), side, out * S.b.w * mix(.5, .4, k)); p[1] = max(p[1], ground(p[0], p[2]) + .01); return [p, [R.vx * .55 + side[0] * out * v - c0 * v * .35, v * rnd(.55, .95) + .3, R.vz * .5 + side[2] * out * v - s0 * v * .3 - S.c * .12]]; };
      for (spat += (hard * 62 + max(0, R.S - 4) * 9 * begun) * dt; spat > 1; spat--) { const k = sqrt(random()), [p, v] = off(k, rnd(.45, 1)); clots.add(p, v, rnd(.06, .15) + .017 * min(9, turn) * k, rnd(.3, .72), .4 + .4 * min(1, turn / 5)); }
      for (S.fine = (S.fine || 0) + (hard * 260 + max(0, R.S - 4) * 45 * begun) * dt; S.fine > 1; S.fine--) { const [p, v] = off(sqrt(random()), rnd(.6, 1.35)); drops.add(p, add(v, [rnd(-.4, .4), rnd(0, .7), rnd(-.4, .4)]), random() < .05 ? rnd(.03, .05) : .007 + .018 * random() ** 2, rnd(.35, 1), rnd(.6, .95)); if (random() < .03) mists.add(p, mul(v, .75), rnd(.12, .26), rnd(.4, 1), .1 + .035 * min(9, turn)); }
    }
    /* The white water behind a board. It rides on the water it presses aside, and that water comes up again round the tail and along the rail that is in the wave: always, and in a turn more of it and higher.
       It keeps a part of the board's own speed, goes up the face with the water it came from, and falls back. */
    // while the rider still lies or gets up at the top the board only glides: the white water begins on the way down and is all there at the bottom, in the first turn
    const below = () => step3(DROP - .25, DROP + .75, S.t);
    function wash(dt, acc, side) {
      const begun = below(); if (S.mode !== 'go' || !begun) return; const fast = clamp((R.S - 1.6) / 4, 0, 1.25) * (.35 + .65 * begun), turn = clamp((abs(acc) - 1.5) / 9, 0, 1.2), much = (fast * .92 + turn) * begun * (.55 + .45 * min(1.5, S.H)) * (R.air > 0 ? .25 : 1), out = acc > 0 ? -1 : 1, e = R.wet || [], N = norm(lerp(R.N, [0, 1, 0], .55)), up = norm([0, R.N[2], -R.N[1]]), run = S.c * .72;
      // first what clings to the board: water boils up round the tail and along both edges before it, goes with the board for a moment and hides the end of it. Without it the heap began a hand behind the board
      for (S.cling += much * dt * 330; S.cling > 1; S.cling--) {
        const t = 1.01 - .36 * random() ** 1.7, b = clamp((t - .62) / .38), o = random() < .5 + .3 * turn * out ? 1 : -1, u = t > .94 ? rnd(-1, 1) : o * rnd(.86, 1.12), p = add(add(R.O, R.F, (.5 - t) * S.b.l), side, u * S.b.w / 2 * wideOf(S.b, min(t, .985))), v = (.35 + .75 * fast + 1.1 * turn) * rnd(.4, 1.1) * (.35 + .65 * b), own = rnd(.62, .9);
        surge.add([p[0], max(p[1], ground(p[0], p[2])) + .015, p[2]], [R.vx * own + side[0] * u * rnd(0, .6), R.vy * .6 + N[1] * v, R.vz * own + side[2] * u * rnd(0, .6) + N[2] * v], rnd(.045, .095) * (.6 + .55 * b), rnd(.2, .42), rnd(.85, 1));
      }
      for (S.surge += much * dt * 230; S.surge > 1; S.surge--) {
        // three of them: a fan up the face off the rail that is in it, thin and full of holes; the heap that falls off the tail on the other side; and what the edge throws up further in front
        const kind = random(), one = .4 - .22 * turn * out; let p, go, k = 1, lift = 1, ink = rnd(.7, .95), life = rnd(.3, .62);
        if (kind < one) { p = add(add(R.O, R.F, -S.b.l * rnd(.1, .5)), side, -.5 * S.b.w); go = add(mul(up, (rnd(.4, 1.5) + turn * rnd(0, 1.6)) * (.5 + fast)), side, -rnd(0, .8)); lift = .55; ink = rnd(.45, .8); life = rnd(.35, .75); }
        else if (kind < .8 || !e.length) { const end = random() < 1 - .5 * clamp(turn * out * 2); p = add(add(R.O, R.F, -S.b.l * (end ? rnd(.5, .56) : rnd(.22, .5))), side, (end ? rnd(-.3, .4) : .5) * S.b.w); go = mul(side, rnd(.1, 1.3) * fast + out * turn * rnd(0, 2)); }
        else { const w = e[floor(random() * e.length)]; k = w[6]; if (random() > k * w[4] * 1.8) continue; p = w; go = mul(w[3], rnd(.3, 1.1) + turn * 1.2); lift = .3 + .6 * k; }
        const v = ((.9 + 1.5 * fast) * rnd(.4, 1.05) + turn * 2.7 * rnd(.25, 1)) * lift, own = rnd(.25, .72), w = rnd(.3, .75) * run, at = [p[0], max(p[1], ground(p[0], p[2])) + .02, p[2]], fly = [R.vx * own + go[0] + up[0] * w + N[0] * v, R.vy * .3 + go[1] + up[1] * w * .6 + N[1] * v, R.vz * own + go[2] + up[2] * w + N[2] * v];
        surge.add(at, fly, rnd(.05, .15) * (.7 + .3 * k) * (.8 + .4 * min(1.2, much)), life + .2 * turn, ink);
        for (let i = 0; i < 7; i++) drops.add(add(at, [rnd(-.08, .08), rnd(0, .08), rnd(-.08, .08)]), add(mul(fly, rnd(.85, 1.2)), [rnd(-.5, .5), rnd(0, 1.1) * (.5 + .5 * fast + turn), rnd(-.5, .5)]), .006 + .017 * random() ** 2, rnd(.35, .8), rnd(.65, 1));
        if (random() < .16) mists.add(add(at, [0, .1, 0]), mul(fly, .7), rnd(.12, .28), rnd(.4, .9), .12 + .12 * turn);
      }
    }
    // how deep a point lies in the water, and the way out of it; and the drops off the fingers that touch it
    const sunk = p => { const g = ground(p[0], p[2]), n = norm([g - ground(p[0] + .08, p[2]), .08, g - ground(p[0], p[2] + .08)]); return [(g - p[1]) * n[1], n]; };
    const trickle = dt => { if (S.mode === 'go') for (const [p, n, k] of S.skim || []) for (let i = dt * 150 * k * clamp(R.S / 6); i > random(); i--) { const v = rnd(.3, 1.5), w = [R.vx * rnd(.35, .7) + n[0] * v, .25 + n[1] * v, R.vz * .5 + n[2] * v - S.c * .15]; if (random() < .16) clots.add(p, w, rnd(.02, .05), rnd(.2, .4), rnd(.3, .55)); else drops.add(p, add(w, [rnd(-.3, .3), rnd(0, .4), rnd(-.3, .3)]), .005 + .012 * random() ** 2, rnd(.25, .6), rnd(.55, .9)); } };
    // and all along the edge that is in the water it is thrown up and left behind: a fringe of drops, thicker where the board goes in
    function fringe(dt, c0, s0) {
      const e = R.wet; if (!e || !e.length || S.t < 1.3) return; const v = clamp((R.S - 1.5) / 5, 0, 1.3) * (.25 + .75 * below());
      for (S.fringe = (S.fringe || 0) + v * dt * 9 * e.length; S.fringe > 1; S.fringe--) { const [x, y, z, go, k, sunk] = e[floor(random() * e.length)]; if (random() > k * 1.1) continue; const up = v * (.5 + 1.5 * random() ** 1.5) * (.55 + .7 * k), out = v * rnd(.15, 1) * (.4 + .5 * sunk), p = [x + rnd(-.03, .03), y + .015, z + rnd(-.03, .03)], w = [R.vx * rnd(.3, .62) + go[0] * out, up, R.vz * .45 + go[2] * out - S.c * .15];
        if (random() < .3) clots.add(p, w, rnd(.035, .1) * (.6 + .6 * k), rnd(.22, .48), rnd(.3, .6)); else drops.add(p, add(w, [rnd(-.25, .25), rnd(0, .5), rnd(-.25, .25)]), random() < .06 ? rnd(.022, .036) : .006 + .014 * random() ** 2, rnd(.25, .7), rnd(.55, .95)); if (random() < .02) drops.add(p, mul(w, .7), rnd(.14, .28), rnd(.3, .6), .1); }
    }
    // the water a rail cuts loose, a rib of the sheet at a time: one off the rail the turn stands on, one that the face throws up along the front of the board
    function peelOff(dt, acc, side, c0, s0) {
      if (S.mode !== 'go' || !(R.stand > .9)) return; S.rib = (S.rib || 0) + dt; if (S.rib < .0135) return; S.rib = 0; const out = acc > 0 ? -1 : 1, hard = clamp((abs(acc) - 1.4) / 8) * (.55 + .45 * min(1.5, S.H));
      [[-.2, out, hard * .8, 1.3 + 3.9 * hard, .78]].forEach(([l, o, k, v, up], i) => { const p = add(add(R.O, R.F, S.b.l * l), side, o * S.b.w * .45), n = S.fans[i], was = n[0]; if (was && was.o !== o && was.k > .02) k = 0; n.unshift({x: p[0], a: arcAt(p[0], p[2]), v: [side[0] * o * v * .75 + c0 * R.S * .2, v * up, side[2] * o * v * .75 + s0 * R.S * .12], o, k: was ? mix(was.k, k, .35) : 0, at: R.run, t: 0}); if (n.length > FAN) n.pop(); });
    }
    let foam = 0;
    function breaking(dt) {      // what the lip throws up where it lands, and what the wind takes off the top
      if (S.H < .25) return; foam += dt * (26 + 60 * S.H) * (.35 + .65 * S.hol); const l = Ls();
      while (foam > 1) { foam--; const x = S.px - l * rnd(1.15, 6); if (random() < spent(x) * 1.15) continue; const hh = S.H * tall(x), b = peel(x), z = look(.52, b, S.hol)[0] * hh - lag(x), y = look(.52, b, S.hol)[1] * hh, v = sqrt(S.H) * rnd(.5, 1.75) * (.5 + .5 * S.hol); drops.add([x, y + .04, z + rnd(-.2, .3) * S.H], [rnd(-.8, 1.6), v * 1.25, rnd(-.6, 1.5)], rnd(.02, .07) * (.8 + .3 * S.H), rnd(.4, 1.1), .85); if (random() < .14) drops.add([x, y * .8, z + rnd(-.1, .5) * S.H], [rnd(-.4, .8), v * .55, rnd(-.3, .8)], rnd(.25, .55) * (.5 + .4 * S.H), rnd(.5, 1.1), .15); }
      // the lip comes down: where it hits, the water bursts, and lumps, drops and a cloud of mist go up and on towards the beach. Behind that place the white water rolls on and keeps throwing
      // (the break runs along the wave as fast as the rider does: what it throws up is taken along for a part of that, or it would be out of the picture before it has risen)
      const h = S.H, v0 = sqrt(2 * G * h), hard = .4 + .6 * S.hol, run = clamp((S.px - (S.pw == null ? S.px : S.pw)) / dt, 0, 8); S.pw = S.px; S.pv = mix(S.pv || 0, run, near(dt, 6)); for (S.crash = (S.crash || 0) + dt * (150 + 170 * min(h, 3)) * hard; S.crash > 1; S.crash--) {
        const first = random() < .74, x = S.px - l * (first ? rnd(.34, .92) : rnd(.9, 2.6)), b = peel(x), hh = h * tall(x), q = first && b < 1.08 ? look(.575 - rnd(0, .02), b, S.hol) : look(rnd(.24, .5), max(b, 1.1), S.hol), w = first ? 1 : .55, at = [x, max(0, q[1]) * hh * (b < 1.08 ? .4 : 1) + .05 * h, q[0] * hh - lag(x) + .1 * h], go = [S.pv * rnd(.35, .85) + rnd(-.8, .8), v0 * rnd(.14, .86) * w * hard, (.2 + 1.6 * random()) * sqrt(h) * w], k = random();
        if (k < .42) clots.add(at, go, rnd(.09, .25) * (.5 + .42 * min(h, 3)) * (first ? 1 : .7), rnd(.32, .75), rnd(.75, 1)); else for (let i = 0; i < 4; i++) drops.add(add(at, [rnd(-.2, .2), rnd(0, .15), rnd(-.1, .3)]), mul(go, rnd(.85, 1.45)), (.007 + .02 * random() ** 2) * (.7 + .3 * h), rnd(.4, .95), .9);
        if (random() < .06) mists.add(add(at, [0, .15 * h, .1 * h]), [go[0] * .8, go[1] * .5, go[2] * .5], rnd(.3, .6) * (.4 + .5 * min(h, 3)), rnd(.9, 2), rnd(.2, .42)); }
      // spray smokes off the crest all along, thickest where it is about to fall, and is blown back over the wave
      const many = r => { const n = r * dt; return floor(n) + (random() < n % 1 ? 1 : 0); }, off_ = 1 + clamp(-S.wz / 6) * 1.2 + .6 * S.mess, top = (x, s = .575) => { const hh = h * tall(x), q = look(s, peel(x), S.hol); return [x, q[1] * hh, q[0] * hh - lag(x)]; }, left = x => random() > spent(x) * 1.15;
      for (let i = many(190 * sqrt(h) * off_); i > 0; i--) { const u = random(), x = S.px + l * (u < .5 ? rnd(-.8, 1.2) : rnd(1, 8)), p = top(x, rnd(.55, .6)); mists.add([p[0], p[1] + .02, p[2]], [rnd(-.2, .6), rnd(.3, 1.1) * sqrt(h), -S.c * .5 + S.wz * .4], rnd(.08, .26) * (.6 + .4 * h), rnd(.35, .95), rnd(.07, .17) * (u < .5 ? 1.3 : .8)); }
      for (let i = many(420 * sqrt(h) * off_); i > 0; i--) { const u = random(), x = S.px + l * (u < .65 ? rnd(-.8, 1.1) : rnd(1, 7)), p = top(x, rnd(.55, .59)); drops.add([p[0], p[1] + .03, p[2]], [rnd(-.4, 1), rnd(.6, 2.3) * sqrt(h), -S.c * .35 + S.wz * .4 + rnd(-.6, .6)], .009 + .022 * random() ** 2, rnd(.4, 1), rnd(.6, 1)); }
      // where the lip lands the water stands up in a cloud: dense there and gone a few metres on. Behind it a thin fog hangs over the white water
      const land = x => { const b = peel(x), p = b < 1.12 ? top(x, .578) : top(x, rnd(.3, .5)); return [x, max(.05, p[1] * (b < 1.12 ? .45 : 1)), p[2] + .12 * h]; };
      for (let i = many(150 * sqrt(h) * hard); i > 0; i--) { const p = land(S.px - l * rnd(.3, 1.5)); mists.add([p[0], p[1] + rnd(0, .25) * h, p[2] + rnd(-.1, .35) * h], [S.pv * rnd(.45, .85), rnd(.3, 2) * sqrt(h), rnd(-.2, 1.3)], rnd(.14, .36) * (.5 + .4 * min(h, 3)), rnd(.45, 1.1), rnd(.3, .62)); }
      for (let i = many(60 * sqrt(h) * hard); i > 0; i--) { const x = S.px - l * rnd(1.1, 7); if (!left(x)) continue; const p = top(x, random() < .5 ? rnd(.12, .26) : rnd(.26, .62)); mists.add([p[0], max(.05, p[1]) + .05 * h, p[2] + .1 * h], [S.pv * rnd(.1, .4), rnd(.2, .9) * sqrt(h), rnd(-.4, .8)], rnd(.22, .5) * (.45 + .4 * min(h, 3)), rnd(.9, 1.9), rnd(.16, .32)); }
      // and drops jump out of it and along the whole foot of the white water, so that it does not end in a line
      for (let i = many(900 * sqrt(h) * hard); i > 0; i--) { const near_ = random() < .6, x = S.px - l * (near_ ? rnd(.3, 1.4) : rnd(1.2, 5.5)); if (!left(x)) continue; const p = near_ ? land(x) : top(x, rnd(.2, .4)), k = near_ ? 1.5 : 1; drops.add([p[0], max(0, p[1]) + .03, p[2] + rnd(0, .3) * h], [S.pv * rnd(.2, .8) * (near_ ? 1 : .4) + rnd(-1, 1), rnd(.5, 2.6) * sqrt(h) * k, rnd(-.3, 2.4) * k], .009 + .028 * random() ** 2, rnd(.3, .8), rnd(.7, 1)); }
      // a crest the wind has torn throws its foam down the face, and a little of it over the sea
      for (let i = dt * 210 * S.mess * sqrt(S.H); i > random(); i--) { const x = S.cam + rnd(-9, 9), t = part(x); if (t < .25 * random() + .05) continue; const hh = S.H * tall(x), p = look(rnd(.5, .56), peel(x), S.hol), v = sqrt(S.H); if (random() < .16) drops.add([x, p[1] * hh, p[0] * hh], [rnd(-.5, .5), v * .5, rnd(0, 1.6)], rnd(.2, .5), rnd(.4, 1), .13); else drops.add([x, p[1] * hh + .04, p[0] * hh], [rnd(-.8, .8), v * rnd(.3, 1.5), v * rnd(.2, 2)], rnd(.02, .06), rnd(.4, .9), .85); }
      // a strong wind tears water off everything: smoke off every crest, drops that fly flat through the picture, and a haze of it over the sea behind
      const gale = clamp((S.wind - .35) / .45); if (gale) { const s = sqrt(h), wx = S.wx, wz = S.wz - S.c * .4;
        for (let i = many(230 * gale * s); i > 0; i--) { const p = top(S.cam + rnd(-10, 10), rnd(.48, .62)); mists.add([p[0], p[1] + .03, p[2]], [wx * rnd(.3, .9), rnd(.3, 1.5) * s, wz * rnd(.3, .8)], rnd(.12, .4) * (.6 + .4 * h), rnd(.5, 1.3), rnd(.12, .3)); }
        for (let i = many(1500 * gale * s); i > 0; i--) { const p = top(S.cam + rnd(-9, 9), rnd(.48, .6)); drops.add([p[0], p[1] + .03, p[2]], [wx * rnd(.4, 1) + rnd(-.5, .5), rnd(.6, 3) * s, wz * rnd(.4, 1)], .008 + .024 * random() ** 2, rnd(.35, .95), rnd(.6, 1)); }
        for (let i = many(900 * gale); i > 0; i--) drops.add([S.cam + rnd(-8, 8) - wx * .3, rnd(.1, 1.7 * h + .9), rnd(-3, 6)], [wx * rnd(.8, 1.3), rnd(-.3, .7), wz * rnd(.6, 1.2)], .005 + .011 * random(), rnd(.25, .6), rnd(.4, .85));
        for (let i = many(46 * gale); i > 0; i--) mists.add([S.cam + rnd(-22, 22), rnd(.1, .7) * h, -rnd(4, 26)], [wx * .8, rnd(.1, .5), wz * .5], rnd(.4, 1.1), rnd(.9, 2), rnd(.1, .22)); }
      const blow = clamp(-S.wz / 7) * S.H * 50 * dt; for (let i = 0; i < blow || random() < blow % 1 && i < 1; i++) { const x = S.px + l * rnd(-1.6, 3.2), hh = S.H * tall(x), p = look(7 / 12, peel(x), S.hol); drops.add([x, p[1] * hh, p[0] * hh], [rnd(-.5, .5), rnd(.8, 2.1), -S.c * .4 + S.wz * .4], rnd(.015, .045), rnd(.5, 1.3), .6); if (random() < .12) drops.add([x, p[1] * hh, p[0] * hh], [0, rnd(.6, 1.2), S.wz * .5 - S.c * .4], rnd(.2, .45), rnd(.5, 1), .1); }
    }
    const FLOAT = {head: .02, chest: .2, hip: .12, knF: .06, knB: .06, anF: .04, anB: .04}, PART = {chest: 1.05, hip: 1, head: .4, knF: .3, knB: .3, haF: .42, haB: .36}, SKIN = {haF: .07, haB: .07, chest: .17, hip: .16, head: .13, knF: .08, knB: .08};      // how thick each is in the water; how much of a splash it makes; how far its skin is from its middle, because the splash comes when that touches the water
    function ragdoll(dt) {
      const r = rag, was = r.p, top = level(r.o[0], r.o[2]); let deep = 0; r.rise = mix(r.rise || 0, r.top == null ? 0 : clamp((top - r.top) / dt, -4, 4), near(dt, 14)); r.top = top; const water = (k, a, v, thick) => {
        const g = level(a[0], a[2]), d = g - a[1], under = clamp((d + thick) / (2 * thick)), up = clamp((d + FLOAT[k]) / (2 * FLOAT[k])); if (!under && !up) { if (d < -.35) r.wet[k] = 0; return r.calm && k !== 'head' ? [0, -9 * r.calm, 0] : null; } if (k === 'chest') deep = under;
        const white = step3(.7, 1.1, peel(a[0])) * step3(3 * S.H + 1, S.H, abs(a[2])), wv = [white * 1.4, white * sin(S.t * 5 + a[0] * 2) * .7, mix(-S.c * .3, clamp((1.9 * S.H + .3 - a[2]) * 1.6, -3, 3), white)], u = sub(wv, v), q = len(u); u[1] += r.rise || 0; if (u[1] < 0 && d < .7) u[1] *= 3.2; return add([0, G * (k === 'chest' ? 1.24 + .75 * (r.calm || 0) : k === 'head' ? 1.2 : mix(1.24, 1, r.calm || 0)) * up, 0], u, (2.6 + 1.5 * min(q, 7)) * under); };
      const yaw = r.face && r.tread < .1 ? dot(cross(r.z, r.face), r.y) : 0, turn = add(mul(r.y, yaw * 15), cross(r.y, [0, 1, 0]), 16 * (r.calm || 0)); tumble(r, dt, water, turn, 1 + 3.4 * (r.deep || 0)); r.deep = mix(r.deep || 0, deep, near(dt, 12)); if (deep > .3 && !r.hit) r.hit = r.t; r.calm = r.hit ? step3(.25, 1, r.t - r.hit) : 0;
      // the arms close just before it hits, and open again when the worst is over
      const soon = -r.level(r.p.chest) < .5 && r.v[1] < 0 || r.hit, over = r.hit && r.t - r.hit > .55; r.guard = mix(r.guard, soon && !over ? 1 : 0, near(dt, over ? 3 : 9)); r.tread = mix(r.tread, over ? 1 : 0, near(dt, 2.6)); r.lag = lerp(r.lag, mul(toLocal(r, r.v), min(1, 1.1 / (len(r.v) || 1), .2 + .3 * r.deep) ), near(dt, 7));
      for (const k in PART) { const a = r.p[k], g = level(a[0], a[2]); if (a[1] - SKIN[k] >= g || r.wet[k]) continue; r.wet[k] = 1; const v = mul(sub(a, was[k]), 1 / dt), hit = clamp(len(v) / 5, .3, 1.5) * clamp(-v[1] / 1.2 + .3), part = k === 'chest' || k === 'hip' ? r.big ? .5 : (r.big = 1, 1.05) : PART[k]; splash([a[0], g, a[2]], v, part * hit); }
      const B = free, side = cross(B.F, B.N); let force = [0, -G, 0], torque = [0, 0, 0]; for (const [a, b] of [[.42, 0], [-.42, 0], [0, .45], [0, -.45], [.2, 0], [-.2, 0]]) { const r = add(mul(B.F, a * S.b.l), side, b * S.b.w), w = add(B.o, r), g = level(w[0], w[2]), d = g - w[1]; if (d <= 0) { force = add(force, [S.wx - B.v[0], 0, S.wz - B.v[2]], .09); continue; } const v = add(B.v, cross(B.w, r)), f = add([0, min(d, .25) * 55 - max(0, v[1]) * 2.4, 0], sub([.8, 0, mix(-S.c * .35, (1.7 * S.H + .4 - B.o[2]) * 1.4, step3(.7, 1.1, peel(B.o[0])))], v), 1.5); force = add(force, f, .34); torque = add(torque, cross(r, f), 1.1); }
      if (B.o[1] < level(B.o[0], B.o[2]) + .05) { if (B.up && B.v[1] < -1.2) splash(B.o, B.v, clamp(-B.v[1] / 7, .2, .75)); B.up = 0; } else if (B.o[1] > level(B.o[0], B.o[2]) + .4) B.up = 1;
      B.v = add(B.v, force, dt); const wet = B.o[1] < level(B.o[0], B.o[2]) + .5; if (wet) torque = add(torque, cross(B.N, [0, B.N[1] < 0 ? -1 : 1, 0]), 14); B.w = mul(add(B.w, torque, dt), 1 - (wet ? 2.4 : .7) * dt); B.o = add(B.o, B.v, dt); const w = len(B.w); if (w > 1e-3) { const k = mul(B.w, 1 / w); B.F = norm(spin(B.F, k, w * dt)); B.N = spin(B.N, k, w * dt); B.N = norm(sub(B.N, mul(B.F, dot(B.F, B.N)))); }
      // the board never goes through the body: it is the lighter one, so it is the one that gives way, and then drifts off as far as the leash lets it
      const off = sub(B.o, r.o), away = hypot(off[0], off[2]), thick = step3(-.03, .07, S.t - S.fell); if (away < 1 && r.hit) B.v = add(B.v, [off[0] / (away || 1), 0, off[2] / (away || 1)], 5 * (1 - away) * dt); let moved = [0, 0, 0];
      for (let n = 0; n < 5; n++) { let hit = 0; for (const [x, y, rad] of FLESH) for (let i = 0; i < 5; i++) { const p = add(lerp(r.p[x], r.p[y], i / 4), moved), c = clash(S.b, B.o, B.F, B.N, p, rad * thick); if (!c) continue; hit = 1; const [out, d] = c, rel = sub(p, B.o), v = dot(sub(r.v, add(B.v, cross(B.w, rel))), out); B.o = add(B.o, out, -.85 * d); moved = add(moved, out, .15 * d); if (v < 0) { B.v = add(B.v, out, .8 * v); B.w = add(B.w, cross(rel, out), .5 * v); r.v = add(r.v, out, -.06 * v); } } if (!hit) break; }
      if (len(moved) > 0) { r.o = add(r.o, moved); stand(r, 0); }
      const tail = add(B.o, B.F, -S.b.l * .46), d = sub(tail, r.p.anB), m = len(d); if (m > 2.2) { B.v = add(B.v, d, -(m - 2.2) * 9 * dt); r.v = add(r.v, d, (m - 2.2) * 1.2 * dt); }
    }
    const rockAt = a => S.b.rock * (Math.pow(clamp((a / S.b.l - .08) / .42), 2.3) + .38 * Math.pow(clamp((-a / S.b.l - .1) / .4), 2));
    const deck = a => add(add(R.O, R.F, a), R.B, S.b.t * .56 + rockAt(a));
    // the arms, front and back, by what the board is doing: straight on, up the face, down again; and on a long board, where nothing is in a hurry
    const ARMS = {go: [[62, 34, 50, 2], [58, -14, 70, 6]], up: [[84, 14, 34, 26], [42, 40, 62, -6]], down: [[50, 64, 46, -4], [82, -20, 62, 22]], calm: [[28, 20, 34, 4], [24, 4, 42, 4]], nose: [[30, -22, 20, 6], [36, -34, 22, 6]]};
    /* The jump to the feet, by the clock (seconds from the last stroke). The hands go flat on the deck beside the ribs and stay there until the
       front foot is down: arms straighten and lift the chest, the hips come up, the back foot steps onto the tail while the other waits on its
       toes, then the front one comes through between the hands (STEPS: one after the other, never both in the air), and only then does the body let go of the board, low, and rises. Each line: when, the hips (along the
       deck, above it), and how steep the back, the ribs and the pelvis stand, in degrees. */
    const JUMP = [[0, -.3, .135, 23, 34, 0], [.2, -.3, .135, 21, 29, 0], [.46, -.3, .42, 6, 16, -10], [.68, -.27, .56, -8, -4, -4], [.92, -.22, .52, 18, 26, 26]], STEPS = [[.42, .68], [.68, .96]], EASE = 1.75;      // EASE: how many times slower than those lines it is shown; at their own speed nobody could follow it
    const along = (K, t) => { let i = 0; while (i < K.length - 2 && t > K[i + 1][0]) i++; const a = K[i], b = K[i + 1], h = b[0] - a[0], x = clamp((t - a[0]) / h), x2 = x * x, x3 = x2 * x, m = (j, c) => j < 1 || j > K.length - 2 ? 0 : (K[j + 1][c] - K[j - 1][c]) / (K[j + 1][0] - K[j - 1][0]); return a.map((p, c) => p * (2 * x3 - 3 * x2 + 1) + b[c] * (3 * x2 - 2 * x3) + h * (m(i, c) * (x3 - 2 * x2 + x) + m(i + 1, c) * (x3 - x2))).slice(1); };
    function pose(dt) {      // where every joint is
      if (S.mode === 'empty') return watch(dt); if (rag) return rag.p; const F = R.F, B = R.B, U = R.U, st = S.mode === 'go' ? max(0, S.t - SET) / EASE : 0, right = norm(cross(F, U)), f = norm(cross(U, right)), sideB = cross(F, B), t = S.t, j = {sole: B, go: [R.vx, R.vy, R.vz]};
      if (S.b.paddle) return paddle(dt, j, right, f, sideB);
      const at = steps.map(q => mix(q.from, q.a, step3(0, 1, q.k))), up = steps.map(q => .12 * sin(PI * q.k) * (q.k < 1)), ab = add(add(deck(at[0]), B, L.ankle), U, up[0]), af = add(add(deck(at[1]), B, L.ankle), U, up[1]), walks = S.b.walk ? step3(-.5, .1, at[1]) : 0;
      const wild = S.trouble === 'wild' ? .05 * step3(2.8, 4, t) + .7 * step3(.55, 1, S.k) : 0, lead = R.lead || 0, turning = lead / (.16 + abs(lead)) * (1 - .35 * S.mess), tau = spring(S, 'tau', turning, 1.25, 1, dt), seatT = spring(S, 'seatT', turning, .6, 1, dt), o = {U, f, right, B, ab, af, gaze: S.fly ? norm(lerp([1, -.2, .16], add(F, U, -.25), .9 * S.fly.k)) : norm([1, -.2, .16]), seatT, tau: tau + wild * .5 * sin(t * 6.1), cr: (S.fly ? .7 * S.fly.k : 0) + .33 + TUNE.low + (R.crouch - .44) * 1.55 + (up[0] + up[1]) * -.4 + (S.mode === 'go' ? .5 * (1 - step3(.86, 1.45, st)) : 0), over: .13 * step3(.9, 1.5, st), sink: (S.b.walk ? .02 : .05) * step3(.9, 1.5, st), open: S.b.walk ? .62 : .5, trim: .03 * sin(t * .9) + (walks ? .06 : .02 - .06 * abs(tau)) + .12 * (R.press || 0), soak: clamp((spring(S, 'ride', R.y, 1.8, 1, dt) - R.y) * .6, -.12, .07) * step3(1, 1.3, st) * (1 - min(1, 1.2 * (R.pump || 0)))}, g = across(S, j, o, dt);
      if (walks) j.rib = norm(add(j.rib, g.ch, -.22 * walks)); if (wild) { const [l, m] = S.lean, by = add(mul(f, l), [0, 0, m]); j.chest = add(add(add(j.chest, right, .1 * wild * sin(t * 7.7 + S.wh)), f, .08 * wild * cos(t * 6.3)), by); j.hip = add(j.hip, by, .45); }
      Object.assign(o, g); let toeB = square(add(mul(right, cos(.16 - .14 * tau)), f, sin(.16 - .14 * tau)), B), toeF = square(add(mul(right, cos(.48 - .1 * tau)), f, sin(.48 - .1 * tau)), B), toesB = toeB, toesF = toeF, soleB = B, soleF = B;
      const k = step3(.72, 1, st), lie = (a, h, s = 0) => add(add(deck(a), B, h), sideB, s), low0 = st < 1 ? along(JUMP, st) : null;
      if (low0) {
        const [a, h, back, rib, seat] = low0, bow = g => add(mul(F, cos(g * DEG)), B, sin(g * DEG)), roll = .16 * sin(R.stroke * 2 * PI) * (1 - step3(0, .2, st)), T = norm(lerp(bow(back), norm(sub(j.chest, j.hip)), k));
        j.hip = lerp(lie(a, h), j.hip, k); j.chest = add(j.hip, T, L.back); j.rib = norm(lerp(bow(rib), j.rib, k)); j.seat = norm(lerp(bow(seat), j.seat, k)); j.look = norm(lerp(norm([F[0], .02, F[2]]), j.look, k));
        o.out = lerp(norm(add(mul(sideB, -1), B, roll)), g.out, k); const about = step3(.56, .98, st); o.wide = lerp(mul(sideB, -1), g.wide, about); o.head = norm(lerp(add(B, F, -.1), U, k));      // the hips turn with the legs, the shoulders wait for the hands
        const was = norm(add(mul(F, -1), B, -.35)), roll_ = ([a, b], to) => { to = square(norm(lerp(F, to, min(1, about + .38))), B); const q = step3(a + .04, b - .03, st), tuck = step3(.12, .34, st) * (1 - q), y = norm(lerp(add(mul(F, .94), B, -.34 + .44 * tuck), B, q)), toe = norm(lerp(square(was, y), mul(B, -1), tuck)); return [square(norm(add(lerp(toe, to, q), B, -.5 * sin(PI * q))), y), y]; }; [toesB, soleB] = roll_(STEPS[0], toeB); [toesF, soleF] = roll_(STEPS[1], toeF); }      // the feet lie on their backs, and roll over as they come forward
      const ch0 = j.chest, shake = sub(swing(S, 'chest', ch0, 3, .62, dt), ch0); j.chest = add(ch0, shake, min(1, .09 / (len(shake) || 1))); if (wild) for (const [k, rad] of [['hip', .2], ['chest', .33]]) { const c = clash(S.b, R.O, F, B, j[k], rad); if (c) j[k] = add(j[k], B, c[1]); } if (wild) j.chest = add(j.hip, norm(sub(j.chest, j.hip)), L.back); frameOf(S, j, o, dt);
      const a = ARMS, n = S.b.walk ? .75 : clamp((S.b.l - 1.9) * .5, 0, .5) * (S.H < 1.4), pick = i => { let v = tau < 0 ? between(a.go[i], a.up[i], -tau * TUNE.arms) : between(a.go[i], a.down[i], tau * TUNE.arms); v = [v[0] + TUNE.lift, v[1] + TUNE.fore, v[2], v[3]]; v = between(v, a.calm[i], n); v = between(v, a.nose[i], walks); return v; }, w = [pick(0), pick(1)], low = g.cr * 12 - 26 * (R.pump || 0) * (R.work || 0);
      w[0] = [w[0][0] + low + 2 * sin(t * 1.3) + 55 * wild * sin(t * 8), w[0][1] + 2.5 * sin(t * .8 + 1) + 50 * wild * cos(t * 8), w[0][2] + 14 * wild, w[0][3]]; w[1] = [w[1][0] + low + 2 * sin(t * 1.1 + 2) + 52 * wild * sin(t * 7 + 2.4), w[1][1] + 2.5 * sin(t * .9) + 50 * wild * cos(t * 7 + 2.4), w[1][2], w[1][3]];
      if (up[0] || up[1]) { w[0][1] += 110 * (up[0] - up[1]); w[1][1] += 110 * (up[1] - up[0]); }
      const hang = norm(lerp(j.rib, U, .6)), x = square(o.out, hang), c = cross(x, hang), hz = mix(4.2, 1.3, TUNE.loose) + 1.6 * wild; j.curlF = .24 + .05 * sin(t * .9) - .1 * wild; j.curlB = .3 + .05 * sin(t * .7 + 2) - .14 * wild;
      if (st < 1.12) {
        const press = step3(0, .19, st), arc = sin(PI * clamp(st / .19)) * .07, wide = min(.21, S.b.w * .4); [['F', -1, 0, 1, .86], ['B', 1, .5, -1, .8]].forEach(([s, m, ph, d, off]) => { const A = (R.stroke + ph) * 2 * PI, out = sin(A) < 0 ? -sin(A) : 0, row = add(add(add(deck(.26), F, .43 * cos(A)), B, .03 - (sin(A) > 0 ? .34 : .24) * sin(A)), sideB, m * (.33 + .08 * out)), [el, ha] = reach(j['sh' + s], mul(x, d), c, hang, w[d > 0 ? 0 : 1]), q = step3(off, 1.12, st);
          const h = lerp(lerp(row, lie(.15, .032 + arc, m * wide), press), ha, q), e = lerp(add(add(add(j['sh' + s], sideB, m * (.3 - .22 * press)), B, .1 * (1 - press) + .3 * out * (1 - press)), F, -.4 * press), el, q); for (const [k, p] of [['ha', h], ['el', e]]) { const l = into(j, s, p); S.soft[k + s] = {p: l, v: null, was: l}; } hold(j, s, h, e); const l = norm(sub(j['ha' + s], j['el' + s])), flat = press * (1 - step3(off, off + .16, st)); j['hd' + s] = norm(lerp(l, add(F, sideB, m * .18), flat)); j['pm' + s] = norm(add(mul(B, -1), F, -.9 * (1 - press) * max(0, sin(A)))); j['curl' + s] = mix(j['curl' + s], .05, flat); });
      } else { arm(S, j, 'F', x, c, hang, w[0], hz, dt); arm(S, j, 'B', mul(x, -1), c, hang, w[1], hz * .92, dt); S.skim = ['F', 'B'].map(s => skim(j, s, sunk)).filter(Boolean); for (const s of ['F', 'B']) for (let n = 0; n < 4; n++) { let out = [0, 0, 0], most = 0; for (const q of [0, .5, 1]) { const p = lerp(j['el' + s], j['ha' + s], q), c = clash(S.b, R.O, F, B, p, .085); if (!c) continue; const under = dot(c[0], B) < -.5, d = under ? .085 + S.b.t - dot(sub(p, R.O), B) : c[1]; if (d > most) { most = d; out = mul(under ? B : c[0], min(d, .2)); } } if (!most) break; hold(j, s, add(j['ha' + s], out), add(j['el' + s], out)); }      /* an arm lies on the board, it never goes into it */ }
      if (S.fly && S.fly.k > .01) { const q = S.fly.k, rail = add(add(add(R.O, sideB, S.b.w * .5 + .02), F, .12), B, .03); hold(j, 'B', lerp(j.haB, rail, q), add(j.elB, sideB, .25 * q)); hold(j, 'F', lerp(j.haF, add(add(j.shF, U, .4), F, .34), .85 * q), add(j.elF, F, .15)); }      // the back hand has the rail, the front arm is up
      const firm = step3(1.2, 1.9, st);
      [['B', 0, ab, toesB, STEPS[0], .05, add(add(toeB, f, .3 - .25 * walks), U, .1), soleB], ['F', 1, af, toesF, STEPS[1], .06, add(toeF, f, .12), soleF]].forEach(([s, i, an, toe, [t0, t1], lift, pole, sole]) => {
        if (low0) {      // the foot that waits lies on the deck, as far behind the hips as the leg is long, and is drawn along as they come up; the one that steps goes low over the deck, past the other
          const go = step3(t0, t1, st), long = L.thigh + L.shin - .004, m = i ? -1 : 1, rise = .1 + .004 * step3(.12, .34, st), beat = .05 * max(0, sin(R.stroke * 4 * PI + i * PI)) * (1 - step3(0, .2, st)), hi = sub(j['hi' + s], lie(0, 0)), h = dot(hi, B) - rise, side = dot(hi, sideB) - m * .09, full = long * .994; let back = sqrt(max(.01, full * full - h * h - side * side)), rest; for (let n = 0; n < 3; n++) { rest = lie(dot(hi, F) - back, rise + beat, m * .09); back += full - len(sub(rest, j['hi' + s])); }      // (the deck curves up to the tail)
         
          const v = sub(add(add(lerp(rest, an, go), B, lift * sin(PI * go)), sideB, m * .07 * sin(PI * go) * i), j['hi' + s]), l = len(v), far = long; an = add(j['hi' + s], v, min(1, far / l)); pole = lerp(add(add(mul(B, -.4 + .4 * step3(.24, .42, st)), F, step3(.2, .42, st)), sideB, m * .22 * step3(t0, t1, st)), pole, step3(.6, .98, st)); }      // the knee goes where a knee can: under the hips and forward, and round with them
        const give = low0 ? 0 : step3(1, 1.7, st) * (S.mode === 'go' ? 1 : 0); tread(j, s, an, toe, low0 ? sole : j.sole, pole, give, i ? 0 : .02 + .07 * g.cr + .06 * abs(tau), firm); if (wild) { const c = clash(S.b, R.O, F, B, j['kn' + s], .12); if (c) { const hi = j['hi' + s], a = j['an' + s], mid = lerp(hi, a, .5); j['kn' + s] = knee(hi, a, L.thigh, L.shin, add(norm(sub(j['kn' + s], mid)), B, 14 * c[1])); } } }); return j;
    }
    function paddle(dt, j, right, f, sideB) {      // standing on a big one with a paddle: the whole back pulls, the arms only hold on
      const B = R.B, U = R.U, t = S.t, a = R.stroke * 2 * PI, pull = .5 - .5 * cos(a), reachy = mix(1, -.55, pull), dip = max(0, sin(a)); j.seat = norm(add(U, f, .12 + .22 * dip));
      const ab = add(add(deck(-.12), B, L.ankle), sideB, .17), af = add(add(deck(-.12), B, L.ankle), sideB, -.17), cr = .04 + .2 * dip, T = norm(add(add(U, f, .1 + .34 * max(0, reachy)), right, .07 * dip)); j.hip = add(add(lerp(ab, af, .5), U, mix(.775, .42, cr)), f, -.04 - .1 * cr); j.chest = add(j.hip, T, L.back); j.rib = norm(add(add(T, U, .12), f, .1));
      const y = .5 * reachy, out = add(mul(right, -cos(y)), f, -sin(y)); const way = swing(S, 'way', [f[0], 0, f[2]], .12, 1, dt); j.look = norm(add(norm(way), [0, -.1, 0])); frameOf(S, j, {U, out, wide: mul(right, -1)}, dt); j.go = [R.vx, R.vy, R.vz];
      const low = add(add(add(R.O, R.F, .1 + .62 * reachy), sideB, S.b.w * .5 + .09), [0, 1, 0], .16 - .4 * step3(0, .45, sin(a)) + .12 * max(0, -sin(a))), top = add(add(add(j.chest, right, .06), f, .34 + .05 * reachy), U, .19 - .08 * dip), d = norm(sub(low, top)), hang = -.55, far = sub(j.shB, top), along = dot(far, d), off = len(add(far, d, -along)), at = clamp(along + sqrt(max(0, .29 - off * off)), .36, .76);      // the lower hand holds on where the arm gets to
      j.curlF = j.curlB = 1; hold(j, 'F', top, add(j.shF, U, .1)); grip(j, 'F', add(top, d, .02), right, add(add(j.shF, right, -.35), U, hang * .3)); hold(j, 'B', add(top, d, at), add(j.shB, U, -.4)); grip(j, 'B', add(top, d, at), mul(d, -1), add(add(j.shB, right, .3), U, hang)); j.shaft = [top, low, d];
      const toe = square(add(f, right, .12), B), toe2 = square(add(f, right, -.12), B); foot(j, 'B', ab, toe, B, add(toe, U, .1)); foot(j, 'F', af, toe2, B, add(toe2, U, .1)); return j;
    }
    /* A day to stay ashore, told in some eleven seconds: somebody comes down the beach with the board under the arm, stands and looks at it, shakes the head at
       whoever is watching, throws it off with the hand, turns round and carries the board home. The way is a line over the sand (`course`), the feet
       are set down along it one after the other and stay where they stand (`feet`), and hips, shoulders and the free arm follow from where the feet are. */
    const SHORE = {from: .5, loop: 13.3, stop: 2.9, turn: 8.9, go: 10, pace: 1.22, step: .52, swing: .4}, sandY = z => { const d = z - S.edge; return d * .075 + .02 * max(0, d - 6); };
    function course(u) {
      const {stop, turn, go, pace} = SHORE, th = .12 + 3.14 * step3(turn, turn + 1.5, u), way = a => [-sin(a), 0, -cos(a)], q = clamp((u - stop) / .7), w = clamp((u - go) / .7), half = pace * .35;
      const come = u < stop ? half + pace * (stop - u) : half * (1 - q) ** 2, leave = u > go + .7 ? half + pace * (u - go - .7) : half * w * w, p = add(add(S.stand, way(.12), -come), way(3.26), leave); return {p: [p[0], sandY(p[2]), p[2]], D: way(th)};
    }
    function feet() {      // when each foot leaves the sand and where it comes down
      const {stop, turn, step, swing: air, loop} = SHORE, all = []; let n = 0; const put = t => { const i = n++ % 2, m = i ? -1 : 1, c = course(t + air + .24), d = course(t + air + .1).D; all.push({i, t, at: add(c.p, [d[2], 0, -d[0]], m * .1), D: norm(add(d, [d[2], 0, -d[0]], m * .13))}); };
      for (let t = -1.6; t < stop + .75; t += step) put(t); for (let t = turn + .05; t < loop + 1; t += step) put(t); return all;
    }
    function watch(dt) {
      const {swing: air, loop, from: first} = SHORE, t = S.t + 1, u = first + t % (loop - first), lap = floor(t / (loop - first)), U = [0, 1, 0], c = course(u), D = c.D, left = [D[2], 0, -D[0]], w = (a, b, c, d) => step3(a, b, u) * (1 - step3(c, d, u)); if (S.lapped !== lap) { S.lapped = lap; S.soft = {}; S.plan = feet(); }
      const j = {sole: U, go: [0, 0, 0]}, f = [0, 1].map(i => {
        let k = -1; const l = S.plan.filter(x => x.i === i); while (k + 1 < l.length && l[k + 1].t <= u) k++; const a = l[max(0, k - 1)], b = l[max(0, k)], nx = l[k + 1], q = clamp((u - b.t) / air), long = clamp(len(sub(b.at, a.at)) / 1.1), e = q * q * (3 - 2 * q), at = lerp(a.at, b.at, e), toe = norm(lerp(a.D, b.D, e)); at[1] = sandY(at[2]);
        const next = nx ? clamp(len(sub(nx.at, b.at)) / 1.1) : 0, off = nx ? step3(.27, 0, nx.t - u) * .72 * next : 0, roll = q < 1 ? mix(.72 * long, -.3 * long, step3(0, .85, q)) : -.3 * long * (1 - step3(0, .13, u - b.t - air)) + off, tt = norm(add(mul(toe, cos(roll)), U, -sin(roll))), so = norm(add(mul(U, cos(roll)), toe, sin(roll))), piv = roll > 0 ? .138 : -.05;
        return {an: add(add(add(add(at, toe, piv), tt, -piv), so, L.ankle), U, (.035 + .06 * long) * sin(PI * q) ** 1.3), tt, so, roll, down: q < 1 ? 1 - sin(PI * q) : 1, s: 0}; });
      const [fF, fB] = f; for (const x of f) x.s = dot(sub(x.an, c.p), D); const apart = clamp((fF.s - fB.s) / .62, -1, 1), stand = w(3.3, 3.9, 9, 9.4), sway = .03 * sin(t * .8) * stand, gust = S.wind * (.5 + .5 * sin(t * 1.7)) * (.7 + .3 * sin(t * 4.3 + 1));
      // the hips: over the foot that carries, as high as the longer leg lets them, and lowest when both feet are down
      const at = add(add(c.p, left, spring(S, 'over', .032 * (fF.down - fB.down), 2.2, .8, dt) + sway), [0, 0, -1], .05 * gust), hw = norm(add(left, D, .16 * apart)); let y = c.p[1] + .884; [[fF, 1], [fB, -1]].forEach(([x, m]) => { const h = add(at, hw, m * L.hips), g = hypot(x.an[0] - h[0], x.an[2] - h[2]), top = x.an[1] + sqrt(max(.2, (L.thigh + L.shin - .014) ** 2 - g * g)), d = y - top; y -= (d + sqrt(d * d + .0001)) / 2; });
      j.hip = [at[0], spring(S, 'hy', y, 5, .9, dt), at[2]]; if (j.hip[1] > y) j.hip[1] = y; const no = w(6.5, 6.8, 8.1, 8.5), off = w(8, 8.3, 8.5, 9), breath = sin(t * 1.7), T = norm(add(add(add(U, D, .05 + .03 * off), [0, 0, -1], .1 * gust), left, -sway * .9));
      j.seat = norm(add(U, D, .04)); j.chest = add(j.hip, T, L.back + .002 * breath); j.rib = norm(add(add(T, D, -.05 + .015 * breath), left, .03));
      // the eyes: down the beach, over the sea, then at the one who watches
      const seen = w(5.9, 6.5, 8.3, 9), turn = .42 * no * sin((u - 6.6) * 7.4), sea = stand * (1 - seen), eye = norm(add(add(add(mul(D, 1), left, .22 * sin(t * .9) * sea), U, -.1 + .05 * sea - .06 * no), norm(add(left, D, .22)), 1.35 * seen));
      j.look = spin(eye, U, turn); frameOf(S, j, {quick: 1, U, out: norm(add(add(left, D, -.2 * apart), D, -.12 * seen)), wide: hw}, dt);
      // the free arm: swings against its leg, shades the eyes, throws it off
      const go = 1 - stand, a = -.44 * apart * go + .04 + 1.15 * off, b = a + .22 + .3 * max(0, a) + .35 * off, uF = norm(add(add(mul(U, -cos(a)), D, sin(a)), left, .24)), fF_ = norm(add(add(mul(U, -cos(b)), D, sin(b)), left, .1 + .4 * off)), e0 = add(j.shF, uF, L.upper), h0 = add(e0, fF_, L.fore), shade = w(3.7, 4.4, 5.5, 6.2);
      const face = norm([j.look[0], 0, j.look[2]]), brow = add(add(add(j.head, face, .155), U, .075), [face[2], 0, -face[0]], .1), h = lerp(h0, brow, shade), el = lerp(e0, add(add(j.shF, left, .3), D, .16), shade), soft = (k, p) => add(j.s0F, from(j, swing(S, k, into(j, 'F', p), 2.6, .85, dt))); hold(j, 'F', soft('haF', h), soft('elF', el));
      j.hdF = norm(lerp(norm(sub(j.haF, j.elF)), add(mul(left, -1), face, .2), shade)); j.pmF = lerp(add(mul(left, -1), D, -.3), add(mul(U, -1), face, .25), shade); j.curlF = .3 * (1 - shade) * (1 - off);
      // the board under the other arm: its upper edge in the armpit, the hand round the lower one; the wind pulls at its nose
      const right = mul(left, -1), pull = .1 * gust * sin(t * 2.3) + .05 * gust * sin(t * 5.1), F = norm(add(add(add(D, U, .05 + .02 * sin(t * 6) * go), right, .05 + pull), D, 0)), N = square(add(left, U, .16), F), mid = add(add(add(lerp(j.hip, j.chest, .5), right, .262), D, .1), U, .035 - .012 * abs(apart)), lowEdge = norm(cross(F, N)), dn = lowEdge[1] < 0 ? lowEdge : mul(lowEdge, -1);
      j.board = [mid, F, N]; hold(j, 'B', add(add(add(mid, dn, .125), right, .062), D, -.09), add(add(j.shB, right, .5), D, -.55)); j.hdB = norm(add(add(dn, left, .22), D, .12)); j.pmB = left; j.curlB = .55;
      foot(j, 'F', fF.an, fF.tt, fF.so, add(D, left, .12), .3); foot(j, 'B', fB.an, fB.tt, fB.so, add(D, left, -.12), .3); j.soF = fF.so; j.soB = fB.so; j.bendF = -max(0, fF.roll); j.bendB = -max(0, fB.roll); return j;
    }
    return {S, R, set(f, trouble, fresh, cause) { goal = aim(f); if (fresh) Object.assign(S, goal); S.trouble = trouble; const c = cause && cause.length ? cause : [f.onshore > 11 && 'onshore+', f.offshore > 20 && 'offshore+', f.size > 2.4 && 'size+', f.period > 13 && 'period+'].filter(Boolean); S.pool = c.flatMap(k => FALLS[k] ? [k] : WET[k] || []); if (S.b.loose && !c.some(k => FALLS[k])) S.pool.push('slide'); if (!S.pool.length) S.pool = ['catch']; if (f.felt != null) S.felt = f.felt; }, begin, step, pose, tail: () => { const p = add(R.O, R.F, -S.b.l * .4); return [p[0], arcAt(p[0], p[2])]; }, get rag() { return rag; }, get free() { return free; }, ground: level, peel, look3: (x, a) => { let i = 0; while (i < NS - 2 && ARC[i + 1] * S.H < a) i++; const s = (i + clamp((a / S.H - ARC[i]) / (ARC[i + 1] - ARC[i] || 1))) / (NS - 1), p = look(s, peel(x), S.hol), q = look(min(1, s + .01), peel(x), S.hol), h = S.H * tall(x); return {p: [x, p[1] * h + (S.H < .22 ? bump(x, a) * ease(x) : 0), p[0] * h - lag(x)], t: norm([0, q[1] - p[1], q[0] - p[0]])}; }};
  }

  /* ---- pictures ---- */
  const COL = {suit: rgb('#12191D'), arm: rgb('#1F5F6C'), short: rgb('#1E5F78'), sun: rgb('#F2A03D'), hair: rgb('#4A2C1D'), foot: rgb('#14262E'), line: rgb('#E8F0EE'), orange: rgb('#FF7A2B')};
  let bodyMesh = {}, sandM, sheetM, capM, dropM, wakeM, fanM, foamM, collarM; const FAN = 56, RIBS = 7, TRIBS = 9;
  const edges = {}, LIPS = [-1, 0, .05, .16, .3, .5, .72, 1];      // the collar: a little way onto the board, its edge, and out over the water
  const strip = (f, n, w) => { const at = []; for (let i = 0; i < n - 1; i++) for (let k = 0; k < w - 1; k++) { const q = i * w + k; at.push(q, q + 1, q + w, q + 1, q + w + 1, q + w); } gl.bindVertexArray(f.a); gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, gl.createBuffer()); gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, new Uint16Array(at), gl.STATIC_DRAW); gl.bindVertexArray(null); return f; };
  const pour = (f, a, n) => { gl.bindVertexArray(f.a); gl.bindBuffer(gl.ARRAY_BUFFER, f.b); gl.bufferData(gl.ARRAY_BUFFER, a, gl.STREAM_DRAW); gl.drawElements(gl.TRIANGLES, n, gl.UNSIGNED_SHORT, 0); };
  function setup() {
    P = {water: program(VS_WATER, FS_WATER), ripple: program(VS_FULL, FS_RIPPLE), lace: program(VS_FULL, FS_LACE), froth: program(VS_FULL, FS_FROTH), crag: program(VS_FULL, FS_CRAG), sky: program(VS_FULL, FS_SKY), sand: program(VS_SAND, FS_SAND), body: program(VS_BODY, FS_BODY), limb: program(VS_LIMB, FS_LIMB), person: program(HEAD + FIGURE.VS, HEAD + NOISE + LIGHT + 'uniform vec3 uMidL;' + SHADOW + FIGURE.PAINT), castP: program(HEAD + FIGURE.VS, HEAD + 'void main(){}'), castB: program(VS_BODY, HEAD + 'void main(){}'), drop: program(VS_DROP, FS_DROP), collar: program(VS_TRACK, FS_COLLAR), wake: program(VS_TRACK, FS_WAKE), foam: program(VS_WAKE, FS_FOAM), clot: program(VS_CLOT, FS_CLOT), fan: program(VS_FAN, FS_FAN), surge: program(VS_SURGE, FS_SURGE), mist: program(VS_MIST, FS_MIST), finish: program(VS_FULL, FS_FINISH), veil: program(VS_FULL, FS_VEIL)};
    { const s = sheet(); sheetM = mesh(s, [3, 1]); sheetM.bands = s.bands; } sandM = mesh({v: new Float32Array([-60, 0, 60, 0, -60, 9, 60, 9, -60, 40, 60, 40]), i: new Uint16Array([0, 1, 2, 1, 3, 2, 2, 3, 4, 3, 5, 4])}, [2]); capM = mesh(capsule(), [4]); dropM = flow([4, 1, 3, 2]); wakeM = strip(flow([3, 4, 4]), 112, TRIBS); foamM = strip(flow([3, 4]), 7, 7); collarM = strip(flow([3, 4, 4]), EDGE, LIPS.length); fanM = strip(flow([3, 4]), FAN, RIBS); bodyMesh = {}; M.none = gl.createVertexArray();
    tex = gl.createTexture(); gl.bindTexture(gl.TEXTURE_2D, tex); gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA16F, NS, NB, 0, gl.RGBA, gl.FLOAT, TABLE); for (const [k, v] of [[gl.TEXTURE_MIN_FILTER, gl.LINEAR], [gl.TEXTURE_MAG_FILTER, gl.LINEAR], [gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE], [gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE]]) gl.texParameteri(gl.TEXTURE_2D, k, v);
    gl.enable(gl.DEPTH_TEST); gl.blendFunc(gl.ONE, gl.ONE_MINUS_SRC_ALPHA);
  }
  function waters(m, cam, h) {      // the pieces of the water that are in the picture
    gl.bindVertexArray(sheetM.a); for (const b of sheetM.bands) { let from = -1; const n = b.x.length - 1, z0 = b.back ? b.z0 - 3.5 * h - 7 : -3.5 * h - 7, z1 = b.front ? 4 * h + 22 : b.back ? b.z1 + 1 : 4 * h + 1.5; for (let i = 0; i <= n; i++) { const on = i < n && boxed(m, cam + b.x[i] * (b.x[i] < 0 ? b.k : 1) - .5, cam + b.x[i + 1] * (b.x[i + 1] > 0 ? b.k : 1) + .5, -.8, 2.2 * h + .8, z0, z1); if (on && from < 0) from = i; if (!on && from >= 0) { gl.drawElements(gl.TRIANGLES, b.at[i] - b.at[from], gl.UNSIGNED_INT, b.at[from] * 4); from = -1; } } }
  }
  const TILE = 512; let tiles = null;
  // the land behind the wave, a strip a frame while the sea moves already, and then it comes out of the mist
  let crag = null; function rocks(now) {
    const {W: w, H: h, parts} = CRAG; gl.activeTexture(gl.TEXTURE7); if (!crag) { crag = {t: gl.createTexture(), part: 0, seen: 0}; gl.bindTexture(gl.TEXTURE_2D, crag.t); gl.texStorage2D(gl.TEXTURE_2D, 4, gl.RGBA8, w, h); for (const [k, v] of [[gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE], [gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE], [gl.TEXTURE_MIN_FILTER, gl.LINEAR_MIPMAP_LINEAR]]) gl.texParameteri(gl.TEXTURE_2D, k, v); }
    gl.bindTexture(gl.TEXTURE_2D, crag.t); if (crag.part < parts) {
      const f = gl.createFramebuffer(); gl.bindFramebuffer(gl.FRAMEBUFFER, f); gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, crag.t, 0); gl.viewport(0, 0, w, h); gl.disable(gl.DEPTH_TEST); blend(false); gl.enable(gl.SCISSOR_TEST); gl.bindVertexArray(M.none); use(P.crag, {});
      do { gl.scissor(crag.part++ * w / parts, 0, w / parts, h); gl.drawArrays(gl.TRIANGLES, 0, 3); } while (now && crag.part < parts); gl.disable(gl.SCISSOR_TEST); gl.enable(gl.DEPTH_TEST); gl.bindFramebuffer(gl.FRAMEBUFFER, null); gl.deleteFramebuffer(f); if (crag.part >= parts) gl.generateMipmap(gl.TEXTURE_2D);
    } else { const at = performance.now(); crag.seen = min(1, crag.seen + min(.05, (at - (crag.at || at)) / 1000) / 1.2); crag.at = at; } if (now) crag.seen = 1; gl.activeTexture(gl.TEXTURE0); return crag.seen;
  }
  // the mountains behind the slope: one strip of their picture each time it is asked for, or all of them at once
  // (the mountains behind have their own sun, further round to the front: with the one of the slope behind them they showed nothing but their shade)
  const SUNNY = norm([-.84, .44, .3]), ALPEN = norm([-.84, .4, .16]);
  function range(now) {
    if (hill.part >= FAR.parts) return true; const w = FAR.W / FAR.parts; gl.activeTexture(gl.TEXTURE6); if (!hill.far) { hill.far = gl.createTexture(); gl.bindTexture(gl.TEXTURE_2D, hill.far); gl.texStorage2D(gl.TEXTURE_2D, 5, gl.RGBA8, FAR.W, FAR.H); for (const [k, v] of [[gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE], [gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE], [gl.TEXTURE_MIN_FILTER, gl.LINEAR_MIPMAP_LINEAR]]) gl.texParameteri(gl.TEXTURE_2D, k, v); }
    gl.bindTexture(gl.TEXTURE_2D, hill.far); const f = gl.createFramebuffer(); gl.bindFramebuffer(gl.FRAMEBUFFER, f); gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, hill.far, 0); gl.viewport(0, 0, FAR.W, FAR.H); gl.disable(gl.DEPTH_TEST); blend(false); gl.enable(gl.SCISSOR_TEST); gl.bindVertexArray(M.none); use(hill.progs.range, {uSun: ALPEN});
    do { gl.scissor(hill.part++ * w, 0, w, FAR.H); gl.drawArrays(gl.TRIANGLES, 0, 3); } while (now && hill.part < FAR.parts); gl.disable(gl.SCISSOR_TEST); gl.enable(gl.DEPTH_TEST); gl.bindFramebuffer(gl.FRAMEBUFFER, null); gl.deleteFramebuffer(f); if (hill.part >= FAR.parts) gl.generateMipmap(gl.TEXTURE_2D); gl.activeTexture(gl.TEXTURE0); return hill.part >= FAR.parts;
  }
  function drifts() {      // the drifts and crumbs on the open snow
    if (hill.drift) return true; const n = DRIFT.n, t = hill.drift = gl.createTexture(), f = gl.createFramebuffer(), more = gl.getExtension('EXT_texture_filter_anisotropic'); gl.activeTexture(gl.TEXTURE0 + 11); gl.bindTexture(gl.TEXTURE_2D, t); gl.texStorage2D(gl.TEXTURE_2D, 10, gl.RGBA8, n, n); gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR_MIPMAP_LINEAR); if (more) gl.texParameterf(gl.TEXTURE_2D, more.TEXTURE_MAX_ANISOTROPY_EXT, 8);
    gl.bindFramebuffer(gl.FRAMEBUFFER, f); gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, t, 0); gl.viewport(0, 0, n, n); gl.disable(gl.DEPTH_TEST); blend(false); gl.bindVertexArray(M.none); use(hill.progs.drift, {}); gl.drawArrays(gl.TRIANGLES, 0, 3); gl.enable(gl.DEPTH_TEST); gl.bindFramebuffer(gl.FRAMEBUFFER, null); gl.deleteFramebuffer(f); gl.generateMipmap(gl.TEXTURE_2D); gl.activeTexture(gl.TEXTURE0); return true;
  }
  function cliffs() {      // the rocks beside the run
    if (hill.cliff) return true; const n = CLIFF.n, t = hill.cliff = gl.createTexture(), f = gl.createFramebuffer(), more = gl.getExtension('EXT_texture_filter_anisotropic'); gl.activeTexture(gl.TEXTURE9); gl.bindTexture(gl.TEXTURE_2D, t); gl.texStorage2D(gl.TEXTURE_2D, 10, gl.RGBA8, n, n); gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR_MIPMAP_LINEAR); if (more) gl.texParameterf(gl.TEXTURE_2D, more.TEXTURE_MAX_ANISOTROPY_EXT, 4);
    gl.bindFramebuffer(gl.FRAMEBUFFER, f); gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, t, 0); gl.viewport(0, 0, n, n); gl.disable(gl.DEPTH_TEST); blend(false); gl.bindVertexArray(M.none); use(hill.progs.cliff, {}); gl.drawArrays(gl.TRIANGLES, 0, 3); gl.generateMipmap(gl.TEXTURE_2D); gl.enable(gl.DEPTH_TEST); gl.bindFramebuffer(gl.FRAMEBUFFER, null); gl.deleteFramebuffer(f); gl.activeTexture(gl.TEXTURE0); return true;
  }
  function bake() {      // the two pictures, the first time the sea is drawn
    const more = gl.getExtension('EXT_texture_filter_anisotropic'), f = gl.createFramebuffer(); gl.bindFramebuffer(gl.FRAMEBUFFER, f); gl.viewport(0, 0, TILE, TILE); gl.disable(gl.DEPTH_TEST); blend(false); gl.bindVertexArray(M.none);
    tiles = ['ripple', 'lace', 'froth'].map(k => { const t = gl.createTexture(); gl.activeTexture(gl.TEXTURE4); gl.bindTexture(gl.TEXTURE_2D, t); gl.texStorage2D(gl.TEXTURE_2D, 10, gl.RGBA8, TILE, TILE); gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, t, 0); use(P[k], {}); gl.drawArrays(gl.TRIANGLES, 0, 3); gl.generateMipmap(gl.TEXTURE_2D); gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR_MIPMAP_LINEAR); if (more) gl.texParameterf(gl.TEXTURE_2D, more.TEXTURE_MAX_ANISOTROPY_EXT, 4); return t; });
    gl.bindFramebuffer(gl.FRAMEBUFFER, null); gl.deleteFramebuffer(f); gl.enable(gl.DEPTH_TEST); gl.activeTexture(gl.TEXTURE0);
  }
  const U3 = [0, 1, 0];
  function light(grey) { return {uSun: norm([.05, .3, -.95]), uSunC: mul(lerp([1.5, 1.2, .86], [.42, .45, .48], grey), 1), uLow: lerp(rgb('#FFE3BF'), rgb('#C3CDCF'), grey), uHigh: lerp(rgb('#5FAFD6'), rgb('#72848D'), grey), uGrey: grey}; }
  // Sixty pictures a second come before sharpness: on a phone, held close and warm in the hand, the picture starts with 2.2 points to a point of the page (2 elsewhere), and
  // wherever more than one picture in ten comes late it gets fewer, a sixth at a time, as long as that helps, and never so few that it looks soft. What was found is kept from one ride to the next.
  const HANDHELD = typeof matchMedia === 'function' && matchMedia('(pointer:coarse)').matches, ease = {k: 1, back: 1, late: 0, sum: 0, n: 0, was: 0, skip: 150, done: false, fixed: false}, LEAST = HANDHELD ? .64 : .5;
  function pace(dt) {
    if (ease.fixed || !dt || dt > .2) return; if (ease.skip > 0) { ease.skip--; return; } ease.sum += dt; if (dt > .0215) ease.late++; if (++ease.n < 90) return; const avg = ease.sum / ease.n, late = ease.late / ease.n; ease.n = ease.sum = ease.late = 0;
    // fewer points only for as long as that helps: where as many pictures come late afterwards it is not the points, and they are given back (on a phone it blurred the picture for nothing)
    if (ease.was) { const helped = late < ease.was * .6; ease.was = 0; if (!helped) { ease.k = ease.back; ease.done = true; if (avg > .0285) ease.fixed = true; return; } }
    if (ease.done && late < .35) return; if (late > .1 && ease.k > LEAST) { ease.back = ease.k; ease.was = late; ease.done = false; ease.k = max(LEAST, ease.k * .84); }
  }
  /* The scene is drawn with as many points as the chip has time for (`pw`, `ph`: on a phone some 330,000 to begin with, `ease.k` for fewer), and the last pass lays it onto the canvas, which always has the
     screen's own fineness, and sharpens it there. A canvas of few points that the browser draws out to the screen looks out of focus. */
  let pw = 1, ph = 1; const size = () => { const f = focus(), d = min(window.devicePixelRatio || 1, HANDHELD ? 2.4 : 2) * f, w = max(1, Math.round(cv.clientWidth * d)), h = max(1, Math.round(cv.clientHeight * d)); if (cv.width !== w || cv.height !== h) { cv.width = w; cv.height = h; } const k = ease.k * (HANDHELD && f === 1 ? min(1, sqrt(33e4 / (w * h))) : 1); pw = max(1, Math.round(w * k)); ph = max(1, Math.round(h * k)); };
  const blend = on => { on ? gl.enable(gl.BLEND) : gl.disable(gl.BLEND); gl.depthMask(!on); };
  const rod = base => (a, b, r0, r1, c, g = .1) => { use(P.limb, {...base, uP: a, uQ: b, uRad: [r0, r1], uC0: c, uGloss: g}); draw(capM); };
  // what somebody wears: which body, what is on the head, the colours, and how much of arms and legs is covered
  const bodies = {}, growing = {}, again = {};
  // a point of the body as tools/rider.mjs packs it
  const flesh = m => { const a = gl.createVertexArray(), b = gl.createBuffer(), e = gl.createBuffer(); gl.bindVertexArray(a); gl.bindBuffer(gl.ARRAY_BUFFER, b); gl.bufferData(gl.ARRAY_BUFFER, m.v, gl.STATIC_DRAW); [[3, gl.SHORT, false, 0], [2, gl.UNSIGNED_BYTE, true, 6], [4, gl.BYTE, true, 8], [4, gl.BYTE, true, 12], [2, gl.UNSIGNED_SHORT, true, 16], [4, gl.UNSIGNED_BYTE, false, 20], [4, gl.UNSIGNED_BYTE, true, 24]].forEach(([n, t, z, o], i) => { gl.enableVertexAttribArray(i); gl.vertexAttribPointer(i, n, t, z, FIGURE.STEP, o); }); gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, e); gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, m.i, gl.STATIC_DRAW); gl.bindVertexArray(null); return {a, n: m.i.length, parts: m.parts}; };
  const picture = i => { const t = gl.createTexture(); gl.activeTexture(gl.TEXTURE2); gl.bindTexture(gl.TEXTURE_2D, t); gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, i); gl.generateMipmap(gl.TEXTURE_2D); gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR_MIPMAP_LINEAR); gl.activeTexture(gl.TEXTURE0); return t; };
  function grown(what, now, ms = raf ? 13 : 8) {      // body and head come over the net, helmet and boots are made: one thing at a time, a few milliseconds of it
    for (const k of ['head', what]) if (!bodies[k]) { const bare = k === 'snow', m = FIGURE.here[k], p = bare ? [] : FIGURE.here['maps ' + k]; if (!m || !p) { if (!(performance.now() < again[k])) { again[k] = performance.now() + 5000; for (const f of bare ? [FIGURE.load] : [FIGURE.load, FIGURE.maps]) f(k).catch(() => {}); } return false; } bodies[k] = {...flesh(m), maps: p.map(picture)}; if (!now) return false; }
    const w = what + ' on'; if (what === 'snow' || bodies[w]) return true; const g = growing[w] = growing[w] || FIGURE.grow(what), t = performance.now(); let r; do r = g.next(); while (!r.done && (now || performance.now() - t < ms)); if (!r.done) return false;
    bodies[w] = flesh(r.value); delete growing[w]; return true;
  }
  // what the sun sees of them: drawn from its side into a picture of depths before anything that looks it up. `rides`: [mesh, place, along, up, across] of the board or skis
  const SHADE_N = 768; let castT = null, castF = null;
  function cast(j, wear, rides, sun, mid, wide) {
    grown(wear.body, true); if (!castT) { castT = gl.createTexture(); gl.activeTexture(gl.TEXTURE1); gl.bindTexture(gl.TEXTURE_2D, castT); gl.texStorage2D(gl.TEXTURE_2D, 1, gl.DEPTH_COMPONENT24, SHADE_N, SHADE_N); for (const [k, v] of [[gl.TEXTURE_MIN_FILTER, gl.LINEAR], [gl.TEXTURE_MAG_FILTER, gl.LINEAR], [gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE], [gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE], [gl.TEXTURE_COMPARE_MODE, gl.COMPARE_REF_TO_TEXTURE], [gl.TEXTURE_COMPARE_FUNC, gl.LEQUAL]]) gl.texParameteri(gl.TEXTURE_2D, k, v); castF = gl.createFramebuffer(); gl.bindFramebuffer(gl.FRAMEBUFFER, castF); gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.DEPTH_ATTACHMENT, gl.TEXTURE_2D, castT, 0); gl.drawBuffers([gl.NONE]); }
    const f = mul(sun, -1), r = norm(cross(f, [0, 1, 0])), u = cross(r, f), k = 1 / wide, m = [r[0] * k, u[0] * k, f[0] / 4, 0, r[1] * k, u[1] * k, f[1] / 4, 0, r[2] * k, u[2] * k, f[2] / 4, 0, -dot(r, mid) * k, -dot(u, mid) * k, -dot(f, mid) / 4, 1], rows = FIGURE.bones(j), coat = wear.body === 'coat';
    gl.activeTexture(gl.TEXTURE1); gl.bindTexture(gl.TEXTURE_2D, null); gl.bindFramebuffer(gl.FRAMEBUFFER, castF); gl.viewport(0, 0, SHADE_N, SHADE_N); gl.clear(gl.DEPTH_BUFFER_BIT); use(P.castP, {uVP: m, uB: rows, uCut: wear.cut || [.545, .8], uGlove: 0, uBoot: 0, uWear: 0, uPart: 0}); for (const k of ['head', wear.body]) { const m = bodies[k]; if (k === 'snow') gl.uniform1i(P.castP.u.uPart[0], 3); gl.bindVertexArray(m.a); if (k === 'snow') for (const p of wear.on) gl.drawElements(gl.TRIANGLES, m.parts[p][1], gl.UNSIGNED_SHORT, m.parts[p][0] * 2); else gl.drawElements(gl.TRIANGLES, m.n, gl.UNSIGNED_SHORT, 0); }
    for (const [b, o, x, y, z] of rides) { use(P.castB, {uVP: m, uO: o, uX: x, uY: y, uZ: z}); draw(b); } gl.bindFramebuffer(gl.FRAMEBUFFER, null); gl.viewport(0, 0, pw, ph); gl.bindTexture(gl.TEXTURE_2D, castT); gl.activeTexture(gl.TEXTURE0); return {uCast: 1, uFrom: m, uB: rows};
  }
  function person(base, wear) {
    const c = wear.paint, part = P.person.u.uPart[0], coat = wear.body === 'coat', snowy = wear.body === 'snow'; use(P.person, {...base, uC3: c[5] || c[0], uC6: c[6] || c[0], uDust: wear.dust || 0, uC0: c[0], uC1: c[1], uC2: c[2], uC4: c[3], uC5: c[4], uWear: wear.kind, uCut: wear.cut || [.545, .8], uGlove: wear.gloves ? 1 : 0, uBoot: wear.boots ? 1 : 0, uWet: coat || snowy ? 0 : 1, uSkin: 2, uBump: 3});
    (snowy ? ['head'] : ['head', wear.body]).forEach((k, i) => { const m = bodies[k]; m.maps.forEach((t, n) => { gl.activeTexture(gl.TEXTURE2 + n); gl.bindTexture(gl.TEXTURE_2D, t); }); gl.uniform1i(part, i ? coat ? 2 : 1 : 0); gl.bindVertexArray(m.a); gl.drawElements(gl.TRIANGLES, m.n, gl.UNSIGNED_SHORT, 0); }); gl.activeTexture(gl.TEXTURE0);
    const m = bodies[snowy ? 'snow' : wear.body + ' on']; gl.uniform1i(part, 3); gl.bindVertexArray(m.a); for (const p of wear.boots && !coat && !snowy ? ['boots', ...wear.on] : wear.on) gl.drawElements(gl.TRIANGLES, m.parts[p][1], gl.UNSIGNED_SHORT, m.parts[p][0] * 2);
  }
  // by how cold it feels: gloves and boots, a full suit, a short one, or only shorts
  const suitFor = felt => { const f = felt == null ? 14 : felt, c = f > 23 ? [COL.short, COL.sun, COL.line, COL.hair, COL.foot] : [COL.suit, COL.arm, COL.line, COL.hair, COL.foot]; return {body: 'suit', kind: 0, paint: c, on: ['curls'], gloves: f < 9.5, boots: f < 14, cut: f > 23 ? [-1, .3] : f > 19 ? [.2, .3] : [.545, .8]}; };
  const RAIN = {body: 'coat', kind: 2, on: ['beanie'], gloves: false, boots: true, paint: ['#F0B429', '#E8A317', '#16323D', '#2B6F7C', '#243B47'].map(rgb)};
  function aside(base) { const j = W.pose(W.dt || 0), [at, F, N] = j.board; W.stood = j; if (!bodyMesh.Shortboard) bodyMesh.Shortboard = mesh(boardMesh(BOARDS.Shortboard), [3, 3, 3]); Object.assign(base, cast(j, RAIN, [[bodyMesh.Shortboard, at, F, N, cross(F, N)]], base.uSun, j.hip, 1.5)); }      // (their shadow, before anything is drawn)
  function ashore(base, v) {      // the one who looked and stayed out of it
    const {S} = W, b = BOARDS.Shortboard, j = W.stood, c = b.paint.map(rgb), [at, F, N] = j.board, ankle = p => add(p, U3, -.09), sun = [-base.uSun[0], 0, -base.uSun[2]];
    use(P.sand, {...base, tF: 5, uEdge: S.edge, uT: S.T, uB0: ankle(j.anF), uB1: ankle(j.anB), uB2: add(ankle(j.anB), sun, 1.6)}); draw(sandM);
    use(P.body, {...base, uO: at, uX: F, uY: N, uZ: cross(F, N), uC0: c[0], uC1: c[1], uC2: c[2], uPaint: 1}); draw(bodyMesh.Shortboard); person(base, RAIN);
  }
  // whoever films it rides along: comes round a little with every turn, leans into it, and is always a moment late
  function film(dt) { const {S, R} = W, go = S.mode === 'go', w = (k, to, hz) => spring(S, k, to, hz, 1, dt); S.rush = mix(S.rush || 0, go ? clamp((R.S - 3.5) / 4.5) : 0, near(dt, 1.2)); return S.film = {come: w('come', go ? clamp((R.th - .1) * .3, -.24, .2) : 0, .28), tip_: w('tip', go ? clamp(-R.w * .05, -.07, .07) : 0, .4), up_: w('upp', go ? clamp((R.y - .5 * S.H) * .4, -.4, S.fly ? 1.1 : .5) : 0, .5)}; }
  function seaDraw() {
    const {S, R} = W, asp = pw / ph, WIDE = S.mode === 'empty' ? 1 : 1.5 + .1 * (S.rush || 0), {come, tip_, up_} = S.film || film(0), tan = Math.tan(15 * PI / 180) * WIDE * max(1, 1.18 / asp) , H = S.camH, big = S.b.l > 2.5 ? .7 : 0;
    const dist = (5.7 + 2.75 * H + big) / (.12 + .88 * WIDE), yaw = .36 + over.yaw + come, tilt = .15 + .02 * H + over.tilt, at = [S.cam - S.off * H * .8 - .1, .62 + .42 * H + up_ - (S.sink || 0), S.mode === 'empty' ? .2 * H : S.az == null ? R.z * .55 : S.az], eye = add(at, [sin(yaw) * cos(tilt) * dist, sin(tilt) * dist, cos(yaw) * cos(tilt) * dist]); eye[1] = max(eye[1], .55);
    if (S.mode === 'empty') { const O = S.stand, a = -.95 + over.yaw, d = 6.1 * max(1, .82 / asp), k = .55 * min(1.2, asp); at.splice(0, 3, O[0] - .58 * k, O[1] + 1.08, O[2] - .81 * k); eye.splice(0, 3, at[0] + sin(a) * d, at[1] + .35 + over.tilt * 3, at[2] + cos(a) * d); }
    if (want.near) { const m = add(R.O, [0, .95, 0]), d = norm(sub(eye, at)), y = want.from || 0; at.splice(0, 3, ...m); eye.splice(0, 3, ...add(m, spin(d, [0, 1, 0], y), want.near)); }
    if (hand.near && S.mode !== 'empty') { const m = W.rag ? W.rag.p.hip : add(R.O, [0, .85, 0]), y = hand.yaw || 0, t = hand.tilt || 0; at.splice(0, 3, ...m); eye.splice(0, 3, ...add(m, [sin(y) * cos(t), sin(t), cos(y) * cos(t)], hand.near)); if (!hand.bare) eye[1] = max(eye[1], W.ground(eye[0], eye[2]) + .3); }
    S.eyes = norm([1, 0, -.12]); const v = view(eye, at, tan, asp, tip_); sight = hand.bare ? null : {m: v.m, x: S.cam, at: S.cam, go: S.mode === 'empty' ? 0 : R.vx}; const L = light(hand.bare ? 0 : S.grey), mids = lerp(rgb('#2D9A98'), rgb('#6E8B90'), S.grey), wave = {tW: 0, tR: 4, tF: 5, tB: 6, uH: S.H, uHol: S.hol, uPx: S.px, uLs: S.H * .8 + .8, uT: S.T, uC: S.c, uA: S.amp, uM: S.mess, uL: S.lump, uRx: R.x, uCl: S.clear}, tint = (a, b, c) => lerp(lerp(rgb(a), rgb(b), S.grey), rgb(c), .8 * S.mess);
    if (!tiles) bake(); gl.activeTexture(gl.TEXTURE4); gl.bindTexture(gl.TEXTURE_2D, tiles[0]); gl.activeTexture(gl.TEXTURE5); gl.bindTexture(gl.TEXTURE_2D, tiles[1]); gl.activeTexture(gl.TEXTURE6); gl.bindTexture(gl.TEXTURE_2D, tiles[2]);
    const land = hand.bare ? 0 : rocks(want.still != null), base = {...L, uVP: v.m, uEye: eye, uMidL: mids}, stays = S.mode === 'empty', j = stays ? null : W.pose(W.dt || 0), wear = stays ? null : suitFor(S.felt), [O, F, B] = W.free ? [W.free.o, W.free.F, W.free.N] : [R.O, R.F, R.B];
    if (stays) aside(base); else { if (!bodyMesh[W.name]) bodyMesh[W.name] = mesh(boardMesh(S.b), [3, 3, 3]); Object.assign(base, cast(j, wear, [[bodyMesh[W.name], O, F, B, cross(F, B)]], L.uSun, lerp(j.hip, lerp(j.anF, j.anB, .5), .4), 1.5)); }
    if (hand.bare) gl.clearColor(.8, .85, .87, 1); spread(); gl.activeTexture(gl.TEXTURE0); gl.bindTexture(gl.TEXTURE_2D, tex); gl.depthFunc(gl.LEQUAL);
    const lift = () => { use(P.sky, {...L, tM: 7, uLand: land * land * (3 - 2 * land), uPast: .1 * (1 - exp(-max(0, S.cam) / 80)), uF: v.f, uR: v.r, uU: v.u, uTan: [tan * asp, tan], uT: S.T}); gl.bindVertexArray(M.none); gl.depthMask(false); gl.drawArrays(gl.TRIANGLES, 0, 3); gl.depthMask(true); };      // (the sky, after the water: it is only worked out where nothing stands before it)
    const hide = stays, tip = [L.uSun[0] * -1.5, 0, L.uSun[2] * -1.5], dry = S.mode === 'down' ? 1 - step3(0, .22, S.t - S.fell) : 1, edge = edges[W.name] || (edges[W.name] = {hull: hullOf(S.b), at: edgeOf(S.b)});
    use(P.water, {...L, ...wave, uVP: v.m, uX: S.cam, uShore: S.mode === 'empty' ? S.edge : 1e5, uEye: eye, uB0: add(O, F, -S.b.l * .4), uB1: add(O, F, S.b.l * .4), uB2: [O[0] + tip[0], O[1] - .25, O[2] + tip[2]], uGone: hide ? 1 : 0, uDry: hide || S.H < .02 ? 0 : dry, uLen: S.b.l, uNotch: S.b.tail === 'swallow' ? .1 : 0, uO: O, uF: F, uB: B, uHull: edge.hull, uWind: S.wind, uDeep: tint('#0B4552', '#33535A', '#41544F'), uMid: tint('#188C92', '#547C80', '#6B7F72'), uThin: tint('#7DE8CB', '#9DC4BC', '#A8B59C')}); if (!hand.bare) { waters(v.m, S.cam, S.H); lift(); }
    if (hide) ashore(base, v); else {
      const c = S.b.paint.map(rgb);
      use(P.body, {...base, uO: O, uX: F, uY: B, uZ: cross(F, B), uC0: c[0], uC1: c[1], uC2: c[2], uPaint: 1}); draw(bodyMesh[W.name]);
      const limb = rod(base); person(base, wear);
      if (j.shaft) { const [a, b, d] = j.shaft; limb(add(a, d, -.03), b, .016, .016, COL.foot, .6); limb(add(b, d, .02), add(b, d, .3), .045, .075, COL.orange, .5); }
      if (W.free) { const a = j.anB, b = add(O, F, -S.b.l * .46); let p = a; for (let i = 1; i <= 7; i++) { const t = i / 7, q = add(lerp(a, b, t), [0, -.5 * t * (1 - t) * clamp(2.4 - len(sub(a, b)), 0, 1.4) + .06 * sin(t * 9 + S.t * 3), .1 * sin(t * 7)]); limb(p, q, .009, .009, COL.foot, .5); p = q; } }
      if (hand.bare) return;
      const white = mul(lerp(L.uLow.map(x => Math.pow(x, .45)), [1, 1, 1], .8), 1 - .1 * S.grey), far = ARC[Math.round(.585 * (NS - 1))] * S.H, track = S.trail.slice(); if (track.length && S.mode === 'go') { const [x, a] = W.tail(), l = track[0]; if (hypot(x - l.x, a - l.a) > .02) track.unshift({...l, x, a, t: 0, at: R.run}); }
      const n = min(112, track.length), sea = {uDeep: tint('#0B4552', '#33535A', '#41544F'), uMid: tint('#188C92', '#547C80', '#6B7F72')};
      if (n > 2) { const a = new Float32Array(n * TRIBS * 11), on = track.map(p => W.look3(p.x, p.a)); let o = 0, before = null; for (let i = 0; i < n; i++) { const p = track[i], g = on[i], old = p.t / 3, gone = (1 - old * old) * step3(1.02, .7, W.peel(p.x)) * step3(0, .14 * S.H + .04, far - p.a + (S.H < .22 ? 9 : 0)), k = p.k * gone, w = p.w * (.45 + .6 * step3(0, .3, p.t) + p.t * .36), high = gone * exp(-p.t * 2.6) * .15 * p.k * step3(0, .05, p.t); let nm = norm(cross([1, 0, 0], g.t)); if (nm[1] < 0) nm = mul(nm, -1); const way = sub(on[max(0, i - 3)].p, on[min(n - 1, i + 3)].p); let out = norm(cross(way, nm)); if (before) out = norm(lerp(before, dot(out, before) < 0 ? mul(out, -1) : out, .4)); before = out;
        for (let r = 0; r < TRIBS; r++) { const s = r / (TRIBS - 1) * 2 - 1, u = (abs(s) - .55) / .2, e = exp(-u * u), side = high * (1 + (p.o || 0) * s * 1.1), rise = side * e, lean = rise * -2 * u / .2 * Math.sign(s) / (w * .5), q = add(add(g.p, out, s * w * .5), nm, .025 + rise), nn = norm(add(nm, out, -clamp(lean, -1.6, 1.6))); a.set([...q, s, p.at * 1.1, k * step3(-.02, .12, p.t), old, ...nn, clamp(high * 9)], o); o += 11; } }
        blend(true); use(P.wake, {...L, ...sea, tF: 5, tB: 6, uVP: v.m, uC0: white, uEye: eye}); pour(wakeM, a, (n - 1) * (TRIBS - 1) * 6); blend(false); }
      if (dry > 0 && S.H > .02) { blend(true); use(P.collar, {...L, ...sea, uVP: v.m, uC0: white, uEye: eye}); pour(collarM, collar(edge.at, O, F, B, dry), (EDGE - 1) * (LIPS.length - 1) * 6); blend(false); }
      blend(true); for (const f of S.foams) { const a = new Float32Array(49 * 7), r = f.r * (.5 + .9 * (1 - exp(-f.t * 2.2)) + .12 * f.t); for (let i = 0; i < 49; i++) { const u = i % 7 / 3 - 1, w = floor(i / 7) / 3 - 1, x = f.x + u * r, z = f.z + w * r; a.set([x, W.ground(x, z) + .035, z, u, w, f.seed + .98 * step3(0, .12, f.t), f.t / 3.4], i * 7); } use(P.foam, {uVP: v.m, uC0: white}); pour(foamM, a, 216); }
      // the crown: its rim left the water first, its foot is leaving it now
      for (const c of S.crowns) { const N = 45, a = new Float32Array(N * RIBS * 7), t = c.t, h = sqrt(c.how); let o = 0; for (let i = 0; i < N; i++) { const q = i / (N - 1) * 2 * PI, x = cos(q), z = sin(q), f = 1 + .2 * sin(q * 7 + c.seed) + .16 * sin(q * 12 + c.seed * 3); for (let k = 0; k < RIBS; k++) { const m = k / (RIBS - 1), age = m * t, left = t - age, r = .2 * c.how + 1.1 * h * left * .7 + 1.5 * h * age, up = 3.9 * h * f * exp(-3 * left) * age - G / 2 * age * age; a.set([c.p[0] + x * r + c.go[0] * age, c.p[1] + max(-.05, up), c.p[2] + z * r + c.go[2] * age, m, t / .72, q * 1.3 + c.seed, 1], o); o += 7; } } use(P.fan, {uVP: v.m, uC0: white, uC1: mids}); pour(fanM, a, (N - 1) * (RIBS - 1) * 6); } blend(false);
      for (const l of S.fans) if (l.length > 2) { const a = new Float32Array(l.length * RIBS * 7); let o = 0; for (const p of l) { const g = W.look3(p.x, min(p.a, far)).p, t = p.t, much = p.k * step3(0, .22 * S.H + .05, far - p.a + .1); for (let k = 0; k < RIBS; k++) { const m = k / (RIBS - 1), up = m * p.v[1] * t - G / 2 * t * t; a.set([g[0] + p.v[0] * m * t, g[1] + max(.01, up), g[2] + p.v[2] * m * t, m, t / .62, p.at, much], o); o += 7; } }
        blend(true); use(P.fan, {uVP: v.m, uC0: white, uC1: mids}); pour(fanM, a, (l.length - 1) * (RIBS - 1) * 6); blend(false); }
    }
    heaps(v, eye, lerp([1, .99, .97], [.89, .93, .94], S.grey), lerp([.6, .78, .83], [.58, .67, .71], S.grey), tan, L.uSun);
    torn(v, lerp([1, .985, .96], [.88, .92, .93], S.grey), lerp([.7, .8, .82], [.62, .69, .71], S.grey), tan, L.uSun);
    fly(v, lerp([1, .99, .97], [.88, .92, .93], S.grey), tan); airs(v, eye, L, lerp([1, .985, .95], [.88, .91, .92], S.grey), lerp([.9, .9, .87], [.72, .78, .8], S.grey), asp, tan, 1);
    finish(v, eye, S.eyes, .5 * S.rush, S.grey, 0);
  }
  const rim = new Float32Array(EDGE * LIPS.length * 11);
  function collar(at, O, F, B, dry) {      // for every point of the board's edge: how deep it is in the water, and what that water does
    const {S, R} = W, side = cross(F, B), wetEdge = [], nm = R.N || [0, 1, 0], acc = R.S * R.w || 0, fast = S.mode === 'go' || S.mode === 'down' ? clamp((R.S - 1) / 6) : .12, hard = clamp((abs(acc) - 2) / 10) * fast, off = acc > 0 ? -1 : 1; let o = 0;
    for (const e of at) { const p = add(add(add(O, F, e.a), B, e.y), side, e.u), go = norm(add(mul(F, e.na), side, e.nu)), aft = clamp(.5 - e.a / S.b.l), wide = .1 + .16 * aft * fast + .16 * hard + .05 * fast, q = add(p, go, wide), g0 = W.ground(p[0], p[2]), g1 = W.ground(q[0], q[2]), deep = g0 - p[1], wet = step3(-.07, .015, deep) * dry, bow = max(0, e.na), sunk = clamp(deep / .09);
      const rise = wet * (.012 + fast * (.018 + .11 * bow + .05 * sunk * (.4 + .6 * aft)) + hard * (e.u * off > 0 ? .1 : .05) * (.3 + .7 * aft)), k = wet * clamp(fast * (.34 + .7 * bow + .34 * sunk + .3 * aft) + hard * .5);
      if (k > .12) wetEdge.push([p[0], max(p[1], g0 + rise * .8), p[2], go, k, sunk, aft]);
      LIPS.forEach(m => { const inn = m < 0, u = max(0, m), f = u < .16 ? step3(0, .16, u) : (1 - (u - .16) / .84) ** 2, r = inn ? add(add(p, go, -.03 - .08 * sunk * k), B, .02 + S.b.t * .5) : [p[0] + go[0] * wide * u, m === 0 ? p[1] - .008 : mix(g0, g1, u) + rise * f + .006, p[2] + go[2] * wide * u], n = norm(add(nm, go, inn ? 0 : u < .1 ? -1.1 : 1.6 * rise / wide * (1 - u) * 2)); rim[o] = r[0]; rim[o + 1] = r[1]; rim[o + 2] = r[2]; rim[o + 3] = m; rim[o + 4] = e.run * (e.u < 0 ? -1 : 1) - (R.run || 0) * .8; rim[o + 5] = k; rim[o + 6] = step3(0, .02, deep) * dry; rim[o + 7] = n[0]; rim[o + 8] = n[1]; rim[o + 9] = n[2]; rim[o + 10] = clamp(rise * 8); o += 11; }); }
    R.wet = S.mode === 'go' ? wetEdge : null; return rim;
  }
  function torn(v, white, dark, tan, sun) { const [a, n] = clots.list(); if (!n) return; const s = [dot(sun, v.r), dot(sun, v.u)], m = hypot(...s) || 1; blend(true); use(P.clot, {uBefore: W.snow ? 1 : 0, uSea: W.snow ? 0 : 1, uVP: v.m, uC0: white, uC1: dark, uPx1: ph / tan / 2, uHalf: [pw / 2, ph / 2], uS: [s[0] / m, s[1] / m]}); gl.bindVertexArray(dropM.a); gl.bindBuffer(gl.ARRAY_BUFFER, dropM.b); gl.bufferData(gl.ARRAY_BUFFER, a.subarray(0, n * 10), gl.STREAM_DRAW); gl.drawArrays(gl.POINTS, 0, n); blend(false); }
  function heaps(v, eye, white, dark, tan, sun) { const [a, n] = surge.list(); if (!n) return; const s = [dot(sun, v.r), dot(sun, v.u)], m = hypot(...s) || 1; blend(true); use(P.surge, {uBefore: W.snow ? 1 : 0, uSnow: W.snow ? 1 : 0, uVP: v.m, uEye: eye, tB: 6, uC0: white, uC1: dark, uPx1: ph / tan / 2, uHalf: [pw / 2, ph / 2], uS: [s[0] / m, s[1] / m]}); gl.bindVertexArray(dropM.a); gl.bindBuffer(gl.ARRAY_BUFFER, dropM.b); gl.bufferData(gl.ARRAY_BUFFER, a.subarray(0, n * 10), gl.STREAM_DRAW); gl.drawArrays(gl.POINTS, 0, n); blend(false); }
  // the mist and the light in the air, over all the rest
  function airs(v, eye, L, white, dark, asp, tan, veil) {
    if (!tiles) bake(); const [a, n] = mists.list(), s = [dot(L.uSun, v.r), dot(L.uSun, v.u)], m = hypot(...s) || 1; blend(true);
    if (n) { use(P.mist, {uBefore: W.snow ? 4.75 : W.R && W.S.mode !== 'empty' ? len(sub(W.R.O, eye)) : .01, uVP: v.m, uEye: eye, tF: 5, uC0: white, uC1: dark, uPx1: ph / tan / 2, uS: [s[0] / m, s[1] / m]}); gl.bindVertexArray(dropM.a); gl.bindBuffer(gl.ARRAY_BUFFER, dropM.b); gl.bufferData(gl.ARRAY_BUFFER, a.subarray(0, n * 10), gl.STREAM_DRAW); gl.drawArrays(gl.POINTS, 0, n); }
    gl.disable(gl.DEPTH_TEST); use(P.veil, {...L, uF: v.f, uR: v.r, uU: v.u, uTan: [tan * asp, tan], uT: W.S.T, uVeil: veil}); gl.bindVertexArray(M.none); gl.drawArrays(gl.TRIANGLES, 0, 3); gl.enable(gl.DEPTH_TEST); blend(false);
  }
  /* The scene is drawn onto a sheet of its own with four looks a point, laid together once, and only then onto the page with the lens over it. Drawn on the page's canvas and copied from there half way
     through, a chip had to write everything it holds out to memory and read it back, which cost as much as the whole picture. For the same reason nothing else is drawn in the middle of it: shadows and
     the ground's first step come before `spread` */
  let desk = null, lens = null; const SAMPLES = 4;
  function spread() {
    const w = pw, h = ph; if (!desk || desk.w !== w || desk.h !== h) { if (desk) { gl.deleteFramebuffer(desk.f); gl.deleteRenderbuffer(desk.c); gl.deleteRenderbuffer(desk.d); } desk = {f: gl.createFramebuffer(), c: gl.createRenderbuffer(), d: gl.createRenderbuffer(), w, h}; gl.bindFramebuffer(gl.FRAMEBUFFER, desk.f); for (const [b, f, a] of [[desk.c, gl.RGBA8, gl.COLOR_ATTACHMENT0], [desk.d, gl.DEPTH_COMPONENT24, gl.DEPTH_ATTACHMENT]]) { gl.bindRenderbuffer(gl.RENDERBUFFER, b); gl.renderbufferStorageMultisample(gl.RENDERBUFFER, SAMPLES, f, w, h); gl.framebufferRenderbuffer(gl.FRAMEBUFFER, a, gl.RENDERBUFFER, b); } }
    gl.bindFramebuffer(gl.FRAMEBUFFER, desk.f); gl.viewport(0, 0, w, h); blend(false); gl.clear(gl.DEPTH_BUFFER_BIT | gl.COLOR_BUFFER_BIT);
  }
  function finish(v, eye, way, rush, grey, cold) {      // way: where the camera goes; the point it goes to is the one that stands still
    const w = pw, h = ph; gl.activeTexture(gl.TEXTURE0 + 10); if (!lens || lens.w !== w || lens.h !== h) { if (lens) { gl.deleteTexture(lens.t); gl.deleteFramebuffer(lens.f); } lens = {t: gl.createTexture(), f: gl.createFramebuffer(), w, h}; gl.bindTexture(gl.TEXTURE_2D, lens.t); gl.texStorage2D(gl.TEXTURE_2D, min(8, 1 + floor(Math.log2(max(w, h)))), gl.RGBA8, w, h); for (const [k, q] of [[gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE], [gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE], [gl.TEXTURE_MIN_FILTER, gl.LINEAR_MIPMAP_LINEAR], [gl.TEXTURE_MAG_FILTER, gl.LINEAR]]) gl.texParameteri(gl.TEXTURE_2D, k, q); gl.bindFramebuffer(gl.FRAMEBUFFER, lens.f); gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, lens.t, 0); }
    gl.bindFramebuffer(gl.READ_FRAMEBUFFER, desk.f); gl.bindFramebuffer(gl.DRAW_FRAMEBUFFER, lens.f); gl.invalidateFramebuffer(gl.READ_FRAMEBUFFER, [gl.DEPTH_ATTACHMENT]); gl.blitFramebuffer(0, 0, w, h, 0, 0, w, h, gl.COLOR_BUFFER_BIT, gl.NEAREST); gl.invalidateFramebuffer(gl.READ_FRAMEBUFFER, [gl.COLOR_ATTACHMENT0]);
    gl.bindFramebuffer(gl.FRAMEBUFFER, null); gl.viewport(0, 0, cv.width, cv.height); gl.bindTexture(gl.TEXTURE_2D, lens.t); gl.generateMipmap(gl.TEXTURE_2D);
    const p = add(eye, way, 40), q = [0, 1, 3].map(i => v.m[i] * p[0] + v.m[4 + i] * p[1] + v.m[8 + i] * p[2] + v.m[12 + i]), k = max(abs(q[2]), .35 * hypot(q[0], q[1]), 1e-3); gl.disable(gl.DEPTH_TEST); blend(false); use(P.finish, {tS: 10, uGo: [q[0] / k, q[1] / k], uRush: rush, uAsp: w / h, uGrey: grey, uCold: cold}); gl.bindVertexArray(M.none); gl.drawArrays(gl.TRIANGLES, 0, 3); gl.enable(gl.DEPTH_TEST); gl.activeTexture(gl.TEXTURE0);
  }
  function fly(v, col, tan, ground) { const [a, n] = drops.list(ground); if (!n) return; blend(true); use(P.drop, {uBefore: W.snow ? 1 : 0, uVP: v.m, uC0: col, uPx1: ph / tan / 2, uHalf: [pw / 2, ph / 2], uSh: .02 * rate}); gl.bindVertexArray(dropM.a); gl.bindBuffer(gl.ARRAY_BUFFER, dropM.b); gl.bufferData(gl.ARRAY_BUFFER, a.subarray(0, n * 10), gl.STREAM_DRAW); gl.drawArrays(gl.POINTS, 0, n); blend(false); }

  /* ---- the mountain ---- */
  // skis: how wide each is; snowboards: length and width. beat: seconds a pair of turns, wide: how far they swing (radians from straight down)
  const PLANKS = {
    'Powder skis': {ski: 1, l: 1.86, w: .128, beat: 3, wide: .78, paint: ['#F2C14B', '#14606A', '#2A3E66'], tip: .16, fast: 12},
    'All-mountain skis': {ski: 1, l: 1.78, w: .102, beat: 3.2, wide: .85, paint: ['#4F7FC4', '#F2C14B', '#1B2A4A'], tip: .12, fast: 13},
    'Piste carvers': {ski: 1, l: 1.68, w: .08, beat: 3.7, wide: 1.12, paint: ['#E0436E', '#F4F2EE', '#1B2A4A'], tip: .08, fast: 16},
    'Rock skis': {ski: 1, l: 1.72, w: .09, beat: 2.5, wide: .7, paint: ['#8B95A6', '#5E6878', '#3B4454'], tip: .09, fast: 8},
    'Powder board': {l: 1.64, w: .29, tail: 'swallow', beat: 3.6, wide: .86, paint: ['#F2C14B', '#14606A', '#2A3E66'], tip: .16, fast: 12, set: -.13},
    'Directional all-mountain': {l: 1.58, w: .27, tail: 'round', beat: 3.6, wide: .9, paint: ['#4F7FC4', '#F2C14B', '#1B2A4A'], tip: .12, fast: 12, set: -.05},
    'Stiff carver': {l: 1.62, w: .25, tail: 'round', beat: 4.2, wide: 1.15, paint: ['#E0436E', '#F4F2EE', '#1B2A4A'], tip: .09, fast: 15, set: -.03},
    'Soft twin': {l: 1.5, w: .27, tail: 'round', beat: 2.9, wide: .72, paint: ['#79C2A8', '#FF7A2B', '#1B2A4A'], tip: .12, fast: 10, set: 0, hop: 1},
    'Rock board': {l: 1.54, w: .27, tail: 'round', beat: 2.9, wide: .7, paint: ['#8B95A6', '#5E6878', '#3B4454'], tip: .11, fast: 8, set: 0}
  };
  const ALPHA = 23 * PI / 180, SA = sin(ALPHA), CA = cos(ALPHA), DOWN = [0, -SA, CA], OUT = [0, CA, SA];      // the fall line, and straight out of the slope
  const ROLL = [[.015, .083, 0, 1.05], [.12, .052, 2.1, .6], [-.21, .11, 4.2, .2], [.33, .19, 1.2, .07]], SIDE = [9, .024, 1.55], DIP = [7, .0021];      // DIP: from so many metres ahead the hill falls away under the eye, by so much times the square: the valley opens behind that edge
  // ramps of snow for whoever rides it themselves: [across, down, how wide, how high]; the way up is as long as RAMP, behind the lip it falls away. (The same sum as `ramp` in the shaders)
  const FLOAT = 8.6, RAMP = 4.4, ramps = [[0, 0, 0, 0]], rampAt = (x, d) => { let h = 0; for (const [a, b, w, k] of ramps) { if (!k) continue; const t = (d - b) / RAMP + 1; if (t > 0 && t < 1.07) h += k * min(t, 1) ** 2 * (1 - step3(1, 1.068, t)) * step3(.7, 0, abs(x - a) - w / 2); } return h; };
  const rollAt = (x, d) => rampAt(x, d) + ROLL.reduce((a, [k, m, f, h]) => a + h * sin(x * k + d * m + f), 0) + SIDE[1] * max(0, abs(x) - SIDE[0]) ** SIDE[2], TRACK = 512, CELL = .2;
  const SNOW = `
uniform sampler2D tTr; uniform float uT, uFresh, uFirm, uSlush, uBare, uD, uTwo;
uniform vec4 uKick[1]; float ramp(vec2 p){ float h = 0.; for (int i = 0; i < 1; i++) { vec4 k = uKick[i]; if (k.w <= 0.) continue; float t = (p.y - k.y) / ${RAMP} + 1.; if (t > 0. && t < 1.07) h += k.w * min(t, 1.) * min(t, 1.) * (1. - smoothstep(1., 1.068, t)) * smoothstep(.7, 0., abs(p.x - k.x) - k.z * .5); } return h; }
float roll(vec2 p){ return ramp(p) + ${ROLL.map(([k, m, f, h]) => `${h.toFixed(3)} * sin(p.x * ${k.toFixed(3)} + p.y * ${m.toFixed(3)} + ${f.toFixed(2)})`).join(' + ')} + ${SIDE[1]} * pow(max(abs(p.x) - ${SIDE[0].toFixed(1)}, 0.), ${SIDE[2]}); }
// rocks that stand out of the snow on both sides of the run: how much of the picture of rocks is there
uniform sampler2D tC; uniform float uRoom; float crags(vec2 q){ float s = abs(q.x + 2.6 * sin(q.y * .043 + 1.)) - uRoom; return smoothstep(10.5 - 2. * uBare, 24. - 5. * uBare, s) * smoothstep(.40 - .1 * uBare, .66, vn(q * .041 + 7.) * .72 + .28 * vn(q * .13)); }
// the line that was skied: its place across the slope for every step down it, how deep, how wide; x: how deep here, y: loose snow beside it
float broad = 0.;
vec4 mark(float k){ return texelFetch(tTr, ivec2(int(mod(k, ${TRACK}.)), 0), 0); }
vec2 line(vec2 p){ float k = p.y / ${CELL.toFixed(2)}, i = floor(k), f = k - i; if (p.y > uD || p.y < uD - ${((TRACK - 6) * CELL).toFixed(1)}) return vec2(0); vec4 a = mark(i), b = mark(i + 1.), t = mix(a, b, f); if (a.y == 0. || b.y == 0. || abs(a.x - b.x) > 1.5) return vec2(0);
  vec4 c = mark(i - 1.), d = mark(i + 2.); float m0 = c.y == 0. || abs(c.x - a.x) > 1.5 ? b.x - a.x : .5 * (b.x - c.x), m1 = d.y == 0. || abs(d.x - b.x) > 1.5 ? b.x - a.x : .5 * (d.x - a.x), f2 = f * f, f3 = f2 * f; t.x = (2. * f3 - 3. * f2 + 1.) * a.x + (f3 - 2. * f2 + f) * m0 + (3. * f2 - 2. * f3) * b.x + (f3 - f2) * m1;
  float lean = 1. / sqrt(1. + pow(mix(m0, m1, f) / ${CELL.toFixed(2)}, 2.)), u = (p.x - t.x) * lean, w = t.z; broad = w; if (uTwo > .5) u = abs(u) - t.w; float g = exp(-pow(abs(u) / w, 2.6)), side = exp(-pow((abs(u) - w * 1.5) / (w * .7), 2.)); return vec2(g * t.y, side * t.y); }`;
  /* The rocks beside the run, once, as a picture that goes on without a seam: how high (r), how it leans (g, b), and where the stone is bare (a) */
  const CLIFF = {w: 46, h: 5.2, n: 1024};
  const FS_CLIFF = HEAD + NOISE + `in vec2 v; out vec4 o;
float gn(vec2 p, float n){ vec2 i = floor(p), f = p - i, u = f * f * f * (f * (f * 6. - 15.) + 10.); vec4 k; for (int j = 0; j < 4; j++) { vec2 c = vec2(j & 1, j >> 1); vec2 g = h2(mod(i + c, n) + n * 1.7) * 2. - 1.; k[j] = dot(g, f - c); } return mix(mix(k.x, k.y, u.x), mix(k.z, k.w, u.x), u.y); }
float up_(vec2 p){ vec2 w = vec2(gn(p * 4., 4.), gn(p * 4. + 17., 4.)) * .09; p += w; float a = 0., b = .55, n = 5., k = 1.; for (int i = 0; i < 7; i++) { float r = 1. - abs(gn(p * n, n)) * 1.75; r *= r; a += b * r * k; k = clamp(r * 1.3, 0., 1.); b *= .47; n *= 2.; } float big = smoothstep(-.12, .42, gn(p * 3. + 5., 3.)), t = a * 8. + gn(p * 9., 9.) * 1.4, s = floor(t) + smoothstep(.12, .78, fract(t)); return big * mix(a, s / 8., .55); }
void main(){ vec2 p = v * .5 + .5; float e = 1. / ${CLIFF.n}., h = up_(p); vec2 g = vec2(up_(p + vec2(e, 0)) - up_(p - vec2(e, 0)), up_(p + vec2(0, e)) - up_(p - vec2(0, e))) / (2. * e) * ${(CLIFF.h / CLIFF.w).toFixed(4)}; o = vec4(h, clamp(g * .16 + .5, 0., 1.), smoothstep(.62, 1.15, length(g) + .5 * gn(p * 40., 40.)) * smoothstep(.02, .12, h)); }`;
  /* What lies on open snow, once, as a picture without a seam: the drifts a wind leaves, steep on one side (height r, slope g, b), and crumbs of snow, or stones where it is bare (a) */
  const DRIFT = {n: 1024, k: .05};
  const FS_DRIFT = HEAD + NOISE + `in vec2 v; out vec4 o;
float gn(vec2 p, vec2 n){ p *= n; vec2 i = floor(p), f = p - i, u = f * f * f * (f * (f * 6. - 15.) + 10.); vec4 k; for (int j = 0; j < 4; j++) { vec2 c = vec2(j & 1, j >> 1); vec2 g = h2(mod(i + c, n) + n.x * 1.7 + n.y * 3.1) * 2. - 1.; k[j] = dot(g, f - c); } return mix(mix(k.x, k.y, u.x), mix(k.z, k.w, u.x), u.y); }
float up_(vec2 p){ p += vec2(gn(p, vec2(3.)), gn(p + .37, vec2(4.))) * .07; float a = 1. - abs(gn(p, vec2(3., 7.))) * 1.9, b = 1. - abs(gn(p + .21, vec2(6., 15.))) * 1.8, w = smoothstep(-.35, .35, gn(p, vec2(4.))); a = max(a, 0.); b = max(b, 0.); return a * a * .5 + b * b * .24 * w + .22 * gn(p, vec2(5.)) + .1 * gn(p, vec2(17., 34.)) + .05 * gn(p, vec2(48., 71.)) + .15; }
float crumb(vec2 p, float n){ p *= n; vec2 i = floor(p); float r = 0.; for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) { vec2 c = i + vec2(x, y), k = mod(c, n), s = h2(k + n); float z = h1(k + 3.7 + n); z = .12 + .42 * z * z * z; vec2 d = p - c - .2 - .6 * s; d *= mat2(1., .3, -.25, 1.15); r = max(r, step(.45, h1(k + 9.1)) * sqrt(max(0., 1. - dot(d, d) / (z * z))) * z * 1.8); } return r; }
void main(){ vec2 p = v * .5 + .5; float e = 1. / ${DRIFT.n}.; vec2 g = vec2(up_(p + vec2(e, 0)) - up_(p - vec2(e, 0)), up_(p + vec2(0, e)) - up_(p - vec2(0, e))) / (2. * e); o = vec4(up_(p), g * ${DRIFT.k} + .5, max(crumb(p, 14.), .6 * crumb(p + .3, 37.))); }`;
  const VS_SNOW = HEAD + NOISE + SNOW + `
layout(location = 0) in vec4 a; uniform mat4 uVP; uniform vec2 uAt; uniform float uMid; out vec3 vG;
void main(){ vec2 q = floor((uAt + a.xy) / a.zw + .001) * a.zw; vec2 l = line(q); float m = crags(q), far = max(q.y - uMid - ${DIP[0].toFixed(1)}, 0.), h = roll(q) + (fbm(q * .55) - .5) * .3 * uFresh + (.12 * l.y - l.x) * smoothstep(.09, .2, broad) + m * ${CLIFF.h.toFixed(2)} * textureLod(tC, q / ${CLIFF.w.toFixed(1)}, 1.5).r - ${DIP[1]} * far * far; vG = vec3(q, h); gl_Position = uVP * vec4(vec3(q.x, 0, 0) + vec3(0, ${(-SA).toFixed(5)}, ${CA.toFixed(5)}) * q.y + vec3(0, ${CA.toFixed(5)}, ${SA.toFixed(5)}) * h, 1.); }`;
  /* The ground is drawn in two steps. First only where it is: for every point of the picture its place on the slope and its height, a few sums. Then the snow is painted once for every point,
     from that. Painted straight onto its hundred thousand corners, most of them smaller than a point, a chip works every sum of the snow out three or four times over, and on a phone that was
     three quarters of the whole picture and what made it stumble, whatever the number of points. (Whole numbers, because every phone can draw into those; they are the bits of the real ones.) */
  const FS_LAY = HEAD + `in vec3 vG; out uvec4 o; void main(){ o = floatBitsToUint(vec4(vG, 1.)); }`;
  /* The air of the mountain: the slope runs up to a crest that stands high over the eye, so the pale band above the ground begins there. `up`: the
     sky and the glow of the low sun in it; everything far takes its colour, the slope, the trees and the mountains behind, until they are one */
  const HEIGHT = `
uniform float uThick;
vec3 up(vec3 d){ float h = max(d.y + .04, 0.) * 1.5, s = max(dot(d, uSun), 0.), a = max(dot(normalize(d.xz + 1e-5), normalize(uSun.xz)), 0.); return mix(uLow, uHigh, 1. - exp(-h * 4.2)) + uSunC * (pow(s, 6.) * .07 + pow(s, 24.) * .17 + pow(s, 260.) * .7 + exp(-h * 9.) * pow(a, 9.) * .045) * (1. - uGrey); }
vec3 away(vec3 V){ return up(normalize(vec3(-V.x, .02 * length(V.xz), -V.z))); }
float haze(float far){ return 1. - exp(-pow(max(far - 14., 0.) * .0058 * uThick, 1.5)); }
`;
  // what light lies on snow: the open sky where the sun does not come, and the low sun
  const SNOWLIGHT = `vec3 shadeC(){ return mix(vec3(.20, .285, .47), vec3(.50, .57, .67), uGrey); } vec3 sunC(){ return mix(vec3(.93, .875, .845), vec3(.80, .84, .89), uGrey); }
`;
  const FIR = {w: 1.45, y: -.25, h: 5.7, W: 512, H: 1024, n: 4};      // what a picture of one holds, in metres, and its size
  const ROW = 192, TREES = 28;      // so many trees throw a shadow
  const FS_SNOW = HEAD + NOISE + LIGHT + HEIGHT + SNOWLIGHT + SNOW + `
uniform highp usampler2D tG; uniform mat4 uVP; vec3 vP; vec2 vQ; uniform vec3 uEye, uSunS; uniform vec4 uTree[${TREES}]; uniform sampler2D tR, tW, tD; uniform float uGust; uniform vec3 uB0, uB1; uniform vec4 uPuff[12]; uniform highp sampler2DShadow uCast; uniform mat4 uFrom; out vec4 o;
float gFar = 1.; uniform float uPx;
/* How much snow one point of the picture covers, across and down the slope, in metres: a hand far away across, and because it is seen so flat a metre and more down. What is finer than that
   (so many to the metre: kept) is taken as its mean, or it stands in the distance as sharp squares that crawl and only turn into snow when they come near. */
vec2 gW = vec2(0.); float kept(float per, float wide){ return smoothstep(1., .3, per * wide); }
float fbk(vec2 p, float w){ return .5 + (vn(p) - .5) * .5 * kept(1., w) + (vn(p * 2.03 + 7.1) - .5) * .27 * kept(2.03, w) + (vn(p * 4.1 + 3.7) - .5) * .15 * kept(4.1, w) + (vn(p * 8.3 + 1.3) - .5) * .08 * kept(8.3, w); }
// the piste: smooth between two edges that wander, and beside it the snow as the wind left it
float piste(vec2 q){ return uFirm * (1. - uBare) * smoothstep(9.6, 7.8, abs(q.x + 1.1 * sin(q.y * .061) + .5 * sin(q.y * .17 + 2.))); }
// where the ground looks through: its edge follows the drifts, not a cloud
float open_(vec2 q){ return uBare < .01 ? 0. : uBare * smoothstep(.565 - .16 * min(gW.y, .5), .605 + .16 * min(gW.y, .5), fbk(q * vec2(.42, .5) + 11., .5 * gW.y) + .16 * (textureLod(tD, q / 2.7, max(1., log2(gW.y * 200. + .01))).r - .4)); }
// the lines of those who went before. x: how deep, y: snow pushed to the side, z: where an edge scraped the piste
vec3 old(vec2 q){ vec3 r = vec3(0.); if (gFar > 58.) return r; float w0 = mix(.035, .10, uFresh), n = mix(6., 2., smoothstep(.1, .5, uFresh)); for (float i = 0.; i < n; i++) { float k = .15 + .11 * fract(i * .618), a = (1.1 + 1.5 * fract(i * .37 + .2)) * (.8 + .2 * sin(q.y * .031 + i)), f = q.y * k + i * 2.4, c = uFresh > .3 ? (i < 1. ? -6.6 : 6.2) : -6. + 2.5 * i, s = a * k * cos(f), u = (q.x - c - a * sin(f)) / sqrt(1. + s * s), t = abs(sin(f)), m = abs(abs(u) - .17), w = sqrt(w0 * w0 + .6 * (gW.x * gW.x + s * s * gW.y * gW.y) / (1. + s * s));      // (as wide as the points it lies in, and as much fainter)
   
    float g = exp(-m * m / (w * w)), e = exp(-pow((abs(u) - .17 - w * 2.2) / (w * 1.3), 2.)); r.xy = max(r.xy, vec2(g, e) * (.45 + .55 * t) * w0 / w); r.z = max(r.z, exp(-u * u / .16) * smoothstep(.45, .95, t)); } r.xy *= smoothstep(58., 14., gFar); return r; }      // (far away a track is thinner than a point and would flicker)
// (every part is only worked out where it can be seen: this is asked three times for every point of the snow)
vec2 gLine; vec3 gOld; float gPiste;
float high(vec2 q, float fine){ vec2 l = line(q); gLine = l; float h = roll(q) - l.x + .14 * l.y; if (uFresh > .003) h += (fbk(q * .55, .55 * gW.y) - .5) * .3 * uFresh; if (l.y > .001) h += l.y * .22 * (vn(q * 9.) - .5);
  float P = piste(q); vec3 b = old(q); gPiste = P; gOld = b; h += (.6 * b.y - b.x) * mix(.022, .11, uFresh) * (1. - uBare); if (uBare > .01) h -= .06 * open_(q);
  if (P > .004) {      // the machine goes up and down in lanes: a small wall of snow is left between two of them
    float lane = q.x / 4.7 + .5, side = abs(fract(lane) - .5) * 4.7 - 2.35, wall = 260. / (1. + 260. * gW.x * gW.x), up_ = exp(-side * side * wall); if (up_ > .004) h += P * .022 * sqrt(wall / 260.) * up_ * (.5 + mix(.5, vn(q * vec2(9., 2.6)), kept(9., gW.x) * kept(2.6, gW.y)));
    if (fine > .35) { float comb = P * (1. - .9 * b.z) * smoothstep(.12, .42, vn(q * vec2(.5, .23) + floor(lane) * 5.)) * (1. + .56 * (vn(q * vec2(5., 7.)) - .5) * kept(7., gW.y)), y_ = q.x * 58. + floor(lane) * 2. + .5 * sin(q.y * .37); h += fine * .0036 * smoothstep(.35, .62, fine) * comb * (1. - pow(abs(sin(y_ * .5)), 1.5) * 1.6) * (1. - smoothstep(0., .05, l.x)); } }
  if (fine > .12) h += fine * smoothstep(.12, .2, fine) * ((.05 * uSlush + .012) * (fbk(q * 3.1, 3.1 * gW.y) - .5) + (uFresh > .003 ? .003 * uFresh * vn(q * 14.) * kept(14., gW.y) : 0.)); return h; }
// the body and the skis keep the sun off the snow: their picture from the sun's side, softer the further it falls
float body(vec3 p){ vec3 q = (uFrom * vec4(p, 1.)).xyz * .5 + .5; if (q.x < 0. || q.y < 0. || q.x > 1. || q.y > 1.) return 1.; float r = .0016 + .008 * clamp(q.z - .5, 0., .5), s = 0.; q.z = min(q.z, .9996) - .003; for (int i = 0; i < 9; i++) { float a = float(i) * 2.4; s += texture(uCast, q + vec3(cos(a), sin(a), 0.) * r * sqrt(float(i))); } vec2 e = smoothstep(vec2(.5), vec2(.44), abs(q.xy - .5)); return mix(1., s / 9., e.x * e.y); }
// and the trees: their own picture laid along the ground, softer the further it falls, and a hollow at the foot of each. x: how much of the sun is gone, y: how much of the sky
vec2 wood(vec2 p, float far){ vec2 r = vec2(0.); vec3 u = vec3(0., ${(-SA).toFixed(5)}, ${CA.toFixed(5)}); vec2 g = u.xy - uSunS.xy * u.z / uSunS.z; float gg = dot(g, g), gl = sqrt(gg); for (int i = 0; i < ${TREES}; i++) { vec4 t = uTree[i]; if (t.z <= 0.) break; float much = fract(t.w), z = t.z / ${(5.1 * 1.1).toFixed(3)}, w = z * 1.3; vec2 q = p - t.xy; float k = dot(q, g) / gg / t.z, d = (q.x * g.y - q.y * g.x) / gl / z;
  if (k > -.04 && k < 1. && abs(d) < ${FIR.w}) r.x = max(r.x, smoothstep(.12, .8, textureLod(tW, vec2((floor(t.w) + .5 + .492 * d / ${FIR.w}) / ${FIR.n}., (k * 5.1 - ${FIR.y}) / ${FIR.h}), clamp(max(2.2 + 2.6 * k + log2(max(far * .06, 1.)), log2(length(gW * normalize(vec2(g.y, -g.x))) * 150. + .01)), 0., 6.5)).a) * smoothstep(1., .85, k) * much); r.y = max(r.y, much * exp(-dot(q, q) / (w * w) * 1.5)); } return r; }
float glit(vec2 q, vec3 V, float far, float k){ vec2 c = floor(q * k), f = fract(q * k) - .5 - (h2(c) - .5) * .7; float h = h1(c + 7.), r = max(.09, k * far * .0011); return step(.9, h) * smoothstep(r, r * .3, length(f)) * pow(.5 + .5 * sin(h * 900. + dot(V, vec3(13., 17., 11.)) * 6.), 9.) * min(1., .012 / (r * r)); }
void main(){
  uvec4 lies = texelFetch(tG, ivec2(gl_FragCoord.xy), 0); if (lies.a == 0u) discard; vec3 g_ = uintBitsToFloat(lies.xyz); vQ = g_.xy; vP = vec3(g_.x, 0, 0) + vec3(0, ${(-SA).toFixed(5)}, ${CA.toFixed(5)}) * g_.y + vec3(0, ${CA.toFixed(5)}, ${SA.toFixed(5)}) * g_.z; vec4 seen = uVP * vec4(vP, 1.); gl_FragDepth = clamp(seen.z / seen.w * .5 + .5, 0., 1.);
  float far = length(uEye - vP), fine = exp(-far * .06); gFar = far; gW = far * uPx * vec2(1., 1. / max(dot(uEye - vP, vec3(0, ${CA.toFixed(5)}, ${SA.toFixed(5)})) / far, .05)); vec2 e = max(vec2(.012 + far * .0016), gW * .8); float h0 = high(vQ, fine); vec2 l = gLine; vec3 was = gOld; float P = gPiste; vec2 g = vec2(high(vQ + vec2(e.x, 0), fine) - h0, high(vQ + vec2(0, e.y), fine) - h0) / e;
  // the grain of it, and the small ridges a wind leaves
  vec4 r1 = texture(tR, vQ * vec2(.11, .2)), r2 = texture(tR, vQ.yx * .53 + .2); g += ((r1.xy - .5) * .05 + (r2.xy - .5) * .035 * fine) * (1. - .6 * uFirm);
  // drifts in three sizes, crumbs near by, and the shade each of them throws
  float bare = open_(vQ); const mat2 M1 = mat2(.82, .57, -.57, .82), M2 = mat2(.94, -.34, .34, .94); vec2 q1 = M1 * vQ / 12., q2 = M2 * vQ / 3.4, q3 = M1 * vQ / 1.1, so = normalize(uSunS.xy); vec4 a1 = texture(tD, q1), a2 = texture(tD, q2), a3 = texture(tD, q3);
  float soft_ = 1. - .92 * P, h_1 = (.24 + .34 * uFresh) * soft_, h_2 = (.07 - .035 * uFresh) * soft_, h_3 = .012 * (1. - .75 * P) * (1. - .75 * uFresh) * fine; g += (((a1.gb - .5) * M1 * h_1 / 12.) + ((a2.gb - .5) * M2 * h_2 / 3.4) + ((a3.gb - .5) * M1 * h_3 / 1.1)) / ${DRIFT.k};
  float dark = smoothstep(.03, .3, texture(tD, q1 + M1 * so * .045).r - a1.r) * .6 * soft_ + smoothstep(.04, .3, texture(tD, q2 + M2 * so * .04).r - a2.r) * .5 * soft_ * (1. - .6 * uFresh);
  float loose = clamp(max(l.y * 1.2, was.y * .8) + .3 * smoothstep(.45, .7, vn(vQ * .6 + 3.)) * (1. - .6 * P) * (1. - .8 * uFresh) * (1. - .6 * uBare) + .3 * uSlush + bare, 0., 1.); vec2 qc = M2 * vQ / mix(2.4, 1.7, bare); float ec = max(.004, far * .0007), cr = texture(tD, qc).a, near2 = smoothstep(16., 5., far) * loose; vec2 gc = vec2(texture(tD, qc + M2 * vec2(ec, 0.)).a, texture(tD, qc + M2 * vec2(0., ec)).a) - cr; g += clamp(gc / ec * .075, -1.1, 1.1) * near2; dark += smoothstep(.05, .3, texture(tD, qc + M2 * so * .012).a - cr) * .7 * near2;
  // the rocks: what lies level on them is white
  float mc = crags(vQ), stone = 0.; if (mc > .001) { vec4 k = texture(tC, vQ / ${CLIFF.w.toFixed(1)}), k2 = texture(tC, vQ.yx / ${(CLIFF.w * .23).toFixed(2)}); vec2 e2 = vec2(.4, 0.); g += (k.gb - .5) / .16 * mc + vec2(crags(vQ + e2) - crags(vQ - e2), crags(vQ + e2.yx) - crags(vQ - e2.yx)) / .8 * k.r * ${CLIFF.h.toFixed(2)}; stone = smoothstep(.2, .55, k.a * mc + .25 * (k2.r - .3) * mc); g += (k2.gb - .5) * 1.6 * stone; }
  vec3 D = vec3(0, ${(-SA).toFixed(5)}, ${CA.toFixed(5)}), U = vec3(0, ${CA.toFixed(5)}, ${SA.toFixed(5)}), n = normalize(U - vec3(1, 0, 0) * g.x - D * g.y), V = normalize(uEye - vP);
  vec2 w = wood(vQ, far); float d = dot(n, uSun), sun1 = (1. - w.x * .96) * body(vP), lit = smoothstep(.03, .83, d) * mix(1., sun1, 1. - uGrey * .85) * (1. - min(dark, .85) * (1. - .6 * uGrey));
  // what stands on it takes the sky away close by: without that it hangs over the snow
  vec3 ab = uB1 - uB0, ap = vP - uB0 - ab * clamp(dot(vP - uB0, ab) / dot(ab, ab), 0., 1.); float near_ = dot(ap, ap), under = exp(-near_ * 26.) * .5 + exp(-near_ * 3.2) * .3;
  float smoke = 0.; for (int i = 0; i < 12; i++) { vec4 q = uPuff[i]; if (q.w <= 0.) continue; vec2 e = vQ - q.xy; smoke += q.w * exp(-dot(e, e) / (q.z * q.z)); } sun1 *= 1. - .62 * (1. - exp(-smoke)) * (.75 + .5 * vn(vQ * 3.)); lit *= 1. - .62 * (1. - exp(-smoke)) * (1. - uGrey * .7);
  // the edge of a shadow is warm where the light still comes through the snow
  vec3 c = mix(shadeC() * (.8 + .32 * n.y), sunC() * (.88 + .12 * n.y), lit); c += vec3(.10, .035, -.01) * lit * (1. - lit) * (1. - uGrey); c *= 1. - under * (1. - .45 * lit);
  // light goes into the snow and comes out again a little further on: blue in the depth of a track, warm where the sun stands behind an edge
  c = mix(c, c * vec3(.62, .76, .98), clamp(l.x * 2.2, 0., .5)); c = mix(c, c * vec3(.86, .87, .88), uSlush * .6); c *= 1. - .42 * w.y; float back = pow(max(dot(uSun, -V), 0.), 3.) * (1. - uGrey) * sun1; c += uSunC * back * (.05 + .16 * smoothstep(.0, .5, d));
  // hollows see less of the sky, and what an edge has polished is ice: darker, bluer, and it shines
  c *= mix(1., .86 + .28 * clamp(a1.r * .6 + a2.r * .4, 0., 1.), soft_); float ice = P * clamp(smoothstep(.52, .78, vn(vQ * vec2(.31, .12) + 4.)) * .7 + was.z * .55, 0., 1.); c *= mix(vec3(1.), vec3(.84, .915, .985), ice); c = mix(c, c * vec3(.74, .84, .98), clamp(was.x, 0., 1.) * .4);
  // blue dye on the edges of a ramp and on its lip, as in a park: it is seen from afar
  if (uKick[0].w > 0.) { vec4 k = uKick[0]; float t = (vQ.y - k.y) / ${RAMP} + 1., u = abs(vQ.x - k.x) - k.z * .5, wide = .05 + gW.x; if (t > .02 && t < 1.01 && u < .12 + wide) { float line = max(smoothstep(.06 + wide, .02, abs(u + .06)), smoothstep(.035 + gW.y / ${RAMP}, .012, abs(t - .955)) * smoothstep(.05, -.05, u)); c = mix(c, c * vec3(.13, .38, .92), .8 * line); } }
  // bare ground where there is little snow
  c = mix(c, mix(vec3(.13, .135, .16), vec3(.33, .29, .26), vn(vQ * 2.3) * .6 + .4 * mix(.5, vn(vQ * 11.), kept(11., gW.y))) * (shadeC() * 1.15 * (.6 + .4 * n.y) + sunC() * clamp(d, 0., 1.) * mix(1., sun1, 1. - uGrey * .85) * 1.25), stone);
  if (bare > .01) { float tuft = texture(tD, vQ * vec2(1.7, .34)).r * .55 + .45 * mix(.5, vn(vQ * vec2(46., 9.)), kept(46., gW.x) * kept(9., gW.y)), peb = smoothstep(.05, .2, cr), wet = smoothstep(.9, .3, bare / uBare); vec3 e_ = mix(vec3(.085, .066, .05), vec3(.30, .245, .135), smoothstep(.3, .75, tuft)); e_ = mix(e_, vec3(.17, .155, .09), smoothstep(.5, .75, vn(vQ * .9 + 5.)) * .4); e_ = mix(e_, vec3(.30, .29, .285) * (.7 + .6 * h1(floor(qc * 14.))), peb); e_ *= 1. - .45 * wet; e_ *= shadeC() * 1.5 + sunC() * 1.35 * lit; float left = smoothstep(.62, .74, a3.r * .5 + a2.r * .5 + .25 * wet) * .85; c = mix(c, mix(e_, c * .93, left), smoothstep(.15, .7, bare / uBare)); }
  float sp = pow(max(dot(reflect(-uSun, n), V), 0.), 22.); c += uSunC * sp * (.05 + .16 * uFirm + .5 * ice + .2 * uSlush) * (1. - bare) * (1. - uGrey) * sun1;
  if (far < 46. && uGrey < .97) c += uSunC * (glit(vQ, V, far, 26.) + glit(vQ + 3.3, V, far, 61.)) * smoothstep(46., 14., far) * (3.6 + 6. * back) * (1. - uGrey) * (1. - bare) * sun1 * lit;
  // loose snow that the wind drives over the ground, in low streams
  vec2 st = vec2(vQ.x * .13 + uT * (.5 + 1.1 * uGust), vQ.y * .75 + .5 * sin(vQ.x * .35 + uT * .3)); float run = smoothstep(.5, .85, mix(.5, vn(st), kept(.75, gW.y)) * .6 + .4 * mix(.5, vn(st * vec2(2.7, 3.1) + 5.), kept(2.3, gW.y))) * (.10 + .55 * uGust) * (1. - uSlush) * smoothstep(1.5, 6., far); c = mix(c, mix(shadeC() * 1.35, sunC(), .35 + .55 * sun1 * (1. - uGrey)), run);
  c = mix(c, away(V), haze(far)); o = vec4(tone(c * .98), 1.); }`;
  const FAR = {x: -1.25, w: 2.5, y: -.8, h: 1.12, W: 2560, H: 896, parts: 20};
  /* The valley under the slope, looked at once: a ray for every point of a long picture, over a land of peaks and gullies (noise that grows less where it is steep already, as
     water leaves it). It bends away between two walls, with the high peaks where it ends. In kilometres from the eye. r: how much sun a place gets,
     g: rock, b: how far it is (1: nothing but sky), a: forest */
  const FS_RANGE = HEAD + NOISE + `in vec2 v; uniform vec3 uSun; out vec4 o;
vec3 nd(vec2 p){ vec2 i = floor(p), f = p - i, u = f * f * f * (f * (f * 6. - 15.) + 10.), k = 30. * f * f * (f * (f - 2.) + 1.); float a = h1(i), b = h1(i + vec2(1, 0)), c = h1(i + vec2(0, 1)), d = h1(i + 1.), e = a - b - c + d; return vec3(a + (b - a) * u.x + (c - a) * u.y + e * u.x * u.y, k * vec2(b - a + e * u.y, c - a + e * u.x)); }
float land(vec2 p, int n){ float a = 0., b = 1.; vec2 d = vec2(0.); for (int i = 0; i < n; i++) { vec3 k = nd(p); d += k.yz; a += b * k.x / (1. + dot(d, d)); b *= .5; p = mat2(1.6, -1.2, 1.2, 1.6) * p; } return a; }
float rise(vec2 p, int n){ float u = p.x - .5 * sin(p.y * .62 - .3) + .1 * p.y, w = smoothstep(.12, 2.5, abs(u)), e = smoothstep(3.2, 8.5, p.y), m = max(w, e * .92); return -1.12 + .035 * p.y + m * .62 + (.12 + .98 * m) * land(p * .66 + vec2(4.7, 2.3), n) * 1.02; }
void main(){ float az = ${FAR.x.toFixed(2)} + (v.x * .5 + .5) * ${FAR.w.toFixed(2)}, el = ${FAR.y.toFixed(2)} + (v.y * .5 + .5) * ${FAR.h.toFixed(2)}, t = 1.05, was = t; vec2 a = vec2(sin(az), cos(az)); bool hit = false; for (int i = 0; i < 130; i++) { float g = el * t - rise(a * t, 5); if (g < 0.) { hit = true; break; } was = t; t += max(g * .42, .0085 * t); if (t > 13.) break; } if (!hit) { o = vec4(.5, 0., 1., 0.); return; }
  for (int i = 0; i < 6; i++) { float m = (was + t) * .5; if (rise(a * m, 6) > el * m) t = m; else was = m; } vec2 p = a * t; float e = .005 * t, h = rise(p, 9); vec3 n = normalize(vec3(h - rise(p + vec2(e, 0), 9), e, h - rise(p + vec2(0, e), 9)));
  float s = 1.; for (int i = 1; i < 20; i++) { float k = .03 * float(i) * (1. + .09 * float(i)); s = min(s, smoothstep(-.025, .025, h + uSun.y / length(uSun.xz) * k + .01 - rise(p + normalize(uSun.xz) * k, 5))); }
  float rock = smoothstep(.60, .46, n.y + .24 * (vn(p * 9.) - .5) + .14 * (vn(p * 41.) - .5)), tree = smoothstep(-.50, -.74, h + .3 * (vn(p * 2.3) - .5)) * smoothstep(.36, .56, vn(p * 4.) * .62 + vn(p * 17.) * .26 + vn(p * 70.) * .12) * smoothstep(.40, .55, n.y);
  o = vec4(clamp(dot(n, uSun) * 1.2 + .08, 0., 1.) * s, rock, min((t - 1.) / 12.5, .96), tree); }`;
  const FS_PEAKS = HEAD + NOISE + LIGHT + HEIGHT + `in vec2 v; uniform vec3 uF, uR, uU; uniform vec2 uTan; uniform float uT; uniform sampler2D tM; out vec4 o;
void main(){ vec3 d = normalize(uF + uR * v.x * uTan.x + uU * v.y * uTan.y); float az = atan(d.x, d.z), el = d.y / length(d.xz); vec3 a = up(d), c = a + uSunC * smoothstep(.99955, .99975, dot(d, uSun)) * 1.6 * (1. - uGrey);
  float k = smoothstep(.50 - .24 * uGrey, .95 - .22 * uGrey, fbm(vec2(az * 2.2 + uT * .006, el * 7. + az))) * smoothstep(.02, .3, el); c = mix(c, mix(vec3(1.02, .99, .96), uLow * .82, uGrey * .7) + uSunC * pow(max(dot(d, uSun), 0.), 10.) * .3 * (1. - uGrey), k * .6);
  vec2 q = vec2((az - ${FAR.x.toFixed(2)}) / ${FAR.w.toFixed(2)}, (el - ${FAR.y.toFixed(2)}) / ${FAR.h.toFixed(2)}); if (q.y < .995) { vec4 m = texture(tM, clamp(q, .002, .998)); float there = smoothstep(1., .965, m.b), far = 1. + 12.5 * min(m.b, .96), high = el * far, lit = mix(m.r, .5, uGrey * .8);
    vec3 snow = mix(vec3(.14, .22, .42), vec3(.90, .80, .71), smoothstep(.05, .95, lit)), rock = mix(vec3(.06, .085, .15), vec3(.42, .35, .30), lit) * (.7 + .6 * vn(vec2(az * 260. + el * 90., el * 420.))); snow = mix(snow, vec3(.74, .79, .86) * (.8 + .4 * lit), uGrey * .8); vec3 h = mix(snow, rock, m.g * .86); h = mix(h, mix(vec3(.03, .055, .085), vec3(.10, .125, .105), lit), m.a * .82);
    // the haze of the distance, and the cloud that lies in the bottom of the valley and creeps along it
    float cloud = fbm(vec2(az * 5. + uT * .012, high * 5. - uT * .006) + far * .35), low = smoothstep(-.45, -1.05, high + .7 * (cloud - .5)), veil = 1. - exp(-(.02 + .055 * (far - 1.) + low * .22) * uThick), side = clamp(.5 + 3.2 * (cloud - fbm(vec2(az * 5. + uT * .012 - .16, high * 5. - uT * .006 + .22) + far * .35)), 0., 1.); h = mix(h, mix(mix(vec3(.36, .47, .66), vec3(1.0, .95, .90), side), vec3(.66, .71, .77), uGrey), .92 * low * smoothstep(.40, .62, cloud)); c = mix(c, mix(h, away(-d), min(veil, .97)), there); }
  // snow that the wind takes off the ridges
  if (q.y > .45 && q.y < .99) { float here = smoothstep(1., .965, texture(tM, q).b), dust = 0., jit = h1(gl_FragCoord.xy) - .5; for (int i = 1; i < 9; i++) { float k = float(i) + jit; dust += smoothstep(1., .9, textureLod(tM, q + vec2(-.0022, -.0042) * k, 1.5 + .2 * k).b) * (1. - k / 9.) * .3; } float gust = smoothstep(.42, .8, vn(vec2(az * 14. - uT * .12, 3.)) * .65 + vn(vec2(az * 38. + el * 22. - uT * .5, el * 34. - uT * .2)) * .35); c = mix(c, mix(vec3(1.1, 1.02, .92), vec3(.72, .77, .84), uGrey), min(dust, 1.) * gust * (1. - here) * .5); }
  o = vec4(tone(c), 1.); }`;
  /* A fir is made once out of some three thousand twigs with snow lying on its branches, lit by the sun of the mountain, and kept as a picture (`firs`: four of them
     beside each other). r: how much sun gets there, g: how readily snow lies there, b: how much of the sky it sees, a: whether there is anything */
  const NEEDLE = `bool gap(vec3 m){ if (m.z > .5) return false; float s = abs(fract(m.y * 19. + abs(m.x) * 2.3) - .5) * 2.; return abs(m.x) > (.3 + .7 * s) * pow(max(1. - m.y, 0.), .4) * smoothstep(-.06, .12, m.y); }`;
  const FS_FIR = HEAD + NOISE + NEEDLE + `in vec3 vP, vN, vM; uniform highp sampler2DShadow uCast; uniform mat4 uFrom; uniform vec3 uSun; out vec4 o; void main(){ if (gap(vM)) discard; vec3 q = (uFrom * vec4(vP + uSun * .05, 1.)).xyz * .5 + .5; float s = 0.; for (int i = 0; i < 9; i++) { float a = float(i) * 2.4; s += texture(uCast, q + vec3(cos(a), sin(a), 0.) * .0022 * sqrt(float(i))); } s /= 9.;
  float t = clamp(vP.y / 5., 0., 1.), crown = 1.28 * pow(max(1. - t, 0.), .85) + .12, out_ = length(vP.xz) / crown; vec3 n = normalize(vN), round_ = normalize(vec3(vP.x, .55 * crown, vP.z)); float lies = vn(vP.xz * 7. + vP.y * 5.) * .6 + vn(vP.xz * 19. - vP.y * 11.) * .4;
  if (vM.z > 1.5) { float d = dot(normalize(n + round_ * .35), uSun); o = vec4(s * smoothstep(-.45, .75, d), .72 + .28 * lies, mix(.45, 1., smoothstep(.25, 1., out_)) * (.62 + .38 * n.y), 1.); }
  else if (vM.z > .5) o = vec4(s * .3, 0., .3, 1.);
  else { n = normalize(n * sign(n.y + 1e-4) * .7 + round_); o = vec4(s * clamp((dot(n, uSun) + .5) / 1.5, 0., 1.), lies * smoothstep(.1, .8, n.y) * smoothstep(.25, .8, out_) * .8, mix(.2, 1., pow(clamp(out_, 0., 1.), 1.6)) * (.7 + .3 * vM.y), 1.); } }`;
  const VS_WOOD = HEAD + `layout(location=0) in vec4 aO; layout(location=1) in vec4 aX; uniform mat4 uVP; out vec3 vP; out vec2 vQ; flat out vec2 vT; void main(){ vec2 c = vec2(gl_VertexID & 1, gl_VertexID >> 1), uZ = aO.w * vec2(1., 1.1); vec3 uO = aO.xyz, uX = vec3(aX.x, 0., aX.y); float uCell = floor(aX.z); vT = vec2(fract(aX.z) * 2., aX.w); vP = uO + uX * (c.x * 2. - 1.) * ${FIR.w} * uZ.x + vec3(0., (${FIR.y} + c.y * ${FIR.h}) * uZ.y, 0.); vQ = vec2((uCell + mix(.004, .996, c.x)) / ${FIR.n}., c.y); gl_Position = uVP * vec4(vP, 1.); }`;
  const FS_WOOD = HEAD + NOISE + LIGHT + HEIGHT + SNOWLIGHT + `in vec3 vP; in vec2 vQ; flat in vec2 vT; uniform sampler2D tW; uniform vec3 uEye; uniform float uLoad; out vec4 o; void main(){ float uGone = vT.x, uTint = vT.y; vec4 t = texture(tW, vQ, -.4); if (t.a < .03) discard; t.rgb /= t.a; float far = length(uEye - vP), sun_ = mix(t.r, .42 * t.b, uGrey * .85), on = smoothstep(.93 - uLoad, 1.09 - uLoad, t.g); vec3 V = normalize(uEye - vP);
  vec3 green = mix(vec3(.026, .058, .044), vec3(.05, .078, .036), uTint) * (.75 + .5 * t.b), c = green * (shadeC() * (.25 + 1.2 * t.b) + sunC() * sun_ * 1.7), w = vec3(.96) * (shadeC() * (.4 + .62 * t.b) + (sunC() - shadeC() * .55) * sun_);
  // needles with the sun behind them glow a little at the edge
  c += vec3(.10, .11, .03) * t.r * pow(max(dot(-V, uSun), 0.), 3.) * (1. - uGrey); c = mix(c, w, on); float a = smoothstep(.0, .75, t.a) * (1. - uGone); o = vec4(tone(mix(c, away(V), haze(far))) * a, a); }`;
  const FS_ROCK = HEAD + NOISE + LIGHT + `uniform vec3 uMidL; ` + SHADE + `in vec3 vP, vN, vM; out vec4 o; void main(){ vec3 m = vM * 3.1 + vP.x * .01; float s = vn(vP.xy * 9. + vP.z * 5.), t = vn(vP.zx * 17. + vP.y * 11.); vec3 n = normalize(normalize(vN) + (vec3(s, t, vn(vP.yz * 8. + vP.x * 6.)) - .5) * .7); vec3 c = mix(vec3(.05, .052, .062), vec3(.17, .16, .155), s * .65 + t * .35); c = mix(c, vec3(.50, .56, .66), smoothstep(.70, .9, n.y + .3 * (t - .5))); o = vec4(shade(c, n, vP, .08), 1.); }`;
  // the ground: fine round the skis, coarser towards the sides and the haze, in bands of one step each. Every corner lies on a net that belongs to the slope (floor in VS_SNOW), so
  // hills and rocks stand still while the camera goes by: moved along with it, a coarse corner read another height at every step and the ground far off heaved like water
  const bands = (from, l) => { const v = []; let x = from; for (const [step, n] of l) for (let i = 0; i < n; i++) { v.push([x, step]); x += step; } return v; };
  const slope = () => { const v = [], idx = [], side = [[.1, 40], [.2, 24], [.4, 12], [.8, 10], [1.6, 12], [3.2, 14]], half = bands(0, side), xs = [...half.slice(1).reverse().map(([x, k]) => [-x, k]), ...half], ds = bands(-7.5, [[.15, 100], [.3, 36], [.6, 26], [1.2, 22], [2.4, 17]]);      // (it begins under the camera: what lies behind that is not drawn at all)
   
    for (const [d, m] of ds) for (const [x, k] of xs) v.push(x, d, k, m); const W2 = xs.length; for (let j = 0; j < ds.length - 1; j++) for (let i = 0; i < W2 - 1; i++) { const q = j * W2 + i; idx.push(q, q + W2, q + 1, q + 1, q + W2, q + W2 + 1); } return {v: new Float32Array(v), i: new Uint32Array(idx)}; };
  function plank(b) {      // a ski or a snowboard: a waist, and tips that turn up
    const NL = 36, NW = 6, pos = [], idx = [], notch = b.tail === 'swallow' ? .12 : 0, put = (p, n, m) => { pos.push(...p, ...n, ...m); return pos.length / 9 - 1; };
    const half = t => { const e = min(t, 1 - t), r = b.ski ? .055 : .15, tip = e < r ? sqrt(max(0, 1 - ((r - e) / r) ** 2)) : 1; return b.w / 2 * tip * (1 + (b.ski ? .3 : .13) * Math.pow(abs(t - .54) * 2, 2)) * (notch ? 1.12 - .22 * t : 1); };
    const up = t => b.tip * (Math.pow(clamp((.2 - t) / .2), 2) + (b.ski ? .4 : .8) * Math.pow(clamp((t - .85) / .15), 2)) * (notch && t > .5 ? .2 : 1), th = b.ski ? .02 : .014;
    const tipped = i => .5 - .5 * cos(PI * i / NL), pt = (i, j, s) => { const t = tipped(i), u = -1 + 2 * j / NW, end = 1 - notch * clamp(1 - abs(u) / .7); return [(.5 - t * end) * b.l, up(t) + (s ? 0 : th), u * half(t)]; };
    for (const s of [0, 1]) { const at = []; for (let i = 0; i <= NL; i++) for (let j = 0; j <= NW; j++) { const a = sub(pt(min(NL, i + 1), 3, s), pt(max(0, i - 1), 3, s)); let n = norm([-a[1], a[0], 0]); if ((n[1] < 0) !== !!s) n = mul(n, -1); at.push(put(pt(i, j, s), j % NW ? n : norm([n[0], n[1], j ? .8 : -.8]), [-1 + 2 * j / NW, tipped(i), s])); } for (let i = 0; i < NL; i++) for (let j = 0; j < NW; j++) { const q = i * (NW + 1) + j; idx.push(at[q], at[q + 1], at[q + NW + 1], at[q + 1], at[q + NW + 2], at[q + NW + 1]); } }
    return {v: new Float32Array(pos), i: new Uint16Array(idx)};
  }
  const hash = n => { const x = sin(n * 127.1 + 3.7) * 43758.5453; return x - floor(x); };
  const PINE = {h: 5.1, r: 1.32};
  function fir(seed) {      // a trunk, branches round it from the ground up, twigs to both sides of each, and what snow has stayed on it
    const v = [], idx = []; let n = 0, z = seed * 97.3; const any = (a, b) => a + (b - a) * hash(z += 1.37), put = (p, m, k) => { v.push(p[0], p[1], p[2], m[0], m[1], m[2], k[0], k[1], k[2]); return n++; }, N = 7, tr = [];
    for (let i = 0; i <= N; i++) { const t = i / N * 2 * PI, d = [cos(t), .05, sin(t)]; tr.push(put([cos(t) * .11, -.6, sin(t) * .11], d, [0, 0, 1]), put([cos(t) * .012, 5.05, sin(t) * .012], d, [0, 1, 1])); } for (let i = 0; i < N; i++) idx.push(tr[2 * i], tr[2 * i + 1], tr[2 * i + 2], tr[2 * i + 2], tr[2 * i + 1], tr[2 * i + 3]);
    // a twig: a leaf of six points that hangs a little; NEEDLE cuts it
    const twig = (p, d, l, wide, roll) => { const c = norm(cross(d, U3)), up = cross(c, d), a = add(mul(c, cos(roll)), up, sin(roll)), m = norm(cross(a, d)), nm = m[1] < 0 ? mul(m, -1) : m, q = []; for (let i = 0; i < 3; i++) { const w = i / 2, o = add(add(p, d, l * w), U3, -.16 * l * w * w); q.push(put(add(o, a, -wide), nm, [-1, w, 0]), put(add(o, a, wide), nm, [1, w, 0])); } for (let i = 0; i < 2; i++) idx.push(q[2 * i], q[2 * i + 1], q[2 * i + 2], q[2 * i + 2], q[2 * i + 1], q[2 * i + 3]); };
    const T = 30, slim = any(.8, 1.04); for (let k = 0; k < T; k++) { const t = k / (T - 1), y = .34 + 4.5 * Math.pow(t, .94), many = Math.round(9.5 - 5.5 * t), off = any(0, 6.3); for (let b = 0; b < many; b++) {
      const a = off + (b + any(-.3, .3)) / many * 2 * PI, l = (1.24 * Math.pow(1 - t, .8) + .1) * slim * any(.72, 1.13), out = [cos(a), 0, sin(a)], side = [-sin(a), 0, cos(a)], y0 = y + any(-.07, .07), rise = mix(-.12, .75, t * t), sag = mix(.5, .25, t) * any(.7, 1.25), at = w => add(mul(out, l * w), U3, y0 + l * (rise * w - sag * w * w + .24 * sag * w * w * w * 2)), way = w => norm(sub(at(w + .04), at(w - .04)));
      const M = max(3, Math.round(l * 6.2)); for (let i = 0; i < M; i++) for (const s of [-1, 1]) { const w = .16 + .8 * (i + any(0, .8)) / M, d = norm(add(add(way(w), side, s * any(.75, 1.25)), U3, any(-.35, -.02))); twig(at(w), d, (l * .42 + .06) * (1.08 - .66 * w) * any(.75, 1.2), .05 + .035 * l, s * any(-.2, 1.1)); }
      twig(at(.72), way(.86), l * .34 + .05, .05 + .03 * l, any(-.5, .5)); if (any(0, 1) < .1) continue;
      // the snow on it: a cushion with lumps, thickest a little before the end
      const A = 7, C = 4, wide = (.075 + .15 * l) * any(.7, 1.15), high = (.045 + .06 * l) * any(.7, 1.3), from = any(.18, .4), g = []; for (let i = 0; i <= A; i++) { const e = i / A, w = from + (1.0 - from) * e, o = at(w), f = Math.pow(sin(PI * clamp(.04 + .92 * e)), .6) * (.72 + .55 * hash(z + i * 3.1)), d = way(w), sd = norm(cross(d, U3)), up = norm(cross(sd, d)); for (let j = 0; j <= C; j++) { const h = PI * j / C; g.push(put(add(add(add(o, sd, cos(h) * wide * f * (.8 + .4 * hash(z + i + j * 7.7))), up, sin(h) * high * f + .012), U3, -abs(cos(h)) * wide * f * .35), norm(add(mul(sd, cos(h) * .8), up, sin(h) + .12)), [0, e, 2])); } }
      for (let i = 0; i < A; i++) for (let j = 0; j < C; j++) { const q = i * (C + 1) + j; idx.push(g[q], g[q + 1], g[q + C + 1], g[q + 1], g[q + C + 2], g[q + C + 1]); } } }
    return {v: new Float32Array(v), i: new Uint16Array(idx)}; }
  // the picture of the four, one each time it is asked for
  function firs(now) {
    const {n, W: w, H: h} = FIR; if (hill.firs >= n) return true; const tx = (unit, f, a, b, levels, set) => { const t = gl.createTexture(); gl.activeTexture(gl.TEXTURE0 + unit); gl.bindTexture(gl.TEXTURE_2D, t); gl.texStorage2D(gl.TEXTURE_2D, levels, f, a, b); for (const [k, v] of [[gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE], [gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE], ...set]) gl.texParameteri(gl.TEXTURE_2D, k, v); return t; };
    if (!hill.wood) { hill.firs = 0; hill.wood = tx(8, gl.RGBA8, w * n, h, 8, [[gl.TEXTURE_MIN_FILTER, gl.LINEAR_MIPMAP_LINEAR], [gl.TEXTURE_MAG_FILTER, gl.LINEAR]]); }
    const N = 1024, depth = tx(9, gl.DEPTH_COMPONENT24, N, N, 1, [[gl.TEXTURE_MIN_FILTER, gl.LINEAR], [gl.TEXTURE_MAG_FILTER, gl.LINEAR], [gl.TEXTURE_COMPARE_MODE, gl.COMPARE_REF_TO_TEXTURE], [gl.TEXTURE_COMPARE_FUNC, gl.LEQUAL]]), fs = gl.createFramebuffer(), fm = gl.createFramebuffer(), ft = gl.createFramebuffer(), col = gl.createRenderbuffer(), dep = gl.createRenderbuffer(), rb = gl.RENDERBUFFER, fb = gl.FRAMEBUFFER;
    gl.bindFramebuffer(fb, fs); gl.framebufferTexture2D(fb, gl.DEPTH_ATTACHMENT, gl.TEXTURE_2D, depth, 0); gl.drawBuffers([gl.NONE]); gl.bindFramebuffer(fb, fm); for (const [b, f, a] of [[col, gl.RGBA8, gl.COLOR_ATTACHMENT0], [dep, gl.DEPTH_COMPONENT24, gl.DEPTH_ATTACHMENT]]) { gl.bindRenderbuffer(rb, b); gl.renderbufferStorageMultisample(rb, 4, f, w, h); gl.framebufferRenderbuffer(fb, a, rb, b); } gl.bindFramebuffer(fb, ft); gl.framebufferTexture2D(fb, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, hill.wood, 0);
    // seen level, from where the eye mostly is; and from the sun
    const look = (f, cx, cy, sx, sy, sz) => { const r = norm(cross(f, U3)), u = cross(r, f); return [r[0] / sx, u[0] / sy, f[0] / sz, 0, r[1] / sx, u[1] / sy, f[1] / sz, 0, r[2] / sx, u[2] / sy, f[2] / sz, 0, 0, -(cy * u[1]) / sy, -(cy * f[1]) / sz, 1]; }, eye = look(norm([.05, -.14, 1]), 0, FIR.y + FIR.h / 2, FIR.w, FIR.h / 2, 3), sun = look(mul(SUNNY, -1), 0, 2.4, 3, 3, 4), own = {uO: [0, 0, 0], uX: [1, 0, 0], uY: [0, 1, 0], uZ: [0, 0, 1], uEye: [0, 0, 9], uNear: 0};
    blend(false); gl.clearColor(0, 0, 0, 0); do { const m = mesh(fir(hill.firs + 1), [3, 3, 3]); gl.activeTexture(gl.TEXTURE9); gl.bindTexture(gl.TEXTURE_2D, null); gl.bindFramebuffer(fb, fs); gl.viewport(0, 0, N, N); gl.clear(gl.DEPTH_BUFFER_BIT); use(hill.progs.firS, {...own, uVP: sun}); draw(m); gl.bindTexture(gl.TEXTURE_2D, depth);
      gl.bindFramebuffer(fb, fm); gl.viewport(0, 0, w, h); gl.clear(gl.DEPTH_BUFFER_BIT | gl.COLOR_BUFFER_BIT); use(hill.progs.fir, {...own, uVP: eye, uFrom: sun, uCast: 9, uSun: SUNNY}); draw(m); const x = hill.firs * w; gl.bindFramebuffer(gl.READ_FRAMEBUFFER, fm);
      if (!hill.flat) { hill.flat = tx(9, gl.RGBA8, w, h, 1, []); hill.flatF = gl.createFramebuffer(); gl.bindFramebuffer(gl.DRAW_FRAMEBUFFER, hill.flatF); gl.framebufferTexture2D(gl.DRAW_FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, hill.flat, 0); } gl.bindFramebuffer(gl.DRAW_FRAMEBUFFER, hill.flatF); gl.blitFramebuffer(0, 0, w, h, 0, 0, w, h, gl.COLOR_BUFFER_BIT, gl.NEAREST); gl.bindFramebuffer(gl.READ_FRAMEBUFFER, hill.flatF); gl.bindFramebuffer(gl.DRAW_FRAMEBUFFER, ft); gl.blitFramebuffer(0, 0, w, h, x, 0, x + w, h, gl.COLOR_BUFFER_BIT, gl.NEAREST);
      gl.deleteVertexArray(m.a); hill.firs++; } while (now && hill.firs < n);
    gl.bindFramebuffer(fb, null); for (const f of [fs, fm, ft]) gl.deleteFramebuffer(f); for (const b of [col, dep]) gl.deleteRenderbuffer(b); gl.deleteTexture(depth); if (hill.firs >= n) { gl.activeTexture(gl.TEXTURE8); gl.bindTexture(gl.TEXTURE_2D, hill.wood); gl.generateMipmap(gl.TEXTURE_2D); gl.deleteFramebuffer(hill.flatF); gl.deleteTexture(hill.flat); } gl.activeTexture(gl.TEXTURE0); return hill.firs >= n;
  }
  function flag() { const v = [], idx = [], N = 6; for (let i = 0; i <= N; i++) for (let j = 0; j < 2; j++) { const u = i / N, b = .045 * sin(u * 5.2) * u, n = norm([-.045 * (5.2 * cos(u * 5.2) * u + sin(u * 5.2)) / .62, 0, 1]); v.push(.02 + u * .62, (j - .5) * .44, b, ...n, u * 2 - 1, j, 0); } for (let i = 0; i < N; i++) idx.push(i * 2, i * 2 + 2, i * 2 + 1, i * 2 + 1, i * 2 + 2, i * 2 + 3); return {v: new Float32Array(v), i: new Uint16Array(idx)}; }
  function stone() { const v = [], idx = [], N = 9, M = 5; for (let i = 0; i <= M; i++) for (let j = 0; j <= N; j++) { const a = i / M * PI / 2, b = (j % N) / N * 2 * PI, r = 1 + .3 * sin(b * 3 + i * 1.7) * cos(a) + .16 * sin(b * 5 + 2), p = [cos(b) * cos(a) * r, sin(a) * .62 * r - .1, sin(b) * cos(a) * r]; v.push(...p, ...norm([p[0], p[1] * 2 + .1, p[2]]), 0, 0, 0); } for (let i = 0; i < M; i++) for (let j = 0; j < N; j++) { const q = i * (N + 1) + j; idx.push(q, q + N + 1, q + 1, q + 1, q + N + 1, q + N + 2); } return {v: new Float32Array(v), i: new Uint16Array(idx)}; }
  let hill = null;      // what the mountain needs, made the first time it is asked for

  // jacket, yoke and hood, zips and marks, helmet or hat, trousers and gloves, pack, boots
  const SKIER = {body: 'snow', kind: 1, on: ['clothes', 'gloves', 'skiboots', 'pack', 'tube', 'helmet', 'goggles'], gloves: true, boots: true, paint: ['#8FA5BB', '#475A73', '#E8AE3C', '#E4E8EE', '#2A303A', '#C98F2B', '#C9CFD9'].map(rgb)};
  const BOARDER = {body: 'snow', kind: 1, on: ['clothes', 'gloves', 'softboots', 'bindings', 'pack', 'tube', 'hat', 'goggles'], gloves: true, boots: true, paint: ['#C05A36', '#6E3227', '#EBDCC0', '#DDD0B8', '#2D383D', '#31444C', '#7F6F5A'].map(rgb)};
  // how it goes wrong here: [seconds from the first sign, tips up or down, the body thrown ahead], then how the body leaves (share of the speed, up,
  // turning over ahead, to the inside of the turn, to the side the wind blows, about which height) and the skis or the board (share of the speed, up, how much they tumble)
  const SPILLS = {
    edge: [[.6, 0, -.05], [.95, .4, .2, 2.2, 0, .1], [1, .7, 1.5], 'side'],          // on ice the edge lets go and they lie on the inside
    catch: [[.32, -.04, .05], [.5, 1.2, 3.1, .3, 0, 0], [.35, 1.6, 4], 'dive'],     // the wrong edge of a snowboard bites
    dive: [[.7, -.42, .2], [.65, 2, 3.2, 0, 0, 0], [.2, 1.6, 4], 'dive'],          // the tips go under in deep snow
    grab: [[.5, -.1, .26], [.55, 1.3, 2.9, .2, 0, 0], [.2, .7, 2.5], 'dive'],         // wet snow holds the skis and the body goes on
    stone: [[.16, .16, .05], [.8, 2.2, 2.6, .8, 0, .4], [.7, 4, 8], 'dive'],       // a stone under thin snow
    gust: [[1, .06, -.1], [.8, .9, -.3, 0, 2.4, .5], [.9, 1.4, 4], 'side'],         // the wind blows them over
    tree: [[.1, .05, -.12], [-.16, 1.4, -1.6, .3, 0, .9], [-.1, 2, 4], 'side']       // a tree: whoever rides into one stays there (only when the reader rides)
  };
  const WHITE = {'fresh+': ['dive'], 'fresh-': ['edge'], 'temp+': ['grab', 'grab', 'edge'], 'temp-': ['edge'], 'depth-': ['stone'], 'gust+': ['gust'], 'rain+': ['grab', 'edge']};
  function snow(name) {
    const b = PLANKS[name] || PLANKS['All-mountain skis'], S = {b, t: 0, T: 0, fresh: 0, firm: 1, slush: 0, bare: 0, grey: 0, gust: 0, rain: 0, trouble: null, soft: {}, mode: 'go', D: 0}, R = {x: 0, d: 0, z: 0, S: 7, psi: 0, w: 0, y: 0, vy: 0, h: 0, crouch: .4, lean: 0, U: OUT, F: DOWN, B: OUT, O: [0, 0, 0], sink: 0, chat: 0};
    let goal, rag = null, free = null, spat = 0, sky = 0; const line = new Float32Array(TRACK * 4), W2 = {S, R};
    const aim = f => { const fresh = clamp((f.fresh || 0) / 32), t = f.temp == null ? -5 : f.temp, dp = f.depth == null ? 100 : f.depth, rain = clamp((f.rain || 0) / 4); return {fresh, slush: clamp((t - .5) / 4.5) * (1 - fresh * .5), firm: clamp(1 - fresh * 3.2) * clamp(1 - (t - .5) / 3), bare: clamp((34 - dp) / 22), load0: clamp(.24 + .75 * fresh - .3 * clamp((t + 1) / 5) - .16 * clamp((34 - dp) / 22) + .08 * clamp((-t - 3) / 6), .16, .92), gust: clamp(((f.gust || 0) - 25) / 60), rain, grey: clamp(max(rain, ((f.gust || 0) - 40) / 45, (f.fresh || 0) > 12 ? .12 : 0))}; };
    const place = (x, d, h) => add(add([x, 0, 0], DOWN, d), OUT, rollAt(x, d) + h), path = d => { const c = b.wide; return c; };
    const begin = () => { S.t = 0; S.mode = 'go'; rag = free = null; S.soft = {}; drops.clear(); clots.clear(); surge.clear(); mists.clear(); S.puffs = []; line.fill(0); Object.assign(R, {x: 0, d: 200 * floor(random() * 5), S: 7, psi: 0, w: 0, h: 0, vy: 0, crouch: .4, chat: 0}); S.from = R.d; S.falls = rnd(2.5, 4); S.how = oneOf(S.pool || ['edge'], S.how); S.k = S.tip = S.slow = S.slowed = S.lean = S.cling = S.surge = S.arc = S.film = S.rush = spat = sky = 0; S.side = 1; S.rock = null; S.hit = S.fly = S.slowTo = null; S.salt = floor(random() * 4000); S.sunk = null; S.knock = new Map(); S.gates = S.airs = S.flew = S.spun = S.power = S.turbo = S.push = 0; for (const q of ramps) q.fill(0); S.top = 6; S.ph = rnd(-.5, .5); S.cd = R.d; S.cx = 0; S.last = null; };
    // the stones on the slope: one in every so many metres down, or none. When the reader rides they lie where nobody has seen them before, over the whole width between the trees, a clear run first
    // and more of them the further it goes, and there are some in deep snow too
    const stoneAt = k => { const d = k * 1.6; if (!helm.on) { const h = hash(k * 1.7); return {x: (hash(k * 4.9) - .5) * 15, d, h, z: (.16 + .4 * h * h) * S.bare}; } const q = k + S.salt, h = hash(q * 1.7), gone = d - S.from, x = (hash(q * 4.9) - .5) * 27; return gone < 60 || hash(q * 8.3) > min(.46, .2 + .08 * S.bare + gone * .00016) || kept(x, d) ? null : {x, d, h, z: .3 + .3 * h * h}; };
    /* The course of whoever rides it themselves: every COURSE metres a gate of two poles, to the left and to the right in turn, narrower the further it goes, and in place of every fourth a ramp */
    const COURSE = 26, FIRST = 75, gateAt = k => { if (k < 0) return null; const h = hash(k * 3.17 + S.salt), d = S.from + FIRST + k * COURSE; return k % 4 === 3 ? {k, d, x: (h - .5) * 5, w: 3.6, h: .95} : {k, d, x: (k % 2 ? 1 : -1) * (1.5 + 3.4 * h) * min(1, .55 + k * .05), w: max(3.3, 5 - k * .045)}; }, nearest = d => Math.round((d - S.from - FIRST) / COURSE);
    const kept = (x, d) => { const g = gateAt(nearest(d)); return !!g && (g.h ? d > g.d - 12 && d < g.d + 20 && abs(x - g.x) < 3.4 : abs(d - g.d) < 6 && abs(x - g.x) < g.w / 2 + 1.3); };      // (where no stone may lie)
    // the gates and the ramps as they are passed. `S.power` fills with every gate and every clean landing; full, it is speed for a few seconds
    function course(d0, dt) {
      const g = gateAt(nearest(R.d)); let n = max(3, Math.ceil((R.d - 9 - S.from - FIRST) / COURSE)); while (n % 4 !== 3) n++; const q = gateAt(n); ramps[0] = [q.x, q.d, q.w, q.h * step3(68, 58, q.d - R.d)];
      if (S.turbo) { S.power -= dt / 7; if (S.power <= 0) S.power = S.turbo = 0; } else if (S.power >= 1) S.turbo = 1; else S.power = max(0, S.power - .006 * dt); S.push = mix(S.push || 0, S.turbo ? 1 : 0, near(dt, 1.4));
      if (g && d0 < g.d && R.d >= g.d) { const off = R.x - g.x;
        if (!g.h) { if (abs(off) < g.w / 2 + .12 && R.h < 1.5) { S.gates++; if (!S.turbo) S.power = min(1, S.power + .26); } if (abs(abs(off) - g.w / 2) < .32 && R.h < 1.2) S.knock.set(g.k * 2 + (off > 0 ? 1 : 0), S.t); }
        else if (abs(off) < g.w / 2 + .1 && R.h < .15) { R.h += g.h; R.vy = clamp(R.vd * 2 * g.h / RAMP * 1.15, 6.4, 8); const flip = S.turbo || S.power > .7; S.fly = {t: 0, twist: 0, flip: 0, k: 0, long: (R.vy + sqrt(R.vy * R.vy + 2 * FLOAT * R.h)) / FLOAT, way: helm.at > .1 ? -1 : helm.at < -.1 ? 1 : random() < .5 ? -1 : 1, more: false, flips: flip, grab: floor(random() * 3)}; S.slow = S.fly.long * .5; S.slowTo = .72; puff(R.O, [R.vx * .5, 1.6, R.vd * .4], 36, S.fresh > .3); } }
    }
    /* In the air: once round by itself, to the side they lean to; a hard tilt on the way up makes it twice; with the bar more than half full it is over the head instead. The turn is spread over the whole
       jump, quick in the middle, so that they come down the way they left; whoever still leans hard at the landing falls */
    function turns(dt) {
      const f = S.fly; f.t += dt; const v = clamp(f.t / f.long); if (!f.flips && v < .5 && abs(helm.at) > .6) { f.more = true; } f.count = mix(f.count || 1, f.more ? 2 : 1, near(dt, 5)); const e = step3(.06, .9, v);
      f.twist = f.flips ? 0 : f.way * 2 * PI * f.count * e; f.flip = f.flips ? -2 * PI * e : 0; f.k = step3(.08, .26, v) * (1 - step3(.68, .88, v));      // (k: how far they are tucked up)
      if (R.h > 0 || f.t < .2) return; const n = f.flips ? 1 : Math.round(f.count); S.fly = null; S.slowTo = null; if (abs(helm.at) > .85) { S.hit = b.ski ? 'edge' : 'catch'; S.how = S.hit; S.falls = S.t - .35; S.side = f.way; return; }
      S.flew = f.t; S.spun = n; S.flipped = f.flips; S.airs++; if (!S.turbo) S.power = min(1, f.flips ? .15 : S.power + .2 + .15 * n);
    }
    const treeAt = (k, s, row) => { const q = k * 2 + s + row * 517, h = hash(q), thick = .5 + .5 * sin(k * .21 + s * 1.9 + row * .8) * sin(k * .067 + s); return h > .16 + .62 * thick ? null : [s * (15 + row * 7 + 8 * hash(q * 1.7) + 9 * (1 - thick)), k * 2.6 + 2.2 * hash(q * 2.3), .6 + 1.05 * hash(q * 5.1) ** 1.4]; };
    // what the one who rides runs into: a stone under the skis or the board, a trunk
    function meets() {
      const f = [sin(R.psi), cos(R.psi)], off = (x, d, a, b_) => { const u = x - R.x, v = d - R.d, l = clamp(u * f[0] + v * f[1], a, b_); return hypot(u - f[0] * l, v - f[1] * l); };
      if (R.h < .2) for (let k = floor((R.d - 1.3) / 1.6), e = k + 3; k <= e; k++) { const q = stoneAt(k); if (q && off(q.x, q.d, -.5, b.l * .48) < q.z * .8 + (b.ski ? .2 : .1)) return 'stone'; }
      if (abs(R.x) > 12) for (let k = floor((R.d - 2.6) / 2.6), e = k + 2; k <= e; k++) for (const row of [0, 1, 2]) { const t = treeAt(k, R.x < 0 ? -1 : 1, row); if (t && off(t[0], t[1], 0, .5) < .55 * t[2] + .3) { S.trunk = t; return 'tree'; } }
      return null;
    }
    const puff = (p, v, n, big) => { for (let i = 0; i < n; i++) { const k = rnd(.25, 1); drops.add(add(p, [rnd(-.15, .15), rnd(-.04, .1), rnd(-.15, .15)]), [v[0] * k + rnd(-.5, .5), v[1] * k + rnd(0, .8), v[2] * k + rnd(-.5, .5)], rnd(.006, .032), rnd(.4, 1.3), .9); if (!big) continue; const w = [v[0] * k * .8 + rnd(-.8, .8), v[1] * k + rnd(.1, 1.1), v[2] * k * .8 + rnd(-.8, .8)]; if (random() < .5) mists.add(add(p, [rnd(-.2, .2), rnd(0, .2), rnd(-.2, .2)]), w, rnd(.22, .55), rnd(1, 2.4), rnd(.25, .5)); if (random() < .5) clots.add(p, w, rnd(.05, .17), rnd(.4, 1), .9); } };
    function fall() {
      const [, [keep, up, a, inn, side, pin], [keep2, up2, spins], fly] = SPILLS[S.how], r = () => rnd(.8, 1.25), go = [R.vx, 0, 0].map((q, i) => q + DOWN[i] * R.vd), f = norm(go), bow = R.w * R.S > 0 ? -1 : 1, IN = mul(norm(cross(R.F, R.N)), bow), leave = (k, u) => add(add(mul(go, k), OUT, u * r()), [-side * .7, 0, 0]);
      rag = limp(pose(0), leave(keep, up), add(add(mul(cross(OUT, f), a * r()), cross(OUT, IN), inn * r()), cross(OUT, [-1, 0, 0]), side * r()), add(R.O, OUT, pin), {fly: !b.ski && fly === 'dive' && dot(cross(R.F, R.U), f) < -.2 ? 'sit' : fly, strap: !b.ski, out: OUT, over: p => p[1] * CA + p[2] * SA - rollAt(p[0], p[2] * CA - p[1] * SA) + S.fresh * .07}); rag.face = b.ski && fly === 'dive' ? f : null; S.mode = 'down'; S.fell = S.t;
      free = (b.ski ? [-1, 1] : [0]).map(s => ({o: add(R.O, cross(R.F, R.B), s * .17), v: add(add(leave(keep2, up2), [s * 1.2 * r(), 0, 0]), IN, S.how === 'edge' ? -2 : 0), F: R.F, N: R.B, w: [rnd(-1, 1) * spins, rnd(-1, 1) * spins, rnd(-1, 1) * spins]}));
      const deep = 1 + 1.6 * S.fresh; puff(R.O, add(mul(go, .8), OUT, 2 * deep), 90 * deep, false); puff(R.O, add(mul(go, .5), OUT, .8 * deep), 26 * deep, true);
    }
    /* The snow a ski or a board throws, the brother of `wash` at sea. In a turn it leaves the edge from the shovel to the tail as a sheet that opens into a fan; in deep snow it boils up round the
       boots all the time and hangs behind as smoke. What clings to the plank goes with it for a moment, so the cloud begins at the edge and not behind it */
    const out_ = acc => acc > 0 ? 1 : -1;
    // where the shadow of what was thrown lies: it goes on a little, opens and is gone
    const smoke = sun => { const l = new Float32Array(48); S.puffs.forEach((p, i) => { const a = S.t - p.t, life = .75 + .5 * S.fresh, h = .3 + .5 * S.fresh + .4 * a; if (a < life) l.set([p.x + p.v[0] * a - sun[0] / sun[2] * h, p.d + p.v[1] * a - sun[1] / sun[2] * h, .3 + .5 * S.fresh + 1.1 * a, .55 * p.k * step3(0, .06, a) * (1 - a / life)], i * 4); }); if (R.h > .25 && !rag) l.set([R.x - sun[0] / sun[2] * (R.h + .8), R.d - sun[1] / sun[2] * (R.h + .8), .42 + .1 * R.h, 1.1 * step3(.25, .8, R.h)], 44); return l; };      // (and that of whoever is in the air, which says how high they are)
    function plume(dt, acc, right) {
      const f = S.fresh, begun = step3(.3, 1.6, S.t), fast = clamp((R.S - 3) / 7, 0, 1.2), turn = clamp((abs(acc) - 1.6) / 9, 0, 1.25), much = begun * (turn * (.55 + 1 * f + .35 * S.slush) + fast * (.95 * f + .1 * S.slush)) * (S.trouble === 'weak' ? 1.3 : 1); if (much < .03) return;
      const out = acc > 0 ? 1 : -1, V = add(mul([1, 0, 0], R.vx), DOWN, R.vd), edge = b.ski ? .2 : b.w * .42, from = (t, o) => add(add(add(R.O, R.F, t * b.l), right, o), OUT, .015 + .05 * f);
      if (!S.puffs.length || S.t - S.puffs[0].t > .07) { S.puffs.unshift({t: S.t, x: R.x + right[0] * out_(acc) * .5, d: R.d - .3, k: min(1, much), v: [R.vx * .5 + right[0] * out_(acc) * 2.4 * turn, R.vd * .5]}); S.puffs.length = min(12, S.puffs.length); }
      for (S.cling = (S.cling || 0) + much * dt * 300; S.cling > 1; S.cling--) { const t = rnd(-.52, .2 + .22 * f), o = random() < .3 + .3 * f ? rnd(-1, 1) * (edge + .06) : out * edge * rnd(.8, 1.35), w = rnd(.3, 1.2) * (.5 + turn + f); surge.add(from(t, o), add(add(mul(V, rnd(.6, .92)), OUT, w), right, o * 2 * w), rnd(.05, .1) * (1 + 1.1 * f), rnd(.18, .38), rnd(.9, 1)); }
      for (S.surge = (S.surge || 0) + much * dt * 400; S.surge > 1; S.surge--) {
        const t = rnd(-.5, .34), k = .45 + .55 * (.5 - t), v = turn * rnd(1.4, 5.4) * k + f * rnd(.3, 1.4), go = add(add(mul(V, rnd(.3, .74)), right, out * v * (random() < .12 + .2 * f ? -.35 : 1)), OUT, (turn * rnd(.7, 3.6) + f * rnd(.5, 2.3)) * k + .3), p = from(t, out * edge);
        surge.add(p, go, rnd(.06, .16) * (.8 + 1.05 * f), rnd(.28, .6) * (.8 + .8 * f), rnd(.8, 1));
        if (random() < .3) clots.add(p, mul(go, rnd(.9, 1.15)), rnd(.025, .075) * (1 + .7 * f), rnd(.4, .9), 1);
        for (let i = 0; i < 7; i++) drops.add(add(p, [rnd(-.07, .07), rnd(0, .07), rnd(-.07, .07)]), add(mul(go, rnd(.85, 1.2)), [rnd(-.5, .5), rnd(-.1, .9), rnd(-.5, .5)]), .005 + .02 * random() ** 2, rnd(.4, 1.1), rnd(.8, 1));
        if (random() < .12 + .1 * f) mists.add(add(p, OUT, .06), mul(go, .7), rnd(.12, .27) * (1 + .9 * f), rnd(.6, 1.1) * (1 + .3 * f), .1 + .1 * turn + .1 * f);
      }
    }
    function step(dt) {
      if (sight) { sight.at = S.cx; const f = S.cd - sight.d; sight.dy = -SA * f; sight.dz = CA * f; } S.t += dt; S.T += dt; const e = near(dt, 2.2); for (const k in goal) S[k] = mix(S[k], goal[k], e); const wild = S.trouble === 'wild', weak = S.trouble === 'weak';
      if (S.mode === 'go') {
        if (helm.on && !S.hit && S.t > 1.2 && (S.hit = meets())) {      // (it is the fall that belongs to it, at once)
          S.how = S.hit; S.falls = S.t - dt; if (S.hit === 'tree') for (let i = 0; i < 90; i++) { const [x, d, z] = S.trunk, p = add(place(x, d, 0), [rnd(-1, 1) * z, rnd(.8, 4.6) * z, rnd(-1, 1) * z]), v = [rnd(-.7, .7), rnd(-1.4, .2), rnd(-.7, .7)]; i % 3 ? drops.add(p, v, rnd(.012, .05), rnd(.7, 1.6), .9) : mists.add(p, mul(v, .6), rnd(.3, .8), rnd(1, 2.2), rnd(.3, .55)); } }
        const mine = helm.on, u = S.t, k = S.k = (wild || S.hit) && u > S.falls ? clamp((u - S.falls) / SPILLS[S.how][0][0]) : 0, go = step3(.25, 1, k); if (!k) S.side = R.w < 0 ? -1 : 1; else { const [, tip, ahead] = SPILLS[S.how][0]; S.tip = tip * go; S.lean = ahead * go; if (!S.slowed && k > 1 - .13 / SPILLS[S.how][0][0]) { S.slowed = 1; S.slow = 1.25; } if (S.how === 'stone' && !S.rock && !S.hit) S.rock = [R.x + sin(R.psi) * .75, R.d + cos(R.psi) * .75]; }
        const ease = step3(0, 1.4, u), arc0 = S.arc, arc = S.arc += 2 * PI * dt / (b.beat * 1.32 * (1 + .13 * sin(u * .43 + S.ph * 5))), to = mine ? mix(-.96 * helm.at * step3(.2, 1.4, u), (R.x < 0 ? .5 : -.5), clamp((abs(R.x) - 46) / 8)) : b.wide * .62 * (1 + .18 * sin(arc * .37 + S.ph * 4)) * ease * sin(arc + S.ph * ease) + (wild ? .10 * step3(1.4, 3, u) * sin(u * 2.7 + S.ph * 9) + .09 * step3(.1, .8, k) * sin(u * 7.3) : 0) + (S.how === 'edge' ? go * .8 * S.side : 0) - (mine ? 0 : R.x * .012), most = mine ? min(1.8, 11.5 / R.S) : 1.7, w = S.fly ? 0 : clamp((to - R.psi) * (mine ? 3.4 : 4), -most, most); R.w = mix(R.w, w, near(dt, mine ? b.ski ? 5.5 : 4.5 : 6)); R.psi += R.w * dt;      // (whoever rides it themselves turns as hard as an edge holds at that speed, and no harder)
       
        const deep = S.fresh * (weak || wild ? 1.7 : 1), quick = mine ? b.fast * (1 + .12 * clamp((R.d - S.from) / 1500) + .32 * (S.push || 0)) : b.fast, rub = (G * SA) / (quick * quick) * (weak ? 2.6 : 1) + abs(R.w) * .012 + deep * .004; R.S = clamp(R.S + (G * SA * cos(R.psi) - rub * R.S * R.S) * dt, 2.4, 20);
        if (k) { if (S.how === 'grab' || S.how === 'dive') R.S *= 1 - 1.7 * go * dt; if (S.how === 'gust') R.x -= 2.6 * go * dt; } const slide = ((weak || S.slush > .5 ? .05 : .012) + (S.how === 'edge' ? .3 * go : 0)) * R.w * R.S * S.firm; R.vx = R.S * sin(R.psi) - slide * cos(R.psi); R.vd = R.S * cos(R.psi) + slide * sin(R.psi); const d0 = R.d; R.x += R.vx * dt; R.d += R.vd * dt; if (mine && !k) course(d0, dt);
        const g = rollAt(R.x, R.d), rough = (.014 * S.firm * (weak ? 2.6 : wild ? 2 : .5) + .03 * S.slush * (wild || weak ? 1.7 : .8) + .035 * S.bare + (S.how === 'edge' ? .03 * go : 0)) * .55 * sin(R.d * 1.7) * sin(R.d * .77 + R.x), at = g; const vg = clamp((at - (R.g == null || abs(at - R.g) > 1 ? at : R.g)) / dt, -9, 9); R.g = at;
        if (b.hop && !mine && u > 2.2 && R.h <= .002 && sin(arc) * sin(arc0) <= 0 && hash(floor(u * 2)) > .35 && !wild && !weak) R.vy = 3.1;
        R.vy -= (S.fly ? FLOAT : G) * dt; R.h += R.vy * dt; if (S.fly) turns(dt); if (R.h < 0) { if (R.vy < -1.8) puff(R.O, [R.vx * .6, 1.4, R.vd * .5], 40, S.fresh > .3); R.h = 0; R.vy = max(0, vg * .16); } R.rise = rough;
        R.sink = mix(R.sink, deep * .24 * (1 - .25 * abs(sin(arc))) + .02 * S.slush, near(dt, 6)); const acc = R.w * R.S; R.lean = mix(R.lean, clamp(Math.atan(acc / G), -.92, .92), near(dt, 7));
        const psi = R.psi + (S.fly ? S.fly.twist : 0), f0 = norm(add(mul([1, 0, 0], sin(psi)), DOWN, cos(psi))), sx = (rollAt(R.x + .3, R.d) - rollAt(R.x - .3, R.d)) / .6, sd = (rollAt(R.x, R.d + .5) - rollAt(R.x, R.d - .5)), N = S.fly ? OUT : norm(add(add(OUT, [1, 0, 0], -clamp(sx, -1, 1)), DOWN, -clamp(sd, -.6, .6))); R.F = norm(add(sub(f0, mul(N, dot(f0, N))), N, S.fresh * .1 + S.tip + .1 * (R.fly = mix(R.fly || 0, R.h > .03 ? 1 : 0, near(dt, 9))) + rough * .7)); const right = norm(cross(R.F, N)), up = norm(cross(right, R.F)), tilt = R.lean * -1 + rough * 1.6; R.N = up; R.B = norm(add(mul(up, cos(tilt)), right, sin(tilt)));
        R.U = norm(add(mul(norm(lerp(up, [0, 1, 0], .45)), G), right, -acc * .82)); R.crouch = spring(S, 'low', clamp(.36 + .55 * step3(0, .75, sqrt(1 + (acc / G) ** 2) - 1) + (wild ? .1 : 0) + .25 * step3(.04, .2, R.h)), .8, 1, dt); R.O = place(R.x, R.d, R.h - R.sink * .55 + .01 + rough - (S.tip < 0 ? -S.tip * b.l * .3 : 0)); if (S.fly) { const f = S.fly; R.O = add(R.O, OUT, .34 * f.k); if (f.flip) { const a = norm(cross(R.F, OUT)), mid = add(R.O, OUT, .82), go = q => spin(q, a, -f.flip); R.O = add(mid, go(sub(R.O, mid))); R.F = go(R.F); R.N = go(R.N); R.B = go(R.B); R.U = go(R.U); } }
        const here = floor(R.d / CELL); if (S.last == null) S.last = here; while (S.last < here) { S.last++; const i = ((S.last % TRACK) + TRACK) % TRACK * 4; line.set(R.h > .05 ? [R.x, 0, .1, .1] : [R.x, .012 + .3 * S.fresh + .05 * S.slush, (b.ski ? (S.fresh > .3 ? .24 : .055) : .13 + .12 * S.fresh) + abs(slide) * .1, b.ski ? (S.fresh > .3 ? .13 : .19) : 0], i); S.dirty = true; }
        if (R.h < .03) { const hard = max(0, abs(acc) - 2) * (.35 + 1.5 * S.fresh + .5 * S.slush) + S.fresh * R.S * .7 + (weak ? 3 : 0); spat += hard * dt * (60 + 30 * S.fresh); const out = acc > 0 ? 1 : -1; while (spat > 1) { spat--; const p = add(add(R.O, R.F, rnd(-.8, .3)), right, out * (b.ski ? .28 : .12)), v = rnd(.3, 1) * min(12, abs(acc) + 3 + 4 * S.fresh) * .34; const dir = add(add(mul(right, out * v), OUT, v * (.55 + .5 * S.fresh)), add(mul([1, 0, 0], R.vx), DOWN, R.vd), .62); drops.add(p, dir, .005 + .024 * random() ** 2, rnd(.35, 1.1), .9); if (random() < .022 + .03 * S.fresh) mists.add(p, [dir[0] * .8, dir[1] * rnd(.5, 1.1), dir[2] * .8], rnd(.14, .34) * (.7 + 1.2 * S.fresh), rnd(.7, 1.2 + .9 * S.fresh), .2 + .5 * S.fresh); if (S.fresh > .15 && random() < .05) clots.add(p, dir, rnd(.03, .13) * (.6 + .7 * S.fresh), rnd(.35, .9), .9); } }
        if (R.h < .03) plume(dt, acc, right); if (k >= 1) fall(); if (R.d - S.from > (mine ? 9000 : 2600)) S.over = 1;
        const hard = abs(acc); S.top = max(S.top * (1 - .06 * dt), hard); if (!S.trouble && !mine && u > 3 && u > S.slowed && (b.hop ? R.h > .22 : hard > S.top * .95 && hard > 6)) { S.slow = .95; S.slowed = u + 8.5; }
        S.cd = R.d; S.cx = mix(S.cx, R.x, near(dt, 2.6));
      } else {
        const r = rag; let low = 0; const lie = (k, a, v, thick) => { const deep = thick - r.over(a); if (deep <= 0) return null; low = 1; const vn = dot(v, OUT), n = max(0, 900 * deep - 26 * vn), t = sub(v, mul(OUT, vn)), q = len(t); if (vn < -1.6 && random() < .3) puff(a, add(mul(v, .4), OUT, 1.2), 7, random() < .3); return add(mul(OUT, n), t, -(1.5 + 2.6 * S.fresh + min(.3 * n, 60 * q) / (q + .3))); };
        // first the feet come round to the valley side and they roll onto the back; then they sit up and look down the hill
        const on = r.on || 0, late = r.hit ? r.t - r.hit : 0, face = r.face && !on ? dot(cross(r.z, r.face), r.y) * 14 : 0, up = step3(.75, 1.5, late), roll = step3(.2, .7, late), tall = norm(lerp(mul(DOWN, -1), add(OUT, DOWN, -.42), up)), chest = norm(lerp(OUT, add(DOWN, OUT, .3), up));
        tumble(r, dt, lie, add(add(mul(r.y, face), cross(r.y, tall), (4 + 22 * up) * on), mul(r.y, dot(cross(r.z, chest), r.y)), 15 * roll), .8 + 3.2 * on + 3 * up); r.on = mix(on, low, near(dt, 7)); if (low && !r.hit) r.hit = r.t;
        const soon = r.over(r.p.chest) < .55 || r.hit, past = r.hit && r.t - r.hit > .5; r.guard = mix(r.guard, soon && !past ? .8 : 0, near(dt, past ? 3.5 : 9)); r.tread = mix(r.tread, past ? 1 : 0, near(dt, 3)); r.lag = lerp(r.lag, mul(toLocal(r, r.v), .03 * (1 - r.tread)), near(dt, 7)); const p = r.p;
        // a snowboard stays strapped to the boots
        if (!b.ski) { const [f] = free, q = p.board; f.F = q.F; f.N = q.N; f.o = add(add(add(q.o, q.N, -.136), q.F, -b.set), cross(q.F, q.N), .06); }
        else for (const f of free) { f.v = add(f.v, [0, -G, 0], dt); f.o = add(f.o, f.v, dt); const d = f.o[2] * CA - f.o[1] * SA, h = f.o[1] * CA + f.o[2] * SA - rollAt(f.o[0], d); if (h < .03) { const vn = dot(f.v, OUT); if (vn < -1.5) puff(f.o, add(mul(f.v, .3), OUT, 1), 10, false); f.o = add(f.o, OUT, .03 - h); if (vn < 0) f.v = add(f.v, OUT, -vn * 1.35); f.v = mul(f.v, 1 - 2.6 * dt); f.w = mul(f.w, 1 - 6 * dt); f.N = norm(lerp(f.N, dot(f.N, OUT) > 0 ? OUT : mul(OUT, -1), near(dt, 7))); f.F = norm(sub(f.F, mul(f.N, dot(f.F, f.N)))); } const w = len(f.w); if (w > .01) { const k = mul(f.w, 1 / w); f.F = norm(spin(f.F, k, w * dt)); f.N = spin(f.N, k, w * dt); f.N = norm(sub(f.N, mul(f.F, dot(f.F, f.N)))); } }
        const c = p.hip, d = c[2] * CA - c[1] * SA; S.cd = mix(S.cd, d, near(dt, 9)); S.cx = mix(S.cx, c[0], near(dt, 4)); if (S.t - S.fell > (helm.on ? 3 : 3.6)) S.over = 1;
      }
      // what the sky sends down, and what the wind takes along
      const blast = S.how === 'gust' && S.k ? step3(0, .4, S.k) : 0; sky += dt * (S.fresh > .25 ? 150 * S.fresh : 0) + dt * 420 * S.rain + dt * 220 * S.gust * (1 + 2.5 * blast); while (sky > 1) { sky--; const c = place(S.cx, S.cd, 0), r = random() * (S.rain * 420 + S.gust * 220 + S.fresh * 150), wet = r < S.rain * 420, p = add(c, [rnd(-7, 7), rnd(.2, 6), rnd(-6, 8)]); wet ? drops.add(p, [-1, -11, 0], .022, .5, .5) : drops.add(p, [-2 - 12 * S.gust, -.9, rnd(-.4, .4)], rnd(.018, .035), rnd(.8, 1.8), .8); }
      for (let i = dt * 90 * max(0, S.gust - .25) * (1 + 2 * blast); i > random(); i--) mists.add(add(place(S.cx + rnd(-3, 7), S.cd + rnd(-9, 5), rnd(0, .5)), OUT, blast * random()), add([-9 - 9 * S.gust * random(), 0, 0], OUT, rnd(0, .7)), rnd(.3, .9), rnd(.5, 1.1), rnd(.2, .5));      // loose snow that runs over the ground
      const wind = -.6 - 8 * S.gust * (1 + blast); drops.step(dt, [wind, -.3, 0], .8, .8); clots.step(dt, [wind, -.3, 0], .9, 1.1); surge.step(dt, [wind, -.3, 0], 1.7, .8); mists.step(dt, [wind, .05, 0], 6, 0); film(dt);
    }
    const GAZE_ = norm(add(DOWN, OUT, .1)); let GAZE = GAZE_;      // where they look: down the hill, a little over the snow, whatever the legs do
    // the arms on a snowboard: straight on, onto the heels, onto the toes
    const ARMS = [[[46, 26, 42, 12], [46, 10, 60, 26]], [[72, 2, 26, 22], [40, 40, 62, 8]], [[44, 60, 38, 0], [78, 8, 46, 26]]];
    function pose(dt) {
      if (rag) return rag.p; const fly = S.fly, air = fly ? fly.k : 0, SKY = fly && fly.flip ? R.U : [0, 1, 0]; GAZE = fly ? norm(lerp(GAZE_, add(R.F, R.U, fly.flips ? .35 : -.1), step3(0, .2, fly.t / fly.long) * (1 - step3(.85, 1, fly.t / fly.long)))) : GAZE_; const F = R.F, B = R.B, U = R.U, right = norm(cross(F, U)), f = norm(cross(U, right)), t = S.t, j = {sole: B, go: add(mul(DOWN, R.vd || 0), [R.vx || 0, R.vy, 0])}, wob = !S.trouble ? 0 : S.trouble === 'wild' ? .18 * step3(1.2, 2.8, t) + .7 * step3(.1, .8, S.k) : .34 * step3(1.2, 2.8, t), blown = S.how === 'gust' ? step3(0, .9, S.k) : 0, hop = [8, 7, -4, 0], hz = S.trouble === 'wild' ? 3.4 : 2.5;
      if (b.ski) {
        // the legs turn under a body that keeps looking down the hill; both hands are ahead, and the inner pole is set where one turn ends and the next begins
        const flatR = norm(cross(F, R.N || OUT)), turn = clamp(R.w / 2, -1, 1), sg = R.w < 0 ? -1 : 1; if (S.sg !== sg) { S.sg = sg; S.tap = 0; } S.tap = (S.tap || 0) + dt; const tap = step3(0, .24, S.tap) * (1 - step3(.3, .75, S.tap)) * step3(1.2, 1.6, t), cr = clamp(mix(R.crouch, .98, air), .05, .98), calm = spring(S, 'ride', R.rise || 0, .5, 1, dt) - (R.rise || 0);
        const boot = s => add(add(add(R.O, flatR, s * .17), F, .1 * turn * s - .03), B, .143), left = boot(-1), rightA = boot(1), ch = square(lerp(F, DOWN, .55), U), tall = mix(.76, .42, cr) - .1 * air, T = norm(add(add(lerp(U, SKY, .4), ch, .26 + .55 * cr), right, .16 * turn));
        j.hip = add(add(add(lerp(left, rightA, .5), U, tall), OUT, calm), ch, -.05 - .12 * cr); j.seat = norm(add(U, ch, .15 + .35 * cr)); const c0 = add(add(add(j.hip, T, L.back), f, S.lean), [-1, 0, 0], .24 * blown), shake = sub(swing(S, 'chest', c0, 3, .6, dt), c0); j.chest = add(c0, shake, min(1, .08 / (len(shake) || 1))); j.rib = norm(add(T, U, .35)); j.look = GAZE;
        const out = norm(cross(j.rib, ch)); frameOf(S, j, {U: norm(lerp(U, SKY, .5)), out: lerp(out, mul(flatR, -1), .3), wide: mul(flatR, -1)}, dt); const x = square(out, j.rib), c = cross(x, j.rib);
        [['F', 1, -1], ['B', -1, 1]].forEach(([s, m, sd]) => { const set = tap * (sd * sg < 0 ? 0 : 1), q = wob * (sd > 0 ? sin(t * 3.1) : cos(t * 2.7)); arm(S, j, s, mul(x, m), c, j.rib, [44 + 10 * cr + 7 * turn * sd + 12 * set + 45 * q, 50 + 16 * set - 34 * wob * cos(t * 2.9 + sd), 74 - 34 * set, 26 - 16 * set], hz, dt);
          const lean = norm(add(add(add(mul(U, -.8), F, -.66), right, sd * .12), F, .85 * set)), g0 = add(j['ha' + s], j['hd' + s], .085), tip = swing(S, 'tip' + s, add(g0, lean, 1), 1.9, .45, dt), d = norm(sub(tip, g0)); grip(j, s, g0, mul(d, -1), j['el' + s]); (j.poles = j.poles || []).push([add(g0, d, -.1), add(g0, d, .98)]); });
        if (air > .01) { const s = fly.way > 0 ? 'F' : 'B', o_ = s === 'F' ? 'B' : 'F', m = s === 'F' ? 1 : -1, t_ = add(add(add(R.O, F, .06 + .22 * fly.grab), flatR, .3 * -m), B, .07); hold(j, s, lerp(j['ha' + s], t_, air), add(j['el' + s], flatR, -.3 * m * air)); hold(j, o_, lerp(j['ha' + o_], add(add(j['sh' + o_], flatR, .52 * m), U, .3), .85 * air), add(j['el' + o_], U, -.1)); }
        j.curlF = j.curlB = 1; foot(j, 'F', left, F, j.sole, add(F, right, .25 * turn)); foot(j, 'B', rightA, F, j.sole, add(F, right, .25 * turn)); return j;
      }
      const tau = clamp(-(R.w || 0) / 1.9, -1, 1), up = clamp((R.h || 0) / .3), mid = add(add(R.O, B, .136), norm(cross(F, B)), -.06), ab = add(mid, F, b.set - .26), af = add(mid, F, b.set + .26), o = {U, f, right, B, ab, af, gaze: GAZE, tau: clamp(tau + wob * .4 * sin(t * 2.3), -1, 1), cr: min(.98, mix(R.crouch + .25 * up, .98, air)), open: .34, trim: .02, press: max(0, tau), soak: (spring(S, 'ride', R.rise || 0, .5, 1, dt) - (R.rise || 0)) * CA}, g = across(S, j, o, dt); Object.assign(o, g, {head: norm(lerp(U, SKY, .5))});
      const c0 = add(add(j.chest, f, S.lean), [-1, 0, 0], .24 * blown), shake = sub(swing(S, 'chest', c0, 3, .6, dt), c0); j.chest = add(c0, shake, min(1, .08 / (len(shake) || 1))); frameOf(S, j, o, dt); const x = square(o.out, j.rib), c = norm(cross(x, j.rib)), pick = i => { const a = tau < 0 ? between(ARMS[0][i], ARMS[1][i], -tau) : between(ARMS[0][i], ARMS[2][i], tau); a[0] += g.cr * 10 + 34 * up * (i ? .4 : 1) + 50 * wob * sin(t * (i ? 3.1 : 3.6)); a[1] += 50 * wob * cos(t * (i ? 3.1 : 3.6)); return a; };
      arm(S, j, 'F', x, c, j.rib, pick(0), hz, dt); arm(S, j, 'B', mul(x, -1), c, j.rib, pick(1), hz * .9, dt); for (const s of ['F', 'B']) skim(j, s, p => [rollAt(p[0], p[2] * CA - p[1] * SA) - p[1] * CA - p[2] * SA, OUT]);
      S.grab = fly ? air : mix(S.grab || 0, step3(.3, .8, up), near(dt, 9)); if (air > .01) hold(j, 'F', lerp(j.haF, add(add(j.shF, U, .42), f, .3), .8 * air), add(j.elF, f, .2)); if (S.grab > .01) { const k = S.grab, edge = add(add(R.O, right, b.w * .5 + .03), F, b.set - .04), h = lerp(j.haB, add(edge, B, .1), k); hold(j, 'B', h, j.elB); }      // in the air the back hand takes the edge
      const toeB = square(add(mul(right, cos(.1)), f, -sin(.1)), B), toeF = square(add(mul(right, cos(.35)), f, sin(.35)), B); foot(j, 'F', af, toeF, B, add(toeF, f, .1)); foot(j, 'B', ab, toeB, B, add(toeB, f, .25)); return j;
    }
    /* Whoever films it rides behind and a little above, with a wide lens: comes after when the speed grows, leans into every turn a moment later, drifts slowly from one side to the other, and never shakes */
    function film(dt) {
      const w = (k, to, hz) => spring(S, k, to, hz, 1, dt), x = rag ? rag.p.hip[0] : R.x, fast = S.rush = mix(S.rush || 0, rag ? 0 : clamp((R.S - 5) / 9), near(dt, 1.1)), yaw = .28 * sin(S.t * .16 + S.ph * 4 + .9) + w('camt', rag ? 0 : clamp(R.psi * .4, -.28, .28), .32), dist = w('camd', 5.2 - .5 * fast + (rag ? .9 : 0), .5), cx = w('camx', x, .8), lie = (x, d) => (rollAt(x, d - 1.5) + rollAt(x, d) + rollAt(x, d + 1.5)) / 3;
      return S.film = {x: cx, look: mix(cx, x, .45), yaw, dist, roll: w('camr', rag ? 0 : clamp(R.w * .085, -.12, .12), .45), high: 1.95 + .25 * sin(S.t * .11 + 2), g: w('camg', lie(cx - sin(yaw) * dist, S.cd - cos(yaw) * dist), .7), y: w('camy', (rollAt(cx, S.cd) + rollAt(cx, S.cd + 3) + rollAt(cx, S.cd + 6)) / 3 + (S.fly ? .85 * R.h : 0), S.fly ? 1.3 : .8)};
    }
    // the trees beside the slope: [across, down, how large]. One joins behind the eye (which is 6.9 m down from the rider at most) and leaves far up in the haze, never in the picture
    const dip = d => DIP[1] * max(0, d - S.cd - DIP[0]) ** 2; const kindOf = x => floor(hash(x * 1.3) * 3.999);
    const wooded = () => {
const l = []; for (let k = floor((S.cd + 105) / 2.6); k > (S.cd - 16) / 2.6; k--) for (const s of [-1, 1]) for (const row of [0, 1, 2]) { const t = treeAt(k, s, row); if (t) l.push(t); } return l; };
    function show() {
      gl.activeTexture(gl.TEXTURE0); gl.bindTexture(gl.TEXTURE_2D, hill.tex); gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA32F, TRACK, 1, 0, gl.RGBA, gl.FLOAT, line); if (!tiles) bake(); [...tiles, hill.far, hill.wood, hill.cliff].forEach((t, i) => { gl.activeTexture(gl.TEXTURE4 + i); gl.bindTexture(gl.TEXTURE_2D, t); }); gl.activeTexture(gl.TEXTURE0);
      const asp = pw / ph, fast = S.rush || 0, q = S.film || film(0), tan = Math.tan(26 * PI / 180) * max(1, 1.02 / asp) * (1 + .14 * fast), yaw = over.yaw + q.yaw, ed = S.cd - cos(yaw) * q.dist, ex = q.x - sin(yaw) * q.dist, lie = (x, d) => (rollAt(x, d - 1.5) + rollAt(x, d) + rollAt(x, d + 1.5)) / 3,
        at = add(add([q.look + sin(yaw) * 5, 0, 0], DOWN, S.cd + cos(yaw) * 5), OUT, q.y + 1.35), eye = add(place(ex, ed, 0), OUT, max(q.g, lie(ex, ed) - .9) - rollAt(ex, ed) + q.high + over.tilt * 6); if (want.near) { const m = add(R.O, OUT, .9), d = norm(sub(eye, at)); at.splice(0, 3, ...m); eye.splice(0, 3, ...add(m, spin(d, OUT, want.from || 0), want.near)); } const v = view(eye, at, tan, asp, q.roll); sight = {m: v.m, x: S.cx, at: S.cx, go: 0, d: S.cd};
      const g = S.grey, L = {uSun: SUNNY, uSunC: lerp([1.5, 1.22, .92], [.4, .43, .48], g), uLow: lerp(rgb('#CFE1F4'), rgb('#C6CED8'), g), uHigh: lerp(lerp(rgb('#1766B4'), rgb('#6FA0D2'), .8 * clamp(S.fresh * 1.6 - .4)), rgb('#8B99AB'), g), uGrey: g, uThick: 1 + 1.5 * max(0, S.fresh - .25) + 1.3 * S.rain + .9 * S.gust}, j = pose(W.dt || 0), c = b.paint.map(rgb), sunS = [L.uSun[0], dot(L.uSun, DOWN), dot(L.uSun, OUT)], trees = wooded();
      // the shadow of the trees goes over the one who rides through it
      const lean = -SA - sunS[1] * CA / sunS[2], side = -sunS[0] * CA / sunS[2], gg = side * side + lean * lean, at2 = rag ? [rag.p.hip[0], S.cd] : [R.x, R.d], dark = trees.reduce((a, [x, d, z]) => { const p = at2[0] - x, q = at2[1] - d, y = (p * side + q * lean) / gg, k = y / (PINE.h * 1.1 * z), w = PINE.r * z * (1 - k), o = abs(p * lean - q * side) / sqrt(gg); return k > .05 && k < 1 ? max(a, step3(w + .3, w - .3, o)) : a; }, 0); S.dark = mix(S.dark || 0, dark, near(W.dt || 0, 14));
      const base = {...L, uSunC: mul(L.uSunC, (1.22 - .22 * g) * (1 - .7 * S.dark * (1 - g))), uVP: v.m, uEye: eye, uMidL: rgb('#8FA8D2')}, key = 'plank ' + name; if (!bodyMesh[key]) bodyMesh[key] = mesh(plank(b), [3, 3, 3]); const parts = free ? free.map(f => [f.o, f.F, f.N]) : b.ski ? [-1, 1].map(s => [add(add(R.O, norm(cross(R.F, R.N || OUT)), s * .17), R.F, .1 * clamp(R.w / 2, -1, 1) * s), R.F, R.B]) : [[add(R.O, R.F, 0), R.F, R.B]]; const wear = b.ski ? SKIER : BOARDER; wear.dust = clamp(.06 + 1.2 * S.fresh); Object.assign(base, cast(j, wear, parts.map(([o, f, n]) => [bodyMesh[key], o, f, n, cross(f, n)]), L.uSun, lerp(j.hip, lerp(j.anF, j.anB, .5), .4), 1.4));
      blend(false); gl.depthFunc(gl.LEQUAL);
      const cast16 = new Float32Array(TREES * 4), near16 = trees.map(t => [t, (t[0] < R.x ? 0 : 14) + abs(t[1] - S.cd - 9) + abs(t[0]) * .4]).sort((a, b) => a[1] - b[1]), cut = (near16[TREES] || [0, 1e3])[1];      // (the nearest ones throw a shadow; it is gone before another tree takes the place. w: which of the four, and after the point how dark)
      const gx = -sunS[0] * CA / sunS[2], gd = -SA - sunS[1] * CA / sunS[2]; let k16 = 0; for (const [[x, d, z], far] of near16.slice(0, TREES)) { const l = PINE.h * 1.1 * z, m = 2.6 * z, a = place(x, d, -dip(d)), e = place(x + gx * l, d + gd * l, -dip(d + gd * l)); if (boxed(v.m, min(a[0], e[0]) - m, max(a[0], e[0]) + m, min(a[1], e[1]) - m - 1, max(a[1], e[1]) + m + 1, min(a[2], e[2]) - m, max(a[2], e[2]) + m)) cast16.set([x, d, l, kindOf(x) + .99 * clamp((cut - far) / 9)], k16++ * 4); }      // (and of those only the ones whose shadow lies in the picture: every point of the snow asks each of them)
      const w = pw, h = ph; gl.activeTexture(gl.TEXTURE12); if (!hill.g || hill.g.w !== w || hill.g.h !== h) { if (hill.g) { gl.deleteTexture(hill.g.t); gl.deleteRenderbuffer(hill.g.d); gl.deleteFramebuffer(hill.g.f); } const t = gl.createTexture(), d = gl.createRenderbuffer(), f = gl.createFramebuffer(); hill.g = {t, d, f, w, h}; gl.bindTexture(gl.TEXTURE_2D, t); gl.texStorage2D(gl.TEXTURE_2D, 1, gl.RGBA32UI, w, h); for (const k of [gl.TEXTURE_MIN_FILTER, gl.TEXTURE_MAG_FILTER]) gl.texParameteri(gl.TEXTURE_2D, k, gl.NEAREST); gl.bindRenderbuffer(gl.RENDERBUFFER, d); gl.renderbufferStorage(gl.RENDERBUFFER, gl.DEPTH_COMPONENT24, w, h); gl.bindFramebuffer(gl.FRAMEBUFFER, f); gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, t, 0); gl.framebufferRenderbuffer(gl.FRAMEBUFFER, gl.DEPTH_ATTACHMENT, gl.RENDERBUFFER, d); }
      const room = helm.on ? 42 : 0, uKick = new Float32Array(ramps.flat()), lay = {uKick, uRoom: room, tTr: 0,      /* (whoever rides it themselves goes in among the trees: the rocks stand further off then) */  tC: 9, uMid: S.cd, uVP: v.m, uAt: [S.cx, S.cd], uD: R.d - .25, uTwo: b.ski ? 1 : 0, uT: S.T, uFresh: S.fresh, uFirm: S.firm, uSlush: S.slush, uBare: S.bare}; gl.bindTexture(gl.TEXTURE_2D, null); gl.bindFramebuffer(gl.FRAMEBUFFER, hill.g.f); gl.clearBufferuiv(gl.COLOR, 0, [0, 0, 0, 0]); gl.clearBufferfv(gl.DEPTH, 0, [1]); use(hill.progs.lay, lay); draw(hill.ground); gl.invalidateFramebuffer(gl.FRAMEBUFFER, [gl.DEPTH_ATTACHMENT]); spread(); gl.bindTexture(gl.TEXTURE_2D, hill.g.t); gl.activeTexture(gl.TEXTURE0);
      use(hill.progs.p, {...L, uKick, uRoom: room, tG: 12, tTr: 0, tR: 4, tW: 8, tC: 9, tD: 11, uGust: S.gust, uMid: S.cd, uB0: add(R.O, R.F, -b.l * .42), uB1: add(R.O, R.F, b.l * .42), uPx: 2 * tan / ph, uCast: 1, uFrom: base.uFrom, uVP: v.m, uAt: [S.cx, S.cd], uD: R.d - .25, uTwo: b.ski ? 1 : 0, uT: S.T, uFresh: S.fresh, uFirm: S.firm, uSlush: S.slush, uBare: S.bare, uEye: eye, uSunS: sunS, uTree: cast16, uPuff: smoke(sunS)}); gl.bindVertexArray(M.none); gl.drawArrays(gl.TRIANGLES, 0, 3);
      use(hill.progs.sky, {...L, tM: 7, uF: v.f, uR: v.r, uU: v.u, uTan: [tan * asp, tan], uT: S.T}); gl.bindVertexArray(M.none); gl.depthMask(false); gl.drawArrays(gl.TRIANGLES, 0, 3);
      // the trees, the furthest first, each turned to the eye
      // (one that stands right before the eye, or between it and the rider, goes out: those are drawn after the rider, and lie over them as good as not there)
      let n = 0, veils = 0; const row = hill.row, seat = lerp(j.hip, j.chest, .5), way = [seat[0] - eye[0], seat[2] - eye[2]], far_ = hypot(...way) || 1; for (const [x, d, z] of trees) { const o = place(x, d, -dip(d)), hi = PINE.h * 1.1 * z, wd = FIR.w * z; if (n + veils === ROW || !boxed(v.m, o[0] - wd, o[0] + wd, o[1] - .5, o[1] + hi, o[2] - wd, o[2] + wd)) continue;
        const e0 = o[0] - eye[0], e2 = o[2] - eye[2], q = norm([-e2, 0, e0]), along = (e0 * way[0] + e2 * way[1]) / far_, aside = abs(e0 * way[1] - e2 * way[0]) / far_, veil = max(clamp((3.4 - hypot(e0, e2)) / 2), .9 * step3(2.1 * z, 1 * z, aside) * step3(far_ + .3, far_ - .7, along)), at = veil > .004 ? ROW - ++veils : n++;
        row.set([o[0], o[1], o[2], z, q[0], q[2], kindOf(x) + .5 * min(.999, max(clamp((d - S.cd - 80) / 22), veil)), hash(x * 3.1)], at * 8); }
      const wooden = (a, b) => { gl.enable(gl.BLEND); use(hill.progs.wood, {...L, tW: 8, uVP: v.m, uEye: eye, uLoad: S.load0}); gl.bindVertexArray(hill.rowM.a); gl.bindBuffer(gl.ARRAY_BUFFER, hill.rowM.b); gl.bufferData(gl.ARRAY_BUFFER, row.subarray(a * 8, b * 8), gl.STREAM_DRAW); gl.drawArraysInstanced(gl.TRIANGLE_STRIP, 0, 4, b - a); gl.disable(gl.BLEND); };
      gl.depthMask(true); if (n) wooden(0, n);
      // stones: they come up out of the snow far ahead and go down behind, and one that lies in the way of the ride sinks while it is still some way off; it does not come back
      if (S.bare > .15 || helm.on) { const sunk = S.sunk = S.sunk || new Map(), low = (S.cd - 7.2) / 1.6; for (const k of sunk.keys()) if (k < low) sunk.delete(k); for (let k = floor((S.cd + 48) / 1.6); k > low; k--) { const q = stoneAt(k); if (!q) continue; const {x, d, h} = q, ahead = d - R.d, a = h * 6; let s = sunk.get(k) || 0; if (s || !helm.on && !rag && ahead > -1 && ahead < 16 && abs(x - R.x) < .55 + .035 * max(0, ahead)) sunk.set(k, s = min(1, s + (W.dt || 0) * (ahead < 4 ? 5 : 1.7) + 1e-4));
        const up = (1 - step3(0, 1, s)) * step3(48, 41, d - S.cd) * step3(-7.2, -6, d - S.cd), z = q.z; if (up < .02) continue; use(hill.progs.rock, {...base, uO: place(x, d, -dip(d) - z * .75 * (1 - up)), uX: [z * cos(a), 0, z * sin(a)], uY: mul(OUT, z * (.25 + .75 * up)), uZ: [-z * sin(a), 0, z * cos(a)]}); draw(hill.stone); } }
      if (S.rock) { const z = .3; use(hill.progs.rock, {...base, uO: place(...S.rock, -.03), uX: [z, 0, 0], uY: mul(OUT, z * .8), uZ: [0, 0, z]}); draw(hill.stone); }
      // the gates: two poles each, red and blue in turn, with a flag; one that was hit swings to and fro. They come up out of the snow far ahead
      if (helm.on) { const near_ = W2.nearest(S.cd), pole = rod(base); if (!bodyMesh.flag) bodyMesh.flag = mesh(flag(), [3, 3, 3]); for (let k = near_ + 3; k >= max(0, near_ - 1); k--) { const q = W2.gateAt(k), ahead = q.d - S.cd, up = step3(64, 56, ahead) * step3(-8, -6.5, ahead); if (q.h || up < .02) continue; const ink = rgb(k % 2 ? '#C8322B' : '#2358B8');
        for (const m of [0, 1]) { const x = q.x + (m ? .5 : -.5) * q.w, t = S.knock && S.knock.has(k * 2 + m) ? S.t - S.knock.get(k * 2 + m) : 9, a = t < 4 ? 1.25 * exp(-1.9 * t) * cos(8.5 * t) * step3(0, .05, t) : 0, foot_ = place(x, q.d, -.15 - 1.9 * (1 - up) - dip(q.d)), way = norm([0, cos(a), sin(a)]), tip = add(foot_, way, 1.95); if (!boxed(v.m, foot_[0] - 1, foot_[0] + 1, foot_[1] - .2, foot_[1] + 2.2, foot_[2] - 1, foot_[2] + 2)) continue;
          pole(foot_, tip, .03, .03, ink, .5); const w = sin(S.T * 3.1 + k * 1.7 + m) * .22 + .12, out = m ? 1 : -1; use(P.body, {...base, uNear: 0, uO: add(foot_, way, 1.62), uX: norm([out * cos(w), 0, sin(w)]), uY: way, uZ: norm(cross([out * cos(w), 0, sin(w)], way)), uC0: ink, uC1: rgb('#FFFFFF'), uC2: ink, uPaint: 3}); draw(bodyMesh.flag); } } }
      // (first as if they lay a little nearer, without leaving their depth: a few centimetres of snow over them would cut their edges into teeth)
      for (const over_ of [.3, 0]) for (const [o, f, n] of parts) { gl.depthMask(!over_); use(P.body, {...base, uNear: over_, uO: o, uX: f, uY: n, uZ: cross(f, n), uC0: c[0], uC1: c[1], uC2: c[2], uPaint: 2}); draw(bodyMesh[key]); }
      person(base, wear); const limb = rod(base);
      if (b.ski) for (const [o, f, n] of parts) for (const [x, y] of [[-.17, -.09], [.12, .19]]) limb(add(add(o, f, x), n, .024), add(add(o, f, y), n, .024), .023, .021, rgb('#20283A'), .5);      // the bindings, which go with the skis
      if (j.poles) for (const [a, q] of j.poles) { limb(a, q, .0095, .0065, rgb('#C9D1DE'), .8); const d = norm(sub(q, a)); limb(add(q, d, -.075), add(q, d, -.068), .024, .024, rgb('#1B2A4A'), .3); }
      if (veils) { gl.depthMask(false); wooden(ROW - veils, ROW); gl.depthMask(true); }
      const white = lerp([1, .985, .955], [.86, .89, .94], g); heaps(v, eye, white, lerp([.47, .58, .79], [.58, .64, .73], g), tan, L.uSun); torn(v, white, lerp([.45, .56, .78], [.56, .62, .71], g), tan, L.uSun); fly(v, white, tan); airs(v, eye, {...L, uLow: L.uLow}, lerp([1, .97, .92], [.86, .89, .94], g), lerp([.6, .7, .88], [.64, .7, .78], g), asp, tan, .6);
      finish(v, eye, norm(add(mul(DOWN, 1), [1, 0, 0], .5 * sin(R.psi))), rag ? .12 : .2 + .62 * fast, g, 1);
    }
    if (!hill) { const rowM = flow([4, 4]); gl.bindVertexArray(rowM.a); gl.vertexAttribDivisor(0, 1); gl.vertexAttribDivisor(1, 1); gl.bindVertexArray(null); hill = {rowM, row: new Float32Array(ROW * 8), ground: mesh(slope(), [4]), stone: mesh(stone(), [3, 3, 3]), progs: {lay: program(VS_SNOW, FS_LAY), p: program(VS_FULL, FS_SNOW), sky: program(VS_FULL, FS_PEAKS), wood: program(VS_WOOD, FS_WOOD), fir: program(VS_BODY, FS_FIR), firS: program(VS_BODY, HEAD + NEEDLE + 'in vec3 vM; void main(){ if (gap(vM)) discard; }'), rock: program(VS_BODY, FS_ROCK), range: program(VS_FULL, FS_RANGE), drift: program(VS_FULL, FS_DRIFT), cliff: program(VS_FULL, FS_CLIFF)}, far: null, part: 0, tex: gl.createTexture()}; gl.bindTexture(gl.TEXTURE_2D, hill.tex); for (const k of [gl.TEXTURE_MIN_FILTER, gl.TEXTURE_MAG_FILTER]) gl.texParameteri(gl.TEXTURE_2D, k, gl.NEAREST); }
    W2.snow = true; W2.set = (f, trouble, fresh, cause) => { goal = aim(f); if (fresh) Object.assign(S, goal); S.trouble = trouble; const c = cause && cause.length ? cause : [f.fresh > 15 && 'fresh+', f.temp > 2 && 'temp+', f.depth < 25 && 'depth-', f.gust > 60 && 'gust+'].filter(Boolean); S.pool = c.flatMap(k => SPILLS[k] ? [k] : WHITE[k] || []); if (!S.pool.length) S.pool = ['edge']; if (!b.ski) S.pool = S.pool.map(k => k === 'edge' && random() < .6 ? 'catch' : k); }; Object.assign(W2, {begin, step, pose, draw: show, gateAt, nearest, stoneAt}); return W2;
  }

  /* ---- running it ---- */
  let still = null, card = null, shown = false, inSight = true;
  // what lies behind the picture, seen only while the first one is made: the fish of the app on the ground of its side
  const FISH = 'M3 16C6.6 9.8 12 6.8 17.2 6.8C21.8 6.8 25 10.7 27 16C25 21.3 21.8 25.2 17.2 25.2C12 25.2 6.6 22.2 3 16Z', TAIL = 'M22.4 16L29.2 9.6C30.1 11.8 30.1 20.2 29.2 22.4Z';
  // The first picture, and that of another thing, comes like the one of a camera that has just been switched on: soft at first and sharp in three steps (it is really drawn with fewer points,
  // so it costs less, not more), with fine lines that run out, the corners of a finder and a counter that go again. No word on it: a real live camera is something else.
  let finder = null, lit = -1e9, turned = false; const FOCUS = [[150, .09], [320, .2], [520, .42]], focus = () => { const t = performance.now() - lit, f = FOCUS.find(f => t < f[0]); return f && want.still == null ? f[1] : 1; };
  function arrive(host) {
    if (!host || want.still != null || helm.on) return;
    if (!finder) {
      finder = document.createElement('div'); finder.className = 'rl'; finder.setAttribute('aria-hidden', 'true');
      finder.innerHTML = `<style>.rl{position:absolute;inset:0;pointer-events:none;overflow:hidden;opacity:0;color:#fff;font:600 .75rem/1 ui-monospace,Menlo,monospace}.rl.go{animation:rl-all 2.6s linear both}
.rl i{position:absolute;inset:0;background:repeating-linear-gradient(rgba(255,255,255,.2) 0 1px,rgba(10,22,28,.2) 1px 3px);opacity:0}.rl.go i{animation:rl-i .8s ease-out both}
.rl b{position:absolute;left:0;right:0;top:0;height:28%;background:linear-gradient(transparent,rgba(255,255,255,.3),transparent);opacity:0}.rl.go b{animation:rl-b .85s ease-in-out both}
.rl u{position:absolute;width:1.15rem;height:1.15rem;border:0 solid #fff;opacity:.9}.rl u:nth-of-type(1){left:.9rem;top:.9rem;border-width:2px 0 0 2px}.rl u:nth-of-type(2){right:.9rem;top:.9rem;border-width:2px 2px 0 0}.rl u:nth-of-type(3){left:.9rem;bottom:.9rem;border-width:0 0 2px 2px}.rl u:nth-of-type(4){right:.9rem;bottom:.9rem;border-width:0 2px 2px 0}
.rl.go u{animation:rl-u .6s cubic-bezier(.2,.8,.2,1) both}.rl p{position:absolute;left:1.7rem;bottom:1.6rem;margin:0;display:flex;align-items:center;gap:.4rem;text-shadow:0 1px 3px rgba(0,0,0,.5)}.rl p::before{content:"";width:.55rem;height:.55rem;border-radius:50%;background:#FF4A3D}.rl.go p::before{animation:rl-p .35s ease-in-out infinite alternate}
@keyframes rl-all{0%{opacity:0}5%,72%{opacity:1}100%{opacity:0}}@keyframes rl-i{0%{opacity:1}30%{opacity:.75}100%{opacity:0}}@keyframes rl-b{0%{transform:translateY(-100%);opacity:1}100%{transform:translateY(400%);opacity:0}}@keyframes rl-u{from{transform:scale(1.7);opacity:0}}@keyframes rl-p{from{opacity:1}to{opacity:.25}}</style><i></i><b></b><u></u><u></u><u></u><u></u><p><span></span></p>`;
    }
    if (finder.parentNode !== host) host.append(finder); finder.classList.remove('go'); void finder.offsetWidth; finder.classList.add('go');
    const at = lit, face = finder.querySelector('span'), tick = () => { const t = max(0, performance.now() - at) / 1000; if (at !== lit || !finder.isConnected || t > 2.6) return; face.textContent = '00:0' + floor(t) + ':' + String(floor(t % 1 * 25)).padStart(2, '0'); setTimeout(tick, 80); }; tick();
  }
  function behind(host, w) {
    if (!card) {
      card = document.createElement('div'); card.setAttribute('aria-hidden', 'true');
      card.innerHTML = `<svg viewBox="0 0 32 32" style="display:block;width:5.5rem;height:5.5rem"><path d="${TAIL}" fill="#FF8E37"/><path d="${FISH}" fill="#FF8E37"/><circle cx="9.6" cy="14.2" r="1.7"/></svg>`;
    }
    if (card.parentNode !== host && w.still == null) card.firstChild.animate([{opacity: 0, transform: 'scale(.88)'}, {opacity: 1, transform: 'none'}], {duration: 550, delay: 120, easing: 'cubic-bezier(.2,.7,.2,1)', fill: 'backwards'});      // (it comes softly)
    card.style.cssText = `position:absolute;inset:0;display:grid;place-content:center;background:${w.sport === 'ski' ? '#26365C' : '#18343F'}`; card.querySelector('circle').setAttribute('fill', w.sport === 'ski' ? '#26365C' : '#18343F'); if (card.parentNode !== host) host.prepend(card);
  }
  const advance = dt => { dt = min(dt, .05); W.dt = 0; if (dt < 1e-4) return; if (hand.speed != null) { dt *= hand.speed; W.S.slow = 0; } if (dt < 1e-5) return; const S = W.S, slow = S.slow > 0; rate = mix(rate, slow ? S.slowTo || .27 : 1, near(dt, slow ? 13 : 5)); if (slow) S.slow -= dt; const n = max(1, Math.round(dt / STEP)), h = dt * rate / n; for (let i = 0; i < n; i++) W.step(h); W.dt = dt * rate; };
  /* Nobody looks at it for long without touching anything: after NAP seconds the ride runs out in slow motion and stands, with a mark to set it going again, and until then nothing is worked out or drawn
     (a picture a sixtieth of a second is what costs a battery most in all of the app). `api.calm`, which the app sets on a hot phone: thirty pictures a second (a browser that only gives thirty is left alone) */
  const NAP = 100; let touched = 0, asleep = false, play = null; const wake = () => { touched = performance.now(); if (!asleep) return; asleep = false; if (play) { play.style.opacity = 0; } if (W && !raf) { last = 0; raf = requestAnimationFrame(frame); } };
  function sleep() {
    cancelAnimationFrame(raf); raf = 0; asleep = true; if (!play) { play = document.createElement('div'); play.setAttribute('aria-hidden', 'true'); play.style.cssText = 'position:absolute;inset:0;display:grid;place-content:center;pointer-events:none;opacity:0;transition:opacity .5s ease'; play.innerHTML = '<svg viewBox="0 0 64 64" style="display:block;width:4rem;height:4rem"><circle cx="32" cy="32" r="30" fill="rgba(255,255,255,.86)"/><path d="M26 20.5L45.5 32L26 43.5Z" fill="#14323D" stroke="#14323D" stroke-width="2" stroke-linejoin="round"/></svg>'; }
    if (play.parentNode !== cv.parentNode) cv.parentNode.append(play); play.offsetWidth; play.style.opacity = 1;
  }
  function frame(now) {
    raf = requestAnimationFrame(frame); if (api.calm && now - last < 24) return; const dt = last ? (now - last) / 1000 : 0; last = now; if (!cv.clientWidth || document.hidden || !inSight || !ready()) return; size();
    if (!over.held) { over.ty *= 1 - near(dt, 1.8); over.tt *= 1 - near(dt, 1.8); } over.yaw = mix(over.yaw, over.ty, near(dt, 9)); over.tilt = mix(over.tilt, over.tt, near(dt, 9));
    if (W.S.over) { freeze(); W.S.over = 0; if (want.next) { build(want); lit = performance.now(); turned = true; } else W.begin(); if (!ready()) return; }
    if (!api.calm) pace(dt); const idle = helm.on ? 0 : clamp((now - touched) / 1000 - NAP, 0, 1.6) / 1.6; if (idle >= 1) return sleep();
    if (helm.on) { lean(dt); touched = now; const d = helm.finger != null || helm.keys ? 99 : helm.tilt - helm.was; if (abs(d) > 3) { helm.moved = now; helm.was = helm.tilt; } if (!helm.moved) helm.moved = now; if (api.say && now - helm.told > 200) { helm.told = now; const S = W.S; api.say({m: max(0, (W.snow ? S.mode === 'down' ? S.cd : W.R.d : W.R.x) - S.from), down: S.mode === 'down', how: S.hit || null, gates: S.gates || 0, turns: S.airs ? S.spun || 0 : 0, flip: !!S.flipped, turbo: !!S.turbo, power: S.power || 0, air: !!S.fly, flew: S.airs ? S.flew : 0, airs: S.airs || 0, left: (now - helm.moved) / 1000}); } } advance(dt * (1 - idle) ** 2); W.draw(); if (!W.snow && !bodies['suit on']) grown('suit', false, 4); if (!shown) { shown = true; if (turned) { turned = false; lit = performance.now(); arrive(cv.parentNode); } cv.style.opacity = 1; still.style.transition = 'opacity .4s ease'; still.style.opacity = 0; }
  }
  // from one ride to the next: the last picture stays, as a still over the stage, until the new ride has drawn its first, and goes out over it. What lies behind the stage is never seen
  function freeze() {
    if (!shown) return; const o = +getComputedStyle(still).opacity, c = still.getContext('2d'); W.dt = 0; W.draw();
    if (o < .01 || still.width !== cv.width || still.height !== cv.height) { still.width = cv.width; still.height = cv.height; c.globalAlpha = 1; } else c.globalAlpha = 1 - o;      // (one that is still going out is kept as it stands)
    c.drawImage(cv, 0, 0); still.style.transition = 'none'; still.style.opacity = 1; still.offsetWidth; shown = false;
  }
  function build(w) { w.next = false; Object.assign(helm, {at: 0, v: 0, zero: null, told: 0, moved: 0}); touched = performance.now(); sight = null; W = w.sport === 'ski' ? snow(w.name) : sea(w.name); W.name = w.name; if (!W.draw) W.draw = seaDraw; helm.on = !!w.play; W.set(w.facts, w.play ? null : w.trouble, true, w.cause); W.begin(); rate = 1; }
  function make() {
    cv = document.createElement('canvas'); cv.style.cssText = 'display:block;position:relative;margin:-1px;width:calc(100% + 2px);height:calc(100% + 2px);opacity:0;transition:opacity .45s ease;touch-action:pan-y;cursor:grab'; cv.setAttribute('aria-hidden', 'true');
    still = document.createElement('canvas'); still.style.cssText = 'display:block;position:absolute;left:-1px;top:-1px;width:calc(100% + 2px);height:calc(100% + 2px);opacity:0;pointer-events:none'; still.setAttribute('aria-hidden', 'true');
    gl = cv.getContext('webgl2', {antialias: false, depth: false, alpha: false, powerPreference: 'high-performance', preserveDrawingBuffer: false}); if (!gl) { cv = null; return false; }
    slow = gl.getExtension('KHR_parallel_shader_compile'); cv.addEventListener('webglcontextlost', e => {      // the phone has taken the chip's memory back: everything made there is gone, and it is made again, in the same place, if anybody was looking
      if (e.target !== cv) return; const host = cv.parentNode, order = want; cancelAnimationFrame(raf); raf = 0; cv.remove(); still.remove(); shown = asleep = false; castT = castF = null; if (host && order) setTimeout(() => { if (!cv) open(host, order); }, 400);
      gl = cv = W = hill = tiles = crag = lens = desk = null; for (const o of [bodies, warmed]) for (const k in o) delete o[k]; }); drops = Drops(MAX, .5); clots = Drops(700, 1.3); mists = Drops(1400, 1.5); surge = Drops(760, 1.3); setup(); listen(); if (window.IntersectionObserver) new IntersectionObserver(all => { inSight = all[all.length - 1].isIntersecting; }).observe(cv); return true;
  }
  function open(host, w) {
    if (!cv && !make()) return false; wake(); behind(host, w); const here = cv.parentNode === host; want = {...w}; if (!here) { cv.style.opacity = 0; still.style.transition = 'none'; still.style.opacity = 0; host.append(cv, still); W = null; lit = performance.now(); turned = true; }
    if (w.still != null) {      // one picture of that moment, once the programs are there (with `now` they are waited for)
      cancelAnimationFrame(raf); raf = 0; const mine = want; build(want); const look = () => { if (want !== mine || !W || !cv) return; if (!ready(w.now)) return setTimeout(look, 5); size(); const off = w.trouble === 'wild' && !w.now; for (let i = 0; i < (off ? 900 : w.still * 120); i++) { if (off && W.S.mode === 'down' && W.S.t - W.S.fell > .22) break; W.step(STEP); if (i % 2) W.pose(STEP * 2); if (W.S.over) { W.S.over = 0; W.begin(); } } W.dt = 0; W.draw(); cv.style.opacity = 1; }; look(); return true; }
    if (!W) { build(want); shown = false; } else { want.next = true; W.S.over = 1; }      // (always a new ride, for another day too: a sea that is led from one day's waves to the next runs forwards and backwards on the way)
    ease.skip = 45; ease.n = ease.sum = ease.late = 0;      // (a ride that has just been put together says nothing about the next minute)
    if (!raf) { last = 0; raf = requestAnimationFrame(frame); } return true;
  }
  // made ready before anybody asks: the programs, then one small picture, because the chip only finishes them when they are used
  const warmed = {};
  function warm(w) {
    if (warmed[w.sport] || raf || !cv && !make()) return; warmed[w.sport] = true; build(want = {...w}); const mine = W, look = () => { if (W !== mine || raf || !gl) return; if (!ready()) return setTimeout(look, 5); cv.width = cv.height = pw = ph = 48; W.step(STEP); W.draw(); W = null; }; look();
  }
  function close() { cancelAnimationFrame(raf); raf = 0; W = null; if (cv) { cv.remove(); still.remove(); } if (card) card.remove(); if (finder) finder.remove(); if (play) { play.remove(); play.style.opacity = 0; } asleep = false; }      // (the canvas and its programs are kept: the next time it is there at once)
  function listen() {      // a hand turns the view a little; it comes back by itself
    let x0 = 0, y0 = 0, a = 0, b = 0; cv.addEventListener('pointerdown', e => { wake(); if (helm.on) { x0 = e.clientX; helm.finger = 0; cv.setPointerCapture(e.pointerId); return; } over.held = true; x0 = e.clientX; y0 = e.clientY; a = over.ty; b = over.tt; cv.setPointerCapture(e.pointerId); }); cv.addEventListener('pointermove', e => { if (helm.finger != null) helm.finger = clamp((e.clientX - x0) / 80, -1, 1); if (!over.held) return; over.ty = clamp(a - (e.clientX - x0) * .005, -.4, .34); over.tt = clamp(b + (e.clientY - y0) * .003, -.05, .24); }); for (const k of ['pointerup', 'pointercancel']) cv.addEventListener(k, () => { over.held = false; helm.finger = null; });
    const key = {ArrowLeft: -1, ArrowRight: 1}; addEventListener('keydown', e => { if (helm.on && key[e.key]) { helm.keys = key[e.key]; e.preventDefault(); } }); addEventListener('keyup', e => { if (key[e.key] === helm.keys) helm.keys = 0; });
  }
  const can = () => !!cv || make();
  // whether there is something to ride on such a day: a slope always, a board once the wave is there
  const rides = w => w.sport === 'ski' || !(BOARDS[w.name] || {}).paddle && ((w.facts || {}).size || 0) >= .5, steer = deg => { if (helm.zero == null) helm.zero = clamp(deg, -10, 10); helm.tilt = deg; };
  const api = {can, warm, open, close, ease, rides, steer, say: null, calm: false, wake, helm, SEA, tune: TUNE, hand, falls: {surf: WET, ski: WHITE}, get world() { return W; }}; return api;
})();
