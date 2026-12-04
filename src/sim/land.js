// Działki: własność, ceny, zakup, licytacje u sołtysa i stawianie budynków na siatce.
// Budynek = definicja w buildings.json z prostokątem zajmowanego terenu (footprint)
// względem środka budynku; obrót co 90°. W etapie 4 dojdą obora i pola – ta sama logika.
import { random, randomInt, pick } from './rng.js';
import { dayOf, dayStartMinute } from './time.js';

export function createLandState() {
  return { owners: {}, auction: null, nextAuctionDay: 0 };
}

export function plotDef(data, plotId) {
  return data.map.plots[plotId] ?? null;
}

export function plotArea(data, plotId) {
  const [x0, z0, x1, z1] = plotDef(data, plotId).rect;
  return (x1 - x0) * (z1 - z0);
}

/** Cena działki: powierzchnia × stawka × teren × (przy drodze). */
export function plotPrice(data, plotId) {
  const p = plotDef(data, plotId);
  const l = data.balance.land;
  const v = plotArea(data, plotId) * l.pricePerM2 * (l.terrainFactor[p.terrain] ?? 1) * (p.roadside ? l.roadsideFactor : 1);
  return Math.round(v / 5) * 5;
}

export function plotOwner(state, plotId) {
  return state.land.owners[plotId] ?? null;
}

export function farmPlots(state, farm) {
  return Object.entries(state.land.owners).filter(([, f]) => f === farm.id).map(([p]) => p);
}

export function plotsForSale(state, data) {
  return Object.keys(data.map.plots).filter((id) => !plotOwner(state, id) && !data.map.plots[id].home);
}

// ---------- geometria ----------
/** Obrót punktu (dx, dz) o rot × 90° – tak samo jak obrót modelu w widoku (rotation.y). */
export function rotatePoint(dx, dz, rot) {
  switch (((rot % 4) + 4) % 4) {
    case 1: return [dz, -dx];
    case 2: return [-dx, -dz];
    case 3: return [-dz, dx];
    default: return [dx, dz];
  }
}

/** Prostokąt lokalny [x0, z0, x1, z1] → świat po obrocie i przesunięciu. */
export function rotateRect(rect, x, z, rot) {
  const pts = [[rect[0], rect[1]], [rect[2], rect[1]], [rect[0], rect[3]], [rect[2], rect[3]]].map(([a, b]) => rotatePoint(a, b, rot));
  const xs = pts.map((p) => p[0] + x);
  const zs = pts.map((p) => p[1] + z);
  return [Math.min(...xs), Math.min(...zs), Math.max(...xs), Math.max(...zs)];
}

export function coopFootprint(data, level, x, z, rot) {
  return rotateRect(data.buildings.coop.levels[level - 1].footprint, x, z, rot);
}

/** Prostokąt zajmowany przez dowolny obiekt na siatce: kurnik, budynek etapu 4 albo zagon. */
export function kindFootprint(data, kind, level, x, z, rot) {
  if (kind === 'bed') return rotateRect(data.buildings.bed.footprint, x, z, rot);
  if (kind === 'tree') return rotateRect(data.buildings.tree.footprint, x, z, rot);
  if (kind === 'gardenBed') return rotateRect(data.buildings.gardenBed.footprint, x, z, rot);
  const def = data.buildings[kind];
  return rotateRect(def.levels[Math.min(level, def.levels.length) - 1].footprint, x, z, rot);
}

/** Wszystkie zajęte prostokąty na działce (kurniki, budynki, zagony wszystkich gospodarstw). */
export function occupiedRects(state, data, plotId, ignoreId = null) {
  const out = [];
  for (const f of state.farms) {
    for (const c of f.coops) if (c.plotId === plotId && c.id !== ignoreId) out.push({ id: c.id, kind: 'coop', rect: coopFootprint(data, c.level, c.x, c.z, c.rot) });
    for (const b of f.buildings ?? []) if (b.plotId === plotId && b.id !== ignoreId) out.push({ id: b.id, kind: 'building', rect: kindFootprint(data, b.type, b.level, b.x, b.z, b.rot) });
    for (const b of f.beds ?? []) if (b.plotId === plotId && b.id !== ignoreId && !b.cover) out.push({ id: b.id, kind: 'bed', rect: kindFootprint(data, b.garden ? 'gardenBed' : 'bed', 1, b.x, b.z, 0) });
    for (const t of f.trees ?? []) if (t.plotId === plotId && t.id !== ignoreId) out.push({ id: t.id, kind: 'tree', rect: kindFootprint(data, 'tree', 1, t.x, t.z, 0) });
    // cechy działki ze świata (staw, łąka kwietna, ruina stodoły) zajmują miejsce
    for (const ft of f.features ?? []) if (ft.plotId === plotId && ft.rect && ft.id !== ignoreId) out.push({ id: ft.id, kind: 'feature', rect: ft.rect });
  }
  return out;
}

const overlap = (a, b) => a[0] < b[2] && a[2] > b[0] && a[1] < b[3] && a[3] > b[1];

/**
 * Czy można postawić (albo rozbudować) obiekt w danym miejscu: kurnik (kind 'coop'), budynek etapu 4
 * ('cowshed', 'pigsty', 'barn', 'granary', 'cellar') albo zagon ('bed'). Zwraca { ok, reason, rect }.
 */
export function canPlace(state, data, farm, { plotId, x, z, rot = 0, level = 1, ignoreCoopId = null, ignoreId = null, kind = 'coop' }) {
  const plot = plotDef(data, plotId);
  if (!plot) return { ok: false, reason: 'badSlot' };
  if (plotOwner(state, plotId) !== farm.id) return { ok: false, reason: 'notYourPlot' };
  if (![x, z, rot].every(Number.isFinite)) return { ok: false, reason: 'badSlot' };
  const rect = kind === 'coop' ? coopFootprint(data, level, x, z, rot) : kindFootprint(data, kind, level, x, z, rot);
  const [px0, pz0, px1, pz1] = plot.rect;
  const m = 0.5;
  if (rect[0] < px0 + m || rect[1] < pz0 + m || rect[2] > px1 - m || rect[3] > pz1 - m) return { ok: false, reason: 'outsidePlot', rect };
  for (const r of plot.reserved ?? []) {
    // ogródek przy domu (zarezerwowany prostokąt z punktem plot.garden) jest miejscem na grządki
    if (kind === 'gardenBed' && plot.garden && plot.garden.x >= r[0] && plot.garden.x <= r[2] && plot.garden.z >= r[1] && plot.garden.z <= r[3]) continue;
    if (overlap(rect, r)) return { ok: false, reason: 'noSpace', rect };
  }
  for (const o of occupiedRects(state, data, plotId, ignoreId ?? ignoreCoopId)) if (overlap(rect, o.rect)) return { ok: false, reason: 'noSpace', rect };
  return { ok: true, rect };
}

/**
 * Wolne miejsce na grządkę 2×2: najpierw ogródek przy domu (siatka co 2,5 m wokół plot.garden),
 * potem wolne miejsca na działkach gospodarstwa. Zwraca { plotId, x, z } albo null.
 */
export function findGardenSpot(state, data, farm) {
  const plots = farmPlots(state, farm);
  for (const plotId of plots) {
    const g = plotDef(data, plotId).garden;
    if (!g) continue;
    for (let dz = -2.5; dz <= 5; dz += 2.5) {
      for (let dx = -2.5; dx <= 2.5; dx += 2.5) {
        const x = g.x + dx;
        const z = g.z + dz;
        if (canPlace(state, data, farm, { plotId, x, z, kind: 'gardenBed' }).ok) return { plotId, x, z };
      }
    }
  }
  for (const plotId of plots) {
    const [x0, z0, x1, z1] = plotDef(data, plotId).rect;
    for (let z = z0 + 2; z < z1 - 2; z += 2.5) {
      for (let x = x0 + 2; x < x1 - 2; x += 2.5) {
        if (canPlace(state, data, farm, { plotId, x, z, kind: 'gardenBed' }).ok) return { plotId, x, z };
      }
    }
  }
  return null;
}

/**
 * Wolne miejsce na kurnik na działkach gospodarstwa (dla botów). Pętle mają twardy limit.
 * Najpierw szukamy miejsca „z zapasem”: nowy kurnik da się kiedyś rozbudować do najwyższego poziomu
 * i nie blokuje rozbudowy kurników, które już stoją. Dopiero gdy takiego nie ma – dowolne wolne.
 */
export function findFreeSpot(state, data, farm, level = 1, kind = 'coop', { plots = null } = {}) {
  const step = 2;
  const maxLevel = (kind === 'coop' ? data.buildings.coop : data.buildings[kind])?.levels?.length ?? 1;
  let guard = 0;
  let fallback = null;
  for (const plotId of plots ?? farmPlots(state, farm)) {
    const [x0, z0, x1, z1] = plotDef(data, plotId).rect;
    const grown = [
      ...farm.coops.filter((c) => c.plotId === plotId).map((c) => coopFootprint(data, data.buildings.coop.levels.length, c.x, c.z, c.rot)),
      ...(farm.buildings ?? []).filter((b) => b.plotId === plotId).map((b) => kindFootprint(data, b.type, 9, b.x, b.z, b.rot)),
    ];
    for (let z = z0 + 3; z < z1 - 3; z += step) {
      for (let x = x0 + 5; x < x1 - 5; x += step) {
        if (++guard > 5000) return fallback;
        for (const rot of [0, 2]) {
          if (!canPlace(state, data, farm, { plotId, x, z, rot, level, kind }).ok) continue;
          fallback ??= { plotId, x, z, rot };
          const big = canPlace(state, data, farm, { plotId, x, z, rot, level: maxLevel, kind });
          if (big.ok && !grown.some((r) => overlap(big.rect, r))) return { plotId, x, z, rot };
        }
      }
    }
  }
  return fallback;
}

// ---------- licytacje ----------
export function auctionMinBid(state, data) {
  const a = state.land.auction;
  if (!a) return 0;
  const top = Math.max(0, ...Object.values(a.bids));
  return Math.max(Math.round(plotPrice(data, a.plotId) * data.balance.land.auctionMinFactor), top + 5);
}

/** O północy: czasem sołtys ogłasza licytację wolnej działki. */
export function landMidnight(state, data, events) {
  const L = data.balance.land;
  const today = dayOf(state.time.minute, data);
  if (!state.land.nextAuctionDay) state.land.nextAuctionDay = today + randomInt(state, ...L.auctionEveryDays);
  if (state.land.auction || today < state.land.nextAuctionDay) return;
  const free = plotsForSale(state, data);
  state.land.nextAuctionDay = today + randomInt(state, ...L.auctionEveryDays);
  if (!free.length) return;
  const plotId = pick(state, free);
  const endsAt = dayStartMinute(today + L.auctionNoticeDays, data) + L.auctionHour * 60;
  state.land.auction = { plotId, endsAt, bids: {}, announcedDay: today };
  events.push({ type: 'auctionAnnounced', plotId, endsAt, endsDay: today + L.auctionNoticeDays, name: plotDef(data, plotId).name, price: plotPrice(data, plotId) });
}

/** Co minutę: koniec licytacji. pay(farm, amount) – płatność (economy). */
export function landMinute(state, data, events, pay) {
  const a = state.land.auction;
  if (!a || state.time.minute < a.endsAt) return;
  state.land.auction = null;
  const bids = Object.entries(a.bids).sort((x, y) => y[1] - x[1]);
  for (const [farmId, amount] of bids) {
    const farm = state.farms.find((f) => f.id === farmId);
    if (!farm || farm.bankrupt || farm.cash < amount) continue;
    pay(farm, amount);
    state.land.owners[a.plotId] = farm.id;
    events.push({ type: 'auctionWon', plotId: a.plotId, farmId: farm.id, price: amount, name: plotDef(data, a.plotId).name, bids: bids.length });
    return;
  }
  events.push({ type: 'auctionFailed', plotId: a.plotId, name: plotDef(data, a.plotId).name });
}

