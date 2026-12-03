// Maszyny: ciągnik (stary albo nowy), narzędzia, paliwo, zużycie, awarie i naprawy u mechanika.
// Kombajn można wynająć od sąsiada na żniwa (usługa za opłatą za zagon).
import { random } from '../rng.js';
import { param } from '../params.js';

export function createMachinesState() {
  return { tractor: null, tools: {}, combineRental: null };
}

export function hasTractor(farm) {
  return Boolean(farm.machines?.tractor);
}

export function hasTool(farm, tool) {
  return Boolean(farm.machines?.tools?.[tool]);
}

export function tractorReady(state, farm) {
  const t = farm.machines?.tractor;
  return Boolean(t) && !(t.brokenUntil > state.time.minute);
}

export function tractorDef(data, farm) {
  const t = farm.machines?.tractor;
  return t ? data.machines.tractors[t.model] : null;
}

/** Paliwo potrzebne na pracę (z umiejętnością „Oszczędny traktorzysta”). */
export function fuelNeed(data, farm, base) {
  return Math.round(param(data, farm, 'fuelUse', base) * 10) / 10;
}

/** Czy ciągnik zepsuje się przy tej pracy. Zużycie zawsze. */
export function rollBreakdown(state, data, farm) {
  const t = farm.machines.tractor;
  const def = data.machines.tractors[t.model];
  const chance = param(data, farm, 'breakChance', def.breakChance * (1.5 - t.condition));
  t.condition = Math.max(0.1, Math.round((t.condition - def.wear) * 1000) / 1000);
  t.hours = (t.hours ?? 0) + 1;
  if (random(state) < chance) {
    t.broken = true;
    t.brokenUntil = Number.MAX_SAFE_INTEGER;
    return true;
  }
  return false;
}

/** Wartość maszyn do rankingu (część ceny zakupu). */
export function machinesValue(data, farm) {
  const m = farm.machines;
  if (!m) return 0;
  let v = 0;
  if (m.tractor) {
    const def = data.machines.tractors[m.tractor.model];
    v += def.price * def.value * (0.5 + 0.5 * m.tractor.condition);
  }
  for (const [id, owned] of Object.entries(m.tools ?? {})) if (owned) v += (data.machines.tools[id]?.price ?? 0) * 0.6;
  return v;
}
