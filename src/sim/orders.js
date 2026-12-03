// Zamówienia od mieszkańców: szablony w src/data/orders.json.
// Kilka otwartych zamówień naraz; gospodarstwo może je przyjąć (rezerwacja) albo od razu zrealizować.
// Kto pierwszy, ten lepszy – boty też realizują zamówienia. Przyjęte i niezrealizowane = mniejsza reputacja.
import { rarityRank } from './breeds.js';
import { random, randomInt } from './rng.js';
import { calendarOf, dayOf, minuteOfDay } from './time.js';
import { marketPrice } from './market.js';
import { roundMoney } from './economy.js';
import { isOld } from './animals.js';
import { fillText } from './events/index.js';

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
  return true;
}

export function createOrder(state, data, t) {
  const qty = randomInt(state, t.qty[0], t.qty[1]);
  const days = randomInt(state, t.days[0], t.days[1]);
  const deadline = state.time.minute + days * MPD(data) - minuteOfDay(state.time.minute, data) + 18 * 60;
  const urgent = deadline - state.time.minute <= data.balance.orders.urgentHours * 60;
  let unit = t.price ?? roundMoney(marketPrice(state, data, 'egg') * (t.priceFactor ?? 1.3));
  if (urgent) unit = roundMoney(unit * data.balance.orders.urgentBonus);
  const deadlineCal = calendarOf(deadline, data);
  const order = {
    id: `ord${state.orders.nextId++}`, templateId: t.id, client: t.client, icon: t.icon,
    text: fillText(t.text, { qty }), item: t.item, breed: t.breed ?? null, qty,
    unitPrice: unit, total: roundMoney(unit * qty), deadline, deadlineText: `${deadlineCal.weekdayName.toLowerCase()} (dzień ${deadlineCal.day}) 18:00`,
    urgent, xp: t.xp, rep: t.rep, takenBy: null, createdDay: dayOf(state.time.minute, data), notFor: t.notFor ?? null,
  };
  state.orders.active.push(order);
  return order;
}

/** Codziennie rano: nowe zamówienia; co godzinę: przeterminowane. */
export function ordersTick(state, data, events, mod) {
  const cfg = data.balance.orders;
  if (mod % 60 === 0) {
    for (const o of [...state.orders.active]) {
      if (state.time.minute < o.deadline) continue;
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
  if (['egg', 'eggPremium', 'eggGolden'].includes(order.item)) return (farm.inventory[order.item] ?? 0) >= order.qty;
  return animalsForOrder(data, farm, order).length >= order.qty;
}
