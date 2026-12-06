// Polecenia. Każda akcja to obiekt z `type` i `farmId`, np.
//   { type: 'sell', farmId: 'farm1', place: 'shop', item: 'egg', qty: 10 }
// Gracz, boty i pomocnik używają DOKŁADNIE tych samych poleceń i reguł.
// Handler zwraca { ok: true, events } albo { ok: false, error: 'kod' } (tłumaczenia: src/ui/texts.js).
import { getPrice, canSpend, spend, earn, roundMoney, buildPrice } from './economy.js';
import {
  findFarm, findCoop, findAnimal, coopHasRoom, createAnimal, createCoop, removeAnimal, roostersIn,
} from './state.js';
import { addXp, markFirst, isUnlocked, canLearnSkill, skillNode, canBuyRung, rungDef } from './progression.js';
import { shopEggRoom, recordShopEggs, isMarketOpen, marketPrice } from './market.js';
import { feederCapacity, isCoopSick, takeEggsForBrooding, startBrood, isOld, maxBroodEggs, nurseryRoom } from './animals.js';
import { resolveEvent } from './events/index.js';
import { resolveDifficulty, param } from './params.js';
import { eggClassOf, rarityOf, rarityRank } from './breeds.js';
import { recordStat, recordBest } from './stats.js';
import { canPlace, plotPrice, plotOwner, auctionMinBid, plotDef } from './land.js';
import { canFulfill, animalsForOrder, PRODUCE_ITEMS, LIVESTOCK_ORDER_ITEMS, takeProduce, completeOrder } from './orders.js';
import { removeRabbit } from './branches/rabbits.js';
import { removeBeast } from './farming/livestock.js';
import { farmingHandlers, sellProduce, buySupplies, noteSold } from './farming/commands.js';
import { branchHandlers } from './branches/commands.js';
import { holdingHandlers } from './holding.js';
import { enqueueTask } from './farming/work.js';
import { findBed } from './farming/fields.js';
import { scenarioForbidsBranch, payDebt as payScenarioDebt } from './scenarios.js';

const fail = (error, extra = {}) => ({ ok: false, error, ...extra });
const isPositiveInt = (n) => Number.isInteger(n) && n > 0;
const MPD = (data) => data.balance.time.minutesPerDay;
const EGG_ITEMS = ['egg', 'eggPremium', 'eggGolden'];

function anySick(farm, minute) {
  return farm.coops.some((c) => isCoopSick(c, minute));
}

function coopFor(farm, data, coopId) {
  if (coopId) return findCoop(farm, coopId);
  return farm.coops.find((c) => coopHasRoom(farm, c, data)) ?? null;
}

/** Zwierzę opuszcza gospodarstwo za pieniądze (sklep, kolekcjoner, zamówienie). */
function sellAway(state, data, farm, a, total, reason, category = 'animals') {
  removeAnimal(state, data, farm, a, reason, total);
  earn(farm, total, category);
  farm.stats.animalsSold += 1;
  recordBest(state, data, farm, 'priciestAnimalSold', total, a.name);
  recordBest(state, data, farm, 'biggestSale', total, a.name);
}

export const commandHandlers = {
  collectEggs(state, data, farm, { coopId }) {
    const coop = findCoop(farm, coopId);
    if (!coop) return fail('unknownCoop');
    const count = coop.nest.length;
    if (count === 0) return fail('nestEmpty');
    const byClass = {};
    for (const e of coop.nest) {
      const cls = eggClassOf(data, e.breed ?? 'white');
      byClass[cls] = (byClass[cls] ?? 0) + 1;
      farm.inventory[cls] = (farm.inventory[cls] ?? 0) + 1;
    }
    coop.nest = [];
    farm.stats.eggsCollected += count;
    recordStat(state, data, farm, 'eggsCollected', count);
    const events = [{ type: 'eggsCollected', farmId: farm.id, coopId, count, byClass }];
    addXp(data, farm, 'eggCollected', count, events);
    markFirst(data, farm, 'collectEggs', events);
    return { ok: true, events };
  },

  fillFeeder(state, data, farm, { coopId, bags }) {
    const coop = findCoop(farm, coopId);
    if (!coop) return fail('unknownCoop');
    if (bags !== undefined && !isPositiveInt(bags)) return fail('badQty');
    const perBag = data.balance.feed.portionsPerBag;
    const fit = Math.floor((feederCapacity(data, farm, coop) - coop.feeder) / perBag + 1e-9);
    if (fit <= 0) return fail('feederFull');
    if (farm.inventory.feed <= 0) return fail('noFeed');
    const used = Math.min(bags ?? fit, fit, farm.inventory.feed);
    farm.inventory.feed -= used;
    coop.feeder = Math.round((coop.feeder + used * perBag) * 100) / 100;
    const events = [{ type: 'feederFilled', farmId: farm.id, coopId, bags: used, portions: coop.feeder }];
    markFirst(data, farm, 'fillFeeder', events);
    return { ok: true, events };
  },

  /** Napełnienie poidła (woda ze studni – za darmo). */
  refillWater(state, data, farm, { coopId }) {
    const coop = findCoop(farm, coopId);
    if (!coop) return fail('unknownCoop');
    if (coop.water >= 0.95) return fail('waterFull');
    coop.water = 1;
    farm.stats.careTasks += 1;
    const events = [{ type: 'waterRefilled', farmId: farm.id, coopId }];
    addXp(data, farm, 'careTask', 1, events);
    return { ok: true, events };
  },

  /** Sprzątanie kurnika: świeża słoma (drobny koszt). */
  cleanCoop(state, data, farm, { coopId }) {
    const coop = findCoop(farm, coopId);
    if (!coop) return fail('unknownCoop');
    if (coop.dirt < 0.15) return fail('alreadyClean');
    const cost = data.balance.coopCare.cleanStrawCost;
    if (!canSpend(data, farm, cost, { credit: true })) return fail('notEnoughCash');
    spend(farm, cost, 'care');
    coop.dirt = 0;
    farm.stats.careTasks += 1;
    const events = [{ type: 'coopCleaned', farmId: farm.id, coopId }];
    addXp(data, farm, 'careTask', 1, events);
    markFirst(data, farm, 'clean', events);
    return { ok: true, events };
  },

  /** Sprzedaż jajek w sklepie (zwykłe – z limitem, rasowe – osobny limit, złote – bez limitu). */
  sell(state, data, farm, cmd) {
    const { place = 'shop', item, qty } = cmd;
    if (!EGG_ITEMS.includes(item)) return sellProduce(state, data, farm, { place, item, qty });
    if (place !== 'shop') return fail('cannotSell');
    if (!isPositiveInt(qty)) return fail('badQty');
    if ((farm.inventory[item] ?? 0) < qty) return fail('notEnoughItems');
    let n = qty;
    if (item === 'egg') {
      const room = shopEggRoom(state, data, farm);
      if (room <= 0) return fail('shopLimit');
      n = Math.min(qty, room);
      recordShopEggs(state, farm, n);
    } else if (item === 'eggPremium') {
      const sold = state.market.shop.premiumByFarm?.[farm.id] ?? 0;
      const room = data.balance.shop.premiumEggDailyLimit - sold;
      if (room <= 0) return fail('shopLimit');
      n = Math.min(qty, room);
      state.market.shop.premiumByFarm = { ...(state.market.shop.premiumByFarm ?? {}), [farm.id]: sold + n };
    }
    const total = roundMoney(getPrice(state, data, 'shop', item, farm.id, 'sell') * n);
    farm.inventory[item] -= n;
    earn(farm, total, 'eggs');
    farm.stats.eggsSoldShop += n;
    recordStat(state, data, farm, 'soldShop', n);
    recordStat(state, data, farm, 'eggRevenue', total);
    recordBest(state, data, farm, 'biggestSale', total, 'jajka u Krysi');
    if (anySick(farm, state.time.minute)) farm.reputation = Math.max(0, farm.reputation + data.balance.reputation.sickSalePerEgg * n);
    const events = [{ type: 'sold', farmId: farm.id, place: 'shop', item, qty: n, total, limited: n < qty }];
    addXp(data, farm, 'eggSoldShop', n, events);
    markFirst(data, farm, 'sellShop', events);
    return { ok: true, events };
  },

  buy(state, data, farm, cmd) {
    const { item, qty } = cmd;
    // wyposażenie (kombinezon, konewka, podkurzacz…) to nie towar do magazynu
    if (data.items[item]?.kind === 'farmUpgrade') return commandHandlers.buyUpgrade(state, data, farm, cmd);
    if (item !== 'feed' || cmd.place === 'town') return buySupplies(state, data, farm, cmd);
    if (item !== 'feed') return fail('cannotBuy');
    if (!isPositiveInt(qty)) return fail('badQty');
    const total = roundMoney(getPrice(state, data, 'shop', item, farm.id, 'buy') * qty);
    if (!canSpend(data, farm, total, { credit: true })) return fail('notEnoughCash', { needed: total });
    spend(farm, total, 'feed');
    farm.inventory.feed += qty;
    farm.stats.feedBought += qty;
    return { ok: true, events: [{ type: 'bought', farmId: farm.id, item, qty, total, credit: farm.cash < 0 }] };
  },

  buyHen(state, data, farm, { coopId } = {}) {
    const coop = coopFor(farm, data, coopId);
    if (!coop) return fail(coopId ? 'unknownCoop' : 'coopFull');
    if (!coopHasRoom(farm, coop, data)) return fail('coopFull');
    const price = getPrice(state, data, 'shop', 'hen', farm.id, 'buy');
    if (!canSpend(data, farm, price)) return fail('notEnoughCash', { needed: price });
    spend(farm, price, 'animals');
    farm.stats.hensBought += 1;
    const hen = createAnimal(state, data, farm, coop.id, { origin: 'shop' });
    const events = [{ type: 'henBought', farmId: farm.id, henId: hen.id, coopId: coop.id, price }];
    addXp(data, farm, 'henBought', 1, events);
    markFirst(data, farm, 'buyHen', events);
    return { ok: true, events };
  },

  /** Kogut: nie zajmuje miejsca (własna grzęda), maks. 2 na kurnik. */
  buyRooster(state, data, farm, { coopId } = {}) {
    if (!isUnlocked(data, farm, 'rooster')) return fail('locked');
    const max = data.balance.hens.maxRoostersPerCoop;
    const coop = coopId ? findCoop(farm, coopId) : farm.coops.find((c) => roostersIn(farm, c.id).length === 0) ?? farm.coops.find((c) => roostersIn(farm, c.id).length < max);
    if (!coop) return fail(coopId ? 'unknownCoop' : 'roosterExists');
    if (roostersIn(farm, coop.id).length >= max) return fail('roosterExists');
    const price = getPrice(state, data, 'shop', 'rooster', farm.id, 'buy');
    if (!canSpend(data, farm, price)) return fail('notEnoughCash', { needed: price });
    spend(farm, price, 'animals');
    const r = createAnimal(state, data, farm, coop.id, { sex: 'rooster', origin: 'shop' });
    const events = [{ type: 'henBought', farmId: farm.id, henId: r.id, coopId: coop.id, price, rooster: true }];
    markFirst(data, farm, 'buyRooster', events);
    return { ok: true, events };
  },

  /** Sprzedaż zwierzęcia w sklepie (stara kura na rosół, kogut, pisklę). */
  sellAnimal(state, data, farm, { animalId }) {
    const a = findAnimal(farm, animalId);
    if (!a) return fail('unknownAnimal');
    if (a.activity === 'roof' || a.brood) return fail('animalBusy');
    const item = a.stage === 'chick' ? 'chick' : a.sex === 'rooster' ? 'rooster' : 'oldHen';
    const total = getPrice(state, data, 'shop', item, farm.id, 'sell');
    sellAway(state, data, farm, a, total, 'sold');
    return { ok: true, events: [{ type: 'animalSold', farmId: farm.id, animalId: a.id, name: a.name, item, total, old: isOld(data, a) }] };
  },

  /** Przeniesienie zwierzęcia do innego kurnika. */
  moveAnimal(state, data, farm, { animalId, coopId }) {
    const a = findAnimal(farm, animalId);
    const coop = findCoop(farm, coopId);
    if (!a || !coop) return fail(!a ? 'unknownAnimal' : 'unknownCoop');
    if (a.brood || a.activity === 'roof') return fail('animalBusy');
    if (a.sex === 'hen' && a.stage === 'adult' && !coopHasRoom(farm, coop, data)) return fail('coopFull');
    if (a.sex === 'rooster' && roostersIn(farm, coop.id).length >= data.balance.hens.maxRoostersPerCoop) return fail('roosterExists');
    a.coopId = coop.id;
    a.motherId = null;
    return { ok: true, events: [{ type: 'animalMoved', farmId: farm.id, animalId, coopId }] };
  },

  buyUpgrade(state, data, farm, { item, coopId }) {
    const def = data.items[item];
    if (!def || !def.kind) return fail('cannotBuy');
    if (!isUnlocked(data, farm, def.unlock)) return fail('locked');
    const price = getPrice(state, data, 'shop', item, farm.id, 'buy');
    if (def.kind === 'farmUpgrade' && farm.upgrades[item]) return fail('alreadyOwned');
    let coop = null;
    if (def.kind === 'coopUpgrade') {
      coop = findCoop(farm, coopId);
      if (!coop) return fail('unknownCoop');
      if (coop.insulated) return fail('alreadyOwned');
    }
    if (def.kind === 'timed' && farm.vaccinatedUntil > state.time.minute + MPD(data)) return fail('alreadyOwned');
    if (!canSpend(data, farm, price)) return fail('notEnoughCash', { needed: price });
    spend(farm, price, 'upgrades');
    if (def.kind === 'farmUpgrade') farm.upgrades[item] = true;
    if (def.kind === 'coopUpgrade') coop.insulated = true;
    if (item === 'vaccination') {
      farm.vaccinatedUntil = state.time.minute + data.balance.time.daysPerSeason * 4 * MPD(data);
      for (const c of farm.coops) if (c.sickUntil > state.time.minute) c.sickUntil = state.time.minute + MPD(data);
    }
    const events = [{ type: 'upgradeBought', farmId: farm.id, item, coopId: coop?.id ?? null, price }];
    addXp(data, farm, 'upgradeBought', 1, events);
    return { ok: true, events };
  },

  candleEggs(state, data, farm, { coopId }) {
    if (!farm.upgrades.candler) return fail('noCandler');
    const coop = findCoop(farm, coopId);
    if (!coop) return fail('unknownCoop');
    if (!coop.nest.length) return fail('nestEmpty');
    for (const e of coop.nest) e.candled = true;
    const fertile = coop.nest.filter((e) => e.fertile);
    recordStat(state, data, farm, 'eggsCandled', coop.nest.length);
    recordStat(state, data, farm, 'eggsFertileFound', fertile.length);
    // „Oko hodowcy”: ile zapłodnionych jajek ma rasowych rodziców
    const pedigree = param(data, farm, 'candleBreedInfo', 0) >= 1 ? fertile.filter((e) => rarityRank(data, e.breed) >= 1 || rarityRank(data, e.sire ?? 'white') >= 1).length : null;
    const events = [{ type: 'eggsCandled', farmId: farm.id, coopId, total: coop.nest.length, fertile: fertile.length, pedigree }];
    markFirst(data, farm, 'candle', events);
    return { ok: true, events };
  },

  setForHatching(state, data, farm, { coopId, target, henId }) {
    const coop = findCoop(farm, coopId);
    if (!coop) return fail('unknownCoop');
    if (!coop.nest.length) return fail('nestEmpty');
    // pisklęta kiedyś dorosną – musi być dla nich miejsce
    if (nurseryRoom(data, farm, coop) < 1) return fail('noRoomForChicks');
    const h = data.balance.hatching;
    if (target === 'incubator') {
      if (!farm.upgrades.incubator) return fail('noIncubator');
      const inc = farm.incubator;
      const room = h.incubatorCapacity - inc.eggs.length;
      if (room <= 0) return fail('incubatorFull');
      const eggs = takeEggsForBrooding(coop, Math.min(room, Math.max(1, Math.floor(nurseryRoom(data, farm, coop) * 2))));
      if (!eggs.length) return fail('noFertileEggs');
      if (!inc.eggs.length) inc.hatchAt = state.time.minute + h.days * MPD(data);
      inc.eggs.push(...eggs);
      return { ok: true, events: [{ type: 'eggsToHatch', farmId: farm.id, coopId, target, count: eggs.length }] };
    }
    if (target === 'broody') {
      const hen = henId
        ? findAnimal(farm, henId)
        : farm.animals.find((a) => a.coopId === coopId && a.brood && !a.brood.eggs.length) ??
          farm.animals.find((a) => a.coopId === coopId && a.stage === 'adult' && a.sex === 'hen' && !a.brood && a.activity !== 'roof');
      if (!hen || hen.sex !== 'hen' || hen.stage !== 'adult') return fail('noBroodyHen');
      if (hen.brood?.eggs.length) return fail('henBusy');
      const eggs = takeEggsForBrooding(coop, Math.min(maxBroodEggs(data, farm), Math.max(1, Math.floor(nurseryRoom(data, farm, coop) * 2))));
      if (!eggs.length) return fail('noFertileEggs');
      startBrood(state, data, hen, eggs);
      return { ok: true, events: [{ type: 'eggsToHatch', farmId: farm.id, coopId, target, henId: hen.id, count: eggs.length }] };
    }
    return fail('badCommand');
  },

  upgradeCoop(state, data, farm, { coopId }) {
    const coop = findCoop(farm, coopId);
    if (!coop) return fail('unknownCoop');
    const next = data.buildings.coop.levels[coop.level];
    if (!next) return fail('maxLevel');
    if (!isUnlocked(data, farm, next.unlock)) return fail('locked');
    const place = canPlace(state, data, farm, { plotId: coop.plotId, x: coop.x, z: coop.z, rot: coop.rot, level: coop.level + 1, ignoreCoopId: coop.id });
    if (!place.ok) return fail(place.reason === 'notYourPlot' ? 'notYourPlot' : 'noSpace');
    const price = buildPrice(data, farm, next.cost);
    if (!canSpend(data, farm, price)) return fail('notEnoughCash', { needed: price });
    spend(farm, price, 'build');
    coop.level += 1;
    const events = [{ type: 'coopUpgraded', farmId: farm.id, coopId, level: coop.level, price }];
    addXp(data, farm, 'coopUpgraded', 1, events);
    markFirst(data, farm, 'upgradeCoop', events);
    return { ok: true, events };
  },

  /** Nowy kurnik na siatce: działka, środek (x, z), obrót rot (0–3). */
  buildCoop(state, data, farm, { plotId, x, z, rot = 0 }) {
    const b = data.buildings.coop;
    // pierwszy kurnik daje szczebel „Drób: Kurnik”, kolejne – „Drób: Wylęg” (etap 5)
    if (!isUnlocked(data, farm, farm.coops.length ? b.unlock : 'coop')) return fail('locked');
    const grid = data.balance.land.grid;
    const sx = Math.round(x / grid) * grid;
    const sz = Math.round(z / grid) * grid;
    const place = canPlace(state, data, farm, { plotId, x: sx, z: sz, rot, level: 1 });
    if (!place.ok) return fail(place.reason);
    const price = buildPrice(data, farm, b.buildCost);
    if (!canSpend(data, farm, price)) return fail('notEnoughCash', { needed: price });
    spend(farm, price, 'build');
    const coop = createCoop(state, plotId, sx, sz, ((rot % 4) + 4) % 4);
    farm.coops.push(coop);
    const events = [{ type: 'coopBuilt', farmId: farm.id, coopId: coop.id, plotId, price }];
    addXp(data, farm, 'coopBuilt', 1, events);
    markFirst(data, farm, 'buildCoop', events);
    return { ok: true, events };
  },

  /** Zakup wolnej działki po cenie z cennika (gdy nie jest na licytacji). */
  buyPlot(state, data, farm, { plotId }) {
    if (!isUnlocked(data, farm, 'land')) return fail('locked');
    const plot = plotDef(data, plotId);
    if (!plot || plot.home) return fail('badSlot');
    if (plotOwner(state, plotId)) return fail('plotTaken');
    if (state.land.auction?.plotId === plotId) return fail('plotInAuction');
    const price = plotPrice(data, plotId);
    if (!canSpend(data, farm, price)) return fail('notEnoughCash', { needed: price });
    spend(farm, price, 'land');
    state.land.owners[plotId] = farm.id;
    const events = [{ type: 'plotBought', farmId: farm.id, plotId, price, name: plot.name }];
    addXp(data, farm, 'plotBought', 1, events);
    markFirst(data, farm, 'plot', events);
    return { ok: true, events };
  },

  /** Oferta na licytacji działki (jawna, rosnąca). */
  placeBid(state, data, farm, { plotId, amount }) {
    if (!isUnlocked(data, farm, 'land')) return fail('locked');
    const a = state.land.auction;
    if (!a || a.plotId !== plotId) return fail('noAuction');
    if (!(amount >= auctionMinBid(state, data))) return fail('bidTooLow', { needed: auctionMinBid(state, data) });
    if (farm.cash < amount) return fail('notEnoughCash', { needed: amount });
    a.bids[farm.id] = Math.round(amount);
    return { ok: true, events: [{ type: 'bidPlaced', farmId: farm.id, plotId, amount: a.bids[farm.id] }] };
  },

  acceptOrder(state, data, farm, { orderId }) {
    const o = state.orders.active.find((x) => x.id === orderId);
    if (!o) return fail('unknownOrder');
    if (o.notFor === farm.id) return fail('orderNotForYou');
    if (o.takenBy) return fail('orderTaken');
    if (state.orders.active.filter((x) => x.takenBy === farm.id).length >= data.balance.orders.maxTakenPerFarm) return fail('tooManyOrders');
    if (o.service) {
      // usługa: zadania trafiają do naszej kolejki prac, ale dotyczą zagonów zleceniodawcy
      if (!canFulfill(data, farm, o)) return fail('noTool');
      const owner = findFarm(state, o.serviceFor);
      for (const bedId of o.bedIds) {
        enqueueTask(state, data, farm, { action: o.service, method: 'machine', bedId, targetFarmId: o.serviceFor, service: o.id, bed: findBed(owner, bedId) });
      }
    }
    o.takenBy = farm.id;
    return { ok: true, events: [{ type: 'orderAccepted', farmId: farm.id, orderId, client: o.client }] };
  },

  /** Realizacja zamówienia: oddajemy jajka/zwierzęta, dostajemy zapłatę, PD i reputację. */
  fulfillOrder(state, data, farm, { orderId }) {
    const o = state.orders.active.find((x) => x.id === orderId);
    if (!o) return fail('unknownOrder');
    if (o.notFor === farm.id) return fail('orderNotForYou');
    if (o.takenBy && o.takenBy !== farm.id) return fail('orderTaken');
    if (o.subscription || o.service) return fail('orderInProgress');
    if (!canFulfill(data, farm, o)) return fail('notEnoughItems');
    if (PRODUCE_ITEMS.includes(o.item)) {
      takeProduce(farm, o.item, o.qty);
      earn(farm, o.total, 'orders');
      noteSold(data, farm, o.item, o.qty);
      if (o.item === 'milk') { recordStat(state, data, farm, 'milkSold', o.qty); farm.stats.milkSold = Math.round(((farm.stats.milkSold ?? 0) + o.qty) * 10) / 10; }
      const events = [];
      completeOrder(state, data, farm, o, events);
      return { ok: true, events };
    }
    if (EGG_ITEMS.includes(o.item)) {
      farm.inventory[o.item] -= o.qty;
      recordStat(state, data, farm, 'soldOrders', o.qty);
      recordStat(state, data, farm, 'eggRevenue', o.total);
      earn(farm, o.total, 'orders');
    } else if (LIVESTOCK_ORDER_ITEMS.includes(o.item)) {
      // króliki i tuczniki z farm.livestock (etap 5)
      for (const a of animalsForOrder(data, farm, o).slice(0, o.qty)) {
        if (a.species === 'rabbit') removeRabbit(state, data, farm, a, 'sold', o.unitPrice);
        else removeBeast(state, data, farm, a, 'sold', o.unitPrice);
      }
      earn(farm, o.total, 'orders');
      farm.stats.animalsSold += o.qty;
      if (o.item === 'rabbit') farm.stats.rabbitsSold = (farm.stats.rabbitsSold ?? 0) + o.qty;
      if (o.item === 'fattener') farm.stats.pigsSold = (farm.stats.pigsSold ?? 0) + o.qty;
    } else {
      const list = animalsForOrder(data, farm, o).slice(0, o.qty);
      for (const a of list) sellAway(state, data, farm, a, o.unitPrice, 'order', 'orders');
    }
    state.orders.active = state.orders.active.filter((x) => x !== o);
    farm.reputation = Math.min(100, farm.reputation + o.rep + data.balance.reputation.orderDone);
    farm.stats.ordersDone += 1;
    recordStat(state, data, farm, 'ordersDone');
    recordStat(state, data, farm, 'villageActivity');
    recordBest(state, data, farm, 'biggestSale', o.total, o.client);
    const events = [{ type: 'orderDone', farmId: farm.id, orderId, client: o.client, total: o.total, item: o.item, qty: o.qty }];
    addXp(data, farm, 'orderDone', 1, events);
    markFirst(data, farm, 'order', events);
    return { ok: true, events };
  },

  /** Handel z kolekcjonerem (tylko w dniu jego wizyty). */
  collectorTrade(state, data, farm, { eventId, action, offerId, animalId, item, qty, coopId }) {
    const act = state.events.active.find((a) => a.id === eventId && a.defId === 'collector');
    if (!act) return fail('noCollector');
    const cfg = data.balance.collector;
    const events = [];
    if (action === 'buy') {
      const offer = act.offers.find((o) => o.id === offerId && !o.sold);
      if (!offer) return fail('offerGone');
      const coop = offer.sex === 'hen' ? coopFor(farm, data, coopId) : coopId ? findCoop(farm, coopId) : farm.coops.find((c) => roostersIn(farm, c.id).length < data.balance.hens.maxRoostersPerCoop);
      if (!coop) return fail(offer.sex === 'hen' ? 'coopFull' : 'roosterExists');
      if (!canSpend(data, farm, offer.price)) return fail('notEnoughCash', { needed: offer.price });
      spend(farm, offer.price, 'animals');
      offer.sold = true;
      const a = createAnimal(state, data, farm, coop.id, { sex: offer.sex, breed: offer.breed, origin: 'collector' });
      events.push({ type: 'collectorBought', farmId: farm.id, animalId: a.id, breed: a.breed, price: offer.price, coopId: coop.id });
    } else if (action === 'sellAnimal') {
      const a = findAnimal(farm, animalId);
      if (!a || a.stage !== 'adult') return fail('unknownAnimal');
      if (a.brood || a.activity === 'roof') return fail('animalBusy');
      const price = cfg.buys[a.sex]?.[rarityOf(data, a.breed)] ?? 0;
      if (!price) return fail('collectorNotInterested');
      sellAway(state, data, farm, a, price, 'collector');
      events.push({ type: 'collectorSold', farmId: farm.id, name: a.name, breed: a.breed, total: price });
    } else if (action === 'sellEggs') {
      const price = cfg.buys[item];
      if (!price || !isPositiveInt(qty)) return fail('badQty');
      if ((farm.inventory[item] ?? 0) < qty) return fail('notEnoughItems');
      const total = roundMoney(price * qty);
      farm.inventory[item] -= qty;
      earn(farm, total, 'eggs');
      recordStat(state, data, farm, 'soldCollector', qty);
      recordStat(state, data, farm, 'eggRevenue', total);
      recordBest(state, data, farm, 'biggestSale', total, 'jajka dla kolekcjonera');
      events.push({ type: 'sold', farmId: farm.id, place: 'collector', item, qty, total });
    } else return fail('badCommand');
    addXp(data, farm, 'collectorTrade', 1, events);
    return { ok: true, events };
  },

  marketList(state, data, farm, { qty, price = undefined }) {
    if (!isUnlocked(data, farm, 'market')) return fail('locked');
    if (!isMarketOpen(state)) return fail('marketClosed');
    if (!isPositiveInt(qty)) return fail('badQty');
    if (farm.inventory.egg < qty) return fail('notEnoughItems');
    if (price !== undefined) {
      const r = setStallPrice(state, data, farm, price);
      if (!r.ok) return r;
    }
    farm.inventory.egg -= qty;
    farm.stall.egg += qty;
    return { ok: true, events: [{ type: 'stallListed', farmId: farm.id, qty, price: farm.stall.price }] };
  },

  marketSetPrice(state, data, farm, { price }) {
    if (!isUnlocked(data, farm, 'market')) return fail('locked');
    const r = setStallPrice(state, data, farm, price);
    if (!r.ok) return r;
    return { ok: true, events: [{ type: 'stallPrice', farmId: farm.id, price: farm.stall.price }] };
  },

  marketWithdraw(state, data, farm) {
    if (farm.stall.egg <= 0) return fail('stallEmpty');
    const qty = farm.stall.egg;
    farm.inventory.egg += qty;
    farm.stall.egg = 0;
    return { ok: true, events: [{ type: 'stallReturned', farmId: farm.id, qty }] };
  },

  learnSkill(state, data, farm, { skillId }) {
    const check = canLearnSkill(data, farm, skillId);
    if (!check.ok) return fail(check.reason);
    const node = skillNode(data, skillId);
    farm.skillPoints -= node.cost;
    farm.skills.push(skillId);
    return { ok: true, events: [{ type: 'skillLearned', farmId: farm.id, skillId, name: node.name }] };
  },

  /** Etap 5: kupno szczebla drzewka rozwoju (punkty rozwoju + złotówki). */
  buyRung(state, data, farm, { rungId }) {
    const check = canBuyRung(data, farm, rungId);
    if (!check.ok) return fail(check.reason);
    const r = rungDef(data, rungId);
    if (scenarioForbidsBranch(state, data, r.branch.id)) return fail('scenarioRule');
    if (r.cash) spend(farm, r.cash, 'build');
    farm.development.points -= r.points ?? 1;
    farm.development.owned.push(rungId);
    return { ok: true, events: [{ type: 'rungBought', farmId: farm.id, rungId, branch: r.branch.id, name: r.name, unlocks: [...(r.unlocks ?? [])] }] };
  },

  /** Spłata długu w scenariuszu (wcześniej niż rata). */
  payDebt(state, data, farm, { amount }) {
    const r = payScenarioDebt(state, data, farm, amount);
    if (r.error) return fail(r.error);
    return { ok: true, events: [{ type: 'debtPaid', farmId: farm.id, amount: r.paid, left: r.left }] };
  },

  eventChoice(state, data, farm, { eventId, choice }) {
    const events = [];
    const r = resolveEvent(state, data, farm, eventId, choice, events);
    return r.ok ? { ok: true, events } : r;
  },

  setDifficulty(state, data, farm, { level }) {
    if (farm.ownerType !== 'player') return fail('notAllowed');
    const next = resolveDifficulty(data, level);
    if (next.level !== level) return fail('badCommand');
    if (next.rank >= state.settings.difficulty.rank) return fail('onlyEasier');
    state.settings.difficulty = next;
    if (farm.bankrupt && !next.params.bankruptcyDays) {
      farm.bankrupt = false;
      farm.negativeDays = 0;
    }
    return { ok: true, events: [{ type: 'difficultyChanged', level }] };
  },
};

Object.assign(commandHandlers, farmingHandlers, branchHandlers, holdingHandlers);

function setStallPrice(state, data, farm, price) {
  if (price === null) {
    farm.stall.price = null;
    return { ok: true };
  }
  if (typeof price !== 'number' || !(price > 0) || price > 20) return fail('badPrice');
  farm.stall.price = roundMoney(price);
  const P = marketPrice(state, data, 'egg');
  if (farm.stall.price < P * data.balance.market.dumpThreshold) farm.reputation = Math.max(0, farm.reputation - 1);
  return { ok: true };
}

const ALLOWED_WHEN_BANKRUPT = new Set(['setDifficulty']);

export function applyCommand(state, data, command) {
  if (!command || typeof command.type !== 'string') return fail('badCommand');
  const handler = commandHandlers[command.type];
  if (!handler) return fail('unknownCommand');
  const farm = findFarm(state, command.farmId);
  if (!farm) return fail('unknownFarm');
  if (farm.bankrupt && !ALLOWED_WHEN_BANKRUPT.has(command.type)) return fail('bankrupt');
  const result = handler(state, data, farm, command);
  if (result.ok && command.byHelper) for (const e of result.events) e.byHelper = true;
  return result;
}

