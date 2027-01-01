// Original crest artwork on a 100-point grid, the same geometry as App/Emblem.swift.
import { rankName } from './core.js';
const TONES = [['ffc08a', 'd0803e', '934d1c', '4a230b'], ['ffffff', 'c9d6e2', '7f93a6', '3a4958'], ['fff3a6', 'ffc52e', 'd18a00', '6b3f00'], ['e2fffb', '7fe3da', '2c9c98', '0c4a4f'], ['e6f5ff', '6cc1ff', '1b78e6', '0a3276'], ['ffd3dc', 'ff5f7c', 'c51740', '58051f'], ['ffe7b0', 'ff9a2e', 'e64a0a', '701a00'], ['fff6c4', 'ffcf4a', 'c98a10', '2a1a05']];
const BODIES = [[[0, 16], [27, 21], [27, 54], [0, 84]], [[0, 14], [14, 19], [29, 15], [28, 55], [0, 86]], [[0, 15], [13, 20], [28, 15], [31, 38], [25, 60], [0, 87]], [[0, 14], [12, 20], [29, 14], [32, 38], [25, 61], [0, 88]], [[0, 17], [14, 21], [28, 17], [33, 40], [24, 64], [0, 90]], [[0, 17], [14, 21], [28, 17], [34, 41], [24, 65], [0, 91]], [[0, 20], [15, 23], [28, 19], [34, 42], [25, 65], [0, 93]], [[0, 20], [15, 23], [28, 19], [35, 43], [25, 66], [0, 95]]];
const WINGS = [[], [], [[38, 10, 24, 22, 24, 36]], [[43, 8, 24, 20, 26, 34], [42, 33, 27, 34, 26, 48]], [[46, 6, 24, 20, 27, 32], [46, 27, 28, 32, 27, 45]], [[48, 5, 24, 20, 27, 31], [49, 23, 28, 31, 28, 42], [44, 43, 28, 43, 25, 56]], [[48, 3, 24, 20, 27, 31], [50, 20, 28, 31, 29, 42], [46, 40, 29, 42, 25, 56]], [[48, 1, 23, 20, 27, 30], [50, 16, 27, 29, 29, 39], [50, 33, 29, 39, 28, 50], [44, 51, 28, 50, 22, 63]]];
const CROWNS = [[], [], [], [], [[0, 3, 7]], [[0, 2, 7]], [[0, 1, 7], [14, 7, 6]], [[0, -1, 8], [15, 4, 7]]];
let uid = 0;
export function crest(index, size, label = true) {
  const t = Math.floor(index / 3), div = t === 7 ? 0 : index % 3 + 1, T = TONES[t].map(h => [0, 2, 4].map(i => parseInt(h.slice(i, i + 2), 16))), g = 'c' + ++uid;
  const tone = v => { const x = Math.max(0, Math.min(2.999, v * 3)), i = Math.floor(x), f = x - i; return `rgb(${T[i].map((a, k) => Math.round(a * (1 - f) + T[i + 1][k] * f))})`; };
  const edge = tone(1), poly = (p, fill, w = 0, c = edge) => `<polygon points="${p.map(([x, y]) => `${+x.toFixed(2)},${+y.toFixed(2)}`).join(' ')}" fill="${fill}"${w ? ` stroke="${c}" stroke-width="${w}" stroke-linejoin="round"` : ''}/>`;
  let o = '';
  for (const w of WINGS[t]) for (const q of [1, -1]) { const tip = [50 + q * w[0], w[1]], a = [50 + q * w[2], w[3]], b = [50 + q * w[4], w[5]]; o += poly([tip, a, b], tone(.5), 2.6) + poly([tip, a, [(a[0] + b[0]) / 2, (a[1] + b[1]) / 2]], tone(q > 0 ? .3 : .12)); }
  for (const [dx, y, w] of CROWNS[t]) for (const q of dx ? [1, -1] : [1]) { const x = 50 + q * dx; o += poly([[x, y], [x + w, 24], [x - w, 24]], tone(.5), 2.6) + poly([[x, y], [x, 24], [x - w, 24]], tone(.12)); }
  const h = BODIES[t], outer = [...h.map(([x, y]) => [50 + x, y]), ...h.slice(1, -1).reverse().map(([x, y]) => [50 - x, y])], inner = outer.map(([x, y]) => [50 + (x - 50) * .76, 48 + (y - 48) * .76]);
  o += poly(outer, edge, 2.6);
  outer.forEach((p, i) => { const j = (i + 1) % outer.length, q = outer[j], n = [q[1] - p[1], p[0] - q[0]], lit = (-.5 * n[0] - .86 * n[1]) / Math.hypot(...n); o += poly([p, q, inner[j], inner[i]], tone(.5 - lit * .5)); });
  o += poly(inner, `url(#${g}p)`, 1.6) + poly(inner.filter(([x]) => x <= 50.01), 'rgba(255,255,255,.13)');
  const metal = p => poly(p, `url(#${g}m)`, 1.6, t === 7 ? '#000' : edge);
  if (t === 7) o += metal(Array.from({ length: 10 }, (_, i) => { const a = -Math.PI / 2 + i * Math.PI / 5, r = i % 2 ? 7.4 : 17; return [50 + r * Math.cos(a), 50 + r * Math.sin(a)]; }));
  for (let i = 0; i < div; i++) { const y = 48 - (div - 1) * .8 + (i - (div - 1) / 2) * (div === 3 ? 10.5 : 12); o += metal([[50, y - 8.5], [65, y + 1], [65, y + 8], [50, y - 1], [35, y + 8], [35, y + 1]]); }
  const grad = (id, a, b) => `<linearGradient id="${g}${id}" x1="0" y1="0" x2="0" y2="1"><stop stop-color="${a}"/><stop offset="1" stop-color="${b}"/></linearGradient>`;
  return `<svg class="crest" viewBox="0 0 100 100" width="${size}" height="${size}" ${label ? `role="img" aria-label="${rankName(index)} emblem"` : 'aria-hidden="true"'}><defs>${grad('p', t === 7 ? '#4b4b57' : tone(.55), t === 7 ? '#101014' : tone(.97))}${grad('m', '#fff', tone(.25))}</defs><g transform="translate(4 5) scale(.92)">${o}</g></svg>`;
}
