// Starty nowej gry (etap 5): Kurnik, Ogródek i króliki, Świnka, Pasieka. Dane: src/data/starts.json.
// applyStart() wyposaża gospodarstwo (gracza albo bota – te same zasady), applyWorldToFarm() kładzie
// na działce gracza cechy wylosowane przez generator świata (src/sim/worldgen.js).
import { random, randomInt } from './rng.js';
import { createCoop, createAnimal, scheduleLayTime } from './state.js';
import { findFreeSpot, findGardenSpot, occupiedRects, plotDef } from './land.js';
import { createBed } from './farming/fields.js';
import { createBeast, speciesOf } from './farming/livestock.js';
import { createRabbit } from './branches/rabbits.js';
import { createColony, freeHiveSlot } from './branches/apiary.js';
import { createTree } from './branches/orchard.js';
import { worldMods } from './worldgen.js';
import { dayOf } from './time.js';

export function startDef(data, id) {
  return data.starts.starts[id] ?? data.starts.starts[data.starts.default];
}

/** Budynek postawiony „od ręki” (wyposażenie startu – bez kosztu i bez PD). */
export function placeStartBuilding(state, data, farm, kind, spot = null) {
  const s = spot ?? findFreeSpot(state, data, farm, 1, kind);
  if (!s) return null;
  const b = { id: `${kind}${state.nextId++}`, type: kind, plotId: s.plotId, x: s.x, z: s.z, rot: s.rot ?? 0, level: 1 };
  if (speciesOf(data, kind)) Object.assign(b, { trough: 0, troughQ: 1, water: 1, dirt: 0, manure: 0 });
  farm.buildings.push(b);
  return b;
}

function startingCoop(state, data, farm, hens, eggsInNest) {
  const slot = data.map.plots[farm.plotId].slots?.[0] ?? findFreeSpot(state, data, farm, 1, 'coop');
  const coop = createCoop(state, farm.plotId, slot.x, slot.z, 0);
  coop.feeder = data.balance.start.feederPortions;
  farm.coops.push(coop);
  for (let i = 0; i < hens; i++) {
    const hen = createAnimal(state, data, farm, coop.id, { ageDays: data.balance.hens.boughtAgeDays + randomInt(state, 0, 10), origin: 'start' });
    hen.fedToday = data.balance.start.hensAlreadyFed;
    if (random(state) < data.balance.hens.eggChancePerDay) {
      scheduleLayTime(state, data, hen, data.balance.time.seasons[0]);
      if (hen.layAt - data.balance.hens.nestWalkMinutes <= state.time.minute % data.balance.time.minutesPerDay) hen.layAt = null;
    }
  }
  const mother = farm.animals.find((a) => a.coopId === coop.id);
  for (let i = 0; i < eggsInNest; i++) coop.nest.push({ laidAt: state.time.minute - 60, fertile: false, candled: false, breed: mother?.breed ?? 'white', sire: null });
  return coop;
}

function sownBed(state, data, farm, spot, { crop, growth }, extra) {
  const bed = createBed(state, data, spot.plotId, spot.x, spot.z, extra);
  Object.assign(bed, { soil: 'sown', crop, growth, moisture: 0.7, sownDay: dayOf(state.time.minute, data), weeds: 0.05 });
  farm.beds.push(bed);
  return bed;
}

/**
 * Wyposażenie startu. opts.hens / opts.eggsInNest nadpisują dane (boty mają własne liczby kur z ai.json).
 * Zwraca listę rzeczy postawionych na działce (dla testów).
 */
export function applyStart(state, data, farm, startId, opts = {}) {
  const def = startDef(data, startId);
  const S = def.setup;
  const id = data.starts.starts[startId] ? startId : data.starts.default;
  farm.development = { start: id, points: 0, owned: [...def.freeRungs] };
  farm.cash += def.cashBonus ?? 0;
  for (const [item, q] of Object.entries(S.inventory ?? {})) farm.inventory[item] = (farm.inventory[item] ?? 0) + q;
  Object.assign(farm.upgrades, S.upgrades ?? {});
  const built = [];
  if (S.coop) built.push(startingCoop(state, data, farm, opts.hens ?? S.hens ?? 2, opts.eggsInNest ?? S.eggsInNest ?? 0));
  for (const b of S.gardenBeds ?? []) {
    const spot = findGardenSpot(state, data, farm);
    if (spot) built.push(sownBed(state, data, farm, spot, b, { garden: true }));
  }
  if (S.hutch) {
    const h = placeStartBuilding(state, data, farm, 'hutch');
    if (h) {
      built.push(h);
      for (const r of S.rabbits ?? []) createRabbit(state, data, farm, h.id, { breed: r.breed ?? 'rabbitGrey', role: r.sex === 'm' ? 'buck' : 'doe', origin: 'start' });
      h.trough = 1;
    }
  }
  if (S.pigPen) {
    const pen = placeStartBuilding(state, data, farm, 'pigPen');
    if (pen) {
      built.push(pen);
      for (let i = 0; i < (S.piglets ?? 1); i++) {
        createBeast(state, data, farm, pen.id, { species: 'pig', role: 'fattener', breed: 'whitePig', origin: 'start', ageDays: 30, weight: S.pigletWeight ?? data.livestock.pig.pigletWeight });
      }
      pen.trough = 1;
    }
  }
  for (const b of S.potatoPatch ?? []) {
    const spot = findGardenSpot(state, data, farm);
    if (spot) built.push(sownBed(state, data, farm, spot, b, { garden: true, patch: true }));
  }
  for (let i = 0; i < (S.hives ?? 0); i++) {
    const hive = placeStartBuilding(state, data, farm, 'hive');
    if (!hive) break;
    built.push(hive);
    const slot = freeHiveSlot(data, farm);
    if (slot) createColony(state, data, farm, slot, { queen: 'carnica', strength: S.colonyStrength, origin: 'start' });
  }
  return built;
}

// ---------- cechy działki ze świata ----------
const overlap = (a, b) => a[0] < b[2] && a[2] > b[0] && a[1] < b[3] && a[3] > b[1];

/** Wolny prostokąt w×d na działce (szukamy od strony przeciwnej do domu). */
function findArea(state, data, farm, w, d, extraBlocked = []) {
  const plot = plotDef(data, farm.plotId);
  const [x0, z0, x1, z1] = plot.rect;
  const blocked = [...(plot.reserved ?? []), ...occupiedRects(state, data, farm.plotId).map((o) => o.rect), ...extraBlocked];
  // zostawiamy pas przy bramie na drogę
  const gate = plot.gate;
  if (gate) blocked.push([gate.x - 3, z0, gate.x + 3, z0 + 6]);
  for (let x = x1 - 1 - w / 2; x >= x0 + 1 + w / 2; x -= 1) {
    for (let z = z1 - 1 - d / 2; z >= z0 + 1 + d / 2; z -= 1) {
      const r = [x - w / 2, z - d / 2, x + w / 2, z + d / 2];
      if (!blocked.some((b) => overlap(r, [b[0] - 1, b[1] - 1, b[2] + 1, b[3] + 1]))) return { x, z, rect: r };
    }
  }
  return null;
}

/**
 * Kładzie cechy działki gracza (stary sad, staw, łąka kwietna, ruina stodoły, skraj lasu) i modyfikatory świata.
 * Wołane po applyStart, więc nie zasłania wyposażenia startu.
 */
export function applyWorldToFarm(state, data, farm, world) {
  const G = data.worldgen;
  farm.mods = [...(farm.mods ?? []).filter((m) => m.source !== 'world'), ...worldMods(data, world)];
  farm.features = [];
  const rs = { rng: world.featureSeed >>> 0 };
  for (const type of world.features) {
    const def = G.features.defs[type];
    const f = { id: `feat${state.nextId++}`, type, plotId: farm.plotId };
    if (def.edge) {
      f.edge = 'back'; // las za tylnym płotem – widok sadzi tam drzewa
      farm.features.push(f);
      continue;
    }
    const [w, d] = def.area;
    const spot = findArea(state, data, farm, w, d);
    if (!spot) continue;
    Object.assign(f, { x: spot.x, z: spot.z, w, d });
    if (def.trees) {
      // stary sad: drzewa stoją w obszarze, sam obszar nie blokuje (drzewa mają własne miejsca)
      const n = randomInt(rs, def.trees.count[0], def.trees.count[1]);
      const cols = Math.ceil(n / 2);
      for (let i = 0; i < n; i++) {
        const tx = spot.x - w / 2 + 2 + (i % cols) * ((w - 4) / Math.max(1, cols - 1));
        const tz = spot.z - d / 2 + 2 + Math.floor(i / cols) * (d - 4);
        const kind = def.trees.kinds[Math.floor(random(rs) * def.trees.kinds.length)];
        createTree(state, data, farm, { kind, plotId: farm.plotId, x: Math.round(tx * 2) / 2, z: Math.round(tz * 2) / 2, age: randomInt(rs, def.trees.age[0], def.trees.age[1]), old: true });
      }
    } else {
      f.rect = spot.rect;
    }
    farm.features.push(f);
  }
}

/** Remont zrujnowanej stodoły: stodoła (barn) w miejscu ruiny za ułamek ceny. */
export function ruinRepairPrice(data, feature) {
  const def = data.worldgen.features.defs[feature.type];
  const b = data.buildings[def.building];
  return Math.round(b.levels[0].cost * def.repairFactor);
}

/** Dodatki scenariusza do startu: gotówka, szczeble, kury, króliki, ule, zapasy (scenarios.json → setup). */
export function applyScenarioSetup(state, data, farm, def) {
  const S = def.setup ?? {};
  if (def.cash !== undefined) farm.cash = def.cash;
  for (const id of S.extraRungs ?? []) if (!farm.development.owned.includes(id)) farm.development.owned.push(id);
  for (const [item, q] of Object.entries(S.inventory ?? {})) farm.inventory[item] = (farm.inventory[item] ?? 0) + q;
  Object.assign(farm.upgrades, S.upgrades ?? {});
  // modyfikatory scenariusza (np. bardzo bogata okolica dla pszczół)
  if (S.mods) farm.mods = [...(farm.mods ?? []).filter((m) => m.source !== 'scenario'), ...S.mods.map((m) => ({ ...m, source: 'scenario' }))];
  const coop = farm.coops[0];
  if (coop && S.hens) {
    while (farm.animals.filter((a) => a.stage === 'adult' && a.sex === 'hen').length < S.hens) {
      createAnimal(state, data, farm, coop.id, { ageDays: data.balance.hens.boughtAgeDays + randomInt(state, 0, 10), origin: 'start' });
    }
  }
  if (S.hutch) {
    const h = placeStartBuilding(state, data, farm, 'hutch');
    if (h) {
      for (const r of S.rabbits ?? []) createRabbit(state, data, farm, h.id, { breed: r.breed ?? 'rabbitGrey', role: r.sex === 'm' ? 'buck' : 'doe', origin: 'start' });
      h.trough = 1;
    }
  }
  // ule startu (np. Pasieka) dostają siłę ze scenariusza, a brakujące ule dostawiamy
  for (const h of farm.hives) if (S.colonyStrength) h.strength = S.colonyStrength;
  while (farm.hives.length < (S.hives ?? 0)) {
    const hive = placeStartBuilding(state, data, farm, 'hive');
    if (!hive) break;
    const slot = freeHiveSlot(data, farm);
    if (slot) createColony(state, data, farm, slot, { queen: 'carnica', strength: S.colonyStrength ?? data.bees.colony.startStrength, origin: 'start' });
  }
}
