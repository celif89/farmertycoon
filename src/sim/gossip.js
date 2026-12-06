// Plotki Krysi (raz dziennie rano) – oparte na prawdziwym stanie symulacji.
// Teksty w src/data/events.json → gossip.
import { calendarOf, dayOf } from './time.js';
import { nextMarketDay, marketPrice, forecastPrice } from './market.js';
import { marketGoods } from './goods.js';
import { stockOf } from './trade.js';
import { isCoopSick, dailyFeedNeed } from './animals.js';
import { param } from './params.js';
import { fillText } from './events/index.js';
import { playerFarm } from './state.js';

function feedDays(data, farm, season) {
  const need = farm.animals.reduce((s, a) => s + dailyFeedNeed(data, farm, a, season), 0) || 1;
  const portions = farm.inventory.feed * data.balance.feed.portionsPerBag + farm.coops.reduce((s, c) => s + c.feeder, 0);
  return portions / need;
}

/** Lista możliwych plotek (od najciekawszych). */
export function gossipCandidates(state, data) {
  const g = data.events.gossip;
  const cal = calendarOf(state.time.minute, data);
  const lines = [];
  const md = nextMarketDay(state, data);
  const dayName = md ? (md === cal.day ? 'dzisiaj' : calendarOf((md - 1) * data.balance.time.minutesPerDay, data).weekdayName.toLowerCase().replace('środa', 'środę').replace('sobota', 'sobotę')) : 'sobotę';
  for (const r of state.events.rumors ?? []) lines.push(r.text);
  const heniek = state.farms.find((f) => f.profile === 'heniek');
  const grazyna = state.farms.find((f) => f.profile === 'grazyna');
  if (heniek && !heniek.bankrupt) {
    if (heniek.coops.some((c) => isCoopSick(c, state.time.minute))) lines.push(g.henekSick);
    else if (feedDays(data, heniek, cal.season) < 1) lines.push(fillText(g.henekHungry, { day: dayName }));
    else if (heniek.inventory.egg > 25) lines.push(g.henekMany);
  }
  if (grazyna && !grazyna.bankrupt) {
    const f = state.market.items.egg.factor;
    if (f < 0.85) lines.push(g.grazynaWaiting);
    else if (grazyna.inventory.egg > 12) lines.push(fillText(g.grazynaMany, { day: dayName }));
  }
  const a = state.land?.auction;
  if (a) {
    const endCal = calendarOf(a.endsAt, data);
    lines.push(fillText(g.auction, { day: endCal.day === cal.day ? 'dziś' : endCal.weekdayName.toLowerCase(), plot: data.map.plots[a.plotId].name }));
  }
  if (grazyna && Object.keys(grazyna.book ?? {}).length >= 5) lines.push(fillText(g.grazynaBreeds, { n: Object.keys(grazyna.book).length }));
  const factor = state.market.items.egg.factor;
  if (factor < 0.75) lines.push(g.priceLow);
  else if (factor > 1.08) lines.push(g.priceHigh);
  // etap 5.1: plotki o innych towarach – najpierw te, które gracz ma w magazynie (najbardziej odbiegające od normy)
  const player = playerFarm(state);
  const others = marketGoods(data).filter((it) => it !== 'egg' && state.market.items[it])
    .map((it) => ({ it, f: state.market.items[it].factor, mine: stockOf(data, player, it) > 0 }))
    .filter((x) => x.f < 0.8 || x.f > 1.06)
    .sort((a, b) => Number(b.mine) - Number(a.mine) || Math.abs(1 - b.f) - Math.abs(1 - a.f));
  for (const x of others.slice(0, 2)) lines.push(fillText(x.f < 1 ? g.goodLow : g.goodHigh, { item: data.items[x.it].name.toLowerCase() }));
  // „Czytanie rynku”: prognoza dla towaru gracza, który na najbliższym targu podrożeje
  if (param(data, player, 'marketForecast', 0) >= 1) {
    const up = marketGoods(data).filter((it) => stockOf(data, player, it) > 0)
      .map((it) => ({ it, fc: forecastPrice(state, data, it), now: marketPrice(state, data, it) }))
      .filter((x) => x.fc && x.fc.price > x.now * 1.05)
      .sort((a, b) => b.fc.price / b.now - a.fc.price / a.now)[0];
    if (up) lines.push(fillText(g.goodForecastUp, { item: data.items[up.it].name.toLowerCase(), price: `${up.fc.price.toFixed(2).replace('.', ',')} zł` }));
  }
  for (let d = cal.day; d <= cal.day + 3; d++) {
    const c = calendarOf((d - 1) * data.balance.time.minutesPerDay, data);
    if (c.holiday) {
      lines.push(fillText(g.holiday, { holiday: c.holiday.name }));
      break;
    }
  }
  if (cal.season.id === 'autumn' && cal.dayInSeason >= 5) lines.push(g.winterComing);
  // charakter roku ze świata (worldgen.json → years): podpowiedź, nie wprost
  const yearLines = state.world ? data.worldgen.years[state.world.year]?.gossip ?? [] : [];
  if (yearLines.length && cal.day % 3 === 1) lines.push(yearLines[Math.floor(cal.day / 3) % yearLines.length]);
  if (!lines.length) lines.push(g.nothing);
  return lines;
}

/** Plotki na dziś dla gracza (umiejętność „Ucho do plotek” daje więcej). */
export function updateGossip(state, data) {
  const all = gossipCandidates(state, data);
  const farm = playerFarm(state);
  const count = Math.max(1, Math.round(param(data, farm, 'gossipCount', 1)));
  state.gossip = { day: dayOf(state.time.minute, data), lines: all.slice(0, count), price: marketPrice(state, data, 'egg') };
  return state.gossip;
}
