// Polecenia etapu 5: króliki, resztki dla świnki, pasieka, sad, stoisko przy drodze, ślimaki.
// Zasady jak w src/sim/commands.js: handler(state, data, farm, cmd) → { ok, events } | { ok: false, error }.
import { marketDef, animalGood } from '../goods.js';
import { canSpend, spend, earn, roundMoney } from '../economy.js';
import { addXp, markFirst, isUnlocked } from '../progression.js';
import { recordStat, recordBest } from '../stats.js';
import { canPlace } from '../land.js';
import { calendarOf, dayOf } from '../time.js';
import { isMarketOpen } from '../market.js';
import { isTownOpen } from '../farming/town.js';
import { findBuilding, findBeast, addToTrough, troughCapacity, shedFor } from '../farming/livestock.js';
import {
  createRabbit, rabbitBreed, rabbitSalePrice, removeRabbit, hutchFor, isRabbitHutch, rabbitsIn,
} from './rabbits.js';
import {
  maxColonies, freeHiveSlot, createColony, findHive, harvestHive, queenDef, recordQueenInBook, hiveHoney,
} from './apiary.js';
import { createTree, findTree, pickFruit, isRipe, treeKind } from './orchard.js';
import { useSlugPellets } from './village.js';
import { param } from '../params.js';
import { freePlaces } from '../capacity.js';
import { resolveEvent } from '../events/index.js';
import { placeStartBuilding, ruinRepairPrice } from '../starts.js';

const fail = (error, extra = {}) => ({ ok: false, error, ...extra });
const isPositiveInt = (n) => Number.isInteger(n) && n > 0;
const rarityRank = (data, id) => data.breeds.rarities.find((r) => r.id === id)?.rank ?? 0;

export const branchHandlers = {
  // ---------- króliki ----------
  /** Zakup królika: pospolite w sklepie, rasowe u hodowcy (szczebel Króliki: Rasy). */
  buyRabbit(state, data, farm, { breed = 'rabbitGrey', sex = 'f', buildingId = null }) {
    if (!isUnlocked(data, farm, 'rabbits')) return fail('locked');
    const br = rabbitBreed(data, breed);
    if (!br) return fail('unknownBreed');
    const S = data.rabbits.shop;
    let price = S.buy[breed];
    if (!price) {
      if (!isUnlocked(data, farm, 'rabbitBreeds') || br.rarity === 'legendary') return fail('locked');
      price = roundMoney(br.value * S.breederBuyFactor);
    }
    const b = buildingId ? findBuilding(farm, buildingId) : hutchFor(data, farm);
    if (!b || !isRabbitHutch(data, b)) return fail(buildingId ? 'unknownBuilding' : (farm.buildings ?? []).some((x) => isRabbitHutch(data, x)) ? 'shedFull' : 'noHutch');
    if (freePlaces(data, farm, b) < 1) return fail('shedFull'); // twardy limit (młode w drodze też zajmują miejsca)
    if (!canSpend(data, farm, price)) return fail('notEnoughCash', { needed: price });
    spend(farm, price, 'animals');
    const a = createRabbit(state, data, farm, b.id, { breed, role: sex === 'm' ? 'buck' : 'doe', origin: 'shop' });
    recordStat(state, data, farm, 'rabbitsBought');
    const events = [{ type: 'rabbitBought', farmId: farm.id, animalId: a.id, breed, price, buildingId: b.id, name: a.name }];
    markFirst(data, farm, 'rabbit', events);
    return { ok: true, events };
  },

  /**
   * Sprzedaż królików: place town (skup mięsa, w godzinach miasteczka), breeder (hodowca – tylko rasowe),
   * market (żywe na targu, gdy targ otwarty). animalIds – lista; młode do kitSellAgeDays nie idą.
   */
  sellRabbits(state, data, farm, { animalIds, place = 'town' }) {
    const ids = Array.isArray(animalIds) ? animalIds : [animalIds].filter(Boolean);
    if (!ids.length) return fail('unknownAnimal');
    // etap 5.1: skup (town) czynny zawsze; na targ króliki idą na stragan (marketList, item: 'rabbit')
    if (place === 'market' && !isMarketOpen(state)) return fail('marketClosed');
    if (!['town', 'breeder', 'market'].includes(place)) return fail('cannotSell');
    let total = 0;
    let n = 0;
    let lastError = null;
    for (const id of ids) {
      const a = findBeast(farm, id);
      if (!a || a.species !== 'rabbit') { lastError = 'unknownAnimal'; continue; }
      if (a.role === 'kit' && a.ageDays < data.rabbits.shop.kitSellAgeDays) { lastError = 'tooYoung'; continue; }
      const price = rabbitSalePrice(state, data, farm, a, place);
      if (price <= 0) { lastError = 'breederNotInterested'; continue; }
      removeRabbit(state, data, farm, a, 'sold', price);
      total += price;
      n += 1;
    }
    if (!n) return fail(lastError ?? 'unknownAnimal');
    total = roundMoney(total);
    earn(farm, total, 'rabbits');
    farm.stats.animalsSold += n;
    farm.stats.rabbitsSold = (farm.stats.rabbitsSold ?? 0) + n;
    recordStat(state, data, farm, 'rabbitsSold', n);
    recordBest(state, data, farm, 'biggestSale', total, `króliki ×${n}`);
    const events = [{ type: 'rabbitsSold', farmId: farm.id, qty: n, total, place }];
    addXp(data, farm, 'rabbitsSold', 1, events);
    markFirst(data, farm, 'rabbitSold', events);
    return { ok: true, events, qty: n, total };
  },

  /** Złap uciekiniera (zdarzenie „królik w kapuście sąsiada”). */
  catchRabbit(state, data, farm, { animalId }) {
    const a = findBeast(farm, animalId);
    if (!a || a.species !== 'rabbit' || !a.escaped) return fail('unknownAnimal');
    const events = [];
    const act = state.events.active.find((e) => e.defId === 'rabbitEscape' && e.animalId === animalId);
    if (act) {
      const r = resolveEvent(state, data, farm, act.id, 'catch', events);
      return r.ok ? { ok: true, events } : r;
    }
    a.escaped = null;
    events.push({ type: 'rabbitCaught', farmId: farm.id, animalId, name: a.name });
    addXp(data, farm, 'careTask', 2, events);
    return { ok: true, events };
  },

  // ---------- świnka: resztki od sąsiadów ----------
  collectScraps(state, data, farm, cmd) {
    const s = farm.scraps;
    if (!s?.buckets) return fail('noScraps');
    const b = cmd.buildingId ? findBuilding(farm, cmd.buildingId) : (farm.buildings ?? []).find((x) => data.buildings[x.type]?.species === 'pig');
    if (!b || data.buildings[b.type]?.species !== 'pig') return fail('noPigsty');
    // houseId: wiadra spod jednego domu (stuknięcie w dymek nad domem); bez – wszystkie naraz
    const houses = s.houses ?? [];
    const here = cmd.houseId ? houses.filter((h) => h === cmd.houseId).length : s.buckets;
    if (cmd.houseId && !here) return fail('noScraps');
    const room = troughCapacity(data, b) - b.trough;
    const per = data.livestock.pig.feeds.scraps.value;
    const n = Math.max(0, Math.min(here, Math.floor(room / per)));
    if (n <= 0) return fail('troughFull');
    addToTrough(data, b, 'pig', 'scraps', n);
    s.buckets -= n;
    for (let i = 0; i < n; i++) {
      const k = cmd.houseId ? houses.indexOf(cmd.houseId) : 0;
      if (k >= 0) houses.splice(k, 1);
    }
    const S = data.livestock.scraps;
    const rep = Math.min(S.maxRepPerDay - (s.rep ?? 0), S.rep * n);
    if (rep > 0) {
      farm.reputation = Math.min(100, Math.round((farm.reputation + rep) * 100) / 100);
      s.rep = (s.rep ?? 0) + rep;
    }
    farm.stats.scrapsCollected = (farm.stats.scrapsCollected ?? 0) + n;
    recordStat(state, data, farm, 'scraps', n);
    const events = [{ type: 'scrapsCollected', farmId: farm.id, buckets: n, buildingId: b.id, rep, houseId: cmd.houseId ?? null }];
    addXp(data, farm, 'careTask', 1, events);
    markFirst(data, farm, 'scraps', events);
    return { ok: true, events };
  },

  // ---------- pasieka ----------
  /** Pakiet pszczeli (rodzina z matką kraińską) do wolnego ula. */
  buyColony(state, data, farm, { queen = 'carnica' } = {}) {
    if (!isUnlocked(data, farm, 'bees')) return fail('locked');
    if ((farm.hives ?? []).length >= maxColonies(data, farm)) return fail('tooManyHives');
    const slot = freeHiveSlot(data, farm);
    if (!slot) return fail('noEmptyHive');
    const q = queenDef(data, queen);
    if (!q.shop && !isUnlocked(data, farm, 'queens')) return fail('locked');
    const price = roundMoney(data.bees.prices.colony + (queen === 'carnica' ? 0 : q.price));
    if (!canSpend(data, farm, price)) return fail('notEnoughCash', { needed: price });
    spend(farm, price, 'animals');
    const h = createColony(state, data, farm, slot, { queen });
    const events = [{ type: 'colonyBought', farmId: farm.id, hiveId: h.id, buildingId: slot.buildingId, price }];
    markFirst(data, farm, 'colony', events);
    return { ok: true, events };
  },

  /** Miodobranie: jeden ul albo wszystkie (hiveId: null). Z miodarką więcej miodu. */
  harvestHoney(state, data, farm, cmd) {
    if (!farm.upgrades?.beeSuit && !farm.bees?.noSuitOk) return fail('noBeeSuit');
    const hives = cmd.hiveId ? [findHive(farm, cmd.hiveId)].filter(Boolean) : farm.hives ?? [];
    if (!hives.length) return fail('noHives');
    const extractor = isUnlocked(data, farm, 'extractor');
    const events = [];
    let jars = 0;
    let lastError = null;
    for (const h of hives) {
      const r = harvestHive(state, data, farm, h, { extractor });
      if (r.error) { lastError = r.error; continue; }
      jars += r.jars;
      events.push({ type: 'honeyHarvested', farmId: farm.id, hiveId: h.id, jars: r.jars, item: r.item, honeyType: r.type, wax: r.wax, isNew: r.isNew });
    }
    if (!jars) return fail(lastError ?? 'noHoney');
    addXp(data, farm, 'honeyHarvested', 1, events);
    markFirst(data, farm, 'honey', events);
    return { ok: true, events, jars };
  },

  /** Dokarmianie syropem (jesień, zima): porcje z magazynu albo kupione od ręki. */
  feedBees(state, data, farm, { hiveId = null, portions = 1 }) {
    const F = data.bees.feeding;
    if (!F.seasons.includes(calendarOf(state.time.minute, data).season.id)) return fail('notFeedingSeason');
    const hives = hiveId ? [findHive(farm, hiveId)].filter(Boolean) : (farm.hives ?? []).filter((h) => h.stores < F.winterNeed);
    if (!hives.length) return fail(hiveId ? 'unknownHive' : 'storesFull');
    if (!isPositiveInt(portions)) return fail('badQty');
    let used = 0;
    for (const h of hives) {
      for (let i = 0; i < portions; i++) {
        if (h.stores >= data.bees.colony.maxStores) break;
        if ((farm.inventory.syrup ?? 0) >= 1) farm.inventory.syrup -= 1;
        else if (canSpend(data, farm, F.syrupCost)) spend(farm, F.syrupCost, 'feed');
        else return used ? { ok: true, events: [{ type: 'beesFed', farmId: farm.id, portions: used }] } : fail('notEnoughCash', { needed: F.syrupCost });
        h.stores = Math.round((h.stores + F.storesPerPortion) * 100) / 100;
        used += 1;
      }
    }
    if (!used) return fail('storesFull');
    farm.stats.careTasks += 1;
    const events = [{ type: 'beesFed', farmId: farm.id, portions: used }];
    addXp(data, farm, 'careTask', 1, events);
    return { ok: true, events };
  },

  /** Leczenie rodziny (jedno kliknięcie). */
  treatBees(state, data, farm, { hiveId = null }) {
    const sick = (farm.hives ?? []).filter((h) => h.sickUntil > state.time.minute && (!hiveId || h.id === hiveId));
    if (!sick.length) return fail('notSick');
    const price = roundMoney(data.bees.threats.treatCost * sick.length);
    if (!canSpend(data, farm, price)) return fail('notEnoughCash', { needed: price });
    spend(farm, price, 'vet');
    for (const h of sick) h.sickUntil = 0;
    return { ok: true, events: [{ type: 'beesTreated', farmId: farm.id, count: sick.length, price }] };
  },

  /** Zwężenie wylotka: chroni przed szerszeniami i myszami (latem trochę mniej miodu). */
  setEntrance(state, data, farm, { hiveId = null, reduced = true }) {
    const hives = hiveId ? [findHive(farm, hiveId)].filter(Boolean) : farm.hives ?? [];
    if (!hives.length) return fail('noHives');
    for (const h of hives) h.entranceReduced = Boolean(reduced);
    return { ok: true, events: [{ type: 'entranceSet', farmId: farm.id, reduced: Boolean(reduced), count: hives.length }] };
  },

  /** Przegląd ula: raz dziennie na ul; na kilka dni mniej rójek, widać miód, siłę i choroby. */
  inspectHive(state, data, farm, { hiveId }) {
    const I = data.bees.inspect;
    if (!farm.upgrades?.beeSuit) return fail('noBeeSuit');
    const h = findHive(farm, hiveId);
    if (!h) return fail('unknownHive');
    if (!I.seasons.includes(calendarOf(state.time.minute, data).season.id)) return fail('notInspectSeason');
    const today = dayOf(state.time.minute, data);
    if (h.inspectedDay === today) return fail('alreadyInspected');
    h.inspectedDay = today;
    h.calmUntil = state.time.minute + I.days * data.balance.time.minutesPerDay;
    h.mood = Math.max(0, Math.round(((h.mood ?? 0.8) - I.moodDrop * (farm.upgrades?.smoker ? 0.5 : 1)) * 1000) / 1000);
    farm.stats.careTasks += 1;
    const events = [{
      type: 'hiveInspected', farmId: farm.id, hiveId: h.id, honeyKg: Math.round(hiveHoney(h) * 10) / 10,
      strength: h.strength, stores: h.stores, sick: h.sickUntil > state.time.minute, swarmRisk: h.strength >= data.bees.swarm.minStrength,
    }];
    addXp(data, farm, 'hiveInspected', 1, events);
    markFirst(data, farm, 'inspect', events);
    return { ok: true, events };
  },

  /** Poidło dla pszczół – dolewanie wody. */
  waterBees(state, data, farm) {
    if (!(farm.hives ?? []).length) return fail('noHives');
    if ((farm.beeWater ?? 1) >= 0.95) return fail('beeWaterFull');
    farm.beeWater = 1;
    farm.stats.careTasks += 1;
    const events = [{ type: 'beesWatered', farmId: farm.id }];
    addXp(data, farm, 'careTask', 1, events);
    markFirst(data, farm, 'beeWater', events);
    return { ok: true, events };
  },

  /** Łapanie roju: do wolnego ula (albo rój ucieka). */
  catchSwarm(state, data, farm) {
    const s = farm.swarm;
    if (!s || state.time.minute < s.at) return fail('noSwarm');
    const slot = freeHiveSlot(data, farm);
    if (!slot || (farm.hives ?? []).length >= maxColonies(data, farm)) return fail('noEmptyHive');
    const h = createColony(state, data, farm, slot, { strength: s.strength, queen: s.queen, stores: 2, origin: 'swarm' });
    farm.swarm = null;
    for (const x of farm.hives) x.swarmAt = null;
    recordStat(state, data, farm, 'swarmsCaught');
    const events = [{ type: 'swarmCaught', farmId: farm.id, hiveId: h.id }];
    addXp(data, farm, 'swarmCaught', 1, events);
    markFirst(data, farm, 'swarm', events);
    return { ok: true, events };
  },

  /** Nowa matka w ulu (rasy od hodowcy – szczebel Pasieka: Rasy matek). */
  replaceQueen(state, data, farm, { hiveId, breed }) {
    const h = findHive(farm, hiveId);
    if (!h) return fail('unknownHive');
    const q = data.breeds.queens[breed];
    if (!q || q.rarity === 'legendary') return fail('unknownBreed');
    if (!q.shop && !isUnlocked(data, farm, 'queens')) return fail('locked');
    if (!canSpend(data, farm, q.price)) return fail('notEnoughCash', { needed: q.price });
    spend(farm, q.price, 'animals');
    h.queen = { breed, ageDays: 0 };
    const isNew = recordQueenInBook(state, data, farm, breed);
    return { ok: true, events: [{ type: 'queenReplaced', farmId: farm.id, hiveId, breed, isNew }] };
  },

  /** Pomocnik odmawia pracy (np. przy ulach bez stroju) – raz dziennie dymek z wyjaśnieniem. */
  helperRefuse(state, data, farm, { helperName, reason }) {
    const h = (farm.helpers ?? []).find((x) => x.name === helperName);
    if (!h) return fail('noHelper');
    const day = Math.floor(state.time.minute / data.balance.time.minutesPerDay);
    if (h.refusedDay === day) return { ok: true, events: [] };
    h.refusedDay = day;
    return { ok: true, events: [{ type: 'helperRefused', farmId: farm.id, name: h.name, reason }] };
  },

  /** Remont zrujnowanej stodoły (cecha działki ze świata): stodoła za ułamek ceny, bez szczebla drzewka. */
  repairRuin(state, data, farm, { featureId }) {
    const f = (farm.features ?? []).find((x) => x.id === featureId && x.type === 'ruinedBarn');
    if (!f) return fail('unknownBuilding');
    const price = ruinRepairPrice(data, f);
    if (!canSpend(data, farm, price)) return fail('notEnoughCash', { needed: price });
    spend(farm, price, 'build');
    farm.features = farm.features.filter((x) => x !== f);
    const kind = data.worldgen.features.defs.ruinedBarn.building;
    const b = placeStartBuilding(state, data, farm, kind, { plotId: f.plotId, x: f.x, z: f.z, rot: 0 });
    const events = [{ type: 'buildingBuilt', farmId: farm.id, buildingId: b.id, kind, price, repaired: true }];
    addXp(data, farm, 'buildingBuilt', 1, events);
    return { ok: true, events };
  },

  // ---------- sad ----------
  plantTree(state, data, farm, { kind, plotId, x, z }) {
    const K = treeKind(data, kind);
    if (!K) return fail('badCommand');
    if (!isUnlocked(data, farm, K.unlock)) return fail('locked');
    if (!['spring', 'autumn'].includes(calendarOf(state.time.minute, data).season.id)) return fail('notPlantingSeason');
    const sx = Math.round(x * 2) / 2;
    const sz = Math.round(z * 2) / 2;
    const place = canPlace(state, data, farm, { plotId, x: sx, z: sz, kind: 'tree' });
    if (!place.ok) return fail(place.reason);
    if (!canSpend(data, farm, K.sapling)) return fail('notEnoughCash', { needed: K.sapling });
    spend(farm, K.sapling, 'build');
    const t = createTree(state, data, farm, { kind, plotId, x: sx, z: sz });
    const events = [{ type: 'treePlanted', farmId: farm.id, treeId: t.id, kind }];
    addXp(data, farm, 'treePlanted', 1, events);
    markFirst(data, farm, 'tree', events);
    return { ok: true, events };
  },

  /** Przycinanie (zima/wiosna): w tym roku większy plon. */
  pruneTrees(state, data, farm, { treeIds = null } = {}) {
    if (!isUnlocked(data, farm, 'orchard')) return fail('locked');
    const cal = calendarOf(state.time.minute, data);
    if (!data.orchard.pruneSeasons.includes(cal.season.id)) return fail('notPruneSeason');
    const trees = (treeIds ? treeIds.map((id) => findTree(farm, id)) : farm.trees ?? []).filter((t) => t && treeKind(data, t.kind)?.yieldKg && t.pruned !== cal.year);
    if (!trees.length) return fail('nothingToPrune');
    for (const t of trees) t.pruned = cal.year;
    farm.stats.careTasks += 1;
    const events = [{ type: 'treesPruned', farmId: farm.id, count: trees.length }];
    addXp(data, farm, 'careTask', 1, events);
    return { ok: true, events };
  },

  pickFruit(state, data, farm, { treeIds = null } = {}) {
    if (!isUnlocked(data, farm, 'orchard')) return fail('locked');
    const trees = (treeIds ? treeIds.map((id) => findTree(farm, id)) : farm.trees ?? []).filter((t) => t && isRipe(t));
    if (!trees.length) return fail('notReady');
    const out = pickFruit(state, data, farm, trees);
    const events = [{ type: 'fruitPicked', farmId: farm.id, items: out, trees: trees.length }];
    addXp(data, farm, 'bedHarvested', 1, events);
    markFirst(data, farm, 'fruit', events);
    return { ok: true, events };
  },

  // ---------- stoisko przy drodze ----------
  stockStand(state, data, farm, { item, qty }) {
    const stand = (farm.buildings ?? []).find((b) => b.type === 'roadStand');
    if (!stand) return fail('noStand');
    if (!isPositiveInt(qty)) return fail('badQty');
    if (!marketDef(data, item) || animalGood(data, item)) return fail('cannotSell');
    if ((farm.inventory[item] ?? 0) < qty) return fail('notEnoughItems');
    farm.stand = farm.stand ?? { items: {}, earned: 0 };
    const kinds = Object.entries(farm.stand.items).filter(([k, q]) => q > 0 && k !== item).length;
    if (kinds >= data.buildings.roadStand.levels[0].slots) return fail('standFull');
    const n = Math.min(qty, data.balance.stand.maxPerSlot - (farm.stand.items[item] ?? 0));
    if (n <= 0) return fail('standFull');
    farm.inventory[item] -= n;
    farm.stand.items[item] = (farm.stand.items[item] ?? 0) + n;
    return { ok: true, events: [{ type: 'standStocked', farmId: farm.id, item, qty: n }] };
  },

  unstockStand(state, data, farm, { item }) {
    const q = farm.stand?.items?.[item] ?? 0;
    if (q <= 0) return fail('notEnoughItems');
    farm.stand.items[item] = 0;
    farm.inventory[item] = (farm.inventory[item] ?? 0) + q;
    return { ok: true, events: [{ type: 'standEmptied', farmId: farm.id, item, qty: q }] };
  },

  // ---------- ogródek ----------
  useSlugPellets(state, data, farm) {
    const r = useSlugPellets(state, data, farm);
    if (r.error) return fail(r.error);
    return { ok: true, events: [{ type: 'slugPelletsUsed', farmId: farm.id, until: r.until }] };
  },
};

export { hiveHoney, rarityRank, shedFor, param };
