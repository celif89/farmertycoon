// Trasy zwierząt między „miejscami”: inside (budynek) → pen (wybieg) → meadow (łąka).
// Jeden kod dla każdego gatunku: punkty przejścia (drzwi, brama wybiegu, brama działki, drogi)
// biorą się z budynku i z mapy, a gatunek mówi tylko, dokąd w ogóle chodzi (livestock.json → movement.places).
import { shedSite, meadowSpot } from './sites.js';
import { planRoute } from './routes.js';
import { measure } from './geom.js';

export const PLACE_ORDER = ['inside', 'pen', 'meadow'];

/** Numer zwierzęcia w budynku (do stałych miejsc w środku / na wybiegu / na łące). */
export function slotOf(farm, a) {
  const same = (farm.livestock ?? []).filter((x) => x.buildingId === a.buildingId);
  return { i: Math.max(0, same.indexOf(a)), n: Math.max(1, same.length) };
}

/** Punkt „spoczynku” zwierzęcia w danym miejscu. */
export function placePoint(data, site, place, slot, meadowPlotId) {
  if (place === 'inside') return site.inside(slot.i, slot.n);
  if (place === 'pen') return site.penSpot(slot.i, slot.n);
  if (place === 'meadow' && meadowPlotId) return meadowSpot(data, meadowPlotId, slot.i, slot.n);
  return site.inside(slot.i, slot.n);
}

/**
 * Trasa w kierunku „na zewnątrz” (inside → pen → meadow). Zwraca listę punktów.
 * Na łąkę: przez drzwi, w poprzek wybiegu do bramy, po podwórku do bramy działki, drogą do łąki.
 */
function outward(state, data, b, site, from, to, slot, meadowPlotId) {
  const pts = [];
  if (from === 'inside') pts.push(site.inside(slot.i, slot.n), site.doorIn, site.doorOut);
  if (from === 'pen') pts.push(site.penSpot(slot.i, slot.n));
  if (to === 'pen') {
    pts.push(site.penSpot(slot.i, slot.n));
    return { pts, blocked: false };
  }
  // na łąkę
  pts.push(site.gateIn, site.gateOut);
  const spot = meadowSpot(data, meadowPlotId, slot.i, slot.n);
  const r = planRoute(state, data, { plotId: b.plotId, ...site.gateOut }, { plotId: meadowPlotId, ...spot }, { mode: 'animal' });
  pts.push(...r.pts.slice(1));
  return { pts, blocked: r.blocked };
}

/**
 * Trasa zwierzęcia z miejsca do miejsca (dowolny kierunek) wraz z pomiarem.
 * Zwraca { pts, m, blocked } albo null, gdy zwierzę nie ma budynku.
 */
export function animalRoute(state, data, farm, a, from, to, meadowPlotId = null, slotIn = null) {
  const b = (farm.buildings ?? []).find((x) => x.id === a.buildingId);
  if (!b || from === to) return null;
  const site = shedSite(data, b);
  const slot = slotIn ?? slotOf(farm, a);
  const fi = PLACE_ORDER.indexOf(from);
  const ti = PLACE_ORDER.indexOf(to);
  let r;
  if (fi < ti) r = outward(state, data, b, site, from, to, slot, meadowPlotId);
  else {
    r = outward(state, data, b, site, to, from, slot, meadowPlotId);
    r.pts = [...r.pts].reverse();
  }
  return { pts: r.pts, blocked: r.blocked, m: measure(r.pts, { turnSlow: data.map.roads.profiles?.animal?.turnSlow ?? 0.2 }) };
}
