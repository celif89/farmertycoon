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

/** Duży wykres ceny (14 dni + dziś + prognoza) na płótnie – okno targu i tabela handlu. */
export function drawPriceChart(canvas, history, today, forecast) {
  const dpr = Math.min(2, window.devicePixelRatio || 1);
  const W = canvas.clientWidth || 400;
  const H = 130;
  canvas.width = W * dpr;
  canvas.height = H * dpr;
  const ctx = canvas.getContext('2d');
  ctx.scale(dpr, dpr);
  ctx.clearRect(0, 0, W, H);
  const pts = [...history.map((h) => ({ day: h.day, price: h.price, sold: h.sold })), { day: today.day, price: today.price, today: true }];
  if (forecast) pts.push({ day: forecast.day, price: forecast.price, forecast: true });
  const prices = pts.map((p) => p.price);
  const min = Math.min(...prices) * 0.9;
  const max = Math.max(...prices) * 1.08;
  const pad = { l: 38, r: 10, t: 10, b: 22 };
  const d0 = pts[0].day;
  const d1 = Math.max(pts.at(-1).day, d0 + 1);
  const X = (d) => pad.l + ((d - d0) / (d1 - d0)) * (W - pad.l - pad.r);
  const Y = (p) => pad.t + (1 - (p - min) / (max - min || 1)) * (H - pad.t - pad.b);
  ctx.strokeStyle = '#e4d2ae';
  ctx.fillStyle = '#7a5e48';
  ctx.font = '11px Nunito, sans-serif';
  ctx.lineWidth = 1;
  for (let i = 0; i <= 3; i++) {
    const p = min + ((max - min) * i) / 3;
    ctx.beginPath();
    ctx.moveTo(pad.l, Y(p));
    ctx.lineTo(W - pad.r, Y(p));
    ctx.stroke();
    ctx.fillText(p.toFixed(2), 4, Y(p) + 4);
  }
  // słupki: dni targowe (sprzedane jajka)
  for (const p of pts) {
    if (p.sold) {
      ctx.fillStyle = 'rgba(106,168,78,0.25)';
      ctx.fillRect(X(p.day) - 5, H - pad.b - 14, 10, 14);
    }
  }
  const real = pts.filter((p) => !p.forecast);
  ctx.strokeStyle = '#a0602e';
  ctx.lineWidth = 2.5;
  ctx.beginPath();
  real.forEach((p, i) => (i ? ctx.lineTo(X(p.day), Y(p.price)) : ctx.moveTo(X(p.day), Y(p.price))));
  ctx.stroke();
  if (forecast) {
    ctx.setLineDash([5, 4]);
    ctx.strokeStyle = '#5b88b5';
    ctx.beginPath();
    ctx.moveTo(X(today.day), Y(today.price));
    ctx.lineTo(X(forecast.day), Y(forecast.price));
    ctx.stroke();
    ctx.setLineDash([]);
  }
  for (const p of pts) {
    ctx.fillStyle = p.forecast ? '#5b88b5' : p.today ? '#c0573f' : '#a0602e';
    ctx.beginPath();
    ctx.arc(X(p.day), Y(p.price), p.today || p.forecast ? 4.5 : 3, 0, Math.PI * 2);
    ctx.fill();
  }
  ctx.fillStyle = '#7a5e48';
  ctx.fillText(`dzień ${d0}`, pad.l, H - 6);
  ctx.textAlign = 'right';
  ctx.fillText(forecast ? `prognoza: dzień ${forecast.day}` : `dziś: dzień ${today.day}`, W - pad.r, H - 6);
  ctx.textAlign = 'left';
}

/** Miniwykres (SVG) do wiersza tabeli: linia cen, ostatni punkt zaznaczony. */
export function sparkline(values, { width = 64, height = 18, color = '#a0602e' } = {}) {
  const svg = svgEl('svg', { width, height, viewBox: `0 0 ${width} ${height}`, class: 'sparkline' });
  const v = values.filter((x) => Number.isFinite(x));
  if (v.length < 2) return svg;
  const min = Math.min(...v);
  const max = Math.max(...v);
  const X = (i) => 1 + (i / (v.length - 1)) * (width - 4);
  const Y = (p) => height - 2 - ((p - min) / (max - min || 1)) * (height - 4);
  svg.append(svgEl('polyline', { points: v.map((p, i) => `${X(i).toFixed(1)},${Y(p).toFixed(1)}`).join(' '), fill: 'none', stroke: color, 'stroke-width': 1.6, 'stroke-linejoin': 'round' }));
  svg.append(svgEl('circle', { cx: X(v.length - 1), cy: Y(v.at(-1)), r: 2.2, fill: '#c0573f' }));
  return svg;
}
