/* The person on the stage (docs/design/figure.js) made small: two avatars of Microsoft's Rocketbox library (MIT licence, see
   docs/design/rider/LICENSE.txt) turned into the files in docs/design/rider.

     node tools/rider.mjs <folder> <meshopt_decoder.module.js>

   <folder> holds Sports_Male_01.mid.glb and Medical_Male_02.mid.glb from https://github.com/ch-bas/rocketbox-threejs (the avatars as
   glTF), and the decoder is that of the npm package meshoptimizer; neither is kept here. A Chrome does the pictures (CHROME=<path>).

   head.bin.gz, suit.bin.gz (somebody in swimming trunks: the wetsuit is painted on by the program) and coat.bin.gz (a padded jacket and
   trousers) hold: how many points and how many corners (two 32-bit numbers), the points and the corners (16 bits). A point is 28 bytes: its
   place (3 x 16 bits, 1/16384 m), how open to the light it lies, a spare one, its normal and its tangent (4 x 8 bits each), its place in
   the picture (2 x 16 bits), four bones and their shares (4 x 8 bits each). The bytes stand column by column, each as its difference from
   the point before: that packs to a good half. All of it stands in the same rest: arms half out, looking along z, the left side at +x. */
import {readFileSync, writeFileSync, mkdtempSync} from 'node:fs';
import {gzipSync} from 'node:zlib';
import {spawn} from 'node:child_process';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {pathToFileURL} from 'node:url';

const [, , from, decoder] = process.argv, to = new URL('../docs/design/rider/', import.meta.url), {MeshoptDecoder: D} = await import(pathToFileURL(decoder).href); await D.ready;

/* ---- reading a .glb ---- */
function glb(file) {
  const b = readFileSync(file), n = b.readUInt32LE(12), j = JSON.parse(b.subarray(20, 20 + n)), bin = b.subarray(28 + n), kept = {};
  const view = i => { if (kept[i]) return kept[i]; const v = j.bufferViews[i], e = v.extensions?.EXT_meshopt_compression; if (!e) return kept[i] = new Uint8Array(bin.subarray(v.byteOffset || 0, (v.byteOffset || 0) + v.byteLength)); const out = new Uint8Array(e.count * e.byteStride); D.decodeGltfBuffer(out, e.count, e.byteStride, bin.subarray(e.byteOffset || 0, (e.byteOffset || 0) + e.byteLength), e.mode, e.filter || 'NONE'); return kept[i] = out; };
  const acc = i => {
    const a = j.accessors[i], v = j.bufferViews[a.bufferView], u = view(a.bufferView), N = {SCALAR: 1, VEC2: 2, VEC3: 3, VEC4: 4, MAT4: 16}[a.type], t = a.componentType, S = {5120: 1, 5121: 1, 5122: 2, 5123: 2, 5125: 4, 5126: 4}[t], step = v.extensions?.EXT_meshopt_compression?.byteStride || v.byteStride || N * S, d = new DataView(u.buffer, u.byteOffset), k = a.normalized ? {5120: 1 / 127, 5121: 1 / 255, 5122: 1 / 32767, 5123: 1 / 65535}[t] : 1;
    const get = {5120: o => d.getInt8(o), 5121: o => d.getUint8(o), 5122: o => d.getInt16(o, true), 5123: o => d.getUint16(o, true), 5125: o => d.getUint32(o, true), 5126: o => d.getFloat32(o, true)}[t];
    return Array.from({length: a.count}, (_, c) => { const r = Array.from({length: N}, (_, q) => get((a.byteOffset || 0) + c * step + q * S) * k); return N === 1 ? r[0] : r; });
  };
  const img = name => { const v = j.bufferViews[j.images.find(i => i.name === name).bufferView]; return Buffer.from(bin.subarray(v.byteOffset || 0, (v.byteOffset || 0) + v.byteLength)); };
  return {j, acc, img};
}
const mul = (a, b) => { const r = new Array(16).fill(0); for (let c = 0; c < 4; c++) for (let i = 0; i < 4; i++) for (let k = 0; k < 4; k++) r[c * 4 + i] += a[k * 4 + i] * b[c * 4 + k]; return r; };
const placed = n => { if (n.matrix) return n.matrix; const [x, y, z, w] = n.rotation || [0, 0, 0, 1], s = n.scale || [1, 1, 1], t = n.translation || [0, 0, 0]; return [(1 - 2 * (y * y + z * z)) * s[0], 2 * (x * y + z * w) * s[0], 2 * (x * z - y * w) * s[0], 0, 2 * (x * y - z * w) * s[1], (1 - 2 * (x * x + z * z)) * s[1], 2 * (y * z + x * w) * s[1], 0, 2 * (x * z + y * w) * s[2], 2 * (y * z - x * w) * s[2], (1 - 2 * (x * x + y * y)) * s[2], 0, ...t, 1]; };
function world(j) { const W = [], up = []; j.nodes.forEach((n, i) => (n.children || []).forEach(c => up[c] = i)); const g = i => W[i] || (W[i] = up[i] == null ? placed(j.nodes[i]) : mul(g(up[i]), placed(j.nodes[i]))); j.nodes.forEach((_, i) => g(i)); return W; }

/* ---- the bones that are kept: face bones go with the head; an upper arm, a forearm and a thigh are two each, so that a turn about their own length is spread along them ---- */
export const BONES = ['pelvis', 'spine', 'spine1', 'spine2', 'neck', 'head', ...['L', 'R'].flatMap(s => ['clav', 'upA', 'upB', 'foA', 'foB', 'hand', 'thA', 'thB', 'calf', 'foot', 'toe', ...[0, 1, 2, 3, 4].flatMap(f => [0, 1, 2].map(k => 'f' + f + k))].map(b => b + s))];
const ID = Object.fromEntries(BONES.map((b, i) => [b, i])), sub = (a, b) => a.map((v, i) => v - b[i]), dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2], cross = (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]], norm = a => { const l = Math.hypot(...a) || 1; return a.map(v => v / l); };
const step = (a, b, x) => { x = Math.min(1, Math.max(0, (x - a) / (b - a))); return x * x * (3 - 2 * x); };
function boneOf(name, p, J) {      // [bone, share] of a joint of theirs, for a point at p
  const n = name.replace('Bip01 ', ''), m = n.match(/^([LR]) (.+)$/), one = {Pelvis: 'pelvis', Spine: 'spine', Spine1: 'spine1', Spine2: 'spine2', Neck: 'neck', Bip01: 'pelvis'}[n]; if (one) return [[one, 1]]; if (!m) return [['head', 1]];
  const [, s, b] = m, f = b.match(/^Finger(\d)(\d?)$/), at = k => J['Bip01 ' + s + ' ' + k], along = (a, c) => { const d = sub(c, a); return dot(sub(p, a), d) / dot(d, d); }; if (f) return [['f' + f[1] + (f[2] || 0) + s, 1]];
  const two = (a, c, x0, x1, t) => { const k = step(x0, x1, t); return [[a + s, 1 - k], [c + s, k]]; };
  if (b === 'UpperArm') return two('upA', 'upB', .1, .8, along(at('UpperArm'), at('Forearm'))); if (b === 'Forearm') return two('foA', 'foB', .15, .95, along(at('Forearm'), at('Hand'))); if (b === 'Thigh') return two('thA', 'thB', .05, .75, along(at('Thigh'), at('Calf')));
  return [[{Clavicle: 'clav', Hand: 'hand', Calf: 'calf', Foot: 'foot', Toe0: 'toe'}[b] + s, 1]];
}

function read(g, material) {
  const {j, acc} = g, W = world(j), node = j.nodes.find(n => n.mesh != null && j.meshes[n.mesh].primitives.some(p => j.materials[p.material].name === material)), prim = j.meshes[node.mesh].primitives.find(p => j.materials[p.material].name === material), skin = j.skins[node.skin], bind = acc(skin.inverseBindMatrices), M = skin.joints.map((n, i) => mul(W[n], bind[i])), names = skin.joints.map(n => j.nodes[n].name), J = {}; j.nodes.forEach((n, i) => J[n.name] = W[i].slice(12, 15));
  const A = prim.attributes, [P, N, T, B, S] = ['POSITION', 'NORMAL', 'TEXCOORD_0', 'JOINTS_0', 'WEIGHTS_0'].map(k => acc(A[k])), tri = acc(prim.indices), move = prim.extensions, scale = j.materials[prim.material].pbrMetallicRoughness.baseColorTexture.extensions?.KHR_texture_transform;
  if (move) console.log('extensions', Object.keys(move));
  const v = P.map((p, i) => { const q = [0, 0, 0], n = [0, 0, 0]; let all = 0; for (let k = 0; k < 4; k++) { const w = S[i][k], m = M[B[i][k]]; if (!w) continue; all += w; for (let c = 0; c < 3; c++) { q[c] += w * (m[c] * p[0] + m[4 + c] * p[1] + m[8 + c] * p[2] + m[12 + c]); n[c] += w * (m[c] * N[i][0] + m[4 + c] * N[i][1] + m[8 + c] * N[i][2]); } }
    const at = q.map(x => x / all), got = {}; for (let k = 0; k < 4; k++) if (S[i][k]) for (const [b, w] of boneOf(names[B[i][k]], at, J)) got[b] = (got[b] || 0) + w * S[i][k] / all;
    let l = Object.entries(got).filter(e => e[1] > .004).sort((a, b) => b[1] - a[1]).slice(0, 4); const t = l.reduce((a, e) => a + e[1], 0), w = l.map(e => Math.round(e[1] / t * 255)); w[0] += 255 - w.reduce((a, b) => a + b, 0); while (l.length < 4) { l.push(['pelvis', 0]); w.push(0); }
    let uv = T[i]; if (scale) uv = [uv[0] * (scale.scale?.[0] ?? 1) + (scale.offset?.[0] ?? 0), uv[1] * (scale.scale?.[1] ?? 1) + (scale.offset?.[1] ?? 0)];
    return {p: at, n: norm(n), uv, b: l.map(e => ID[e[0]]), w, t: [0, 0, 0], bt: [0, 0, 0]}; });
  for (let i = 0; i < tri.length; i += 3) { const [a, b, c] = [v[tri[i]], v[tri[i + 1]], v[tri[i + 2]]], e = sub(b.p, a.p), f = sub(c.p, a.p), [u1, v1] = sub(b.uv, a.uv), [u2, v2] = sub(c.uv, a.uv), d = u1 * v2 - u2 * v1; if (Math.abs(d) < 1e-12) continue; const t = e.map((x, k) => (x * v2 - f[k] * v1) / d), s = e.map((x, k) => (f[k] * u1 - x * u2) / d); for (const q of [a, b, c]) for (let k = 0; k < 3; k++) { q.t[k] += t[k]; q.bt[k] += s[k]; } }
  for (const q of v) { const k = dot(q.t, q.n); q.side = dot(cross(q.n, q.t), q.bt) < 0 ? -1 : 1; q.t = norm(q.t.map((x, i) => x - q.n[i] * k)); }
  return {v, tri, J};
}
/* how open to the light every point lies: rays over the half sphere it looks at, against everything within 30 cm */
function shade(list) {
  const T = list.flatMap(m => { const t = []; for (let i = 0; i < m.tri.length; i += 3) { const [a, b, c] = [0, 1, 2].map(k => m.v[m.tri[i + k]].p), e = sub(b, a), f = sub(c, a), mid = a.map((x, k) => (x + b[k] + c[k]) / 3); t.push({a, e, f, mid, r: Math.max(...[a, b, c].map(p => Math.hypot(...sub(p, mid))))}); } return t; }), dirs = Array.from({length: 72}, (_, i) => { const y = 1 - (i + .5) / 72 * 2, r = Math.sqrt(1 - y * y), a = i * 2.399963; return [r * Math.cos(a), y, r * Math.sin(a)]; }), FAR = .3;
  for (const m of list) for (const q of m.v) { const o = q.p.map((x, k) => x + q.n[k] * .002), near = T.filter(t => Math.hypot(...sub(t.mid, o)) < FAR + t.r); let all = 0, open = 0;
    for (const d of dirs) { const c = dot(d, q.n); if (c < .05) continue; all += c; let hit = FAR; for (const t of near) { const h = cross(d, t.f), det = dot(t.e, h); if (Math.abs(det) < 1e-10) continue; const s = sub(o, t.a), u = dot(s, h) / det; if (u < 0 || u > 1) continue; const k = cross(s, t.e), w = dot(d, k) / det; if (w < 0 || u + w > 1) continue; const l = dot(t.f, k) / det; if (l > 1e-4 && l < hit) hit = l; } open += c * Math.sqrt(hit / FAR); } q.o = open / all; }
}
function write(name, m, keep = () => true) {
  let {v, tri} = m; const t2 = []; for (let i = 0; i < tri.length; i += 3) if ([0, 1, 2].some(k => keep(v[tri[i + k]].p))) t2.push(tri[i], tri[i + 1], tri[i + 2]); const at = new Map(), used = []; tri = t2.map(i => { if (!at.has(i)) { at.set(i, used.length); used.push(v[i]); } return at.get(i); }); v = used;
  const S = 28, b = Buffer.alloc(v.length * S), i8 = x => Math.max(-127, Math.min(127, Math.round(x * 127)));
  v.forEach((q, i) => { const o = i * S; q.p.forEach((x, k) => b.writeInt16LE(Math.round(x * 16384), o + k * 2)); b[o + 6] = Math.round(q.o * 255); q.n.forEach((x, k) => b.writeInt8(i8(x), o + 8 + k)); q.t.forEach((x, k) => b.writeInt8(i8(x), o + 12 + k)); b.writeInt8(127 * q.side, o + 15); q.uv.forEach((x, k) => b.writeUInt16LE(Math.max(0, Math.min(65535, Math.round(x * 65535))), o + 16 + k * 2)); q.b.forEach((x, k) => b[o + 20 + k] = x); q.w.forEach((x, k) => b[o + 24 + k] = x); });
  // column by column, each byte as its difference; places as 16-bit differences first, so that their high bytes stay quiet
  const col = Buffer.alloc(b.length); for (let k = 0; k < S; k++) for (let i = 0; i < v.length; i++) col[k * v.length + i] = b[i * S + k] - (i ? b[(i - 1) * S + k] : 0) & 255;
  const c = Buffer.alloc(tri.length * 2); tri.forEach((x, i) => { const d = x - (i ? tri[i - 1] : 0) & 65535; c[i] = d & 255; c[tri.length + i] = d >> 8; }); const h = Buffer.alloc(8); h.writeUInt32LE(v.length, 0); h.writeUInt32LE(tri.length, 4);
  const z = gzipSync(Buffer.concat([h, col, c]), {level: 9}); writeFileSync(new URL(name, to), z); console.log(name, v.length, 'points', tri.length / 3, 'triangles', z.length, 'bytes');
}

const sport = glb(join(from, 'Sports_Male_01.mid.glb')), coat = glb(join(from, 'Medical_Male_02.mid.glb')), head = read(sport, 'm021_head'), body = read(sport, 'm021_body'), jacket = read(coat, 'm154_body');
shade([head, body]); write('head.bin.gz', head); write('suit.bin.gz', body); shade([jacket]); write('coat.bin.gz', jacket);
const show = J => JSON.stringify(Object.fromEntries(Object.entries(J).filter(([k]) => /^Bip01 (L |Pelvis|Spine|Neck|Head)/.test(k)).map(([k, p]) => [k.slice(6), p.map(x => +x.toFixed(4))])).valueOf()); console.log('joints', show(head.J)); if (show(jacket.J) !== show(head.J)) console.log('the coat has joints of its own', show(jacket.J));

/* ---- the pictures ---- */
if (!process.argv.includes('--mesh')) {
  const port = 9377, chrome = spawn(process.env.CHROME || 'C:/Program Files/Google/Chrome/Application/chrome.exe', ['--headless=new', '--remote-debugging-port=' + port, '--user-data-dir=' + mkdtempSync(join(tmpdir(), 'rider-')), 'about:blank']), sleep = ms => new Promise(r => setTimeout(r, ms));
  let t; for (let i = 0; i < 60 && !t; i++) { await sleep(150); try { t = (await (await fetch(`http://127.0.0.1:${port}/json`)).json()).find(x => x.type === 'page'); } catch {} }
  const ws = new WebSocket(t.webSocketDebuggerUrl); await new Promise(r => ws.onopen = r); let id = 0; const wait = {}; ws.onmessage = m => { const d = JSON.parse(m.data); if (d.id) wait[d.id](d.result || d.error); }; const send = (method, params = {}) => new Promise(r => { wait[++id] = r; ws.send(JSON.stringify({id, method, params})); });
  // `fill` runs the colours out over the black between the pieces, so that a small picture has no dark seams
  const make = async (name, img, size, q, how) => { const r = await send('Runtime.evaluate', {awaitPromise: true, returnByValue: true, expression: `(async () => { const i = new Image(); i.src = 'data:image/webp;base64,${img.toString('base64')}'; await i.decode(); const c = document.createElement('canvas'); c.width = c.height = ${size}; const g = c.getContext('2d', {willReadFrequently: true}); g.imageSmoothingQuality = 'high'; g.drawImage(i, 0, 0, ${size}, ${size}); const d = g.getImageData(0, 0, ${size}, ${size}), a = d.data; (${how})(a, ${size}); g.putImageData(d, 0, 0); return c.toDataURL('image/webp', ${q}).split(',')[1]; })()`}), b = Buffer.from(r.result.value, 'base64'); writeFileSync(new URL(name, to), b); console.log(name, size, b.length, 'bytes'); };
  const fill = (a, n) => { for (let r = 0; r < 14; r++) { const b = a.slice(); for (let y = 0; y < n; y++) for (let x = 0; x < n; x++) { const o = (y * n + x) * 4; if (b[o] + b[o + 1] + b[o + 2] > 24) continue; let s = [0, 0, 0], k = 0; for (const [i, j] of [[1, 0], [-1, 0], [0, 1], [0, -1]]) { const X = x + i, Y = y + j; if (X < 0 || Y < 0 || X >= n || Y >= n) continue; const p = (Y * n + X) * 4; if (b[p] + b[p + 1] + b[p + 2] > 24) { for (let c = 0; c < 3; c++) s[c] += b[p + c]; k++; } } if (k) for (let c = 0; c < 3; c++) a[o + c] = s[c] / k; } } };
  await make('head.webp', sport.img('m021_head_color'), 512, .84, fill); await make('suit.webp', sport.img('m021_body_color'), 512, .8, fill);
  await make('head-n.webp', sport.img('m021_head_normal'), 512, .8, () => {}); await make('suit-n.webp', sport.img('m021_body_normal'), 512, .82, () => {}); await make('coat-n.webp', coat.img('m154_body_normal'), 512, .84, () => {}); await make('coat.webp', coat.img('m154_body_color_blue'), 512, .8, fill);
  await send('Browser.close'); chrome.kill();
}
