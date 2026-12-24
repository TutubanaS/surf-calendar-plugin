// The film: the home page's own stage, moved by the clock instead of the scroll. film.at(t) draws the moment t.
const script = await (await fetch('film/script.json')).json(), page = new DOMParser().parseFromString(await (await fetch('index.html')).text(), 'text/html');
document.body.append(page.querySelector('header'), page.querySelector('main'));
document.querySelector('.end').remove(); document.querySelector('#shots').innerHTML = '<a class="shot"><span class="view"></span><span class="cap"><b></b><em></em></span></a>';
{ const shot = document.querySelector('.shot'); shot.querySelector('.view').innerHTML = '<img src="film/cam.jpg" alt="">'; shot.querySelector('b').textContent = 'Beach cam'; shot.querySelector('em').remove(); }      // (a CC0 photograph: no camera owner's picture is ours to put in a film)
document.documentElement.classList.add('film');
await import('../home.js');
const stage = document.querySelector('.stage'), add = html => { stage.insertAdjacentHTML('beforeend', html); return stage.lastElementChild; };
const veil = add('<div class="veil"></div>'), sub = add('<p class="sub"></p>'), line = add('<svg class="line"><path class="halo"/><path class="sea"/><path class="done"/></svg>');
{ const f = document.querySelector('.rail .fish').cloneNode(true); f.firstElementChild.setAttribute('transform', 'scale(-1.25 1.25) translate(-16.5 -16)'); line.append(f); }
const clamp = (v, a = 0, b = 1) => Math.max(a, Math.min(b, v)), ease = t => t * t * (3 - 2 * t), {DIVE, END} = home;
// where the story stands at a time: a number is the page's own, a string counts from the end of the first dive
const path = script.path.map(([t, v]) => [t, typeof v === 'string' ? DIVE + v / END * (1 - DIVE) : v]);
function story(t) {
  if (t >= path.at(-1)[0]) return path.at(-1)[1];
  let i = 0; while (path[i + 1][0] <= t) i++;
  const [a, b] = [path[i], path[i + 1]], h = b[0] - a[0], u = (t - a[0]) / h, slope = k => k <= 0 || k >= path.length - 1 ? 0 : (() => { const s = (path[k][1] - path[k - 1][1]) / (path[k][0] - path[k - 1][0]), r = (path[k + 1][1] - path[k][1]) / (path[k + 1][0] - path[k][0]); return s * r <= 0 ? 0 : 2 * s * r / (s + r); })();
  const u2 = u * u, u3 = u2 * u; return (2 * u3 - 3 * u2 + 1) * a[1] + (u3 - 2 * u2 + u) * h * slope(i) + (3 * u2 - 2 * u3) * b[1] + (u3 - u2) * h * slope(i + 1);
}
const sea = x => 19 + 4.5 * Math.sin(x / 7.2), draw = (a, b) => { let s = `M${a} ${sea(a).toFixed(2)}`; for (let i = a + 2; i < b; i += 2) s += `L${i.toFixed(2)} ${sea(i).toFixed(2)}`; return s + `L${b.toFixed(2)} ${sea(b).toFixed(2)}`; };
const [halo, all, done] = line.querySelectorAll('path'), fish = line.querySelector('.fish'); halo.setAttribute('d', draw(2, 238)); all.setAttribute('d', draw(2, 238));
let said = null, last = false;
// the opening: the app running in the phone, and the words that turn with it
const turns = [0, 1.25, 2.35], words = [...document.querySelectorAll('h1 span')], where = document.querySelector('.where');
async function at(t) {
  const end = t >= script.cut + .45, n = end ? 0 : turns.filter(x => t >= x).length - 1, i = n % 2, u = ease(clamp((t - turns[n]) / .32));
  if (end !== last) { last = end; document.documentElement.classList.toggle('fin', end); words[0].textContent = end ? 'Fish Forecast' : 'Surf’s up.'; where.textContent = end ? 'Soon.' : 'Where?'; }
  home.turnTo(i); words.forEach((w, k) => { const v = end || !n ? k === i ? 1 : 0 : k === i ? u : 1 - u; w.style.opacity = v; w.style.transform = `rotateX(${(k === i ? -92 : 92) * (1 - v)}deg)`; });
  home.place(end ? 0 : story(t), 3.2 + t);
  if (end || t < 5) home.live.draw(t, end ? 0 : ease(clamp((t - 1.05) / .4)) * (1 - ease(clamp((t - 2.15) / .4))));
  veil.style.opacity = t < script.cut ? 0 : end ? 1 - ease(clamp((t - script.cut - .45) / .5)) : ease(clamp((t - script.cut) / .4));
  const x = 18 + 206 * clamp(t / (script.length - .4)); done.setAttribute('d', draw(2, Math.max(3, x - 12))); fish.setAttribute('transform', `translate(${x.toFixed(2)} ${(sea(x) - 1).toFixed(2)}) rotate(${(Math.atan(.625 * Math.cos(x / 7.2)) * 40).toFixed(2)})`);
  const l = script.lines.find(l => t >= l.from - .12 && t < l.to + .25);
  if (l !== said) { said = l; sub.innerHTML = l ? '<span>' + l.text.split('|').map(row => row.split(' ').map(w => `<i style="font-style:normal">${w}</i>`).join(' ')).join('<br>') + '</span>' : ''; }
  if (!l) return;
  // the words light up as they are said: each has its share of the line by its length
  const said_ = [...sub.querySelectorAll('i')], size = said_.map(w => w.textContent.length + 2 + (/[.,?]$/.test(w.textContent) ? 3 : 0)), sum = size.reduce((a, b) => a + b, 0); let from = l.from;
  said_.forEach((w, i) => { const v = clamp((t - from) / .12 + .5); w.style.opacity = .3 + .7 * v; from += size[i] / sum * (l.to - l.from) * .94; });
  const in_ = ease(clamp((t - l.from + .12) / .2)), out = ease(clamp((t - l.to - .05) / .2)); sub.style.opacity = in_ * (1 - out); sub.style.transform = `translate(-50%,${((1 - in_) * 14).toFixed(2)}px)`;
}
while (!document.documentElement.classList.contains('ready')) await new Promise(r => setTimeout(r, 50));
await document.fonts.ready; await Promise.all([...document.images].map(i => i.decode().catch(() => {})));
while (!home.live) await new Promise(r => setTimeout(r, 50));
window.film = {length: script.length, at}; await at(0);
// opened by hand it plays, over and over; #t=12 holds a moment, #still waits for the camera
const held = /^#t=([\d.]+)$/.exec(location.hash);
if (held) at(+held[1]); else if (location.hash !== '#still') { const t0 = performance.now(), go = n => { at((n - t0) / 1000 % script.length); requestAnimationFrame(go); }; requestAnimationFrame(go); }
