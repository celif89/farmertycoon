// Miasteczko gminne: skup zboża (cena zależy od pory roku i podaży – po żniwach tanio),
// skup żywca (cena za kg się waha), sklep z maszynami i paliwem, mechanik.
// Zlewnia mleka we wsi: wóz przyjeżdża rano i zabiera mleko z baniek przy drodze.
import { random } from '../rng.js';
import { calendarOf, dayOf, minuteOfDay } from '../time.js';
import { roundMoney, earn } from '../economy.js';
import { addXp, markFirst } from '../progression.js';
import { recordStat } from '../stats.js';
import { takeMilk } from './livestock.js';

export function createTownState(data) {
  const grain = {};
  for (const id of Object.keys(data.town.grain)) grain[id] = { factor: 1, soldToday: 0 };
  return { grain, pigPrice: data.town.pigPricePerKg, dairyBonusUntil: 0, history: [] };
}

export function isTownOpen(state, data, minute = state.time.minute) {
  const cal = calendarOf(minute, data);
  const h = minuteOfDay(minute, data) / 60;
  const [o, c] = data.town.openHours;
  return h >= o && h < c && !data.town.closedWeekdays.includes(cal.weekday);
}

/** Cena skupu zboża teraz (za kg). */
export function grainPrice(state, data, item, minute = state.time.minute) {
  const def = data.town.grain[item];
  if (!def) return 0;
  const season = calendarOf(minute, data).season.id;
  return roundMoney(def.base * (data.town.grainSeason[season] ?? 1) * (state.town.grain[item]?.factor ?? 1) * 100) / 100;
}

/** Sprzedaż zboża: każdy kg obniża cenę (wszyscy sprzedają po żniwach naraz). */
export function sellGrain(state, data, farm, item, qty) {
  const T = data.town;
  let total = 0;
  const g = state.town.grain[item];
  // sprzedaż partiami po 10 kg – cena spada w trakcie
  let left = qty;
  while (left > 0) {
    const n = Math.min(10, left);
    total += n * grainPrice(state, data, item);
    g.factor = Math.max(T.minSupplyFactor, g.factor * (1 - T.supplyDropPerKg * n));
    g.soldToday += n;
    left -= n;
  }
  return roundMoney(total);
}

export function townMidnight(state, data) {
  const T = data.town;
  const t = state.town;
  for (const [id, g] of Object.entries(t.grain)) {
    g.factor += (1 - g.factor) * T.supplyRecovery;
    t.history.push({ day: dayOf(state.time.minute - 1, data), item: id, price: grainPrice(state, data, id, state.time.minute - 1), sold: g.soldToday });
    g.soldToday = 0;
  }
  // cena żywca: błądzenie losowe z powrotem do średniej
  const mean = T.pigPricePerKg;
  t.pigPrice = roundMoney(Math.max(mean * 0.7, Math.min(mean * 1.3, t.pigPrice + (mean - t.pigPrice) * T.pigReversion + (random(state) - 0.5) * 2 * T.pigNoise * mean)));
  t.history.push({ day: dayOf(state.time.minute - 1, data), item: 'pig', price: t.pigPrice });
  while (t.history.length > 60) t.history.shift();
}

export function dairyPrice(state, data) {
  const bonus = state.town.dairyBonusUntil > state.time.minute ? data.town.dairy.bonusFactor : 1;
  return roundMoney(data.town.dairy.pricePerLiter * bonus * 100) / 100;
}

/** Wóz ze zlewni: zabiera mleko ponad rezerwę (na zamówienia) i płaci od razu. */
export function dairyTruck(state, data, events) {
  const price = dairyPrice(state, data);
  for (const farm of state.farms) {
    if (farm.bankrupt) continue;
    const reserve = farm.dairyReserve ?? 0;
    const avail = (farm.inventory.milk ?? 0) - reserve;
    if (avail < 0.5) continue;
    const { liters, value } = takeMilk(farm, Math.floor(avail * 10) / 10);
    const total = roundMoney(value * price);
    if (total <= 0) continue;
    earn(farm, total, 'milk');
    farm.stats.milkSold = Math.round(((farm.stats.milkSold ?? 0) + liters) * 10) / 10;
    recordStat(state, data, farm, 'milkSold', liters);
    recordStat(state, data, farm, 'milkRevenue', total);
    addXp(data, farm, 'milked', Math.ceil(liters / 10), events);
    markFirst(data, farm, 'sellMilk', events);
    events.push({ type: 'milkCollected', farmId: farm.id, liters, total, price });
  }
}
