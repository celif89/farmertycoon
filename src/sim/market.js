// Rynek: sklep „U Krysi” (stała, niska cena, dzienny limit skupu) i targ (żywa cena).
//
// Etap 5.1: KAŻDY towar z targu działa jak jajka – ten sam model ceny, własny stragan i własna cena gracza.
// Parametry towaru: items.json → trade.market (marketDef), ogólne: balance.json → market.
// Model ceny na targu:
//   cena = basePrice × mnożnik pory roku/święta × factor × (1 + szum)
//   - każda sztuka sprzedana ponad dzisiejszy popyt obniża factor o dropPerUnit (min. minFactor),
//   - po zamknięciu targu factor przesuwa się w stronę średniej ceny transakcji (zbijanie ceny ją obniża),
//   - każdego dnia factor wraca w stronę 1 o recoveryPerDay różnicy.
// Kupujący wybierają stragan z najniższą ceną (z premią za reputację – „jajka pierwszej jakości”).
import { random } from './rng.js';
import { calendarOf, dayOf, minuteOfDay } from './time.js';
import { param, difficultyParam } from './params.js';
import { marketDef, marketGoods, stallPriceOf } from './goods.js';

const round2 = (v) => Math.round(v * 100) / 100;

export function createMarketState(data) {
  const items = {};
  for (const id of marketGoods(data)) items[id] = freshMarketItem(data, id);
  return {
    shop: { eggsBoughtToday: 0, byFarm: {} },
    items,
    session: { open: false, day: 0, openMinute: 0, closeMinute: 0, festival: false },
  };
}

/** Stan ceny jednego towaru na targu (nowy towar w starym zapisie też dostaje taki). */
export function freshMarketItem(data, id) {
  return { factor: 1, noise: 0, soldToday: 0, demandToday: 0, demandAcc: 0, revenueToday: 0, history: [], lastPrice: marketDef(data, id).basePrice };
}

/** Mnożnik pory roku i świąt dla danego dnia. */
export function seasonalPriceFactor(data, minute, item = 'egg') {
  const cal = calendarOf(minute, data);
  // etap 5: towar może mieć własne mnożniki pór roku (truskawki, miód) – items.json → trade.market.seasonFactors
  const own = marketDef(data, item)?.seasonFactors?.[cal.season.id];
  return (own ?? cal.season.eggPriceFactor) * (cal.holiday?.eggPriceFactor ?? 1);
}

export function seasonalDemandFactor(data, minute) {
  const cal = calendarOf(minute, data);
  return cal.season.demandFactor * (cal.holiday?.demandFactor ?? 1);
}

/** Aktualna cena rynkowa (bez umiejętności gospodarstwa). */
export function marketPrice(state, data, item, minute = state.time.minute) {
  const def = marketDef(data, item);
  const m = state.market.items[item];
  return round2(def.basePrice * seasonalPriceFactor(data, minute, item) * m.factor * (1 + m.noise));
}

/** Czy danego dnia jest targ (środa, sobota albo festyn). */
export function isMarketDay(state, data, day = dayOf(state.time.minute, data)) {
  const cal = calendarOf((day - 1) * data.balance.time.minutesPerDay, data);
  return data.balance.market.openWeekdays.includes(cal.weekday) || festivalDay(state) === day;
}

function festivalDay(state) {
  return state.events?.festivalDay ?? 0;
}

/** Godziny targu danego dnia: { open, close } albo null. */
export function marketHours(state, data, day = dayOf(state.time.minute, data)) {
  if (festivalDay(state) === day) {
    const p = data.events.defs.festival.params;
    return { open: p.openHour, close: p.closeHour, festival: true };
  }
  if (!isMarketDay(state, data, day)) return null;
  return { open: data.balance.market.openHour, close: data.balance.market.closeHour, festival: false };
}

export function isMarketOpen(state) {
  return state.market.session.open;
}

/** Najbliższy dzień targowy (od dziś włącznie, jeśli targ jeszcze się nie skończył). */
export function nextMarketDay(state, data) {
  const today = dayOf(state.time.minute, data);
  const hour = minuteOfDay(state.time.minute, data) / 60;
  for (let d = today; d < today + 8; d++) {
    const h = marketHours(state, data, d);
    if (h && (d > today || hour < h.close)) return d;
  }
  return null;
}

/** Prognoza ceny na najbliższy targ (umiejętność „Czytanie rynku”). */
export function forecastPrice(state, data, item) {
  const day = nextMarketDay(state, data);
  if (!day) return null;
  const def = marketDef(data, item);
  const today = dayOf(state.time.minute, data);
  let f = state.market.items[item].factor;
  for (let d = today; d < day; d++) f += (1 - f) * def.recoveryPerDay;
  return { day, price: round2(def.basePrice * seasonalPriceFactor(data, (day - 1) * data.balance.time.minutesPerDay + 9 * 60, item) * f) };
}

// ---------- sklep ----------
/** Ile jajek sklep jeszcze dziś skupi od tego gospodarstwa. */
export function shopEggRoom(state, data, farm) {
  const shop = data.balance.shop;
  const global = shop.eggDailyLimit - state.market.shop.eggsBoughtToday;
  const farmLimit = Math.round(param(data, farm, 'shopLimit', shop.farmLimitBase + farm.reputation * shop.farmLimitPerRep));
  const mine = farmLimit - (state.market.shop.byFarm[farm.id] ?? 0);
  return Math.max(0, Math.min(global, mine));
}

export function shopFarmLimit(data, farm) {
  const shop = data.balance.shop;
  return Math.round(param(data, farm, 'shopLimit', shop.farmLimitBase + farm.reputation * shop.farmLimitPerRep));
}

export function recordShopEggs(state, farm, qty) {
  state.market.shop.eggsBoughtToday += qty;
  state.market.shop.byFarm[farm.id] = (state.market.shop.byFarm[farm.id] ?? 0) + qty;
}

// ---------- doba ----------
/** O północy: historia ceny, powrót ceny do bazowej, szum, reset limitu sklepu. */
export function marketMidnight(state, data) {
  const vol = difficultyParam(state, 'priceVolatility');
  for (const [id, m] of Object.entries(state.market.items)) {
    const def = marketDef(data, id);
    if (!def) continue;
    m.history.push({ day: dayOf(state.time.minute - 1, data), price: marketPrice(state, data, id, state.time.minute - 1), sold: m.soldToday });
    while (m.history.length > data.balance.market.historyDays) m.history.shift();
    m.factor += (1 - m.factor) * def.recoveryPerDay;
    m.noise = (random(state) - 0.5) * 2 * vol;
    m.soldToday = 0;
    m.revenueToday = 0;
    m.demandToday = 0;
  }
  state.market.shop = { eggsBoughtToday: 0, byFarm: {} };
}

/** Otwarcie i zamknięcie targu – wołane co minutę z rules.js. */
export function marketClock(state, data, events, hooks = {}) {
  const day = dayOf(state.time.minute, data);
  const mod = minuteOfDay(state.time.minute, data);
  const hours = marketHours(state, data, day);
  const session = state.market.session;
  if (hours && !session.open && session.day !== day && mod >= Math.round(hours.open * 60) && mod < Math.round(hours.close * 60)) {
    Object.assign(session, { open: true, day, openMinute: mod, closeMinute: Math.round(hours.close * 60), festival: hours.festival });
    for (const [id, m] of Object.entries(state.market.items)) {
      const def = marketDef(data, id);
      if (!def) continue;
      const festival = hours.festival ? data.events.defs.festival.params.demandFactor : 1;
      // pierwszy targ po jarmarku w sąsiedniej wsi – kupcy z daleka
      const fair = state.market.fair && day >= state.market.fair.day ? state.market.fair.factor : 1;
      // święto miodu (events/branches.js): pierwszy targ od ogłoszenia – większy popyt na miód
      const boost = state.market.boost && day >= state.market.boost.fromDay && state.market.boost.items.includes(id) ? state.market.boost.factor : 1;
      m.demandToday = def.demand * seasonalDemandFactor(data, state.time.minute) * festival * fair * boost;
      m.demandAcc = 0;
      m.soldToday = 0;
      m.revenueToday = 0;
    }
    if (state.market.fair && day >= state.market.fair.day) state.market.fair = null;
    if (state.market.boost && day >= state.market.boost.fromDay) state.market.boost = null;
    events.push({ type: 'marketOpened', day, festival: hours.festival });
  } else if (session.open && mod === session.closeMinute) {
    closeMarket(state, data, events, hooks);
  } else if (session.open && (mod - session.openMinute) % data.balance.market.batchMinutes === 0) {
    marketTick(state, data, events, hooks.onSale);
  }
}

function closeMarket(state, data, events, hooks) {
  marketTick(state, data, events, hooks.onSale);
  state.market.session.open = false;
  // cena rynkowa idzie w stronę średniej ceny transakcji
  for (const [id, m] of Object.entries(state.market.items)) {
    const def = marketDef(data, id);
    if (m.soldToday > 0 && def) {
      const avg = m.revenueToday / m.soldToday;
      const ref = def.basePrice * seasonalPriceFactor(data, state.time.minute, id);
      const target = Math.max(def.minFactor, Math.min(1.5, avg / ref));
      m.factor = Math.max(def.minFactor, m.factor * 0.5 + target * 0.5);
    }
  }
  // niesprzedany towar wraca do magazynu, zwierzęta zostają w budynkach (zdejmujemy je ze straganu)
  for (const farm of state.farms) returnStall(farm, events);
  events.push({ type: 'marketClosed' });
}

/** Zdejmuje wszystko ze straganu (koniec targu, bankructwo, „Zabierz”). item = tylko ten towar. */
export function returnStall(farm, events = [], item = null) {
  const s = farm.stall;
  let total = 0;
  for (const [id, qty] of Object.entries(s.goods)) {
    if (item && id !== item) continue;
    if (id === 'pumpkin' && s.pumpkinWeights?.length) {
      // dynie mają wagę (konkurs dożynkowy) – wracają na listę
      farm.pumpkins = [...(farm.pumpkins ?? []), ...s.pumpkinWeights];
      farm.inventory.pumpkin = farm.pumpkins.length;
      s.pumpkinWeights = [];
      events.push({ type: 'stallReturned', farmId: farm.id, item: id, qty });
      total += qty;
    } else if (qty > 0) {
      farm.inventory[id] = Math.round(((farm.inventory[id] ?? 0) + qty) * 100) / 100;
      events.push({ type: 'stallReturned', farmId: farm.id, item: id, qty });
      total += qty;
    }
    delete s.goods[id];
  }
  for (const [id, list] of Object.entries(s.animals)) {
    if (item && id !== item) continue;
    if (list.length) events.push({ type: 'stallReturned', farmId: farm.id, item: id, qty: list.length });
    total += list.length;
    delete s.animals[id];
  }
  return total;
}

/** Cena, jaką gospodarstwo ma na straganie dla towaru (null w ustawieniach = rynkowa). */
export function stallAsk(state, data, farm, item = 'egg') {
  return round2(stallPriceOf(farm, item) ?? marketPrice(state, data, item));
}

/**
 * Jedna „partia” kupujących (co batchMinutes minut) – osobno dla każdego towaru na targu.
 * Zwykli kupujący biorą do wysokości dziennego popytu, łowcy okazji – ponad popyt,
 * ale tylko z tanich straganów, a każda taka sztuka obniża cenę.
 */
export function marketTick(state, data, events, onSale) {
  const cfg = data.balance.market;
  const s = state.market.session;
  const batches = Math.max(1, (s.closeMinute - s.openMinute) / cfg.batchMinutes);
  const mod = minuteOfDay(state.time.minute, data);
  const batchesLeft = Math.max(1, (s.closeMinute - mod) / cfg.batchMinutes);
  const all = [];
  for (const item of marketGoods(data)) {
    const m = state.market.items[item];
    if (!m) continue;
    m.demandAcc += m.demandToday / batches;
    let regular = Math.floor(m.demandAcc);
    m.demandAcc -= regular;
    const sellers = state.farms.filter((f) => !f.bankrupt && stallUnits(f, item) > 0);
    if (!sellers.length) continue;
    const def = marketDef(data, item);
    const sales = new Map();
    const sell = (farm, ask) => {
      const rec = sales.get(farm) ?? { qty: 0, total: 0, ask, animalIds: [] };
      const animals = farm.stall.animals[item];
      if (animals?.length) rec.animalIds.push(animals.shift());
      else farm.stall.goods[item] -= 1;
      m.soldToday += 1;
      m.revenueToday += ask;
      rec.qty += 1;
      rec.total += ask;
      sales.set(farm, rec);
    };
    const effective = (farm) => stallAsk(state, data, farm, item) / (1 + farm.reputation * cfg.qualityRepWeight);
    // zwykli kupujący
    while (regular > 0) {
      const P = marketPrice(state, data, item);
      const open = sellers.filter((f) => stallUnits(f, item) > 0 && effective(f) <= P * def.maxOverPrice);
      if (!open.length) break;
      let best = open[0];
      for (const f of open) if (effective(f) < effective(best) - 1e-9 || (Math.abs(effective(f) - effective(best)) < 1e-9 && random(state) < 0.5)) best = f;
      sell(best, stallAsk(state, data, best, item));
      regular -= 1;
    }
    // łowcy okazji: tylko gdy popyt już wyczerpany, tylko z tanich straganów, każda sztuka zbija cenę
    const remaining = sellers.reduce((sum, f) => sum + stallUnits(f, item), 0);
    const demandLeft = Math.max(0, m.demandToday - m.soldToday);
    if (remaining > demandLeft) {
      let bargains = Math.ceil(((remaining - demandLeft) * def.overflowShare) / batchesLeft);
      while (bargains > 0) {
        const P = marketPrice(state, data, item);
        const cheap = sellers.filter((f) => stallUnits(f, item) > 0 && stallAsk(state, data, f, item) <= P + 1e-9);
        if (!cheap.length) break;
        const f = cheap[Math.floor(random(state) * cheap.length)];
        sell(f, stallAsk(state, data, f, item));
        m.factor = Math.max(def.minFactor, m.factor * (1 - def.dropPerUnit));
        bargains -= 1;
      }
    }
    for (const f of sellers) {
      if (f.stall.goods[item] <= 0) delete f.stall.goods[item];
      if (f.stall.animals[item] && !f.stall.animals[item].length) delete f.stall.animals[item];
    }
    for (const [farm, rec] of sales) {
      onSale?.(farm, item, rec);
      all.push({ farmId: farm.id, item, qty: rec.qty, total: round2(rec.total) });
    }
  }
  if (all.length) events.push({ type: 'marketBatch', sales: all });
}

/** Ile sztuk towaru gospodarstwo ma teraz na straganie (towar + zwierzęta). */
function stallUnits(farm, item) {
  return (farm.stall.goods[item] ?? 0) + (farm.stall.animals[item]?.length ?? 0);
}
