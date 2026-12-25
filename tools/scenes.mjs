// The little scenes that stand behind the waves of the day card at a few places: node tools/scenes.mjs
// Writes docs/scenes/<place id>.svg, one drawing with its own CSS animations and nothing else in it (no script, no
// picture, no font). The forecast page lays the file into the card and the iPhone app shows it in a web view without
// JavaScript; a place without a file has the plain card. After a change: python tools/about.py, which tells the page
// and the app in docs/about/index.js which places have one.
//
// A file is 390 wide, the day card on a phone. Its foot stands on the foot of the card; `data-line` is the height in
// it that belongs on the water line of the back wave (on the top of the near range on a mountain): what lies under
// it is hidden by what the card draws in front. `data-at` says which edge of a wider card it keeps to, `data-room`
// how many points the card grows for it. Every class and every animation begins with "e-", because the page lays the
// file into its own document. Nothing may come into view or leave it inside the box: on a wide card that is seen.
// Whatever stands in water or snow is drawn on down to the foot of the file, never cut off at the line.
// No filters: the drawing is painted again for every frame, on a phone too.
import {mkdirSync, writeFileSync} from 'node:fs';
import {dirname, join} from 'node:path';
import {fileURLToPath} from 'node:url';

const W = 390, H = 190;
const R = (x, y, w, h, f, r = 0, o = '') => `<rect x="${x}" y="${y}" width="${w}" height="${h}"${r ? ` rx="${r}"` : ''} fill="${f}"${o ? ' ' + o : ''}/>`;
const P = (d, f, o = '') => `<path d="${d}" fill="${f}"${o ? ' ' + o : ''}/>`;
const L = (d, s, w, o = '') => `<path d="${d}" fill="none" stroke="${s}" stroke-width="${w}" stroke-linecap="round"${o ? ' ' + o : ''}/>`;
const T = n => Array.from({length: n}, (_, i) => i);
const G = (x, y, k, s) => `<g transform="translate(${x} ${y}) scale(${k})">${s}</g>`;
const n1 = v => +v.toFixed(1);
// What stands in the water goes on under it, down to the foot of the file: the card's waves are as high as the day's, and on
// a small day legs that ended at the water line stood in the air (the owner saw that at Scheveningen on the phone).
const DEEP = 170;
const C = {paper: '#F6F3EA', shade: '#DDE1DA', stone: '#CFC8B6', stone2: '#B4AC98', sea: '#18343F', teal: '#3B7278', glass: '#31535C', sand: '#E8D6AE',
  green: '#3E8059', green2: '#2C6246', brick: '#B4553D', gold: '#E0A94A', bush: '#5C8A5E', bush2: '#44704C', steel: '#4B646B'};

// a bird on its round: the path is closed, so it never comes or goes
const bird = (path, secs, wait, k = 1) => `<g class="e-on" style="offset-path:path('${path}');--t:${secs}s;--w:${wait}s"><g transform="scale(${k})"><path class="e-beat" d="M-7 -1Q-3.500 -5 0 0Q3.500 -5 7 -1" fill="none" stroke="${C.sea}" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"/></g></g>`;

// ---------- Scheveningen: the pier, its wheel, and the bungee tower at its end
function pier(len = 1180) {
  const legs = ['#D9A441', '#B4553D', '#5B8F8E', '#7C9A4E', '#4F7396'], s = C.steel;
  let o = R(98, -228, 24, 130, C.paper) + T(5).map(i => P(`M92 ${-122 - i * 19}L128 ${-133 - i * 19}L128 ${-125 - i * 19}L92 ${-114 - i * 19}Z`, i % 2 ? C.shade : '#BFCBC9')).join('')
    + R(84, -246, 52, 20, C.paper, 3) + R(84, -240, 52, 7, C.glass) + R(90, -252, 40, 7, C.shade, 2)
    + L('M106 -252V-292M114 -252V-292M106 -284L114 -276M106 -276L114 -268M106 -268L114 -260', s, 2.2) + L('M-22 -290H140', s, 4) + L('M110 -302L-22 -290M110 -302L140 -290', s, 1.6) + R(128, -291, 14, 11, s, 1) + R(-26, -294, 10, 8, C.gold, 1.5);
  // somebody jumps: down to just over the water, a few bounces, and up again on the rope
  o += `<g transform="translate(-21 -286)"><line class="e-rope" y2="1" stroke="${s}" stroke-width="1.6"/><g class="e-man"><path d="M0 0V9" stroke="${C.gold}" stroke-width="4.4" stroke-linecap="round"/><path d="M-6 13L0 7L6 13" fill="none" stroke="${C.brick}" stroke-width="2.6" stroke-linecap="round"/><circle cy="13.5" r="3.6" fill="${C.paper}"/></g></g>`;
  // the wheel turns, and every gondola keeps hanging straight down
  const cx = 520, cy = -196, r = 100;
  o += L(`M${cx} ${cy}L${cx - 46} -84M${cx} ${cy}L${cx + 46} -84`, C.shade, 8) + `<g class="e-wheel" style="transform-origin:${cx}px ${cy}px">`
    + T(20).map(i => { const a = i * Math.PI / 10; return L(`M${cx} ${cy}L${n1(cx + r * Math.cos(a))} ${n1(cy + r * Math.sin(a))}`, '#EEF0EA', 2); }).join('')
    + `<circle cx="${cx}" cy="${cy}" r="${r}" fill="none" stroke="${C.paper}" stroke-width="6"/><circle cx="${cx}" cy="${cy}" r="${r - 13}" fill="none" stroke="${C.shade}" stroke-width="2"/>`
    + T(20).map(i => { const a = i * Math.PI / 10; return `<g transform="translate(${n1(cx + (r + 3) * Math.cos(a))} ${n1(cy + (r + 3) * Math.sin(a))})"><g class="e-pod">${R(-6, 0, 12, 13, i % 5 ? C.glass : C.gold, 3.5)}${R(-3.5, 3, 7, 4, i % 5 ? '#8FAEB0' : '#F6E3B5', 1)}</g></g>`; }).join('')
    + `</g><circle cx="${cx}" cy="${cy}" r="11" fill="${C.glass}"/><circle cx="${cx}" cy="${cy}" r="4" fill="${C.gold}"/>`;
  // legs, then the two decks over them
  o += T(Math.floor((len - 330) / 62)).map(i => R(350 + i * 62, -64, 8, 64 + DEEP, legs[i % 5])).join('') + T(20).map(i => R(n1(34 + i * 15.6), -62, 6, 62 + DEEP, i % 7 == 3 ? '#7C9A4E' : '#6E8287')).join('') + T(9).map(i => R(452 + i * 17, -62, 6, 62 + DEEP, '#6E8287')).join('');
  o += R(330, -92, len - 330, 30, C.glass) + T(Math.floor((len - 330) / 21)).map(i => `<rect class="e-pane" style="--w:${-(i * 37 % 60) / 10}s" x="${334 + i * 21}" y="-88" width="3" height="20" fill="#8FAEB0"/>`).join('')
    + R(330, -98, len - 330, 8, C.paper) + R(326, -68, len - 326, 9, C.paper) + R(444, -66, 168, 8, C.shade) + T(2).map(i => R(640 + i * 76, -116, 46, 18, C.shade, 2) + R(644 + i * 76, -111, 38, 8, C.teal)).join('');
  // people out for a walk on the upper deck
  o += [[700, '#B4553D', 26, 0], [820, '#E0A94A', 34, -9], [930, '#3E8059', 30, -17], [1010, '#4F7396', 41, -4]].map(([x, c, t, w]) => `<g transform="translate(${x} -98)"><g class="e-walk" style="--t:${t}s;--w:${w}s"><rect x="-2.6" y="-12" width="5.2" height="12" rx="2" fill="${c}"/><circle cy="-15.5" r="3.4" fill="${C.sand}"/></g></g>`).join('');
  o += R(24, -72, 324, 14, C.paper, 2) + R(44, -96, 284, 24, C.glass) + T(22).map(i => R(48 + i * 13, -94, 2.5, 20, '#8FAEB0')).join('') + R(34, -100, 304, 7, C.paper, 2) + R(74, -120, 226, 20, C.glass) + T(17).map(i => R(80 + i * 13, -118, 2.5, 17, '#8FAEB0')).join('')
    + R(64, -125, 246, 7, C.paper, 2) + P('M92 -125L140 -143H238L286 -125Z', C.teal) + L('M252 -143V-176', s, 2) + `<path class="e-flag" d="M253 -176h24l-6 6 6 6h-24z" fill="${C.brick}"/>`;
  return o;
}
const scheveningen = () => bird('M250 52C300 30 350 44 330 62C300 84 220 74 250 52Z', 19, 0) + bird('M200 44C240 30 300 34 296 48C290 62 170 60 200 44Z', 26, -8, .8) + bird('M210 70C240 58 270 66 262 78C250 92 190 86 210 70Z', 15, -4, .7) + G(34, 139, .31, pier());

// ---------- Ericeira, Praia do Sul: the hotel with the green roofs on its rock, palms in the wind, a boat going by
const sway = (x, cls, s) => `<g class="e-sway ${cls}" style="transform-origin:${x}px -50px">${s}</g>`;
function hotel() {       // 800 wide, stands on its terrace
  const wing = (x, w, top, n) => {
    const st = w / n;
    return R(x, top, w, -top - 52, C.paper) + P(`M${x - 5} ${top}L${x + 2} ${top - 36}H${x + w - 2}L${x + w + 5} ${top}Z`, C.green2) + P(`M${x - 2} ${top - 36}L${x + 26} ${top - 60}H${x + w - 26}L${x + w + 2} ${top - 36}Z`, C.green) + R(x - 4, top - 39, w + 8, 4, '#8DB79A')
      + T(n).map(i => { const a = x + st * (i + .5); return R(n1(a - 7.5), top - 32, 15, 25, C.paper, 1) + R(n1(a - 4.5), top - 28, 9, 17, C.glass) + R(n1(a - 4), top + 10, 8, 14, C.green2) + R(n1(a - 6), top + 45, 12, 18, C.glass); }).join('')
      + R(x - 3, top + 33, w + 6, 6, C.green) + R(x - 3, top + 64, w + 6, 7, C.shade) + T(n + 1).map(i => R(n1(x + st * i - 1.5), top + 39, 3, 26, C.shade)).join('')
      + T(n).map(i => { const a = x + st * (i + .5); return P(`M${n1(a - 8)} -52v-26a8 8 0 0 1 16 0v26z`, C.glass); }).join('');
  };
  const pine = (x, h, w) => L(`M${x} -50V${-50 - h}`, '#5B4A3A', 4) + T(9).map(i => { const y = n1(-50 - h * (.2 + i * .09)), k = n1(w * (1 - i * .095)); return P(`M${x - k} ${y + 5}Q${x} ${y - 9} ${x + k} ${y + 5}Q${x} ${y + 1} ${x - k} ${y + 5}Z`, i % 2 ? C.bush2 : C.green2); }).join('');
  const palm = (x, h) => L(`M${x} -50Q${x + 3} ${-50 - h / 2} ${x} ${-50 - h}`, '#7A6148', 5) + T(8).map(i => { const t = Math.PI * (1.05 + i * .13); return L(`M${x} ${-50 - h}Q${n1(x + 20 * Math.cos(t))} ${n1(-50 - h + 30 * Math.sin(t))} ${n1(x + 34 * Math.cos(t))} ${n1(-50 - h + 22 * Math.sin(t) + 12)}`, C.bush, 4.5); }).join('');
  const terrace = P(`M-110 ${DEEP}V-34H-60V-52H800V${DEEP}Z`, C.stone) + T(46).map(i => R(-52 + (i * 37) % 840, -46 + ((i * 13) % 5) * 9, 18, 4, C.stone2, 1, 'opacity=".55"')).join('') + R(-64, -57, 868, 6, C.paper) + T(54).map(i => R(-60 + i * 16, -68, 3, 12, C.paper)).join('') + R(-62, -70, 862, 3, C.paper) + T(6).map(i => `<circle cx="${520 + i * 42}" cy="-26" r="7" fill="${C.sea}"/>`).join('');
  return wing(0, 140, -150, 6) + wing(134, 250, -168, 10) + R(282, -240, 30, 16, C.paper) + R(280, -244, 34, 5, C.shade) + R(286, -236, 22, 5, C.glass) + wing(380, 400, -182, 15)
    + sway(70, 'e-pine', pine(70, 150, 30)) + sway(330, 'e-pine e-b', pine(330, 128, 28)) + sway(505, 'e-pine e-c', pine(505, 205, 40)) + sway(430, 'e-palm', palm(430, 72)) + sway(640, 'e-palm e-b', palm(640, 58)) + terrace;
}
const rocks = (x0, n) => T(n).map(i => { const x = x0 + i * 46, h = 16 + ((i * 29) % 19), w = 52 + ((i * 17) % 23); return P(`M${x} ${DEEP}V10L${n1(x + w * .16)} ${n1(-h * .7)}L${n1(x + w * .45)} ${-h}L${n1(x + w * .8)} ${n1(-h * .62)}L${x + w} 10V${DEEP}Z`, i % 2 ? C.stone2 : '#948B77'); }).join('');
const boat = `<g class="e-sail"><g class="e-turn"><g class="e-bob">${P('M-20 0L-15 8.500H14L21 0Z', C.brick)}${R(-18.5, -1.6, 38.5, 3, C.paper, 1.2)}${R(-7, -9.5, 13, 8.5, C.paper, 1.2)}${R(-4.5, -7.5, 8, 3.6, C.glass, .8)}${L('M5 -9.500V-22', C.steel, 1.4)}${P('M5.500 -22h8l-2.500 2.600 2.500 2.600h-8z', C.gold)}</g></g></g>`;
const puff = (x, y, w) => `<g transform="translate(${x} ${y})"><g class="e-puff" style="--w:${w}s"><circle r="4.2" fill="#fff"/><circle cx="5" cy="-2.600" r="3" fill="#fff"/><circle cx="-5" cy="-2" r="2.600" fill="#fff"/><circle cx="1" cy="-6" r="2" fill="#fff"/></g></g>`;
const ericeira = () => bird('M250 52C290 36 350 40 346 54C340 68 218 68 250 52Z', 24, -3, .8) + bird('M60 74C80 62 110 66 104 78C96 92 44 88 60 74Z', 14, 0, .7)
  + G(96, 141, .33, hotel() + G(-210, 6, 1, rocks(0, 4)) + G(790, 8, 1, rocks(0, 5))) + puff(88, 139, 0) + puff(362, 140, -1.7) + puff(60, 141, -2.9) + `<g transform="translate(0 137)">${boat}</g>`;

// ---------- Kartalkaya, "eagle rock": the crag, an eagle in slow circles over it, the lift going up
const fir = (x, y, k = 1) => `<g transform="translate(${x} ${y}) scale(${k})"><path d="M0 -22L-7.500 -6H-4L-9.500 4H9.500L4 -6H7.500Z" fill="#1F2B49"/><path d="M0 -22L-3.600 -14.500Q0 -12.500 3.600 -14.500ZM-5.500 -3.200Q0 -.5 5.500 -3.200L4 -6H-4Z" fill="#F4F7FC"/><rect x="-1" y="4" width="2" height="3.500" fill="#4A3B33"/></g>`;
const chair = (path, wait, riders) => `<g class="e-ride" style="offset-path:path('${path}');--w:${wait}s"><g class="e-swing"><line y2="8.500" stroke="#3A4664" stroke-width=".8"/><path d="M-4.200 6V10.600H4.200V6" fill="none" stroke="#3A4664" stroke-width=".9" stroke-linejoin="round"/>`
  + (riders ? `<circle cx="-1.800" cy="7.300" r="1.500" fill="${C.sand}"/><circle cx="1.900" cy="7.300" r="1.500" fill="${C.sand}"/><rect x="-3.400" y="8.300" width="3.100" height="3" rx="1" fill="${riders[0]}"/><rect x=".4" y="8.300" width="3.100" height="3" rx="1" fill="${riders[1]}"/><path d="M-4 13.200L-.2 12.400M0 13.200L3.800 12.400" stroke="#1F2B49" stroke-width=".8" stroke-linecap="round"/>` : '') + '</g></g>';
const eagle = `<g class="e-eagle"><g class="e-bank"><g class="e-size"><path class="e-wing e-l" d="M-1 0C-7 -5.500 -15 -7 -25 -4.500L-29.500 -7L-27.500 -3.200L-31.500 -3.500L-28 -.6L-31 1.200L-26.500 1.600C-17 3 -8 3.600 -1 2.400Z" fill="#4A382B"/>`
  + `<path class="e-wing e-r" d="M1 0C7 -5.500 15 -7 25 -4.500L29.500 -7L27.500 -3.200L31.500 -3.500L28 -.6L31 1.200L26.500 1.600C17 3 8 3.600 1 2.400Z" fill="#4A382B"/><path d="M-3.200 .4L-4.600 8.500H4.600L3.200 .4Z" fill="#5E4836"/>`
  + `<path d="M-4.600 8.500L-3 7L-1.500 8.800L0 7L1.500 8.800L3 7L4.600 8.500Z" fill="#F0EADB"/><ellipse cy="1" rx="3.600" ry="4.600" fill="#3E2F24"/><circle cy="-4" r="2.700" fill="#F0EADB"/><path d="M-1 -3.800L0 -1.600L1 -3.800Z" fill="${C.gold}"/></g></g></g>`;
function kartalkaya() {
  const UP = 'M84 147L134 128L190 104L252 84', DOWN = 'M252 88L190 108L134 132L84 151';
  const crag = 'M226 150L236 118L250 108L258 82L272 76L280 54L292 40L304 46L312 66L324 62L334 92L346 104L356 150Z', dark = 'M292 40L304 46L312 66L324 62L334 92L346 104L356 150H306L300 110L308 84L296 62Z';
  const snow = 'M280 54L292 40L304 46L309 59L301 55L296 62L289 56L284 61ZM258 82L272 76L276 84L268 82L262 88ZM312 66L324 62L328 73L320 70L315 75ZM236 118L250 108L254 116L246 115L240 122Z';
  const pylon = (x, y) => `<path d="M${x} ${y - 3}V${y + 26}M${x - 4.5} ${y - 3}H${x + 4.5}" stroke="#55627F" stroke-width="1.5" stroke-linecap="round"/>`;
  const hut = (x, y) => `<path d="M${x} ${y}h16v12h-16z" fill="${C.paper}"/><path d="M${x - 3} ${y + 1}L${x + 8} ${y - 7}L${x + 19} ${y + 1}Z" fill="${C.brick}"/><rect x="${x + 5}" y="${y + 5}" width="6" height="7" fill="${C.glass}"/>`;
  return `<defs><linearGradient id="e-hill" x2="0" y2="1"><stop stop-color="#FBFCFE"/><stop offset="1" stop-color="#CBD6EA"/></linearGradient><linearGradient id="e-rock" x2="1" y2="1"><stop stop-color="#9A8F80"/><stop offset="1" stop-color="#7B7165"/></linearGradient></defs>`
    + `<path d="${crag}" fill="url(#e-rock)"/><path d="${dark}" fill="#5F564C"/><path d="M276 84L270 104M288 62L284 92L290 118M252 112L258 132M318 76L322 104M306 70L302 96" fill="none" stroke="#4E463E" stroke-width=".8" stroke-linecap="round" opacity=".6"/><path d="${snow}" fill="#F8FAFD"/>`
    + `<ellipse class="e-shadow" rx="9" ry="2.200" fill="#1F2B49"/>` + eagle
    // its own slope of snow: it rises out of what the card draws in front, so it has no edge on a wider card
    + `<path d="M0 ${H}C22 168 46 152 84 150Q150 136 222 141T318 139Q356 132 ${W} 137V${H}Z" fill="url(#e-hill)"/>`
    + fir(206, 141, .8) + fir(218, 143, 1) + fir(350, 137, .9) + fir(366, 139, 1.15) + fir(150, 140, .7)
    + `<path d="${UP}" fill="none" stroke="#55627F" stroke-width=".7"/><path d="${DOWN}" fill="none" stroke="#55627F" stroke-width=".7" opacity=".7"/>` + pylon(134, 128) + pylon(190, 104)
    + [0, -5.2, -10.4, -15.6, -20.8].map((w, i) => chair(UP, w, [['#B4553D', '#E0A94A'], ['#3E8059', '#4F7396'], ['#E0A94A', '#B4553D'], ['#4F7396', '#C12E5A'], ['#C12E5A', '#3E8059']][i])).join('')
    + [-2.6, -7.8, -13, -18.2, -23.4].map(w => chair(DOWN, w, null)).join('') + hut(244, 78) + hut(70, 141);
}

const STYLE = `
.e-on{offset-rotate:0deg;animation:e-on var(--t) linear var(--w) infinite}
@keyframes e-on{from{offset-distance:0%}to{offset-distance:100%}}
.e-beat{transform-box:fill-box;transform-origin:50% 100%;animation:e-beat .7s ease-in-out infinite alternate}
@keyframes e-beat{from{transform:scaleY(1)}to{transform:scaleY(.2)}}
.e-wheel{animation:e-spin 64s linear infinite}
.e-pod{transform-box:fill-box;transform-origin:50% 0;animation:e-spin 64s linear infinite reverse}
@keyframes e-spin{to{transform:rotate(360deg)}}
.e-rope{animation:e-rope 13s cubic-bezier(.45,0,.55,1) infinite}
.e-man{animation:e-man 13s cubic-bezier(.45,0,.55,1) infinite}
@keyframes e-rope{${[[0, 5], [47, 5], [55, 226], [61, 128], [67, 206], [72.5, 156], [78, 192], [83, 172], [87, 182], [97, 5], [100, 5]].map(([t, d]) => `${t}%{transform:scaleY(${d})}`).join('')}}
@keyframes e-man{${[[0, 5], [47, 5], [55, 226], [61, 128], [67, 206], [72.5, 156], [78, 192], [83, 172], [87, 182], [97, 5], [100, 5]].map(([t, d]) => `${t}%{transform:translateY(${d}px)}`).join('')}}
.e-flag{transform-box:fill-box;transform-origin:0 50%;animation:e-flag 1.5s ease-in-out infinite alternate}
@keyframes e-flag{from{transform:skewY(-9deg) scaleX(1)}to{transform:skewY(9deg) scaleX(.84)}}
.e-walk{animation:e-walk var(--t) ease-in-out var(--w) infinite alternate}
@keyframes e-walk{from{transform:translateX(-46px)}to{transform:translateX(64px)}}
.e-pane{animation:e-glint 6s ease-in-out var(--w) infinite}
@keyframes e-glint{0%,84%,100%{fill:#8FAEB0}90%{fill:#F6E3B5}}
.e-sway{animation:e-sway 4.6s ease-in-out infinite alternate}
.e-pine{--a:1.1deg} .e-palm{--a:3.4deg;animation-duration:3.1s} .e-sway.e-b{animation-delay:-1.7s} .e-sway.e-c{animation-delay:-2.9s}
@keyframes e-sway{from{transform:rotate(calc(var(--a)*-1))}to{transform:rotate(var(--a))}}
.e-sail{animation:e-sail 70s ease-in-out infinite}
@keyframes e-sail{0%{transform:translateX(430px)}47%,53%{transform:translateX(44px)}100%{transform:translateX(430px)}}
.e-turn{animation:e-turn 70s linear infinite}
@keyframes e-turn{0%,48%{transform:scaleX(1)}52%,100%{transform:scaleX(-1)}}
.e-bob{animation:e-bob 2.8s ease-in-out infinite alternate}
@keyframes e-bob{from{transform:translateY(1.6px) rotate(-5deg)}to{transform:translateY(-1.8px) rotate(4deg)}}
.e-puff{transform-box:fill-box;transform-origin:50% 100%;animation:e-puff 4.6s ease-out var(--w) infinite}
@keyframes e-puff{0%,62%{transform:scale(.1);opacity:0}68%{opacity:.95}84%{transform:translateY(-7px) scale(1);opacity:.8}100%{transform:translateY(-3px) scale(1.15);opacity:0}}
.e-eagle,.e-shadow{offset-rotate:0deg;animation:e-on 17s linear infinite}
.e-eagle{offset-path:path('M246 34a50 13 0 1 0 100 0a50 13 0 1 0 -100 0')}
.e-shadow{offset-path:path('M250 138a46 6 0 1 0 92 0a46 6 0 1 0 -92 0');opacity:.13}
.e-bank{animation:e-bank 17s ease-in-out infinite}
@keyframes e-bank{0%,100%{transform:rotate(-13deg)}25%,75%{transform:rotate(0deg)}50%{transform:rotate(13deg)}}
.e-size{animation:e-size 17s ease-in-out infinite}
@keyframes e-size{0%,50%,100%{transform:scale(.68)}25%{transform:scale(.9)}75%{transform:scale(.48)}}
.e-wing{animation:e-soar 8.5s ease-in-out infinite} .e-wing.e-l{transform-origin:-1px 1px;--up:24deg;--dn:-16deg} .e-wing.e-r{transform-origin:1px 1px;--up:-24deg;--dn:16deg}
@keyframes e-soar{0%,58%,100%{transform:rotate(0deg)}64%,76%{transform:rotate(var(--up))}70%,82%{transform:rotate(var(--dn))}90%{transform:rotate(0deg)}}
.e-ride{offset-rotate:0deg;animation:e-on 26s linear var(--w) infinite}
.e-swing{animation:e-swing 2.6s ease-in-out infinite alternate}
@keyframes e-swing{from{transform:rotate(-4deg)}to{transform:rotate(4deg)}}
@media (prefers-reduced-motion:reduce){.e-on,.e-beat,.e-wheel,.e-pod,.e-rope,.e-man,.e-flag,.e-walk,.e-pane,.e-sway,.e-sail,.e-turn,.e-bob,.e-puff,.e-eagle,.e-shadow,.e-bank,.e-size,.e-wing,.e-ride,.e-swing{animation:none}.e-puff{opacity:0}.e-eagle,.e-shadow{offset-distance:20%}}
`;
// what a file is about: its drawing, the line that lies on the water (or on the near range), the edge it keeps to, the room it asks for
const SCENES = {
  scheveningen: [scheveningen, 139, 'right', 56],
  'ericeira-praia-do-sul': [ericeira, 141, 'right', 56],
  kartalkaya: [kartalkaya, 166, 'right', 56],
};
const out = join(dirname(fileURLToPath(import.meta.url)), '..', 'docs', 'scenes');
mkdirSync(out, {recursive: true});
for (const [id, [draw, line, at, room]] of Object.entries(SCENES)) {
  const body = draw(), css = STYLE.trim();        // (every file carries all the rules: four thousand letters)
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${W} ${H}" data-line="${line}" data-at="${at}" data-room="${room}" overflow="hidden">\n<style>\n${css}\n</style>\n${body}\n</svg>\n`;
  writeFileSync(join(out, id + '.svg'), svg);
  console.log(id, (svg.length / 1024).toFixed(1) + ' kB');
}
