// Jeden krok symulacji = 1 minuta gry. Tu spotykają się wszystkie systemy:
// kury (animals.js), rynek (market.js), zdarzenia (events/), zamówienia, działki, pomocnicy, statystyki,
// a od etapu 4 pole, łąka, pogoda, obora, chlewik i miasteczko (farming/tick.js).
import { calendarOf, minuteOfDay, isDaytimeForHens } from './time.js';
import { farmMinute, farmMidnight, isCoopSick, isHenSad, hasRooster } from './animals.js';
import { marketClock, marketMidnight, marketPrice } from './market.js';
import { eventsMidnight, eventsMinute } from './events/index.js';
import { scenarioTick } from './scenarios.js';
import { updateGossip } from './gossip.js';
import { addXp, markFirst } from './progression.js';
import { earn, spend, roundMoney } from './economy.js';
import { param, difficultyParam } from './params.js';
import { ordersTick } from './orders.js';
import { landMidnight, landMinute } from './land.js';
import { helperMidnight } from './helpers.js';
import { recordStat, dailySnapshot } from './stats.js';
import { ranking } from './ranking.js';
import { farmingMidnight, farmingMinute } from './farming/tick.js';
import { enforceCapacity, crowdWarnings } from './capacity.js';

export { isHenSad };

function onMarketSale(state, data, events) {
  return (farm, rec) => {
    const total = roundMoney(param(data, farm, 'marketPrice', rec.total));
    earn(farm, total, 'eggs');
    farm.stats.eggsSoldMarket += rec.qty;
    farm.stats.weekMarketSold += rec.qty;
    recordStat(state, data, farm, 'soldMarket', rec.qty);
    recordStat(state, data, farm, 'eggRevenue', total);
    if (farm.ownerType === 'player' && state.playerStats) state.playerStats.today.marketRevenue += total;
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
  // statystyki gracza za miniony dzień (przed zmianami nowego dnia)
  const player = state.farms.find((f) => f.ownerType === 'player');
  if (player && state.playerStats) {
    const rows = ranking(state, data);
    const row = rows.find((r) => r.farm === player);
    dailySnapshot(state, data, player, { wealth: row?.wealth ?? player.cash, rank: row?.position ?? 1 });
  }
  marketMidnight(state, data);
  const ctx = { minute: state.time.minute, season: cal.season };
  for (const farm of state.farms) {
    farmMidnight(state, data, farm, ctx, events);
    if (farm.bankrupt) continue;
    helperMidnight(state, data, farm, events, (f, amount) => spend(f, amount, 'helper'));
    farm.negativeDays = farm.cash < 0 ? farm.negativeDays + 1 : 0;
    const limit = difficultyParam(state, 'bankruptcyDays');
    if (limit > 0 && farm.negativeDays >= limit) {
      farm.bankrupt = true;
      farm.inventory.egg += farm.stall.egg;
      farm.stall.egg = 0;
      farm.helpers = [];
      if (farm.work) farm.work.queue = [];
      events.push({ type: 'farmBankrupt', farmId: farm.id });
    }
  }
  if (cal.weekday === 0) {
    for (const farm of state.farms) {
      const healthy = !farm.coops.some((c) => isCoopSick(c, state.time.minute)) && !farm.animals.some((a) => isHenSad(a, data));
      if (healthy) farm.reputation = Math.min(100, farm.reputation + data.balance.reputation.healthyWeek);
      farm.stats.weekMarketSold = 0;
    }
  }
  farmingMidnight(state, data, events);
  eventsMidnight(state, data, events);
  landMidnight(state, data, events);
  events.push({ type: 'dayStarted', day: cal.day, weekday: cal.weekday, season: cal.season.id, seasonChanged: cal.dayInSeason === 1 });
}

/** Jeden krok = 1 minuta gry. Zwraca listę zdarzeń. */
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
  farmingMinute(state, data, events, mod);
  // siatka bezpieczeństwa pojemności (etap 5.1): po wszystkich porodach i wylęgach doby – nadwyżka do kojca
  if (mod === 0) for (const farm of state.farms) enforceCapacity(state, data, farm, events);
  if (mod % 60 === 30) for (const farm of state.farms) crowdWarnings(data, farm, events);
  scenarioTick(state, data, events);
  ordersTick(state, data, events, mod);
  landMinute(state, data, events, (farm, amount) => spend(farm, amount, 'land'));

  if (mod === 6 * 60) events.push({ type: 'gossip', ...updateGossip(state, data) });
  if (mod === Math.round((cal.season.sunrise + 0.2) * 60)) {
    for (const farm of state.farms) {
      for (const c of farm.coops) if (hasRooster(farm, c.id)) events.push({ type: 'roosterCrow', farmId: farm.id, coopId: c.id });
    }
  }
  return events;
}
