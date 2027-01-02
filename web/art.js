// Drawn artwork and charts. Everything is made from shapes here; there are no image files.
import { THRESHOLDS, daysBetween } from './core.js';
const R = n => [...Array(n).keys()], r1 = n => Math.round(n * 10) / 10;
const line = (d, o = .3, w = 2) => `<path d="${d}" fill="none" stroke="#fff" stroke-opacity="${o}" stroke-width="${w}" stroke-linecap="round" stroke-linejoin="round"/>`;
const ART = {
  orange: (w, h) => [[w - 56, h * .3, 74, 14], [w * .5, h * .02, 42, 9], [w + 6, h * .98, 50, 10]].map(([x, y, r, n], k) => `<path d="M${R(n * 4).map(i => { const a = (i + (k ? .5 : 0)) * Math.PI * 2 / (n * 4), q = i % 4 < 2 ? r : r * .82; return `${r1(x + q * Math.cos(a))} ${r1(y + q * Math.sin(a))}`; }).join('L')}Z" fill="#fff" fill-opacity=".14"/><circle cx="${x}" cy="${y}" r="${r * .5}" fill-opacity=".14"/><circle cx="${x}" cy="${y}" r="${r * .2}" fill="#fff" fill-opacity=".22"/>`).join(''),
  green: (w, h) => R(9).map(i => { const r = 20 + i * 21; return line(`M${R(40).map(k => { const a = k * Math.PI / 20, q = r * (1 + .13 * Math.sin(a * 3 + i * .24) + .09 * Math.cos(a * 2 - i * .1)); return `${r1(w - 62 + q * 1.15 * Math.cos(a))} ${r1(h * .36 + q * .8 * Math.sin(a))}`; }).join('L')}Z`, .3, i % 4 ? 1.6 : 3); }).join(''),
  blue: (w, h) => R(Math.ceil(w / 22)).map(i => line(`M${i * 22 + 6} 0V${h}`, .11, 1)).join('') + R(Math.ceil(h / 22)).map(i => line(`M0 ${i * 22 + 6}H${w}`, .11, 1)).join('') + line(`M${R(60).map(i => { const x = i / 59; return `${r1(w * (.4 + x * .62))} ${r1(h * (.42 - .3 * Math.sin(x * 7.5) * (.35 + x)))}`; }).join('L')}`, .5, 4),
  plum: (w, h) => R(45).map(i => { const c = i % 5, r = Math.floor(i / 5); return (c * 7 + r * 3) % 5 < 3 && c + r > 2 ? `<rect x="${w - 26 - (4 - c) * 30}" y="${r1(h * .04 + r * 30)}" width="26" height="26" rx="5" fill="#fff" fill-opacity="${r1((.1 + c * r % 3 * .07) * 10) / 10 || .1}"/>` : ''; }).join(''),
  teal: (w, h) => R(9).map(i => line(`M${w * .25} ${r1(h * .1 + i * 20)}${R(9).map(k => `q 16 ${k % 2 ? 15 : -15} 32 0`).join(' ')}`, .28 - i * .015, 3)).join(''),
  gray: (w, h) => { const x = w - 58, y = h * .34; return `<path d="M${x + 20} ${y + 33}A40 40 0 1 1 ${x - 24} ${y - 32}A34 34 0 0 0 ${x + 20} ${y + 33}z" fill="#fff" fill-opacity=".26"/>` + R(3).map(i => line(`M${x - 66 - i * 20} ${y}a${66 + i * 20} ${66 + i * 20} 0 0 1 ${2 * (66 + i * 20)} 0`, .2 - i * .04, 2)).join(''); },
};
/** Artwork for a color, pinned to the top right of its card. */
export const art = (color, w = 350, h = 250) => `<svg class="art" width="${w}" height="${h}" viewBox="0 0 ${w} ${h}" aria-hidden="true">${(ART[color] ?? ART.gray)(w, h)}</svg>`;

// Tier colors: light, main, deep, ink.
export const TIER = [['#f0b384', '#d58a4b', '#b06a2f', '#2b1204'], ['#eaf0f6', '#c3d0dc', '#98a9b9', '#141d26'], ['#ffdd6b', '#ffc52e', '#dd9200', '#2b1a00'], ['#b5f0ea', '#79ddd4', '#43b5af', '#04272a'], ['#b9dfff', '#79c2fb', '#4a9ff0', '#041a40'], ['#ffc0cb', '#ff8a9f', '#ee6079', '#35020f'], ['#ffc98a', '#ff9f42', '#f0731c', '#3a0d00'], ['#4b4b57', '#2a2a32', '#121216', '#ffcf4a']];
export function facets(t) {
  const mix = (a, b, f) => '#' + [1, 3, 5].map(i => Math.round(parseInt(a.slice(i, i + 2), 16) * (1 - f) + parseInt(b.slice(i, i + 2), 16) * f).toString(16).padStart(2, '0')).join(''), [l, m, d] = TIER[t];
  const P = [['0,0 195,0 120,210', mix(l, m, .5)], ['195,0 390,0 300,190', mix(m, d, .2)], ['195,0 300,190 195,300 120,210', m], ['0,0 120,210 0,330', mix(m, d, .3)], ['390,0 390,300 300,190', mix(m, d, .8)], ['120,210 195,300 90,470 0,470 0,330', mix(m, d, .55)], ['300,190 390,300 390,470 270,470 195,300', d], ['195,300 270,470 90,470', mix(m, d, .8)]];
  return `<svg class="facets" viewBox="0 0 390 470" preserveAspectRatio="xMidYMid slice" aria-hidden="true">${P.map(([p, c]) => `<polygon points="${p}" fill="${c}" stroke="${c}"/>`).join('')}</svg>`;
}
export const ring = v => `<svg class="ring" viewBox="0 0 74 74" aria-hidden="true"><circle cx="37" cy="37" r="33"/><circle cx="37" cy="37" r="33" pathLength="100" stroke-dasharray="${r1(Math.max(.1, v * 100))} 101" transform="rotate(-90 37 37)"/></svg>`;

/** A number over time, its target, and a straight line to the target date. */
export function numberChart(points, target, end) {
  const W = 320, H = 130, last = points.at(-1), from = points[0].day, to = end && end > last.day ? end : last.day, span = Math.max(1, daysBetween(from, to)), vals = [...points.map(p => p.value), target], lo = Math.min(...vals), hi = Math.max(...vals), pad = (hi - lo || 1) * .12;
  const x = d => r1(8 + daysBetween(from, d) / span * (W - 16)), y = v => r1(H - 8 - (v - lo + pad) / (hi - lo + pad * 2) * (H - 16)), path = points.map(p => `${x(p.day)} ${y(p.value)}`).join('L');
  return `<svg class="plot" viewBox="0 0 ${W} ${H}" aria-hidden="true"><path class="goalline" d="M4 ${y(target)}H${W - 4}"/>${points.length > 1 ? `<path class="area" d="M${path}L${x(last.day)} ${H}L${x(from)} ${H}Z"/><path class="trend" d="M${path}"/>` : ''}${to > last.day ? `<path class="ahead" d="M${x(last.day)} ${y(last.value)}L${x(to)} ${y(target)}"/>` : ''}<circle cx="${x(last.day)}" cy="${y(last.value)}" r="6"/></svg>`;
}
export const dots = (done, total) => `<div class="dots" aria-hidden="true">${R(total).map(i => `<i class="${i < done ? 'on' : ''}"></i>`).join('')}</div>`;
export const bars = (v, cls = '') => { const top = Math.max(1, ...v); return `<div class="bars ${cls}" aria-hidden="true">${v.map(x => `<i style="height:${Math.max(4, Math.round(x / top * 100))}%"></i>`).join('')}</div>`; };
/** All 22 steps from Bronze I to Legend. */
export const ladder = index => `<div class="ladder" aria-hidden="true">${THRESHOLDS.map((_, i) => `<i class="${i <= index ? 'on' : ''} ${i === index ? 'here' : ''}" style="--t:${TIER[Math.floor(i / 3)][i > 20 ? 0 : 2]}"></i>`).join('')}</div>`;
