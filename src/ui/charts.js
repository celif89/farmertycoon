// Lekkie wykresy SVG (bez bibliotek): linia albo słupki, podpisane osie, wartość po najechaniu myszą.
import { el } from './dom.js';

const NS = 'http://www.w3.org/2000/svg';
const svgEl = (tag, attrs = {}) => {
  const e = document.createElementNS(NS, tag);
  for (const [k, v] of Object.entries(attrs)) e.setAttribute(k, v);
  return e;
};

function niceMax(v) {
  if (v <= 0) return 1;
  const p = 10 ** Math.floor(Math.log10(v));
  const n = v / p;
  return (n <= 1 ? 1 : n <= 2 ? 2 : n <= 5 ? 5 : 10) * p;
}

/**
 * @param opts { labels: string[], series: [{ name, color, values: number[], bars?: bool }], yUnit, height }
 */
export function chart({ labels, series, yUnit = '', height = 150, width = 420, format = (v) => String(Math.round(v)) }) {
  const pad = { l: 42, r: 8, t: 10, b: 22 };
  const w = width - pad.l - pad.r;
  const h = height - pad.t - pad.b;
  const all = series.flatMap((s) => s.values);
  const minV = Math.min(0, ...all);
  const maxV = niceMax(Math.max(...all, 0) - minV) + minV;
  const n = Math.max(1, labels.length);
  const x = (i) => pad.l + (n === 1 ? w / 2 : (i * w) / (n - 1));
  const y = (v) => pad.t + h - ((v - minV) / (maxV - minV || 1)) * h;
  const svg = svgEl('svg', { viewBox: `0 0 ${width} ${height}`, class: 'svg-chart' });
  // siatka i oś Y
  for (let k = 0; k <= 4; k++) {
    const v = minV + ((maxV - minV) * k) / 4;
    svg.append(svgEl('line', { x1: pad.l, x2: width - pad.r, y1: y(v), y2: y(v), class: 'grid' }));
    const t = svgEl('text', { x: pad.l - 4, y: y(v) + 3, 'text-anchor': 'end', class: 'axis' });
    t.textContent = format(v);
    svg.append(t);
  }
  if (yUnit) {
    const t = svgEl('text', { x: 2, y: pad.t + 2, class: 'axis' });
    t.textContent = yUnit;
    svg.append(t);
  }
  // oś X – kilka podpisów
  const step = Math.max(1, Math.ceil(n / 7));
  labels.forEach((l, i) => {
    if (i % step && i !== n - 1) return;
    const t = svgEl('text', { x: x(i), y: height - 6, 'text-anchor': 'middle', class: 'axis' });
    t.textContent = l;
    svg.append(t);
  });
  const barSeries = series.filter((s) => s.bars);
  const bw = Math.max(2, Math.min(14, (w / n) * 0.7 / Math.max(1, barSeries.length)));
  barSeries.forEach((s, si) => s.values.forEach((v, i) => {
    const x0 = x(i) - (bw * barSeries.length) / 2 + si * bw;
    svg.append(svgEl('rect', { x: x0, y: Math.min(y(v), y(0)), width: bw - 1, height: Math.abs(y(v) - y(0)), fill: s.color, rx: 1.5 }));
  }));
  for (const s of series.filter((q) => !q.bars)) {
    const d = s.values.map((v, i) => `${i ? 'L' : 'M'}${x(i).toFixed(1)},${y(v).toFixed(1)}`).join(' ');
    svg.append(svgEl('path', { d, fill: 'none', stroke: s.color, 'stroke-width': 2, 'stroke-linejoin': 'round' }));
  }
  // podgląd wartości
  const cursor = svgEl('line', { y1: pad.t, y2: pad.t + h, class: 'cursor', visibility: 'hidden' });
  svg.append(cursor);
  const tip = el('div', { class: 'chart-tip' });
  const wrap = el('div', { class: 'chart-wrap' }, svg, tip,
    series.length > 1 ? el('div', { class: 'chart-legend' }, ...series.map((s) => el('span', {}, el('i', { style: `background:${s.color}` }), s.name))) : null);
  svg.addEventListener('pointermove', (e) => {
    const r = svg.getBoundingClientRect();
    const px = ((e.clientX - r.left) / r.width) * width;
    const i = Math.max(0, Math.min(n - 1, Math.round(((px - pad.l) / (w || 1)) * (n - 1))));
    cursor.setAttribute('x1', x(i));
    cursor.setAttribute('x2', x(i));
    cursor.setAttribute('visibility', 'visible');
    tip.innerHTML = `<b>${labels[i] ?? ''}</b>${series.map((s) => `<br><span style="color:${s.color}">●</span> ${s.name}: ${format(s.values[i] ?? 0)}`).join('')}`;
    tip.style.left = `${Math.min(r.width - 120, Math.max(0, ((x(i) / width) * r.width) + 8))}px`;
    tip.style.display = 'block';
  });
  svg.addEventListener('pointerleave', () => {
    cursor.setAttribute('visibility', 'hidden');
    tip.style.display = 'none';
  });
  return wrap;
}
