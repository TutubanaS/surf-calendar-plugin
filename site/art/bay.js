// The model on the home page: a bay (and later a mountain) cut from sheets of paper, seen by a camera that the page moves.
// One drawing covers the canvas; for every pixel the ray from the eye goes down through the sheets, top sheet first, and
// stops at the first it meets. The sheets of the sea are the crests of the swell, along the arrival times the forecast's
// own sums gave for this bay (site/bake.mjs), so they bend round the point as the real ones do.
import {folk} from './folk.js';
export const N = 26, FOLK = 2;
const VERT = `#version 300 es
in vec2 a; void main(){ gl_Position = vec4(a, 0., 1.); }`;
const FRAG = `#version 300 es
precision highp float; precision highp sampler2D;
out vec4 frag;
uniform vec2 uRes, uShift; uniform vec3 uEye, uF, uR, uU; uniform float uFoc, uTime, uRise, uSwell, uTitle;
uniform int uMode, uTop; uniform float uZ[26]; uniform vec3 uCol[26]; uniform vec4 uText; uniform vec3 uTextSize; uniform vec3 uHot;
uniform sampler2D tA, tB, tT, tAlps, tText;
uniform vec3 uShade, uUp, uN; uniform vec4 uWho[2], uHow[2]; uniform float uKinds, uSheen, uSkip; uniform vec4 uTrail; uniform sampler2D tFolk, tTrail;
const vec2 SUN = vec2(-.95, -.35);
float hash(vec2 p){ p = fract(p * vec2(123.34, 345.45)); p += dot(p, p + 34.345); return fract(p.x * p.y); }
float noise(vec2 p){ vec2 i = floor(p), f = fract(p); f = f * f * (3. - 2. * f); return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y); }
// the title: x is how far inside a letter, y whether it is the hot word
vec2 letters(vec2 p){
  vec2 q = p - uText.xy; q = vec2(dot(q, uText.zw), dot(q, vec2(-uText.w, uText.z))) / uTextSize.xy + .5;
  if (q.x < 0. || q.y < 0. || q.x > 1. || q.y > 1.) return vec2(-1., 0.);
  vec2 s = texture(tText, q).rg; return vec2(s.r * uTextSize.z, s.g);
}
// one of the people: a cut-out that faces the eye, standing at uWho.xyz and uWho.w tall; uHow is which, turned how far, leaning how much, there or not
vec4 person(int k, vec3 q, float lod){
  vec3 d = q - uWho[k].xyz; vec2 u = vec2(dot(d, uR), dot(d, uUp)) / uWho[k].w; float s = sin(uHow[k].z), c = cos(uHow[k].z);
  u = vec2(u.x * c + u.y * s, u.y * c - u.x * s); if (abs(uHow[k].y) < .06) return vec4(0.); u.x /= uHow[k].y;
  u = vec2(u.x + .5, .885 - u.y); if (u.x < .004 || u.y < .004 || u.x > .996 || u.y > .996) return vec4(0.);
  return textureLod(tFolk, vec2((uHow[k].x + u.x) / uKinds, u.y), lod) * uHow[k].w;
}
// where the swell stands at a point of the sea, in waves. The arrival time is read to the last digit: the chip's own mixing of
// neighbours is too coarse for it and cuts the crests in steps
float phase(vec2 p, vec2 q, vec2 c){
  vec2 g = c * vec2(720., 480.) - .5, e = floor(g), f = g - e; ivec2 o = ivec2(e);
  float at = mix(mix(texelFetch(tT, o, 0).r, texelFetch(tT, o + ivec2(1, 0), 0).r, f.x), mix(texelFetch(tT, o + ivec2(0, 1), 0).r, texelFetch(tT, o + ivec2(1, 1), 0).r, f.x), f.y);
  return at + dot(q - c, vec2(2.4, 1.6)) * 8.15 * .55 - uTime;
}
// the light on the water between the crests: it runs in with them, brighter up their backs, and breaks into glints
float sheen(vec2 p){
  vec2 q = vec2((p.x * 100. + 150.) / 240., (p.y * 100. + 80.) / 160.), c = clamp(q, .002, .998); float k = texture(tA, c).z, ph = phase(p, q, c), u = ph - floor(ph + .5);
  float back = smoothstep(-.42, .02, u) * smoothstep(.2, .02, u), glint = smoothstep(.66, .8, noise(p * vec2(38., 46.) + vec2(uTime * 1.3, -uTime * .8))) * smoothstep(.45, .75, noise(p * 5. - uTime * .35));
  return (back * .3 - .06) * smoothstep(.1, .7, k) + glint * .34 * (.35 + back);
}
// how far inside sheet i the point is, in the model's own units (less than zero: outside)
float inside(int i, vec2 p){
  if (i == 0) return 1.;
  if (uMode == 1) {
    float block = .06 - length(max(abs(p) - vec2(1.135, .735), 0.)); if (block < -.02) return -1e5;       // a block of the land, cut straight
    vec2 h = texture(tAlps, p / vec2(2.4, 1.6) + .5).rg; return min((h.r * uRise - (float(i) - .5) / float(uTop)) / (max(h.g, .3) * uRise), block);
  }
  if (i == 8) return uTitle > 0. ? letters(p).x - (1. - uTitle) * .03 : -1.;
  vec2 q = vec2((p.x * 100. + 150.) / 240., (p.y * 100. + 80.) / 160.), c = clamp(q, .002, .998);
  vec4 a = texture(tA, c);       // shore, arrival, share, height
  if (i >= 10 && a.x > .02) return -a.x;      // (no land out at sea, no wave far inland: nothing more to look up)
  if ((i == 5 || i == 6 || i == 9) && a.x < -.05) return a.x;
  vec2 b = texture(tB, c).rg;       // how steep height and arrival are
  if (i <= 4) { float lev = i == 1 ? -42. : i == 2 ? -30. : i == 3 ? -18. : -8.; return max((a.w - lev) / max(b.r, 60.), -a.x); }
  if (i == 7) return -a.x;
  if (i >= 10) { float lev = 16. + float(i - 10) * 31. + (i > 14 ? float(i - 14) * 7. : 0.); return min((a.w - lev) / max(b.r, 60.), -a.x - .004 * float(i - 9)); }
  float ph = phase(p, q, c), n = floor(ph + .5), u = ph - n, wave = 1. / max(b.g, 4.);
  float set = noise(p * 1.7 + n * vec2(5.17, 9.71)), am = a.z * smoothstep(.12, .78, set) * uSwell;
  float d = i == 5 ? .40 * smoothstep(.04, .8, am) - .035 - abs(u + .02) : i == 6 ? .27 * smoothstep(.22, 1., am) - .03 - abs(u - .06) : .155 * smoothstep(.45, 1.1, am) - .02 - abs(u - .13);
  if (i == 9 && uTitle > 0.) d -= .055 * smoothstep(-.06, .02, letters(p).x);      // the foam runs over the title, but only just
  d *= wave;
  // what runs up the beach
  if (i >= 6) { float lap = (i == 6 ? .021 : .010) + (i == 6 ? .011 : .007) * sin(uTime * 6.283 + noise(p * 5.) * 5.); d = max(d, lap * smoothstep(.15, .7, a.z) - a.x); }
  return min(d, a.x + .004);
}
// punched-out paper snow: x is a flake, y the shadow it drops on what is behind
vec2 flakes(vec2 s){
  vec2 all = vec2(0.);
  for (int l = 0; l < 3; l++) {
    float k = 9. + 5. * float(l); vec2 u = s / uRes.y * k + vec2(sin(uTime * .3 + float(l)) * .5 + float(l) * 7.3, uTime * (.62 + .1 * float(l))), c = floor(u), f = fract(u) - .5; if (hash(c + 3.1 * float(l)) > .3) continue;
    vec2 o = (vec2(hash(c + 11.), hash(c + 29.)) - .5) * .6; float r = .035 + .05 * hash(c + 47.), px = k / uRes.y;
    all.x = max(all.x, clamp((r - length(f - o)) / px + .5, 0., 1.)); all.y = max(all.y, smoothstep(r * 1.5, r * .4, length(f - o + vec2(-.05, .07))));
  }
  return all;
}
// the lines the skiers have left in the snow so far
vec3 tracks(vec3 c, vec2 p){
  vec4 w = texture(tTrail, p / vec2(2.4, 1.6) + .5); float cut = max(w.r * step(w.g, uTrail.x) * uTrail.z, w.b * step(w.a, uTrail.y) * uTrail.w);
  return mix(c, mix(vec3(1.), vec3(.45, .6, .9), smoothstep(.6, .8, dot(c, vec3(.33)))), clamp(cut, 0., 1.) * .9);
}
void main(){
  vec2 s = gl_FragCoord.xy - uShift; vec3 r = normalize(uF + uR * s.x / uFoc + uU * s.y / uFoc);
  vec3 col = vec3(0.); float rem = 1.;
  // the people the ray meets, and how far off
  // (they always stand on top: no wave and no terrace covers them)
  for (int k = 0; k < 2; k++) { if (uHow[k].w < .01) continue; float t = dot(uWho[k].xyz - uEye, uN) / dot(r, uN); if (t > 0.) { vec4 c = person(k, uEye + r * t, max(0., log2(512. * t * dot(r, uF) / uFoc / uWho[k].w))); col += rem * c.rgb; rem *= 1. - c.a; } }
  vec2 snow = uMode == 1 ? flakes(gl_FragCoord.xy) * rem : vec2(0.); col += snow.x * vec3(.99, .995, 1.); rem -= snow.x;
  if (r.z < -.02 && uRise > 0.) for (int i = 25; i >= 0; i--) { if (i > uTop) continue;
    float t = (uZ[i] - uEye.z) / r.z; if (t < 0.) continue;
    vec2 p = uEye.xy + r.xy * t; float px = t * dot(r, uF) / uFoc * mix(1., -1. / r.z, .45), d = inside(i, p), cov = clamp(d / px + .5, 0., 1.);
    if (i == 0 && uMode == 1) cov = smoothstep(.5, 0., length(max(abs(p) - vec2(1.2, .8), 0.)));
    if (cov > 0.) {
      vec3 c = uCol[i]; if (i == 8 && uMode == 0 && letters(p).y > .5) c = uHot;
      if (uMode == 0 && uSheen > 0. && i < 5) c *= 1. + uSheen * sheen(p);
      float sh = 0.;
      for (int k = 1; k <= 4; k++) { int j = i + k; if (j > uTop) break; float up = uZ[j] - uZ[i], soft = .004 + up * .55; sh = max(sh, smoothstep(-soft, soft * .6, inside(j, p + SUN * up)) * (1. - .13 * float(k))); if (sh > 1. - .13 * float(k + 1)) break; }      // (what is higher still cannot make it darker)
      for (int k = 0; k < 2; k++) if (uHow[k].w > .01 && distance(p, uWho[k].xy) < uWho[k].w * 1.8) { vec3 q = vec3(p, uZ[i]), l = vec3(SUN, 1.); float h = dot(uWho[k].xyz - q, uN) / dot(l, uN); if (h > 0. && h < uWho[k].w * 1.4) sh = max(sh, person(k, q + l * h, 2.5).a * .85); }
      if (uMode == 1 && i > 0) c = tracks(c, p);
      c *= mix(vec3(1.), uShade, sh * .72);
      if (i > 0) c = mix(c, vec3(1.), .42 * smoothstep(2.4, .5, d / px));            // the cut edge catches the light
      float g = noise(p * 260.) * .6 + noise(p * 610.) * .4; c *= 1. + (g - .5) * .085 * smoothstep(.006, .001, px);
      if (i == 0 && uMode == 1) { float k = cov * .26 * sh; col += rem * k * uShade * .25; rem *= 1. - k; continue; }      // the mountain stands on the page itself: only its shadow is drawn
      col += rem * cov * c; rem *= 1. - cov;
      if (rem < .01) break;
    }
    // the side of the sheet, where the ray goes in under its top
    // (at sea only where the edge is near enough for that; the mountain is a block with a straight wall: further out nothing of it is seen, and looking costs as much again as the sheet itself)
    if (i > 0 && d > -px * 2. - uSkip * .05 * length(r.xy) / -r.z) {
      float th = min(uZ[i] - uZ[i - 1], i == 8 && uMode == 0 ? .03 : .05), t2 = (uZ[i] - th - uEye.z) / r.z; vec2 p2 = uEye.xy + r.xy * t2; float w = clamp(inside(i, p2) / px + .5, 0., 1.);
      if (w > 0.) { vec3 c = uCol[i]; if (i == 8 && uMode == 0 && letters(p2).y > .5) c = uHot; float lum = dot(c, vec3(.3, .5, .2)); c *= mix(uShade, vec3(1.), .1 + (uMode == 1 ? .16 : .46) * lum * lum); if (uMode == 1) c = tracks(c, p2); col += rem * w * c; rem *= 1. - w; if (rem < .01) break; }
    }
  }
  if (uMode == 1) { float k = snow.y * .3 * (1. - snow.x); col = mix(col, uShade * .7 * (1. - rem), k); col += rem * k * uShade * .9; rem *= 1. - k; }
  frag = vec4(col, 1. - rem);
}`;
const hex = h => [1, 3, 5].map(i => parseInt(h.slice(i, i + 2), 16) / 255);
export const SEA = {
  z: [0, .010, .020, .030, .040, .054, .066, .070, .084, .096, .118, .146, .174, .202, .230, .258, .286, .314],
  shade: [.42, .56, .62],
  col: ['#0F252D', '#14303A', '#19404C', '#1C5562', '#2F7F86', '#1F6F7A', '#7DB7B6', '#E9E2D2', '#FFFFFF', '#E6F0ED', '#D6DFDD', '#DEE6E4', '#E5EBE9', '#EBF0EE', '#F0F4F2', '#F5F8F6', '#FAFBFA', '#FFFFFF'].map(hex)};
export const SNOW = {
  shade: [.40, .50, .74],
  z: Array.from({length: N}, (_, i) => i * .029),
  col: Array.from({length: N}, (_, i) => { const stops = [[0, '#1D2943'], [.15, '#2A3F74'], [.21, '#3D64AF'], [.4, '#6D9BDD'], [.6, '#B4CFF6'], [.76, '#E9F1FD'], [1, '#FFFFFF']], u = i / (N - 1), k = Math.max(1, stops.findIndex(s => s[0] >= u)), [a, A] = stops[k - 1], [b, B] = stops[k], f = (u - a) / (b - a); return hex(A).map((v, n) => v + (hex(B)[n] - v) * f); })};

export async function load(url) {
  const all = await new Response((await fetch(url)).body.pipeThrough(new DecompressionStream('gzip'))).arrayBuffer(), n = new DataView(all).getUint32(0, true);
  const meta = JSON.parse(new TextDecoder().decode(new Uint8Array(all, 4, n))), out = {};
  let at = 4 + n;
  for (const p of meta.parts) { const a = p.bits === 16 ? new Uint16Array(p.n) : new Uint8Array(p.n), raw = new Uint8Array(all, at, p.n * p.bits / 8), w = p.w;
    // (each number is kept as what it differs from its neighbours, the high bytes first and the low ones after: site/pack.mjs)
    for (let i = 0; i < p.n; i++) { const x = i % w, l = x ? a[i - 1] : 0, u = i >= w ? a[i - w] : 0, d = x && i >= w ? a[i - w - 1] : 0; a[i] = (p.bits === 16 ? raw[i] << 8 | raw[p.n + i] : raw[i]) + l + u - d; }
    const top = p.bits === 16 ? 65535 : 255; out[p.name] = Float32Array.from(a, v => p.lo + v / top * (p.hi - p.lo)); at += p.n * p.bits / 8; }
  out.meta = meta; return out;
}
const grow = (a, w, h, W, H) => { const o = new Float32Array(W * H); for (let j = 0; j < H; j++) for (let i = 0; i < W; i++) { const x = Math.max(0, Math.min(w - 1.001, (i + .5) * w / W - .5)), y = Math.max(0, Math.min(h - 1.001, (j + .5) * h / H - .5)), q = x | 0, k = y | 0, u = x - q, v = y - k, n = k * w + q; o[j * W + i] = (a[n] * (1 - u) + a[n + 1] * u) * (1 - v) + (a[n + w] * (1 - u) + a[n + w + 1] * u) * v; } return o; };
const soft = (a, w, h, r) => { for (const [n, m, si, sj] of [[h, w, w, 1], [w, h, 1, w]]) for (let j = 0; j < n; j++) { const l = new Float32Array(m); let s = 0, c = 0; for (let i = -r; i < m; i++) { if (i + r < m) { s += a[j * si + (i + r) * sj]; c++; } if (i - r > 0) { s -= a[j * si + (i - r - 1) * sj]; c--; } if (i >= 0) l[i] = s / c; } for (let i = 0; i < m; i++) a[j * si + i * sj] = l[i]; } return a; };
const steep = (a, w, h, unit) => { const o = new Float32Array(w * h); for (let j = 0; j < h; j++) for (let i = 0; i < w; i++) { const x0 = Math.max(0, i - 1), x1 = Math.min(w - 1, i + 1), y0 = Math.max(0, j - 1), y1 = Math.min(h - 1, j + 1); o[j * w + i] = Math.hypot((a[j * w + x1] - a[j * w + x0]) / (x1 - x0), (a[y1 * w + i] - a[y0 * w + i]) / (y1 - y0)) / unit; } return o; };

// How far each point of a drawing is from its edge (Felzenszwalb and Huttenlocher's distance transform).
function distance(ink, w, h) {
  const pass = on => {
    const f = new Float32Array(w * h), INF = 1e9; for (let i = 0; i < f.length; i++) f[i] = (ink[i] > .5) === on ? INF : 0;
    const line = (n, at, step) => { const v = new Int32Array(n), z = new Float32Array(n + 1), g = new Float32Array(n); for (let i = 0; i < n; i++) g[i] = f[at + i * step]; let k = 0; z[0] = -INF; z[1] = INF; for (let q = 1; q < n; q++) { let s; do { const r = v[k]; s = (g[q] + q * q - g[r] - r * r) / (2 * q - 2 * r); } while (s <= z[k] && --k > -1); k++; v[k] = q; z[k] = s; z[k + 1] = INF; } k = 0; for (let q = 0; q < n; q++) { while (z[k + 1] < q) k++; f[at + q * step] = (q - v[k]) ** 2 + g[v[k]]; } };
    for (let x = 0; x < w; x++) line(h, x, w); for (let y = 0; y < h; y++) line(w, y * w, 1);
    return f;
  };
  const a = pass(true), b = pass(false); return a.map((v, i) => Math.sqrt(v) - Math.sqrt(b[i]) );
}

// lets the page draw a frame between two pieces of work: together they held it still for a quarter of a second, on a phone for one
export const breath = () => new Promise(r => setTimeout(r, 0));
// cuts: which of the people's cut-outs are wanted (all of them, or only the two who ski: a smaller picture to make and to keep)
export async function bay(canvas, data, cuts = [0, 1, 2, 3, 4]) {
  const gl = canvas.getContext('webgl2', {alpha: true, premultipliedAlpha: true, antialias: false, powerPreference: 'high-performance'});
  if (!gl) return null;
  const sh = (type, src) => { const s = gl.createShader(type); gl.shaderSource(s, src); gl.compileShader(s); if (!gl.getShaderParameter(s, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(s)); return s; };
  const pr = gl.createProgram(); gl.attachShader(pr, sh(gl.VERTEX_SHADER, VERT)); gl.attachShader(pr, sh(gl.FRAGMENT_SHADER, FRAG)); gl.linkProgram(pr);
  if (!gl.getProgramParameter(pr, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(pr));
  gl.useProgram(pr); gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer()); gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 3, -1, -1, 3]), gl.STATIC_DRAW);
  const a = gl.getAttribLocation(pr, 'a'); gl.enableVertexAttribArray(a); gl.vertexAttribPointer(a, 2, gl.FLOAT, false, 0, 0);
  let high = null;
  const at = {}, u = n => n in at ? at[n] : at[n] = gl.getUniformLocation(pr, n);
  const tex = (unit, name, w, h, ch, arr) => { const t = gl.createTexture(); gl.activeTexture(gl.TEXTURE0 + unit); gl.bindTexture(gl.TEXTURE_2D, t); gl.pixelStorei(gl.UNPACK_ALIGNMENT, 1); const [inner, fmt] = ch === 4 ? [gl.RGBA16F, gl.RGBA] : ch === 1 ? [gl.R32F, gl.RED] : [gl.RG16F, gl.RG]; gl.texImage2D(gl.TEXTURE_2D, 0, inner, w, h, 0, fmt, gl.FLOAT, arr); for (const p of [gl.TEXTURE_MIN_FILTER, gl.TEXTURE_MAG_FILTER]) gl.texParameteri(gl.TEXTURE_2D, p, ch === 1 ? gl.NEAREST : gl.LINEAR); for (const p of [gl.TEXTURE_WRAP_S, gl.TEXTURE_WRAP_T]) gl.texParameteri(gl.TEXTURE_2D, p, gl.CLAMP_TO_EDGE); gl.uniform1i(u(name), unit); return t; };
  {
    const W = 720, H = 480, d = data; await breath(); let T = grow(d.T, 240, 160, W, H); for (const r of [9, 7, 5]) { await breath(); T = soft(T, W, H, r); } T = T.map(v => v * .55); await breath();
    const K = soft(grow(d.K, 240, 160, W, H), W, H, 4); await breath(); const D = soft(grow(d.D, 240, 160, W, H), W, H, 6); await breath(); const L = soft(grow(d.land, 360, 240, W, H), W, H, 3), S = d.shore; await breath();
    const E = soft(Float32Array.from(S, (s, i) => s > 0 ? -D[i] : L[i]), W, H, 3), unit = 1 / 300; await breath(); const gE = soft(steep(E, W, H, unit), W, H, 2); await breath(); const gT = soft(steep(T, W, H, unit), W, H, 4), A = new Float32Array(W * H * 4), B = new Float32Array(W * H * 2); await breath();
    for (let i = 0; i < W * H; i++) { A[4 * i] = S[i] / 100; A[4 * i + 1] = T[i]; A[4 * i + 2] = K[i]; A[4 * i + 3] = E[i]; B[2 * i] = gE[i]; B[2 * i + 1] = gT[i]; }
    await breath(); tex(0, 'tA', W, H, 4, A); await breath(); tex(1, 'tB', W, H, 2, B); tex(4, 'tT', W, H, 1, T); await breath();
  }
  {
    const w = 360, h = 240, W = 720, H = 480, m = soft(grow(data.alps, w, h, W, H), W, H, 2), top = m.reduce((s, v) => Math.max(s, v), 0), q = new Float32Array(W * H); await breath();
    const low = m.reduce((s, v) => Math.min(s, v), 1e9); for (let i = 0; i < W * H; i++) q[i] = .03 + .97 * (m[i] - low) / (top - low);
    await breath(); const g = soft(steep(q, W, H, 1 / 300), W, H, 1), B = new Float32Array(W * H * 2); for (let i = 0; i < W * H; i++) { B[2 * i] = q[i]; B[2 * i + 1] = g[i]; }
    await breath(); high = q; tex(2, 'tAlps', W, H, 2, B); await breath();
  }
  let text = null, size = [1, 1, 1];
  // the people's paper
  const paper = await folk(breath, cuts);
  { const t = gl.createTexture(); gl.activeTexture(gl.TEXTURE5); gl.bindTexture(gl.TEXTURE_2D, t); gl.pixelStorei(gl.UNPACK_PREMULTIPLY_ALPHA_WEBGL, true); gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA8, gl.RGBA, gl.UNSIGNED_BYTE, paper); gl.pixelStorei(gl.UNPACK_PREMULTIPLY_ALPHA_WEBGL, false); gl.generateMipmap(gl.TEXTURE_2D); gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR_MIPMAP_LINEAR); gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE); gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE); gl.uniform1i(u('tFolk'), 5); }
  // A run: down the mountain from a place near its top, in turns, and the line it leaves in the snow
  const steep1 = (x, y) => { const f = (a, b) => high[Math.max(0, Math.min(479, Math.round((b / 1.6 + .5) * 480))) * 720 + Math.max(0, Math.min(719, Math.round((a / 2.4 + .5) * 720)))], e = .03; return [f(x + e, y) - f(x - e, y), f(x, y + e) - f(x, y - e), f(x, y)]; };
  const run = (x, y, wide, beat) => { const way = []; let ux = 0, uy = -1; for (let n = 0; n < 1100; n++) { const [gx, gy, h] = steep1(x, y); way.push([x, y, h]); if (h < .17 && n > 30) break; const l = Math.hypot(gx, gy) || 1; ux += (-gx / l - ux) * .06; uy += (-gy / l - uy) * .06; const m = Math.hypot(ux, uy) || 1, s = Math.sin(n / beat) * wide, dx = ux / m - uy / m * s, dy = uy / m + ux / m * s, k = Math.hypot(dx, dy); x += dx / k * .0032; y += dy / k * .0032; } for (let r = 0; r < 14; r++) for (let i = 1; i < way.length - 1; i++) way[i][2] = (way[i - 1][2] + way[i][2] * 2 + way[i + 1][2]) / 4; return way; };
  await breath();
  const runs = [run(.74, .43, 1.5, 24), run(.5, .2, 1.7, 19)];
  { const W = 720, H = 480, B = new Float32Array(W * H * 4); for (let i = 0; i < W * H; i++) B[4 * i + 1] = B[4 * i + 3] = 9; runs.forEach((way, k) => way.forEach(([x, y], n) => { const X = (x / 2.4 + .5) * W - .5, Y = (y / 1.6 + .5) * H - .5; for (let j = Math.floor(Y) - 3; j <= Y + 3; j++) for (let i = Math.floor(X) - 3; i <= X + 3; i++) { if (i < 0 || j < 0 || i >= W || j >= H) continue; const o = 4 * (j * W + i) + 2 * k, d = Math.hypot(i - X, j - Y); B[o] = Math.max(B[o], Math.max(0, Math.min(1, 1.75 - d))); if (d < 2.6 && B[o + 1] > 5) B[o + 1] = n / way.length; } })); tex(6, 'tTrail', W, H, 4, B); }
  // where everybody is on the slope at `sec` (the sea has nobody: the one surfer there rides the swell that is shown, art/flow.js)
  let turned = [1, 1], lean = [0, 0], then = 0;
  const people = (c, e) => {
    const y = c.yaw * Math.PI / 180, rx = Math.cos(y), ry = Math.sin(y), out = [], big = e.big || 1, dt = Math.max(0, Math.min(.05, e.sec - then || 0)); then = e.sec || 0;
    if (e.mode) runs.forEach((way, i) => { const fast = way.length / 9.5, T = 12.4, s = ((e.sec + i * 6.2) % T + T) % T * fast, n = Math.min(way.length - 2, s | 0), a = way[n], b = way[n + 1], f = Math.min(1, s - n), m = way[Math.min(way.length - 1, n + 14)], dx = (m[0] - a[0]) * rx + (m[1] - a[1]) * ry, v = Math.max(0, Math.min(1, s / fast * 2, (way.length + 1.2 * fast - s) / fast)) * Math.max(0, Math.min(1, e.rise * 1.6 - .6));
      const want = Math.max(-1, Math.min(1, dx * 60)); turned[i] += (want - turned[i]) * (1 - Math.exp(-dt * 7.5)); lean[i] += ((want - turned[i]) * -.34 - turned[i] * .1 - lean[i]) * (1 - Math.exp(-dt * 9)); const pump = Math.sin(e.sec * 5.2 + i * 2);      // (into the turn as the edges change, and a little down with every one)
      trail[i] = s / way.length; trail[2 + i] = Math.max(0, Math.min(1, (way.length + 2.4 * fast - s) / fast)) * e.rise;
      out.push([a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f, (a[2] + (b[2] - a[2]) * f) * e.rise * (SNOW.z[N - 1]) + .02 + .0025 * pump * big, .185 * big * (1 + .018 * pump), Math.max(0, cuts.indexOf(3 + i)), turned[i], lean[i], cuts.includes(3 + i) ? Math.max(0, v) : 0]); });
    while (out.length < FOLK) out.push([0, 0, 0, 1, 0, 1, 0, 0]);
    return out;
  };
  const trail = [0, 0, 0, 0];
  const api = {
    paper,      // everybody's cut-outs, side by side
    folk: [],      // where everybody was in the last drawing: x, y, z, how tall … there or not
    // lines of [words, hot]; `wide` is how wide the title lies in the model, `tall` stretches it against the slant of the view
    async title(lines, font, wide, tall, lh = .9) {
      const PX = 260, c = document.createElement('canvas'), g = c.getContext('2d', {willReadFrequently: true}), face = () => { g.font = font.replace('$', PX); g.letterSpacing = '-9px'; }; c.style.fontStretch = '125%'; face();
      const w = Math.ceil(Math.max(...lines.map(l => g.measureText(l[0]).width))) + 104, lead = PX * lh, h = Math.ceil(lead * lines.length + 104);
      c.width = w; c.height = h; face(); g.textBaseline = 'alphabetic'; const ink = [0, 1].map(hot => { g.clearRect(0, 0, w, h); lines.forEach(([s, on], i) => { if (!on === !hot) g.fillText(s, 52, 40 + lead * (i + .84)); }); const im = g.getImageData(0, 0, w, h).data; return Float32Array.from({length: w * h}, (_, i) => im[4 * i + 3] / 255); });
      await breath(); const cold = soft(distance(ink[0], w, h), w, h, 1); await breath(); const hot = soft(distance(ink[1], w, h), w, h, 1); await breath(); const out = new Float32Array(w * h * 2); for (let i = 0; i < w * h; i++) { out[2 * i] = Math.max(cold[i], hot[i]) / 60; out[2 * i + 1] = hot[i] > cold[i] ? 1 : 0; }
      if (text) gl.deleteTexture(text); text = tex(3, 'tText', w, h, 2, out); size = [wide, wide * h / w * tall, 60 * wide / w]; api.size = size;
    },
    size,
    // c: the eye's target x and y, yaw (0 looks north), pitch (90 looks down), distance d, scale s in pixels a unit, and the
    // target's place on the canvas; e: what the model is doing
    draw(c, e) {
      const W = canvas.width, H = canvas.height, k = W / canvas.clientWidth, y = c.yaw * Math.PI / 180, t = c.pitch * Math.PI / 180, sy = Math.sin(y), cy = Math.cos(y), st = Math.sin(t), ct = Math.cos(t);
      const f = [sy * ct, -cy * ct, -st], look = e.mode ? SNOW : SEA;
      gl.viewport(0, 0, W, H); gl.uniform2f(u('uRes'), W, H); gl.uniform2f(u('uShift'), c.sx * k, H - c.sy * k);
      gl.uniform3f(u('uEye'), c.x - f[0] * c.d, c.y - f[1] * c.d, (c.z || 0) - f[2] * c.d); gl.uniform3f(u('uF'), ...f); gl.uniform3f(u('uR'), cy, sy, 0); gl.uniform3f(u('uU'), sy * st, -cy * st, ct);
      gl.uniform1f(u('uFoc'), c.s * c.d * k); gl.uniform1f(u('uTime'), e.time); gl.uniform1f(u('uRise'), e.rise); gl.uniform1f(u('uSwell'), e.swell); gl.uniform1f(u('uTitle'), e.title); gl.uniform1f(u('uSheen'), e.sheen || 0); gl.uniform1f(u('uKinds'), cuts.length); gl.uniform1f(u('uSkip'), e.skip ?? (e.mode ? 1e9 : 2.5)); gl.uniform1i(u('uMode'), e.mode); gl.uniform1i(u('uTop'), look.z.length - 1); gl.uniform3f(u('uShade'), ...look.shade);
      gl.uniform1fv(u('uZ'), look.z); gl.uniform3fv(u('uCol'), look.col.flat()); gl.uniform3f(u('uHot'), 1, .478, .169);
      const q = e.at || [0, 0, 0], ta = q[2] * Math.PI / 180; gl.uniform4f(u('uText'), q[0], q[1], Math.cos(ta), Math.sin(ta)); gl.uniform3f(u('uTextSize'), ...size);
      // the cut-outs stand up and lean back towards the eye
      let up = [sy * st, -cy * st, ct + .55]; const l = Math.hypot(...up); up = up.map(v => v / l); const nn = [sy * up[2], -cy * up[2], cy * up[1] - sy * up[0]]; gl.uniform3f(u('uUp'), ...up); gl.uniform3f(u('uN'), ...nn);
      const who = api.folk = people(c, e);
      gl.uniform4fv(u('uWho'), who.flatMap(w => w.slice(0, 4))); gl.uniform4fv(u('uHow'), who.flatMap(w => w.slice(4))); gl.uniform4f(u('uTrail'), ...trail);
      gl.clearColor(0, 0, 0, 0); gl.clear(gl.COLOR_BUFFER_BIT); gl.drawArrays(gl.TRIANGLES, 0, 3);
    },
    // how high the mountains stand there, in the model's units
    high: (x, y) => steep1(x, y)[2] * SNOW.z[N - 1],
    // where a point of the model stands on the page
    spot(c, p) {
      const y = c.yaw * Math.PI / 180, t = c.pitch * Math.PI / 180, sy = Math.sin(y), cy = Math.cos(y), st = Math.sin(t), ct = Math.cos(t), v = [p[0] - c.x, p[1] - c.y, p[2] - (c.z || 0)];
      const deep = v[0] * sy * ct - v[1] * cy * ct - v[2] * st + c.d, f = c.s * c.d / deep; return [c.sx + (v[0] * cy + v[1] * sy) * f, c.sy - (v[0] * sy * st - v[1] * cy * st + v[2] * ct) * f, deep];
    },
  };
  return api;
}
