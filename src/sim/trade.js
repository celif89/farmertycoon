// Handel (etap 5.1): jeden sposób sprzedaży dla wszystkich towarów.
//
// - SKUP w miasteczku kupuje KAŻDY towar i każde zwierzę – zawsze (bez godzin otwarcia) i bez limitu,
//   ale taniej: items.json → trade.skup × cena targowa (albo skupPrice / skupRef dla towarów spoza targu).
//   To „siatka bezpieczeństwa”: nie ma towaru, którego nie da się sprzedać.
// - TARG: każdy towar z trade.market ma swój stragan (ilość i własna cena gracza) – kupujący jak przy jajkach
//   (market.js → marketTick). Zwierzęta na straganie to lista id; zostają w budynku, dopóki ktoś ich nie kupi.
// - AUTOMATYCZNA SPRZEDAŻ NADWYŻEK (`farm.autoSell[item] = { keep, to: 'skup' | 'market' }`): codziennie
//   o trade.autoSellHour nadwyżka ponad „keep” idzie do skupu, a w dzień targowy – na stragan po cenie rynkowej.
//   Robi to pomocnik (za darmo), a gdy go nie ma – pośrednik za prowizję (trade.brokerFee, brokerMarketFee).
import { tradeDef, marketDef, animalGood, stallQty } from './goods.js';
import { marketPrice, isMarketOpen, stallAsk, returnStall as returnStallGoods } from './market.js';
import { isCoopSick } from './animals.js';
import { earn, spend, roundMoney } from './economy.js';
import { param } from './params.js';
import { isUnlocked, addXp, markFirst } from './progression.js';
import { removeAnimal } from './state.js';
import { recordStat, recordBest } from './stats.js';
import { removeRabbit, rabbitSalePrice } from './branches/rabbits.js';
import { removeBeast, beastSalePrice } from './farming/livestock.js';
import { grainPrice, sellGrain, dairyPrice } from './farming/town.js';
import { takeMilk } from './farming/livestock.js';
import { takeItem } from './farming/storage.js';
import { incomeCategory, noteSold } from './farming/commands.js';

const fail = (error, extra = {}) => ({ ok: false, error, ...extra });
const isPositiveInt = (n) => Number.isInteger(n) && n > 0;
const r2 = (v) => Math.round(v * 100) / 100;

// ---------- zwierzęta jako towar ----------
const HEN_GOODS = new Set(['chick', 'hen', 'rooster']);

function heldIds(farm, item) {
  return new Set(farm.stall?.animals?.[item] ?? []);
}

/**
 * Zwierzęta, które można sprzedać jako dany towar – w kolejności sprzedaży
 * (najpierw te, których najmniej szkoda: podrośnięte młode, nadmiarowe samce, najstarsze sztuki).
 */
export function animalsForSale(data, farm, item) {
  const kind = animalGood(data, item);
  if (!kind) return [];
  const listed = heldIds(farm, item);
  const free = (a) => !listed.has(a.id) && !(a.trip) && !a.escaped;
  const byAge = (x, y) => (y.ageDays ?? 0) - (x.ageDays ?? 0);
  if (HEN_GOODS.has(kind)) {
    return farm.animals.filter((a) => free(a) && !a.brood && a.activity !== 'roof' && (kind === 'chick'
      ? a.stage === 'chick'
      : a.stage === 'adult' && a.sex === (kind === 'hen' ? 'hen' : 'rooster'))).sort(byAge);
  }
  const herd = (farm.livestock ?? []).filter(free);
  if (kind === 'rabbit') {
    const R = data.rabbits.shop;
    const list = herd.filter((a) => a.species === 'rabbit' && (a.role !== 'kit' || a.ageDays >= R.kitSellAgeDays));
    // młode → nadmiarowe samce (pierwszy samiec w każdej klatce zostaje na koniec) → samice → ostatni samce
    const firstBuck = new Set();
    for (const a of list) if (a.role === 'buck' && !firstBuck.has(a.buildingId)) firstBuck.add(a.buildingId) && (a.keepBuck = true);
    const rank = (a) => (a.role === 'kit' ? 0 : a.role === 'buck' && !a.keepBuck ? 1 : a.role === 'doe' ? 2 : 3);
    const out = list.sort((x, y) => rank(x) - rank(y) || byAge(x, y));
    for (const a of out) delete a.keepBuck;
    return out;
  }
  if (kind === 'piglet') return herd.filter((a) => a.species === 'pig' && a.role === 'piglet' && !(a.nurseDays > 0)).sort(byAge);
  // tuczniki (najcięższe najpierw); maciory i knury sprzedaje się pojedynczo z okna chlewika (też do skupu)
  if (kind === 'pig') return herd.filter((a) => a.species === 'pig' && a.role === 'fattener').sort((x, y) => (y.weight ?? 0) - (x.weight ?? 0));
  if (kind === 'calf') return herd.filter((a) => a.species === 'cow' && a.role === 'calf').sort(byAge);
  if (kind === 'cow') return herd.filter((a) => a.species === 'cow' && a.role !== 'calf').sort(byAge);
  return [];
}

function findAnyAnimal(farm, id) {
  return farm.animals.find((a) => a.id === id) ?? (farm.livestock ?? []).find((a) => a.id === id) ?? null;
}

/** Zwierzę sprzedane (skup albo targ): zdejmujemy je z gospodarstwa właściwą drogą (statystyki, Księga). */
function removeSold(state, data, farm, a, price) {
  if (farm.animals.includes(a)) removeAnimal(state, data, farm, a, 'sold', price);
  else if (a.species === 'rabbit') removeRabbit(state, data, farm, a, 'sold', price);
  else removeBeast(state, data, farm, a, 'sold', price);
  farm.stats.animalsSold = (farm.stats.animalsSold ?? 0) + 1;
  if (a.species === 'rabbit') farm.stats.rabbitsSold = (farm.stats.rabbitsSold ?? 0) + 1;
  if (a.species === 'pig' && a.role === 'fattener') farm.stats.pigsSold = (farm.stats.pigsSold ?? 0) + 1;
}

/** Kategoria przychodu w statystykach (stats.json → income). */
export function tradeIncomeCategory(data, item) {
  const kind = animalGood(data, item);
  if (kind === 'rabbit') return 'rabbits';
  if (kind === 'pig' || kind === 'piglet' || kind === 'cow' || kind === 'calf') return 'livestock';
  if (kind) return 'animals';
  if (item === 'egg' || item === 'eggPremium' || item === 'eggGolden') return 'eggs';
  if (item === 'milk') return 'milk';
  return incomeCategory(data, item);
}

// ---------- ile mam ----------
/** Ile sztuk towaru gospodarstwo może teraz sprzedać (magazyn albo zwierzęta, bez tego, co już leży na straganie). */
export function stockOf(data, farm, item) {
  if (animalGood(data, item)) return animalsForSale(data, farm, item).length;
  if (item === 'milk') return Math.floor((farm.inventory.milk ?? 0) * 10) / 10;
  return Math.floor(farm.inventory[item] ?? 0);
}

// ---------- ceny ----------
/** Cena w skupie za 1 sztukę. */
export function skupPrice(state, data, farm, item, animal = null) {
  const def = tradeDef(data, item);
  if (!def) return 0;
  // zwierzęta z indywidualną wyceną (skup żywca: waga, rasa) – za pierwszą sztukę w kolejce albo `animal`
  if (def.skupRef === 'beast' || def.skupRef === 'rabbit') {
    const a = animal ?? animalsForSale(data, farm, item)[0];
    if (!a) return 0;
    const base = def.skupRef === 'rabbit' ? rabbitSalePrice(state, data, farm, a, 'town') : beastSalePrice(state, data, a);
    return r2(base * data.balance.trade.beastSkup);
  }
  if (def.skupRef === 'grain') return grainPrice(state, data, item);
  if (def.skupRef === 'milk') return r2(def.skup * dairyPrice(state, data));
  if (def.market) return r2(def.skup * marketPrice(state, data, item));
  return def.skupPrice ?? 0;
}

/** Cena odniesienia (targ, a dla towarów spoza targu – skup). */
export function referencePrice(state, data, farm, item) {
  return marketDef(data, item) ? marketPrice(state, data, item) : skupPrice(state, data, farm, item);
}

// ---------- skup ----------
/** Sprzedaż do skupu – zawsze możliwa, bez limitu. Zwraca { ok, qty, total, events }. */
export function sellToSkup(state, data, farm, item, qty, { fee = 0, auto = false } = {}) {
  if (!tradeDef(data, item)) return fail('cannotSell');
  if (!(qty > 0)) return fail('badQty');
  let total = 0;
  let n = 0;
  if (animalGood(data, item)) {
    if (!Number.isInteger(qty)) return fail('badQty');
    const list = animalsForSale(data, farm, item).slice(0, qty);
    if (!list.length) return fail('notEnoughItems');
    for (const a of list) {
      const price = skupPrice(state, data, farm, item, a);
      removeSold(state, data, farm, a, price);
      total += price;
      n += 1;
    }
  } else if (item === 'milk') {
    if ((farm.inventory.milk ?? 0) + 1e-9 < qty) return fail('notEnoughItems');
    const { liters, value } = takeMilk(farm, qty);
    total = value * skupPrice(state, data, farm, item);
    n = liters;
  } else {
    if (!isPositiveInt(qty)) return fail('badQty');
    if ((farm.inventory[item] ?? 0) < qty) return fail('notEnoughItems');
    total = tradeDef(data, item).skupRef === 'grain' ? sellGrain(state, data, farm, item, qty) : qty * skupPrice(state, data, farm, item);
    n = takeItem(farm, item, qty);
    noteSold(data, farm, item, n);
  }
  total = roundMoney(total);
  const cut = roundMoney(total * fee);
  earn(farm, total, tradeIncomeCategory(data, item));
  if (cut > 0) spend(farm, cut, 'helper');
  recordStat(state, data, farm, item === 'egg' ? 'eggRevenue' : 'cropRevenue', total);
  recordBest(state, data, farm, 'biggestSale', total, data.items[item]?.name ?? item);
  const events = [{ type: 'sold', farmId: farm.id, place: 'skup', item, qty: n, total, fee: cut, auto }];
  markFirst(data, farm, 'sellSkup', events);
  return { ok: true, events, qty: n, total };
}

// ---------- targ: stragan ----------
function setPrice(state, data, farm, item, price) {
  if (price === null) {
    delete farm.stall.prices[item];
    return { ok: true };
  }
  const P = marketPrice(state, data, item);
  if (typeof price !== 'number' || !(price > 0) || price > Math.max(20, P * data.balance.trade.maxPriceFactor)) return fail('badPrice');
  farm.stall.prices[item] = roundMoney(price);
  if (item === 'egg' && price < P * data.balance.market.dumpThreshold) farm.reputation = Math.max(0, farm.reputation - 1);
  return { ok: true };
}

/** Wystawia towar (albo zwierzęta) na stragan. */
export function listOnStall(state, data, farm, item, qty) {
  if (!marketDef(data, item)) return fail('cannotSell');
  if (!isPositiveInt(qty)) return fail('badQty');
  const s = farm.stall;
  if (animalGood(data, item)) {
    const list = animalsForSale(data, farm, item).slice(0, qty);
    if (list.length < qty) return fail('notEnoughItems');
    (s.animals[item] ??= []).push(...list.map((a) => a.id));
  } else {
    if ((farm.inventory[item] ?? 0) < qty) return fail('notEnoughItems');
    if (item === 'pumpkin') (s.pumpkinWeights ??= []).push(...takePumpkinsForStall(farm, qty));
    else takeItem(farm, item, qty);
    s.goods[item] = (s.goods[item] ?? 0) + qty;
  }
  return { ok: true };
}

function takePumpkinsForStall(farm, qty) {
  const list = farm.pumpkins ?? [];
  const taken = list.splice(Math.max(0, list.length - qty), qty);
  farm.inventory.pumpkin = list.length;
  return taken;
}

/**
 * Rozliczenie partii sprzedanej na targu (wołane z market.js → marketTick przez rules.js).
 * rec: { qty, total, ask, animalIds } – zwierzęta zdejmujemy dopiero teraz.
 */
export function settleMarketSale(state, data, farm, item, rec, events) {
  let total = roundMoney(param(data, farm, 'marketPrice', rec.total));
  let qty = rec.qty;
  if (rec.animalIds.length) {
    const unit = rec.total / rec.qty;
    for (const id of rec.animalIds) {
      const a = findAnyAnimal(farm, id);
      if (a) removeSold(state, data, farm, a, unit);
      else {
        // zwierzę zniknęło z gospodarstwa w trakcie targu (padło, uciekło) – kupujący nie płaci
        total = roundMoney(total - param(data, farm, 'marketPrice', unit));
        qty -= 1;
      }
    }
    if (qty <= 0) return;
  }
  if (item === 'pumpkin') farm.stall.pumpkinWeights?.splice(0, qty);
  earn(farm, total, tradeIncomeCategory(data, item));
  if (farm.ownerType === 'player' && state.playerStats) state.playerStats.today.marketRevenue += total;
  if (item === 'egg') {
    farm.stats.eggsSoldMarket += qty;
    farm.stats.weekMarketSold += qty;
    recordStat(state, data, farm, 'soldMarket', qty);
    recordStat(state, data, farm, 'eggRevenue', total);
    const P = marketPrice(state, data, 'egg');
    const r = data.balance.reputation;
    let rep = 0;
    if (rec.ask >= P * data.balance.market.fairThreshold) rep += r.fairSalePerEgg * qty;
    if (rec.ask < P * data.balance.market.dumpThreshold) rep += r.dumpPerEgg * qty;
    if (farm.coops.some((c) => isCoopSick(c, state.time.minute))) rep += r.sickSalePerEgg * qty;
    farm.reputation = Math.max(0, Math.min(100, farm.reputation + rep));
    addXp(data, farm, 'eggSoldMarket', qty, events);
    markFirst(data, farm, 'sellMarket', events);
  } else {
    noteSold(data, farm, item, qty);
    recordStat(state, data, farm, 'cropRevenue', total);
    addXp(data, farm, 'eggSoldMarket', Math.max(1, Math.round(total / 2)), events);
  }
  recordBest(state, data, farm, 'biggestSale', total, `${data.items[item]?.name ?? item} na targu`);
  events.push({ type: 'sold', farmId: farm.id, place: 'market', item, qty, total });
}

// ---------- polecenia ----------
export const tradeHandlers = {
  /** Skup w miasteczku: dowolny towar albo zwierzę, zawsze, bez limitu. */
  skupSell(state, data, farm, { item, qty }) {
    return sellToSkup(state, data, farm, item, qty);
  },

  /** Wystawienie na stragan (domyślnie jajka – zgodnie z etapem 2). price: liczba, null = rynkowa, brak = bez zmian. */
  marketList(state, data, farm, { item = 'egg', qty, price = undefined }) {
    if (!isUnlocked(data, farm, 'market')) return fail('locked');
    if (!isMarketOpen(state)) return fail('marketClosed');
    if (!marketDef(data, item)) return fail('cannotSell');
    if (price !== undefined) {
      const r = setPrice(state, data, farm, item, price);
      if (!r.ok) return r;
    }
    const r = listOnStall(state, data, farm, item, qty);
    if (!r.ok) return r;
    return { ok: true, events: [{ type: 'stallListed', farmId: farm.id, item, qty, price: farm.stall.prices[item] ?? null }] };
  },

  marketSetPrice(state, data, farm, { item = 'egg', price }) {
    if (!isUnlocked(data, farm, 'market')) return fail('locked');
    if (!marketDef(data, item)) return fail('cannotSell');
    const r = setPrice(state, data, farm, item, price);
    if (!r.ok) return r;
    return { ok: true, events: [{ type: 'stallPrice', farmId: farm.id, item, price: farm.stall.prices[item] ?? null }] };
  },

  /** Zabierz ze straganu: jeden towar (item) albo wszystko. */
  marketWithdraw(state, data, farm, { item = null } = {}) {
    if (item ? stallQty(farm, item) <= 0 : !Object.keys(farm.stall.goods).length && !Object.keys(farm.stall.animals).length) return fail('stallEmpty');
    const events = [];
    returnStallGoods(farm, events, item);
    return { ok: true, events };
  },

  /**
   * Automatyczna sprzedaż nadwyżek: { item, keep, to: 'skup' | 'market' }; to: null – wyłącz.
   * Pomocnik robi to za darmo, inaczej pośrednik (prowizja – balance.trade).
   */
  setAutoSell(state, data, farm, { item, keep = 0, to = 'skup' }) {
    if (!tradeDef(data, item)) return fail('cannotSell');
    farm.autoSell ??= {};
    if (to === null) {
      delete farm.autoSell[item];
      return { ok: true, events: [{ type: 'autoSellSet', farmId: farm.id, item, to: null }] };
    }
    if (!['skup', 'market'].includes(to) || (to === 'market' && !marketDef(data, item))) return fail('cannotSell');
    if (!(keep >= 0) || keep > 100000) return fail('badQty');
    farm.autoSell[item] = { keep: Math.floor(keep), to };
    return { ok: true, events: [{ type: 'autoSellSet', farmId: farm.id, item, keep: Math.floor(keep), to }] };
  },
};

// ---------- automatyczna sprzedaż ----------
/** Czy sprzedaż robi pomocnik (bez prowizji), czy pośrednik. */
export function autoSellByHelper(farm) {
  return (farm.helpers ?? []).length > 0;
}

/**
 * Raz na godzinę: o trade.autoSellHour – nadwyżki do skupu; na otwarciu targu – nadwyżki „na targ” na stragan.
 * Gdy targ jest dziś zamknięty, towar „na targ” czeka (nie idzie do skupu).
 */
export function autoSellTick(state, data, events, mod) {
  const T = data.balance.trade;
  const skupTime = mod === T.autoSellHour * 60;
  const marketTime = isMarketOpen(state) && mod === state.market.session.openMinute + 15;
  if (!skupTime && !marketTime) return;
  for (const farm of state.farms) {
    if (farm.bankrupt || !farm.autoSell) continue;
    const byHelper = autoSellByHelper(farm);
    let listedSomething = false;
    for (const [item, rule] of Object.entries(farm.autoSell)) {
      const surplus = Math.floor(stockOf(data, farm, item) - rule.keep);
      if (surplus <= 0) continue;
      if (rule.to === 'skup' && skupTime) {
        const r = sellToSkup(state, data, farm, item, surplus, { fee: byHelper ? 0 : T.brokerFee, auto: true });
        if (r.ok) events.push(...r.events);
      } else if (rule.to === 'market' && marketTime && isUnlocked(data, farm, 'market')) {
        const r = listOnStall(state, data, farm, item, surplus);
        if (r.ok) {
          listedSomething = true;
          events.push({ type: 'stallListed', farmId: farm.id, item, qty: surplus, price: farm.stall.prices[item] ?? null, auto: true });
        }
      }
    }
    if (listedSomething && !byHelper && T.brokerMarketFee > 0) spend(farm, T.brokerMarketFee, 'helper');
  }
}

/** Wiersze handlu dla interfejsu (jeden komponent dla targu i skupu). */
export function tradeRows(state, data, farm) {
  const rows = [];
  for (const item of Object.keys(data.items)) {
    const def = tradeDef(data, item);
    if (!def) continue;
    const onMarket = Boolean(def.market);
    const m = onMarket ? state.market.items[item] : null;
    rows.push({
      item,
      cat: def.cat,
      animal: animalGood(data, item),
      have: stockOf(data, farm, item),
      onStall: stallQty(farm, item),
      market: onMarket ? marketPrice(state, data, item) : null,
      ask: onMarket ? stallAsk(state, data, farm, item) : null,
      ownPrice: farm.stall.prices[item] ?? null,
      skup: skupPrice(state, data, farm, item),
      history: m?.history ?? [],
      demandLeft: m && isMarketOpen(state) ? Math.max(0, Math.ceil(m.demandToday - m.soldToday)) : null,
      auto: farm.autoSell?.[item] ?? null,
    });
  }
  return rows;
}
