// Drobne mechaniki etapu 5 związane z wsią i ogródkiem:
// - resztki od sąsiadów dla świnki (rano wiadra przy domach, odbiór = darmowa pasza + reputacja),
// - stoisko przy drodze (przechodnie kupują wystawione towary),
// - ślimaki po deszczu na grządkach (granulat chroni przez kilka dni).
import { marketDef } from '../goods.js';
import { random, randomInt } from '../rng.js';
import { calendarOf, minuteOfDay } from '../time.js';
import { param } from '../params.js';
import { isUnlocked } from '../progression.js';
import { earn, roundMoney } from '../economy.js';
import { cropDef, damageBeds } from '../farming/fields.js';
import { isRainy } from '../farming/weather.js';
import { recordStat } from '../stats.js';
import { noteSold, incomeCategory } from '../farming/commands.js';

const MPD = (data) => data.balance.time.minutesPerDay;

/** Czy gospodarstwo ma świnie w jakimś budynku dla świń. */
function hasPigs(data, farm) {
  return (farm.livestock ?? []).some((a) => a.species === 'pig');
}

// ---------- resztki ----------
export function scrapsMinute(state, data, farm, events) {
  const S = data.livestock.scraps;
  const mod = minuteOfDay(state.time.minute, data);
  const today = Math.floor(state.time.minute / MPD(data));
  // poranne wiadra: od readyHour do obiadu, raz dziennie (gra startuje o 7:00 – pierwszego dnia też są resztki)
  if (mod >= S.readyHour * 60 && mod < S.lunchHour * 60 && farm.scraps?.day !== today) {
    if (!isUnlocked(data, farm, 'scraps') || !hasPigs(data, farm)) return;
    const n = randomInt(state, S.buckets[0], S.buckets[1]);
    farm.scraps = { buckets: n, day: today, houses: pickHouses(state, scrapsHouses(state, S), n) };
    events.push({ type: 'scrapsReady', farmId: farm.id, buckets: n, houses: farm.scraps.houses });
  } else if (S.lunchHour && mod === S.lunchHour * 60) {
    // resztki z obiadu
    if (!isUnlocked(data, farm, 'scraps') || !hasPigs(data, farm)) return;
    const n = randomInt(state, S.lunchBuckets[0], S.lunchBuckets[1]);
    const s = farm.scraps ?? { buckets: 0, day: Math.floor(state.time.minute / MPD(data)), houses: [] };
    s.buckets += n;
    s.houses = [...s.houses, ...pickHouses(state, scrapsHouses(state, S), n)]; // jedno wiadro = jeden wpis (dom może się powtórzyć)
    farm.scraps = s;
    events.push({ type: 'scrapsReady', farmId: farm.id, buckets: s.buckets, houses: s.houses, lunch: true });
  } else if (mod === S.goneHour * 60 && farm.scraps?.buckets) {
    events.push({ type: 'scrapsGone', farmId: farm.id, buckets: farm.scraps.buckets });
    farm.scraps = null;
  }
}

/** Domy, które oddają resztki: z wylosowanej wsi albo stała lista z danych. */
function scrapsHouses(state, S) {
  const list = state.world?.village?.scrapsHouses;
  return list?.length ? list : S.houses;
}

function pickHouses(state, houses, n) {
  const list = [...houses];
  const out = [];
  while (out.length < n && list.length) out.push(list.splice(Math.floor(random(state) * list.length), 1)[0]);
  return out;
}

// ---------- stoisko przy drodze ----------
export function standPrice(state, data, farm, item) {
  const def = marketDef(data, item);
  const base = def?.basePrice ?? data.balance.shop.buys[item] ?? 0;
  return roundMoney(base * data.balance.stand.priceFactor * param(data, farm, item.startsWith('honey') ? 'honeyPrice' : 'standPrice', 1));
}

export function standMinute(state, data, farm, events) {
  const St = data.balance.stand;
  if (!farm.stand) return;
  const mod = minuteOfDay(state.time.minute, data);
  if (mod % 60 !== 30) return;
  const h = Math.floor(mod / 60);
  if (h < St.hours[0] || h >= St.hours[1]) return;
  const stocked = Object.entries(farm.stand.items ?? {}).filter(([, q]) => q > 0);
  if (!stocked.length) return;
  const chance = param(data, farm, 'standTraffic', St.chancePerHour + St.repBonus * (farm.reputation - 50));
  if (random(state) >= chance) return;
  const [item, qty] = stocked[Math.floor(random(state) * stocked.length)];
  const n = Math.min(qty, 1 + Math.floor(random(state) * St.maxPerVisit));
  const total = roundMoney(n * standPrice(state, data, farm, item));
  farm.stand.items[item] -= n;
  earn(farm, total, incomeCategory(data, item));
  farm.stand.earned = roundMoney((farm.stand.earned ?? 0) + total);
  noteSold(data, farm, item, n);
  recordStat(state, data, farm, 'standRevenue', total);
  events.push({ type: 'standSale', farmId: farm.id, item, qty: n, total });
}

// ---------- ślimaki ----------
export function slugsMidnight(state, data, farm, yesterday, events) {
  const G = data.crops.garden.slugs;
  if (!isRainy(data, yesterday?.type)) return;
  if ((farm.slugGuardUntil ?? 0) > state.time.minute) return;
  const prone = (b) => b.garden && !b.cover && b.crop && cropDef(data, b.crop)?.slugs;
  if (!(farm.beds ?? []).some(prone)) return;
  if (random(state) >= G.chance) return;
  const r = damageBeds(state, data, farm, G.damage, prone);
  if (r.beds.length) events.push({ type: 'slugs', farmId: farm.id, beds: r.beds, lost: r.lost });
}

/** Granulat na ślimaki: chroni grządki przez pelletDays dni. */
export function useSlugPellets(state, data, farm) {
  if ((farm.inventory.slugPellets ?? 0) < 1) return { error: 'noSlugPellets' };
  farm.inventory.slugPellets -= 1;
  farm.slugGuardUntil = state.time.minute + data.crops.garden.slugs.pelletDays * MPD(data);
  return { until: farm.slugGuardUntil };
}

export { calendarOf };
