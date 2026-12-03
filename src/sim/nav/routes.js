// Trasy złożone: podwórko → brama działki → drogi → brama innej działki → podwórko / zagon.
// Ten sam planista dla zwierząt (krowy na łąkę) i pojazdów (ciągnik, wóz ze zlewni, busik).
// Punkt trasy: { plotId, x, z } (na działce) albo { node } (węzeł drogi, np. koniec mapy).
import { plotDef } from '../land.js';
import { roadPath, nodePoint, roadGraph } from './roads.js';
import { planYard, yardObstacles } from './yard.js';
import { plotGate } from './sites.js';
import { smoothCorners, dedupe, measure, inRect, grow } from './geom.js';

/** Profile ruchu: odstęp od przeszkód i promień łuków (dane w map.json → roads.profiles). */
export function profile(data, mode) {
  const p = data.map.roads.profiles?.[mode] ?? {};
  return {
    padBuilding: p.padBuilding ?? (mode === 'vehicle' ? 1.2 : 0.45),
    padBed: p.padBed ?? (mode === 'vehicle' ? 0.3 : 0.3),
    roadRadius: p.roadRadius ?? (mode === 'vehicle' ? data.map.roads.curveRadius ?? 3 : 1.5),
    yardRadius: p.yardRadius ?? 0.6,
    turnSlow: p.turnSlow ?? (mode === 'vehicle' ? 0.8 : 0.2),
  };
}

function yardLeg(state, data, plotId, a, b, prof, ignore) {
  const plot = plotDef(data, plotId);
  // przeszkoda, w której stoi start albo cel (np. zagon pod ciągnikiem), nie blokuje wyjazdu
  const obstacles = yardObstacles(state, data, plotId, ignore).filter((o) => {
    const r = grow(o.rect, o.kind === 'bed' ? prof.padBed : prof.padBuilding);
    return !inRect(a, r) && !inRect(b, r);
  });
  const pts = planYard(plot.rect, obstacles, a, b, (kind) => (kind === 'bed' ? prof.padBed : prof.padBuilding));
  return { pts, blocked: Boolean(pts.blocked) };
}

/**
 * Trasa z punktu do punktu. opts: mode 'animal' | 'vehicle', ignore – id obiektów, w które wolno wejść
 * (np. zagon docelowy). Zwraca { pts, legs: [{ kind: 'yard'|'road', plotId?, pts }], blocked }.
 */
export function planRoute(state, data, fromIn, toIn, { mode = 'vehicle', ignore = [] } = {}) {
  const prof = profile(data, mode);
  const from = locate(data, fromIn);
  const to = locate(data, toIn);
  const legs = [];
  let blocked = false;
  const sameYard = from.plotId && to.plotId && from.plotId === to.plotId;
  if (sameYard) {
    const y = yardLeg(state, data, from.plotId, from, to, prof, ignore);
    legs.push({ kind: 'yard', plotId: from.plotId, pts: y.pts });
    blocked = y.blocked;
  } else {
    let startNode = from.node ?? null;
    let endNode = to.node ?? null;
    const road = [];
    if (from.plotId) {
      const g = plotGate(data, from.plotId);
      const y = yardLeg(state, data, from.plotId, from, g.inside, prof, ignore);
      blocked ||= y.blocked;
      legs.push({ kind: 'yard', plotId: from.plotId, pts: y.pts });
      road.push(g.inside, g.at);
      startNode = g.road;
    } else {
      if (from.free) road.push({ x: from.x, z: from.z });
      road.push(nodePoint(data, startNode));
    }
    const ids = roadPath(data, startNode, endNode ?? (to.plotId ? plotGate(data, to.plotId).road : null)) ?? [];
    if (!ids.length) blocked = true;
    for (const id of ids) road.push(nodePoint(data, id));
    let endYard = null;
    if (to.plotId) {
      const g = plotGate(data, to.plotId);
      road.push(g.at, g.inside);
      const y = yardLeg(state, data, to.plotId, g.inside, to, prof, ignore);
      blocked ||= y.blocked;
      endYard = { kind: 'yard', plotId: to.plotId, pts: y.pts };
    }
    if (to.free) road.push({ x: to.x, z: to.z });
    legs.push({ kind: 'road', pts: dedupe(road) });
    if (endYard) legs.push(endYard);
  }
  // łuki: na drogach szerokie, na podwórku małe (żeby nie ścinać rogów budynków)
  const pts = [];
  for (const leg of legs) {
    const sm = smoothCorners(leg.pts, leg.kind === 'road' ? prof.roadRadius : prof.yardRadius);
    leg.smooth = sm;
    for (const p of sm) if (!pts.length || Math.hypot(pts.at(-1).x - p.x, pts.at(-1).z - p.z) > 0.02) pts.push(p);
  }
  return { pts, legs, blocked, turnSlow: prof.turnSlow };
}

/** Trasa + pomiar (długość, „koszt” z zakrętami). */
export function measuredRoute(state, data, from, to, opts) {
  const r = planRoute(state, data, from, to, opts);
  return { ...r, m: measure(r.pts, { turnSlow: r.turnSlow }) };
}

/** Czas przejazdu w minutach gry dla trasy przy prędkości speed (m/min). */
export function routeMinutes(m, speed) {
  return m.totalCost / Math.max(0.01, speed);
}

/** Punkt bez działki i bez węzła (np. ciągnik zatrzymany na drodze): przypisz działkę albo najbliższy węzeł. */
export function locate(data, p) {
  if (p.plotId || p.node) return p;
  for (const [id, plot] of Object.entries(data.map.plots)) if (inRect(p, plot.rect)) return { ...p, plotId: id };
  let best = null;
  let bd = Infinity;
  for (const n of roadGraph(data).nodes.values()) {
    const d = Math.hypot(n.x - p.x, n.z - p.z);
    if (d < bd) {
      bd = d;
      best = n.id;
    }
  }
  return { ...p, node: best, free: true };
}
