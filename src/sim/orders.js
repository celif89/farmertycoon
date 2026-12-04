// Zamówienia od mieszkańców: szablony w src/data/orders.json.
// Kilka otwartych zamówień naraz; gospodarstwo może je przyjąć (rezerwacja) albo od razu zrealizować.
// Kto pierwszy, ten lepszy – boty też realizują zamówienia. Przyjęte i niezrealizowane = mniejsza reputacja.
import { rarityRank } from './breeds.js';
import { random, randomInt } from './rng.js';
import { calendarOf, dayOf, minuteOfDay } from './time.js';
import { marketPrice } from './market.js';
import { roundMoney, earn, spend } from './economy.js';
import { addXp, markFirst, isUnlocked } from './progression.js';
import { recordStat, recordBest } from './stats.js';
import { isOld } from './animals.js';
import { fillText } from './events/index.js';
import { takeItem } from './farming/storage.js';
import { takeMilk } from './farming/livestock.js';
import { hasTractor, hasTool } from './farming/machines.js';

/** Towary z magazynu (nie zwierzęta i nie jajka) – od etapu 4. */
export const PRODUCE_ITEMS = [
  'milk', 'potato', 'cabbage', 'pumpkin', 'hay', 'wheat', 'barley',
  // etap 5: ogródek, sad, pasieka, obornik króliczy
  'radish', 'carrot', 'lettuce', 'parsley', 'strawberry', 'apple', 'pear', 'plum', 'cherry',
  'honeyRapeseed', 'honeyLime', 'honeyBuckwheat', 'honeyAcacia', 'honeyMulti', 'honeyDew', 'wax', 'rabbitManure',
];

/** Zamówienia na żywe zwierzęta z farm.livestock (etap 5): króliki i tuczniki. */
export const LIVESTOCK_ORDER_ITEMS = ['rabbit', 'fattener'];

/** Zagony, które gospodarstwo-zleceniodawca chce mieć zaorane (usługa). */
function serviceBeds(state, farmId) {
  const f = state.farms.find((x) => x.id === farmId);
  if (!f || f.bankrupt) return [];
  const busy = new Set([
    ...(f.work?.queue ?? []).map((t) => t.bedId),
    ...state.farms.flatMap((x) => (x.work?.queue ?? []).filter((t) => t.targetFarmId === farmId).map((t) => t.bedId)),
  ]);
  return (f.beds ?? []).filter((b) => !b.crop && b.soil !== 'plowed' && !busy.has(b.id));
}

const MPD = (data) => data.balance.time.minutesPerDay;

function holidayWithin(data, minute, holidayId, days) {
  for (let d = 0; d <= days; d++) {
    const cal = calendarOf(minute + d * MPD(data), data);
    if (cal.holiday?.id === holidayId) return true;
  }
  return false;
}

function templateAllowed(state, data, t) {
  const cal = calendarOf(state.time.minute, data);
  if (t.seasons && !t.seasons.includes(cal.season.id)) return false;
  if (t.minDay && cal.day < t.minDay) return false;
  if (t.beforeHoliday && !holidayWithin(data, state.time.minute, t.beforeHoliday, t.days[1] + 1)) return false;
  if (state.orders.active.some((o) => o.templateId === t.id)) return false;
  // zamówienia na płody i mleko pojawiają się dopiero, gdy ktoś we wsi może je spełnić
  if (t.unlock && !state.farms.some((f) => !f.bankrupt && isUnlocked(data, f, t.unlock))) return false;
  if (t.service && serviceBeds(state, t.serviceFor).length < t.qty[0]) return false;
  return true;
}

export function createOrder(state, data, t) {
  let qty = randomInt(state, t.qty[0], t.qty[1]);
  const beds = t.service ? serviceBeds(state, t.serviceFor) : [];
  if (t.service) qty = Math.min(qty, beds.length);
  const days = randomInt(state, t.days[0], t.days[1]);
  const deadline = state.time.minute + days * MPD(data) - minuteOfDay(state.time.minute, data) + 18 * 60;
  const urgent = deadline - state.time.minute <= data.balance.orders.urgentHours * 60;
  const priceItem = state.market.items?.[t.item] ? t.item : 'egg';
  let unit = t.price ?? roundMoney(marketPrice(state, data, priceItem) * (t.priceFactor ?? 1.3));
  if (urgent) unit = roundMoney(unit * data.balance.orders.urgentBonus);
  const deadlineCal = calendarOf(deadline, data);
  const order = {
    id: `ord${state.orders.nextId++}`, templateId: t.id, client: t.client, icon: t.icon,
    text: fillText(t.text, { qty }), item: t.item, breed: t.breed ?? null, qty,
    unitPrice: unit, total: roundMoney(unit * qty), deadline, deadlineText: `${deadlineCal.weekdayName.toLowerCase()} (dzień ${deadlineCal.day}) 18:00`,
    urgent, xp: t.xp, rep: t.rep, takenBy: null, createdDay: dayOf(state.time.minute, data), notFor: t.notFor ?? null,
  };
  if (t.subscription) {
    // dostawa codziennie przez kilka dni – termin liczony od przyjęcia
    Object.assign(order, { subscription: t.subscription, delivered: 0, total: roundMoney(unit * qty * t.subscription), deliverHour: data.balance.orders.deliverHour });
  }
  if (t.service) Object.assign(order, { service: t.service, serviceFor: t.serviceFor, bedIds: beds.slice(0, qty).map((b) => b.id), done: 0 });
  state.orders.active.push(order);
  return order;
}

/** Codziennie rano: nowe zamówienia; co godzinę: przeterminowane. */
export function ordersTick(state, data, events, mod) {
  const cfg = data.balance.orders;
  if (mod % 60 === 0) {
    for (const o of [...state.orders.active]) {
      if (state.time.minute < o.deadline) continue;
      if (o.takenBy && (o.subscription || o.service)) continue; // trwające dostawy i usługi kończą się same
      state.orders.active = state.orders.active.filter((x) => x !== o);
      if (o.takenBy) {
        const farm = state.farms.find((f) => f.id === o.takenBy);
        if (farm) {
          farm.reputation = Math.max(0, farm.reputation + cfg.failRep);
          farm.stats.ordersFailed += 1;
        }
        events.push({ type: 'orderFailed', farmId: o.takenBy, orderId: o.id, client: o.client });
      } else events.push({ type: 'orderExpired', orderId: o.id, client: o.client });
    }
  }
  if (mod === cfg.deliverHour * 60) deliverSubscriptions(state, data, events);
  if (mod !== cfg.generateHour * 60) return;
  let guard = 0;
  while (state.orders.active.filter((o) => !o.takenBy).length < cfg.targetActive && guard++ < 20) {
    const pool = data.orders.templates.filter((t) => templateAllowed(state, data, t));
    if (!pool.length) break;
    const total = pool.reduce((s, t) => s + t.weight, 0);
    let r = random(state) * total;
    const t = pool.find((x) => (r -= x.weight) <= 0) ?? pool[0];
    const o = createOrder(state, data, t);
    events.push({ type: 'orderNew', orderId: o.id, client: o.client, urgent: o.urgent });
  }
}

/** Zwierzęta, które pasują do zamówienia (najpierw te „najmniej cenne”). */
export function animalsForOrder(data, farm, order) {
  const rank = (a) => rarityRank(data, a.breed);
  if (order.item === 'rabbit') {
    // najpierw podrośnięte młode, potem dorosłe – ale zostaje co najmniej jedna samica i jeden samiec do rozpłodu
    const rabbits = (farm.livestock ?? []).filter((a) => a.species === 'rabbit');
    const kits = rabbits.filter((a) => a.role === 'kit' && a.ageDays >= data.rabbits.shop.kitSellAgeDays).sort((x, y) => rank(x) - rank(y) || y.ageDays - x.ageDays);
    const spare = (role) => rabbits.filter((a) => a.role === role).sort((x, y) => rank(x) - rank(y) || y.ageDays - x.ageDays).slice(1);
    return [...kits, ...spare('buck'), ...spare('doe').filter((a) => a.pregnantDays === null)];
  }
  if (order.item === 'fattener') {
    const min = data.livestock.pig.targetWeight * data.balance.orders.fattenerMinWeight;
    return (farm.livestock ?? []).filter((a) => a.species === 'pig' && a.role === 'fattener' && a.weight >= min).sort((x, y) => y.weight - x.weight);
  }
  const list = farm.animals.filter((a) => !a.brood && a.activity !== 'roof');
  switch (order.item) {
    // zawsze najpierw zwierzęta zwykłych ras – rasowe oddajemy na końcu
    case 'chick': return list.filter((a) => a.stage === 'chick').sort((x, y) => rank(x) - rank(y) || x.ageDays - y.ageDays);
    case 'rooster': {
      const r = list.filter((a) => a.stage === 'adult' && a.sex === 'rooster' && (!order.breed || a.breed === order.breed));
      // potem koguty z kurników, w których jest więcej niż jeden
      const inCoop = (a) => list.filter((b) => b.coopId === a.coopId && b.sex === 'rooster' && b.stage === 'adult').length;
      return r.sort((x, y) => rank(x) - rank(y) || inCoop(y) - inCoop(x));
    }
    case 'hen': return list.filter((a) => a.stage === 'adult' && a.sex === 'hen' && (!order.breed || a.breed === order.breed));
    case 'oldHen': return list.filter((a) => a.stage === 'adult' && a.sex === 'hen').sort((x, y) => rank(x) - rank(y) || (isOld(data, y) ? 1 : 0) - (isOld(data, x) ? 1 : 0) || y.ageDays - x.ageDays);
    default: return [];
  }
}

/** Czy gospodarstwo ma czym zrealizować zamówienie. */
export function canFulfill(data, farm, order) {
  if (order.service) return canDoService(farm, order);
  if (order.subscription) return (farm.inventory[order.item] ?? 0) >= order.qty;
  if (['egg', 'eggPremium', 'eggGolden', ...PRODUCE_ITEMS].includes(order.item)) return (farm.inventory[order.item] ?? 0) >= order.qty;
  return animalsForOrder(data, farm, order).length >= order.qty;
}

/** Codzienne dostawy (np. mleko dla Pani Zosi): biorą towar z magazynu; brak = zerwana umowa. */
function deliverSubscriptions(state, data, events) {
  for (const o of [...state.orders.active]) {
    if (!o.subscription || !o.takenBy) continue;
    const farm = state.farms.find((f) => f.id === o.takenBy);
    if (!farm) continue;
    if ((farm.inventory[o.item] ?? 0) < o.qty) {
      state.orders.active = state.orders.active.filter((x) => x !== o);
      farm.reputation = Math.max(0, farm.reputation + data.balance.orders.failRep * 2);
      farm.stats.ordersFailed += 1;
      events.push({ type: 'orderFailed', farmId: farm.id, orderId: o.id, client: o.client, subscription: true });
      continue;
    }
    const pay = roundMoney(o.unitPrice * o.qty);
    takeProduce(farm, o.item, o.qty);
    o.delivered += 1;
    earn(farm, pay, 'orders');
    if (o.item === 'milk') { recordStat(state, data, farm, 'milkSold', o.qty); farm.stats.milkSold = Math.round(((farm.stats.milkSold ?? 0) + o.qty) * 10) / 10; }
    events.push({ type: 'orderDelivery', farmId: farm.id, orderId: o.id, client: o.client, qty: o.qty, item: o.item, total: pay, delivered: o.delivered, of: o.subscription });
    if (o.delivered >= o.subscription) completeOrder(state, data, farm, o, events);
  }
}

/** Zabiera towar na zamówienie (mleko – najstarsze partie, dynie – najmniejsze). */
export function takeProduce(farm, item, qty) {
  if (item === 'milk') return takeMilk(farm, qty).liters;
  return takeItem(farm, item, qty);
}

/** Czy gospodarstwo może podjąć się usługi (np. orki u sąsiada). */
export function canDoService(farm, order) {
  if (order.service === 'plow') return hasTractor(farm) && hasTool(farm, 'plow');
  return false;
}

/** Koniec zamówienia (wypłata już była): reputacja, PD, statystyki, zdarzenie orderDone. */
export function completeOrder(state, data, farm, o, events) {
  state.orders.active = state.orders.active.filter((x) => x !== o);
  farm.reputation = Math.min(100, farm.reputation + o.rep + data.balance.reputation.orderDone);
  farm.stats.ordersDone += 1;
  recordStat(state, data, farm, 'ordersDone');
  recordStat(state, data, farm, 'villageActivity');
  recordBest(state, data, farm, 'biggestSale', o.total, o.client);
  events.push({ type: 'orderDone', farmId: farm.id, orderId: o.id, client: o.client, total: o.total, item: o.item, qty: o.qty });
  addXp(data, farm, 'orderDone', 1, events);
  markFirst(data, farm, 'order', events);
}

/** Usługa (orka u sąsiada): po każdym skończonym zagonie. Na końcu płaci zleceniodawca. */
export function serviceTaskDone(state, data, farm, orderId, events) {
  const o = state.orders.active.find((x) => x.id === orderId);
  if (!o) return;
  o.done += 1;
  if (o.done < o.bedIds.length) return;
  const client = state.farms.find((f) => f.id === o.serviceFor);
  if (client) spend(client, o.total, 'services');
  earn(farm, o.total, 'services');
  farm.stats.servicesDone = (farm.stats.servicesDone ?? 0) + 1;
  addXp(data, farm, 'serviceDone', 1, events);
  completeOrder(state, data, farm, o, events);
}
