// Jeden krok symulacji = 1 minuta gry. Tu spotykają się wszystkie systemy:
// kury (animals.js), rynek (market.js), zdarzenia (events/), plotki, bankructwo.
import { calendarOf, minuteOfDay, isDaytimeForHens } from './time.js';
import { farmMinute, farmMidnight, isCoopSick, isHenSad, hasRooster } from './animals.js';
import { marketClock, marketMidnight, marketPrice } from './market.js';
import { eventsMidnight, eventsMinute } from './events/index.js';
import { updateGossip } from './gossip.js';
import { addXp, markFirst } from './progression.js';
import { earn, roundMoney } from './economy.js';
import { param, difficultyParam } from './params.js';

export { isHenSad };

/** Co się dzieje, gdy kupujący na targu kupią jajka ze straganu. */
function onMarketSale(state, data, events) {
  return (farm, rec) => {
    const total = roundMoney(param(data, farm, 'marketPrice', rec.total));
    earn(farm, total);
    farm.stats.eggsSoldMarket += rec.qty;
    farm.stats.weekMarketSold += rec.qty;
    const P = marketPrice(state, data, 'egg');
    const ask = rec.total / rec.qty;
    const r = data.balance.reputation;
    let rep = 0;
    if (ask >= P * data.balance.market.fairThreshold) rep += r.fairSalePerEgg * rec.qty;
    if (ask < P * data.balance.market.dumpThreshold) rep += r.dumpPerEgg * rec.qty;
    if (farm.coops.some((c) => isCoopSick(c, state.time.minute))) rep += r.sickSalePerEgg * rec.qty;
    farm.reputation = Math.max(0, Math.min(100, farm.reputation + rep));
    addXp(data, farm, 'eggSoldMarket', rec.qty, events);
    markFirst(data, farm, 'sellMarket', events);
    events.push({ type: 'sold', farmId: farm.id, place: 'market', item: 'egg', qty: rec.qty, total });
  };
}

function midnight(state, data, cal, events) {
  marketMidnight(state, data);
  const ctx = { minute: state.time.minute, season: cal.season };
  for (const farm of state.farms) {
    farmMidnight(state, data, farm, ctx, events);
    // bankructwo: zbyt długo na minusie
    if (farm.bankrupt) continue;
    farm.negativeDays = farm.cash < 0 ? farm.negativeDays + 1 : 0;
    const limit = difficultyParam(state, 'bankruptcyDays');
    if (limit > 0 && farm.negativeDays >= limit) {
      farm.bankrupt = true;
      farm.inventory.egg += farm.stall.egg;
      farm.stall.egg = 0;
      events.push({ type: 'farmBankrupt', farmId: farm.id });
    }
  }
  // nowy tydzień: reputacja za zdrowe stado, reset udziału w targu
  if (cal.weekday === 0) {
    for (const farm of state.farms) {
      const healthy = !farm.coops.some((c) => isCoopSick(c, state.time.minute)) && !farm.animals.some((a) => isHenSad(a, data));
      if (healthy) farm.reputation = Math.min(100, farm.reputation + data.balance.reputation.healthyWeek);
      farm.stats.weekMarketSold = 0;
    }
  }
  eventsMidnight(state, data, events);
  events.push({ type: 'dayStarted', day: cal.day, weekday: cal.weekday, season: cal.season.id, seasonChanged: cal.dayInSeason === 1 });
}

/** Jeden krok = 1 minuta gry. Zwraca listę zdarzeń. `aiDecide` – decyzje botów w zdarzeniach. */
export function stepMinute(state, data, aiDecide) {
  const events = [];
  state.time.minute += 1;
  const minute = state.time.minute;
  const mod = minuteOfDay(minute, data);
  const cal = calendarOf(minute, data);
  if (mod === 0) midnight(state, data, cal, events);

  const ctx = { minute, mod, season: cal.season, daytime: isDaytimeForHens(minute, data) };
  for (const farm of state.farms) farmMinute(state, data, farm, ctx, events);

  marketClock(state, data, events, { onSale: onMarketSale(state, data, events) });
  eventsMinute(state, data, events, aiDecide);

  if (mod === 6 * 60) events.push({ type: 'gossip', ...updateGossip(state, data) });
  if (mod === Math.round((cal.season.sunrise + 0.2) * 60)) {
    for (const farm of state.farms) {
      for (const c of farm.coops) if (hasRooster(farm, c.id)) events.push({ type: 'roosterCrow', farmId: farm.id, coopId: c.id });
    }
  }
  return events;
}
