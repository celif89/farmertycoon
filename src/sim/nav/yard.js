// Przejście po podwórku / polu w obrębie jednej działki: omijanie budynków, kurników i zagonów.
// Graf widoczności: narożniki (powiększonych) przeszkód + start + cel, A* po odcinkach, które nie
// przecinają żadnej przeszkody. Przeszkody: prostokąty z occupiedRects() i zarezerwowane miejsca działki.
import { dist, segmentHitsRect, inRect, grow } from './geom.js';
import { occupiedRects, plotDef } from '../land.js';

const memo = new Map();
const MEMO_MAX = 4000;

/** Przeszkody na działce: [{ id, kind, rect }]. ignore – id obiektów pominiętych (np. zagon docelowy). */
export function yardObstacles(state, data, plotId, ignore = []) {
  const plot = plotDef(data, plotId);
  const out = [];
  for (const o of occupiedRects(state, data, plotId)) {
    if (ignore.includes(o.id)) continue;
    out.push({ id: o.id, kind: o.kind === 'bed' ? 'bed' : 'building', rect: o.rect });
  }
  (plot?.reserved ?? []).forEach((r, i) => out.push({ id: `res${i}`, kind: 'building', rect: r }));
  return out;
}

/**
 * Ścieżka A→B wewnątrz prostokąta działki bez wchodzenia w przeszkody.
 * pad(kind) – odstęp od przeszkody (zwierzę mniej, ciągnik więcej; zagony mają miedze 1 m).
 * Zwraca listę punktów (z A i B). Gdy przejścia nie ma – prosta A→B (z flagą blocked).
 */
export function planYard(plotRect, obstacles, a, b, pad = () => 0.4) {
  const key = `${plotRect.join(',')}|${obstacles.map((o) => o.rect.join(',')).join(';')}|${a.x.toFixed(2)},${a.z.toFixed(2)}|${b.x.toFixed(2)},${b.z.toFixed(2)}|${pad('bed')}|${pad('building')}`;
  let res = memo.get(key);
  if (!res) {
    res = plan(plotRect, obstacles, a, b, pad);
    if (memo.size > MEMO_MAX) memo.clear();
    memo.set(key, res);
  }
  const out = res.map((p) => ({ ...p }));
  if (res.blocked) out.blocked = true;
  return out;
}

function plan(plotRect, obstacles, a, b, pad) {
  const solid = obstacles.map((o) => grow(o.rect, pad(o.kind)));
  const clear = (p, q) => !solid.some((r) => segmentHitsRect(p, q, r));
  if (clear(a, b)) return [a, b];
  const bound = grow(plotRect, -0.3);
  const nodes = [a, b];
  for (const o of obstacles) {
    const r = grow(o.rect, pad(o.kind) + 0.15);
    for (const p of [{ x: r[0], z: r[1] }, { x: r[2], z: r[1] }, { x: r[2], z: r[3] }, { x: r[0], z: r[3] }]) {
      if (!inRect(p, bound)) continue;
      if (solid.some((s) => inRect(p, s))) continue;
      nodes.push(p);
    }
  }
  // A* z leniwym sprawdzaniem widoczności
  const n = nodes.length;
  const g = new Array(n).fill(Infinity);
  const f = new Array(n).fill(Infinity);
  const prev = new Array(n).fill(-1);
  const closed = new Array(n).fill(false);
  g[0] = 0;
  f[0] = dist(a, b);
  for (let guard = 0; guard < n * 2 + 10; guard++) {
    let cur = -1;
    for (let i = 0; i < n; i++) if (!closed[i] && f[i] < Infinity && (cur < 0 || f[i] < f[cur])) cur = i;
    if (cur < 0) break;
    if (cur === 1) {
      const out = [];
      for (let i = 1; i >= 0; i = prev[i]) out.unshift({ x: nodes[i].x, z: nodes[i].z });
      return out;
    }
    closed[cur] = true;
    for (let j = 0; j < n; j++) {
      if (closed[j] || j === cur) continue;
      const ng = g[cur] + dist(nodes[cur], nodes[j]);
      if (ng >= g[j]) continue;
      if (!clear(nodes[cur], nodes[j])) continue;
      g[j] = ng;
      f[j] = ng + dist(nodes[j], b);
      prev[j] = cur;
    }
  }
  const out = [{ ...a }, { ...b }];
  out.blocked = true;
  return out;
}
