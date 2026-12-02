// Polecenia. Każda akcja to obiekt z `type` i `farmId`, np.
//   { type: 'sell', farmId: 'farm1', place: 'shop', item: 'egg', qty: 10 }
// Gracz i boty używają DOKŁADNIE tych samych poleceń i reguł.
// Handler zwraca { ok: true, events } albo { ok: false, error: 'kod' } (tłumaczenia: src/ui/texts.js).
import { getPrice, canSpend, spend, earn, roundMoney, buildPrice } from './economy.js';
import { findFarm, findCoop, findAnimal, coopHasRoom, coopLevelDef, createAnimal, createCoop } from './state.js';
import { addXp, markFirst, isUnlocked, canLearnSkill, skillNode } from './progression.js';
import { shopEggRoom, recordShopEggs, isMarketOpen, marketPrice } from './market.js';
import { feederCapacity, hasRooster, isCoopSick, takeEggsForBrooding, startBrood, isOld } from './animals.js';
import { resolveEvent } from './events/index.js';
import { resolveDifficulty } from './params.js';

const fail = (error, extra = {}) => ({ ok: false, error, ...extra });
const isPositiveInt = (n) => Number.isInteger(n) && n > 0;
const MPD = (data) => data.balance.time.minutesPerDay;

function anySick(farm, minute) {
  return farm.coops.some((c) => isCoopSick(c, minute));
}

function coopFor(farm, data, coopId) {
  if (coopId) return findCoop(farm, coopId);
  return farm.coops.find((c) => coopHasRoom(farm, c, data)) ?? null;
}

export const commandHandlers = {
  collectEggs(state, data, farm, { coopId }) {
    const coop = findCoop(farm, coopId);
    if (!coop) return fail('unknownCoop');
    const count = coop.nest.length;
    if (count === 0) return fail('nestEmpty');
    coop.nest = [];
    farm.inventory.egg += count;
    farm.stats.eggsCollected += count;
    const events = [{ type: 'eggsCollected', farmId: farm.id, coopId, count }];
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

  /** Sprzedaż jajek w sklepie (stała cena, dzienny limit). Targ – marketList. */
  sell(state, data, farm, { place = 'shop', item, qty }) {
    if (place !== 'shop' || item !== 'egg') return fail('cannotSell');
    if (!isPositiveInt(qty)) return fail('badQty');
    if (farm.inventory.egg < qty) return fail('notEnoughItems');
    const room = shopEggRoom(state, data, farm);
    if (room <= 0) return fail('shopLimit');
    const n = Math.min(qty, room);
    const total = roundMoney(getPrice(state, data, 'shop', 'egg', farm.id, 'sell') * n);
    farm.inventory.egg -= n;
    earn(farm, total);
    recordShopEggs(state, farm, n);
    farm.stats.eggsSoldShop += n;
    if (anySick(farm, state.time.minute)) farm.reputation = Math.max(0, farm.reputation + data.balance.reputation.sickSalePerEgg * n);
    const events = [{ type: 'sold', farmId: farm.id, place: 'shop', item, qty: n, total, limited: n < qty }];
    addXp(data, farm, 'eggSoldShop', n, events);
    markFirst(data, farm, 'sellShop', events);
    return { ok: true, events };
  },

  buy(state, data, farm, { item, qty }) {
    if (item !== 'feed') return fail('cannotBuy');
    if (!isPositiveInt(qty)) return fail('badQty');
    const total = roundMoney(getPrice(state, data, 'shop', item, farm.id, 'buy') * qty);
    if (!canSpend(data, farm, total, { credit: true })) return fail('notEnoughCash', { needed: total });
    spend(farm, total);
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
    spend(farm, price);
    farm.stats.hensBought += 1;
    const hen = createAnimal(state, data, farm, coop.id);
    const events = [{ type: 'henBought', farmId: farm.id, henId: hen.id, coopId: coop.id, price }];
    addXp(data, farm, 'henBought', 1, events);
    markFirst(data, farm, 'buyHen', events);
    return { ok: true, events };
  },

  buyRooster(state, data, farm, { coopId } = {}) {
    if (!isUnlocked(data, farm, 'rooster')) return fail('locked');
    const coop = coopId ? findCoop(farm, coopId) : farm.coops.find((c) => !hasRooster(farm, c.id) && coopHasRoom(farm, c, data));
    if (!coop) return fail(coopId ? 'unknownCoop' : 'roosterExists');
    if (hasRooster(farm, coop.id)) return fail('roosterExists');
    if (!coopHasRoom(farm, coop, data)) return fail('coopFull');
    const price = getPrice(state, data, 'shop', 'rooster', farm.id, 'buy');
    if (!canSpend(data, farm, price)) return fail('notEnoughCash', { needed: price });
    spend(farm, price);
    const r = createAnimal(state, data, farm, coop.id, { sex: 'rooster' });
    const events = [{ type: 'henBought', farmId: farm.id, henId: r.id, coopId: coop.id, price, rooster: true }];
    markFirst(data, farm, 'buyRooster', events);
    return { ok: true, events };
  },

  /** Sprzedaż zwierzęcia w sklepie (stara kura „na rosół”, zbędny kogut, pisklę). */
  sellAnimal(state, data, farm, { animalId }) {
    const a = findAnimal(farm, animalId);
    if (!a) return fail('unknownAnimal');
    if (a.activity === 'roof' || a.brood) return fail('animalBusy');
    const item = a.stage === 'chick' ? 'chick' : a.sex === 'rooster' ? 'rooster' : 'oldHen';
    const total = getPrice(state, data, 'shop', item, farm.id, 'sell');
    farm.animals = farm.animals.filter((x) => x !== a);
    for (const x of farm.animals) if (x.motherId === a.id) x.motherId = null;
    earn(farm, total);
    farm.stats.animalsSold += 1;
    return { ok: true, events: [{ type: 'animalSold', farmId: farm.id, animalId: a.id, name: a.name, item, total, old: isOld(data, a) }] };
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
      if (coop[item === 'insulation' ? 'insulated' : item]) return fail('alreadyOwned');
    }
    if (def.kind === 'timed' && farm.vaccinatedUntil > state.time.minute + MPD(data)) return fail('alreadyOwned');
    if (!canSpend(data, farm, price)) return fail('notEnoughCash', { needed: price });
    spend(farm, price);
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

  /** Prześwietlanie jajek owoskopem – pokazuje, które są zapłodnione. */
  candleEggs(state, data, farm, { coopId }) {
    if (!farm.upgrades.candler) return fail('noCandler');
    const coop = findCoop(farm, coopId);
    if (!coop) return fail('unknownCoop');
    if (!coop.nest.length) return fail('nestEmpty');
    for (const e of coop.nest) e.candled = true;
    const fertile = coop.nest.filter((e) => e.fertile).length;
    const events = [{ type: 'eggsCandled', farmId: farm.id, coopId, total: coop.nest.length, fertile }];
    markFirst(data, farm, 'candle', events);
    return { ok: true, events };
  },

  /** Odłożenie jajek do wylęgu: pod kwokę albo do inkubatora. */
  setForHatching(state, data, farm, { coopId, target, henId }) {
    const coop = findCoop(farm, coopId);
    if (!coop) return fail('unknownCoop');
    if (!coop.nest.length) return fail('nestEmpty');
    const h = data.balance.hatching;
    if (target === 'incubator') {
      if (!farm.upgrades.incubator) return fail('noIncubator');
      const inc = farm.incubator;
      const room = h.incubatorCapacity - inc.eggs.length;
      if (room <= 0) return fail('incubatorFull');
      const eggs = takeEggsForBrooding(coop, room);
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
      const eggs = takeEggsForBrooding(coop, data.balance.hens.maxBroodEggs);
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
    const price = buildPrice(data, farm, next.cost);
    if (!canSpend(data, farm, price)) return fail('notEnoughCash', { needed: price });
    spend(farm, price);
    coop.level += 1;
    const events = [{ type: 'coopUpgraded', farmId: farm.id, coopId, level: coop.level, price }];
    addXp(data, farm, 'coopUpgraded', 1, events);
    markFirst(data, farm, 'upgradeCoop', events);
    return { ok: true, events };
  },

  buildCoop(state, data, farm, { slotId }) {
    const b = data.buildings.coop;
    if (!isUnlocked(data, farm, b.newCoopUnlock)) return fail('locked');
    const plot = data.map.plots[farm.plotId];
    const slot = plot.slots.find((s) => s.id === slotId);
    if (!slot) return fail('badSlot');
    if (farm.coops.some((c) => c.slotId === slotId)) return fail('slotTaken');
    const price = buildPrice(data, farm, b.newCoopCost);
    if (!canSpend(data, farm, price)) return fail('notEnoughCash', { needed: price });
    spend(farm, price);
    const coop = createCoop(state, slotId);
    farm.coops.push(coop);
    const events = [{ type: 'coopBuilt', farmId: farm.id, coopId: coop.id, slotId, price }];
    addXp(data, farm, 'coopBuilt', 1, events);
    markFirst(data, farm, 'buildCoop', events);
    return { ok: true, events };
  },

  /** Wystawienie jajek na straganie (tylko gdy targ czynny). price: null = cena rynkowa. */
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

  eventChoice(state, data, farm, { eventId, choice }) {
    const events = [];
    const r = resolveEvent(state, data, farm, eventId, choice, events);
    return r.ok ? { ok: true, events } : r;
  },

  /** Zmiana poziomu trudności w trakcie gry – tylko na łatwiejszy. */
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

function setStallPrice(state, data, farm, price) {
  if (price === null) {
    farm.stall.price = null;
    return { ok: true };
  }
  if (typeof price !== 'number' || !(price > 0) || price > 20) return fail('badPrice');
  farm.stall.price = roundMoney(price);
  // mocne zaniżanie ceny psuje reputację
  const P = marketPrice(state, data, 'egg');
  if (farm.stall.price < P * data.balance.market.dumpThreshold) farm.reputation = Math.max(0, farm.reputation - 1);
  return { ok: true };
}

// polecenia, które nie wymagają działającego gospodarstwa (np. zmiana trudności po bankructwie)
const ALLOWED_WHEN_BANKRUPT = new Set(['setDifficulty']);

/** Wykonuje polecenie na stanie. Nie rzuca wyjątków dla błędów gracza. */
export function applyCommand(state, data, command) {
  if (!command || typeof command.type !== 'string') return fail('badCommand');
  const handler = commandHandlers[command.type];
  if (!handler) return fail('unknownCommand');
  const farm = findFarm(state, command.farmId);
  if (!farm) return fail('unknownFarm');
  if (farm.bankrupt && !ALLOWED_WHEN_BANKRUPT.has(command.type)) return fail('bankrupt');
  return handler(state, data, farm, command);
}
