// Punkty „zagrody”: drzwi budynku, wybieg z bramą, żłób, poidło, miejsca w środku, bramy działek,
// miejsce postoju ciągnika i wjazd na zagon. Wszystko liczone z danych (buildings.json, map.json),
// więc symulacja, widok i testy widzą te same punkty. Lokalnie drzwi są od strony +Z budynku.
import { rotatePoint, rotateRect, plotDef } from '../land.js';
import { yardObstacles } from './yard.js';
import { inRect, grow } from './geom.js';

export function buildingLevel(data, b) {
  return data.buildings[b.type].levels[Math.min(b.level, data.buildings[b.type].levels.length) - 1];
}

const local = (b) => (lx, lz) => {
  const [dx, dz] = rotatePoint(lx, lz, b.rot);
  return { x: b.x + dx, z: b.z + dz };
};

/** Mały, deterministyczny „rozrzut” dla numeru zwierzęcia (bez losowania). */
function spread(i, n) {
  // ciąg „R2” – punkty równo rozłożone w kwadracie 0..1 × 0..1
  const frac = (v) => v - Math.floor(v);
  void n;
  return { u: frac(0.5 + i * 0.7548777), v: frac(0.5 + i * 0.5698403) };
}

/**
 * Zagroda budynku ze zwierzętami (obora, chlewik): pozycje w świecie.
 * pen – wybieg (prostokąt w świecie), penLocal – lokalnie; gate – środek bramy w płocie wybiegu.
 */
export function shedSite(data, b) {
  const def = buildingLevel(data, b);
  const { w, d } = def.body;
  const fp = def.footprint;
  const L = local(b);
  const pen = [fp[0] + 0.4, d / 2 + 0.3, fp[2] - 0.4, fp[3] - 0.4];
  const gateWidth = 2;
  return {
    id: b.id,
    building: b,
    body: def.body,
    penLocal: pen,
    pen: rotateRect(pen, b.x, b.z, b.rot),
    footprint: rotateRect(fp, b.x, b.z, b.rot),
    inside: (i = 0, n = 1) => {
      const s = spread(i, n);
      return L((s.u - 0.5) * (w - 1.6), -d / 2 + 0.8 + s.v * (d - 2.2));
    },
    doorIn: L(0, d / 2 - 0.5),
    door: L(0, d / 2),
    doorOut: L(0, d / 2 + 0.9),
    gateIn: L(0, pen[3] - 0.9),
    gate: L(0, pen[3]),
    gateOut: L(0, pen[3] + 1.0),
    gateWidth,
    trough: L(pen[0] + 1.4, pen[1] + 0.7),
    water: L(pen[2] - 1.2, pen[1] + 0.8),
    /** Miejsce zwierzęcia na wybiegu (stałe dla numeru – tu startuje i kończy przejście). */
    penSpot: (i = 0, n = 1) => {
      const s = spread(i + 3, n);
      const x0 = pen[0] + 0.9;
      const x1 = pen[2] - 0.9;
      const z0 = pen[1] + 1.8;
      const z1 = pen[3] - 1.6;
      return L(x0 + s.u * (x1 - x0), z0 + s.v * Math.max(0, z1 - z0));
    },
    /** Płot wybiegu: odcinki w świecie; w środku boku od strony bramy – przerwa na bramę. */
    fence: () => {
      const c = [[pen[0], pen[1]], [pen[2], pen[1]], [pen[2], pen[3]], [pen[0], pen[3]]].map(([x, z]) => L(x, z));
      const g0 = L(-gateWidth / 2, pen[3]);
      const g1 = L(gateWidth / 2, pen[3]);
      const out = [[c[1], c[2]], [c[3], c[0]], [c[2], g1], [g0, c[3]]];
      // bok przy budynku: płot tylko po bokach ściany (ściana z drzwiami jest „płotem” sama)
      if (pen[0] < -w / 2 - 0.05) out.push([c[0], L(-w / 2, pen[1])]);
      if (pen[2] > w / 2 + 0.05) out.push([L(w / 2, pen[1]), c[1]]);
      return out;
    },
    /** Ściany budynku jako odcinki – z przerwą na drzwi (do testów: zwierzę wchodzi tylko drzwiami). */
    walls: (doorWidth = 1.6) => {
      const c = [[-w / 2, -d / 2], [w / 2, -d / 2], [w / 2, d / 2], [-w / 2, d / 2]].map(([x, z]) => L(x, z));
      return [[c[0], c[1]], [c[1], c[2]], [c[3], c[0]], [c[2], L(doorWidth / 2, d / 2)], [L(-doorWidth / 2, d / 2), c[3]]];
    },
  };
}

// ---------- działki ----------
/** Strona działki, po której jest brama, i kierunek „do środka”. */
export function gateSide(plot) {
  const [x0, z0, x1, z1] = plot.rect;
  const g = plot.gate;
  const d = [[Math.abs(g.z - z0), 0, 1], [Math.abs(g.z - z1), 0, -1], [Math.abs(g.x - x0), 1, 0], [Math.abs(g.x - x1), -1, 0]].sort((a, b) => a[0] - b[0])[0];
  return { ix: d[1], iz: d[2] };
}

/** Brama działki: punkt na płocie, punkt w środku (podwórko) i węzeł drogi przed bramą. */
export function plotGate(data, plotId) {
  const plot = plotDef(data, plotId);
  const { ix, iz } = gateSide(plot);
  const g = { x: plot.gate.x, z: plot.gate.z };
  return {
    at: g,
    inside: { x: g.x + ix * 1.2, z: g.z + iz * 1.2 },
    deep: { x: g.x + ix * 3, z: g.z + iz * 3 },
    road: plot.gate.road ?? null,
    width: plot.gate.width ?? 3,
    inward: { x: ix, z: iz },
  };
}

/** Płot działki jako odcinki (z przerwą na bramę) – do testów i rysowania. */
export function plotFence(data, plotId) {
  const plot = plotDef(data, plotId);
  const [x0, z0, x1, z1] = plot.rect;
  const g = plot.gate;
  const hw = (g.width ?? 3) / 2;
  const sides = [
    [{ x: x0, z: z0 }, { x: x1, z: z0 }],
    [{ x: x1, z: z0 }, { x: x1, z: z1 }],
    [{ x: x1, z: z1 }, { x: x0, z: z1 }],
    [{ x: x0, z: z1 }, { x: x0, z: z0 }],
  ];
  const out = [];
  for (const [a, b] of sides) {
    const horizontal = a.z === b.z;
    const onSide = horizontal ? Math.abs(g.z - a.z) < 0.01 : Math.abs(g.x - a.x) < 0.01;
    if (!onSide) {
      out.push([a, b]);
      continue;
    }
    // przerwa w miejscu bramy
    if (horizontal) {
      const lo = Math.min(a.x, b.x);
      const hi = Math.max(a.x, b.x);
      out.push([{ x: lo, z: a.z }, { x: g.x - hw, z: a.z }], [{ x: g.x + hw, z: a.z }, { x: hi, z: a.z }]);
    } else {
      const lo = Math.min(a.z, b.z);
      const hi = Math.max(a.z, b.z);
      out.push([{ x: a.x, z: lo }, { x: a.x, z: g.z - hw }], [{ x: a.x, z: g.z + hw }, { x: a.x, z: hi }]);
    }
  }
  return out;
}

/** Wolne miejsce na podwórku blisko bramy (do środka działki) – np. postój ciągnika. */
export function freeSpotNearGate(state, data, plotId, clearance = 1.6, prefer = { x: 4.5, along: 4 }) {
  const plot = plotDef(data, plotId);
  const g = plotGate(data, plotId);
  const obstacles = yardObstacles(state, data, plotId).map((o) => grow(o.rect, clearance));
  const bound = grow(plot.rect, -clearance - 0.3);
  const ix = g.inward.x;
  const iz = g.inward.z;
  // wzdłuż płotu (prostopadle do kierunku „do środka”)
  const ax = iz !== 0 ? 1 : 0;
  const az = ix !== 0 ? 1 : 0;
  // kandydaci: pasy coraz głębiej od bramy, wzdłuż płotu; najlepszy – blisko preferowanego miejsca
  const cand = [];
  const [x0, z0, x1, z1] = plot.rect;
  const span = ax ? x1 - x0 : z1 - z0;
  for (let depth = 3; depth <= 24; depth += 1.5) {
    for (let side = -span; side <= span; side += 1.5) {
      const p = { x: g.at.x + ix * depth + ax * side, z: g.at.z + iz * depth + az * side };
      cand.push({ p, cost: Math.abs(side - prefer.x) + Math.abs(depth - prefer.along) * 0.7 });
    }
  }
  cand.sort((a, b) => a.cost - b.cost);
  for (const { p } of cand) if (inRect(p, bound) && !obstacles.some((r) => inRect(p, r))) return p;
  return g.deep;
}

/** Miejsce postoju ciągnika gospodarstwa: na działce domowej, niedaleko bramy. */
export function parkSpot(state, data, farm) {
  const p = freeSpotNearGate(state, data, farm.plotId, 1.8);
  return { plotId: farm.plotId, x: p.x, z: p.z };
}

/** Rozstaw rzędów przy pracy na zagonie i na łące (metry). */
export const WORK_ROW = { bed: 1.6, meadow: 4 };

/** Prostokąt pracy: zagon (wnętrze) albo łąka (cała działka bez brzegu). */
export function workArea(data, owner, task) {
  if (task.bedId) {
    const b = owner?.beds?.find((x) => x.id === task.bedId);
    return b ? { plotId: b.plotId, rect: [b.x - 3.2, b.z - 3.2, b.x + 3.2, b.z + 3.2], gap: WORK_ROW.bed, bedId: b.id } : null;
  }
  if (task.plotId && data.map.plots[task.plotId]) {
    const r = data.map.plots[task.plotId].rect;
    return { plotId: task.plotId, rect: [r[0] + 2, r[1] + 2, r[2] - 2, r[3] - 2], gap: WORK_ROW.meadow, bedId: null };
  }
  return null;
}

/** Ścieżka pracy „wężykiem” (rzędy tam i z powrotem) – lista punktów. */
export function serpentinePath(area) {
  const [x0, z0, x1, z1] = area.rect;
  const rows = Math.max(1, Math.round((z1 - z0) / area.gap) + 1);
  const out = [];
  for (let r = 0; r < rows; r++) {
    const z = z0 + (rows > 1 ? (r * (z1 - z0)) / (rows - 1) : (z1 - z0) / 2);
    if (r % 2 === 0) out.push({ x: x0, z }, { x: x1, z });
    else out.push({ x: x1, z }, { x: x0, z });
  }
  return out;
}

/** Miejsce zwierzęcia na łące (stałe dla numeru), z dala od płotu. */
export function meadowSpot(data, plotId, i = 0, n = 1) {
  const r = data.map.plots[plotId].rect;
  const g = plotGate(data, plotId);
  const s = spread(i + 7, n);
  // bliżej bramy – krowy nie rozchodzą się po całej działce, tylko pasą się stadem
  const w = Math.min(14, r[2] - r[0] - 4);
  const h = Math.min(12, r[3] - r[1] - 4);
  const cx = Math.max(r[0] + 2 + w / 2, Math.min(r[2] - 2 - w / 2, g.at.x + g.inward.x * (h / 2 + 3)));
  const cz = Math.max(r[1] + 2 + h / 2, Math.min(r[3] - 2 - h / 2, g.at.z + g.inward.z * (h / 2 + 3)));
  return { x: cx + (s.u - 0.5) * w, z: cz + (s.v - 0.5) * h };
}
