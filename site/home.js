// The home page's story: the page stays where it is and the model moves. How far one has scrolled is one number, p, from
// 0 to 1; everything on the stage is placed from it. It opens on two phones, one at the sea and one in the mountains. The
// first stretch (DIVE of the way) goes into the first: its map comes towards the reader, turns to paper and becomes the
// world. What comes after is counted from there (p, up to END): round the point, out into the phone again, the score, a sun that turns
// over into a snowflake, then the other phone, through the mountains on its day card into theirs, and
// out again for their score and for what to take.
import {bay, load, breath} from './art/bay.js';
import {surfer} from './art/folk.js';
import {gear} from './art/gear.js';
import {flow, band, even, flecks} from './art/flow.js';
import {cams, lit} from './art/cams.js';
import {app, MELT} from './art/app.js';
const $ = id => document.getElementById(id), stage = document.querySelector('.stage'), track = document.querySelector('.track'), cv = $('model'), phone = $('phone'), slope = $('slope'), root = document.documentElement;
const clamp = (v, a = 0, b = 1) => Math.max(a, Math.min(b, v)), mix = (a, b, t) => a + (b - a) * t, ease = t => t * t * (3 - 2 * t), part = (p, a, b) => clamp((p - a) / (b - a)), step = (p, a, b) => ease(part(p, a, b));
const DIVE = .1, END = 2.67, BEND = .28, GALE = .3, DARK = !document.documentElement.classList.contains('film') && !lit().length, CAM = DARK ? .02 : .22,      // (DARK: night at every camera, and their scene is left out)
  calm = matchMedia('(prefers-reduced-motion:reduce)');
for (const f of [phone, slope]) f.querySelectorAll('i').forEach((e, i) => e.style.setProperty('--n', i));

// where the eye is: [p, x, y, yaw, pitch, distance, how much of the model fits across on a wide screen, and on a phone]
const PATH = [
  [0, -.78, -.47, 135, 57, 1.8, 1.5, .78],
  [.05, -.77, -.46, 135, 56, 1.8, 1.48, .77],
  [.12, -.42, -.2, 112, 42, 1.25, 1.2, .74],
  [.20, -.04, .05, 24, 50, 1.55, 1.42, .94],      // one view for all that is said about the swell: only the swell moves
  [.33, -.02, .04, 18, 52, 1.6, 1.44, .95],
  [.385, 0, .02, 0, 84, 3.2, 1.5, .95],
  [.40, 0, 0, 0, 90, 6, 1.5, .95],
];
function eye(p, W) {
  let i = 0; while (i < PATH.length - 2 && p > PATH[i + 1][0]) i++;
  const k = [PATH[Math.max(0, i - 1)], PATH[i], PATH[i + 1], PATH[Math.min(PATH.length - 1, i + 2)]], h = k[2][0] - k[1][0], t = clamp((p - k[1][0]) / h), wide = clamp((W / innerHeight - .6) / .7);
  const v = n => { const m = (a, b, c) => { const s = (b[n] - a[n]) / (b[0] - a[0] || 1), r = (c[n] - b[n]) / (c[0] - b[0] || 1); return s * r <= 0 ? 0 : 2 * s * r / (s + r); }, m0 = i ? m(k[0], k[1], k[2]) : 0, m1 = i < PATH.length - 2 ? m(k[1], k[2], k[3]) : 0, t2 = t * t, t3 = t2 * t; return (2 * t3 - 3 * t2 + 1) * k[1][n] + (t3 - 2 * t2 + t) * h * m0 + (3 * t2 - 2 * t3) * k[2][n] + (t3 - t2) * h * m1; };
  return {x: v(1), y: v(2), yaw: v(3), pitch: v(4), d: v(5), s: W / mix(v(7), v(6), wide)};
}
// the map's card on the phone's screen, and the place's pin, as shares of the screen (site/img/map.webp)
const CARD = {l: 49 / 1320, r: 1 - 1271 / 1320, t: 540 / 2868, b: 1 - 1319 / 2868}, PIN = [659.5 / 1320, 929 / 2868], UNIT = 1200 / 1320;
// the other phone's map lies in the same place on its screen (site/img/skimap.webp): one of the mountain model's units is this much of the screen (site/bake.mjs: 400 pixels of zoom 12 are 2.4 units; the app's map stands at zoom 12.5)
const UNIT2 = 400 / 2.4 * Math.SQRT2 * 3 / 1320;

let W = 0, H = 0, side_ = 0, narrow = false, rem = 16, pw = 0, ph = 0, model = null, res = Math.min(devicePixelRatio || 1, matchMedia('(pointer:coarse)').matches ? 1.6 : 2), now = 0, last = 0, clock = 3.2, seen = true, slow = 0;
function size() {
  const wide = innerWidth, tall = stage.clientHeight; if (wide === W && Math.abs(tall - H) < 2) return;
  const was = narrow; W = wide; H = tall; narrow = W < 832; pw = narrow ? Math.min(W * .68, H * (H < 640 ? .54 : .62) / 2.17) : Math.min((H > 900 ? 684 + (H - 900) * .2 : H * .76) / 2.17, W * .27); ph = pw * 2.1727;      // on a tall screen the phone grows slower than the screen
  rem = parseFloat(getComputedStyle(root).fontSize); side_ = Math.min(W, 90 * rem);      // how wide the words and the phone stand apart: with the words, not with the screen
  coin = narrow ? W * .36 : film_() ? H * .28 : ph * .37; stage.style.setProperty('--pw', pw + 'px'); stage.style.setProperty('--coin', coin + 'px'); lead(); fit(); sized(); if (model && was !== narrow) name();
}
// how far down the words of the opening reach: the phones begin there
let words = 260, coin = 200, foot2 = 300; const lead = () => { boxes = {}; const g = $('g2').lastElementChild; foot2 = g.offsetHeight + g.offsetTop; words = narrow ? $('lead').getBoundingClientRect().bottom - stage.getBoundingClientRect().top : H * .14; };
const stream = $('flow'), at_ = stream.style; let arrows = null, ways = [], winds = null;
const rack = $('rack'), rackAt = rack.style; let racks = null;
// How finely things are drawn: the screen's own pixels up to two a point, but never more than PIXELS of them in all. A chip
// has to work out every one of them every time, and on a large screen twice the points was eight million.
const PIXELS = film_() ? 9e9 : 2.4e6, fine = most => Math.min(res, most, Math.sqrt(PIXELS / (W * H)));
function film_() { return root.classList.contains('film'); }
const fit = () => { const k = fine(2), k2 = fine(1.5); cv.width = Math.round(W * k); cv.height = Math.round(H * k); for (const c of [rack, stream]) { c.width = Math.round(W * k2); c.height = Math.round(H * k2); } };
const name = () => narrow ? model.title([['Is it'], ['worth'], ['the'], ['trip?', 1]], '900 $px Archivo', .56, 1.12, .9) : model.title([['Is it worth'], ['the trip?', 1]], '900 $px Archivo', .92, 1.2, .94);
const set = (el, key, v) => { const had = el.had || (el.had = {}); if (had[key] !== v) { had[key] = v; el.style[key] = v; } };
const show = (el, v, dy = 0) => { set(el, 'opacity', +v.toFixed(3)); set(el, 'visibility', v > .01 ? 'visible' : 'hidden'); if (dy !== null) set(el, 'transform', dy ? `translateY(${dy.toFixed(1)}px)` : ''); };
const beat = (id, p, a, b, c, d) => { const i = step(p, a, b), o = step(p, c, d); show($(id), i * (1 - o), (1 - i) * 46 - o * 46); };
const parts = [8.7, -1.65, -.25], bars = [...document.querySelectorAll('#b3 li')];

// The app running in the phone as the page opens (art/app.js), at the sea and in the snow by turns; the words beside it turn
// with it. It has a clock of its own, which stands still once the page goes on: under it lies the picture the dive starts from.
const box = $('app'), words_ = [...document.querySelectorAll('h1 span')]; let live = null, appAt = MELT, showing = 0, playing = false, tone = 0;
// what stands under them: another sentence at every turn, ten for the sea and ten for the snow, one after the other
const SAY = [['Every hour at 160 surf spots gets a score from 0 to 10.', 'It follows the swell round the headland and into your bay.', 'The size at the beach, not out at sea.', 'Good hours in a row become a window in your calendar.', 'It says which board and which wetsuit to take.', 'Live cameras show the beach before you drive.', 'The wind over the water, not over the land behind it.', 'The tide counts wherever a spot cares about it.', 'From the Netherlands to Morocco, by way of Portugal.', 'A note at six in the morning says where to go today.'],
  ['Every hour at 63 ski resorts gets a score from 0 to 10.', 'The forecast is for high up on the lifts, not for the village.', 'It says where the snow turns to rain.', 'New snow, snow on the ground, sky and wind in one number.', 'Too much wind and the lifts stop. The score knows.', 'It says which skis, goggles and layers to take.', 'Live cameras show the slopes before you leave.', 'Powder days go straight into your calendar.', 'From Uludağ to Zermatt, by way of Bansko.', 'On a powder day it points you to the avalanche bulletin.']];
const say_ = $('say'), said = [0, 0]; let saying = 0;
const say = i => { const text = SAY[i][said[i]++ % SAY[i].length]; say_.classList.add('swap'); clearTimeout(saying); saying = setTimeout(() => { say_.textContent = text; say_.classList.remove('swap'); }, 230); };
const dawn = $('dawn'), [cold_, sea_0, snow_0, sun_0] = ['.cold', '.sea', '.snow', '.sun'].map(q => dawn.querySelector(q));
const turnTo = i => { if (i === showing) return; showing = i; if (playing) say(i); words_.forEach((w, k) => { w.classList.toggle('was', k !== i && w.classList.contains('on')); w.classList.toggle('on', k === i); }); };
const sized = () => { if (live) live.size(pw, Math.min(devicePixelRatio || 1, 3)); };
app(box).then(a => { live = a; sized(); live.draw(appAt); }).catch(e => console.warn(e));
// the phone as the page opens: turned a little, and with the hand that moves over it
const film = root.classList.contains('film');        // (site/film/: the subtitles stand low there, the mountain above them)
let hand = [0, 0], held2 = [0, 0];
addEventListener('pointermove', e => { if (e.pointerType === 'mouse') hand = [e.clientX / innerWidth - .5, e.clientY / innerHeight - .5]; });
const put = (el, on, x, y, turn, near) => { set(el, 'visibility', on ? 'visible' : 'hidden'); if (on) set(el, 'transform', `translate(${(x - pw / 2).toFixed(2)}px,${(y - ph / 2).toFixed(2)}px) rotateY(${turn[0].toFixed(2)}deg) rotateX(${turn[1].toFixed(2)}deg) rotateZ(${turn[2].toFixed(2)}deg) scale(${near.toFixed(4)})`); };
// going into a phone: from where it stands (x, y, near) until its card covers the stage; d is how far that has come
function into(d, card, from) {
  const oy = ((card.t + 1 - card.b) / 2 - .5) * ph, all = Math.max(W / (pw * (1 - card.l - card.r)), H / (ph * (1 - card.t - card.b))) * 1.06, g = ease(part(d, .10, .74)), mid = 1 - Math.pow(1 - g, 2.2);
  const near = Math.exp(mix(Math.log(from.near), Math.log(all), g)); return {near, x: mix(from.x, W / 2, mid), y: mix(from.y + oy * from.near, H / 2, mid) - oy * near};
}
// where a phone's card is on the stage, as left, top, right and bottom (the glass stands a little nearer than the page)
const frameOf = (at, card) => { const F = 1500 / (1500 - .0335 * pw), w = pw * F * at.near, h = ph * F * at.near, x = W / 2 + (at.x - W / 2) * F - w / 2, y = H / 2 + (at.y - H / 2) * F - h / 2; return {x, y, w, h, l: x + card.l * w, t: y + card.t * h, r: x + w - card.r * w, b: y + h - card.b * h}; };
// the model shows only inside that card; `box` 0 is the whole stage
const window_ = (f, box, grow, round) => { const cut = v => Math.max(0, v * box - grow).toFixed(2); cv.style.clipPath = box ? `inset(${cut(f.t)}px ${cut(W - f.r)}px ${cut(H - f.b)}px ${cut(f.l)}px round ${(f.w * .048 * box * round).toFixed(1)}px)` : 'none'; };
// labels that stand on a place of the model: the dot stays on the place, the label may slide along its stem to keep off the
// stage's edge, and both go out before the place itself leaves
let boxes = {};
function tags(c, all, p) {
  for (const [id, at, a, b, x, y, up = 44] of all) {
    const el = $(id), g = model.spot(c, at), box = boxes[id] || (boxes[id] = [el.offsetWidth, el.offsetHeight]), half = box[0] / 2, lift = box[1] / 2 + up, edge = narrow ? 14 : 48, mid = clamp(g[0], half + edge, W - half - edge), dx = g[0] - mid;
    const room = Math.min(half - 16 - Math.abs(dx), g[1] - lift - box[1] / 2 - (narrow ? 58 : 84), H - g[1] - 8), v = step(p, a, b) * (1 - step(p, x, y)) * (g[2] > .1 ? 1 : 0) * step(room, 0, 10);
    el.style.setProperty('--dx', dx.toFixed(1) + 'px'); el.style.opacity = v; el.style.visibility = v > .01 ? 'visible' : 'hidden'; el.style.transform = `translate(${mid.toFixed(1)}px,${(g[1] - lift + (1 - v) * 14).toFixed(1)}px) translate(-50%,-50%)`;
  }
}
// A bubble at the surfer: beside them, or over their head where the screen is narrow. Its tail ends at them, and it opens from there.
// `under`: how far down it may reach, where another label stands below it
function bubble(id, v, x, y, h, under = H) {
  const el = $(id); set(el, 'visibility', v > .01 ? 'visible' : 'hidden'); set(el, 'opacity', +Math.min(1, v * 1.4).toFixed(3)); if (v <= .01) return;
  const [w, t] = boxes[id] || (boxes[id] = [el.offsetWidth, el.offsetHeight]), edge = narrow ? 14 : 40, right = W - (narrow ? 34 : Math.max(14, W / 2 - 50 * rem) + 96), top = narrow ? 74 : 96, beside = !narrow && x + h * .62 + w <= right;
  const tip = !beside ? [x + h * .1, y - h * .85] : [x + h * .41, y - h * .56], left = !beside ? clamp(tip[0] - w * .5, edge, right - w) : Math.min(x + h * .62, right - w), up = !beside ? Math.max(top, Math.min(under, tip[1] - h * .2) - t) : clamp(tip[1] - t * .5, top, H - t - 24);
  // where the way from the tip to the bubble's middle meets its edge
  const cx = left + w / 2 - tip[0], cy = up + t / 2 - tip[1], cut = 1 - Math.min(w / 2 / Math.max(1, Math.abs(cx)), t / 2 / Math.max(1, Math.abs(cy))), long = Math.hypot(cx, cy) * Math.max(0, cut) + 6, ox = tip[0] - left, oy = tip[1] - up;
  const tail = el.lastElementChild; tail.style.transform = `translate(${ox.toFixed(1)}px,${oy.toFixed(1)}px) rotate(${Math.atan2(cy, cx).toFixed(4)}rad) scaleX(${(long / 100).toFixed(4)})`;
  el.style.transformOrigin = `${ox.toFixed(1)}px ${oy.toFixed(1)}px`; el.style.transform = `translate(${left.toFixed(1)}px,${up.toFixed(1)}px) scale(${(.72 + .28 * v).toFixed(4)})`;
}
const during = (p, a, b, c, d) => step(p, a, b) * (1 - step(p, c, d)), ride = surfer(); let went = 0, push = 0, wentAt = 0, flurry = [], later = []; const g2_ = () => stream.getContext('2d');
const logmix = (a, b, t) => Math.exp(mix(Math.log(a), Math.log(b), t));

const row = DARK || root.classList.contains('film') ? null : cams($('shots'), lit()), shots = row ? row.shots : [...document.querySelectorAll('.shot')];
function place(q) {
  // the story takes its time over the bay (BEND more, while the arrows run), at the cameras (`cam`) and in the wind on the mountains (`gale`): p stands still at those two; `tale` is p with the wind in it
  const d = part(q, 0, DIVE), all = part(q, DIVE, 1) * END, p1 = all < .165 ? all : all < .35 + BEND ? .165 + (all - .165) * .185 / (.185 + BEND) : all - BEND, cam = clamp((p1 - .72) / CAM), tale = p1 < .72 ? p1 : Math.max(.72, p1 - CAM), gale = clamp((tale - 1.27) / GALE), p = tale < 1.27 ? tale : Math.max(1.27, tale - GALE), dive = d < 1, d2 = part(p, .97, 1.14);
  const up2 = step(p, 1.30, 1.40), back = step(p, 1.395, 1.47), gone2 = step(p, 1.47, 1.495), out2 = p > 1.29, room = p > 1.497, rise = step(p, 1.735, 1.815), kitted = p > 1.635;
  const winter = p > .95, shrink = step(p, .40, .475), gone = step(p, .475, .50), sway = calm.matches ? 0 : Math.sin(clock * .7) * 1.2;
  root.classList.toggle('winter', winter); root.classList.toggle('last', p > .6);
  const warm = step(p, .722, .79), cold = step(p, .8, .88), sand = [249, 224, 172], b = [227, 233, 242]; set(stage, 'background', `rgb(${[221, 228, 227].map((v, i) => Math.round(mix(mix(mix(mix(v, b[i], tone), sand[i], warm), b[i], cold), 243, step(p, 1.49, 1.535))))})`);
  held2 = held2.map((v, i) => v + (hand[i] - v) * (1 - Math.exp(-beat_ * 6)));
  playing = !film && !calm.matches && d < .03; tone += ((d < .05 && showing ? 1 : 0) - tone) * (1 - Math.exp(-beat_ * 3.4)); set(box, 'visibility', d < .2 ? 'visible' : 'hidden'); set(box, 'opacity', +(1 - step(d, 0, .12)).toFixed(3));
  { const t = +tone.toFixed(2), v = 1 - step(d, .02, .16); set(dawn, 'opacity', +v.toFixed(3)); set(dawn, 'visibility', v > .01 ? 'visible' : 'hidden'); set(cold_, 'opacity', t); set(snow_0, 'opacity', t); set(sea_0, 'opacity', 1 - t); set(sun_0, 'opacity', 1 - t); }      // (no sun while it snows)
  const s0 = narrow ? Math.min(1, (H - words - 40) / ph) : 1, top = words + ph * s0 / 2, tilt = 1 - step(d, .02, .17), score = step(p, .52, .6), aside = step(p, .7, .73), over = step(p, .785, .885), flip = 180 * over;
  const sea = narrow ? {x: W / 2, y: top + 18, near: s0} : {x: W / 2 + side_ * .17, y: H * .54, near: 1};
  const rest = {x: narrow ? W / 2 : W / 2 + side_ * .2, y: narrow ? H - ph * .5 - H * .035 : H * .53, near: 1};
  // between the worlds: the phone in the middle with the sun at its shoulder; it turns over and is the other phone
  const pair = {x: W / 2, y: H * (film ? .55 : narrow ? .605 : .57), near: narrow ? .8 : .92};
  // at the racks: both again, side by side, with what they would take
  const kn = narrow ? Math.min(1, W * .44 / pw) : .8, kits = [-1, 1].map(s => ({x: W / 2 + s * pw * kn * (narrow ? .54 : .57), y: (film ? H * .3 : narrow ? foot2 + 22 : foot2 + 34 + Math.max(0, H - foot2 - ph * kn - 184) * .45) + ph * kn / 2 + (s > 0 ? H * .025 : 0) + (1 - rise) * H, near: kn}));
  const flat = DARK ? 0 : step(cam, 0, .2), steady = 1 - flat + flat * step(p, .73, .79), one = kitted ? kits[0] : dive ? into(d, CARD, sea) : {x: mix(rest.x, pair.x, aside), y: mix(rest.y + (narrow ? H * (H < 640 ? .19 : .14) * score : 0), pair.y, aside) + H * 1.1 * flat * (1 - step(p, .722, .805)), near: mix(1, pair.near, aside)};
  put(phone, d < .82 || p > .39 && flip < 90 || p > 1.675, one.x, one.y, kitted ? [-9 + sway + held2[0] * 10, 3, -2.5] : dive ? [(-17 + held2[0] * 16) * tilt, (6 - held2[1] * 10) * tilt, 4 * tilt] : [(-24 * (1 - aside) * (1 - flat) + sway * steady) * score + flip, 7 * score * (1 - aside * .7) * (1 - flat), 3 * score * (1 - aside) * (1 - flat)], one.near);
  $('sheet').style.transform = `translateY(${(100 * (1 - step(p, .535, .6) + step(p, .7, .7205))).toFixed(2)}%)`;
  $('kit').style.visibility = $('sheet3').style.visibility = kitted ? 'inherit' : 'hidden';
  const mid = {x: W / 2, y: narrow ? H * .56 : H * .56, near: 1}, tilt2 = 1 - step(d2, .02, .16), drop = step(p, 1.50, 1.56), rest2 = {x: W / 2, y: rest.y + drop * H * 1.2, near: 1}, two = kitted ? kits[1] : out2 ? rest2 : d2 > 0 ? into(d2, CARD, mid) : {x: mid.x, y: mix(pair.y, mid.y, step(p, .9, .965)), near: mix(pair.near, 1, step(p, .9, .965))};
  put(slope, (flip >= 90 && d2 < .82 || out2 && drop < 1 || p > 1.675), two.x, two.y, kitted ? [9 - sway + held2[0] * 10, 3, 2.5] : out2 ? [0, 0, 0] : [flip - 180 + (sway * 2 + held2[0] * 14) * tilt2 * over, (2 + 3 * over - held2[1] * 8) * tilt2, 0], two.near);
  // the model
  const falls = step(p, .825, .87) * (1 - step(p, .9, .945)), live = falls > 0 || (winter ? d2 > .15 && gone2 < 1 && !room : gone < 1 && d > .15); cv.style.visibility = live ? 'visible' : 'hidden'; cv.style.opacity = falls ? falls : winter ? step(d2, .16, .32) * (1 - gone2) : dive ? step(d, .16, .3) : 1 - gone;
  const snowy = !falls && live && winter && d2 === 1 ? step(p, 1.13, 1.17) * (1 - step(p, 1.37, 1.394)) : 0, windy = winds ? step(tale, 1.31, 1.35) * (1 - step(p, 1.30, 1.335)) : 0, bent = !dive && arrows ? step(p, .15, .19) * (1 - step(p, .345, .372)) : 0;
  if (live && model) {
    let c, e;
    if (falls) { cv.style.clipPath = 'none'; c = {x: 0, y: 0, yaw: 0, pitch: 30, d: 3, s: W, sx: W / 2, sy: H / 2}; e = {mode: 1, rise: 0, title: 0, swell: 0, time: clock, sec: clock}; }      // only the snow
    else if (winter) {
      // as at the sea: out of the map, round the valley, and up until the eye looks straight down on it again. It goes all the way
      // round, and never back the way it came
      const f = frameOf(out2 ? rest2 : two, CARD), k = out2 ? up2 : 1 - step(d2, .36, 1), yaw = 66 * (1 - (out2 ? 0 : k)) + 18 * part(p, 1.06, 1.27) + 126 * step(gale, 0, .62) + 14 * part(gale, .5, 1), whole = mix(yaw, 360, up2); window_(f, out2 ? back : d2 < 1 ? 1 : 0, out2 ? 0 : two.near, out2 ? 1 : 1 - step(d2, .55, .74));
      const px = f.x + PIN[0] * f.w, py = f.y + PIN[1] * f.h, top_ = out2 ? {s: logmix(Math.max(W / 2.1, H / 1.38), UNIT2 * f.w, back), x: mix(W / 2, px, back), y: mix(H / 2, py, back)} : {s: UNIT2 * f.w, x: px, y: py};
      c = {x: 0, y: 0, z: mix(.24, 0, k), yaw: whole, pitch: mix(film ? 36 : 31, 90, k), d: logmix(3.4, 14, k), s: logmix(W / (film ? 2.1 : narrow ? 2.05 : 3.15), top_.s, k), sx: mix(W * (narrow ? .5 : .67), top_.x, k), sy: mix(H * (film ? .5 : narrow ? .68 : .7), top_.y, k)};
      e = {mode: 1, rise: 1, title: 0, swell: 0, time: clock, sec: clock, big: narrow ? 1.25 : 1};
      tags(c, [['high', [.5, .2, .57], 1.13, 1.165, 1.275, 1.31], ['low', [-.02, .03, .06], 1.17, 1.205, 1.275, 1.31]], tale);
    } else {
      const f = frameOf(one, CARD), k = dive ? 1 - step(d, .32, 1) : shrink; window_(f, dive ? 1 : shrink, dive ? one.near : 0, dive ? 1 - step(d, .55, .74) : 1);
      c = eye(Math.min(p, .40), W); c.sx = mix(W * (narrow ? .5 : .5 - .05 * step(p, .1, .2)), f.x + PIN[0] * f.w, k); c.sy = mix(H * (film ? .46 : mix(narrow ? .4 : .5, narrow ? .6 : .68, step(p, .1, .2))), f.y + PIN[1] * f.h, k); c.s = logmix(c.s, UNIT * f.w, k); c.d = logmix(c.d, 14, k);
      if (dive) { const v = step(d, .34, .9); c.x *= v; c.y *= v; c.yaw *= v; c.pitch = mix(90, c.pitch, v); }
      e = {mode: 0, rise: 1, swell: 1 - .42 * bent, sheen: bent, title: (1 - step(p, .15, .19)) * step(d, .5, .75), time: clock * .2, at: [-.78, -.47, 135]};
    }
    model.draw(c, e);
    if (snowy) {
      const g = stream.getContext('2d'), k = stream.width / W, list = []; if (!windy) { g.setTransform(k, 0, 0, k, 0, 0); g.clearRect(0, 0, W, H); }
      if (!calm.matches) for (const [i, [x, y, z, tall, , way, , there]] of model.folk.entries()) {
        if (there < .3) continue; const s = model.spot(c, [x, y, z]), h = tall * c.s * c.d / s[2], hard = there * (.45 + .55 * Math.min(1, Math.abs(way))), side = way < 0 ? 1 : -1;
        for (let n = 0; n < 9; n++) { const t = clock * 1.9 + n / 9 + i * .37, m = Math.floor(t), u = t - m, a = Math.sin(n * 41.3 + m * 7.7), b = Math.sin(n * 17.9 + m * 3.1); list.push([s[0] + side * h * (.12 + (.3 + .16 * a) * u), s[1] - h * (.02 + (.34 + .2 * b) * u - .42 * u * u), h * .034 * (1.2 + a * .5) * Math.min(1, u * 7) * (1 - u) ** .7 * hard]); }
      }
      if (!windy) flurry = list; else later = list;
    }
    if (windy) {
      const time = calm.matches ? 3 : clock, k = stream.width / W, at = (x, y) => { const g = model.spot(c, [x, y, winds.high(x, y)]); return [g[0], g[1], g[2], c.s * c.d / g[2]]; };
      winds.arrows({W, H, k, at, time: time * 1.5, size: narrow ? .026 : .02, alpha: windy * .55, keep: model.folk.filter(w => w[7] > .3).map(([x, y, z, tall]) => { const s = model.spot(c, [x, y, z]), h = tall * c.s * c.d / s[2]; return [s[0], s[1] - h * .42, h * .85]; })}); const head = band(stream.getContext('2d'), winds.way, {at, to: mix(.12, narrow ? .6 : .62, step(tale, 1.32, 1.47)) + .3 * step(p, 1.27, 1.33), time: time * 1.5, wide: narrow ? .045 : .036, alpha: windy, k, tip: true});
      if (later.length) flecks(g2_(), later, snowy, 'rgba(24,44,96,.3)'); later = [];
      if (head) tags(c, [['gust', [...head, winds.high(...head)], 1.40, 1.43, 1.57, 1.60, .1 * c.s]], tale);
    }
    if (flurry.length) { flecks(stream.getContext('2d'), flurry, snowy, 'rgba(24,44,96,.3)'); flurry = []; }
    if (bent) {
      // how far the one swell has come: out at sea, round the point, into the bay
      const go = mix(mix(mix(narrow ? .45 : .36, narrow ? .73 : .67, step(p, .168, .2)), narrow ? .81 : .79, step(p, .212, .248)), .93, step(p, .268, .312)), two = step(p, .268, .312), time = calm.matches ? 3 : clock, k = stream.width / W, at = (x, y) => { const g = model.spot(c, [x, y, .075]); return [g[0], g[1], g[2], c.s * c.d / g[2]]; };
      arrows({W, H, k, at, time, size: narrow ? .019 : .015, alpha: bent * .26}); const g = stream.getContext('2d'), wide = narrow ? .03 : .024, size = narrow ? .22 : .19;
      // the faster the swell is carried on, the lower the surfer goes
      { const by = Math.abs(go - went) / Math.max(.004, clock - wentAt); push += ((calm.matches || clock === wentAt ? 0 : clamp(by * 2.6)) - push) * (1 - Math.exp(-beat_ * 4)); went = go; wentAt = clock; }
      band(g, ways[1], {at, to: .6 + .4 * two, time, wide: wide * .8, alpha: bent * two, k, lively: .7});
      const me = ride(time, size * c.s * k, push), head = band(g, ways[0], {at, to: go, time, wide, alpha: bent, k, rider: [me, me.width, size], lively: .75 + .25 * push});
      if (head && !film) { const [x, y, , unit] = at(...head), h = size * unit; bubble('c1', during(p, .176, .194, .212, .226), x, y, h); bubble('c2', during(p, .23, .246, .266, .281), x, y, h); bubble('c3', during(p, .29, .306, .335, .355), x, y, h, narrow && H > 600 ? at(-.2, -.19)[1] - 92 : H); }
      // (the film has its subtitles for that, and the number alone at the surfer)
      if (head && film) { const there = p > .26, el = $('ride'); if (el.there !== there) { el.there = there; el.firstElementChild.textContent = there ? 'La Baie' : 'Open sea'; el.lastElementChild.textContent = there ? '1.3 m' : '2.1 m'; boxes = {}; } tags(c, [there ? ['ride', [...head, .075], .3, .315, .345, .365, size * .84 * c.s] : ['ride', [...head, .075], .178, .192, .214, .226, size * .84 * c.s]], p); }
      if (H > 600) tags(c, [['open', [-.2, -.19, .07], .285, .305, .345, .365]], p);
    }
  }
  if (row) row.show(Math.abs(step_ - 6) < .02 && Math.abs(want() - 6) < .02, step_ > 4.5 && step_ < 8); at_.visibility = bent > 0 || windy > 0 || snowy > 0 ? 'visible' : 'hidden';
  if (H <= 600) $('open').style.visibility = 'hidden';      // (no room for a second label beside the words)
  if (p >= .38 || !bent) for (const id of ['ride', 'open']) $(id).style.visibility = 'hidden';
  if (p < 1.14 || p > 1.37) for (const id of ['high', 'low']) $(id).style.visibility = 'hidden';
  if (!windy) $('gust').style.visibility = 'hidden';
  const o = step(d, .06, .24); show($('b0'), 1 - o, 0);
  if (!bent) for (const id of ['c1', 'c2', 'c3']) set($(id), 'visibility', 'hidden'); beat('b3', p, .575, .61, .69, .72); if (!DARK) beat('cams', cam, .16, .32, .84, .98); shots.forEach((el, i) => { const n = shots.length, v = step(cam, .14 + i * .03, .38 + i * .03), side = narrow ? 1 : (i % 3) - 1 || (i % 2 ? .4 : -.4); set(el, 'transform', `translate(${(side * (1 - v) * W * .3).toFixed(1)}px,${((1 - v) * H * .4).toFixed(1)}px) rotate(${([-1.6, 1.1, 1.7, 1.3, -1.2][i % 5] * (narrow ? .6 : 1) + side * 12 * (1 - v)).toFixed(2)}deg)`); }); beat('w1', tale, 1.12, 1.165, 1.275, 1.315); beat('w2', tale, 1.37, 1.42, 1.57, 1.605); beat('g1', p, 1.54, 1.575, 1.67, 1.70); beat('g2', p, 1.755, 1.80, 3, 3.1);
  // the racks
  const below = narrow && !film ? H - foot2 - 22 - ph * kn - H * .025 : 0;      // (on a phone the two that were picked stand under the phones, where there is room for them)
  rackAt.visibility = room ? 'visible' : 'hidden'; if (room && racks) racks({W, H, k: rack.width / W, run: part(p, 1.505, 1.735), pick: part(p, 1.70, 1.80), clear: step(p, 1.745, 1.805), picks: kits.map((k, i) => below > 170 ? [k.x + (i ? 1 : -1) * W * .02, H - below + 6, Math.min(below - 34, H * .36)] : [k.x + (i ? 1 : -1) * pw * kn * (narrow ? .5 : .98), k.y - (1 - rise) * H - ph * kn * (narrow ? .56 : .47), ph * kn * (narrow ? .8 : .98)]), narrow, time: clock, still: calm.matches});
  // sunny, snowy
  const roll = step(p, .722, .805), off = step(p, .89, .96); $('turn').style.visibility = p > .7225 && off < 1 ? 'visible' : 'hidden'; $('turn').style.opacity = 1;
  const side = pw * pair.near * .5 + coin * .2, cx = pair.x + mix(-side, side, over) - (1 - roll) * W * .3 + off * W * .3, cy = pair.y - ph * pair.near * .5 + coin * .72 - Math.sin(over * Math.PI) * coin * .75 + (1 - roll + off) * H;       // it rises, goes over the phone and sets
  $('coin').style.transform = `translate(${cx.toFixed(1)}px,${cy.toFixed(1)}px) rotateZ(${(-(1 - roll) * 150 + off * 150).toFixed(1)}deg) rotateY(${(flip + (calm.matches ? 0 : Math.sin(clock * .9) * 7)).toFixed(1)}deg)`;
  show($('sunny'), step(p, .765, .8) * (1 - step(p, .885, .915)), (1 - step(p, .765, .8)) * 40); show($('snowy'), step(p, .84, .872) * (1 - step(p, .885, .915)), (1 - step(p, .84, .872)) * 40); show($('both'), step(p, .85, .88) * (1 - step(p, .885, .915)), 0);
  // the sum behind a score, one part after another
  const add = (rows, parts, from, gap, out) => { let sum = 0; rows.forEach((el, i) => { const v = step(p, from + i * gap, from + .025 + i * gap); el.style.setProperty('--from', (sum + Math.min(0, parts[i] * v)) * 10); el.style.setProperty('--w', Math.max(.008, Math.abs(parts[i]) / 10) * v); el.style.opacity = .35 + .65 * v; sum += parts[i] * v; }); out.textContent = sum.toFixed(1); };
  add(bars, parts, .583, .02, $('sum'));
}
// Where the page rests, one screen of scrolling apart (as `all`): the opening, the question, the swell in three steps, the
// score, the cameras, the turn from sun to snow, the mountains, the wind over them, the racks, the two that were picked. Scrolling only says which
// of them is wanted; the way there is the clock's, WAY seconds each, so it runs evenly however the page was scrolled.
const RESTS = [0, .03, .165 + .036 * (1 + BEND / .185), .165 + .085 * (1 + BEND / .185), .165 + .153 * (1 + BEND / .185), .68 + BEND, .72 + BEND + CAM * .62, .884 + BEND + CAM, 1.25 + BEND + CAM, 1.27 + GALE * .62 + BEND + CAM, 1.64 + GALE + BEND + CAM, 1.86 + GALE + BEND + CAM], WAY = [2.3, 1.7, 1.8, 1.8, 3, 1.9, 3, 3.4, 3, 3.6, 2.8];
if (DARK) { RESTS.splice(6, 1); WAY.splice(5, 1); track.querySelector('.stop:nth-last-of-type(1)').remove(); track.style.height = RESTS.length * 100 + 'svh'; }
const toQ = v => { const i = Math.min(RESTS.length - 2, Math.max(0, Math.floor(v))), a = mix(RESTS[i], RESTS[i + 1], v - i); return v <= 0 ? 0 : i ? DIVE + a / END * (1 - DIVE) : (v - i) * (DIVE + RESTS[1] / END * (1 - DIVE)); };
const want = () => { const v = clamp(scrollY / stage.clientHeight, 0, RESTS.length - 1); return calm.matches ? Math.round(v) : v; };
let step_ = 0, speed = 0;
function follow(dt) {
  const w = want(), gap = w - step_; if (calm.matches) { step_ = w; speed = 0; return; }
  const top = Math.max(1, Math.abs(gap)) / WAY[Math.min(WAY.length - 1, Math.max(0, Math.floor(step_ - (gap < 0 ? 1e-4 : 0))))], aim = clamp(gap * 2.6, -top, top);
  speed += (aim - speed) * (1 - Math.exp(-dt * 5)); step_ += speed * dt; if (Math.abs(gap) < 4e-4 && Math.abs(speed) < 2e-3) { step_ = w; speed = 0; }
}
// Every frame the screen has is drawn: at half of them, which was tried, what moves was seen to step on a screen of 120 a
// second. Only an opening in which nothing but the phone's own picture moves is left alone.
let beat_ = .016, usual = .016;
const quiet = () => !dive && here === 0 && step_ === want() && !speed && step_ === 0 && playing && Math.abs(tone - (showing ? 1 : 0)) < .004 && Math.hypot(hand[0] - held2[0], hand[1] - held2[1]) < 4e-4;
function frame(t) {
  if (!seen) return;
  requestAnimationFrame(frame);
  const dt = beat_ = Math.min(.05, (t - last) / 1000 || .016); last = t; usual = Math.min(usual * 1.001, Math.max(.004, dt)); follow(dt); if (!calm.matches) clock += dt;
  if (playing && live) { appAt += dt; turnTo(live.draw(appAt)); }      // every frame of the screen, whatever the rest does
  if (!held && quiet()) return;
  now = held ? +held[1] : toQ(step_); place(now); swim();
  // a chip that does not keep up with its screen gets a coarser drawing, not a slower one (the first seconds, when everything is being made, do not count)
  if (dt > usual * 1.6 && model && t > settled) { if (++slow > 18 && res > .7) { res *= .85; slow = 0; fit(); } } else slow = Math.max(0, slow - .25);
}
// The wind over the mountains, from where it blows on the phone's map (292 degrees): side by side over the ridges, and one of
// them, which the words are about, to the pin. How high each lies is evened out, or it would jump over every rock.
function wind() {
  const a = 292 * Math.PI / 180, ux = -Math.sin(a), uy = Math.cos(a), N = 96, lift = .07, line = off => { const way = []; for (let i = 0; i <= 60; i++) { const s = -1.12 + 2.24 * i / 60, b = off + .045 * Math.sin(s * 3.4 + off * 5), x = ux * s - uy * b, y = uy * s + ux * b; if (Math.abs(x) < 1.14 && Math.abs(y) < .74) way.push(x, y, 100); } return way; };
  let lie = new Float32Array(N * N); for (let j = 0; j < N; j++) for (let i = 0; i < N; i++) lie[j * N + i] = model.high((i / (N - 1) - .5) * 2.4, (j / (N - 1) - .5) * 1.6);
  for (let pass = 0; pass < 2; pass++) { const o = new Float32Array(N * N); for (let j = 0; j < N; j++) for (let i = 0; i < N; i++) { let s = 0, n = 0, top = 0; for (let v = -5; v <= 5; v++) for (let u = -5; u <= 5; u++) { const x = i + u, y = j + v; if (x < 0 || y < 0 || x >= N || y >= N) continue; const h = lie[y * N + x]; s += h; n++; if (h > top) top = h; } o[j * N + i] = pass ? s / n : (s / n + top) / 2; } lie = o; }
  const high = (x, y) => { const X = clamp((x / 2.4 + .5) * (N - 1), 0, N - 1.001), Y = clamp((y / 1.6 + .5) * (N - 1), 0, N - 1.001), i = X | 0, j = Y | 0, u = X - i, v = Y - j, o = j * N + i; return lift + (lie[o] * (1 - u) + lie[o + 1] * u) * (1 - v) + (lie[o + N] * (1 - u) + lie[o + N + 1] * u) * v; };
  return {high, way: even(line(0), 3), arrows: flow(stream, [-.62, -.46, -.31, -.16, .16, .31, .46, .62].map(line))};
}
let settled = 1e12;
const held = /^#p=([\d.]+)$/.exec(location.hash);      // #p=0.3 holds the story there, for a picture
const LAST = RESTS.length - 1;
// The way down the side of the page: a thin sea stood on end, a stop for every scene, blue from the snow on. The fish dives along
// it as far as the story has come; where the page rests it turns to the page again.
const rail = $('rail'), line = $('swim'), [case_, sea_, done_] = line.querySelectorAll('path'), come = line.querySelector('#come rect'), fish = rail.querySelector('.fish');
const SIGN = {surf: '<path d="M2 9c2.500-3 4.500-3 6.700 0s4.200 3 6.600 0 4.200-3 6.700 0M2 16c2.500-3 4.500-3 6.700 0s4.200 3 6.600 0 4.200-3 6.700 0"/>', cams: '<path d="M3 7h11v10H3zM14 10.500l7-3v9l-7-3"/>', snow: '<path d="M12 3v18M4.200 7.500l15.600 9M19.800 7.500l-15.600 9"/>', high: '<path d="M2 19 9 6l4 6.500 2.500-3L22 19Z"/>', gear: '<path d="M8.500 21.500C5 15 5.500 7 10 2.500 14.500 7 15 15 11.500 21.500ZM18.500 4.500v16"/>'};
const STOPS = [['The start'], ['Worth the trip?', 'surf'], ['Out at sea'], ['Round the point'], ['In the bay'], ['The score'], ['Live cameras', 'cams'], ['Sun to snow', 'snow'], ['Up the mountain', 'high'], ['The wind'], ['Lots of gear', 'gear'], ['Yours for the day']].filter((_, i) => !(DARK && i === 6)), COLD = DARK ? 6 : 7;
const stops = STOPS.map(([name, sign], i) => { const b = document.createElement('button'); b.type = 'button'; b.setAttribute('aria-label', name); b.className = (sign ? 'big' : '') + (i >= COLD ? ' cold' : ''); b.innerHTML = `<i>${sign ? `<svg viewBox="0 0 24 24" aria-hidden="true">${SIGN[sign]}</svg>` : ''}</i>`; b.addEventListener('click', () => { go(i); b.blur(); }); rail.append(b); return b; });
let long = 0, was = -1, dive = 0, dived = 9, here = -1, bend = [22, 7, 24]; const TOP = 16, side = y => bend[0] + bend[1] * Math.sin(y / bend[2]);
function swim() {
  const h = Math.round(Math.min(H * (narrow ? .46 : .64), 40 * rem)); if (h !== long) {
    long = h; bend = narrow ? [13, 3.200, 15] : [26, 7, 24]; rail.style.height = h + 'px'; let d = ''; for (let y = TOP; y <= h - TOP; y += 3) d += (d ? 'L' : 'M') + side(y).toFixed(1) + ' ' + y; for (const p of [case_, sea_, done_]) p.setAttribute('d', d);
    const at = i => mix(TOP, h - TOP, i / LAST), g = line.querySelector('#deep'), cut = at(COLD - .5) / h; g.setAttribute('y2', h); g.children[1].setAttribute('offset', cut - .04); g.children[2].setAttribute('offset', cut + .04); stops.forEach((b, i) => { b.style.left = side(at(i)) + 'px'; b.style.top = at(i) + 'px'; }); was = -1;
  }
  const k = held ? now : clamp(step_ / LAST), y = mix(TOP, h - TOP, k), n = Math.round(k * LAST), rests = Math.abs(k * LAST - n) < .06;
  dive += (clamp(speed * 1.500, -1, 1) - dive) * (1 - Math.exp(-beat_ * 7)); if (Math.abs(dive) < .002) dive = 0;
  if (Math.abs(y - was) < .02 && dive === dived && here === (rests ? n : -1)) return; was = y; dived = dive;
  come.setAttribute('height', (y + 20).toFixed(1)); const lean = Math.atan(bend[1] / bend[2] * Math.cos(y / bend[2])) * 57 * dive * dive;
  fish.setAttribute('transform', `translate(${side(y).toFixed(2)} ${y.toFixed(2)}) scale(${narrow ? .62 : 1}) rotate(${(-90 * dive - lean * Math.sign(dive || 1)).toFixed(1)})`);
  if (here !== (rests ? n : -1)) { here = rests ? n : -1; stops.forEach((b, i) => { b.classList.toggle('here', i === here); b.classList.toggle('past', i <= k * LAST + .1); if (i === here) b.setAttribute('aria-current', 'step'); else b.removeAttribute('aria-current'); }); }
}
// One stroke, one scene. A finger has the browser's own resting places for that (home.css); a wheel's notch is too short for
// them and a trackpad's run too long, so those are counted here: a new stroke moves one on, what is left of an old one nothing.
const go = i => { const H = stage.clientHeight, from = scrollY; scrollTo({top: Math.max(0, i) * H, behavior: (i > LAST || from > LAST * H + 2) && !calm.matches ? 'smooth' : 'instant'}); };
let strokeAt = 0, wheelAt = 0, wheelBy = 0;
addEventListener('wheel', e => {
  if (e.ctrlKey || Math.abs(e.deltaX) > Math.abs(e.deltaY) || !e.deltaY) return;
  const H = stage.clientHeight, down = e.deltaY > 0, foot = Math.min(track.offsetHeight, root.scrollHeight - innerHeight);
  if (scrollY > LAST * H + 2 && (down || scrollY > foot + 2)) return;        // the end of the page scrolls like any page
  e.preventDefault(); const t = performance.now(), by = Math.abs(e.deltaY) * (e.deltaMode ? 30 : 1), fresh = t - wheelAt > 170 || by > wheelBy * 1.7 + 6; wheelAt = t; wheelBy = by;
  if (!fresh || t - strokeAt < 620) return; strokeAt = t; go((scrollY > LAST * H + 2 ? LAST + 1 : Math.round(scrollY / H)) + (down ? 1 : -1));
}, {passive: false});
addEventListener('keydown', e => {
  const by = {ArrowDown: 1, PageDown: 1, ArrowUp: -1, PageUp: -1, ' ': e.shiftKey ? -1 : 1}[e.key]; if (!by || e.metaKey || e.ctrlKey || e.altKey || /^(INPUT|BUTTON|A)$/.test(e.target.tagName) && e.key !== 'PageDown' && e.key !== 'PageUp') return;
  const at = scrollY / stage.clientHeight; if (at > LAST + .01 && by > 0) return; e.preventDefault(); go(Math.min(LAST + 1, Math.round(at)) + by);
});
$('down').addEventListener('click', e => { e.preventDefault(); go(1); });
// Surf and Ski in the header go to their part of the story: the first scene at sea, and the sun that turns into a snowflake
const PARTS = {surf: 1, ski: DARK ? 6 : 7}; document.querySelectorAll('[data-to]').forEach(a => a.addEventListener('click', e => { e.preventDefault(); go(PARTS[a.dataset.to]); }));
addEventListener('scroll', () => rail.classList.toggle('gone', scrollY > (LAST + .35) * stage.clientHeight), {passive: true});
addEventListener('resize', () => { size(); swim(); }); size(); step_ = want(); now = held ? +held[1] : toQ(step_);
new IntersectionObserver(e => { const was = seen; seen = e[0].isIntersecting; if (seen && !was) { last = performance.now(); requestAnimationFrame(frame); } }).observe(stage);
// The page is there at once; what the later scenes need is made behind it, a piece at a time.
requestAnimationFrame(frame);
(async () => {
  try {
    const [data] = await Promise.all([load('art/model.bin.gz'), document.fonts.load('900 100px Archivo')]); lead(); const made = await bay(cv, data, film_() ? undefined : [3, 4]); if (!made) throw new Error('no WebGL');
    model = made; await name(); arrows = flow(stream, data.meta.ways); ways = [23, 19].map(i => even(data.meta.ways[i], 3));      // (the one through the water of La Baie, on which the surfer stops before the sand, and the one that ends at La Cathédrale)
    if (!film_()) made.draw(eye(0, W), {mode: 0, rise: 1, swell: 1, title: 1, time: 0, at: [-.78, -.47, 135], big: 1});      // (once unseen: the first drawing of all is slow)
  } catch (e) { console.warn(e); root.classList.add('flat'); }
  if (model) winds = wind();
  racks = await gear(rack, breath); settled = performance.now() + 1500; root.classList.add('ready');
})();
// (decoded before they are needed: the second phone's screen held its own entrance up)
document.querySelectorAll('.phone img').forEach(i => i.decode().catch(() => {}));
window.home = {place: (p, at) => { seen = false; now = p; if (at != null) clock = at; place(p); long = 0; swim(); }, get res() { return res; }, get model() { return model; }, DIVE, END, get live() { return live; }, turnTo};

// The best of today, surf and snow, from the small file the app's widget reads. Without it the page simply says less.
const esc = s => String(s).replace(/[&<>"]/g, c => ({'&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;'})[c]);
fetch('today.json').then(r => r.json()).then(t => {
  const s = Date.now() / 1000, clockAt = (at, tz) => new Intl.DateTimeFormat('en-GB', {hour: '2-digit', minute: '2-digit', hourCycle: 'h23', timeZone: tz}).format(at * 1000);
  const best = world => t.places.filter(p => p.world === world).map(p => { const day = new Intl.DateTimeFormat('en-CA', {timeZone: p.tz, year: 'numeric', month: '2-digit', day: '2-digit'}).format(s * 1000), d = p.days.find(d => d.d === day); return d && d.win && d.win[1] > s ? {p, from: d.win[0], to: d.win[1], n: d.win[2]} : null; }).filter(Boolean).sort((a, b) => b.n - a.n || (b.to - b.from) - (a.to - a.from))[0];
  const row = (w, words) => w ? `<a href="forecast.html#spot=${esc(w.p.id)}"><strong>${esc(w.p.name)}</strong><span>${words}, ${clockAt(w.from, w.p.tz)}–${clockAt(w.to, w.p.tz)}</span><b class="${w.n >= 8 ? '' : 'fine'}">${w.n.toFixed(1)}</b></a>` : '';
  const html = row(best('surf'), 'Surf') + row(best('ski'), 'Snow'); if (html) document.querySelectorAll('.now').forEach(e => { e.innerHTML = '<p class="cap">Best today</p>' + html; e.hidden = false; });
  for (const world of ['surf', 'ski']) document.querySelector('.n-' + world).textContent = t.places.filter(p => p.world === world).length;
}).catch(() => {});
