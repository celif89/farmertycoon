// Polecenia etapu 4: pole, łąka, magazyny, obora, chlewik, maszyny, miasteczko, pomocnicy.
// Te same zasady co w src/sim/commands.js: handler(state, data, farm, cmd) → { ok, events } | { ok: false, error }.
import { resetPlace } from './herd.js';
import { getPrice, canSpend, spend, earn, roundMoney, buildPrice, addCash } from '../economy.js';
import { addXp, markFirst, isUnlocked } from '../progression.js';
import { recordStat, recordBest } from '../stats.js';
import { canPlace, plotDef, plotOwner, rotatePoint } from '../land.js';
import { calendarOf } from '../time.js';
import { createBed, findBed, cropDef, bedLayout, findMeadow, meadowArea, canMow, canWorkFields, canSow, canWorkBed, seedCostFor } from './fields.js';
import { enqueueTask, checkBedAction, machineTool, bedTask } from './work.js';
import { storeRoom, takeItem, storeGroupOf, millableBags, quickSalePrice } from './storage.js';
import {
  createBeast, findBuilding, findBeast, beastsIn, hasRoom, shedFor, buildingDef, addToTrough, troughCapacity,
  milkBuilding, removeBeast, beastSalePrice, beastBreed, takeMilk, feedsOf,
} from './livestock.js';
import { hasTool, tractorReady } from './machines.js';
import { isTownOpen, sellGrain, grainPrice } from './town.js';
import { helperCandidates, helperSlots, createHelper, findHelper, expectedWage, helperLearn, normalizeHelper, templatePlan } from '../helpers.js';
import { workPlaces } from '../automation.js';
import { marketPrice, isMarketOpen } from '../market.js';
import { param } from '../params.js';
import { freePlaces, youngPerBirth } from '../capacity.js';
import { sellToSkup, tradeHandlers } from '../trade.js';

const fail = (error, extra = {}) => ({ ok: false, error, ...extra });
const isPositiveInt = (n) => Number.isInteger(n) && n > 0;
const BUILD_KINDS = ['cowshed', 'pigsty', 'barn', 'granary', 'cellar'];
/** Gatunek zwierząt budynku (buildings.json → species): cow, pig, rabbit albo undefined. */
const speciesOf = (data, type) => data.buildings[type]?.species;
const canBuildKind = (data, kind) => BUILD_KINDS.includes(kind) || Boolean(data.buildings[kind]?.buildable);

/** Ile grządek w ogródku (bez szklarni i zagonków startowych). */
export function gardenBedCount(farm) {
  return (farm.beds ?? []).filter((b) => b.garden && !b.cover && !b.patch).length;
}

/** Limit grządek: największy z odblokowanych progów (crops.json → garden.maxBeds). */
export function gardenBedLimit(data, farm) {
  let n = 0;
  for (const [feature, max] of Object.entries(data.crops.garden.maxBeds)) if (feature !== 'potatoPatch' && isUnlocked(data, farm, feature)) n = Math.max(n, max);
  return Math.round(param(data, farm, 'gardenBeds', n));
}

/** Po postawieniu budynku: szklarnia dostaje grządki pod folią (etap 5). */
function onBuilt(state, data, farm, b, events) {
  const lvl = data.buildings[b.type].levels[b.level - 1];
  for (const [lx, lz] of lvl.beds ?? []) {
    const [px, pz] = rotatePoint(lx, lz, b.rot);
    farm.beds.push(createBed(state, data, b.plotId, b.x + px, b.z + pz, { garden: true, cover: b.id }));
  }
  if (lvl.beds) markFirst(data, farm, 'greenhouse', events);
}

function learn(data, farm, cmd, area) {
  if (cmd.byHelper && cmd.helperName) helperLearn(data, farm, cmd.helperName, area);
}

export const farmingHandlers = {
  // ---------- pole ----------
  /** Nowy zagon na siatce (8×8 m) na własnej działce. */
  /** Nowy zagon na siatce (8×8 m) albo grządka w ogródku (garden: true, 2×2 m) na własnej działce. */
  buildBed(state, data, farm, { plotId, x, z, garden = false }) {
    if (!isUnlocked(data, farm, garden ? 'garden' : 'field')) return fail('locked');
    if (garden && gardenBedCount(farm) >= gardenBedLimit(data, farm)) return fail('gardenFull');
    const sx = garden ? Math.round(x * 2) / 2 : Math.round(x);
    const sz = garden ? Math.round(z * 2) / 2 : Math.round(z);
    const place = canPlace(state, data, farm, { plotId, x: sx, z: sz, kind: garden ? 'gardenBed' : 'bed' });
    if (!place.ok) return fail(place.reason);
    const price = garden ? data.crops.garden.markCost : data.crops.bed.markCost;
    if (!canSpend(data, farm, price)) return fail('notEnoughCash', { needed: price });
    spend(farm, price, 'build');
    const bed = createBed(state, data, plotId, sx, sz, { garden });
    farm.beds.push(bed);
    const events = [{ type: 'bedBuilt', farmId: farm.id, bedId: bed.id, plotId, garden }];
    if (garden) markFirst(data, farm, 'gardenBed', events);
    return { ok: true, events };
  },

  /** Cała działka pod pole: zagony wytyczone automatycznie na wolnym miejscu. */
  layoutField(state, data, farm, { plotId }) {
    if (!isUnlocked(data, farm, 'field')) return fail('locked');
    if (plotOwner(state, plotId) !== farm.id) return fail('notYourPlot');
    const spots = bedLayout(state, data, farm, plotId, (o) => canPlace(state, data, farm, o));
    if (!spots.length) return fail('noSpace');
    const price = data.crops.bed.markCost;
    const n = Math.min(spots.length, Math.floor(farm.cash / price));
    if (n <= 0) return fail('notEnoughCash', { needed: price });
    const ids = [];
    for (const s of spots.slice(0, n)) {
      spend(farm, price, 'build');
      const bed = createBed(state, data, plotId, s.x, s.z);
      farm.beds.push(bed);
      ids.push(bed.id);
    }
    return { ok: true, events: [{ type: 'fieldLaidOut', farmId: farm.id, plotId, beds: ids }] };
  },

  removeBed(state, data, farm, { bedId }) {
    const bed = findBed(farm, bedId);
    if (!bed) return fail('unknownBed');
    if (bedTask(farm, bedId)) return fail('bedBusy');
    farm.beds = farm.beds.filter((b) => b !== bed);
    return { ok: true, events: [{ type: 'bedRemoved', farmId: farm.id, bedId }] };
  },

  /**
   * Prace na zagonach: { bedIds, action: plow|sow|fertilize|weed|harvest, crop?, fert?: manure|fertilizer, method: hand|machine }.
   * Zadania trafiają do kolejki – wykonuje je gospodarz albo pomocnik w godzinach pracy.
   */
  fieldWork(state, data, farm, cmd) {
    const { action, crop = null, fert = 'manure', method = 'hand' } = cmd;
    const bedIds = Array.isArray(cmd.bedIds) ? cmd.bedIds : [cmd.bedId].filter(Boolean);
    if (!bedIds.length) return fail('unknownBed');
    // grządki: ogródek albo zagonek startowy świnki; zagony na polu: „Zagony i łąka”
    const beds = bedIds.map((id) => findBed(farm, id));
    const lockOk = (b) => !b || (b.garden ? isUnlocked(data, farm, 'garden') || (b.patch && isUnlocked(data, farm, 'potatoPatch')) : isUnlocked(data, farm, 'field'));
    if (!beds.every(lockOk)) return fail('locked');
    if (!beds.some((b) => b && canWorkBed(state, data, b))) return fail('frozenGround');
    if (!['plow', 'sow', 'fertilize', 'weed', 'harvest', 'water'].includes(action)) return fail('badCommand');
    if (method !== 'hand' && method !== 'machine') return fail('badCommand');
    if (method === 'machine') {
      if (!farm.machines.tractor) return fail('noTractor');
      if (action === 'water' || beds.every((b) => b?.garden)) return fail('handOnly');
    }
    const events = [];
    let queued = 0;
    let lastError = null;
    for (const id of bedIds) {
      const bed = findBed(farm, id);
      const err = checkBedAction(state, data, bed, action, { crop });
      if (err) { lastError = err; continue; }
      if (!canWorkBed(state, data, bed)) { lastError = 'frozenGround'; continue; }
      if (method === 'machine' && bed.garden) { lastError = 'handOnly'; continue; }
      if (bedTask(farm, id)) { lastError = 'bedBusy'; continue; }
      if (method === 'machine') {
        const tool = machineTool(data, action, bed);
        if (!hasTool(farm, tool)) { lastError = tool === 'combine' ? 'noCombine' : 'noTool'; continue; }
      }
      let paid = 0;
      if (action === 'sow') {
        paid = seedCostFor(data, bed, crop);
        if (!canSpend(data, farm, paid)) { lastError = 'notEnoughCash'; break; }
        spend(farm, paid, 'seeds');
      }
      if (action === 'fertilize') {
        if (!data.crops.fertilizers[fert]) return fail('badCommand');
        if ((farm.inventory[fert] ?? 0) < 1) { lastError = fert === 'manure' ? 'noManure' : 'noFertilizer'; break; }
        farm.inventory[fert] = Math.round((farm.inventory[fert] - 1) * 100) / 100;
      }
      if (action === 'weed' && method === 'machine') {
        const c = data.machines.work.weed.machineCost;
        if (!canSpend(data, farm, c)) { lastError = 'notEnoughCash'; break; }
        spend(farm, c, 'fuel');
      }
      const t = enqueueTask(state, data, farm, { action, method, bedId: id, crop, fert: action === 'fertilize' ? fert : null, bed, paid });
      queued += 1;
      events.push({ type: 'workQueued', farmId: farm.id, taskId: t.id, action, bedId: id, method });
    }
    if (!queued) return fail(lastError ?? 'badCommand');
    return { ok: true, events, queued, skipped: bedIds.length - queued };
  },

  cancelWork(state, data, farm, { taskId }) {
    const t = farm.work.queue.find((x) => x.id === taskId);
    if (!t) return fail('unknownTask');
    farm.work.queue = farm.work.queue.filter((x) => x !== t);
    if (t.paid) addCash(farm, t.paid);
    if (t.action === 'fertilize' && t.fert) farm.inventory[t.fert] = (farm.inventory[t.fert] ?? 0) + 1;
    if (t.fuelPaid && t.status === 'queued' && t.left === t.duration) farm.inventory.fuel = Math.round(((farm.inventory.fuel ?? 0) + t.fuel) * 10) / 10;
    return { ok: true, events: [{ type: 'workCancelled', farmId: farm.id, taskId }] };
  },

  // ---------- łąka ----------
  setMeadow(state, data, farm, { plotId, on = true }) {
    if (!isUnlocked(data, farm, 'meadow')) return fail('locked');
    const plot = plotDef(data, plotId);
    if (!plot) return fail('badSlot');
    if (plotOwner(state, plotId) !== farm.id) return fail('notYourPlot');
    if (plot.home) return fail('homeNoMeadow');
    farm.meadows = farm.meadows ?? [];
    if (on) {
      if (findMeadow(farm, plotId)) return fail('alreadyMeadow');
      farm.meadows.push({ plotId, grass: data.crops.meadow.startGrass, cuts: 0, year: calendarOf(state.time.minute, data).year });
    } else farm.meadows = farm.meadows.filter((m) => m.plotId !== plotId);
    return { ok: true, events: [{ type: 'meadowSet', farmId: farm.id, plotId, on }] };
  },

  mow(state, data, farm, { plotId, method = 'hand' }) {
    const m = findMeadow(farm, plotId);
    if (!m) return fail('notMeadow');
    const ok = canMow(state, data, farm, m);
    if (!ok.ok) return fail(ok.reason);
    if (farm.work.queue.some((t) => t.plotId === plotId)) return fail('bedBusy');
    if (method === 'machine' && (!farm.machines.tractor || !hasTool(farm, 'mower'))) return fail(farm.machines.tractor ? 'noTool' : 'noTractor');
    const t = enqueueTask(state, data, farm, { action: 'mow', method, plotId, area: meadowArea(state, data, farm, plotId) });
    return { ok: true, events: [{ type: 'workQueued', farmId: farm.id, taskId: t.id, action: 'mow', plotId, method }] };
  },

  // ---------- budynki ----------
  /** Nowy budynek na siatce: obora, chlewik, stodoła, spichlerz, piwniczka. */
  build(state, data, farm, { kind, plotId, x, z, rot = 0 }) {
    if (!canBuildKind(data, kind)) return fail('badCommand');
    const def = data.buildings[kind];
    if (!isUnlocked(data, farm, def.unlock)) return fail('locked');
    const grid = data.balance.land.grid;
    const sx = Math.round(x / grid) * grid;
    const sz = Math.round(z / grid) * grid;
    const r = ((rot % 4) + 4) % 4;
    const place = canPlace(state, data, farm, { plotId, x: sx, z: sz, rot: r, level: 1, kind });
    if (!place.ok) return fail(place.reason);
    const price = buildPrice(data, farm, def.levels[0].cost);
    if (!canSpend(data, farm, price)) return fail('notEnoughCash', { needed: price });
    spend(farm, price, 'build');
    const b = { id: `${kind}${state.nextId++}`, type: kind, plotId, x: sx, z: sz, rot: r, level: 1 };
    if (speciesOf(data, kind)) Object.assign(b, { trough: 0, troughQ: 1, water: 1, dirt: 0, manure: 0 });
    farm.buildings.push(b);
    const events = [{ type: 'buildingBuilt', farmId: farm.id, buildingId: b.id, kind, price }];
    onBuilt(state, data, farm, b, events);
    addXp(data, farm, 'buildingBuilt', 1, events);
    return { ok: true, events };
  },

  upgradeBuilding(state, data, farm, { buildingId }) {
    const b = findBuilding(farm, buildingId);
    if (!b) return fail('unknownBuilding');
    const next = data.buildings[b.type].levels[b.level];
    if (!next) return fail('maxLevel');
    if (!isUnlocked(data, farm, next.unlock)) return fail('locked');
    const place = canPlace(state, data, farm, { plotId: b.plotId, x: b.x, z: b.z, rot: b.rot, level: b.level + 1, kind: b.type, ignoreId: b.id });
    if (!place.ok) return fail(place.reason === 'notYourPlot' ? 'notYourPlot' : 'noSpace');
    const price = buildPrice(data, farm, next.cost);
    if (!canSpend(data, farm, price)) return fail('notEnoughCash', { needed: price });
    spend(farm, price, 'build');
    b.level += 1;
    const events = [{ type: 'buildingUpgraded', farmId: farm.id, buildingId: b.id, level: b.level, kind: b.type }];
    addXp(data, farm, 'buildingBuilt', 1, events);
    return { ok: true, events };
  },

  // ---------- zwierzęta gospodarskie ----------
  /** Zakup w miasteczku: krowa, byk, warchlak albo maciora. */
  buyLivestock(state, data, farm, { kind, breed, buildingId }) {
    const S = data.livestock.shop;
    const species = kind === 'cow' || kind === 'bull' ? 'cow' : 'pig';
    const unlock = { cow: 'cowshed', bull: 'bull', piglet: ['pigsty', 'pigPen'], sow: 'sow' }[kind];
    if (!unlock) return fail('badCommand');
    if (![unlock].flat().some((u) => isUnlocked(data, farm, u))) return fail('locked');
    const table = kind === 'bull' ? null : S[kind];
    const b0 = breed ?? (species === 'cow' ? 'holstein' : 'whitePig');
    const price = kind === 'bull' ? S.bull : table?.[b0];
    if (!price) return fail('unknownBreed');
    const b = buildingId ? findBuilding(farm, buildingId) : shedFor(data, farm, species);
    const anyShed = farm.buildings.some((x) => speciesOf(data, x.type) === species);
    if (!b && anyShed) return fail('shedFull');
    if (!b || speciesOf(data, b.type) !== species) return fail(species === 'cow' ? 'noCowshed' : 'noPigsty');
    if (!hasRoom(data, farm, b)) return fail('shedFull');
    if (kind === 'bull' && beastsIn(farm, b.id).some((a) => a.role === 'bull')) return fail('bullExists');
    if (!canSpend(data, farm, price)) return fail('notEnoughCash', { needed: price });
    spend(farm, price, 'livestock');
    recordStat(state, data, farm, 'livestockBought');
    const role = kind === 'piglet' ? 'fattener' : kind;
    const a = createBeast(state, data, farm, b.id, {
      species, role, breed: b0, origin: 'town',
      ageDays: species === 'cow' ? data.livestock.cow.boughtAgeDays : 30,
      weight: species === 'pig' ? (kind === 'sow' ? 150 : data.livestock.pig.pigletWeight) : null,
    });
    // kupiona krowa daje mleko od razu (dziś ten sam udój co jutro)
    if (a.role === 'cow') a.yieldToday = Math.round(param(data, farm, 'milkYield', data.livestock.cow.milkPerDay * a.lactation * beastBreed(data, a.breed).milk) * 10) / 10;
    const events = [{ type: 'livestockBought', farmId: farm.id, animalId: a.id, kind, breed: b0, price, buildingId: b.id, name: a.name }];
    return { ok: true, events };
  },

  /** Sprzedaż w skupie żywca w miasteczku (tucznik wg wagi, cielę, krowa). */
  sellLivestock(state, data, farm, { animalId }) {
    const a = findBeast(farm, animalId);
    if (!a) return fail('unknownAnimal');
    if (a.species === 'rabbit') return fail('useSellRabbits');
    // etap 5.1: skup żywca przyjmuje zwierzęta zawsze (siatka bezpieczeństwa)
    if (a.role === 'piglet' && a.nurseDays > 0) return fail('tooYoung');
    const price = beastSalePrice(state, data, a);
    removeBeast(state, data, farm, a, 'sold', price);
    earn(farm, price, 'livestock');
    farm.stats.animalsSold += 1;
    const events = [{ type: 'livestockSold', farmId: farm.id, animalId, name: a.name, species: a.species, role: a.role, weight: a.weight, price }];
    if (a.species === 'pig' && a.role === 'fattener') {
      farm.stats.pigsSold = (farm.stats.pigsSold ?? 0) + 1;
      recordStat(state, data, farm, 'pigsSold');
      recordStat(state, data, farm, 'pigKg', a.weight);
      recordBest(state, data, farm, 'heaviestPig', a.weight, a.name);
      addXp(data, farm, 'pigSold', 1, events);
      markFirst(data, farm, 'pigSold', events);
    }
    recordBest(state, data, farm, 'biggestSale', price, a.name);
    return { ok: true, events };
  },

  moveLivestock(state, data, farm, { animalId, buildingId }) {
    const a = findBeast(farm, animalId);
    const b = findBuilding(farm, buildingId);
    if (!a) return fail('unknownAnimal');
    if (!b || speciesOf(data, b.type) !== a.species) return fail('unknownBuilding');
    if (a.buildingId === b.id) return fail('sameCoop');
    if (!hasRoom(data, farm, b)) return fail('shedFull');
    a.buildingId = b.id;
    resetPlace(a);
    for (const p of farm.livestock) {
      if (p.motherId === a.id && p.role === 'piglet' && p.nurseDays > 0) {
        p.buildingId = b.id;
        resetPlace(p);
      }
    }
    return { ok: true, events: [{ type: 'livestockMoved', farmId: farm.id, animalId, buildingId }] };
  },

  /** Pasza do koryta z zapasów (siano, kiszonka, zboże, ziemniaki, worki paszy). */
  feedTrough(state, data, farm, cmd) {
    const { buildingId, item, qty } = cmd;
    const b = findBuilding(farm, buildingId);
    if (!b || !speciesOf(data, b.type)) return fail('unknownBuilding');
    const sp = speciesOf(data, b.type);
    const f = feedsOf(data, sp)[item];
    if (!f) return fail('badFeed');
    if (!isPositiveInt(qty)) return fail('badQty');
    if ((farm.inventory[item] ?? 0) < 1) return fail('notEnoughItems');
    const room = troughCapacity(data, b) - b.trough;
    if (room < f.value * 0.5) return fail('troughFull');
    const n = Math.min(qty, Math.floor(farm.inventory[item]), Math.max(1, Math.floor(room / f.value)));
    takeItem(farm, item, n);
    const added = addToTrough(data, b, sp, item, n);
    learn(data, farm, cmd, 'barn');
    farm.stats.careTasks += 1;
    return { ok: true, events: [{ type: 'troughFilled', farmId: farm.id, buildingId, item, qty: n, added: Math.round(added * 10) / 10 }] };
  },

  waterBuilding(state, data, farm, cmd) {
    const b = findBuilding(farm, cmd.buildingId);
    if (!b || !speciesOf(data, b.type)) return fail('unknownBuilding');
    if (b.water >= 0.999) return fail('waterFull');
    b.water = 1;
    learn(data, farm, cmd, 'barn');
    farm.stats.careTasks += 1;
    const events = [{ type: 'buildingWatered', farmId: farm.id, buildingId: b.id }];
    addXp(data, farm, 'careTask', 1, events);
    return { ok: true, events };
  },

  /** Sprzątanie obory/chlewika – obornik trafia na pryzmę (nawóz na pole). */
  cleanBuilding(state, data, farm, cmd) {
    const b = findBuilding(farm, cmd.buildingId);
    if (!b || !speciesOf(data, b.type)) return fail('unknownBuilding');
    if (b.dirt < data.balance.coopCare.cleanThreshold && (b.manure ?? 0) < 1) return fail('alreadyClean');
    const straw = Math.min(farm.inventory.straw ?? 0, 1);
    farm.inventory.straw = Math.round(((farm.inventory.straw ?? 0) - straw) * 100) / 100;
    b.dirt = 0;
    const manure = Math.round((b.manure ?? 0) * 100) / 100;
    // królicze bobki to lepszy nawóz (crops.json → fertilizers.rabbitManure)
    const mItem = speciesOf(data, b.type) === 'rabbit' ? 'rabbitManure' : 'manure';
    farm.inventory[mItem] = Math.round(((farm.inventory[mItem] ?? 0) + manure) * 100) / 100;
    b.manure = 0;
    if (b.type === 'cowshed') farm.fliesUntil = Math.min(farm.fliesUntil ?? 0, state.time.minute + 12 * 60);
    learn(data, farm, cmd, 'barn');
    farm.stats.careTasks += 1;
    const events = [{ type: 'buildingCleaned', farmId: farm.id, buildingId: b.id, manure }];
    addXp(data, farm, 'careTask', 1, events);
    return { ok: true, events };
  },

  /** Dojenie wszystkich krów w oborze (rano 5–10, wieczorem 16–21). */
  milk(state, data, farm, cmd) {
    const b = findBuilding(farm, cmd.buildingId);
    if (!b || b.type !== 'cowshed') return fail('unknownBuilding');
    const res = milkBuilding(state, data, farm, b);
    if (res.error) return fail(res.error);
    learn(data, farm, cmd, 'barn');
    farm.stats.milkLiters = Math.round(((farm.stats.milkLiters ?? 0) + res.liters) * 10) / 10;
    recordStat(state, data, farm, 'milkLiters', res.liters);
    const events = [{ type: 'milked', farmId: farm.id, buildingId: b.id, liters: res.liters, cows: res.cows, window: res.window }];
    addXp(data, farm, 'milked', res.cows, events);
    markFirst(data, farm, 'milk', events);
    return { ok: true, events };
  },

  /** Inseminacja krowy (usługa) albo krycie maciory knurem sąsiada. */
  breedAnimal(state, data, farm, { animalId }) {
    const a = findBeast(farm, animalId);
    if (!a) return fail('unknownAnimal');
    if (!((a.species === 'cow' && a.role === 'cow') || (a.species === 'pig' && a.role === 'sow'))) return fail('cannotBreed');
    if (a.pregnantDays !== null) return fail('alreadyPregnant');
    // twardy limit: musi być miejsce na młode (u świń – na najmniejszy miot)
    const home = findBuilding(farm, a.buildingId);
    if (home && freePlaces(data, farm, home) < youngPerBirth(data, a.species)) return fail('noRoomForYoung');
    const L = data.livestock[a.species];
    const cost = a.species === 'cow' ? L.inseminationCost : L.boarServiceCost;
    if (!canSpend(data, farm, cost)) return fail('notEnoughCash', { needed: cost });
    spend(farm, cost, 'vet');
    const chance = param(data, farm, 'inseminationChance', a.species === 'cow' ? L.inseminationChance : L.serviceChance);
    const ok = Math.abs(Math.sin(state.time.minute * 12.9898 + a.ageDays * 78.233)) % 1 < chance;
    if (ok) {
      a.pregnantDays = L.pregnancyDays;
      a.sireBreed = a.breed;
    }
    return { ok: true, events: [{ type: 'animalBred', farmId: farm.id, animalId, success: ok, name: a.name, species: a.species, days: L.pregnancyDays }] };
  },

  /** Ile mleka zostawić na zamówienia (reszta jedzie do zlewni). */
  setDairyReserve(state, data, farm, { liters }) {
    if (!(liters >= 0 && liters <= 500)) return fail('badQty');
    farm.dairyReserve = Math.round(liters);
    return { ok: true, events: [] };
  },

  vetLivestock(state, data, farm, { animalId }) {
    const a = findBeast(farm, animalId);
    if (!a) return fail('unknownAnimal');
    if (!(a.sickUntil > state.time.minute)) return fail('notSick');
    const price = a.species === 'rabbit' ? data.rabbits.vetCost : data.livestock.cow.vetPrice;
    if (!canSpend(data, farm, price)) return fail('notEnoughCash', { needed: price });
    spend(farm, price, 'vet');
    a.sickUntil = state.time.minute + 6 * 60;
    return { ok: true, events: [{ type: 'beastTreated', farmId: farm.id, animalId, name: a.name }] };
  },

  // ---------- magazyn i śrutownik ----------
  millFeed(state, data, farm, { bags }) {
    if (!hasTool(farm, 'mill')) return fail('noMill');
    if (!isPositiveInt(bags)) return fail('badQty');
    const per = data.buildings.storage.millGrainPerBag;
    const n = Math.min(bags, millableBags(data, farm));
    if (n <= 0) return fail('noGrain');
    let need = n * per;
    for (const g of ['barley', 'wheat']) {
      const take = Math.min(need, farm.inventory[g] ?? 0);
      farm.inventory[g] -= take;
      need -= take;
    }
    farm.inventory.feed += n;
    farm.stats.feedMilled = (farm.stats.feedMilled ?? 0) + n;
    recordStat(state, data, farm, 'feedMilled', n);
    const events = [{ type: 'feedMilled', farmId: farm.id, bags: n }];
    markFirst(data, farm, 'mill', events);
    return { ok: true, events };
  },

  // ---------- maszyny ----------
  buyMachine(state, data, farm, { item }) {
    const M = data.machines;
    if (!isTownOpen(state, data)) return fail('townClosed');
    if (item === 'tractor' || item === 'newTractor') {
      const model = item === 'tractor' ? 'old' : 'new';
      const def = M.tractors[model];
      if (!isUnlocked(data, farm, def.unlock)) return fail('locked');
      if (farm.machines.tractor?.model === model) return fail('alreadyOwned');
      let price = def.price;
      // stary ciągnik w rozliczeniu
      if (farm.machines.tractor && model === 'new') price -= Math.round(M.tractors.old.price * 0.4);
      if (!canSpend(data, farm, price)) return fail('notEnoughCash', { needed: price });
      spend(farm, price, 'machines');
      farm.machines.tractor = { model, condition: def.startCondition, brokenUntil: 0, broken: false, hours: 0 };
      const events = [{ type: 'machineBought', farmId: farm.id, item, price }];
      addXp(data, farm, 'machineBought', 1, events);
      markFirst(data, farm, 'tractor', events);
      return { ok: true, events };
    }
    const def = M.tools[item];
    if (!def) return fail('badCommand');
    if (!isUnlocked(data, farm, def.unlock)) return fail('locked');
    if (hasTool(farm, item)) return fail('alreadyOwned');
    if (!canSpend(data, farm, def.price)) return fail('notEnoughCash', { needed: def.price });
    spend(farm, def.price, 'machines');
    farm.machines.tools[item] = true;
    const events = [{ type: 'machineBought', farmId: farm.id, item, price: def.price }];
    addXp(data, farm, 'machineBought', 1, events);
    return { ok: true, events };
  },

  /** Przegląd (stan ciągnika rośnie) albo naprawa po awarii (szybko i drogo / tanio i 2 dni). */
  repairTractor(state, data, farm, { mode = 'service' }) {
    const t = farm.machines.tractor;
    if (!t) return fail('noTractor');
    const M = data.machines;
    if (mode === 'service') {
      if (t.broken) return fail('tractorBroken');
      if (!canSpend(data, farm, M.service.price)) return fail('notEnoughCash', { needed: M.service.price });
      spend(farm, M.service.price, 'machines');
      t.condition = Math.max(t.condition, M.service.condition);
      return { ok: true, events: [{ type: 'tractorServiced', farmId: farm.id }] };
    }
    const r = M.repair[mode];
    if (!r) return fail('badCommand');
    if (!t.broken) return fail('notBroken');
    if (!canSpend(data, farm, r.price)) return fail('notEnoughCash', { needed: r.price });
    spend(farm, r.price, 'machines');
    t.broken = false;
    t.brokenUntil = state.time.minute + r.hours * 60;
    t.condition = Math.max(t.condition, 0.5);
    for (const task of farm.work.queue) if (task.blocked === 'broken') task.blocked = null;
    return { ok: true, events: [{ type: 'tractorRepaired', farmId: farm.id, mode, readyAt: t.brokenUntil }] };
  },

  /** Wynajem kombajnu od sąsiada: jutro rano skosi wszystkie gotowe zagony zboża. */
  rentCombine(state, data, farm) {
    const ready = farm.beds.filter((b) => b.crop && b.growth >= 1 && cropDef(data, b.crop).grain && !bedTask(farm, b.id));
    if (!ready.length) return fail('nothingToHarvest');
    const R = data.machines.combineRental;
    const price = ready.length * R.pricePerBed;
    if (!canSpend(data, farm, price)) return fail('notEnoughCash', { needed: price });
    if (farm.machines.combineRental) return fail('alreadyOrdered');
    spend(farm, price, 'machines');
    const cal = calendarOf(state.time.minute, data);
    farm.machines.combineRental = { day: cal.day + 1, beds: ready.map((b) => b.id) };
    return { ok: true, events: [{ type: 'combineRented', farmId: farm.id, beds: ready.length, price, day: cal.day + 1 }] };
  },

  // ---------- pomocnicy ----------
  hireHelper(state, data, farm, { name } = {}) {
    if (!isUnlocked(data, farm, 'helper')) return fail('locked');
    farm.helpers = farm.helpers ?? [];
    if (farm.helpers.length >= helperSlots(data, farm)) return fail('tooManyHelpers');
    const free = helperCandidates(state, data);
    const chosen = name && free.includes(name) ? name : free[0];
    if (!chosen) return fail('noHelpers');
    const h = createHelper(state, data, chosen, farm);
    farm.helpers.push(h);
    const events = [{ type: 'helperHired', farmId: farm.id, name: chosen }];
    markFirst(data, farm, 'helper', events);
    return { ok: true, events };
  },

  fireHelper(state, data, farm, { name } = {}) {
    const h = name ? findHelper(farm, name) : farm.helpers?.[0];
    if (!h) return fail('noHelper');
    farm.helpers = farm.helpers.filter((x) => x !== h);
    return { ok: true, events: [{ type: 'helperFired', farmId: farm.id, name: h.name }] };
  },

  /**
   * Przydział pracy pomocnika (etap 5.1): { name, template?, tasks?, rewir?, hours?, buyFeed?, trade? }.
   * template – gotowy szablon (zadania + rewir), tasks – lista zadań w kolejności ważności, rewir – id miejsc,
   * hours – morning | afternoon | day (dniówka zmienia się proporcjonalnie). Stare { morning, afternoon } też działa.
   */
  setHelperTasks(state, data, farm, { name, template, tasks, rewir, hours, buyFeed, trade, morning, afternoon }) {
    const h = name ? findHelper(farm, name) : farm.helpers?.[0];
    if (!h) return fail('noHelper');
    const H = data.balance.helper;
    normalizeHelper(data, farm, h);
    if (morning !== undefined || afternoon !== undefined) {
      // zgodność ze starym grafikiem: zajęcie → szablon, pory → godziny
      const m = morning ?? 'none';
      const a = afternoon ?? 'none';
      if (![m, a].every((d) => d === 'none' || H.dutyTemplate[d])) return fail('badCommand');
      template = template ?? H.dutyTemplate[m !== 'none' ? m : a];
      hours = hours ?? (m !== 'none' && a !== 'none' ? 'day' : m !== 'none' ? 'morning' : 'afternoon');
      if (m !== 'none' && a !== 'none' && m !== a) template = 'zlota';
      if (m === 'none' && a === 'none') {
        template = undefined;
        tasks = [];
        h.template = null;
      }
    }
    if (template !== undefined) {
      const plan = templatePlan(data, farm, template);
      if (!plan) return fail('unknownTask');
      Object.assign(h, plan, { template });
    }
    if (tasks !== undefined) {
      if (!Array.isArray(tasks) || tasks.some((t) => !H.taskDefs[t])) return fail('unknownTask');
      h.tasks = [...new Set(tasks)];
      if (template === undefined) h.template = null;
    }
    if (rewir !== undefined) {
      const ids = new Set(workPlaces(data, farm).map((p) => p.id));
      if (!Array.isArray(rewir) || rewir.some((id) => !ids.has(id))) return fail('unknownPlace');
      h.rewir = [...new Set(rewir)];
      if (template === undefined) h.template = null;
    }
    if (hours !== undefined && hours !== h.hours) {
      if (!H.hours[hours]) return fail('badCommand');
      const before = H.hours[h.hours]?.wageFactor ?? 1;
      h.hours = hours;
      h.wage = roundMoney(Math.max(1, h.wage * (H.hours[hours].wageFactor / before)));
    }
    h.known = workPlaces(data, farm).map((p) => p.id);
    if (typeof buyFeed === 'boolean') h.buyFeed = buyFeed;
    if (typeof trade === 'boolean') h.trade = trade;
    return { ok: true, events: [{ type: 'helperTasks', farmId: farm.id, name: h.name }] };
  },

  setHelperWage(state, data, farm, { name, wage }) {
    const h = findHelper(farm, name);
    if (!h) return fail('noHelper');
    if (!(wage >= 1 && wage <= 50)) return fail('badPrice');
    const before = h.wage;
    h.wage = roundMoney(wage);
    if (h.wage > before) h.satisfaction = Math.min(1, h.satisfaction + 0.1);
    return { ok: true, events: [{ type: 'helperWage', farmId: farm.id, name, wage: h.wage, expected: expectedWage(data, h) }] };
  },

  // ---------- ubezpieczenie ----------
  buyInsurance(state, data, farm) {
    if (!isUnlocked(data, farm, 'field')) return fail('locked');
    const cal = calendarOf(state.time.minute, data);
    const key = `${cal.year}-${cal.seasonIndex}`;
    if (farm.insurance === key) return fail('alreadyOwned');
    const price = data.weather.insurance.pricePerSeason;
    if (!canSpend(data, farm, price)) return fail('notEnoughCash', { needed: price });
    spend(farm, price, 'insurance');
    farm.insurance = key;
    return { ok: true, events: [{ type: 'insuranceBought', farmId: farm.id, price }] };
  },
};

/** Kategoria przychodu w statystykach (etap 5: ogródek, sad, pasieka osobno). */
/** Licznik sprzedanych słoików miodu (scenariusz „Pszczelarz z pasją”, statystyki). */
export function noteSold(data, farm, item, qty) {
  if (incomeCategory(data, item) === 'honey' && item.startsWith('honey')) farm.stats.honeyJarsSold = (farm.stats.honeyJarsSold ?? 0) + qty;
}

export function incomeCategory(data, item) {
  if (data.bees && (Object.values(data.bees.honeyTypes).some((t) => t.item === item) || item === 'wax' || item === 'pollen')) return 'honey';
  if (data.orchard && Object.values(data.orchard.kinds).some((k) => k.item === item)) return 'fruit';
  if (data.crops.crops[item]?.garden || ['radish', 'carrot', 'lettuce', 'parsley', 'strawberry'].includes(item)) return 'garden';
  return 'crops';
}

/** Sprzedaż płodów rolnych: town (zboże, siano, kiszonka), market (warzywa), shop (warzywa tanio). */
export function sellProduce(state, data, farm, { place, item, qty }) {
  if (!isPositiveInt(qty)) return fail('badQty');
  if ((farm.inventory[item] ?? 0) < qty) return fail('notEnoughItems');
  // etap 5.1: miasteczko = skup (zawsze czynny, każdy towar), targ = stragan po cenie rynkowej (trade.js)
  if (place === 'town' || place === 'skup') return sellToSkup(state, data, farm, item, qty);
  if (place === 'market') return tradeHandlers.marketList(state, data, farm, { item, qty });
  if (place !== 'shop') return fail('cannotSell');
  if (!(item in data.balance.shop.buys) || ['egg', 'eggPremium', 'eggGolden', 'oldHen', 'rooster', 'chick'].includes(item)) return fail('cannotSell');
  const total = roundMoney(qty * getPrice(state, data, 'shop', item, farm.id, 'sell'));
  takeItem(farm, item, qty);
  earn(farm, total, incomeCategory(data, item));
  noteSold(data, farm, item, qty);
  recordStat(state, data, farm, 'cropRevenue', total);
  recordBest(state, data, farm, 'biggestSale', total, data.items[item]?.name ?? item);
  return { ok: true, events: [{ type: 'sold', farmId: farm.id, place, item, qty, total }] };
}

/** Zakup paliwa, nawozu, siana, słomy (miasteczko) albo paliwa i nawozu w sklepie. */
export function buySupplies(state, data, farm, { item, qty, place = 'shop' }) {
  if (!isPositiveInt(qty)) return fail('badQty');
  let unit;
  if (place === 'town') {
    if (!isTownOpen(state, data)) return fail('townClosed');
    unit = data.town.sells[item] ?? null;
  } else unit = data.balance.shop.sells[item];
  if (!unit) return fail('cannotBuy');
  const total = roundMoney(unit * qty);
  if (!canSpend(data, farm, total)) return fail('notEnoughCash', { needed: total });
  spend(farm, total, item === 'fuel' ? 'fuel' : item === 'fertilizer' ? 'seeds' : 'feed');
  if (item === 'feed') farm.stats.feedBought += qty;
  farm.inventory[item] = Math.round(((farm.inventory[item] ?? 0) + qty) * 100) / 100;
  return { ok: true, events: [{ type: 'bought', farmId: farm.id, item, qty, total, place }] };
}

/** Mleko do zamówienia (najstarsze). */
export function takeMilkForOrder(farm, liters) {
  return takeMilk(farm, liters);
}

export { storeRoom, storeGroupOf, quickSalePrice, grainPrice, beastBreed, buildingDef, tractorReady, canSow };
