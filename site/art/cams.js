// Cameras that are live right now, in their owners' own players (the same ones the forecast shows; `cam` in spots.json and
// resorts.json). Each of these was looked at by day and shows the waves or the piste, not a car park; and each has a
// fresh still at YouTube (Nazaré's is one picture that never changes: a sunset at ten in the morning). Only those where the
// sun is up are shown; when it is up at none of them the page leaves the scene out.
const ALL = [['costa-da-caparica', 'Caparica', '_LUOa8uffGE', 38.64, -9.24, 'Europe/Lisbon'], ['verbier', 'Verbier', 'LVlzqBs0r6g', 46.09, 7.25, 'Europe/Zurich'], ['scheveningen', 'Scheveningen', 'Cbp3Wg44fPo', 52.11, 4.27, 'Europe/Amsterdam'], ['la-plagne', 'La Plagne', '59onPq0dJXw', 45.5, 6.68, 'Europe/Paris'], ['salinas', 'Salinas', 'UMWur82iiVI', 43.578, -5.957, 'Europe/Madrid']];
// how high the sun stands, in degrees (good to a degree or so)
export function sun(at, lat, lon) {
  const d = at / 864e5 - 10957.5, R = Math.PI / 180, g = (357.529 + .98560028 * d) * R, l = (280.459 + .98564736 * d + 1.915 * Math.sin(g) + .02 * Math.sin(2 * g)) * R, e = 23.439 * R;
  const dec = Math.asin(Math.sin(e) * Math.sin(l)), ra = Math.atan2(Math.cos(e) * Math.sin(l), Math.cos(l)), h = (280.46062 + 360.98564737 * d + lon) * R - ra;
  return Math.asin(Math.sin(lat * R) * Math.sin(dec) + Math.cos(lat * R) * Math.cos(dec) * Math.cos(h)) / R;
}
export const lit = () => ALL.filter(c => sun(Date.now(), c[3], c[4]) > 1);
export function cams(row, all) {
  const clock = tz => new Intl.DateTimeFormat('en-GB', {hour: '2-digit', minute: '2-digit', hourCycle: 'h23', timeZone: tz}).format(Date.now()), views = new Map();
  row.innerHTML = all.map(c => `<a class="shot" href="forecast.html#spot=${c[0]}"><span class="view"></span><span class="cap"><b>${c[1]}</b><i>${clock(c[5])}</i><em>Live</em></span></a>`).join('');
  const shots = [...row.children]; shots.forEach((el, i) => views.set(el, {c: all[i], view: el.querySelector('.view'), seen: false}));
  // One camera plays at a time and hands on to the next; the others show their last still. Chrome draws the whole page at 30
  // a second while two films or more run in it, and goes on doing so for a while after: the way on stumbled.
  // The one under the pointer comes at once, on a phone only those in view take turns. `Live` is said of the one that plays.
  const STAY = 11000, WARM = 4200;   // milliseconds a camera has; and those in which its player still shows its title and buttons
  let on = false, near = false, now = null, timer = 0;
  const stop = () => { clearTimeout(timer); if (!now) return; const v = views.get(now); now.classList.remove('on'); v.view.innerHTML = ''; now = null; };
  const play = el => { stop(); if (!on || !el) return; now = el; const {c, view} = views.get(el);
    view.innerHTML = `<iframe src="https://www.youtube-nocookie.com/embed/${c[2]}?autoplay=1&mute=1&playsinline=1&rel=0&controls=0" title="Live camera at ${c[1]}" tabindex="-1" allow="autoplay; encrypted-media" sandbox="allow-scripts allow-same-origin allow-presentation" referrerpolicy="strict-origin-when-cross-origin"></iframe>`;
    view.firstChild.onload = () => setTimeout(() => { if (now === el) el.classList.add('on'); }, WARM); turn(); };
  const turn = () => { clearTimeout(timer); timer = setTimeout(() => { const next = after(now); if (next && next !== now) { now.classList.remove('on'); timer = setTimeout(play, 700, next); } else turn(); }, STAY); };
  const after = el => { const i = shots.indexOf(el); for (let k = 1; k <= shots.length; k++) { const s = shots[(i + k) % shots.length]; if (views.get(s).seen) return s; } return null; };
  const eye = new IntersectionObserver(l => { l.forEach(e => { views.get(e.target).seen = e.intersectionRatio > .6; }); if (on && !(now && views.get(now).seen)) { clearTimeout(timer); timer = setTimeout(() => play(after(now)), 250); } }, {threshold: [0, .61]});
  for (const el of shots) { eye.observe(el); el.addEventListener('pointerenter', e => { if (e.pointerType === 'mouse' && on && el !== now) play(el); }); }
  return {shots, show(want, close) {
    // (the stills are asked for on the way there, not when the page opens: a reader who never gets here never meets YouTube)
    if (close && !near) { near = true; for (const [el, v] of views) {
      // (a stream that was taken down has no still, only YouTube's small grey one: that camera is left out)
      const still = new Image(), gone = () => { el.hidden = true; }; still.onload = () => still.naturalWidth < 400 ? gone() : v.view.style.backgroundImage = `url(${still.src})`; still.onerror = gone; still.src = `https://i.ytimg.com/vi/${v.c[2]}/maxresdefault_live.jpg`; } }
    if (want !== on) { on = want; if (on) timer = setTimeout(() => play(after(null)), 250); else stop(); }
  }};
}
