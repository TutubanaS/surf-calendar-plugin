/* The stage beside "What to take": a board or a pair of skis on the day it was made for, or on the day at hand.
   Nothing here is a film. The surf side is a wave that stands still while its water runs through it, as a surfer sees it, and
   the board on it is moved by its weight, the slope under it, the water's drag and the grip of its rail; what throws a rider
   off is the wind's chop, the size or too little push, by the numbers gear.js ranks the board on. The ski side is a slope
   that runs towards the eye, with snow as deep and as firm as the day's. Drawn with WebGL2; loaded when a row is first opened.

     RIDE.can()                              whether this browser can draw it
     RIDE.open(element, {sport, name, facts, trouble, cause, still, words})     show it in there, or change what is shown (still: only the picture after so many seconds)
     RIDE.warm({sport, name, facts})         make everything ready for the first ride, out of sight
     RIDE.close()                            stop, and leave the element
   facts: the numbers of gear.js (size, period, onshore, cross, offshore / fresh, depth, temp, gust, rain)
   trouble: what goes wrong, null for nothing: 'weak' (the wave leaves it behind), 'wild' (it throws the rider off), 'empty' (nobody out)
   words: {rewind: what the fish says while a ride is wound back to its start}, English without it
   cause: the numbers behind it with a sign for too much or too little ('onshore+', 'depth-'): the fall is one of those that belong to them (WET, WHITE) */
window.RIDE = (() => {
  const {sin, cos, sqrt, abs, min, max, exp, PI, atan2, asin, floor, random, hypot} = Math, G = 9.81;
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
     snap: how sudden its turns are; pump: how much it has to be worked for speed ---- */
  const BOARDS = {
    'Gun': {l: 2.9, w: .47, t: .075, tail: 'pin', nose: .5, rock: .2, turn: 1.3, foot: -.62, line: .22, beat: 6.4, slip: .03, keep: .5, paint: ['#F4EBDB', '#E5522C', '#16323D'], fins: 3},
    'Step-up': {l: 2.06, w: .47, t: .063, tail: 'pin', nose: .5, rock: .17, turn: 2.2, foot: -.62, line: .34, beat: 4.6, slip: .05, keep: .6, snap: .12, pump: .3, paint: ['#F3EFE6', '#2F6FB0', '#FF7A2B'], fins: 3},
    'Shortboard': {l: 1.85, w: .48, t: .06, tail: 'squash', nose: .5, rock: .15, turn: 3.3, foot: -.62, line: .5, beat: 2.9, slip: .1, keep: .5, snap: .3, pump: 1, paint: ['#F6F1E7', '#FF7A2B', '#14606A'], fins: 3},
    'Fish': {l: 1.73, w: .55, t: .064, tail: 'swallow', nose: .74, rock: .09, turn: 2.6, foot: -.56, line: .42, beat: 3.5, slip: .34, loose: 1, keep: 1.5, pump: .15, paint: ['#F2C14B', '#14606A', '#F6F1E7'], fins: 2},
    'Groveller': {l: 1.75, w: .54, t: .066, tail: 'squash', nose: .78, rock: .09, turn: 3, foot: -.57, line: .42, beat: 3, slip: .17, loose: .4, keep: 1.7, snap: .12, pump: .3, paint: ['#EDF3EC', '#5FB3A1', '#FF7A2B'], fins: 3},
    'Longboard': {l: 2.78, w: .58, t: .078, tail: 'round', nose: .9, rock: .1, turn: 1, foot: -.72, line: .12, beat: 7.5, walk: 1, slip: .02, keep: 1.5, paint: ['#E9C98D', '#B5532A', '#F6EBD3'], fins: 1},
    'Mid-length': {l: 2.26, w: .55, t: .07, tail: 'round', nose: .8, rock: .1, turn: 1.6, foot: -.62, line: .28, beat: 5, slip: .06, keep: 1.2, paint: ['#F6F1E7', '#1F8A86', '#F2C14B'], fins: 3},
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
vec3 sky(vec3 d){ float h = max(d.y, 0.); vec3 c = mix(uLow, uHigh, 1. - exp(-h * 6.5)); float s = max(dot(d, uSun), 0.); return c + uSunC * (pow(s, 6.) * .16 + pow(s, 60.) * .3) * (1. - uGrey * .8); }
vec3 tone(vec3 c){ c = max(mix(vec3(dot(c, vec3(.25, .6, .15))), c, 1.14), 0.) * 1.05; c = c / (1. + max(c - .75, 0.) * .55); return pow(max(c, 0.), vec3(1. / 2.2)); }`;
  /* The air: what is far takes the colour of the sky behind it, until sea and sky are one, and all of it glows where the sun stands. `air` is
     the sky with that glow, `haze` how much of it lies between the eye and a place: far, and `back` metres behind the wave or up the slope. */
  const AIR = `
vec3 air(vec3 d){ float h = max(d.y, 0.), low = exp(-h * 13.), s = max(dot(d, uSun), 0.), a = max(dot(normalize(d.xz + 1e-5), normalize(uSun.xz)), 0.); return sky(d) + uSunC * (low * (pow(a, 14.) * .12 + pow(a, 90.) * .1) + pow(s, 22.) * .13 + pow(s, 260.) * .7) * (1. - uGrey * .9); }
float haze(float far, float back, float thick){ return 1. - exp(-pow(max(far - 10., 0.) * .012 * thick + max(back, 0.) * .013 * thick, 1.35)); }
`;
  const HEAD = '#version 300 es\nprecision highp float; precision highp int;\n';
  const waves = (l, f) => l.map(([a, b, w, p, h]) => f(a, b, h, `p.x * ${a.toFixed(2)} + p.y * ${b.toFixed(2)} + uT * ${w.toFixed(2)} + ${p.toFixed(2)}`)).join(' + '), high = (a, b, h, q) => `${h.toFixed(2)} * sin(${q})`, steep = (a, b, h, q) => `vec2(${(a * h).toFixed(3)}, ${(b * h).toFixed(3)}) * cos(${q})`;
  // uM: how much the wind has broken the sea up (0 clean, 1 blown out); uRx, uCl: where the rider is, and how much of the wave is left whole there
  const WAVE = `
uniform sampler2D tW; uniform float uH, uHol, uPx, uLs, uT, uC, uA, uM, uL, uRx, uCl;
float part(float x){ float u = x / uLs, a = sin(u * 1.15 + uT * .32 + 1.) + .62 * sin(u * 2.35 - uT * .47), r = (x - uRx - .4) / (1.1 + .9 * uLs); return uM * smoothstep(.3, 1.15, a) * (1. - uCl * exp(-r * r)); }
float peel(float x){ float d = (x - uPx) / uLs, c = d > 0. ? .5 / (1. + .2 * d + .035 * d * d) : .5 - .8 * d; return c < 1.1 ? mix(c, 1.1, part(x)) : c; }
float tall(float x){ float d = max((x - uPx) / uLs - 1.5, 0.) * .13, k = .6 + .5 * uH; return (.45 + .55 / (1. + d * d)) * (1. + .04 * sin(x * .9 / k) + .022 * sin(x * 2.1 / k + 1.) + uM * (.1 * sin(x * 1.5 / k + uT * .5) + .06 * sin(x * 3.7 / k - uT * .8))); }
float chop(vec2 p){ return uA * (${waves(CHOP, high)}) + uL * (${waves(LUMP, high)}); }
vec2 chopD(vec2 p){ return uA * (${waves(CHOP, steep)}) + uL * (${waves(LUMP, steep)}); }
// the waves that come after this one
float next(vec2 p){ float g = mix(27., 13., uM), b = -7. * uH - p.y, y = 0.; for (int i = 1; i < 5; i++) { float n = float(i), d = b - g * n - (1.2 + 1.4 * uM) * sin(p.x * .075 + n * 2.3) - uM * sin(p.x * .31 + n); y += exp(-pow(d / (d > 0. ? 3.4 : 2.2), 2.)) * (.5 - .06 * n) * (.8 + (.12 + .2 * uM) * sin(p.x * (.09 + .05 * uM) + n * 1.9 + uT * .1)); } return y * smoothstep(.15, .5, uH); }
vec3 surf(float x, float s, float far){ vec4 t = texture(tW, vec2((s * ${NS - 1}. + .5) / ${NS}., (clamp(peel(x) / ${BMAX}, 0., 1.) * ${NB - 1}. + .5) / ${NB}.)); vec2 p = mix(t.zw, t.xy, uHol) * uH * tall(x); return vec3(x, p.y, p.x + far); }`;
  const VS_WATER = HEAD + NOISE + WAVE + `
layout(location = 0) in vec3 a; layout(location = 1) in float aArc; uniform mat4 uVP; uniform float uX, uShore;
out vec3 vP, vN, vQ; out vec2 vW; out float vB, vS, vR, vK;
void main(){
  float x = uX + a.x, s = a.y; vec3 p = surf(x, s, a.z);
  vec3 px = surf(x + .06, s, a.z) - surf(x - .06, s, a.z), ps = surf(x, min(1., s + .006), a.z) - surf(x, max(0., s - .006), a.z); bool lies = a.z != 0. || uH < .15; if (lies || dot(ps, ps) < 1e-9) ps = vec3(0, 0, -1); if (lies) px = vec3(1, 0, 0);
  vec3 n = normalize(cross(px, ps)); vW = vec2(x, aArc * uH - a.z); vB = peel(x); vS = s;
  vec2 q = vec2(vW.x, vW.y - uC * uT); float calm = 1. - smoothstep(8., 40., abs(a.z)), white = smoothstep(1.02, 1.3, vB) * smoothstep(.16, .3, s) * smoothstep(.95, .7, s); calm *= 1. - smoothstep(uShore - 4.5, uShore - .5, p.z);
  // where the lip has come down the water it hit is thrown up again: a white wall that keeps boiling, highest there and lower the further the wave has rolled on
  float k1 = 1. / (uH * .5 + .5), lump = .62 * fbm(vec2(x * 1.7 * k1, s * 9. - uT * 1.9)) + .38 * vn(vec2(x * 4.6 * k1, s * 24. - uT * 2.6)), hit = exp(-pow((vB - 1.24) / (vB < 1.24 ? .13 : .4), 2.)) * smoothstep(.2, .32, s) * smoothstep(.66, .5, s) * (.4 + .6 * uHol), boil = pow(.55 * vn(vec2(x * 1.5 * k1 + uT * .7, uT * 2.3)) + .45 * vn(vec2(x * 4.1 * k1, uT * 3.7 + s * 7.)), 1.2);
  vK = (lump - .44) * white + hit * (boil - .2) * .8;
  p += n * (chop(q) * calm + white * uH * .42 * (lump - .44)); p += vec3(0., 1., .35) * hit * boil * uH * .5;
  vR = 0.; if (a.z < 0.) { vec2 b = vec2(p.x, p.z); vR = next(b); n = normalize(vec3((next(b - vec2(.3, 0)) - next(b + vec2(.3, 0))) * uH / .6, 1., (next(b - vec2(0, .3)) - next(b + vec2(0, .3))) * uH / .6)); p.y += vR * uH; }
  vP = p; vN = n; vQ = normalize(ps); gl_Position = uVP * vec4(p, 1.);
}`;
  const FS_WATER = HEAD + NOISE + LIGHT + AIR + WAVE + `
in vec3 vP, vN, vQ; in vec2 vW; in float vB, vS, vR, vK; uniform vec3 uEye, uB0, uB1, uB2, uDeep, uMid, uThin; uniform float uWind, uGone, uDry, uLen, uNotch; uniform vec3 uO, uF, uB; uniform vec2 uHull[${HULL}]; uniform sampler2D tR, tF; out vec4 o;
float seg(vec3 p, vec3 a, vec3 b){ vec3 d = b - a; return length(p - a - d * clamp(dot(p - a, d) / dot(d, d), 0., 1.)); }
void main(){
  // the board opens the water: what would run over it is pressed aside (the collar is that water)
  if (uDry > 0.) { vec3 d = vP - uO; float t = .5 - dot(d, uF) / uLen; if (t > .01 && t < .985) { float k = t * ${HULL - 1}., w = abs(dot(d, cross(uF, uB))); vec2 e = mix(uHull[int(k)], uHull[min(int(k) + 1, ${HULL - 1})], fract(k)); float h = dot(d, uB) - e.y; if (w < e.x - .008 && h > -.03 && h < .3 * uDry && t < 1. - uNotch * clamp(1. - w / e.x / .62, 0., 1.)) discard; } }
  // and the lip comes apart as it falls: strings and holes, more of them the nearer it is to the water
  if (vB > .7 && vB < 1.12 && uH > .3) { float k = smoothstep(.74, 1.04, vB) * smoothstep(.085, .015, abs(vS - .572)); if (k > .02) { vec2 t = vec2(vW.x * .55 - uT * .1, (vS - .57) * 2.4 - uT * .55); if (texture(tF, t).b * .55 + texture(tF, t * 2.7 + .4).b * .45 < k * .62) discard; } }
  vec3 V = normalize(uEye - vP), Q = normalize(vQ), N = normalize(vN), X = normalize(cross(Q, N)); float far = length(uEye - vP), y = clamp(vP.y / max(uH, .3), 0., 1.2), fine = exp(-far * .035), behind = -vP.z - 1.6 * uH, thick = 1. + .5 * uM + .35 * uGrey, veil = haze(far, behind, thick);
  if (dot(N, V) < 0. && vB > .55) N = -N;
  vec2 q = vec2(vW.x, vW.y - uC * uT), g = chopD(q) * exp(-far * .02 - max(behind, 0.) * .03);
  // small ripples in three sizes that run through each other; on the face the water draws them out into long lines
  float wall = smoothstep(.17, .33, vS) * smoothstep(.68, .52, vS) * smoothstep(.12, .4, uH);
  vec4 r1 = texture(tR, q * .19 + uT * vec2(.013, .021)), r2 = texture(tR, mat2(.8, .6, -.6, .8) * q * .47 - uT * vec2(.031, .017)), r3 = texture(tR, mat2(.28, -.96, .96, .28) * q * 1.27 + uT * vec2(.05, -.06));
  float f0 = r1.b * .6 + r2.b * .4, rough = .5 + .75 * uWind + .5 * uM;
  g += ((r1.xy - .5) * .34 + (r2.xy - .5) * .32 + (r3.xy - .5) * .3 * fine) * rough * mix(1., .8, wall) * exp(-max(behind, 0.) * .022);
  vec4 l0 = texture(tR, vec2(q.x * .5, q.y * .06)), l9 = texture(tR, vec2(q.x * 1.3 + .3, q.y * .13)); g.x += ((l0.x - .5) * .32 + (l9.x - .5) * .3 * fine) * wall;      // (one scale of its own for the long lines: a scale that changes along the wave would tear the picture)
  vec3 n = normalize(N - X * g.x - Q * g.y);
  float up = clamp(N.y, 0., 1.), face = smoothstep(.12, .3, vS) * smoothstep(.66, .52, vS) * smoothstep(.12, .4, uH), high = smoothstep(.3, 1., y);
  float fres = .03 + .97 * pow(1. - max(dot(n, V), 0.), 4.4); vec3 R = reflect(-V, n); R.y = abs(R.y) + .22 * (1. - clamp(N.y, 0., 1.));
  // the light that comes through where the wave is thin
  float thin = face * high * (.45 + .55 * smoothstep(.2, .55, vB)) * (1. - .55 * uGrey) * (1. - .55 * uM) * smoothstep(.12, .5, uH);
  vec3 body = mix(uDeep, uMid, .25 + .6 * high * face + .15 * up); body = mix(body, uThin, thin * (.62 + .5 * (f0 - .45)));
  body *= 1. + ((f0 - .5) * .34 + (l0.b * .45 + l9.b * .55 - .5) * .46 * wall) * (.6 + .4 * fine);
  vec3 c = body * (.62 + .38 * max(dot(n, uSun), 0.)) + body * max(0., dot(n, V)) * .16;
  // the sun stands behind the wave: it shines through the crest, and through every small ridge on it
  float through = pow(max(dot(uSun, -V), 0.), 3.) * high * face * (1. - .8 * uGrey) * (1. - .6 * uM); c += uThin * uSunC * through * (.1 + .5 * pow(clamp(.5 - .5 * dot(uSun, n), 0., 1.), 3.) + .35 * max(r2.b * .5 + r1.b * .5 - .5, 0.));
  c = mix(c, air(R), fres * (.88 - .25 * uWind));
  float sp = max(dot(reflect(-uSun, n), V), 0.); c += uSunC * (pow(sp, 420.) * 7. + pow(sp, 60.) * .3 + pow(sp, 14.) * .05) * (1. - uGrey * .85);
  // the way of light on the sea under the sun: a sheen, and the glints of single ripples in it
  float way = pow(max(dot(normalize(-V.xz), normalize(uSun.xz)), 0.), 14.) * up * (1. - face) * (1. - uGrey * .92); vec4 r4 = texture(tR, mat2(.6, .8, -.8, .6) * q * 2.7 + uT * vec2(.13, -.09)), r5 = texture(tR, q * 5.1 - uT * vec2(.12, .21));
  vec3 m = normalize(N - X * (g.x + (r4.x - .5) * .5 + (r5.x - .5) * .42) - Q * (g.y + (r4.y - .5) * .5 + (r5.y - .5) * .42)); float gl = max(dot(reflect(-uSun, m), V), 0.); c += uSunC * (way * .1 + (pow(gl, 260.) * 3.2 + pow(gl, 40.) * .16) * (1. - uGrey * .92) * (.35 + .65 * fine));
  // foam: a net of bubbles that closes the more of it there is
  float live = smoothstep(.12, .4, uH), white = smoothstep(.96, 1.16, vB) * smoothstep(.13, .24, vS) * smoothstep(.9, .62, vS), lip = smoothstep(.62, .85, vB) * smoothstep(.09 + .09 * smoothstep(.78, 1.02, vB), .0, abs(vS - .575)) * (1. - smoothstep(1., 1.2, vB)) * (1. + .5 * smoothstep(.8, 1., vB));
  float crumb = (1. - uHol) * smoothstep(.4, .75, vB) * smoothstep(.42 - .2 * smoothstep(.5, 1.1, vB), .54, vS) * smoothstep(.72, .6, vS);
  float back = smoothstep(.8, 1.2, vB) * smoothstep(.55, .7, vS) * (1. - smoothstep(2., 11., vW.y - 9. * uH)), front = smoothstep(.75, 1.3, vB) * smoothstep(.3, .1, vS);
  float streak = face * (.24 + .5 * smoothstep(.3, .75, vB)) * smoothstep(.46, .8, vn(vec2(q.x * 1.3, q.y * .2)) * .75 + .25 * vn(q * 2.7));
  float caps = smoothstep(.45, 1., uWind) * smoothstep(.6, .85, fbm(q * vec2(.55, .8) + 3.)) * .8 * fine;
  // what the wind makes of it: a crest that crumbles all along, foam that runs down the face and lies about in front, and caps on every wave behind
  float torn = 0., spill = 0., old = 0., next_ = 0.;
  if (uM > .02) {
    if (vS > .46 && vS < .74) torn = uM * smoothstep(.46, .56, vS) * smoothstep(.74, .6, vS) * smoothstep(.36, .66, .6 * vn(vec2(q.x * .9, uT * .4)) + .4 * vn(q * 1.9 + uT * .5));
    if (vS > .17 && vS < .62) spill = uM * smoothstep(.17, .34, vS) * smoothstep(.62, .5, vS) * smoothstep(.5 - .1 * uM, .78, fbm(vec2(q.x * .85, q.y * .17 + 3.)) + .16 * high);
    if (face < .99 && fine > .02) old = uM * .62 * smoothstep(.5, .7, fbm(q * vec2(.33, .5) + 9.)) * (1. - face) * fine;
  }
  if (vR > .22) next_ = smoothstep(.22, .42, vR) * smoothstep(.62 - .34 * uM, .8 - .2 * uM, fbm(vec2(vP.x * .28, vP.z * .5 + uT * .2))) * (.15 + .85 * uM);
  float D = clamp(max(max(max(torn, spill * .8), max(old, next_)), max(max(white * 1.1, lip * (.5 + .4 * uHol)), max(max(crumb, back * .62), max(front * .55, streak * .62)))), 0., 1.1) * live + caps * (1. - .6 * uM);
  // the foam itself: a thick white sheet that opens into holes, then a net, then loose strings, the less of it there is
  vec2 fq = q * vec2(1., .62) / (.62 + .2 * uH); fq += (vec2(r2.b, r1.b) - .5) * .09;
  vec4 l1 = texture(tF, fq * .21), l2 = texture(tF, mat2(.8, -.6, .6, .8) * fq * .57 + .3); float froth = .46 * l1.r + .22 * l1.g + .32 * l2.r, bub = .5 * l1.b + .3 * l2.b + .2 * l2.a;
  float solid = smoothstep(.72, 1., D), open_ = 1.02 - D * .98, foam = smoothstep(open_, open_ + .1 + .22 * D, froth * .8 + .2 * l2.g) * smoothstep(.06, .4, D); foam = max(foam, solid * (.8 + .2 * bub));
  // where foam lies the water under it is full of air: milky and light, further out than the foam itself
  float milk = smoothstep(.08, .95, D) * (.55 + .45 * l1.b); c = mix(c, mix(uMid, uLow, .42) * (.62 + .3 * max(dot(N, uSun), 0.) + .12 * up), milk * .62 * (1. - .3 * uGrey));
  vec2 b = vec2(vW.x * 1.8, vS * 13. - uT * 2.2) / (.45 + .35 * uH); float puff = fbm(b), puff2 = fbm(b + vec2(.18, .3));
  float knob = bub - (.5 * texture(tF, fq * .21 + vec2(.006, .014)).b + .3 * texture(tF, mat2(.8, -.6, .6, .8) * (fq + vec2(.028, .066)) * .57 + .3).b + .2 * l2.a), lit = .8 + .28 * max(dot(N, normalize(uSun + vec3(0, .7, .5))), 0.) + knob * 1.7 * fine + (puff - puff2) * 2. * solid - .16 * (1. - l2.a) * fine;
  if (solid > .01) { vec2 u = fq * 1.31 + .7; vec4 l3 = texture(tF, u); lit += solid * (clamp(vK, -.3, .4) * .8 - .02 + (puff - .5) * .28 + ((l3.b - texture(tF, u + vec2(.02, .05)).b) * 1.5 + (l3.r - .5) * .2 - .22 * (1. - l1.a)) * fine); } lit = lit < .7 ? .7 + (lit - .7) * .34 : lit;
  c = mix(c, mix(uLow, vec3(1.), .66) * lit * mix(vec3(.62, .82, .9), vec3(1.), smoothstep(.5, 1., lit)) * (1. - .16 * uGrey), clamp(foam, 0., 1.) * (.45 + .55 * exp(-far * .012)) * (.8 + .2 * D));
  // the board and the rider keep the light off the water under them
  float sh = exp(-pow(seg(vP, uB0, uB1), 2.) * 14.) * .55 + exp(-pow(seg(vP, .5 * (uB0 + uB1), uB2), 2.) * 5.) * .24; c *= 1. - sh * (1. - uGone) * (1. - .5 * uGrey);
  c = mix(c, air(normalize(vec3(-V.x, .012, -V.z))), veil);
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
  const VS_FULL = HEAD + `out vec2 v; void main(){ vec2 p = vec2(gl_VertexID == 1 ? 3. : -1., gl_VertexID == 2 ? 3. : -1.); v = p; gl_Position = vec4(p, .99999, 1.); }`;
  const FS_SKY = HEAD + NOISE + LIGHT + AIR + `in vec2 v; uniform vec3 uF, uR, uU; uniform vec2 uTan; uniform float uT; out vec4 o;
void main(){ vec3 d = normalize(uF + uR * v.x * uTan.x + uU * v.y * uTan.y); vec3 c = air(d); float s = dot(d, uSun);
  c += uSunC * smoothstep(.99955, .99975, s) * 1.6 * (1. - uGrey);
  if (d.y > 0.) { vec2 p = d.xz / (d.y + .12) * 1.3 + uT * .012; float k = smoothstep(.5 - .22 * uGrey, .85 - .2 * uGrey, fbm(p * vec2(.6, 1.5))) * smoothstep(.0, .16, d.y); c = mix(c, mix(vec3(1.), uLow * .8, uGrey * .7) * (.96 + .1 * fbm(p * 3.)), k * .6); }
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
  if (k > 1.5) c = uC2; else if (uPaint == 1) { float w = t - .3 - .07 * sin(u * 2.6 + .7); c = mix(uC1, c, smoothstep(-aa, aa, w)); w = abs(w - .035) - .012; c = mix(uC2, c, smoothstep(-aa, aa, w)); if (k < .5) c = mix(c, mix(uC0, uC2, .55), (1. - smoothstep(.0, ax, abs(u) - .012)) * smoothstep(.3, .36, t));
    if (k < .5) { vec2 q = vec2(u * .62, (t - .5) * 3.6); float body = length(q * vec2(1., .55)) - .11, tail = max(abs(q.x) - (q.y - .16) * .75, abs(q.y - .24) - .07); c = mix(c, uC1, 1. - smoothstep(-.01, .01, min(body, tail))); }
    if (k < .5 && t > .8) c = mix(c, c * .62, smoothstep(.8, .81, t) * step(abs(u), .8) * (.6 + .4 * step(.5, fract(t * 90.)))); }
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
  const VS_DROP = HEAD + `layout(location = 0) in vec4 a; layout(location = 1) in float al; layout(location = 2) in vec3 go; uniform mat4 uVP; uniform float uPx1, uSh; uniform vec2 uHalf; out float vA, vR; out vec2 vD;
void main(){ vec4 c = uVP * vec4(a.xyz, 1.), b = uVP * vec4(a.xyz - go * uSh * step(a.w, .11), 1.); vec2 d = (c.xy / c.w - b.xy / b.w) * uHalf; float r = clamp(a.w * uPx1 / c.w, 1.7, 160.), l = min(length(d), 60.), z = min(r + l, 160.); d *= l / max(length(d), 1e-3); gl_Position = c; gl_Position.xy -= d * .5 / uHalf * c.w; gl_PointSize = z; vD = d / z; vR = r / z; vA = al * min(1., a.w * uPx1 / c.w / 1.7) * mix(1., .55, min(1., l / r * .1)); }`;
  const FS_DROP = HEAD + `in float vA, vR; in vec2 vD; uniform vec3 uC0; out vec4 o; void main(){ vec2 p = vec2(gl_PointCoord.x - .5, .5 - gl_PointCoord.y); float l = dot(vD, vD), t = l > 1e-6 ? clamp(dot(p, vD) / l, -.5, .5) : 0., d = length(p - vD * t) * 2. / vR; float a = vA * smoothstep(1., .1, d / (l > 1e-6 ? .72 + .5 * t : 1.)) * (l > 1e-6 ? .75 + .5 * t : 1.); o = vec4(uC0 * a, a); }`;
  // mist: what is left of the spray when the drops have fallen. A soft, uneven cloud that opens and goes; it hangs a little before the place it belongs to, so that the water does not cut it off
  const VS_MIST = HEAD + `layout(location = 0) in vec4 a; layout(location = 1) in float al; layout(location = 3) in vec2 e; uniform mat4 uVP; uniform vec3 uEye; uniform float uPx1; out vec3 v;
void main(){ vec4 c = uVP * vec4(a.xyz, 1.), b = uVP * vec4(a.xyz + normalize(uEye - a.xyz) * a.w * .8, 1.); gl_Position = vec4(c.xy / c.w * b.w, b.z, b.w); gl_PointSize = clamp(2. * a.w * uPx1 / c.w, 2., 500.); v = vec3(al, e); }`;
  const FS_MIST = HEAD + `in vec3 v; uniform sampler2D tF; uniform vec3 uC0, uC1; uniform vec2 uS; out vec4 o; void main(){ vec2 p = (vec2(gl_PointCoord.x, 1. - gl_PointCoord.y) - .5) * 2.; float l = length(p); if (l > 1.) discard; float t = v.z * 6.283 + v.y * .5, n; vec2 q = mat2(cos(t), sin(t), -sin(t), cos(t)) * p; n = texture(tF, q * .16 + v.z * vec2(3.7, 1.9)).b * .6 + texture(tF, q * .41 + v.z * vec2(7.3, 5.1)).b * .4;
  float a = v.x * smoothstep(1., .1, l) * smoothstep(.3 + .2 * v.y, .85, n + .4 * (1. - l)); o = vec4(mix(uC1, uC0, clamp(.55 + .45 * dot(p, uS) + (n - .5) * .7, 0., 1.)) * a, a); }`;
  // the light in the air between the eye and all of it: a glow from where the sun stands, long rays in it, and the edge of the picture a little quieter
  const FS_VEIL = HEAD + NOISE + LIGHT + `in vec2 v; uniform vec3 uF, uR, uU; uniform vec2 uTan; uniform float uT, uVeil; out vec4 o; void main(){ vec3 d = normalize(uF + uR * v.x * uTan.x + uU * v.y * uTan.y), x = normalize(cross(uSun, vec3(0, 1, 0))), y = cross(x, uSun); float s = max(dot(d, uSun), 0.), a = atan(dot(d, x), dot(d, y)), ray = vn(vec2(a * 7. + 40., uT * .09)) * .6 + vn(vec2(a * 19. + 80., uT * .13 + 5.)) * .4;
  float g = (pow(s, 7.) * .13 + pow(s, 18.) * .24 * smoothstep(.25, .8, ray)) * (1. - uGrey * .9) * uVeil, e = smoothstep(.5, 1.7, v.x * v.x * .75 + v.y * v.y * .7) * .2; o = vec4(mix(vec3(1.), uSunC / max(uSunC.x, .01), .7) * g, g * .55 + e); }`;
  // torn water: lumps that are thick and white when they are thrown, are drawn out along their way and come apart as they get older. uS: where the sun stands in the picture
  const VS_CLOT = HEAD + `layout(location = 0) in vec4 a; layout(location = 1) in float al; layout(location = 2) in vec3 go; layout(location = 3) in vec2 e; uniform mat4 uVP; uniform float uPx1; uniform vec2 uHalf; out vec4 v; out vec2 vD; out float vR;
void main(){ vec4 c = uVP * vec4(a.xyz, 1.), b = uVP * vec4(a.xyz - go * .05, 1.); vec2 d = (c.xy / c.w - b.xy / b.w) * uHalf; float r = clamp(a.w * uPx1 / c.w, 2., 200.), m = length(d), l = min(m, r * 1.3), z = min(r + l, 256.); vD = m > .01 ? d / m : vec2(1, 0); vR = r / (r + l); gl_Position = c; gl_PointSize = z; v = vec4(al, e, r); }`;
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
  const FS_WAKE = HEAD + NOISE + LIGHT + `in vec4 v, vN; in vec3 vP; uniform vec3 uC0, uEye, uDeep, uMid; out vec4 o; void main(){ float r = fbm(vec2(v.x * 1.7 + 4., v.y * 1.5)), r2 = fbm(vec2(v.x * 6.5 + r * 2., v.y * 6. + r * 3.)), x = abs(v.x) + (r - .5) * .55, mid = exp(-x * x * 7.) * smoothstep(.62, .0, v.w), line = exp(-pow((x - .5) * 5., 2.)) * (.3 + 1.1 * r), much = v.z * max(mid * 1.15, line * (.95 - .6 * v.w)) * smoothstep(1., .62, abs(v.x));
  vec2 q = vec2(v.x * 3.1, v.y * 3.) + (vec2(r, r2) - .5) * 2.4; float lace = 1. - smoothstep(much * .42, much * .42 + .24, web(q * 1.9)), churn = smoothstep(.74 - .62 * much, 1. - .5 * much, r2 * .8 + .4 * r), f = clamp(max(lace * .5 * smoothstep(.1, .5, v.w), churn), 0., 1.) * smoothstep(.03, .4, much);
  vec3 V = normalize(uEye - vP), n = normalize(vN.xyz + vec3(r2 - .5, 0., r - .5) * .35 * vN.w); vec3 R = reflect(-V, n); R.y = abs(R.y); float fr = .03 + .97 * pow(1. - max(dot(n, V), 0.), 5.); vec3 c = mix(uDeep, uMid, .45 + .4 * n.y) * (.55 + .55 * max(dot(n, uSun), 0.)); c = mix(c, sky(R), fr * .8) + uSunC * pow(max(dot(R, uSun), 0.), 40.) * .35 * (1. - uGrey); float w = vN.w * smoothstep(1., .55, abs(v.x)) * .8;
  c = tone(c) * w; o = vec4(mix(c, uC0 * (.86 + .14 * r2 * 2.), f * .95), max(w, 0.) * (1. - f * .95) + f * .95); }`;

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
    const v = [], idx = []; rows.forEach(([s, far]) => xs.forEach(x => v.push(x, s, far, ARC[Math.round(s * (NS - 1))]))); const W = xs.length;
    for (let j = 0; j < rows.length - 1; j++) for (let i = 0; i < W - 1; i++) { const q = j * W + i; idx.push(q, q + 1, q + W, q + 1, q + W + 1, q + W); } return {v: new Float32Array(v), i: new Uint32Array(idx)};
  }
  const view = (eye, at, tan, asp) => { const f = norm(sub(at, eye)), r = norm(cross(f, [0, 1, 0])), u = cross(r, f), n = .15, z = 700, A = -(z + n) / (z - n), B = -2 * z * n / (z - n), sx = 1 / (tan * asp), sy = 1 / tan, row = [[r, sx], [u, sy]].map(([v, k]) => [v[0] * k, v[1] * k, v[2] * k, -dot(v, eye) * k]), w = [f[0], f[1], f[2], -dot(f, eye)], d = [-A * f[0], -A * f[1], -A * f[2], A * dot(f, eye) + B];
    const m = new Float32Array(16); for (let c = 0; c < 4; c++) { m[c * 4] = row[0][c]; m[c * 4 + 1] = row[1][c]; m[c * 4 + 2] = d[c]; m[c * 4 + 3] = w[c]; } return {m, f, r, u}; };

  /* ---- a person: where the joints want to be, and the bones between them ---- */
  const J = ['head', 'neck', 'chest', 'hip', 'shF', 'shB', 'elF', 'elB', 'haF', 'haB', 'hiF', 'hiB', 'knF', 'knB', 'anF', 'anB', 'toF', 'toB'];
  const BONES = [['chest', 'hip', .135, .118, 0], ['shF', 'shB', .085, .085, 0], ['hiF', 'hiB', .098, .098, 0], ['chest', 'neck', .095, .06, 0], ['neck', 'head', .055, .055, 1], ['shF', 'elF', .058, .046, 3], ['shB', 'elB', .058, .046, 3], ['elF', 'haF', .045, .033, 3], ['elB', 'haB', .045, .033, 3], ['hiF', 'knF', .088, .062, 0], ['hiB', 'knB', .088, .062, 0], ['knF', 'anF', .06, .042, 0], ['knB', 'anB', .06, .042, 0], ['anF', 'toF', .042, .034, 2], ['anB', 'toB', .042, .034, 2]];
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
  function arm(S, j, s, out, ch, T, how, hz, dt) {
    const [el, ha] = reach(j['sh' + s], out, ch, T, how), h = swing(S, 'ha' + s, ha, hz, .85, dt), v = S.soft['ha' + s].v || [0, 0, 0], go = sub(v, j.go || v), e = swing(S, 'el' + s, el, hz * 1.4, .9, dt); hold(j, s, h, add(add(e, T, -.05), ch, -.05));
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
    const {U, f, right, B, ab, af, tau} = o, way = a => add(mul(right, cos(a)), f, sin(a)), side = a => add(mul(f, cos(a)), right, -sin(a)), cr = clamp(spring(S, 'cr', o.cr, 2.1, .6, dt), .02, .98), press = o.press || 0;
    const ah = o.open - .2 * tau, as = ah + .32 - .42 * tau, ch = way(as), low = way(ah), front = norm(add(low, ch)), flex = (20 + 32 * cr + 9 * max(0, tau) - 22 * press * cr) * DEG * (o.flex == null ? 1 : o.flex), ahead = (.1 + .1 * cr) * (1 - .5 * press), bow = (d, a) => add(mul(U, cos(a)), d, sin(a));
    // hips behind the heels' line as far as the chest is over the toes; the back is round, not a plank
    const mid = lerp(ab, af, .47 + (o.trim || 0)); j.hip = add(add(add(mid, U, mix(.705, .33, cr)), low, .035 - (.05 + .2 * cr) * (1 - 1.3 * press)), [0, 1, 0], o.soak || 0);
    const T = norm(add(add(bow(front, flex * .82), f, ahead), [0, 1, 0], .5 * press)); j.seat = norm(bow(low, flex * .45)); j.rib = norm(add(bow(ch, flex * 1.16), f, ahead * 1.2)); j.chest = add(j.hip, T, L.back);
    j.look = norm(add(add(add(f, ch, .3), right, .55 * tau), U, -.1 - .22 * tau)); return {ch, low, ah, as, out: norm(add(side(as), U, -.1 - .16 * tau)), wide: side(ah), cr};
  }
  // what follows from hips and chest: shoulders, neck, head and the tops of the legs
  function frameOf(S, j, o, dt) {
    const x = j.side = square(o.out, j.rib), z = cross(x, j.rib), sh = m => add(add(add(j.chest, j.rib, L.up), x, m * L.across), z, -.006); j.s0F = j.shF = sh(1); j.s0B = j.shB = sh(-1); const w = square(o.wide, j.seat); j.hiF = add(j.hip, w, L.hips); j.hiB = add(j.hip, w, -L.hips);
    j.look = norm(swing(S, 'look', j.look, 2.4, .8, dt)); const up = o.head || o.U; j.neck = add(j.chest, j.rib, L.neck); j.head = add(j.neck, norm(add(add(up, j.rib, .55), j.look, .3)), L.head);
  }
  const foot = (j, s, an, toe, sole, pole, up = 1) => { pole = add(pole, sole, 1.6 * up * step3(.4, .95, dot(norm(sub(an, j['hi' + s])), norm(pole))));      // (a leg stretched out the way its toes point has its knee up: without that the knee has no side to go to, and flips)
    j['an' + s] = an; j['kn' + s] = knee(j['hi' + s], an, L.thigh, L.shin, pole); j['to' + s] = add(add(an, toe, .138), sole, -.0992); };

  /* ---- the stage itself ---- */
  let gl = null, cv = null, P = {}, M = {}, want = null, raf = 0, last = 0, W = null, tex = null, drops = null, clots = null, mists = null; const over = {yaw: 0, tilt: 0, ty: 0, tt: 0}, STEP = 1 / 120; let rate = 1;      // rate: how fast the time runs, under one in slow motion
  // the chip's programs are made while the page goes on: asking after one that is not ready would hold everything still
  let slow = null; const program = (vs, fs) => { const p = gl.createProgram(), parts = [[gl.VERTEX_SHADER, vs], [gl.FRAGMENT_SHADER, fs]].map(([t, x]) => { const h = gl.createShader(t); gl.shaderSource(h, x); gl.compileShader(h); gl.attachShader(p, h); return h; }); gl.linkProgram(p); return {p, parts, u: null}; };
  const made = (q, now) => { if (q.u) return true; if (!now && slow && !gl.getProgramParameter(q.p, slow.COMPLETION_STATUS_KHR)) return false; if (!gl.getProgramParameter(q.p, gl.LINK_STATUS)) { if (gl.isContextLost()) return false; throw Error(q.parts.map(h => gl.getShaderInfoLog(h)).join(' ') + gl.getProgramInfoLog(q.p)); }
    q.u = {}; const n = gl.getProgramParameter(q.p, gl.ACTIVE_UNIFORMS); for (let i = 0; i < n; i++) { const a = gl.getActiveUniform(q.p, i); q.u[a.name.replace('[0]', '')] = [gl.getUniformLocation(q.p, a.name), a.type]; } return true; };
  const ready = now => { const there = grown(W && (W.snow || W.S.mode === 'empty') ? 'coat' : 'suit', now); return Object.values(W && W.snow ? {...P, ...hill.progs} : P).every(q => made(q, now)) && there && (!W || !W.snow || range(now)); };
  const use = (p, vals) => { gl.useProgram(p.p); for (const k in vals) { const q = p.u[k]; if (!q) continue; const v = vals[k]; switch (q[1]) { case gl.FLOAT: gl.uniform1f(q[0], v); break; case gl.FLOAT_VEC2: gl.uniform2fv(q[0], v); break; case gl.FLOAT_VEC3: gl.uniform3fv(q[0], v); break; case gl.FLOAT_VEC4: gl.uniform4fv(q[0], v); break; case gl.FLOAT_MAT4: gl.uniformMatrix4fv(q[0], false, v); break; default: gl.uniform1i(q[0], v); } } };
  const mesh = (m, parts) => { const a = gl.createVertexArray(); gl.bindVertexArray(a); const b = gl.createBuffer(); gl.bindBuffer(gl.ARRAY_BUFFER, b); gl.bufferData(gl.ARRAY_BUFFER, m.v, gl.STATIC_DRAW); const st = parts.reduce((x, y) => x + y, 0) * 4; let o = 0; parts.forEach((n, i) => { gl.enableVertexAttribArray(i); gl.vertexAttribPointer(i, n, gl.FLOAT, false, st, o); o += n * 4; }); const e = gl.createBuffer(); gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, e); gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, m.i, gl.STATIC_DRAW); gl.bindVertexArray(null); return {a, n: m.i.length, t: m.i.BYTES_PER_ELEMENT === 4 ? gl.UNSIGNED_INT : gl.UNSIGNED_SHORT}; };
  const flow = parts => { const a = gl.createVertexArray(), b = gl.createBuffer(); gl.bindVertexArray(a); gl.bindBuffer(gl.ARRAY_BUFFER, b); const st = parts.reduce((x, y) => x + y, 0) * 4; let o = 0; parts.forEach((n, i) => { gl.enableVertexAttribArray(i); gl.vertexAttribPointer(i, n, gl.FLOAT, false, st, o); o += n * 4; }); gl.bindVertexArray(null); return {a, b}; };
  const draw = m => { gl.bindVertexArray(m.a); gl.drawElements(gl.TRIANGLES, m.n, m.t, 0); };

  // what flies: drops, foam, snow. Each has a place, a speed, a size, how long it lives and how much of it is seen
  const MAX = 2600;
  function Drops(MAX, grow) { const d = new Float32Array(MAX * 10), out = new Float32Array(MAX * 10); let n = 0;
    return {add(p, v, size, life, ink) { const o = n++ % MAX * 10; d.set([p[0], p[1], p[2], v[0], v[1], v[2], size, life, life, ink], o); },
      step(dt, wind, drag, fall, low) { for (let i = 0; i < MAX; i++) { const o = i * 10; if (d[o + 7] <= 0) continue; d[o + 7] -= dt; const s = clamp(.05 / d[o + 6], .15, 4) * drag, k = near(dt, s); for (let c = 0; c < 3; c++) d[o + 3 + c] += (wind[c] - d[o + 3 + c]) * k; d[o + 4] -= G * fall * dt * (d[o + 6] > .2 ? .35 : 1); d[o] += d[o + 3] * dt; d[o + 1] += d[o + 4] * dt; d[o + 2] += d[o + 5] * dt; if (fall && low != null && d[o + 1] < low) d[o + 7] = 0; } },
      list(ground) { let k = 0; for (let i = 0; i < MAX; i++) { const o = i * 10; if (d[o + 7] <= 0) continue; if (ground && d[o + 4] < 0 && d[o + 1] < ground - .1) { d[o + 7] = 0; continue; } const t = d[o + 7] / d[o + 8]; out.set([d[o], d[o + 1], d[o + 2], d[o + 6] * (1 + grow * (1 - t)), d[o + 9] * min(1, t * 2.5) * min(1, (1 - t) * 12 + .3), d[o + 3], d[o + 4], d[o + 5], 1 - t, i * .6180339 % 1], k++ * 10); } return [out, k]; },
      clear() { d.fill(0); }}; }

  /* ---- a fall: the joints are let go with the speed they have and the turn the fall gives them. Bones hold them together, and a body
     folds only so far; poles hang on their straps and a paddle on one hand ---- */
  const TIES = [['chest', 'shF'], ['chest', 'shB'], ['shF', 'hip'], ['shB', 'hip'], ['hip', 'hiF'], ['hip', 'hiB'], ['hiF', 'chest'], ['hiB', 'chest'], ['chest', 'head'], ['neck', 'shF'], ['neck', 'shB']];
  const ROOM = [['head', 'hip', .5], ['knF', 'chest', .3], ['knB', 'chest', .3], ['anF', 'hip', .36], ['anB', 'hip', .36], ['haF', 'head', .2], ['haB', 'head', .2], ['haF', 'chest', .24], ['haB', 'chest', .24], ['knF', 'knB', .18], ['anF', 'anB', .15]];
  const back = p => { const y = norm(sub(p.chest, p.hip)), x = square(add(sub(p.hiF, p.hiB), sub(p.shF, p.shB), .5), y); return [x, y, cross(x, y)]; };
  function limp(j, v, w, at, tied) {
    const r = {p: {}, q: {}, links: [], h: STEP, all: [...J], rods: [], wet: {}}, link = (a, b, k = 1, room) => r.links.push([a, b, room || len(sub(r.p[a], r.p[b])), k, room]), put = (k, p) => { r.p[k] = p; r.q[k] = add(p, add(add(v, cross(w, sub(p, at))), [rnd(-.3, .3), rnd(-.3, .3), rnd(-.3, .3)]), -STEP); };
    for (const k of J) put(k, j[k]); BONES.forEach(([a, b]) => link(a, b)); TIES.forEach(([a, b]) => link(a, b)); ROOM.forEach(([a, b, l]) => link(a, b, .4, l)); if (tied) link('anF', 'anB', tied);
    (j.poles || (j.shaft ? [j.shaft] : [])).forEach(([, b], i) => { const k = 'rod' + i, h = i ? 'haB' : 'haF'; put(k, b); r.all.push(k); link(h, k); r.rods.push([h, k]); }); r.paddle = !!j.shaft; if (j.rib) { const a = back(j); r.held = ['rib', 'seat', 'side', 'look'].map(k => [k, [dot(a[0], j[k]), dot(a[1], j[k]), dot(a[2], j[k])]]); } r.curl = .12; return r;
  }
  const settle = r => { const p = r.p; for (let n = 0; n < 7; n++) for (const [a, b, l, k, room] of r.links) { const d = sub(p[b], p[a]), m = len(d) || 1e-4; if (room && m >= l) continue; const w = (m - l) / m * .5 * k; p[a] = add(p[a], d, w); p[b] = add(p[b], d, -w); } };
  const limpPose = r => { const p = r.p; if (r.held) { const a = back(p); for (const [k, v] of r.held) p[k] = norm(add(add(mul(a[0], v[0]), a[1], v[1]), a[2], v[2])); } p.curlF = p.curlB = r.paddle || r.rods.length ? 1 : r.curl; const rods = r.rods.map(([a, b]) => [p[a], p[b], norm(sub(p[b], p[a]))]); if (r.paddle) p.shaft = rods[0]; else if (rods.length) p.poles = rods; return p; };
  // which fall it is: one that belongs to what is wrong with the day, and not the same one twice
  const oneOf = (pool, last) => { const p = pool.filter(k => k !== last), q = p.length ? p : pool; return q[floor(random() * q.length)]; };

  /* ---- the sea ---- */
  // how it goes wrong: [seconds from the first sign until they are off, nose up or down, where the body is thrown before that (ahead, to the beach)],
  // then how the body leaves (share of the speed, up, out to the beach, how it turns over: ahead, to the beach; about which height) and the board (the same, and how it spins)
  const FALLS = {
    catch: [[.45, -.32, .24, .03], [.4, 1.3, .3, 5.2, .5, 0], [.12, 1, -.2, 4, .5, 1.5]],        // the nose digs into a bump and the board stops
    pearl: [[1.45, -.5, .2, .05], [.5, .9, 1, 5.4, .4, 0], [.3, 4.4, .4, 7, 1, 1.5]],             // too steep: the nose goes under on the way down, and the board stands up behind
    over: [[1.35, .14, -.05, .16], [.55, 1.6, 4, -1, 4, .9], [.6, 2.2, 4.9, 2, 6, 2]],           // the lip takes them along
    lift: [[.75, .62, -.26, -.05], [.5, 1.5, -1.5, -4.2, -1.4, .7], [.4, 4, -3, -7, -2, 3]],     // the wind from the land gets under the board
    white: [[1, .05, -.14, .1], [.75, 1.6, 2.4, -4.4, 1.6, .8], [1.1, 1.8, 2.8, 2, 1.5, 3]],     // the white water comes from behind and takes the feet
    slide: [[.6, .03, -.08, -.2], [.85, .9, -.3, -1.4, -4, .8], [.8, .7, 2.2, 0, 1.5, 9]]        // the tail lets go in the turn
  };
  const WET = {'onshore+': ['catch', 'white', 'catch'], 'cross+': ['catch', 'slide'], 'wind+': ['catch', 'white'], 'offshore+': ['lift'], 'size+': ['over', 'pearl'], 'push+': ['pearl', 'over'], 'period+': ['pearl', 'over'], 'period-': ['white', 'catch'], 'push-': ['white'], 'size-': ['white']};
  function sea(name) {
    const S = {b: BOARDS[name] || BOARDS.Shortboard, name, t: 0, T: 0, H: 1, hol: .5, c: 3, amp: .02, wind: .2, grey: 0, wx: 0, wz: 0, px: -2, cam: 0, trouble: null, mode: 'go', soft: {}, trail: [], fade: 1, camH: 1, mess: 0, lump: 0, clear: 1};
    let goal = null, rag = null, free = null, steps = null, spat = 0;
    const Ls = () => S.H * .8 + .8, part = x => { const u = x / Ls(), a = sin(u * 1.15 + S.T * .32 + 1) + .62 * sin(u * 2.35 - S.T * .47); return S.mess * step3(.3, 1.15, a) * (1 - S.clear * exp(-(((x - R.x - .4) / (1.1 + .9 * Ls())) ** 2))); };
    const peel = x => { const d = (x - S.px) / Ls(), c = d > 0 ? .5 / (1 + .2 * d + .035 * d * d) : .5 - .8 * d; return c < 1.1 ? mix(c, 1.1, part(x)) : c; };
    const tall = x => { const d = max((x - S.px) / Ls() - 1.5, 0) * .13, k = .6 + .5 * S.H; return (.45 + .55 / (1 + d * d)) * (1 + .04 * sin(x * .9 / k) + .022 * sin(x * 2.1 / k + 1) + S.mess * (.1 * sin(x * 1.5 / k + S.T * .5) + .06 * sin(x * 3.7 / k - S.T * .8))); };
    const sum = (l, x, q) => l.reduce((a, [k, m, w, f, h]) => a + h * sin(x * k + q * m + S.T * w + f), 0), bump = (x, q) => S.amp * sum(CHOP, x, q) + S.lump * sum(LUMP, x, q);
    const zAt = (x, s) => look(s, peel(x), S.hol)[0] * S.H * tall(x);
    const sOf = (x, z) => { const h = S.H * tall(x), b = min(.6, peel(x)); let a = 0, c = 1; for (let i = 0; i < 13; i++) { const m = (a + c) / 2; if (look(m, b, S.hol)[0] * h > z) a = m; else c = m; } return (a + c) / 2; };
    const ground = (x, z, rough = 1) => { const s = sOf(x, z), h = S.H * tall(x), i = s * (NS - 1), k = min(NS - 2, floor(i)), arc = mix(ARC[k], ARC[k + 1], i - k) * S.H, over = z > look(0, .3, S.hol)[0] * h ? z - look(0, .3, S.hol)[0] * h : 0; return look(s, min(.6, peel(x)), S.hol)[1] * h + (rough ? bump(x, arc - over - S.c * S.T) * rough : 0); };
    const arcAt = (x, z) => { const i = sOf(x, z) * (NS - 1), k = min(NS - 2, floor(i)); return mix(ARC[k], ARC[k + 1], i - k) * S.H; };
    const flat = () => S.H < .22;
    const aim = f => { const on = f.onshore || 0, cr = f.cross || 0, off = f.offshore || 0, p = f.period == null ? 9 : f.period, H = (f.size || 0) < .2 ? .02 : clamp(f.size * 1.05, .05, 5.4), mess = H < .1 ? 0 : clamp((on + cr * .6 - 4.5) / 15 + (on > 5 ? clamp((8 - p) / 5) * .16 : 0));
      return {H, mess, lump: mess * .052 * (.4 + .6 * min(1.7, H)), hol: clamp((p - 6.5) / 6) * clamp(1 - on / 13) * clamp(.35 + H * .5) * .95, wind: clamp((on + cr * .75 + off * .22) / 22), grey: clamp((on + cr * .6 - 6) / 13), wx: -cr * .5, wz: (on - off) * .5, amp: (.006 + .05 * clamp((on + cr * .75 + off * .15) / 22) + .04 * mess) * (.45 + .55 * min(1.3, H))}; };
    const R = {x: 0, z: 0, th: .5, S: 3, w: 0, y: 0, vy: 0, vx: 3, vz: 0, pit: 0, vp: 0, rol: 0, vr: 0, N: [0, 1, 0], U: [0, 1, 0], F: [1, 0, 0], B: [0, 1, 0], O: [0, 0, 0], crouch: .3, stand: 0, air: 0, load: 1, stroke: 0};
    const beach = h => { S.edge = 5.2 + 1.7 * h; S.stand = [0, .7 * .075 + .075 * 2, S.edge + 2.7]; };      // where the sand begins, and who stands on it
    function begin() {
      S.t = 0; beach(goal.H); S.mode = S.trouble === 'empty' ? 'empty' : S.b.paddle && flat() ? 'glide' : S.trouble === 'weak' || flat() ? 'weak' : 'go'; S.fell = 0; S.set = 1; S.clear = S.mode === 'empty' ? 0 : 1; rag = free = null; S.pw = null; S.pv = 0; S.trail = []; S.fans = [[], []]; S.crowns = []; S.lap = null; S.az = null; S.sink = 0; S.foams = []; S.jets = []; S.soft = {}; drops.clear(); clots.clear(); mists.clear(); S.falls = rnd(2.3, 3.9); S.how = oneOf(S.pool || ['catch'], S.how); S.k = S.tip = S.slow = S.slowed = 0; S.lean = [0, 0]; S.side = 1; S.top = 6; S.ph = rnd(-.7, .7); S.wh = rnd(0, 6);
      Object.assign(R, {x: 0, th: .5, S: 3, w: 0, vy: 0, vx: 3, vz: 0, pit: 0, vp: 0, rol: 0, vr: 0, crouch: .3, stand: S.b.paddle ? 1 : 0, air: 0, load: 1, stroke: 0, lead: 0, slip: 0, pump: 0});
      S.px = -Ls() * (S.mode === 'weak' ? 4.4 : S.mode === 'empty' ? 1.2 : 3); S.c = .62 * sqrt(G * 1.35 * S.H) + .6; if (flat()) S.c = .15;
      R.z = S.mode === 'weak' ? S.H * 2.4 + 1.2 : S.mode === 'glide' ? 1.5 : zAt(0, 5.7 / 12); R.y = ground(R.x, R.z); S.cam = R.x; S.camH = S.H; S.off = S.mode === 'weak' || flat() ? 0 : 1.05; const a = S.b.foot; steps = [{a, from: a, k: 1}, {a: a + .74, from: a + .74, k: 1}];
    }
    function fall() {
      const [, [keep, up, out, a, b, pin], [keep2, up2, out2, a2, b2, turn]] = FALLS[S.how], f = [cos(R.th), 0, sin(R.th)], r = () => rnd(.8, 1.25), big = .55 + .45 * sqrt(S.H), over = (x, y) => add(mul(cross([0, 1, 0], f), x * r()), [y * r(), 0, 0]);
      rag = limp(pose(0), [R.vx * keep, up * big * r(), R.vz * .4 + out * big * r()], over(a, b), add(R.O, [0, pin, 0]), .02); S.fell = S.t; S.mode = 'down';
      free = {o: R.O, v: [R.vx * keep2, up2 * big * r(), R.vz * .4 + out2 * big * r()], F: R.F, N: R.B, w: add(over(a2, b2), [0, turn * r() * S.side, 0])}; burst(add(R.O, R.F, S.b.l * .3), S.how === 'pearl' || S.how === 'catch' ? 130 : 70, 2.8, .032);
    }
    const burst = (p, n, v, size) => {      // fine drops with a few heavy ones in it, the lumps they tear off, and mist
      for (let i = 0; i < n * 1.6; i++) { const a = rnd(0, 6.28), k = random(), r = (.25 + .5 * k) * v, big = random() ** 5; drops.add(add(p, [cos(a) * .25, .03, sin(a) * .25]), [R.vx * .25 + cos(a) * r, (.35 + 1.1 * k) * v, sin(a) * r - S.c * .3], size * (.3 + 1.5 * big), rnd(.35, .9), .5 + .45 * big); }
      for (let i = 0; i < n * .22; i++) { const a = rnd(0, 6.28), k = random(), r = (.2 + .45 * k) * v; clots.add(add(p, [cos(a) * .2, .02, sin(a) * .2]), [R.vx * .25 + cos(a) * r, (.3 + .8 * k) * v, sin(a) * r - S.c * .3], rnd(.07, .2), rnd(.3, .7), .9); } };
    /* A body goes into the water: a crown stands up round it and leans the way it came, the hole it made closes about a third of a second
       later (2 sqrt(r / g)) and throws a column up out of the middle, and white water is left lying. `how`: 1 for a trunk at five metres a second */
    function splash(p, v, how) {
      const go = [v[0] * .32, 0, v[2] * .32]; if (how > .3) { S.crowns.push({p, go, how, t: 0, seed: rnd(0, 9)}); if (S.crowns.length > 5) S.crowns.shift(); S.foams.push({x: p[0], z: p[2], vx: v[0] * .15, r: .35 + .75 * how, t: 0, seed: floor(rnd(1, 40))}); if (S.foams.length > 6) S.foams.shift(); }
      if (how > .65) S.jets.push({p, go, how, t: -.3 * sqrt(how), n: 0});
      for (let i = 0; i < 75 * how; i++) { const a = rnd(0, 6.28), k = random(), up = (1 + 3.1 * k) * sqrt(how), r = (.5 + 1.3 * random()) * sqrt(how); clots.add(add(p, [cos(a) * .24 * how, .02, sin(a) * .24 * how]), [go[0] + cos(a) * r, up, go[2] + sin(a) * r - S.c * .25], rnd(.08, .26) * (.6 + .4 * how), rnd(.35, .85), .95); }
      for (let i = 0; i < 230 * how; i++) { const a = rnd(0, 6.28), k = random(), up = (1.2 + 4.4 * k) * sqrt(how), r = (.5 + 2 * random()) * sqrt(how); drops.add(add(p, [cos(a) * .3 * how, .03, sin(a) * .3 * how]), [go[0] + cos(a) * r, up, go[2] + sin(a) * r - S.c * .25], random() < .08 ? rnd(.03, .06) : rnd(.008, .026), rnd(.5, 1.2), rnd(.6, .95)); }
      for (let i = 0; i < 14 * how; i++) mists.add(add(p, [rnd(-.4, .4), rnd(.1, .5), rnd(-.4, .4)]), [go[0] + rnd(-.8, .8), rnd(.6, 2.4), go[2] + rnd(-.8, .8) - S.c * .25], rnd(.22, .5), rnd(.8, 1.8), rnd(.2, .42));
    }
    function settleWater(dt) {
      for (const c of S.crowns) { c.t += dt; c.p = add(c.p, [0, 0, -S.c * .25 * dt]); } S.crowns = S.crowns.filter(c => c.t < .72);
      for (const f of S.foams) { f.t += dt; f.x += f.vx * dt; f.z -= S.c * .25 * dt; f.vx *= 1 - dt; } S.foams = S.foams.filter(f => f.t < 3.4);
      for (const q of S.jets) { q.t += dt; q.p = add(q.p, [0, 0, -S.c * .25 * dt]); if (q.t < 0) continue; for (q.n += dt * 620; q.n > 1; q.n--) { const w = 1 - q.t / .28, up = (2.6 + 2.6 * Math.pow(random(), .6)) * sqrt(q.how) * (.35 + .65 * w), at = [q.p[0] + q.go[0] * .2 + rnd(-.09, .09), ground(q.p[0], q.p[2]), q.p[2] + rnd(-.09, .09)], go = [q.go[0] * .3 + rnd(-.3, .3), up, rnd(-.3, .3) - S.c * .25]; random() < .55 ? clots.add(at, go, rnd(.07, .19), rnd(.4, .8), .95) : drops.add(at, add(go, [rnd(-.6, .6), rnd(0, 1.2), rnd(-.6, .6)]), rnd(.01, .04), rnd(.5, 1.1), .9); } } S.jets = S.jets.filter(q => q.t < .28);
    }

    function step(dt) {
      S.t += dt; S.T += dt; const e = near(dt, 2.4), f = goal; for (const k of ['H', 'hol', 'wind', 'grey', 'wx', 'wz', 'amp', 'mess', 'lump']) S[k] = mix(S[k], f[k], e); S.camH = mix(S.camH, S.H, near(dt, 1.6)); S.off = mix(S.off, S.mode === 'down' ? .25 : S.mode === 'weak' || flat() ? 0 : 1.05, near(dt, 4));
      if (!flat()) S.c = mix(S.c, .62 * sqrt(G * 1.35 * S.H) + .6, e);
      const h = S.H, uw = S.c * (1 - .5 * clamp(R.y / max(h, .3)));
      if (S.mode === 'empty') {      // the waves come in sets: one breaks along the beach, goes down, and the next one is there
        R.vx = 0; S.px += dt * 2.3; const v = S.px / 24; S.set = v > .62 ? 1 - .72 * step3(.62, .95, v) : mix(S.set, 1, near(dt, .7)); if (v > 1) S.px = -Ls() * 3.2; S.H = f.H * S.set; beach(f.H); R.x = 0; R.z = h; }
      else if (S.mode === 'glide') { R.stroke += dt * .62; const pull = max(0, sin(R.stroke * 2 * PI)); R.S = mix(R.S, 1.1 + pull * 1.1, near(dt, 1.6)); R.th = .16 * sin(S.t * .35) + .12; R.w = .056 * cos(S.t * .35); R.vx = R.S * cos(R.th); R.vz = -(R.z - 1.5) * .3; R.x += R.vx * dt; R.z += R.vz * dt; }
      else if (S.mode === 'weak') {      // it paddles for the wave, and the wave goes by under it
        const eager = step3(-1.6 * h - .8, .4 * h, R.z); R.stroke += dt * (.35 + 1.15 * eager); R.S = 1 + .9 * eager; const lift = clamp(-(ground(R.x, R.z + .3, 0) - ground(R.x, R.z - .3, 0)) / .6, 0, 1); R.vx = .9 + .5 * eager; R.vz = flat() ? 0 : -(S.c - .55) * (1 - lift * .52); R.x += R.vx * dt; R.z += R.vz * dt; R.th = mix(R.th, .75, near(dt, 1)); R.w = 0; S.px += dt * 1.5;
        if (R.z < -3 * h - 1.6 || R.x > 400) S.over = 1; }
      else if (S.mode === 'go') {
        const t = S.t; R.stroke += dt * 1.5; R.stand = S.b.paddle ? 1 : step3(1.35, 1.9, t); const tx = R.x;
        if (t < 1.25) { R.vx = mix(2.6, 4.6 + h * .5, step3(0, 1.2, t)); R.S = R.vx + 1; R.x += R.vx * dt; const z = zAt(R.x, mix(6.1, 5.35, step3(0, 1.25, t)) / 12); R.vz = (z - R.z) / dt; R.z = z; R.th = mix(.75, .62, t / 1.25); S.zt = z; }
        else {
          // one lap: a long turn at the bottom, up the face, round under the lip, and down again with the speed for the next one; not every one goes as high
          const u = t - 1.25, first = 1 - step3(.7, 2, u), mid = mix(4.75, 4.3, S.b.line * 2), beat = S.b.beat * (.92 + .16 * min(2.5, h)), q = S.lap = (S.lap == null ? .08 + .04 * sin(S.ph) : S.lap) + (u > .7 ? dt / beat : 0), lap = q % 1, high = [1, .62, .9, .74][floor(q) % 4], rise = step3(.16, .56, lap) * (1 - step3(.6, 1, lap)), k = S.k = S.trouble === 'wild' && t > S.falls ? clamp((t - S.falls) / FALLS[S.how][0][0]) : 0;
          let s = mix(mid + S.b.line * mix(-2.1, 2.3 * high, rise), 3.3, first), top = 5.85, low = 2.9, quick = 0;
          // on the way to a fall the line is the fall's: up to the lip and straight down, up to where the lip takes them, or on until the white water is there
          if (!k) S.side = R.w < 0 ? -1 : 1; else { const [, tip, ahead, out] = FALLS[S.how][0], go = step3(.35, 1, k); S.tip = tip * (S.how === 'pearl' ? step3(.66, 1, k) : go); S.lean = [ahead * go, out * go];
            if (S.how === 'pearl') { s = mix(s, mix(5.9, 2.5, step3(.46, .6, k)), step3(0, .2, k)); top = 5.9; low = 2.5; quick = 2.4 * step3(.4, .6, k); } else if (S.how === 'over') { s = mix(s, 6.5, step3(0, .3, k)); top = 6.5; quick = 1.5; } else if (S.how === 'lift') s = mix(s, 5.7, step3(0, .5, k)); else if (S.how === 'white') s = mix(s, 3.4, step3(0, .5, k));
            if (S.how === 'over' || S.how === 'white') { S.px = mix(S.px, R.x + Ls() * (S.how === 'over' ? .55 : 1.25), near(dt, 7 * k)); S.clear = 1 - .9 * step3(.2, .9, k); } if (S.how === 'catch') R.S *= 1 - 2.6 * go * dt; if (!S.slowed && k > 1 - .13 / FALLS[S.how][0][0]) { S.slowed = 1; S.slow = 1.25; } }
          const zt = mix(S.zt, zAt(R.x, clamp(s, low, top) / 12), near(dt, k ? 30 : 14 - 7 * S.mess)), vt = clamp((zt - S.zt) / dt, -6, 6); S.zt = zt;
          const d = .22, hx = (ground(R.x + d, R.z, 0) - ground(R.x - d, R.z, 0)) / (2 * d), hz = (ground(R.x, R.z + d, 0) - ground(R.x, R.z - d, 0)) / (2 * d), drag = .034 + .04 / (h + .3), keep = S.b.keep * clamp((7.5 - R.S) / 3);
          const pull = -G * (hx * cos(R.th) + hz * sin(R.th)) / (1 + hx * hx + hz * hz); R.S = clamp(R.S + (pull - drag * R.S * R.S + keep) * dt, 1.8, 13);
          const wild = S.trouble === 'wild' ? clamp(u / 2) : 0, to = asin(clamp((2.2 * (zt - R.z) + (.95 - .6 * S.mess * (k ? 0 : 1)) * vt + uw) / max(R.S, 2), -.6, .97)) + wild * .05 * sin(t * 2.9 + S.wh) + R.pump * .045 * sin(t * 5.2), w = clamp((to - R.th) * (k ? 5 : 5 - 2.4 * S.mess), -S.b.turn - quick, S.b.turn + quick) ;  R.pump = mix(R.pump, (S.b.pump || 0) * clamp((5.9 - R.S) / 1.6), near(dt, 2)); R.w = mix(R.w, w, near(dt, 7)); R.lead = mix(R.lead || 0, clamp((.55 * w + .45 * R.w) / 2.1, -1, 1), near(dt, 4.5)); R.th += R.w * dt;
          R.vx = R.S * cos(R.th) + R.w * R.S * .035 * sin(R.th); R.vz = R.S * sin(R.th) - uw - R.w * R.S * .035 * cos(R.th); R.x += R.vx * dt; R.z += R.vz * dt; R.z = clamp(R.z, zAt(R.x, max(6.05, top) / 12), zAt(R.x, min(2.6, low) / 12)); S.px = max(S.px, mix(S.px + R.vx * dt * step3(0, .6, u), R.x - Ls() * mix(1.1, .84, S.hol), near(dt, 2.2)));
          if (R.x > 2500) S.over = 1; if (k >= 1) fall();
          // the best turn of a while, or the toes over the nose, is worth a second look
          const hard = abs(R.w * R.S); S.top = max(S.top * (1 - .06 * dt), hard); if (!S.trouble && t > 3.2 && t > S.slowed && (S.b.walk ? steps[1].a > .6 && steps[1].k >= 1 : hard > S.top * .93 && hard > 7)) { S.slow = S.b.walk ? 1.2 : .95; S.slowed = t + 8.5; }
        }
        if (t < 1.25) S.px = mix(S.px, R.x - Ls() * 1.75, near(dt, 1.6));
      } else if (S.mode === 'down') { S.px += dt * 3.6; S.clear = mix(S.clear, 0, near(dt, 2)); ragdoll(dt); if (S.t - S.fell > 2.6) S.over = 1; }

      if (S.mode !== 'down' && S.mode !== 'empty') {      // the board on the water: it is carried, falls when the water drops away, and pitches over the bumps
        const wild = S.trouble === 'wild' ? 1.15 : .8, d = S.b.l * .3, slips = S.k && S.how === 'slide' ? S.side * 1.5 * step3(.1, 1, S.k) : S.mode === 'go' ? S.b.slip * clamp(R.w * R.S / 8, -1.4, 1.4) * R.stand : 0; R.slip = spring(S, 'slip', slips, 1.9 - .7 * (S.b.loose || 0), .62 - .4 * (S.b.loose || 0), dt); const c0 = cos(R.th + R.slip), s0 = sin(R.th + R.slip), base = ground(R.x, R.z, .55 - .2 * S.mess) + .012, a = ground(R.x + c0 * d, R.z + s0 * d) - ground(R.x - c0 * d, R.z - s0 * d), a0 = ground(R.x + c0 * d, R.z + s0 * d, 0) - ground(R.x - c0 * d, R.z - s0 * d, 0), o = ground(R.x - s0 * .22, R.z + c0 * .22) - ground(R.x + s0 * .22, R.z - c0 * .22), o0 = ground(R.x - s0 * .22, R.z + c0 * .22, 0) - ground(R.x + s0 * .22, R.z - c0 * .22, 0);
        // where the water stands higher along the board than the board does (a hollow face, a chop under the tail), it carries it up
        let over = 0; for (const e of [-.46, -.33, -.2, .33, .46]) { const l = e * S.b.l, w = ground(R.x + R.F[0] * l, R.z + R.F[2] * l) - base - R.F[1] * l - R.B[1] * rockAt(l); if (w > over) over = w; }
        R.lift = mix(R.lift || 0, clamp(over - .025, 0, .45), near(dt, 16)); const at = base + R.lift - (S.tip < 0 ? -S.tip * S.b.l * .22 : 0);
        const was = R.vg || 0, vg = (at - (R.yg == null ? at : R.yg)) / dt; R.yg = at; R.vg = abs(vg) > 14 ? was : vg; const deep = at - R.y; let ay = -G; if (deep > -.02) ay = -G + (deep + .045) / .045 * G * 1.6 + (R.vg - R.vy) * 24; else R.air = .12; R.vy += ay * dt; R.y += R.vy * dt; if (R.y < at - .07) { if (R.vg - R.vy > 1.4) burst([R.x, at, R.z], 16, 1.5, .04); R.y = at - .07; R.vy = R.vg; } R.y = min(R.y, at + .5); R.air = max(0, R.air - dt);
        const heavy = 1.6 / S.b.l; R.vp += ((a - a0) / (2 * d) * 1.25 * wild - R.pit) * 260 * heavy * dt - R.vp * 13 * dt; R.pit = clamp(R.pit + R.vp * dt, -.4, .4); R.vr += ((o0 - o) / .44 * .8 * wild - R.rol) * 200 * heavy * dt - R.vr * 12 * dt; R.rol = clamp(R.rol + R.vr * dt, -.5, .5);
        const g = .3, N = norm([-(ground(R.x + g, R.z, 0) - ground(R.x - g, R.z, 0)) / (2 * g), 1, -(ground(R.x, R.z + g, 0) - ground(R.x, R.z - g, 0)) / (2 * g)]); R.N = norm(lerp(R.N, N, near(dt, 16)));
        const f0 = [c0, 0, s0], side = [-s0, 0, c0], acc = R.S * R.w, load = sqrt(1 + (acc / G) ** 2) + clamp(R.vy < 0 ? 0 : R.vy * .12, 0, .5); R.load = mix(R.load, load, near(dt, 7));
        let F = norm(sub(f0, mul(R.N, dot(f0, R.N)))); const trim = S.mode === 'go' ? .05 + .035 * clamp(R.S / 8) : .015; F = norm(add(F, R.N, trim + R.pit + S.tip)); const right = norm(cross(F, R.N)), up = norm(cross(right, F)), bank = clamp(atan2(acc, G) * .85, -.8, .8) * R.stand + R.rol; R.F = F; R.B = norm(add(mul(up, cos(bank)), right, sin(bank)));
        R.U = norm(lerp(R.U, norm(add(add([0, G, 0], side, acc * .8), R.N, 2.2)), near(dt, 9))); R.crouch = mix(R.crouch, clamp(.4 + (R.load - 1) * .6 + (R.air ? .3 : 0) + S.wind * .16 + (S.b.walk ? -.26 : S.b.l > 2.2 && S.b.l < 2.5 ? -.12 : 0) + (S.trouble === 'wild' ? .2 : 0) + R.pump * .13 * sin(S.t * 5.2 + .7), .06, .95), near(dt, 6));
        R.O = [R.x, R.y, R.z]; R.run = (R.run || 0) + (S.mode === 'glide' ? R.vx : R.S) * dt;
        // the line it leaves: it stays in the water, which runs on up the face
        const s = sOf(R.x, R.z); if (S.mode === 'go' && S.t > 1.4) { const l = S.trail[0], x = R.x - c0 * S.b.l * .4, a = arcAt(x, R.z - s0 * S.b.l * .4); if (!l || hypot(x - l.x, a - l.a) > .13) S.trail.unshift({x, a, w: S.b.w * 1.45 + abs(R.w) * .16, o: clamp(-acc / 8, -1, 1), at: R.run, k: clamp(.62 + abs(acc) * .035, 0, 1), t: 0}); }
        spray(dt, acc, side, c0, s0); fringe(dt, c0, s0); trickle(dt); peelOff(dt, acc, side, c0, s0);
      }
      for (const l of S.fans) { for (const p of l) { p.t += dt; p.a += S.c * dt * .72; } while (l.length && l[l.length - 1].t > .62) l.pop(); }
      S.trail = S.trail.filter(p => { p.t += dt; p.a += S.c * dt * (S.mode === 'glide' ? 0 : .72); return p.t < 2.6 && p.a < ARC[Math.round(.585 * (NS - 1))] * S.H; }).slice(0, 110);
      breaking(dt); drops.step(dt, [S.wx, 0, S.wz - S.c], 1, 1, -.15); clots.step(dt, [S.wx * .5, 0, S.wz * .5 - S.c * .5], 1.5, 1.6, -.1); mists.step(dt, [S.wx * .6, .12, S.wz * .6 - S.c * .55], 9, 0); settleWater(dt); walk(dt);
      const aside = rag ? clamp(mix(rag.p.hip[2], free.o[2], .15), -1.2 * h - 1, 3.4 * h + 1.5) * .8 : clamp(R.z, -1.2 * h - 1, 1.8 * h + .8) * .55; S.az = S.az == null ? aside : rag ? mix(S.az, aside, near(dt, 4)) : aside; S.sink = mix(S.sink || 0, rag ? clamp((.3 + .62 * h - rag.p.hip[1]) * .45, -.2, .3 * h + .2) : 0, near(dt, 3));
      const lead = S.mode === 'weak' ? 0 : S.mode === 'down' ? 0 : R.vx * .07, tx = R.x + lead; S.cam = S.mode === 'down' ? mix(S.cam, mix(rag.p.hip[0], free.o[0], .25) + .3, near(dt, 11)) : mix(S.cam, tx, near(dt, 7)) + (S.mode === 'empty' ? 0 : R.vx * dt * (1 - near(dt, 7)) * .98);
    }
    function walk(dt) {      // on a long board the feet go to the nose and back, one after the other
      if (!steps) return; const u = S.t - 3.4, far = S.b.walk && S.mode === 'go' ? .98 * step3(0, 1.6, u % 9) * (1 - step3(5.4, 7, u % 9)) * (u > 0) : 0, base = S.b.foot + far, gap = S.b.paddle ? 0 : far > .3 ? .42 : .74;
      steps.forEach((f, i) => { const to = base + i * gap; f.k = min(1, f.k + dt * 3.4); if (f.k >= 1 && abs(to - f.a) > .14 && steps[1 - i].k >= .75) { f.from = f.a; f.a = f.a + clamp(to - f.a, -.55, .55); f.k = 0; } });
    }
    function spray(dt, acc, side, c0, s0) {
      if (S.mode !== 'go' || S.t < 1.3) return; const turn = max(0, abs(acc) - 1.5) * 1.35, hard = turn * (.4 + .6 * min(1.6, S.H)), out = acc > 0 ? -1 : 1;
      // in a turn it leaves the rail all the way from where the board goes in to the tail: slow and low in front, thrown hardest under the back foot
      const off = (k, w) => { const v = min(5.6, 1 + turn * .42) * (.35 + .65 * k) * w, p = add(add(R.O, R.F, S.b.l * mix(.2, -.44, k)), side, out * S.b.w * mix(.5, .4, k)); p[1] = max(p[1], ground(p[0], p[2]) + .01); return [p, [R.vx * .55 + side[0] * out * v - c0 * v * .35, v * rnd(.55, .95) + .3, R.vz * .5 + side[2] * out * v - s0 * v * .3 - S.c * .12]]; };
      for (spat += (hard * 62 + max(0, R.S - 4) * 9) * dt; spat > 1; spat--) { const k = sqrt(random()), [p, v] = off(k, rnd(.45, 1)); clots.add(p, v, rnd(.06, .15) + .017 * min(9, turn) * k, rnd(.3, .72), .4 + .4 * min(1, turn / 5)); }
      for (S.fine = (S.fine || 0) + (hard * 260 + max(0, R.S - 4) * 45) * dt; S.fine > 1; S.fine--) { const [p, v] = off(sqrt(random()), rnd(.6, 1.35)); drops.add(p, add(v, [rnd(-.4, .4), rnd(0, .7), rnd(-.4, .4)]), random() < .05 ? rnd(.03, .05) : .007 + .018 * random() ** 2, rnd(.35, 1), rnd(.6, .95)); if (random() < .03) mists.add(p, mul(v, .75), rnd(.12, .26), rnd(.4, 1), .1 + .035 * min(9, turn)); }
    }
    // how deep a point lies in the water, and the way out of it; and the drops off the fingers that touch it
    const sunk = p => { const g = ground(p[0], p[2]), n = norm([g - ground(p[0] + .08, p[2]), .08, g - ground(p[0], p[2] + .08)]); return [(g - p[1]) * n[1], n]; };
    const trickle = dt => { if (S.mode === 'go') for (const [p, n, k] of S.skim || []) for (let i = dt * 150 * k * clamp(R.S / 6); i > random(); i--) { const v = rnd(.3, 1.5), w = [R.vx * rnd(.35, .7) + n[0] * v, .25 + n[1] * v, R.vz * .5 + n[2] * v - S.c * .15]; if (random() < .16) clots.add(p, w, rnd(.02, .05), rnd(.2, .4), rnd(.3, .55)); else drops.add(p, add(w, [rnd(-.3, .3), rnd(0, .4), rnd(-.3, .3)]), .005 + .012 * random() ** 2, rnd(.25, .6), rnd(.55, .9)); } };
    // and all along the edge that is in the water it is thrown up and left behind: a fringe of drops, thicker where the board goes in
    function fringe(dt, c0, s0) {
      const e = R.wet; if (!e || !e.length || S.t < 1.3) return; const v = clamp((R.S - 1.5) / 5, 0, 1.3);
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
      while (foam > 1) { foam--; const x = S.px - l * rnd(1.15, 6), hh = S.H * tall(x), b = peel(x), z = look(.52, b, S.hol)[0] * hh, y = look(.52, b, S.hol)[1] * hh, v = sqrt(S.H) * rnd(.5, 1.75) * (.5 + .5 * S.hol); drops.add([x, y + .04, z + rnd(-.2, .3) * S.H], [rnd(-.8, 1.6), v * 1.25, rnd(-.6, 1.5)], rnd(.02, .07) * (.8 + .3 * S.H), rnd(.4, 1.1), .85); if (random() < .14) drops.add([x, y * .8, z + rnd(-.1, .5) * S.H], [rnd(-.4, .8), v * .55, rnd(-.3, .8)], rnd(.25, .55) * (.5 + .4 * S.H), rnd(.5, 1.1), .15); }
      // the lip comes down: where it hits, the water bursts, and lumps, drops and a cloud of mist go up and on towards the beach. Behind that place the white water rolls on and keeps throwing
      // (the break runs along the wave as fast as the rider does: what it throws up is taken along for a part of that, or it would be out of the picture before it has risen)
      const h = S.H, v0 = sqrt(2 * G * h), hard = .4 + .6 * S.hol, run = clamp((S.px - (S.pw == null ? S.px : S.pw)) / dt, 0, 8); S.pw = S.px; S.pv = mix(S.pv || 0, run, near(dt, 6)); for (S.crash = (S.crash || 0) + dt * (150 + 170 * min(h, 3)) * hard; S.crash > 1; S.crash--) {
        const first = random() < .74, x = S.px - l * (first ? rnd(.34, .92) : rnd(.9, 2.6)), b = peel(x), hh = h * tall(x), q = first && b < 1.08 ? look(.575 - rnd(0, .02), b, S.hol) : look(rnd(.24, .5), max(b, 1.1), S.hol), w = first ? 1 : .55, at = [x, max(0, q[1]) * hh * (b < 1.08 ? .4 : 1) + .05 * h, q[0] * hh + .1 * h], go = [S.pv * rnd(.35, .85) + rnd(-.8, .8), v0 * rnd(.14, .86) * w * hard, (.2 + 1.6 * random()) * sqrt(h) * w], k = random();
        if (k < .42) clots.add(at, go, rnd(.09, .25) * (.5 + .42 * min(h, 3)) * (first ? 1 : .7), rnd(.32, .75), rnd(.75, 1)); else for (let i = 0; i < 4; i++) drops.add(add(at, [rnd(-.2, .2), rnd(0, .15), rnd(-.1, .3)]), mul(go, rnd(.85, 1.45)), (.007 + .02 * random() ** 2) * (.7 + .3 * h), rnd(.4, .95), .9);
        if (random() < .06) mists.add(add(at, [0, .15 * h, .1 * h]), [go[0] * .8, go[1] * .5, go[2] * .5], rnd(.3, .6) * (.4 + .5 * min(h, 3)), rnd(.9, 2), rnd(.2, .42)); }
      // and the wind lifts a fine veil off the crest, further back the longer it hangs
      if (random() < dt * 9 * sqrt(h) * (.4 + clamp(-S.wz / 6) + .8 * S.mess)) { const x = S.px + l * rnd(-1, 4.5), hh = h * tall(x), q = look(.57, peel(x), S.hol); mists.add([x, q[1] * hh + .05, q[0] * hh], [rnd(-.2, .4), rnd(.3, .9), -S.c * .3 + S.wz * .5], rnd(.16, .34) * (.6 + .4 * h), rnd(.9, 1.9), rnd(.08, .2)); }
      // a crest the wind has torn throws its foam down the face, and a little of it over the sea
      for (let i = dt * 210 * S.mess * sqrt(S.H); i > random(); i--) { const x = S.cam + rnd(-9, 9), t = part(x); if (t < .25 * random() + .05) continue; const hh = S.H * tall(x), p = look(rnd(.5, .56), peel(x), S.hol), v = sqrt(S.H); if (random() < .16) drops.add([x, p[1] * hh, p[0] * hh], [rnd(-.5, .5), v * .5, rnd(0, 1.6)], rnd(.2, .5), rnd(.4, 1), .13); else drops.add([x, p[1] * hh + .04, p[0] * hh], [rnd(-.8, .8), v * rnd(.3, 1.5), v * rnd(.2, 2)], rnd(.02, .06), rnd(.4, .9), .85); }
      const blow = clamp(-S.wz / 7) * S.H * 50 * dt; for (let i = 0; i < blow || random() < blow % 1 && i < 1; i++) { const x = S.px + l * rnd(-1.6, 3.2), hh = S.H * tall(x), p = look(7 / 12, peel(x), S.hol); drops.add([x, p[1] * hh, p[0] * hh], [rnd(-.5, .5), rnd(.8, 2.1), -S.c * .4 + S.wz * .4], rnd(.015, .045), rnd(.5, 1.3), .6); if (random() < .12) drops.add([x, p[1] * hh, p[0] * hh], [0, rnd(.6, 1.2), S.wz * .5 - S.c * .4], rnd(.2, .45), rnd(.5, 1), .1); }
    }
    const FLOAT = {head: .3, neck: .2, chest: .1, shF: .1, shB: .1, haF: .16, haB: .16};      // a body floats with its head out
    function ragdoll(dt) {
      const {p, q} = rag, h2 = dt * dt;
      for (const k of rag.all) { const a = p[k], v = mul(sub(a, q[k]), 1 / rag.h), g = ground(a[0], a[2]), d = g - a[1], under = d + (FLOAT[k] || 0); let acc = [0, -G, 0]; if (under > 0) { const white = step3(.7, 1.1, peel(a[0])) * step3(3 * S.H + 1, S.H, abs(a[2])), wv = [white * 1.8, white * sin(S.t * 9 + a[0] * 4) * 1.6, mix(-S.c * .3, (1.9 * S.H + .3 - a[2]) * 1.6, white)]; acc = add([0, -G + min(under, .5) * 120, 0], sub(wv, v), d > 0 ? 8 : 3); if (d > 0 && !rag.wet[k]) { rag.wet[k] = 1; const hit = clamp(len(v) / 5, .3, 1.5) * clamp(-v[1] / 1.2 + .3), part = {chest: 1.05, hip: rag.hit ? .5 : 1, head: .4, knF: .34, knB: .34}[k] || .16; if (part > .9) rag.hit = 1; splash([a[0], g, a[2]], v, part * hit); } } else if (g - a[1] < -.35) rag.wet[k] = 0;
        q[k] = a; p[k] = add(add(a, v, dt * .999), acc, h2); }
      rag.h = dt; settle(rag); const B = free, side = cross(B.F, B.N); let force = [0, -G, 0], torque = [0, 0, 0]; for (const [a, b] of [[.42, 0], [-.42, 0], [0, .45], [0, -.45], [.2, 0], [-.2, 0]]) { const r = add(mul(B.F, a * S.b.l), side, b * S.b.w), w = add(B.o, r), g = ground(w[0], w[2]), d = g - w[1]; if (d <= 0) { force = add(force, [S.wx - B.v[0], 0, S.wz - B.v[2]], .09); continue; } const v = add(B.v, cross(B.w, r)), f = add([0, min(d, .25) * 95, 0], sub([.8, 0, mix(-S.c * .35, (1.7 * S.H + .4 - B.o[2]) * 1.4, step3(.7, 1.1, peel(B.o[0])))], v), 1.5); force = add(force, f, .34); torque = add(torque, cross(r, f), 1.1); }
      if (B.o[1] < ground(B.o[0], B.o[2]) + .05) { if (B.up && B.v[1] < -1.2) splash(B.o, B.v, clamp(-B.v[1] / 7, .2, .75)); B.up = 0; } else if (B.o[1] > ground(B.o[0], B.o[2]) + .4) B.up = 1;
      B.v = add(B.v, force, dt); B.w = mul(add(B.w, torque, dt), 1 - .7 * dt); B.o = add(B.o, B.v, dt); const w = len(B.w); if (w > 1e-3) { const k = mul(B.w, 1 / w); B.F = norm(spin(B.F, k, w * dt)); B.N = spin(B.N, k, w * dt); B.N = norm(sub(B.N, mul(B.F, dot(B.F, B.N)))); }
      const tail = add(B.o, B.F, -S.b.l * .46), d = sub(tail, p.anB), m = len(d); if (m > 2.2) { B.v = add(B.v, d, -(m - 2.2) * 9 * dt); p.anB = add(p.anB, d, (m - 2.2) / m * .02); }
    }
    const rockAt = a => S.b.rock * (Math.pow(clamp((a / S.b.l - .08) / .42), 2.3) + .38 * Math.pow(clamp((-a / S.b.l - .1) / .4), 2));
    const deck = a => add(add(R.O, R.F, a), R.B, S.b.t * .56 + rockAt(a));
    // the arms, front and back, by what the board is doing: straight on, up the face, down again; and on a long board, where nothing is in a hurry
    const ARMS = {go: [[62, 34, 50, 2], [58, -14, 70, 6]], up: [[84, 14, 34, 26], [42, 40, 62, -6]], down: [[50, 64, 46, -4], [82, -20, 62, 22]], calm: [[28, 20, 34, 4], [24, 4, 42, 4]], nose: [[30, -22, 20, 6], [36, -34, 22, 6]]};
    /* The jump to the feet, by the clock (seconds from the last stroke). The hands go flat on the deck beside the ribs and stay there until the
       front foot is down: arms straighten and lift the chest, the hips come up and forward, the back foot lands on the tail, the front one
       comes through between the hands, and only then does the body let go of the board, low, and rises. Each line: when, the hips (along the
       deck, above it), and how steep the back, the ribs and the pelvis stand, in degrees. */
    const JUMP = [[0, -.3, .135, 23, 34, 0], [.2, -.3, .135, 21, 29, 0], [.46, -.26, .26, 33, 50, 14], [.67, -.22, .53, 1, -6, 12], [.88, -.2, .5, 22, 30, 30]], SET = .8;
    const along = (K, t) => { let i = 0; while (i < K.length - 2 && t > K[i + 1][0]) i++; const a = K[i], b = K[i + 1], h = b[0] - a[0], x = clamp((t - a[0]) / h), x2 = x * x, x3 = x2 * x, m = (j, c) => j < 1 || j > K.length - 2 ? 0 : (K[j + 1][c] - K[j - 1][c]) / (K[j + 1][0] - K[j - 1][0]); return a.map((p, c) => p * (2 * x3 - 3 * x2 + 1) + b[c] * (3 * x2 - 2 * x3) + h * (m(i, c) * (x3 - 2 * x2 + x) + m(i + 1, c) * (x3 - x2))).slice(1); };
    function pose(dt) {      // where every joint is
      if (S.mode === 'empty') return watch(dt); if (rag) return limpPose(rag); const F = R.F, B = R.B, U = R.U, st = S.mode === 'go' ? max(0, S.t - SET) : 0, right = norm(cross(F, U)), f = norm(cross(U, right)), sideB = cross(F, B), t = S.t, j = {sole: B, go: [R.vx, R.vy, R.vz]};
      if (S.b.paddle) return paddle(dt, j, right, f, sideB);
      const at = steps.map(q => mix(q.from, q.a, step3(0, 1, q.k))), up = steps.map(q => .12 * sin(PI * q.k) * (q.k < 1)), ab = add(add(deck(at[0]), B, L.ankle), U, up[0]), af = add(add(deck(at[1]), B, L.ankle), U, up[1]), walks = S.b.walk ? step3(-.5, .1, at[1]) : 0;
      const wild = S.trouble === 'wild' ? .05 * step3(1.7, 3, t) + .7 * step3(.55, 1, S.k) : 0, lead = R.lead || 0, turning = lead / (.16 + abs(lead)) * (1 - .35 * S.mess), tau = spring(S, 'tau', turning, .7, 1, dt), sway = spring(S, 'sway', turning, .42, 1, dt), o = {U, f, right, B, ab, af, tau: tau + wild * .5 * sin(t * 6.1), cr: .33 + (R.crouch - .44) * 1.55 + (up[0] + up[1]) * -.4 + (S.mode === 'go' ? .5 * (1 - step3(.86, 1.45, st)) : 0), open: S.b.walk ? .62 : .5, trim: .03 * sin(t * .9) + (walks ? .06 : .02 - .06 * abs(tau)), soak: clamp((spring(S, 'ride', R.y, 1.1, 1, dt) - R.y) * .9, -.2, .1) * step3(1, 1.3, st)}, g = across(S, j, o, dt);
      if (walks) j.rib = norm(add(j.rib, g.ch, -.22 * walks)); if (wild) { const [l, m] = S.lean, by = add(mul(f, l), [0, 0, m]); j.chest = add(add(add(j.chest, right, .1 * wild * sin(t * 7.7 + S.wh)), f, .08 * wild * cos(t * 6.3)), by); j.hip = add(j.hip, by, .45); }
      Object.assign(o, g); let toeB = square(add(mul(right, cos(.12)), f, sin(.12)), B), toeF = square(add(mul(right, cos(.62)), f, sin(.62)), B), toesB = toeB, toesF = toeF;
      const k = step3(.68, 1, st), lie = (a, h, s = 0) => add(add(deck(a), B, h), sideB, s), low0 = st < 1 ? along(JUMP, st) : null;
      if (low0) {
        const [a, h, back, rib, seat] = low0, bow = g => add(mul(F, cos(g * DEG)), B, sin(g * DEG)), roll = .16 * sin(R.stroke * 2 * PI) * (1 - step3(0, .2, st)), T = norm(lerp(bow(back), norm(sub(j.chest, j.hip)), k));
        j.hip = lerp(lie(a, h), j.hip, k); j.chest = add(j.hip, T, L.back); j.rib = norm(lerp(bow(rib), j.rib, k)); j.seat = norm(lerp(bow(seat), j.seat, k)); j.look = norm(lerp(add(F, B, .22), j.look, k));
        o.out = lerp(norm(add(mul(sideB, -1), B, roll)), g.out, k); o.wide = lerp(mul(sideB, -1), g.wide, step3(.5, .86, st)); o.head = norm(lerp(add(B, F, -.1), U, k));      // the hips turn with the legs, the shoulders wait for the hands
        const flex = step3(.48, .76, st), was = norm(add(mul(F, -1), B, -.35)); j.sole = norm(lerp(add(mul(F, .94), B, -.34), B, flex)); toesB = norm(lerp(was, toeB, flex)); toesF = norm(lerp(was, toeF, flex)); }      // the feet lie on their backs, and roll over as they come forward
      const ch0 = j.chest, shake = sub(swing(S, 'chest', ch0, 3, .62, dt), ch0); j.chest = add(ch0, shake, min(1, .09 / (len(shake) || 1))); frameOf(S, j, o, dt);
      const a = ARMS, n = S.b.walk ? .75 : clamp((S.b.l - 1.9) * .5, 0, .5) * (S.H < 1.4), pick = i => { let v = sway < 0 ? between(a.go[i], a.up[i], -sway * .72) : between(a.go[i], a.down[i], sway * .72); v = between(v, a.calm[i], n); v = between(v, a.nose[i], walks); return v; }, w = [pick(0), pick(1)], low = g.cr * 12;
      w[0] = [w[0][0] + low + 2 * sin(t * 1.3) + 55 * wild * sin(t * 8), w[0][1] + 2.5 * sin(t * .8 + 1) + 50 * wild * cos(t * 8), w[0][2] + 14 * wild, w[0][3]]; w[1] = [w[1][0] + low + 2 * sin(t * 1.1 + 2) + 52 * wild * sin(t * 7 + 2.4), w[1][1] + 2.5 * sin(t * .9) + 50 * wild * cos(t * 7 + 2.4), w[1][2], w[1][3]];
      if (up[0] || up[1]) { w[0][1] += 110 * (up[0] - up[1]); w[1][1] += 110 * (up[1] - up[0]); }
      const hang = norm(lerp(j.rib, U, .6)), x = square(o.out, hang), c = cross(x, hang), hz = (S.b.walk ? 1.4 : 1.7) + 1.6 * wild; j.curlF = .24 + .05 * sin(t * .9) - .1 * wild; j.curlB = .3 + .05 * sin(t * .7 + 2) - .14 * wild;
      if (st < 1.12) {
        const press = step3(0, .19, st), arc = sin(PI * clamp(st / .19)) * .07, wide = min(.21, S.b.w * .4); [['F', -1, 0, 1, .8], ['B', 1, .5, -1, .75]].forEach(([s, m, ph, d, off]) => { const A = (R.stroke + ph) * 2 * PI, out = sin(A) < 0 ? -sin(A) : 0, row = add(add(add(deck(.26), F, .43 * cos(A)), B, .03 - (sin(A) > 0 ? .34 : .24) * sin(A)), sideB, m * (.33 + .08 * out)), [el, ha] = reach(j['sh' + s], mul(x, d), c, hang, w[d > 0 ? 0 : 1]), q = step3(off, 1.12, st);
          const h = lerp(lerp(row, lie(.15, .032 + arc, m * wide), press), ha, q), e = lerp(add(add(add(j['sh' + s], sideB, m * (.3 - .12 * press)), B, .1 + .3 * out * (1 - press)), F, -.3 * press), el, q); S.soft['ha' + s] = {p: h, v: null, was: h}; S.soft['el' + s] = {p: e, v: null, was: e}; hold(j, s, h, e); const l = norm(sub(j['ha' + s], j['el' + s])), flat = press * (1 - step3(off, off + .16, st)); j['hd' + s] = norm(lerp(l, add(F, sideB, m * .18), flat)); j['pm' + s] = norm(add(mul(B, -1), F, -.9 * (1 - press) * max(0, sin(A)))); j['curl' + s] = mix(j['curl' + s], .05, flat); });
      } else { arm(S, j, 'F', x, c, hang, w[0], hz, dt); arm(S, j, 'B', mul(x, -1), c, hang, w[1], hz * .92, dt); S.skim = ['F', 'B'].map(s => skim(j, s, sunk)).filter(Boolean); }
      const firm = step3(1.2, 1.9, st);
      [['B', 0, ab, toesB, [.46, .72], .1, add(add(mul(toeB, .8), f, .6 - .5 * walks), U, .1)], ['F', 1, af, toesF, [.48, .8], .13, add(toeF, f, .12)]].forEach(([s, i, an, toe, [t0, t1], lift, pole]) => {
        if (low0) { const go = step3(t0, t1, st), v = sub(add(lerp(add(lie(low0[0] - .77, .085 + .05 * max(0, sin(R.stroke * 4 * PI + i * PI)) * (1 - step3(0, .2, st))), sideB, i ? -.09 : .09), an, go), B, lift * sin(PI * go)), j['hi' + s]), l = len(v), far = (L.thigh + L.shin) * .995; an = add(j['hi' + s], v, min(1, far / l)); pole = lerp(mul(B, -.4), pole, step3(.4, .7, st)); }
        foot(j, s, an, toe, j.sole, pole, firm); }); return j;
    }
    function paddle(dt, j, right, f, sideB) {      // standing on a big one with a paddle: the whole back pulls, the arms only hold on
      const B = R.B, U = R.U, t = S.t, a = R.stroke * 2 * PI, pull = .5 - .5 * cos(a), reachy = mix(1, -.55, pull), dip = max(0, sin(a)); j.seat = norm(add(U, f, .12 + .22 * dip));
      const ab = add(add(deck(-.12), B, L.ankle), sideB, .17), af = add(add(deck(-.12), B, L.ankle), sideB, -.17), cr = .04 + .2 * dip, T = norm(add(add(U, f, .1 + .34 * max(0, reachy)), right, .07 * dip)); j.hip = add(add(lerp(ab, af, .5), U, mix(.775, .42, cr)), f, -.04 - .1 * cr); j.chest = add(j.hip, T, L.back); j.rib = norm(add(add(T, U, .12), f, .1));
      const y = .5 * reachy, out = add(mul(right, -cos(y)), f, -sin(y)); j.look = norm(add(add(f, U, -.1), right, .12 * sin(t * .4))); frameOf(S, j, {U, out, wide: mul(right, -1)}, dt); j.go = [R.vx, R.vy, R.vz];
      const low = add(add(add(R.O, R.F, .1 + .62 * reachy), sideB, S.b.w * .5 + .09), [0, 1, 0], .16 - .4 * step3(0, .45, sin(a)) + .12 * max(0, -sin(a))), top = add(add(add(j.chest, right, .06), f, .34 + .05 * reachy), U, .19 - .08 * dip), d = norm(sub(low, top)), hang = -.55, far = sub(j.shB, top), along = dot(far, d), off = len(add(far, d, -along)), at = clamp(along + sqrt(max(0, .29 - off * off)), .36, .76);      // the lower hand holds on where the arm gets to
      j.curlF = j.curlB = 1; hold(j, 'F', top, add(j.shF, U, .1)); grip(j, 'F', add(top, d, .02), right, add(add(j.shF, right, -.35), U, hang * .3)); hold(j, 'B', add(top, d, at), add(j.shB, U, -.4)); grip(j, 'B', add(top, d, at), mul(d, -1), add(add(j.shB, right, .3), U, hang)); j.shaft = [top, low, d];
      const toe = square(add(f, right, .12), B), toe2 = square(add(f, right, -.12), B); foot(j, 'B', ab, toe, B, add(toe, U, .1)); foot(j, 'F', af, toe2, B, add(toe2, U, .1)); return j;
    }
    // a day to stay ashore: somebody on the beach with the board in the sand, who looks at it all and shakes the head
    function watch(dt) {
      const t = S.T, O = S.stand, U = [0, 1, 0], sea = [0, 0, -1], j = {sole: U, look: sea, go: [0, 0, 0]}, u = t % 11, shade = step3(.3, 1.1, u) * (1 - step3(4.2, 5, u)), no = step3(5, 5.4, u) * (1 - step3(7.4, 8, u)), sway = .035 * sin(t * .55), a = .1 * sin(t * .4);
      const f = [cos(a), 0, sin(a)], ahead = [sin(a), 0, -cos(a)], side = mul(f, -1); j.hip = add(add(O, U, .876 - .003 * sin(t * 1.6)), side, -.055 + sway); j.seat = norm(add(add(U, side, .09), ahead, .05)); j.chest = add(add(j.hip, U, L.back - .002 + .003 * sin(t * 1.6)), ahead, .005); j.chest = add(j.chest, side, -sway * .7 + .02); j.rib = norm(add(add(U, side, -.05), ahead, -.04 + .02 * sin(t * 1.6)));
      const turn = .55 * no * sin((u - 5) * 7.2) + .3 * sin(t * .33) * (1 - no); j.look = norm(add(add(ahead, f, turn), U, -.06 - .1 * no)); frameOf(S, j, {U, out: side, wide: side}, dt);
      const [e1, h1] = reach(j.shF, side, ahead, U, [36, -14, 96, -8]), brow = add(add(j.head, ahead, .15), U, .085), h = lerp(h1, add(brow, side, .13), shade); hold(j, 'F', swing(S, 'haF', h, 2, .75, dt), lerp(e1, add(add(j.shF, side, .4), U, .05), shade)); j.hdF = norm(lerp(add(mul(side, -.8), U, -.6), add(mul(side, -1), ahead, .15), shade)); j.pmF = lerp(add(mul(side, -.6), ahead, -.7), add(mul(U, -1), ahead, .2), shade);
      const rail = add(add(add(O, f, .5), U, 1.24), ahead, .05); hold(j, 'B', add(rail, f, -.13), add(add(j.shB, U, -.5), f, .3)); j.hdB = norm(add(f, U, .35)); j.pmB = add(mul(ahead, .3), U, -1);
      foot(j, 'F', add(add(O, side, .13), U, L.ankle), norm(add(ahead, side, .25)), U, ahead); foot(j, 'B', add(add(add(O, side, -.14), U, L.ankle), ahead, .06), norm(add(ahead, side, -.35)), U, add(ahead, side, -.3)); return j;
    }
    return {S, R, set(f, trouble, fresh, cause) { goal = aim(f); if (fresh) Object.assign(S, goal); S.trouble = trouble; const c = cause && cause.length ? cause : [f.onshore > 11 && 'onshore+', f.offshore > 20 && 'offshore+', f.size > 2.4 && 'size+', f.period > 13 && 'period+'].filter(Boolean); S.pool = c.flatMap(k => FALLS[k] ? [k] : WET[k] || []); if (S.b.loose && !c.some(k => FALLS[k])) S.pool.push('slide'); if (!S.pool.length) S.pool = ['catch']; if (f.felt != null) S.felt = f.felt; }, begin, step, pose, tail: () => { const p = add(R.O, R.F, -S.b.l * .4); return [p[0], arcAt(p[0], p[2])]; }, get rag() { return rag; }, get free() { return free; }, ground, peel, look3: (x, a) => { let i = 0; while (i < NS - 2 && ARC[i + 1] * S.H < a) i++; const s = (i + clamp((a / S.H - ARC[i]) / (ARC[i + 1] - ARC[i] || 1))) / (NS - 1), p = look(s, peel(x), S.hol), q = look(min(1, s + .01), peel(x), S.hol), h = S.H * tall(x); return {p: [x, p[1] * h + (S.H < .22 ? bump(x, a) : 0), p[0] * h], t: norm([0, q[1] - p[1], q[0] - p[0]])}; }};
  }

  /* ---- pictures ---- */
  const COL = {suit: rgb('#12191D'), arm: rgb('#1F5F6C'), short: rgb('#1E5F78'), sun: rgb('#F2A03D'), hair: rgb('#4A2C1D'), foot: rgb('#14262E'), line: rgb('#E8F0EE'), orange: rgb('#FF7A2B')};
  let bodyMesh = {}, sandM, sheetM, capM, dropM, wakeM, fanM, foamM, collarM; const FAN = 56, RIBS = 7, TRIBS = 9;
  const edges = {}, LIPS = [-1, 0, .05, .16, .3, .5, .72, 1];      // the collar: a little way onto the board, its edge, and out over the water
  const strip = (f, n, w) => { const at = []; for (let i = 0; i < n - 1; i++) for (let k = 0; k < w - 1; k++) { const q = i * w + k; at.push(q, q + 1, q + w, q + 1, q + w + 1, q + w); } gl.bindVertexArray(f.a); gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, gl.createBuffer()); gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, new Uint16Array(at), gl.STATIC_DRAW); gl.bindVertexArray(null); return f; };
  const pour = (f, a, n) => { gl.bindVertexArray(f.a); gl.bindBuffer(gl.ARRAY_BUFFER, f.b); gl.bufferData(gl.ARRAY_BUFFER, a, gl.STREAM_DRAW); gl.drawElements(gl.TRIANGLES, n, gl.UNSIGNED_SHORT, 0); };
  function setup() {
    P = {water: program(VS_WATER, FS_WATER), ripple: program(VS_FULL, FS_RIPPLE), lace: program(VS_FULL, FS_LACE), sky: program(VS_FULL, FS_SKY), sand: program(VS_SAND, FS_SAND), body: program(VS_BODY, FS_BODY), limb: program(VS_LIMB, FS_LIMB), person: program(HEAD + FIGURE.VS, HEAD + NOISE + LIGHT + 'uniform vec3 uMidL;' + SHADOW + FIGURE.PAINT), castP: program(HEAD + FIGURE.VS, HEAD + 'void main(){}'), castB: program(VS_BODY, HEAD + 'void main(){}'), drop: program(VS_DROP, FS_DROP), collar: program(VS_TRACK, FS_COLLAR), wake: program(VS_TRACK, FS_WAKE), foam: program(VS_WAKE, FS_FOAM), clot: program(VS_CLOT, FS_CLOT), fan: program(VS_FAN, FS_FAN), mist: program(VS_MIST, FS_MIST), veil: program(VS_FULL, FS_VEIL)};
    sheetM = mesh(sheet(), [3, 1]); sandM = mesh({v: new Float32Array([-60, 0, 60, 0, -60, 9, 60, 9, -60, 40, 60, 40]), i: new Uint16Array([0, 1, 2, 1, 3, 2, 2, 3, 4, 3, 5, 4])}, [2]); capM = mesh(capsule(), [4]); dropM = flow([4, 1, 3, 2]); wakeM = strip(flow([3, 4, 4]), 112, TRIBS); foamM = strip(flow([3, 4]), 7, 7); collarM = strip(flow([3, 4, 4]), EDGE, LIPS.length); fanM = strip(flow([3, 4]), FAN, RIBS); bodyMesh = {}; M.none = gl.createVertexArray();
    tex = gl.createTexture(); gl.bindTexture(gl.TEXTURE_2D, tex); gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA16F, NS, NB, 0, gl.RGBA, gl.FLOAT, TABLE); for (const [k, v] of [[gl.TEXTURE_MIN_FILTER, gl.LINEAR], [gl.TEXTURE_MAG_FILTER, gl.LINEAR], [gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE], [gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE]]) gl.texParameteri(gl.TEXTURE_2D, k, v);
    gl.enable(gl.DEPTH_TEST); gl.blendFunc(gl.ONE, gl.ONE_MINUS_SRC_ALPHA);
  }
  const TILE = 512; let tiles = null;
  // the mountains behind the slope: one strip of their picture each time it is asked for, or all of them at once
  const SUNNY = norm([-.7, .5, -.52]);
  function range(now) {
    if (hill.part >= FAR.parts) return true; const w = FAR.W / FAR.parts; gl.activeTexture(gl.TEXTURE6); if (!hill.far) { hill.far = gl.createTexture(); gl.bindTexture(gl.TEXTURE_2D, hill.far); gl.texStorage2D(gl.TEXTURE_2D, 5, gl.RGBA8, FAR.W, FAR.H); for (const [k, v] of [[gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE], [gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE], [gl.TEXTURE_MIN_FILTER, gl.LINEAR_MIPMAP_LINEAR]]) gl.texParameteri(gl.TEXTURE_2D, k, v); }
    gl.bindTexture(gl.TEXTURE_2D, hill.far); const f = gl.createFramebuffer(); gl.bindFramebuffer(gl.FRAMEBUFFER, f); gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, hill.far, 0); gl.viewport(0, 0, FAR.W, FAR.H); gl.disable(gl.DEPTH_TEST); blend(false); gl.enable(gl.SCISSOR_TEST); gl.bindVertexArray(M.none); use(hill.progs.range, {uSun: SUNNY});
    do { gl.scissor(hill.part++ * w, 0, w, FAR.H); gl.drawArrays(gl.TRIANGLES, 0, 3); } while (now && hill.part < FAR.parts); gl.disable(gl.SCISSOR_TEST); gl.enable(gl.DEPTH_TEST); gl.bindFramebuffer(gl.FRAMEBUFFER, null); gl.deleteFramebuffer(f); if (hill.part >= FAR.parts) gl.generateMipmap(gl.TEXTURE_2D); gl.activeTexture(gl.TEXTURE0); return hill.part >= FAR.parts;
  }
  function bake() {      // the two pictures, the first time the sea is drawn
    const more = gl.getExtension('EXT_texture_filter_anisotropic'), f = gl.createFramebuffer(); gl.bindFramebuffer(gl.FRAMEBUFFER, f); gl.viewport(0, 0, TILE, TILE); gl.disable(gl.DEPTH_TEST); blend(false); gl.bindVertexArray(M.none);
    tiles = ['ripple', 'lace'].map(k => { const t = gl.createTexture(); gl.activeTexture(gl.TEXTURE4); gl.bindTexture(gl.TEXTURE_2D, t); gl.texStorage2D(gl.TEXTURE_2D, 10, gl.RGBA8, TILE, TILE); gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, t, 0); use(P[k], {}); gl.drawArrays(gl.TRIANGLES, 0, 3); gl.generateMipmap(gl.TEXTURE_2D); gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR_MIPMAP_LINEAR); if (more) gl.texParameterf(gl.TEXTURE_2D, more.TEXTURE_MAX_ANISOTROPY_EXT, 4); return t; });
    gl.bindFramebuffer(gl.FRAMEBUFFER, null); gl.deleteFramebuffer(f); gl.enable(gl.DEPTH_TEST); gl.activeTexture(gl.TEXTURE0);
  }
  const U3 = [0, 1, 0];
  function light(grey) { return {uSun: norm([.05, .3, -.95]), uSunC: mul(lerp([1.5, 1.2, .86], [.42, .45, .48], grey), 1), uLow: lerp(rgb('#FFE3BF'), rgb('#C3CDCF'), grey), uHigh: lerp(rgb('#5FAFD6'), rgb('#72848D'), grey), uGrey: grey}; }
  // where a phone cannot keep up the picture gets fewer points, a quarter at a time; where that does not help (a saving mode that only allows thirty pictures a second) it gets them back
  const ease = {k: 1, back: 1, avg: 0, n: 0, was: 0, done: false};
  function pace(dt) { if (ease.done || !dt || dt > .2) return; ease.avg = ease.avg ? mix(ease.avg, dt, .04) : dt; if (++ease.n < 70) return; ease.n = 0; if (ease.was && ease.avg > ease.was * .9) { ease.k = ease.back; ease.done = true; return; } if (ease.avg > .0255 && ease.k > .5) { ease.was = ease.avg; ease.back = ease.k; ease.k *= .76; } else ease.was = 0; }
  const size = () => { const k = min(window.devicePixelRatio || 1, 2) * ease.k, w = Math.round(cv.clientWidth * k), h = Math.round(cv.clientHeight * k); if (w && (cv.width !== w || cv.height !== h)) { cv.width = w; cv.height = h; } };
  const blend = on => { on ? gl.enable(gl.BLEND) : gl.disable(gl.BLEND); gl.depthMask(!on); };
  const rod = base => (a, b, r0, r1, c, g = .1) => { use(P.limb, {...base, uP: a, uQ: b, uRad: [r0, r1], uC0: c, uGloss: g}); draw(capM); };
  // what somebody wears: which body, what is on the head, the colours, and how much of arms and legs is covered
  const bodies = {}, growing = {}, again = {};
  // a point of the body as tools/rider.mjs packs it
  const flesh = m => { const a = gl.createVertexArray(), b = gl.createBuffer(), e = gl.createBuffer(); gl.bindVertexArray(a); gl.bindBuffer(gl.ARRAY_BUFFER, b); gl.bufferData(gl.ARRAY_BUFFER, m.v, gl.STATIC_DRAW); [[3, gl.SHORT, false, 0], [2, gl.UNSIGNED_BYTE, true, 6], [4, gl.BYTE, true, 8], [4, gl.BYTE, true, 12], [2, gl.UNSIGNED_SHORT, true, 16], [4, gl.UNSIGNED_BYTE, false, 20], [4, gl.UNSIGNED_BYTE, true, 24]].forEach(([n, t, z, o], i) => { gl.enableVertexAttribArray(i); gl.vertexAttribPointer(i, n, t, z, FIGURE.STEP, o); }); gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, e); gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, m.i, gl.STATIC_DRAW); gl.bindVertexArray(null); return {a, n: m.i.length, parts: m.parts}; };
  const picture = i => { const t = gl.createTexture(); gl.activeTexture(gl.TEXTURE2); gl.bindTexture(gl.TEXTURE_2D, t); gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, i); gl.generateMipmap(gl.TEXTURE_2D); gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR_MIPMAP_LINEAR); gl.activeTexture(gl.TEXTURE0); return t; };
  function grown(what, now, ms = raf ? 13 : 8) {      // body and head come over the net, helmet and boots are made: one thing at a time, a few milliseconds of it
    for (const k of ['head', what]) if (!bodies[k]) { const m = FIGURE.here[k], p = FIGURE.here['maps ' + k]; if (!m || !p) { if (!(performance.now() < again[k])) { again[k] = performance.now() + 5000; for (const f of [FIGURE.load, FIGURE.maps]) f(k).catch(() => {}); } return false; } bodies[k] = {...flesh(m), maps: p.map(picture)}; if (!now) return false; }
    const w = what + ' on'; if (bodies[w]) return true; const g = growing[w] = growing[w] || FIGURE.grow(what), t = performance.now(); let r; do r = g.next(); while (!r.done && (now || performance.now() - t < ms)); if (!r.done) return false;
    bodies[w] = flesh(r.value); delete growing[w]; return true;
  }
  // what the sun sees of them: drawn from its side into a picture of depths before anything that looks it up. `rides`: [mesh, place, along, up, across] of the board or skis
  const SHADE_N = 768; let castT = null, castF = null;
  function cast(j, wear, rides, sun, mid, wide) {
    grown(wear.body, true); if (!castT) { castT = gl.createTexture(); gl.activeTexture(gl.TEXTURE1); gl.bindTexture(gl.TEXTURE_2D, castT); gl.texStorage2D(gl.TEXTURE_2D, 1, gl.DEPTH_COMPONENT24, SHADE_N, SHADE_N); for (const [k, v] of [[gl.TEXTURE_MIN_FILTER, gl.LINEAR], [gl.TEXTURE_MAG_FILTER, gl.LINEAR], [gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE], [gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE], [gl.TEXTURE_COMPARE_MODE, gl.COMPARE_REF_TO_TEXTURE], [gl.TEXTURE_COMPARE_FUNC, gl.LEQUAL]]) gl.texParameteri(gl.TEXTURE_2D, k, v); castF = gl.createFramebuffer(); gl.bindFramebuffer(gl.FRAMEBUFFER, castF); gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.DEPTH_ATTACHMENT, gl.TEXTURE_2D, castT, 0); gl.drawBuffers([gl.NONE]); }
    const f = mul(sun, -1), r = norm(cross(f, [0, 1, 0])), u = cross(r, f), k = 1 / wide, m = [r[0] * k, u[0] * k, f[0] / 4, 0, r[1] * k, u[1] * k, f[1] / 4, 0, r[2] * k, u[2] * k, f[2] / 4, 0, -dot(r, mid) * k, -dot(u, mid) * k, -dot(f, mid) / 4, 1], rows = FIGURE.bones(j), coat = wear.body === 'coat';
    gl.activeTexture(gl.TEXTURE1); gl.bindTexture(gl.TEXTURE_2D, null); gl.bindFramebuffer(gl.FRAMEBUFFER, castF); gl.viewport(0, 0, SHADE_N, SHADE_N); gl.clear(gl.DEPTH_BUFFER_BIT); use(P.castP, {uVP: m, uB: rows, uCut: wear.cut || [.545, .8], uGlove: 0, uBoot: 0, uWear: 0, uPart: 0}); for (const k of ['head', wear.body]) { gl.bindVertexArray(bodies[k].a); gl.drawElements(gl.TRIANGLES, bodies[k].n, gl.UNSIGNED_SHORT, 0); }
    for (const [b, o, x, y, z] of rides) { use(P.castB, {uVP: m, uO: o, uX: x, uY: y, uZ: z}); draw(b); } gl.bindFramebuffer(gl.FRAMEBUFFER, null); gl.viewport(0, 0, cv.width, cv.height); gl.bindTexture(gl.TEXTURE_2D, castT); gl.activeTexture(gl.TEXTURE0); return {uCast: 1, uFrom: m, uB: rows};
  }
  function person(base, wear) {
    const c = wear.paint, part = P.person.u.uPart[0], coat = wear.body === 'coat'; use(P.person, {...base, uC0: c[0], uC1: c[1], uC2: c[2], uC4: c[3], uC5: c[4], uWear: wear.kind, uCut: wear.cut || [.545, .8], uGlove: wear.gloves ? 1 : 0, uBoot: wear.boots ? 1 : 0, uWet: coat ? 0 : 1, uSkin: 2, uBump: 3});
    ['head', wear.body].forEach((k, i) => { const m = bodies[k]; m.maps.forEach((t, n) => { gl.activeTexture(gl.TEXTURE2 + n); gl.bindTexture(gl.TEXTURE_2D, t); }); gl.uniform1i(part, i ? coat ? 2 : 1 : 0); gl.bindVertexArray(m.a); gl.drawElements(gl.TRIANGLES, m.n, gl.UNSIGNED_SHORT, 0); }); gl.activeTexture(gl.TEXTURE0);
    const m = bodies[wear.body + ' on']; gl.uniform1i(part, 3); gl.bindVertexArray(m.a); for (const p of wear.boots && !coat ? ['boots', ...wear.on] : wear.on) gl.drawElements(gl.TRIANGLES, m.parts[p][1], gl.UNSIGNED_SHORT, m.parts[p][0] * 2);
  }
  // by how cold it feels: gloves and boots, a full suit, a short one, or only shorts
  const suitFor = felt => { const f = felt == null ? 14 : felt, c = f > 23 ? [COL.short, COL.sun, COL.line, COL.hair, COL.foot] : [COL.suit, COL.arm, COL.line, COL.hair, COL.foot]; return {body: 'suit', kind: 0, paint: c, on: [], gloves: f < 9.5, boots: f < 14, cut: f > 23 ? [-1, .3] : f > 19 ? [.2, .3] : [.545, .8]}; };
  const RAIN = {body: 'coat', kind: 2, on: ['beanie'], gloves: false, boots: true, paint: ['#F0B429', '#E8A317', '#16323D', '#2B6F7C', '#243B47'].map(rgb)};
  function ashore(base, v) {      // the one who looked and stayed out of it
    const {S} = W, O = S.stand, b = BOARDS.Shortboard, j = W.pose(W.dt || 0), c = b.paint.map(rgb), up = norm([.06, 1, .1]), face = square([-.25, 0, 1], up), at = add(add(O, up, b.l * .43), [.62, 0, -.05]), sun = [-base.uSun[0], 0, -base.uSun[2]];
    use(P.sand, {...base, tF: 5, uEdge: S.edge, uT: S.T, uB0: O, uB1: add(O, [.62, 0, -.05]), uB2: add(O, sun, 1.6)}); draw(sandM); if (!bodyMesh.Shortboard) bodyMesh.Shortboard = mesh(boardMesh(b), [3, 3, 3]); Object.assign(base, cast(j, RAIN, [[bodyMesh.Shortboard, at, up, face, cross(up, face)]], base.uSun, add(O, U3, .9), 1.35));
    use(P.body, {...base, uO: at, uX: up, uY: face, uZ: cross(up, face), uC0: c[0], uC1: c[1], uC2: c[2], uPaint: 1}); draw(bodyMesh.Shortboard); person(base, RAIN);
  }
  function seaDraw() {
    const {S, R} = W, asp = cv.width / cv.height, tan = Math.tan(15 * PI / 180) * max(1, 1.18 / asp) , H = S.camH, big = S.b.l > 2.5 ? .7 : 0;
    const dist = 5.7 + 2.75 * H + big, yaw = .36 + over.yaw, tilt = .15 + .02 * H + over.tilt, at = [S.cam - S.off * H - .1, .62 + .42 * H - (S.sink || 0), S.mode === 'empty' ? .2 * H : S.az == null ? R.z * .55 : S.az], eye = add(at, [sin(yaw) * cos(tilt) * dist, sin(tilt) * dist, cos(yaw) * cos(tilt) * dist]); eye[1] = max(eye[1], .55);
    if (S.mode === 'empty') { const O = S.stand, a = -.42 + over.yaw, d = 5.5 * max(1, .82 / asp); at.splice(0, 3, O[0] - .24 * min(1, asp), O[1] + 1.2, O[2] - 1.2); eye.splice(0, 3, at[0] + sin(a) * d, at[1] + .35 + over.tilt * 3, at[2] + cos(a) * d); }
    if (want.near) { const m = add(R.O, [0, .95, 0]), d = norm(sub(eye, at)), y = want.from || 0; at.splice(0, 3, ...m); eye.splice(0, 3, ...add(m, spin(d, [0, 1, 0], y), want.near)); }
    const v = view(eye, at, tan, asp), L = light(S.grey), mids = lerp(rgb('#2D9A98'), rgb('#6E8B90'), S.grey), wave = {tW: 0, tR: 4, tF: 5, uH: S.H, uHol: S.hol, uPx: S.px, uLs: S.H * .8 + .8, uT: S.T, uC: S.c, uA: S.amp, uM: S.mess, uL: S.lump, uRx: R.x, uCl: S.clear}, tint = (a, b, c) => lerp(lerp(rgb(a), rgb(b), S.grey), rgb(c), .8 * S.mess);
    if (!tiles) bake(); gl.activeTexture(gl.TEXTURE4); gl.bindTexture(gl.TEXTURE_2D, tiles[0]); gl.activeTexture(gl.TEXTURE5); gl.bindTexture(gl.TEXTURE_2D, tiles[1]);
    gl.viewport(0, 0, cv.width, cv.height); blend(false); gl.clear(gl.DEPTH_BUFFER_BIT | gl.COLOR_BUFFER_BIT); gl.activeTexture(gl.TEXTURE0); gl.bindTexture(gl.TEXTURE_2D, tex);
    gl.depthFunc(gl.LEQUAL); use(P.sky, {...L, uF: v.f, uR: v.r, uU: v.u, uTan: [tan * asp, tan], uT: S.T}); gl.bindVertexArray(M.none); gl.depthMask(false); gl.drawArrays(gl.TRIANGLES, 0, 3); gl.depthMask(true);
    const O = W.free ? W.free.o : R.O, F = W.free ? W.free.F : R.F, B = W.free ? W.free.N : R.B, hide = S.mode === 'empty', tip = [L.uSun[0] * -1.5, 0, L.uSun[2] * -1.5], dry = S.mode === 'down' ? 1 - step3(0, .22, S.t - S.fell) : 1, edge = edges[W.name] || (edges[W.name] = {hull: hullOf(S.b), at: edgeOf(S.b)});
    use(P.water, {...L, ...wave, uVP: v.m, uX: S.cam, uShore: S.mode === 'empty' ? S.edge : 1e5, uEye: eye, uB0: add(O, F, -S.b.l * .4), uB1: add(O, F, S.b.l * .4), uB2: [O[0] + tip[0], O[1] - .25, O[2] + tip[2]], uGone: hide ? 1 : 0, uDry: hide || S.H < .02 ? 0 : dry, uLen: S.b.l, uNotch: S.b.tail === 'swallow' ? .1 : 0, uO: O, uF: F, uB: B, uHull: edge.hull, uWind: S.wind, uDeep: tint('#0B4552', '#33535A', '#41544F'), uMid: tint('#188C92', '#547C80', '#6B7F72'), uThin: tint('#7DE8CB', '#9DC4BC', '#A8B59C')}); draw(sheetM);
    const base = {...L, uVP: v.m, uEye: eye, uMidL: mids};
    if (hide) ashore(base, v); else {
      if (!bodyMesh[W.name]) bodyMesh[W.name] = mesh(boardMesh(S.b), [3, 3, 3]); const c = S.b.paint.map(rgb), j = W.pose(W.dt || 0), wear = suitFor(S.felt); Object.assign(base, cast(j, wear, [[bodyMesh[W.name], O, F, B, cross(F, B)]], L.uSun, lerp(j.hip, lerp(j.anF, j.anB, .5), .4), 1.5));
      use(P.body, {...base, uO: O, uX: F, uY: B, uZ: cross(F, B), uC0: c[0], uC1: c[1], uC2: c[2], uPaint: 1}); draw(bodyMesh[W.name]);
      const limb = rod(base); person(base, wear);
      if (j.shaft) { const [a, b, d] = j.shaft; limb(add(a, d, -.03), b, .016, .016, COL.foot, .6); limb(add(b, d, .02), add(b, d, .3), .045, .075, COL.orange, .5); }
      if (W.free) { const a = j.anB, b = add(O, F, -S.b.l * .46); let p = a; for (let i = 1; i <= 7; i++) { const t = i / 7, q = add(lerp(a, b, t), [0, -.5 * t * (1 - t) * clamp(2.4 - len(sub(a, b)), 0, 1.4) + .06 * sin(t * 9 + S.t * 3), .1 * sin(t * 7)]); limb(p, q, .009, .009, COL.foot, .5); p = q; } }
      const white = mul(lerp(L.uLow.map(x => Math.pow(x, .45)), [1, 1, 1], .8), 1 - .1 * S.grey), far = ARC[Math.round(.585 * (NS - 1))] * S.H, track = S.trail.slice(); if (track.length && S.mode === 'go') { const [x, a] = W.tail(), l = track[0]; if (hypot(x - l.x, a - l.a) > .02) track.unshift({...l, x, a, t: 0, at: R.run}); }
      const n = min(112, track.length), sea = {uDeep: tint('#0B4552', '#33535A', '#41544F'), uMid: tint('#188C92', '#547C80', '#6B7F72')};
      if (n > 2) { const a = new Float32Array(n * TRIBS * 11), on = track.map(p => W.look3(p.x, p.a)); let o = 0, before = null; for (let i = 0; i < n; i++) { const p = track[i], g = on[i], old = p.t / 2.6, gone = (1 - old * old) * step3(0, .14 * S.H + .04, far - p.a + (S.H < .22 ? 9 : 0)), k = p.k * gone, w = p.w * (.45 + .6 * step3(0, .3, p.t) + p.t * .36), high = gone * exp(-p.t * 2.6) * .15 * p.k * step3(0, .05, p.t); let nm = norm(cross([1, 0, 0], g.t)); if (nm[1] < 0) nm = mul(nm, -1); const way = sub(on[max(0, i - 3)].p, on[min(n - 1, i + 3)].p); let out = norm(cross(way, nm)); if (before) out = norm(lerp(before, dot(out, before) < 0 ? mul(out, -1) : out, .4)); before = out;
        for (let r = 0; r < TRIBS; r++) { const s = r / (TRIBS - 1) * 2 - 1, u = (abs(s) - .55) / .2, e = exp(-u * u), side = high * (1 + (p.o || 0) * s * 1.1), rise = side * e, lean = rise * -2 * u / .2 * Math.sign(s) / (w * .5), q = add(add(g.p, out, s * w * .5), nm, .025 + rise), nn = norm(add(nm, out, -clamp(lean, -1.6, 1.6))); a.set([...q, s, p.at * 1.1, k * step3(-.06, .06, p.t), old, ...nn, clamp(high * 9)], o); o += 11; } }
        blend(true); use(P.wake, {...L, ...sea, uVP: v.m, uC0: white, uEye: eye}); pour(wakeM, a, (n - 1) * (TRIBS - 1) * 6); blend(false); }
      if (dry > 0 && S.H > .02) { blend(true); use(P.collar, {...L, ...sea, uVP: v.m, uC0: white, uEye: eye}); pour(collarM, collar(edge.at, O, F, B, dry), (EDGE - 1) * (LIPS.length - 1) * 6); blend(false); }
      blend(true); for (const f of S.foams) { const a = new Float32Array(49 * 7), r = f.r * (.5 + .9 * (1 - exp(-f.t * 2.2)) + .12 * f.t); for (let i = 0; i < 49; i++) { const u = i % 7 / 3 - 1, w = floor(i / 7) / 3 - 1, x = f.x + u * r, z = f.z + w * r; a.set([x, W.ground(x, z) + .035, z, u, w, f.seed + .98 * step3(0, .12, f.t), f.t / 3.4], i * 7); } use(P.foam, {uVP: v.m, uC0: white}); pour(foamM, a, 216); }
      // the crown: its rim left the water first, its foot is leaving it now
      for (const c of S.crowns) { const N = 45, a = new Float32Array(N * RIBS * 7), t = c.t, h = sqrt(c.how); let o = 0; for (let i = 0; i < N; i++) { const q = i / (N - 1) * 2 * PI, x = cos(q), z = sin(q), f = 1 + .2 * sin(q * 7 + c.seed) + .16 * sin(q * 12 + c.seed * 3); for (let k = 0; k < RIBS; k++) { const m = k / (RIBS - 1), age = m * t, left = t - age, r = .2 * c.how + 1.1 * h * left * .7 + 1.5 * h * age, up = 3.9 * h * f * exp(-3 * left) * age - G / 2 * age * age; a.set([c.p[0] + x * r + c.go[0] * age, c.p[1] + max(-.05, up), c.p[2] + z * r + c.go[2] * age, m, t / .72, q * 1.3 + c.seed, 1], o); o += 7; } } use(P.fan, {uVP: v.m, uC0: white, uC1: mids}); pour(fanM, a, (N - 1) * (RIBS - 1) * 6); } blend(false);
      for (const l of S.fans) if (l.length > 2) { const a = new Float32Array(l.length * RIBS * 7); let o = 0; for (const p of l) { const g = W.look3(p.x, min(p.a, far)).p, t = p.t, much = p.k * step3(0, .22 * S.H + .05, far - p.a + .1); for (let k = 0; k < RIBS; k++) { const m = k / (RIBS - 1), up = m * p.v[1] * t - G / 2 * t * t; a.set([g[0] + p.v[0] * m * t, g[1] + max(.01, up), g[2] + p.v[2] * m * t, m, t / .62, p.at, much], o); o += 7; } }
        blend(true); use(P.fan, {uVP: v.m, uC0: white, uC1: mids}); pour(fanM, a, (l.length - 1) * (RIBS - 1) * 6); blend(false); }
    }
    torn(v, lerp([1, .985, .96], [.88, .92, .93], S.grey), lerp([.7, .8, .82], [.62, .69, .71], S.grey), tan, L.uSun);
    fly(v, lerp([1, .99, .97], [.88, .92, .93], S.grey), tan); airs(v, eye, L, lerp([1, .98, .94], [.86, .9, .91], S.grey), lerp([.72, .83, .86], [.62, .7, .72], S.grey), asp, tan, 1);
  }
  const rim = new Float32Array(EDGE * LIPS.length * 11);
  function collar(at, O, F, B, dry) {      // for every point of the board's edge: how deep it is in the water, and what that water does
    const {S, R} = W, side = cross(F, B), wetEdge = [], nm = R.N || [0, 1, 0], acc = R.S * R.w || 0, fast = S.mode === 'go' || S.mode === 'down' ? clamp((R.S - 1) / 6) : .12, hard = clamp((abs(acc) - 2) / 10) * fast, off = acc > 0 ? -1 : 1; let o = 0;
    for (const e of at) { const p = add(add(add(O, F, e.a), B, e.y), side, e.u), go = norm(add(mul(F, e.na), side, e.nu)), aft = clamp(.5 - e.a / S.b.l), wide = .1 + .16 * aft * fast + .16 * hard + .05 * fast, q = add(p, go, wide), g0 = W.ground(p[0], p[2]), g1 = W.ground(q[0], q[2]), deep = g0 - p[1], wet = step3(-.07, .015, deep) * dry, bow = max(0, e.na), sunk = clamp(deep / .09);
      const rise = wet * (.012 + fast * (.018 + .11 * bow + .05 * sunk * (.4 + .6 * aft)) + hard * (e.u * off > 0 ? .1 : .05) * (.3 + .7 * aft)), k = wet * clamp(fast * (.34 + .7 * bow + .34 * sunk + .3 * aft) + hard * .5);
      if (k > .12) wetEdge.push([p[0], max(p[1], g0 + rise * .8), p[2], go, k, sunk]);
      LIPS.forEach(m => { const inn = m < 0, u = max(0, m), f = u < .16 ? step3(0, .16, u) : (1 - (u - .16) / .84) ** 2, r = inn ? add(add(p, go, -.03 - .08 * sunk * k), B, .02 + S.b.t * .5) : [p[0] + go[0] * wide * u, m === 0 ? p[1] - .008 : mix(g0, g1, u) + rise * f + .006, p[2] + go[2] * wide * u], n = norm(add(nm, go, inn ? 0 : u < .1 ? -1.1 : 1.6 * rise / wide * (1 - u) * 2)); rim[o] = r[0]; rim[o + 1] = r[1]; rim[o + 2] = r[2]; rim[o + 3] = m; rim[o + 4] = e.run * (e.u < 0 ? -1 : 1) - (R.run || 0) * .8; rim[o + 5] = k; rim[o + 6] = step3(0, .02, deep) * dry; rim[o + 7] = n[0]; rim[o + 8] = n[1]; rim[o + 9] = n[2]; rim[o + 10] = clamp(rise * 8); o += 11; }); }
    R.wet = S.mode === 'go' ? wetEdge : null; return rim;
  }
  function torn(v, white, dark, tan, sun) { const [a, n] = clots.list(); if (!n) return; const s = [dot(sun, v.r), dot(sun, v.u)], m = hypot(...s) || 1; blend(true); use(P.clot, {uVP: v.m, uC0: white, uC1: dark, uPx1: cv.height / tan / 2, uHalf: [cv.width / 2, cv.height / 2], uS: [s[0] / m, s[1] / m]}); gl.bindVertexArray(dropM.a); gl.bindBuffer(gl.ARRAY_BUFFER, dropM.b); gl.bufferData(gl.ARRAY_BUFFER, a.subarray(0, n * 10), gl.STREAM_DRAW); gl.drawArrays(gl.POINTS, 0, n); blend(false); }
  // the mist and the light in the air, over all the rest
  function airs(v, eye, L, white, dark, asp, tan, veil) {
    if (!tiles) bake(); const [a, n] = mists.list(), s = [dot(L.uSun, v.r), dot(L.uSun, v.u)], m = hypot(...s) || 1; blend(true);
    if (n) { use(P.mist, {uVP: v.m, uEye: eye, tF: 5, uC0: white, uC1: dark, uPx1: cv.height / tan / 2, uS: [s[0] / m, s[1] / m]}); gl.bindVertexArray(dropM.a); gl.bindBuffer(gl.ARRAY_BUFFER, dropM.b); gl.bufferData(gl.ARRAY_BUFFER, a.subarray(0, n * 10), gl.STREAM_DRAW); gl.drawArrays(gl.POINTS, 0, n); }
    gl.disable(gl.DEPTH_TEST); use(P.veil, {...L, uF: v.f, uR: v.r, uU: v.u, uTan: [tan * asp, tan], uT: W.S.T, uVeil: veil}); gl.bindVertexArray(M.none); gl.drawArrays(gl.TRIANGLES, 0, 3); gl.enable(gl.DEPTH_TEST); blend(false);
  }
  function fly(v, col, tan, ground) { const [a, n] = drops.list(ground); if (!n) return; blend(true); use(P.drop, {uVP: v.m, uC0: col, uPx1: cv.height / tan / 2, uHalf: [cv.width / 2, cv.height / 2], uSh: .02 * rate}); gl.bindVertexArray(dropM.a); gl.bindBuffer(gl.ARRAY_BUFFER, dropM.b); gl.bufferData(gl.ARRAY_BUFFER, a.subarray(0, n * 10), gl.STREAM_DRAW); gl.drawArrays(gl.POINTS, 0, n); blend(false); }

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
  const ROLL = [[.11, .07, 0, .5], [-.19, .16, 2.1, .26], [.37, -.13, 4.2, .11], [.6, .41, 1.2, .05]];
  const rollAt = (x, d) => ROLL.reduce((a, [k, m, f, h]) => a + h * sin(x * k + d * m + f), 0), TRACK = 512, CELL = .2;
  const SNOW = `
uniform sampler2D tTr; uniform float uT, uFresh, uFirm, uSlush, uBare, uD, uTwo;
float roll(vec2 p){ return ${ROLL.map(([k, m, f, h]) => `${h.toFixed(3)} * sin(p.x * ${k.toFixed(3)} + p.y * ${m.toFixed(3)} + ${f.toFixed(2)})`).join(' + ')}; }
// the line that was skied: its place across the slope for every step down it, how deep, how wide; x: how deep here, y: loose snow beside it
float broad = 0.;
vec4 mark(float k){ return texelFetch(tTr, ivec2(int(mod(k, ${TRACK}.)), 0), 0); }
vec2 line(vec2 p){ float k = p.y / ${CELL.toFixed(2)}, i = floor(k), f = k - i; if (p.y > uD || p.y < uD - ${((TRACK - 6) * CELL).toFixed(1)}) return vec2(0); vec4 a = mark(i), b = mark(i + 1.), t = mix(a, b, f); if (a.y == 0. || b.y == 0. || abs(a.x - b.x) > 1.5) return vec2(0);
  vec4 c = mark(i - 1.), d = mark(i + 2.); float m0 = c.y == 0. || abs(c.x - a.x) > 1.5 ? b.x - a.x : .5 * (b.x - c.x), m1 = d.y == 0. || abs(d.x - b.x) > 1.5 ? b.x - a.x : .5 * (d.x - a.x), f2 = f * f, f3 = f2 * f; t.x = (2. * f3 - 3. * f2 + 1.) * a.x + (f3 - 2. * f2 + f) * m0 + (3. * f2 - 2. * f3) * b.x + (f3 - f2) * m1;
  float lean = 1. / sqrt(1. + pow(mix(m0, m1, f) / ${CELL.toFixed(2)}, 2.)), u = (p.x - t.x) * lean, w = t.z; broad = w; if (uTwo > .5) u = abs(u) - t.w; float g = exp(-pow(abs(u) / w, 2.6)), side = exp(-pow((abs(u) - w * 1.5) / (w * .7), 2.)); return vec2(g * t.y, side * t.y); }`;
  const VS_SNOW = HEAD + NOISE + SNOW + `
layout(location = 0) in vec2 a; uniform mat4 uVP; uniform vec2 uAt; out vec3 vP; out vec2 vQ;
void main(){ vec2 q = uAt + a; vec2 l = line(q); float h = roll(q) + (fbm(q * .55) - .5) * .3 * uFresh + (.12 * l.y - l.x) * smoothstep(.09, .2, broad) * smoothstep(-17., -7., a.y); vQ = q; vP = vec3(q.x, 0, 0) + vec3(0, ${(-SA).toFixed(5)}, ${CA.toFixed(5)}) * q.y + vec3(0, ${CA.toFixed(5)}, ${SA.toFixed(5)}) * h; gl_Position = uVP * vec4(vP, 1.); }`;
  /* The air of the mountain: the slope runs up to a crest that stands high over the eye, so the pale band above the ground begins there. `up`: the
     sky and the glow of the low sun in it; everything far takes its colour, the slope, the trees and the mountains behind, until they are one */
  const HEIGHT = `
uniform float uThick;
vec3 up(vec3 d){ float h = max(d.y - .34, 0.) * 1.7, s = max(dot(d, uSun), 0.), a = max(dot(normalize(d.xz + 1e-5), normalize(uSun.xz)), 0.); return mix(uLow, uHigh, 1. - exp(-h * 4.2)) + uSunC * (pow(s, 6.) * .07 + pow(s, 24.) * .17 + pow(s, 260.) * .7 + exp(-h * 9.) * pow(a, 9.) * .07) * (1. - uGrey * .9); }
vec3 away(vec3 V){ return up(normalize(vec3(-V.x, .385 * length(V.xz), -V.z))); }
float haze(float far){ return 1. - exp(-pow(max(far - 9., 0.) * .0135 * uThick, 1.35)); }
`;
  const TREES = 16;      // so many trees throw a shadow
  const FS_SNOW = HEAD + NOISE + LIGHT + HEIGHT + SNOW + `
in vec3 vP; in vec2 vQ; uniform vec3 uEye, uSunS; uniform vec4 uTree[${TREES}]; uniform sampler2D tR, tF; uniform highp sampler2DShadow uCast; uniform mat4 uFrom; out vec4 o;
float high(vec2 q, float fine){ vec2 l = line(q); float h = roll(q) + (fbm(q * .55) - .5) * .3 * uFresh - l.x + .14 * l.y + l.y * .22 * (vn(q * 9.) - .5);
  h += fine * (uFirm * (1. - uBare) * .0095 * smoothstep(.35, .62, fine) * sin(q.x * 58.) * (1. - smoothstep(0., .05, l.x)) * smoothstep(.0, .2, vn(q * .35) + .15) + (.05 * uSlush + .012) * (fbm(q * 3.1) - .5) + .012 * uFresh * vn(q * 14.)); return h; }
// the body and the skis keep the sun off the snow: their picture from the sun's side, softer the further it falls
float body(vec3 p){ vec3 q = (uFrom * vec4(p, 1.)).xyz * .5 + .5; if (q.x < 0. || q.y < 0. || q.x > 1. || q.y > 1.) return 1.; float r = .0016 + .008 * clamp(q.z - .5, 0., .5), s = 0.; q.z = min(q.z, .9996) - .003; for (int i = 0; i < 9; i++) { float a = float(i) * 2.4; s += texture(uCast, q + vec3(cos(a), sin(a), 0.) * r * sqrt(float(i))); } vec2 e = smoothstep(vec2(.5), vec2(.44), abs(q.xy - .5)); return mix(1., s / 9., e.x * e.y); }
// and the trees: long ones, and a hollow at the foot of each. x: how much of the sun is gone, y: how much of the sky
vec2 wood(vec2 p){ vec2 r = vec2(0.); vec3 u = vec3(0., ${(-SA).toFixed(5)}, ${CA.toFixed(5)}); vec2 g = u.xy - uSunS.xy * u.z / uSunS.z; float gg = dot(g, g), gl = sqrt(gg), n = vn(p * 1.3) * .5 + vn(p * 3.7) * .5; for (int i = 0; i < ${TREES}; i++) { vec4 t = uTree[i]; if (t.w <= 0.) break; float much = fract(t.w); t.w = floor(t.w) * .001; vec2 q = p - t.xy; float y = dot(q, g) / gg, k = y / t.z, w = t.w * (1. - k) * (.72 + .5 * n), d = abs(q.x * g.y - q.y * g.x) / gl, soft = .06 + .05 * max(y, 0.); if (k > .0 && k < 1.) r.x = max(r.x, smoothstep(w + soft, w - soft, d) * smoothstep(.0, .14, k) * smoothstep(1., .8, k) * much); r.y = max(r.y, much * exp(-dot(q, q) / (t.w * t.w) * 1.3)); } return r; }
float glit(vec2 q, vec3 V, float far, float k){ vec2 c = floor(q * k), f = fract(q * k) - .5 - (h2(c) - .5) * .7; float h = h1(c + 7.), r = max(.09, k * far * .0011); return step(.9, h) * smoothstep(r, r * .3, length(f)) * pow(.5 + .5 * sin(h * 900. + dot(V, vec3(13., 17., 11.)) * 6.), 9.) * min(1., .012 / (r * r)); }
void main(){
  float far = length(uEye - vP), fine = exp(-far * .06), e = .02 + far * .0016; float h0 = high(vQ, fine); vec2 g = vec2(high(vQ + vec2(e, 0), fine) - h0, high(vQ + vec2(0, e), fine) - h0) / e; vec2 l = line(vQ);
  // the grain of it, and the small ridges a wind leaves
  vec4 r1 = texture(tR, vQ * vec2(.11, .2)), r2 = texture(tR, vQ.yx * .53 + .2); g += ((r1.xy - .5) * (.17 + .1 * uFresh) + (r2.xy - .5) * .12 * fine) * (1. - .75 * uFirm);
  vec3 D = vec3(0, ${(-SA).toFixed(5)}, ${CA.toFixed(5)}), U = vec3(0, ${CA.toFixed(5)}, ${SA.toFixed(5)}), n = normalize(U - vec3(1, 0, 0) * g.x - D * g.y), V = normalize(uEye - vP);
  vec2 w = wood(vQ); float d = dot(n, uSun), sun1 = (1. - w.x * .94) * body(vP), lit = smoothstep(-.06, .56, d) * mix(1., sun1, 1. - uGrey * .85);
  vec3 shadow = mix(vec3(.30, .43, .74), vec3(.56, .64, .75), uGrey), sun = mix(vec3(1.06, .98, .86), vec3(.80, .84, .89), uGrey); vec3 c = mix(shadow, sun, lit) * (.88 + .12 * n.y);
  // light goes into the snow and comes out again a little further on: blue in the depth of a track, warm where the sun stands behind an edge
  c = mix(c, c * vec3(.62, .76, .98), clamp(l.x * 2.2, 0., .5)); c = mix(c, c * vec3(.86, .87, .88), uSlush * .6); c *= 1. - .34 * w.y; float back = pow(max(dot(uSun, -V), 0.), 3.) * (1. - uGrey) * sun1; c += uSunC * back * (.05 + .16 * smoothstep(.0, .5, d));
  // bare ground where there is little snow
  float bare = uBare * smoothstep(.56, .68, fbm(vQ * vec2(.5, .8) + 11.)); c = mix(c, mix(vec3(.16, .12, .09), vec3(.30, .27, .2), vn(vQ * 7.)) * (.45 + .7 * lit), bare);
  float sp = pow(max(dot(reflect(-uSun, n), V), 0.), 22.); c += uSunC * sp * (.07 + .3 * uFirm + .2 * uSlush) * (1. - uGrey) * sun1;
  c += uSunC * (glit(vQ, V, far, 26.) + glit(vQ + 3.3, V, far, 61.)) * (3.6 + 6. * back) * (1. - uGrey) * (1. - bare) * sun1 * lit;
  c = mix(c, away(V), haze(far)); o = vec4(tone(c * .98), 1.); }`;
  /* The mountains behind, looked at once: a ray for every point of a long picture, over a land of peaks and gullies (noise that grows less where
     it is steep already, as water leaves it). What stays: how much sun a place gets (r), rock (g), how far it is (b), and whether there is a mountain (a) */
  const FAR = {x: -1.7, w: 3, y: .3, h: .5, W: 3072, H: 384, parts: 16};
  const FS_RANGE = HEAD + NOISE + `in vec2 v; uniform vec3 uSun; out vec4 o;
vec3 nd(vec2 p){ vec2 i = floor(p), f = p - i, u = f * f * f * (f * (f * 6. - 15.) + 10.), k = 30. * f * f * (f * (f - 2.) + 1.); float a = h1(i), b = h1(i + vec2(1, 0)), c = h1(i + vec2(0, 1)), d = h1(i + 1.), e = a - b - c + d; return vec3(a + (b - a) * u.x + (c - a) * u.y + e * u.x * u.y, k * vec2(b - a + e * u.y, c - a + e * u.x)); }
float land(vec2 p, int n){ float a = 0., b = 1.; vec2 d = vec2(0.); for (int i = 0; i < n; i++) { vec3 k = nd(p); d += k.yz; a += b * k.x / (1. + dot(d, d)); b *= .5; p = mat2(1.6, -1.2, 1.2, 1.6) * p; } return a; }
float rise(vec2 p, int n){ float t = length(p); return t * (.30 + .008 * t + .135 * smoothstep(-1., 8., t) * land(p * .8 + vec2(3.7, 1.3), n)); }
void main(){ float az = ${FAR.x.toFixed(2)} + (v.x * .5 + .5) * ${FAR.w.toFixed(2)}, el = ${FAR.y.toFixed(2)} + (v.y * .5 + .5) * ${FAR.h.toFixed(2)}, t = 1.9, was = t; vec2 a = vec2(sin(az), -cos(az)); bool hit = false; for (int i = 0; i < 110; i++) { if (rise(a * t, 5) > el * t) { hit = true; break; } was = t; t *= 1.0152; } if (!hit) { o = vec4(.5, 0., 1., 0.); return; }
  for (int i = 0; i < 6; i++) { float m = (was + t) * .5; if (rise(a * m, 6) > el * m) t = m; else was = m; } vec2 p = a * t; float e = .0035 * t, h = rise(p, 9); vec3 n = normalize(vec3(h - rise(p + vec2(e, 0), 9), e, h - rise(p + vec2(0, e), 9)));
  float s = 1.; for (int i = 1; i < 22; i++) { float k = .035 * float(i) * (1. + .06 * float(i)); s = min(s, smoothstep(-.02, .02, h + uSun.y * k + .012 - rise(p + uSun.xz * k, 5))); }
  float rock = smoothstep(.60, .47, n.y + .3 * (vn(p * 21.) - .5) + .16 * (vn(p * 60.) - .5)); o = vec4(clamp(dot(n, uSun) * 1.25 + .1, 0., 1.) * s, rock, (t - 1.9) / 8., 1.); }`;
  const FS_PEAKS = HEAD + NOISE + LIGHT + HEIGHT + `in vec2 v; uniform vec3 uF, uR, uU; uniform vec2 uTan; uniform float uT; uniform sampler2D tM; out vec4 o;
void main(){ vec3 d = normalize(uF + uR * v.x * uTan.x + uU * v.y * uTan.y); float az = atan(d.x, -d.z), el = d.y / length(d.xz); vec3 a = up(d), c = a + uSunC * smoothstep(.99955, .99975, dot(d, uSun)) * 1.6 * (1. - uGrey);
  float k = smoothstep(.52 - .24 * uGrey, .95 - .22 * uGrey, fbm(vec2(az * 2.6 + uT * .008, el * 8. + az))) * smoothstep(.4, .62, el); c = mix(c, mix(vec3(1.02, .99, .95), uLow * .82, uGrey * .7) + uSunC * pow(max(dot(d, uSun), 0.), 10.) * .3 * (1. - uGrey), k * .55);
  vec2 q = vec2((az - ${FAR.x.toFixed(2)}) / ${FAR.w.toFixed(2)}, (el - ${FAR.y.toFixed(2)}) / ${FAR.h.toFixed(2)}); if (q.y < .995) { vec4 m = texture(tM, vec2(q.x, max(q.y, .004))); float low = smoothstep(.41, .35, el); float lit = mix(m.r, .5, uGrey * .8);
    vec3 snow = mix(vec3(.34, .47, .78), vec3(1.1, .99, .84), lit), rock = mix(vec3(.13, .18, .30), vec3(.46, .40, .37), lit); snow = mix(snow, vec3(.74, .79, .86) * (.8 + .4 * lit), uGrey * .8); vec3 h = mix(snow, rock, m.g * .82);
    float veil = 1. - exp(-(.10 + .62 * m.b) * uThick) ; veil = max(veil, exp(-max(el - .41, 0.) * 26.) * mix(.92, 1., low)); c = mix(c, mix(h, away(-d), veil), max(m.a, low)); }
  o = vec4(tone(c), 1.); }`;
  // a branch: needles along its edge, snow on its back. vM: across, out from the trunk, 1 for the trunk
  const FS_PINE = HEAD + NOISE + LIGHT + HEIGHT + `uniform vec3 uMidL; uniform float uGone; ` + SHADE + `in vec3 vP, vN, vM; out vec4 o; void main(){ vec3 n = normalize(vN), V = normalize(uEye - vP), c; float far = length(uEye - vP), al = 1., in_ = 1.; if (vM.z > .5) c = vec3(.055, .04, .034); else {
    float w = vM.y, saw = abs(fract(w * 13. + abs(vM.x) * 1.6) - .5) * 2., edge = pow(max(1. - w, 0.), .62) * smoothstep(-.1, .22, w) * mix(.74 + .26 * saw, .84, smoothstep(18., 45., far)) - abs(vM.x); al = clamp(edge / max(fwidth(edge), 1e-4) + .5, 0., 1.); if (al < .06) discard;
    float on = vn(vP.xz * 4.3 + vP.y * 2.) * .6 + vn(vP.xz * 11.) * .4, top = step(0., dot(n, V) * n.y); float s = smoothstep(.34, .52, on + .34 * (w - .35) - .12 * abs(vM.x)) * top; c = mix(vec3(.022, .06, .05) * (.7 + .8 * on), vec3(.93, .95, 1.), s); in_ = mix(.42, 1., smoothstep(.05, .75, w)) * mix(.6, 1., top); if (dot(n, V) < 0.) n = -n; }
  vec3 s = shade(c * in_, n, vP, 0.); o = vec4(mix(s, tone(away(V)), haze(far)), al * (1. - uGone)); }`;
  const FS_ROCK = HEAD + NOISE + LIGHT + `uniform vec3 uMidL; ` + SHADE + `in vec3 vP, vN, vM; out vec4 o; void main(){ vec3 n = normalize(vN); vec3 c = mix(vec3(.17, .17, .19), vec3(.3, .29, .29), vn(vP.xy * 9. + vP.z * 5.)); c = mix(c, vec3(.9, .94, 1.), smoothstep(.72, .86, n.y)); o = vec4(shade(c, n, vP, .1), 1.); }`;
  const slope = () => { const v = [], idx = [], xs = [], ds = []; for (let i = 0; i <= 180; i++) { const u = i / 90 - 1; xs.push(u * 7 + Math.pow(u, 5) * 62); } for (let j = 0; j <= 230; j++) { const u = j / 230; ds.push(u < .2 ? 14 - u / .2 * 12 : 2 - (u - .2) / .8 * 18 - Math.pow((u - .2) / .8, 4) * 260); } ds.forEach(d => xs.forEach(x => v.push(x, d))); const W2 = xs.length; for (let j = 0; j < ds.length - 1; j++) for (let i = 0; i < W2 - 1; i++) { const q = j * W2 + i; idx.push(q, q + W2, q + 1, q + 1, q + W2, q + W2 + 1); } return {v: new Float32Array(v), i: new Uint32Array(idx)}; };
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
  function pine() {      // a trunk, and round it one ring of drooping branches over the other; each is a leaf of twelve points that the shader cuts into needles
    const v = [], idx = [], put = (p, n, m) => { v.push(...p, ...n, ...m); return v.length / 9 - 1; }, N = 7, T = 23, tr = []; for (let i = 0; i <= N; i++) { const t = i / N * 2 * PI, n = [cos(t), .05, sin(t)]; tr.push(put([cos(t) * .1, -.6, sin(t) * .1], n, [0, 0, 1]), put([cos(t) * .02, 4.7, sin(t) * .02], n, [0, 1, 1])); } for (let i = 0; i < N; i++) idx.push(tr[2 * i], tr[2 * i + 1], tr[2 * i + 2], tr[2 * i + 2], tr[2 * i + 1], tr[2 * i + 3]);
    for (let k = 0; k < T; k++) { const t = k / (T - 1), y = .62 + 4.3 * Math.pow(t, .92), r = (PINE.r - .1) * Math.pow(1 - t, .82) + .13, many = Math.round(10 - 6 * t); for (let b = 0; b < many; b++) { const h = hash(k * 9.1 + b * 3.7), a = (b + .5 * (k % 2) + .5 * (h - .5)) / many * 2 * PI, l = r * (.82 + .32 * hash(k * 4.3 + b * 7.9)), wide = l * .52 + .035, out = [cos(a), 0, sin(a)], across = [-sin(a), 0, cos(a)], at = [];
      for (let i = 0; i < 4; i++) { const w = i / 3, drop = l * (.62 * w - .2 * w * w * w) * (1 - .55 * t); for (const u of [-1, 0, 1]) at.push(put([out[0] * w * l + across[0] * u * wide, y + .1 * l - drop - abs(u) * wide * .42, out[2] * w * l + across[2] * u * wide], norm([out[0] * .5 + across[0] * u * .55, .8, out[2] * .5 + across[2] * u * .55]), [u, w, 0])); }
      for (let i = 0; i < 3; i++) for (let u = 0; u < 2; u++) { const q = i * 3 + u; idx.push(at[q], at[q + 3], at[q + 1], at[q + 1], at[q + 3], at[q + 4]); } } }
    return {v: new Float32Array(v), i: new Uint16Array(idx)}; }
  function stone() { const v = [], idx = [], N = 9, M = 5; for (let i = 0; i <= M; i++) for (let j = 0; j <= N; j++) { const a = i / M * PI / 2, b = (j % N) / N * 2 * PI, r = 1 + .3 * sin(b * 3 + i * 1.7) * cos(a) + .16 * sin(b * 5 + 2), p = [cos(b) * cos(a) * r, sin(a) * .62 * r - .1, sin(b) * cos(a) * r]; v.push(...p, ...norm([p[0], p[1] * 2 + .1, p[2]]), 0, 0, 0); } for (let i = 0; i < M; i++) for (let j = 0; j < N; j++) { const q = i * (N + 1) + j; idx.push(q, q + N + 1, q + 1, q + 1, q + N + 1, q + N + 2); } return {v: new Float32Array(v), i: new Uint16Array(idx)}; }
  let hill = null;      // what the mountain needs, made the first time it is asked for

  const SKIER = {body: 'coat', kind: 1, on: ['helmet', 'goggles'], gloves: true, boots: true, paint: ['#DE4570', '#26365C', '#F4EFE6', '#F1F3F7', '#24324F'].map(rgb)};
  const BOARDER = {body: 'coat', kind: 1, on: ['beanie', 'goggles'], gloves: true, boots: true, paint: ['#EFA23A', '#24474F', '#F4EFE6', '#1F4650', '#2C4F59'].map(rgb)};
  // how it goes wrong here: [seconds from the first sign, tips up or down, the body thrown ahead], then how the body leaves (share of the speed, up,
  // turning over ahead, to the inside of the turn, to the side the wind blows, about which height) and the skis or the board (share of the speed, up, how much they tumble)
  const SPILLS = {
    edge: [[.6, 0, -.05], [.95, .3, .4, 4, 0, .1], [1, .7, 1.5]],          // on ice the edge lets go and they lie on the inside
    catch: [[.32, -.04, .05], [.45, .8, 5.6, .5, 0, 0], [.35, 1.6, 4]],     // the wrong edge of a snowboard bites
    dive: [[.7, -.42, .2], [.6, 2.2, 5.4, 0, 0, 0], [.2, 1.6, 4]],          // the tips go under in deep snow
    grab: [[.5, -.1, .26], [.5, .8, 4.6, .3, 0, 0], [.2, .7, 2.5]],         // wet snow holds the skis and the body goes on
    stone: [[.16, .16, .05], [.8, 2.5, 3.6, 1.8, 0, .4], [.7, 4, 8]],       // a stone under thin snow
    gust: [[1, .06, -.1], [.8, .9, -.5, 0, 4.4, .5], [.9, 1.4, 4]]          // the wind blows them over
  };
  const WHITE = {'fresh+': ['dive'], 'fresh-': ['edge'], 'temp+': ['grab', 'grab', 'edge'], 'temp-': ['edge'], 'depth-': ['stone'], 'gust+': ['gust'], 'rain+': ['grab', 'edge']};
  function snow(name) {
    const b = PLANKS[name] || PLANKS['All-mountain skis'], S = {b, t: 0, T: 0, fresh: 0, firm: 1, slush: 0, bare: 0, grey: 0, gust: 0, rain: 0, trouble: null, soft: {}, mode: 'go', D: 0}, R = {x: 0, d: 0, z: 0, S: 7, psi: 0, w: 0, y: 0, vy: 0, h: 0, crouch: .4, lean: 0, U: OUT, F: DOWN, B: OUT, O: [0, 0, 0], sink: 0, chat: 0};
    let goal, rag = null, free = null, spat = 0, sky = 0; const line = new Float32Array(TRACK * 4), W2 = {S, R};
    const aim = f => { const fresh = clamp((f.fresh || 0) / 32), t = f.temp == null ? -5 : f.temp, dp = f.depth == null ? 100 : f.depth, rain = clamp((f.rain || 0) / 4); return {fresh, slush: clamp((t - .5) / 4.5) * (1 - fresh * .5), firm: clamp(1 - fresh * 3.2) * clamp(1 - (t - .5) / 3), bare: clamp((34 - dp) / 22), gust: clamp(((f.gust || 0) - 25) / 60), rain, grey: clamp(max(rain, ((f.gust || 0) - 40) / 45, (f.fresh || 0) > 12 ? .12 : 0))}; };
    const place = (x, d, h) => add(add([x, 0, 0], DOWN, d), OUT, rollAt(x, d) + h), path = d => { const c = b.wide; return c; };
    const begin = () => { S.t = 0; S.mode = 'go'; rag = free = null; S.soft = {}; drops.clear(); clots.clear(); mists.clear(); line.fill(0); Object.assign(R, {x: 0, d: 200 * floor(random() * 5), S: 7, psi: 0, w: 0, h: 0, vy: 0, crouch: .4, chat: 0}); S.from = R.d; S.falls = rnd(2.5, 4); S.how = oneOf(S.pool || ['edge'], S.how); S.k = S.tip = S.slow = S.slowed = S.lean = 0; S.side = 1; S.rock = null; S.top = 6; S.ph = rnd(-.5, .5); S.cd = R.d; S.cx = 0; S.last = null; };
    const puff = (p, v, n, big) => { for (let i = 0; i < n; i++) { const k = rnd(.25, 1); drops.add(add(p, [rnd(-.15, .15), rnd(-.04, .1), rnd(-.15, .15)]), [v[0] * k + rnd(-.5, .5), v[1] * k + rnd(0, .8), v[2] * k + rnd(-.5, .5)], rnd(.006, .032), rnd(.4, 1.3), .9); if (!big) continue; const w = [v[0] * k * .8 + rnd(-.8, .8), v[1] * k + rnd(.1, 1.1), v[2] * k * .8 + rnd(-.8, .8)]; if (random() < .5) mists.add(add(p, [rnd(-.2, .2), rnd(0, .2), rnd(-.2, .2)]), w, rnd(.22, .55), rnd(1, 2.4), rnd(.25, .5)); if (random() < .5) clots.add(p, w, rnd(.05, .17), rnd(.4, 1), .9); } };
    function fall() {
      const [, [keep, up, a, inn, side, pin], [keep2, up2, spins]] = SPILLS[S.how], r = () => rnd(.8, 1.25), go = [R.vx, 0, 0].map((q, i) => q + DOWN[i] * R.vd), f = norm(go), bow = R.w * R.S > 0 ? -1 : 1, IN = mul(norm(cross(R.F, R.N)), bow), leave = (k, u) => add(add(mul(go, k), OUT, u * r()), [-side * .7, 0, 0]);
      rag = limp(pose(0), leave(keep, up), add(add(mul(cross(OUT, f), a * r()), cross(OUT, IN), inn * r()), cross(OUT, [-1, 0, 0]), side * r()), add(R.O, OUT, pin), b.ski ? 0 : 1); S.mode = 'down'; S.fell = S.t;
      free = (b.ski ? [-1, 1] : [0]).map(s => ({o: add(R.O, cross(R.F, R.B), s * .17), v: add(add(leave(keep2, up2), [s * 1.2 * r(), 0, 0]), IN, S.how === 'edge' ? -2 : 0), F: R.F, N: R.B, w: [rnd(-1, 1) * spins, rnd(-1, 1) * spins, rnd(-1, 1) * spins]}));
      const deep = 1 + 1.6 * S.fresh; puff(R.O, add(mul(go, .8), OUT, 2 * deep), 90 * deep, false); puff(R.O, add(mul(go, .5), OUT, .8 * deep), 26 * deep, true);
    }
    function step(dt) {
      S.t += dt; S.T += dt; const e = near(dt, 2.2); for (const k in goal) S[k] = mix(S[k], goal[k], e); const wild = S.trouble === 'wild', weak = S.trouble === 'weak';
      if (S.mode === 'go') {
        const u = S.t, k = S.k = wild && u > S.falls ? clamp((u - S.falls) / SPILLS[S.how][0][0]) : 0, go = step3(.25, 1, k); if (!k) S.side = R.w < 0 ? -1 : 1; else { const [, tip, ahead] = SPILLS[S.how][0]; S.tip = tip * go; S.lean = ahead * go; if (!S.slowed && k > 1 - .13 / SPILLS[S.how][0][0]) { S.slowed = 1; S.slow = 1.25; } if (S.how === 'stone' && !S.rock) S.rock = [R.x + sin(R.psi) * .75, R.d + cos(R.psi) * .75]; }
        const ease = step3(0, 1.4, u), beat = b.beat * (.9 + .1 * sin(u * .31)), to = b.wide * ease * sin(2 * PI * u / beat + S.ph * ease) + (wild ? .3 * step3(1.4, 3, u) * sin(u * 8.3 + S.ph * 9) : 0) + (S.how === 'edge' ? go * .8 * S.side : 0) - R.x * .012, w = clamp((to - R.psi) * 5.5, -2.7, 2.7); R.w = mix(R.w, w, near(dt, 8)); R.psi += R.w * dt;
        const deep = S.fresh * (weak || wild ? 1.7 : 1), rub = (G * SA) / (b.fast * b.fast) * (weak ? 2.6 : 1) + abs(R.w) * .012 + deep * .004; R.S = clamp(R.S + (G * SA * cos(R.psi) - rub * R.S * R.S) * dt, 2.4, 20);
        if (k) { if (S.how === 'grab' || S.how === 'dive') R.S *= 1 - 1.7 * go * dt; if (S.how === 'gust') R.x -= 2.6 * go * dt; } const slide = ((weak || S.slush > .5 ? .05 : .012) + (S.how === 'edge' ? .3 * go : 0)) * R.w * R.S * S.firm; R.vx = R.S * sin(R.psi) - slide * cos(R.psi); R.vd = R.S * cos(R.psi) + slide * sin(R.psi); R.x += R.vx * dt; R.d += R.vd * dt;
        const g = rollAt(R.x, R.d), rough = (.014 * S.firm * (weak ? 2.6 : wild ? 2 : .5) + .03 * S.slush * (wild || weak ? 1.7 : .8) + .035 * S.bare + (S.how === 'edge' ? .03 * go : 0)) * sin(R.d * 5.1) * sin(R.d * 2.3 + R.x), at = g + rough; const vg = clamp((at - (R.g == null || abs(at - R.g) > 1 ? at : R.g)) / dt, -9, 9); R.g = at;
        if (b.hop && u > 2.2 && R.h <= .002 && sin(2 * PI * u / beat) * sin(2 * PI * (u - dt) / beat) <= 0 && hash(floor(u * 2)) > .35 && !wild && !weak) R.vy = 3.1;
        R.vy -= G * dt; R.h += R.vy * dt; if (R.h < 0) { if (R.vy < -1.8) puff(R.O, [R.vx * .6, 1.4, R.vd * .5], 40, S.fresh > .3); R.h = 0; R.vy = max(0, vg * .16); } R.rise = rough;
        R.sink = mix(R.sink, deep * .24 * (1 - .25 * abs(sin(2 * PI * u / beat))) + .02 * S.slush, near(dt, 6)); const acc = R.w * R.S; R.lean = mix(R.lean, clamp(Math.atan(acc / G), -1.12, 1.12), near(dt, 9));
        const f0 = norm(add(mul([1, 0, 0], sin(R.psi)), DOWN, cos(R.psi))), sx = (rollAt(R.x + .3, R.d) - rollAt(R.x - .3, R.d)) / .6, sd = (rollAt(R.x, R.d + .5) - rollAt(R.x, R.d - .5)), N = norm(add(add(OUT, [1, 0, 0], -sx), DOWN, -sd)); R.F = norm(add(sub(f0, mul(N, dot(f0, N))), N, S.fresh * .1 + S.tip + .1 * (R.fly = mix(R.fly || 0, R.h > .03 ? 1 : 0, near(dt, 9))) + rough * 2)); const right = norm(cross(R.F, N)), up = norm(cross(right, R.F)), tilt = R.lean * -1 + rough * 6; R.N = up; R.B = norm(add(mul(up, cos(tilt)), right, sin(tilt)));
        R.U = norm(add(mul(norm(lerp(up, [0, 1, 0], .45)), G), right, -acc * .82)); R.crouch = mix(R.crouch, clamp(.34 + (sqrt(1 + (acc / G) ** 2) - 1) * .6 + (wild ? .16 : 0) + (R.h > .05 ? .25 : 0) + R.vy * -.03), near(dt, 7)); R.O = place(R.x, R.d, R.h - R.sink * .55 + .01 + rough - (S.tip < 0 ? -S.tip * b.l * .3 : 0));
        const here = floor(R.d / CELL); if (S.last == null) S.last = here; while (S.last < here) { S.last++; const i = ((S.last % TRACK) + TRACK) % TRACK * 4; line.set(R.h > .05 ? [R.x, 0, .1, .1] : [R.x, .012 + .3 * S.fresh + .05 * S.slush, (b.ski ? (S.fresh > .3 ? .24 : .055) : .13 + .12 * S.fresh) + abs(slide) * .1, b.ski ? (S.fresh > .3 ? .13 : .19) : 0], i); S.dirty = true; }
        if (R.h < .03) { const hard = max(0, abs(acc) - 2) * (.35 + 1.5 * S.fresh + .5 * S.slush) + S.fresh * R.S * .7 + (weak ? 3 : 0); spat += hard * dt * (60 + 30 * S.fresh); const out = acc > 0 ? 1 : -1; while (spat > 1) { spat--; const p = add(add(R.O, R.F, rnd(-.8, .3)), right, out * (b.ski ? .28 : .12)), v = rnd(.3, 1) * min(12, abs(acc) + 3 + 4 * S.fresh) * .34; const dir = add(add(mul(right, out * v), OUT, v * (.55 + .5 * S.fresh)), add(mul([1, 0, 0], R.vx), DOWN, R.vd), .62); drops.add(p, dir, .005 + .024 * random() ** 2, rnd(.35, 1.1), .9); if (random() < .022 + .03 * S.fresh) mists.add(p, [dir[0] * .8, dir[1] * rnd(.5, 1.1), dir[2] * .8], rnd(.14, .34) * (.7 + 1.2 * S.fresh), rnd(.7, 1.2 + .9 * S.fresh), .2 + .5 * S.fresh); if (S.fresh > .15 && random() < .05) clots.add(p, dir, rnd(.03, .13) * (.6 + .7 * S.fresh), rnd(.35, .9), .9); } }
        if (k >= 1) fall(); if (R.d - S.from > 2600) S.over = 1;
        const hard = abs(acc); S.top = max(S.top * (1 - .06 * dt), hard); if (!S.trouble && u > 3 && u > S.slowed && (b.hop ? R.h > .22 : hard > S.top * .95 && hard > 6)) { S.slow = .95; S.slowed = u + 8.5; }
        S.cd = R.d; S.cx = mix(S.cx, R.x, near(dt, 2.6));
      } else {
        const {p, q} = rag, h2 = dt * dt; for (const k of rag.all) { const a = p[k]; let v = mul(sub(a, q[k]), 1 / rag.h); const d = a[2] * CA - a[1] * SA, h = a[1] * CA + a[2] * SA - rollAt(a[0], d) + S.fresh * .07 - (!b.ski && k[0] === 'a' && k[1] === 'n' ? .07 : 0); if (h < .05) { const vn = dot(v, OUT); if (vn < -2 && random() < .5) puff(a, add(mul(v, .4), OUT, 1.2), 7, random() < .3); p[k] = add(a, OUT, .05 - h); v = mul(sub(v, mul(OUT, vn * (vn < 0 ? 1.15 : 0))), 1 - (2.2 + 2.6 * S.fresh) * dt); } q[k] = p[k]; p[k] = add(add(p[k], v, dt), [0, -G, 0], h2); }
        rag.h = dt; settle(rag);
        // a snowboard stays strapped to the boots
        if (!b.ski) { const [f] = free, a = lerp(p.anF, p.anB, .5), F = norm(sub(p.anF, p.anB)), N = square(sub(lerp(p.knF, p.knB, .5), a), F); f.F = F; f.N = norm(lerp(f.N, N, near(dt, 30))); f.N = square(f.N, F); f.o = add(add(add(a, f.N, -.136), F, -b.set), cross(F, f.N), .06); }
        else for (const f of free) { f.v = add(f.v, [0, -G, 0], dt); f.o = add(f.o, f.v, dt); const d = f.o[2] * CA - f.o[1] * SA, h = f.o[1] * CA + f.o[2] * SA - rollAt(f.o[0], d); if (h < .03) { const vn = dot(f.v, OUT); if (vn < -1.5) puff(f.o, add(mul(f.v, .3), OUT, 1), 10, false); f.o = add(f.o, OUT, .03 - h); if (vn < 0) f.v = add(f.v, OUT, -vn * 1.35); f.v = mul(f.v, 1 - 2.6 * dt); f.w = mul(f.w, 1 - 6 * dt); f.N = norm(lerp(f.N, dot(f.N, OUT) > 0 ? OUT : mul(OUT, -1), near(dt, 7))); f.F = norm(sub(f.F, mul(f.N, dot(f.F, f.N)))); } const w = len(f.w); if (w > .01) { const k = mul(f.w, 1 / w); f.F = norm(spin(f.F, k, w * dt)); f.N = spin(f.N, k, w * dt); f.N = norm(sub(f.N, mul(f.F, dot(f.F, f.N)))); } }
        const c = p.hip, d = c[2] * CA - c[1] * SA; S.cd = mix(S.cd, d, near(dt, 9)); S.cx = mix(S.cx, c[0], near(dt, 4)); if (S.t - S.fell > 2.6) S.over = 1;
      }
      // what the sky sends down, and what the wind takes along
      const blast = S.how === 'gust' && S.k ? step3(0, .4, S.k) : 0; sky += dt * (S.fresh > .25 ? 150 * S.fresh : 0) + dt * 420 * S.rain + dt * 220 * S.gust * (1 + 2.5 * blast); while (sky > 1) { sky--; const c = place(S.cx, S.cd, 0), r = random() * (S.rain * 420 + S.gust * 220 + S.fresh * 150), wet = r < S.rain * 420, p = add(c, [rnd(-7, 7), rnd(.2, 6), rnd(-6, 8)]); wet ? drops.add(p, [-1, -11, 0], .022, .5, .5) : drops.add(p, [-2 - 12 * S.gust, -.9, rnd(-.4, .4)], rnd(.018, .035), rnd(.8, 1.8), .8); }
      for (let i = dt * 90 * max(0, S.gust - .25) * (1 + 2 * blast); i > random(); i--) mists.add(add(place(S.cx + rnd(-3, 7), S.cd + rnd(-9, 5), rnd(0, .5)), OUT, blast * random()), add([-9 - 9 * S.gust * random(), 0, 0], OUT, rnd(0, .7)), rnd(.3, .9), rnd(.5, 1.1), rnd(.2, .5));      // loose snow that runs over the ground
      const wind = -.6 - 8 * S.gust * (1 + blast); drops.step(dt, [wind, -.3, 0], .8, .8); clots.step(dt, [wind, -.3, 0], .9, 1.1); mists.step(dt, [wind, .05, 0], 6, 0);
    }
    // the arms on a snowboard: straight on, onto the heels, onto the toes
    const ARMS = [[[46, 26, 42, 12], [46, 10, 60, 26]], [[72, 2, 26, 22], [40, 40, 62, 8]], [[44, 60, 38, 0], [78, 8, 46, 26]]];
    function pose(dt) {
      if (rag) return limpPose(rag); const F = R.F, B = R.B, U = R.U, right = norm(cross(F, U)), f = norm(cross(U, right)), t = S.t, j = {sole: B, go: add(mul(DOWN, R.vd || 0), [R.vx || 0, R.vy, 0])}, wob = !S.trouble ? 0 : S.trouble === 'wild' ? .4 * step3(1.2, 2.8, t) + .6 * step3(.1, .8, S.k) : step3(1.2, 2.8, t), blown = S.how === 'gust' ? step3(0, .9, S.k) : 0, hop = [8, 7, -4, 0], hz = S.trouble === 'wild' ? 3.4 : 2.5;
      if (b.ski) {
        // the legs turn under a body that keeps looking down the hill; both hands are ahead, and the inner pole is set where one turn ends and the next begins
        const flatR = norm(cross(F, R.N || OUT)), turn = clamp(R.w / 2, -1, 1), sg = R.w < 0 ? -1 : 1; if (S.sg !== sg) { S.sg = sg; S.tap = 0; } S.tap = (S.tap || 0) + dt; const tap = step3(0, .1, S.tap) * (1 - step3(.16, .42, S.tap)) * (t > 1.2), cr = clamp(spring(S, 'cr', R.crouch + .06 * S.fresh * sin(t * 7), 2.2, .55, dt), .05, .98);
        const boot = s => add(add(add(R.O, flatR, s * .17), F, .1 * turn * s - .03), B, .143), left = boot(-1), rightA = boot(1), ch = square(lerp(F, DOWN, .55), U), tall = mix(.76, .42, cr), T = norm(add(add(lerp(U, [0, 1, 0], .4), ch, .26 + .55 * cr), right, .16 * turn));
        j.hip = add(add(lerp(left, rightA, .5), U, tall), ch, -.05 - .12 * cr); j.seat = norm(add(U, ch, .15 + .35 * cr)); const c0 = add(add(add(j.hip, T, L.back), f, S.lean), [-1, 0, 0], .24 * blown), shake = sub(swing(S, 'chest', c0, 3, .6, dt), c0); j.chest = add(c0, shake, min(1, .08 / (len(shake) || 1))); j.rib = norm(add(T, U, .35)); j.look = norm(add(lerp(DOWN, F, .4), [0, -.04, 0]));
        const out = norm(cross(j.rib, ch)); frameOf(S, j, {U: norm(lerp(U, [0, 1, 0], .5)), out: lerp(out, mul(flatR, -1), .3), wide: mul(flatR, -1)}, dt); const x = square(out, j.rib), c = cross(x, j.rib);
        [['F', 1, -1], ['B', -1, 1]].forEach(([s, m, sd]) => { const set = tap * (sd * sg < 0 ? 0 : 1), q = wob * (sd > 0 ? sin(t * 9.7) : cos(t * 8.9)); arm(S, j, s, mul(x, m), c, j.rib, [44 + 10 * cr + 7 * turn * sd + 12 * set + 45 * q, 50 + 16 * set - 34 * wob * cos(t * 9 + sd), 74 - 34 * set, 26 - 16 * set], hz, dt);
          const lean = norm(add(add(add(mul(U, -.8), F, -.66), right, sd * .12), F, .85 * set)), g0 = add(j['ha' + s], j['hd' + s], .085), tip = swing(S, 'tip' + s, add(g0, lean, 1), 1.9, .45, dt), d = norm(sub(tip, g0)); grip(j, s, g0, mul(d, -1), j['el' + s]); (j.poles = j.poles || []).push([add(g0, d, -.1), add(g0, d, .98)]); });
        j.curlF = j.curlB = 1; foot(j, 'F', left, F, j.sole, add(F, right, .25 * turn)); foot(j, 'B', rightA, F, j.sole, add(F, right, .25 * turn)); return j;
      }
      const tau = clamp(-(R.w || 0) / 1.9, -1, 1), up = clamp((R.h || 0) / .3), mid = add(add(R.O, B, .136), norm(cross(F, B)), -.06), ab = add(mid, F, b.set - .26), af = add(mid, F, b.set + .26), o = {U, f, right, B, ab, af, tau: clamp(tau + wob * .4 * sin(t * 6), -1, 1), cr: min(.95, R.crouch + .25 * up), open: .34, trim: .02, press: max(0, tau)}, g = across(S, j, o, dt); Object.assign(o, g, {head: norm(lerp(U, [0, 1, 0], .5))});
      const c0 = add(add(j.chest, f, S.lean), [-1, 0, 0], .24 * blown), shake = sub(swing(S, 'chest', c0, 3, .6, dt), c0); j.chest = add(c0, shake, min(1, .08 / (len(shake) || 1))); frameOf(S, j, o, dt); const x = square(o.out, j.rib), c = norm(cross(x, j.rib)), pick = i => { const a = tau < 0 ? between(ARMS[0][i], ARMS[1][i], -tau) : between(ARMS[0][i], ARMS[2][i], tau); a[0] += g.cr * 10 + 34 * up * (i ? .4 : 1) + 50 * wob * sin(t * (i ? 9.1 : 10.2)); a[1] += 50 * wob * cos(t * (i ? 9.1 : 10.2)); return a; };
      arm(S, j, 'F', x, c, j.rib, pick(0), hz, dt); arm(S, j, 'B', mul(x, -1), c, j.rib, pick(1), hz * .9, dt); for (const s of ['F', 'B']) skim(j, s, p => [rollAt(p[0], p[2] * CA - p[1] * SA) - p[1] * CA - p[2] * SA, OUT]);
      S.grab = mix(S.grab || 0, step3(.3, .8, up), near(dt, 9)); if (S.grab > .01) { const k = S.grab, edge = add(add(R.O, right, b.w * .5 + .03), F, b.set - .04), h = lerp(j.haB, add(edge, B, .1), k); hold(j, 'B', h, j.elB); }      // in the air the back hand takes the edge
      const toeB = square(add(mul(right, cos(.1)), f, -sin(.1)), B), toeF = square(add(mul(right, cos(.35)), f, sin(.35)), B); foot(j, 'F', af, toeF, B, add(toeF, f, .1)); foot(j, 'B', ab, toeB, B, add(toeB, f, .25)); return j;
    }
    // the trees beside the slope: [across, down, how large]. One joins behind the eye (which is 7.6 m down from the rider at most) and leaves far up in the haze, never in the picture
    const wooded = () => {
      const l = []; for (let k = floor((S.cd + 16) / 3.6); k > (S.cd - 170) / 3.6; k--) for (const s of [-1, 1]) { const h = hash(k * 2 + s), x = s * (9.5 + 24 * hash(k * 3.3 + s * 7) ** 1.4), d = k * 3.6 + 3 * h; if (h < .34) continue; l.push([x, d, .62 + .9 * hash(k * 5.1 + s) ** 1.3]); } return l; };
    function show() {
      gl.activeTexture(gl.TEXTURE0); gl.bindTexture(gl.TEXTURE_2D, hill.tex); gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA32F, TRACK, 1, 0, gl.RGBA, gl.FLOAT, line); if (!tiles) bake(); [tiles[0], tiles[1], hill.far].forEach((t, i) => { gl.activeTexture(gl.TEXTURE4 + i); gl.bindTexture(gl.TEXTURE_2D, t); }); gl.activeTexture(gl.TEXTURE0);
      const asp = cv.width / cv.height, tan = Math.tan(16 * PI / 180) * max(1, 1.1 / asp), at = add(place(mix(S.cx, rag ? rag.p.hip[0] : R.x, .55), S.cd, .9), [0, .16, 0]), yaw = .34 + over.yaw, tip = .095 + over.tilt, dist = 7.6, eye = add(add(add(at, [1, 0, 0], sin(yaw) * dist), DOWN, cos(yaw) * cos(tip) * dist), OUT, sin(tip) * dist); if (want.near) { const m = add(R.O, OUT, .9), d = norm(sub(eye, at)); at.splice(0, 3, ...m); eye.splice(0, 3, ...add(m, spin(d, OUT, want.from || 0), want.near)); } const v = view(eye, at, tan, asp);
      const g = S.grey, L = {uSun: SUNNY, uSunC: lerp([1.5, 1.22, .92], [.4, .43, .48], g), uLow: lerp(rgb('#E3ECF5'), rgb('#C6CED8'), g), uHigh: lerp(lerp(rgb('#2F74BF'), rgb('#8FB4DA'), .8 * clamp(S.fresh * 1.6 - .4)), rgb('#8B99AB'), g), uGrey: g, uThick: 1 + 1.5 * max(0, S.fresh - .25) + 1.3 * S.rain + .9 * S.gust}, j = pose(W.dt || 0), c = b.paint.map(rgb), sunS = [L.uSun[0], dot(L.uSun, DOWN), dot(L.uSun, OUT)], trees = wooded();
      // the shadow of the trees goes over the one who rides through it
      const lean = -SA - sunS[1] * CA / sunS[2], side = -sunS[0] * CA / sunS[2], gg = side * side + lean * lean, at2 = rag ? [rag.p.hip[0], S.cd] : [R.x, R.d], dark = trees.reduce((a, [x, d, z]) => { const p = at2[0] - x, q = at2[1] - d, y = (p * side + q * lean) / gg, k = y / (PINE.h * 1.1 * z), w = PINE.r * z * (1 - k), o = abs(p * lean - q * side) / sqrt(gg); return k > .05 && k < 1 ? max(a, step3(w + .3, w - .3, o)) : a; }, 0); S.dark = mix(S.dark || 0, dark, near(W.dt || 0, 14));
      const base = {...L, uSunC: mul(L.uSunC, 1 - .62 * S.dark * (1 - g)), uVP: v.m, uEye: eye, uMidL: rgb('#B4C8EA')}, key = 'plank ' + name; if (!bodyMesh[key]) bodyMesh[key] = mesh(plank(b), [3, 3, 3]); const parts = free ? free.map(f => [f.o, f.F, f.N]) : b.ski ? [-1, 1].map(s => [add(add(R.O, norm(cross(R.F, R.N || OUT)), s * .17), R.F, .1 * clamp(R.w / 2, -1, 1) * s), R.F, R.B]) : [[add(R.O, R.F, 0), R.F, R.B]]; const wear = b.ski ? SKIER : BOARDER; Object.assign(base, cast(j, wear, parts.map(([o, f, n]) => [bodyMesh[key], o, f, n, cross(f, n)]), L.uSun, lerp(j.hip, lerp(j.anF, j.anB, .5), .4), 1.4));
      gl.viewport(0, 0, cv.width, cv.height); blend(false); gl.clear(gl.DEPTH_BUFFER_BIT | gl.COLOR_BUFFER_BIT); gl.depthFunc(gl.LEQUAL); use(hill.progs.sky, {...L, tM: 6, uF: v.f, uR: v.r, uU: v.u, uTan: [tan * asp, tan], uT: S.T}); gl.bindVertexArray(M.none); gl.depthMask(false); gl.drawArrays(gl.TRIANGLES, 0, 3); gl.depthMask(true);
      const cast16 = new Float32Array(TREES * 4), near16 = trees.map(t => [t, (t[0] < R.x ? 0 : 14) + abs(t[1] - S.cd + 6) + abs(t[0]) * .4]).sort((a, b) => a[1] - b[1]), cut = (near16[TREES] || [0, 1e3])[1];      // (the nearest ones throw a shadow; it is gone before another tree takes the place. w: the crown in millimetres, and after the point how dark)
      near16.slice(0, TREES).forEach(([[x, d, z], far], i) => cast16.set([x, d, PINE.h * 1.1 * z, Math.round(PINE.r * z * 1000) + .99 * clamp((cut - far) / 9)], i * 4));
      use(hill.progs.p, {...L, tTr: 0, tR: 4, tF: 5, uCast: 1, uFrom: base.uFrom, uVP: v.m, uAt: [S.cx, S.cd], uD: R.d - .25, uTwo: b.ski ? 1 : 0, uT: S.T, uFresh: S.fresh, uFirm: S.firm, uSlush: S.slush, uBare: S.bare, uEye: eye, uSunS: sunS, uTree: cast16}); draw(hill.ground);
      gl.enable(gl.SAMPLE_ALPHA_TO_COVERAGE); for (const [x, d, z] of trees) { const o = place(x, d, 0), a = x * 7.3, c1 = cos(a) * z, s1 = sin(a) * z; use(hill.progs.wood, {...L, uGone: clamp((S.cd - d - 115) / 45), uVP: v.m, uEye: eye, uMidL: base.uMidL, uO: o, uX: [c1, 0, s1], uY: [0, z * 1.1, 0], uZ: [-s1, 0, c1]}); draw(hill.pine); } gl.disable(gl.SAMPLE_ALPHA_TO_COVERAGE);
      if (S.bare > .15) for (let k = floor((S.cd + 12) / 1.6); k > (S.cd - 40) / 1.6; k--) { const h = hash(k * 1.7), x = (hash(k * 4.9) - .5) * 15, z = (.16 + .4 * h * h) * S.bare, a = h * 6; if (abs(x - R.x) < .5 && k * 1.6 > R.d - 1) continue; use(hill.progs.rock, {...base, uO: place(x, k * 1.6, 0), uX: [z * cos(a), 0, z * sin(a)], uY: mul(OUT, z), uZ: [-z * sin(a), 0, z * cos(a)]}); draw(hill.stone); }
      if (S.rock) { const z = .3; use(hill.progs.rock, {...base, uO: place(...S.rock, -.03), uX: [z, 0, 0], uY: mul(OUT, z * .8), uZ: [0, 0, z]}); draw(hill.stone); }
      // (first as if they lay a little nearer, without leaving their depth: a few centimetres of snow over them would cut their edges into teeth)
      for (const over_ of [.3, 0]) for (const [o, f, n] of parts) { gl.depthMask(!over_); use(P.body, {...base, uNear: over_, uO: o, uX: f, uY: n, uZ: cross(f, n), uC0: c[0], uC1: c[1], uC2: c[2], uPaint: 2}); draw(bodyMesh[key]); }
      person(base, wear); const limb = rod(base);
      if (b.ski) for (const [o, f, n] of parts) for (const [x, y] of [[-.17, -.09], [.12, .19]]) limb(add(add(o, f, x), n, .024), add(add(o, f, y), n, .024), .023, .021, rgb('#20283A'), .5);      // the bindings, which go with the skis
      if (j.poles) for (const [a, q] of j.poles) { limb(a, q, .0095, .0065, rgb('#C9D1DE'), .8); const d = norm(sub(q, a)); limb(add(q, d, -.075), add(q, d, -.068), .024, .024, rgb('#1B2A4A'), .3); }
      const white = lerp([1, .985, .955], [.86, .89, .94], g); torn(v, white, lerp([.7, .79, .93], [.68, .73, .8], g), tan, L.uSun); fly(v, white, tan); airs(v, eye, {...L, uLow: L.uLow}, lerp([1, .97, .92], [.86, .89, .94], g), lerp([.74, .81, .93], [.7, .75, .82], g), asp, tan, 1);
    }
    if (!hill) { hill = {ground: mesh(slope(), [2]), pine: mesh(pine(), [3, 3, 3]), stone: mesh(stone(), [3, 3, 3]), progs: {p: program(VS_SNOW, FS_SNOW), sky: program(VS_FULL, FS_PEAKS), wood: program(VS_BODY, FS_PINE), rock: program(VS_BODY, FS_ROCK), range: program(VS_FULL, FS_RANGE)}, far: null, part: 0, tex: gl.createTexture()}; gl.bindTexture(gl.TEXTURE_2D, hill.tex); for (const k of [gl.TEXTURE_MIN_FILTER, gl.TEXTURE_MAG_FILTER]) gl.texParameteri(gl.TEXTURE_2D, k, gl.NEAREST); }
    W2.snow = true; W2.set = (f, trouble, fresh, cause) => { goal = aim(f); if (fresh) Object.assign(S, goal); S.trouble = trouble; const c = cause && cause.length ? cause : [f.fresh > 15 && 'fresh+', f.temp > 2 && 'temp+', f.depth < 25 && 'depth-', f.gust > 60 && 'gust+'].filter(Boolean); S.pool = c.flatMap(k => SPILLS[k] ? [k] : WHITE[k] || []); if (!S.pool.length) S.pool = ['edge']; if (!b.ski) S.pool = S.pool.map(k => k === 'edge' && random() < .6 ? 'catch' : k); }; Object.assign(W2, {begin, step, pose, draw: show}); return W2;
  }

  /* ---- running it ---- */
  let gone = 0, shown = false, wound = false, turned = false, card = null;      // wound: the ride is over and is wound back; turned: somebody chose another one
  // what lies behind the picture, seen while it is made and between two rides: the fish of the app on the ground of its side. When a
  // ride is over it swims back to the start of it, with the word for that (`words.rewind`; the app hands over its own language)
  const REWIND = 1300, FISH = 'M3 16C6.6 9.8 12 6.8 17.2 6.8C21.8 6.8 25 10.7 27 16C25 21.3 21.8 25.2 17.2 25.2C12 25.2 6.6 22.2 3 16Z', TAIL = 'M22.4 16L29.2 9.6C30.1 11.8 30.1 20.2 29.2 22.4Z', RIPPLE = 'M0 6' + 'q9 -7 18 0t18 0'.repeat(10);
  function behind(host, w) {
    if (!card) {
      card = document.createElement('div'); card.className = 'rw'; card.setAttribute('aria-hidden', 'true');
      card.innerHTML = `<style>.rw{position:absolute;inset:0;display:grid;place-content:center;justify-items:center;overflow:hidden;color:#F4F7F6;background:#18343F;font:700 .9375rem/1.2 Archivo,-apple-system,system-ui,sans-serif}.rw.snow{background:#26365C}
.rw svg{display:block;overflow:visible}.rw .f{width:5.5rem;height:5.5rem}.rw .r{width:9rem;height:.8rem;margin-top:-.5rem;overflow:hidden;fill:none;stroke:currentColor;stroke-width:2.4;stroke-linecap:round;opacity:.45}
.rw p{display:flex;align-items:center;gap:.45rem;margin:.9rem 0 0;opacity:0;transform:translateY(.3rem);transition:opacity .25s,transform .25s}.rw p svg{width:1.1rem;height:.8rem;fill:currentColor}
.rw.on p{opacity:1;transform:none}.rw.on .b{animation:rw-b .52s ease-in-out infinite alternate}.rw.on .t{transform-origin:23px 16px;animation:rw-t .2s ease-in-out infinite alternate}.rw.on .r path{animation:rw-r .55s linear infinite}.rw.on p path{animation:rw-p .5s ease-in-out infinite alternate}.rw.on p path+path{animation-delay:-.25s}
@keyframes rw-b{from{transform:translateY(-1.2px) rotate(-3deg)}to{transform:translateY(1.2px) rotate(3deg)}}@keyframes rw-t{from{transform:scaleX(.72)}to{transform:scaleX(1.08)}}@keyframes rw-r{from{transform:translateX(-36px)}to{transform:none}}@keyframes rw-p{from{opacity:.35}to{opacity:1}}
.rw .b{transform-origin:16px 16px}@media (prefers-reduced-motion:reduce){.rw *{animation:none!important}}</style>`
        + `<svg class="f" viewBox="0 0 32 32"><g class="b"><path class="t" d="${TAIL}" fill="#FF8E37"/><path d="${FISH}" fill="#FF8E37"/><circle cx="9.6" cy="14.2" r="1.7" fill="#18343F"/></g></svg><svg class="r" viewBox="0 0 144 12"><path d="${RIPPLE}"/></svg><p><svg viewBox="0 0 22 16"><path d="M10 1v14L1 8z"/><path d="M21 1v14L12 8z"/></svg><span></span></p>`;
    }
    card.classList.toggle('snow', w.sport === 'ski'); card.querySelector('span').textContent = w.words && w.words.rewind || 'Rewinding'; if (card.parentNode !== host) host.prepend(card);
  }
  const advance = dt => { dt = min(dt, .05); W.dt = 0; if (dt < 1e-4) return; const S = W.S, slow = S.slow > 0; rate = mix(rate, slow ? .27 : 1, near(dt, slow ? 13 : 5)); if (slow) S.slow -= dt; const n = max(1, Math.round(dt / STEP)), h = dt * rate / n; for (let i = 0; i < n; i++) W.step(h); W.dt = dt * rate; };
  function frame(now) {
    raf = requestAnimationFrame(frame); const dt = last ? (now - last) / 1000 : 0; last = now; if (!cv.clientWidth || document.hidden || !ready()) return; size();
    if (!over.held) { over.ty *= 1 - near(dt, 1.8); over.tt *= 1 - near(dt, 1.8); } over.yaw = mix(over.yaw, over.ty, near(dt, 9)); over.tilt = mix(over.tilt, over.tt, near(dt, 9));
    // from one ride to the next the picture goes for a moment
    if (W.S.over && !gone) { gone = now; cv.style.opacity = 0; wound = !turned; turned = false; card.classList.toggle('on', wound); } if (gone && turned) { turned = false; if (wound) { wound = false; card.classList.remove('on'); } } if (gone && now - gone > (wound ? REWIND : 240)) { gone = 0; W.S.over = 0; shown = false; wound = false; if (want.next) build(want); else W.begin(); if (!ready()) return; }
    pace(dt); advance(dt); W.draw(); if (!W.snow && !bodies['suit on']) grown('suit', false, 4); if (!shown && !gone) { shown = true; cv.style.opacity = 1; setTimeout(() => { if (!gone) card.classList.remove('on'); }, 300); }
  }
  function build(w) { w.next = false; W = w.sport === 'ski' ? snow(w.name) : sea(w.name); W.name = w.name; if (!W.draw) W.draw = seaDraw; W.set(w.facts, w.trouble, true, w.cause); W.begin(); rate = 1; }
  function make() {
    cv = document.createElement('canvas'); cv.style.cssText = 'display:block;position:relative;margin:-1px;width:calc(100% + 2px);height:calc(100% + 2px);opacity:0;transition:opacity .22s ease;touch-action:pan-y;cursor:grab'; cv.setAttribute('aria-hidden', 'true');
    gl = cv.getContext('webgl2', {antialias: true, alpha: false, powerPreference: 'high-performance', preserveDrawingBuffer: false}); if (!gl) { cv = null; return false; }
    slow = gl.getExtension('KHR_parallel_shader_compile'); cv.addEventListener('webglcontextlost', () => { cancelAnimationFrame(raf); raf = 0; gl = cv = W = hill = tiles = null; for (const o of [bodies, warmed]) for (const k in o) delete o[k]; }); drops = Drops(MAX, .5); clots = Drops(700, 1.3); mists = Drops(240, 1.2); setup(); listen(); return true;
  }
  function open(host, w) {
    if (!cv && !make()) return false; behind(host, w); const here = cv.parentNode === host, same = here && W && W.name === w.name && want.sport === w.sport; want = {...w}; if (!here) { cv.style.opacity = 0; host.append(cv); W = null; gone = 0; turned = false; card.classList.remove('on'); }
    if (w.still != null) {      // one picture of that moment, once the programs are there (with `now` they are waited for)
      cancelAnimationFrame(raf); raf = 0; const mine = want; build(want); const look = () => { if (want !== mine || !W || !cv) return; if (!ready(w.now)) return setTimeout(look, 5); size(); const off = w.trouble === 'wild' && !w.now; for (let i = 0; i < (off ? 900 : w.still * 120); i++) { if (off && W.S.mode === 'down' && W.S.t - W.S.fell > .22) break; W.step(STEP); if (i % 2) W.pose(STEP * 2); if (W.S.over) { W.S.over = 0; W.begin(); } } W.dt = 0; W.draw(); cv.style.opacity = 1; }; look(); return true; }
    if (!W) { build(want); shown = false; } else if (same) W.set(w.facts, w.trouble, false, w.cause); if (W && here) { want.next = !same; W.S.over = 1; turned = true; }
    if (!raf) { last = 0; raf = requestAnimationFrame(frame); } return true;
  }
  // made ready before anybody asks: the programs, then one small picture, because the chip only finishes them when they are used
  const warmed = {};
  function warm(w) {
    if (warmed[w.sport] || raf || !cv && !make()) return; warmed[w.sport] = true; build(want = {...w}); const mine = W, look = () => { if (W !== mine || raf || !gl) return; if (!ready()) return setTimeout(look, 5); cv.width = cv.height = 48; W.step(STEP); W.draw(); W = null; }; look();
  }
  function close() { cancelAnimationFrame(raf); raf = 0; W = null; gone = 0; if (cv) cv.remove(); if (card) card.remove(); }      // (the canvas and its programs are kept: the next time it is there at once)
  function listen() {      // a hand turns the view a little; it comes back by itself
    let x0 = 0, y0 = 0, a = 0, b = 0; cv.addEventListener('pointerdown', e => { over.held = true; x0 = e.clientX; y0 = e.clientY; a = over.ty; b = over.tt; cv.setPointerCapture(e.pointerId); }); cv.addEventListener('pointermove', e => { if (!over.held) return; over.ty = clamp(a - (e.clientX - x0) * .005, -1.1, .8); over.tt = clamp(b + (e.clientY - y0) * .004, -.12, .6); }); for (const k of ['pointerup', 'pointercancel']) cv.addEventListener(k, () => { over.held = false; });
  }
  const can = () => !!cv || make();
  return {can, warm, open, close, ease, falls: {surf: WET, ski: WHITE}, get world() { return W; }};
})();
