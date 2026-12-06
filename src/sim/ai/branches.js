// Boty w nowych gałęziach (etap 5): ogródek, króliki, świnka na resztkach, pasieka, sad, stoisko.
// Te same polecenia co gracz – tylko przez exec (dispatch). Wspólne dla botów-sąsiadów i gracza-bota z npm run sim.
// Kolejność szczebli drzewka: najpierw z danych startu (starts.json → starts.*.aiRungs), potem z profilu (ai.json).
import { calendarOf } from '../time.js';
import { isUnlocked } from '../progression.js';
import { findFreeSpot, findGardenSpot } from '../land.js';
import { cropDef, canSow } from '../farming/fields.js';
import { isTownOpen } from '../farming/town.js';
import { isMarketOpen, marketPrice } from '../market.js';
import { marketDef } from '../goods.js';
import { skupPrice, animalsForSale } from '../trade.js';
import { hiveHoney, maxColonies, freeHiveSlot, forageSources } from '../branches/apiary.js';
import { scenarioForbidsBranch } from '../scenarios.js';
import { rungDef } from '../progression.js';
import { allRabbits, rabbitsIn, isRabbitHutch } from '../branches/rabbits.js';
import { isRipe, treeKind } from '../branches/orchard.js';
import { gardenBedLimit, gardenBedCount } from '../farming/commands.js';
import { careLivestock, farmingActive } from './farming.js';
import { canRound } from './automation.js';
import { hasDevice, deviceFor } from '../automation.js';

const HONEY = ['honeyRapeseed', 'honeyLime', 'honeyBuckwheat', 'honeyAcacia', 'honeyMulti', 'honeyDew'];

/** Kolejność kupowania szczebli: start → profil (profil wszechstronny: profil → start). */
export function rungOrder(state, data, farm, p) {
  const start = data.starts?.starts?.[farm.development?.start];
  const lists = p.developmentFirst ? [p.development, start?.aiRungs] : [start?.aiRungs, p.development];
  // scenariusz może zabraniać gałęzi (gracz-bot ich nie próbuje)
  const forbidden = (id) => farm.ownerType === 'player' && scenarioForbidsBranch(state, data, rungDef(data, id)?.branch?.id);
  return [...new Set(lists.flatMap((l) => l ?? []))].filter((id) => !forbidden(id));
}

function gardenCrops(data) {
  return Object.entries(data.crops.crops).filter(([, c]) => !c.fieldOnly).map(([id]) => id);
}

/** Najlepsza roślina na grządkę teraz: szybka i dobrze płatna (wartość plonu na dzień). */
function bestGardenCrop(state, data, farm, bed) {
  let best = null;
  let bestScore = 0;
  for (const id of gardenCrops(data)) {
    const c = cropDef(data, id);
    if (!canSow(state, data, id, state.time.minute, bed)) continue;
    if (bed.patch && id !== 'potato') continue;
    const it = c.item ?? id;
    const price = marketDef(data, it)?.basePrice ?? data.balance.shop.buys[it] ?? 0.2;
    // dynia jest na dożynki (wielka sztuka), nie na co dzień
    const score = id === 'pumpkin' ? 0 : (c.yield * price) / Math.max(1, c.growDays ?? 6);
    if (score > bestScore) { best = id; bestScore = score; }
  }
  return best;
}

function garden(state, data, farm, p, exec, free) {
  const fid = farm.id;
  const beds = (farm.beds ?? []).filter((b) => b.garden);
  if (!beds.length && !isUnlocked(data, farm, 'garden')) return;
  if (beds.length && !farm.upgrades.wateringCan && free() > data.balance.shop.sells.wateringCan + 20) exec({ type: 'buyUpgrade', farmId: fid, item: 'wateringCan' });
  // nowe grządki, póki jest miejsce i pieniądze
  // profil może ograniczyć ogródek (ai.json → gardenBedsMax), żeby pieniądze szły w pole albo oborę
  const maxBeds = Math.min(gardenBedLimit(data, farm), p.gardenBedsMax ?? Infinity);
  if (isUnlocked(data, farm, 'garden') && gardenBedCount(farm) < maxBeds && free() > 25) {
    const spot = findGardenSpot(state, data, farm);
    if (spot) exec({ type: 'buildBed', farmId: fid, ...spot, garden: true });
  }
  if (maxBeds > 0 && isUnlocked(data, farm, 'greenhouse') && !farm.buildings.some((b) => b.type === 'greenhouse') && free() > data.buildings.greenhouse.levels[0].cost + 40) {
    const spot = findFreeSpot(state, data, farm, 1, 'greenhouse');
    if (spot) exec({ type: 'build', farmId: fid, kind: 'greenhouse', ...spot });
  }
  const queued = new Set((farm.work?.queue ?? []).map((t) => t.bedId));
  const by = (pred) => (farm.beds ?? []).filter((b) => b.garden && !queued.has(b.id) && pred(b)).map((b) => b.id);
  const ready = by((b) => b.crop && b.growth >= 1);
  if (ready.length) exec({ type: 'fieldWork', farmId: fid, bedIds: ready, action: 'harvest' });
  const dry = by((b) => b.crop && b.growth < 1 && b.moisture < 0.45);
  if (dry.length) exec({ type: 'fieldWork', farmId: fid, bedIds: dry, action: 'water', method: 'hand' });
  const weedy = by((b) => b.crop && b.weeds > 0.3);
  if (weedy.length) exec({ type: 'fieldWork', farmId: fid, bedIds: weedy, action: 'weed' });
  const toPlow = by((b) => !b.crop && b.soil !== 'plowed');
  if (toPlow.length) exec({ type: 'fieldWork', farmId: fid, bedIds: toPlow, action: 'plow' });
  // dynia na dożynkowy konkurs (siana wczesną wiosną, gotowa na dożynki): jedna grządka, gdy bot startuje w konkursach
  const wantPumpkin = p.contest && !(farm.pumpkins ?? []).length && !(farm.beds ?? []).some((b) => b.crop === 'pumpkin');
  for (const b of (farm.beds ?? []).filter((x) => x.garden && !x.crop && x.soil === 'plowed' && !queued.has(x.id))) {
    let crop = bestGardenCrop(state, data, farm, b);
    if (wantPumpkin && !b.patch && canSow(state, data, 'pumpkin', state.time.minute, b) && !(farm.beds ?? []).some((x) => x.crop === 'pumpkin')) crop = 'pumpkin';
    if (crop && free() > 3) exec({ type: 'fieldWork', farmId: fid, bedIds: [b.id], action: 'sow', crop });
  }
  // ślimaki: granulat po deszczu, jeśli jest sałata/kapusta
  if ((farm.beds ?? []).some((b) => b.garden && b.crop && cropDef(data, b.crop)?.slugs) && (farm.slugGuardUntil ?? 0) < state.time.minute && state.weather?.today?.type === 'rain') {
    if ((farm.inventory.slugPellets ?? 0) < 1 && free() > 10) exec({ type: 'buy', farmId: fid, item: 'slugPellets', qty: 1 });
    exec({ type: 'useSlugPellets', farmId: fid });
  }
}

function rabbits(state, data, farm, p, exec, free) {
  const fid = farm.id;
  const hutches = farm.buildings.filter((b) => isRabbitHutch(data, b));
  if (!hutches.length) {
    if (isUnlocked(data, farm, 'rabbits') && p.rabbits !== false && free() > data.buildings.hutch.levels[0].cost + 40) {
      const spot = findFreeSpot(state, data, farm, 1, 'hutch');
      if (spot) exec({ type: 'build', farmId: fid, kind: 'hutch', ...spot });
    }
    return;
  }
  const all = allRabbits(farm);
  // para do rozrodu
  if (!all.some((a) => a.role === 'doe') && free() > 30) exec({ type: 'buyRabbit', farmId: fid, sex: 'f' });
  if (!all.some((a) => a.role === 'buck') && free() > 30) exec({ type: 'buyRabbit', farmId: fid, sex: 'm' });
  // siano na zapas (karmienie robi wspólna obsługa budynków)
  if ((farm.inventory.hay ?? 0) < 3 && free() > 10) exec({ type: 'buy', farmId: fid, item: 'hay', qty: 4 });
  // rozbudowa klatek
  for (const h of hutches) {
    const next = data.buildings[h.type].levels[h.level];
    if (next && isUnlocked(data, farm, next.unlock) && free() > next.cost + 50 && rabbitsIn(farm, h.id).length >= data.buildings[h.type].levels[h.level - 1].capacity * 0.8) {
      exec({ type: 'upgradeBuilding', farmId: fid, buildingId: h.id });
    }
  }
  // sprzedaż młodych (skup w miasteczku – czynny zawsze): trzymamy stado rozrodcze, reszta idzie, zanim zrobi się ciasno
  // (w dzień targowy część młodych bot wystawia na targu – aiBranchesSell)
  const cap = hutches.reduce((s, h) => s + data.buildings[h.type].levels[h.level - 1].capacity, 0);
  const keepDoes = Math.max(2, Math.floor(cap / 6));
  const does = all.filter((a) => a.role === 'doe');
  const sellable = all.filter((a) => (a.role === 'kit' && a.ageDays >= data.rabbits.shop.kitSellAgeDays) || (a.role === 'doe' && does.indexOf(a) >= keepDoes));
  const over = all.length - Math.floor(cap * 0.7);
  const n = Math.max(over, sellable.filter((a) => a.role !== 'kit' || a.ageDays >= data.rabbits.adultDays - 1).length);
  const sell = sellable.sort((x, y) => y.ageDays - x.ageDays).slice(0, Math.max(0, n)).map((a) => a.id);
  if (sell.length) exec({ type: 'sellRabbits', farmId: fid, animalIds: sell, place: 'town' });
}

function pigs(state, data, farm, p, exec, free) {
  const fid = farm.id;
  const pen = farm.buildings.find((b) => b.type === 'pigPen');
  if (!pen) {
    // zagroda dla świnki: resztki od sąsiadów to darmowa pasza
    const cost = data.buildings.pigPen.levels[0].cost + data.livestock.shop.piglet.whitePig;
    if (isUnlocked(data, farm, 'pigPen') && p.pigs !== false && !farm.buildings.some((b) => data.buildings[b.type]?.species === 'pig') && free() > cost + 40) {
      const spot = findFreeSpot(state, data, farm, 1, 'pigPen');
      if (spot) exec({ type: 'build', farmId: fid, kind: 'pigPen', ...spot });
    }
    return;
  }
  const herd = farm.livestock.filter((a) => a.buildingId === pen.id);
  if (isTownOpen(state, data)) {
    for (const a of herd) if (a.role === 'fattener' && a.weight >= data.livestock.pig.targetWeight * 0.95) exec({ type: 'sellLivestock', farmId: fid, animalId: a.id });
    const left = farm.livestock.filter((a) => a.buildingId === pen.id).length;
    const cap = data.buildings.pigPen.levels[pen.level - 1].capacity;
    const price = data.livestock.shop.piglet.whitePig;
    for (let i = left; i < cap && free() > price + 20; i++) if (!exec({ type: 'buyLivestock', farmId: fid, kind: 'piglet', buildingId: pen.id })?.ok) break;
  }
}

function bees(state, data, farm, p, exec, free) {
  const fid = farm.id;
  if (!isUnlocked(data, farm, 'bees')) return;
  const B = data.bees;
  const season = calendarOf(state.time.minute, data).season.id;
  if (!farm.upgrades.beeSuit && free() > data.balance.shop.sells.beeSuit + 20) exec({ type: 'buyUpgrade', farmId: fid, item: 'beeSuit' });
  // nowe ule i rodziny (wiosną i latem): zawsze jeden pusty ul w zapasie na rój, potem pakiety pszczele
  const want = Math.min(maxColonies(data, farm), p.hives ?? 6);
  if (['spring', 'summer'].includes(season) && farm.hives.length < want) {
    const hiveCost = data.buildings.hive.levels[0].cost;
    if (!freeHiveSlot(data, farm) && free() > hiveCost + 10) {
      const spot = findFreeSpot(state, data, farm, 1, 'hive');
      if (spot) exec({ type: 'build', farmId: fid, kind: 'hive', ...spot });
    }
    if (freeHiveSlot(data, farm) && free() > B.prices.colony + 20) exec({ type: 'buyColony', farmId: fid });
  }
  if (!farm.hives.length) return;
  // poidło i przegląd uli (co 2 dni każdy ul, w sezonie rójek częściej – świeży przegląd mniej rójek)
  if ((farm.beeWater ?? 1) < 0.6 && !canRound(data, farm, p)) exec({ type: 'waterBees', farmId: fid });
  const today = Math.floor(state.time.minute / data.balance.time.minutesPerDay) + 1;
  if (B.inspect.seasons.includes(season) && farm.upgrades.beeSuit) {
    // siatka antyrojowa (etap 5.1) – rójki rzadsze, więc przegląd wystarczy co 3 dni także w sezonie rójek
    const every = B.swarm.seasons.includes(season) && !hasDevice(farm, 'apiary', 'swarmNet') ? 1 : 3;
    for (const h of farm.hives) if (today - (h.inspectedDay ?? -99) >= every) exec({ type: 'inspectHive', farmId: fid, hiveId: h.id });
  }
  // miodobranie: gdy w nadstawkach dość miodu (słoiki dokupujemy)
  if (B.harvest.seasons.includes(season) && farm.upgrades.beeSuit) {
    // każdy ul osobno: odbieramy, gdy w okolicy zaczyna kwitnąć coś innego niż to, z czego jest miód w nadstawce
    // (wtedy miód ma czysty rodzaj – rzepakowy, akacjowy, lipowy…), albo gdy nadstawka jest pełna
    const src = forageSources(state, data, farm, season, calendarOf(state.time.minute, data).dayInSeason);
    const top = Object.entries(src).sort((a, b) => b[1] - a[1])[0]?.[0];
    const ready = farm.hives.filter((h) => {
      const kg = hiveHoney(h);
      if (kg < B.harvest.minKg) return false;
      const main = Object.entries(h.honey ?? {}).sort((a, b) => b[1] - a[1])[0]?.[0];
      return main !== top || kg >= B.harvest.minKg * 4 || season === 'autumn';
    });
    if (ready.length) {
      const kg = ready.reduce((s, h) => s + hiveHoney(h), 0);
      const jars = Math.ceil(kg) - (farm.inventory.jar ?? 0);
      if (jars > 0 && free() > jars * B.prices.jar) exec({ type: 'buy', farmId: fid, item: 'jar', qty: jars });
      for (const h of ready) exec({ type: 'harvestHoney', farmId: fid, hiveId: h.id });
    }
  }
  if (B.feeding.seasons.includes(season)) {
    for (const h of farm.hives) {
      if (h.stores < B.feeding.winterNeed && free() > B.feeding.syrupCost && !deviceFor(data, farm, 'apiary', 'feedBees')) exec({ type: 'feedBees', farmId: fid, hiveId: h.id, portions: Math.ceil((B.feeding.winterNeed - h.stores) / B.feeding.storesPerPortion) });
    }
  }
  if (B.threats.miceSeasons.includes(season)) for (const h of farm.hives) if (!h.entranceReduced) exec({ type: 'setEntrance', farmId: fid, hiveId: h.id, reduced: true });
  for (const h of farm.hives) if (h.sickUntil > state.time.minute && free() > B.threats.treatCost) exec({ type: 'treatBees', farmId: fid, hiveId: h.id });
  if (farm.swarm) exec({ type: 'catchSwarm', farmId: fid });
}

function orchard(state, data, farm, p, exec, free) {
  const fid = farm.id;
  if (farm.trees?.some((t) => isRipe(t))) exec({ type: 'pickFruit', farmId: fid });
  const season = calendarOf(state.time.minute, data).season.id;
  if (data.orchard.pruneSeasons.includes(season) && farm.trees?.some((t) => treeKind(data, t.kind)?.yieldKg && t.pruned !== calendarOf(state.time.minute, data).year)) exec({ type: 'pruneTrees', farmId: fid });
  const beesFirst = isUnlocked(data, farm, 'bees') && (farm.hives?.length ?? 0) < Math.min(maxColonies(data, farm), 4);
  if (isUnlocked(data, farm, 'orchard') && !beesFirst && ['spring', 'autumn'].includes(season) && (farm.trees?.length ?? 0) < (p.trees ?? 6)) {
    const kind = (farm.hives?.length && isUnlocked(data, farm, 'saplings')) ? 'lime' : 'apple';
    const K = treeKind(data, kind);
    if (free() > K.sapling + 40) {
      const spot = findFreeSpot(state, data, farm, 1, 'tree');
      if (spot) exec({ type: 'plantTree', farmId: fid, kind, ...spot });
    }
  }
}

/** Sprzedaż płodów nowych gałęzi: targ (gdy otwarty), miasteczko, sklep; stoisko przy drodze. */
export function aiBranchesSell(state, data, farm, p, exec, atMarket = false) {
  const fid = farm.id;
  const reservedFor = (item) => state.orders.active.filter((o) => o.takenBy === fid && o.item === item).reduce((s, o) => s + o.qty, 0);
  const rabbitFood = new Set(['carrot', 'lettuce', 'parsley', 'radish']);
  const cal = calendarOf(state.time.minute, data);
  const contestHoney = p.contest && ['spring', 'summer'].includes(cal.season.id) ? HONEY.find((i) => (farm.inventory[i] ?? 0) > 0) : null; // Święto miodu jest latem
  const beforeDozynki = cal.season.id !== 'winter' && !(cal.season.id === 'autumn' && cal.dayInSeason > 3);
  const keep = (item) => reservedFor(item)
    + (rabbitFood.has(item) && allRabbits(farm).length ? 4 : 0)
    + (item === 'potato' && farm.livestock.some((a) => a.species === 'pig') ? 30 : 0)
    + (item === 'pumpkin' && p.contest && beforeDozynki ? 1 : 0)
    + (item === contestHoney ? 1 : 0); // jeden słoik na Święto miodu
  const produce = [...gardenCrops(data).map((id) => cropDef(data, id).item ?? id), ...Object.values(data.orchard.kinds).map((k) => k.item).filter(Boolean), ...HONEY, 'wax', 'pollen'];
  const priceFactor = p.marketPriceFactor ?? 1;
  for (const item of [...new Set(produce)]) {
    const qty = Math.floor((farm.inventory[item] ?? 0) - keep(item));
    if (qty <= 0) continue;
    if (atMarket && isMarketOpen(state) && marketDef(data, item)) {
      // etap 5.1: towar na stragan (jak jajka); nie zbijamy ceny – najwyżej tyle, ile dziś kupią
      const m = state.market.items[item];
      const n = Math.max(1, Math.min(qty, Math.ceil((m?.demandToday ?? qty) - (m?.soldToday ?? 0))));
      const P = marketPrice(state, data, item);
      if (P > 0) exec({ type: 'marketList', farmId: fid, item, qty: n, price: Math.max(0.05, Math.round(P * priceFactor * 100) / 100) });
      continue;
    }
    // miód trzyma się długo – czekamy na targ; warzywa i owoce psują się, więc sprzedajemy od ręki – tam, gdzie płacą więcej
    if (HONEY.includes(item) || item === 'wax') continue;
    const shop = data.balance.shop.buys[item] ?? 0;
    if (skupPrice(state, data, farm, item) >= shop) exec({ type: 'skupSell', farmId: fid, item, qty });
    else exec({ type: 'sell', farmId: fid, place: 'shop', item, qty });
  }
  // młode króliki: część na targ (dzieci kupują żywe), reszta czeka na skup
  if (atMarket && isMarketOpen(state)) {
    const kits = animalsForSale(data, farm, 'rabbit').filter((a) => a.role === 'kit').length;
    const m = state.market.items.rabbit;
    const n = Math.min(Math.floor(kits / 2), Math.max(0, Math.ceil((m?.demandToday ?? 0) / 3 - (m?.soldToday ?? 0))));
    if (n > 0) exec({ type: 'marketList', farmId: fid, item: 'rabbit', qty: n, price: Math.round(marketPrice(state, data, 'rabbit') * priceFactor * 100) / 100 });
  }
  // stoisko przy drodze: wystawiamy miód
  const stand = farm.buildings.find((b) => b.type === 'roadStand');
  if (stand) for (const item of HONEY) if ((farm.inventory[item] ?? 0) > 2) exec({ type: 'stockStand', farmId: fid, item, qty: Math.floor(farm.inventory[item] / 2) });
}

/** Codzienny obchód nowych gałęzi. */
export function aiBranchesDaily(state, data, farm, p, exec, free) {
  // najpierw resztki od sąsiadów (darmowa pasza), dopiero potem dosypujemy do koryta
  const pen = farm.buildings.find((b) => b.type === 'pigPen');
  if (pen) collectScrapsByHouse(farm, pen, exec);
  // zagroda świnki i klatki królików: woda, sprzątanie, pasza (u rolników robi to obchód pola)
  if (!farmingActive(data, farm, p)) careLivestock(state, data, farm, p, exec);
  garden(state, data, farm, p, exec, free);
  rabbits(state, data, farm, p, exec, free);
  pigs(state, data, farm, p, exec, free);
  bees(state, data, farm, p, exec, free);
  orchard(state, data, farm, p, exec, free);
  if (isUnlocked(data, farm, 'roadStand') && !farm.buildings.some((b) => b.type === 'roadStand') && Object.keys(farm.honeyTypes ?? {}).length && free() > data.buildings.roadStand.levels[0].cost + 50) {
    const spot = findFreeSpot(state, data, farm, 1, 'roadStand');
    if (spot) exec({ type: 'build', farmId: farm.id, kind: 'roadStand', ...spot });
  }
  // ruina stodoły – tani remont
  const ruin = (farm.features ?? []).find((f) => f.type === 'ruinedBarn' && f.rect);
  if (ruin && free() > 120) exec({ type: 'repairRuin', farmId: farm.id, featureId: ruin.id });
  aiBranchesSell(state, data, farm, p, exec, false);
}

/** Południowy obchód: rój (trzeba złapać w kilka godzin), resztki, podlewanie w upał. */
export function aiBranchesNoon(state, data, farm, p, exec) {
  if (farm.swarm) exec({ type: 'catchSwarm', farmId: farm.id });
  const pen = farm.buildings.find((b) => b.type === 'pigPen' || data.buildings[b.type]?.species === 'pig');
  if (pen && farm.scraps?.buckets && canRound(data, farm, p)) exec({ type: 'farmRound', farmId: farm.id }); // etap 5.1: obchód zbiera resztki ze wszystkich domów
  else if (pen) collectScrapsByHouse(farm, pen, exec);
}

/** Resztki dom po domu – jak gracz stukający w dymki nad domami. */
function collectScrapsByHouse(farm, pen, exec) {
  for (const houseId of [...new Set(farm.scraps?.houses ?? [])]) {
    if (!exec({ type: 'collectScraps', farmId: farm.id, buildingId: pen.id, houseId })?.ok) break;
  }
}

export { gardenCrops };
