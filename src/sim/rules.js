// Jeden krok symulacji = 1 minuta gry. Tu spotykają się wszystkie systemy:
// kury (animals.js), rynek (market.js), zdarzenia (events/), zamówienia, działki, pomocnicy, statystyki,
// a od etapu 4 pole, łąka, pogoda, obora, chlewik i miasteczko (farming/tick.js).
import { calendarOf, minuteOfDay, isDaytimeForHens } from './time.js';
import { farmMinute, farmMidnight, isCoopSick, isHenSad, hasRooster } from './animals.js';
import { marketClock, marketMidnight, returnStall } from './market.js';
import { settleMarketSale, autoSellTick } from './trade.js';
import { eventsMidnight, eventsMinute } from './events/index.js';
import { scenarioTick } from './scenarios.js';
import { updateGossip } from './gossip.js';
import { spend } from './economy.js';
import { difficultyParam } from './params.js';
import { ordersTick } from './orders.js';
import { landMidnight, landMinute } from './land.js';
import { helperMidnight } from './helpers.js';
import { dailySnapshot } from './stats.js';
import { ranking } from './ranking.js';
import { farmingMidnight, farmingMinute } from './farming/tick.js';
import { enforceCapacity, crowdWarnings } from './capacity.js';
import { automationHourly, automationMidnight } from './automation.js';

export { isHenSad };

/** Sprzedaż na targu (każdy towar) – rozliczenie w trade.js. */
function onMarketSale(state, data, events) {
  return (farm, item, rec) => settleMarketSale(state, data, farm, item, rec, events);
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
    automationMidnight(state, data, farm, events); // etap 5.1: opłaty za prąd/wodę/paliwo urządzeń
    farm.negativeDays = farm.cash < 0 ? farm.negativeDays + 1 : 0;
    const limit = difficultyParam(state, 'bankruptcyDays');
    if (limit > 0 && farm.negativeDays >= limit) {
      farm.bankrupt = true;
      returnStall(farm, events);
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
  if (mod % 60 === 10) for (const farm of state.farms) if (!farm.bankrupt) automationHourly(state, data, farm); // poidła z zaworem, kroplówka
  scenarioTick(state, data, events);
  ordersTick(state, data, events, mod);
  if (mod % 15 === 0) autoSellTick(state, data, events, mod); // etap 5.1: automatyczna sprzedaż nadwyżek
  landMinute(state, data, events, (farm, amount) => spend(farm, amount, 'land'));

  if (mod === 6 * 60) events.push({ type: 'gossip', ...updateGossip(state, data) });
  if (mod === Math.round((cal.season.sunrise + 0.2) * 60)) {
    for (const farm of state.farms) {
      for (const c of farm.coops) if (hasRooster(farm, c.id)) events.push({ type: 'roosterCrow', farmId: farm.id, coopId: c.id });
    }
  }
  return events;
}
