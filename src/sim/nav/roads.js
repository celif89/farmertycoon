// Sieć dróg z map.json (graf): najkrótsza droga między węzłami, łańcuchy do rysowania, odległość od drogi.
import { dist, distToSegment } from './geom.js';

const cache = new WeakMap();

/** Graf dróg (liczony raz na zestaw danych). */
export function roadGraph(data) {
  const roads = data.map.roads;
  let g = cache.get(roads);
  if (g) return g;
  const nodes = new Map(Object.entries(roads.nodes).map(([id, [x, z]]) => [id, { id, x, z }]));
  const adj = new Map([...nodes.keys()].map((id) => [id, []]));
  const edges = roads.edges.map(([a, b, kind]) => {
    const len = dist(nodes.get(a), nodes.get(b));
    adj.get(a).push({ to: b, len, kind });
    adj.get(b).push({ to: a, len, kind });
    return { a, b, kind, len };
  });
  g = { nodes, adj, edges, town: roads.town, west: roads.west };
  cache.set(roads, g);
  return g;
}

/** Najkrótsza droga (Dijkstra) – lista id węzłów albo null, gdy nie ma połączenia. */
export function roadPath(data, from, to) {
  const g = roadGraph(data);
  if (!g.nodes.has(from) || !g.nodes.has(to)) return null;
  if (from === to) return [from];
  const d = new Map([[from, 0]]);
  const prev = new Map();
  const open = new Set([from]);
  const done = new Set();
  while (open.size) {
    let cur = null;
    for (const id of open) if (cur === null || d.get(id) < d.get(cur)) cur = id;
    open.delete(cur);
    if (cur === to) break;
    done.add(cur);
    for (const e of g.adj.get(cur)) {
      if (done.has(e.to)) continue;
      const nd = d.get(cur) + e.len;
      if (nd < (d.get(e.to) ?? Infinity)) {
        d.set(e.to, nd);
        prev.set(e.to, cur);
        open.add(e.to);
      }
    }
  }
  if (!prev.has(to)) return null;
  const out = [to];
  while (out[0] !== from) out.unshift(prev.get(out[0]));
  return out;
}

export function nodePoint(data, id) {
  const n = roadGraph(data).nodes.get(id);
  return n ? { x: n.x, z: n.z } : null;
}

/**
 * Łańcuchy dróg do rysowania: ciągi węzłów między skrzyżowaniami/końcami (stopień ≠ 2), jednego rodzaju.
 * Zwraca [{ kind, pts: [{x,z}] }].
 */
export function roadChains(data) {
  const g = roadGraph(data);
  const used = new Set();
  const key = (a, b) => (a < b ? `${a}|${b}` : `${b}|${a}`);
  const degree = (id) => g.adj.get(id).length;
  const out = [];
  for (const e of g.edges) {
    if (used.has(key(e.a, e.b))) continue;
    // idziemy w obie strony, dopóki węzeł ma stopień 2 i ten sam rodzaj drogi
    const chain = [e.a, e.b];
    used.add(key(e.a, e.b));
    for (const dir of [1, -1]) {
      for (let guard = 0; guard < 500; guard++) {
        const end = dir === 1 ? chain.at(-1) : chain[0];
        const before = dir === 1 ? chain.at(-2) : chain[1];
        if (degree(end) !== 2) break;
        const next = g.adj.get(end).find((x) => x.to !== before);
        if (!next || next.kind !== e.kind || used.has(key(end, next.to))) break;
        used.add(key(end, next.to));
        if (dir === 1) chain.push(next.to);
        else chain.unshift(next.to);
      }
    }
    out.push({ kind: e.kind, ids: chain, pts: chain.map((id) => ({ x: g.nodes.get(id).x, z: g.nodes.get(id).z })) });
  }
  return out;
}

/** Odległość punktu od osi najbliższej drogi (w metrach) i jej rodzaj. */
export function nearestRoad(data, p) {
  const g = roadGraph(data);
  let best = Infinity;
  let kind = null;
  for (const e of g.edges) {
    const d = distToSegment(p, g.nodes.get(e.a), g.nodes.get(e.b));
    if (d < best) {
      best = d;
      kind = e.kind;
    }
  }
  return { dist: best, kind };
}

/** Szerokość drogi danego rodzaju (z danych). */
export function roadWidth(data, kind) {
  return data.map.roads.width?.[kind] ?? (kind === 'main' ? 3.4 : 2.5);
}
