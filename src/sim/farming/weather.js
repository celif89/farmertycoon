// Pogoda: słońce, chmury, deszcz, burza (czasem z gradem), susza, przymrozek, śnieg.
// Losujemy ją z wyprzedzeniem (state.weather.ahead), żeby była prawdziwa prognoza na 3 dni.
// Prognoza, którą widzi gospodarstwo, jest „zaszumiona” – trafność zależy od umiejętności
// (param 'forecastAccuracy'). Szum liczymy funkcją skrótu z ziarna – nie zużywa generatora losowego,
// więc oglądanie prognozy nie zmienia przebiegu gry.
import { random, randomInt } from '../rng.js';
import { calendarOf, dayOf, dayStartMinute } from '../time.js';
import { param } from '../params.js';
import { yearWeatherFactor, yearFactor } from '../worldgen.js';

export function createWeatherState() {
  return { today: null, ahead: [], droughtLeft: 0, history: [] };
}

function seasonOfDay(data, day) {
  return calendarOf(dayStartMinute(day, data), data);
}

function weighted(state, weights) {
  const entries = Object.entries(weights);
  const total = entries.reduce((s, [, w]) => s + w, 0);
  let r = random(state) * total;
  for (const [k, w] of entries) if ((r -= w) <= 0) return k;
  return entries[0][0];
}

/** Losuje pogodę na dany dzień (na podstawie dnia poprzedniego). */
function rollDay(state, data, day, prev) {
  const W = data.weather;
  const cal = seasonOfDay(data, day);
  const sid = cal.season.id;
  let type;
  // susza trwa kilka dni z rzędu
  if (state.weather.droughtLeft > 0) {
    state.weather.droughtLeft -= 1;
    type = 'drought';
  } else if (W.drought.seasons.includes(sid) && random(state) < W.drought.startChance * yearFactor(data, state.world, 'drought')) {
    state.weather.droughtLeft = randomInt(state, W.drought.days[0], W.drought.days[1]) - 1;
    type = 'drought';
  } else if (W.frost.seasons.includes(sid) && cal.dayInSeason <= W.frost.maxDayInSeason && random(state) < W.frost.chance * yearFactor(data, state.world, 'frost')) {
    type = 'frost';
  } else {
    // charakter roku (świat z kodu wsi) przesuwa wagi pogody
    const weights = state.world ? Object.fromEntries(Object.entries(W.seasons[sid].weights).map(([k, w]) => [k, w * yearWeatherFactor(data, state.world, k)])) : W.seasons[sid].weights;
    type = prev && weights[prev.type] !== undefined && random(state) < W.repeat ? prev.type : weighted(state, weights);
  }
  const hail = type === 'storm' && random(state) < W.hailChance;
  return { day, type, hail, season: sid };
}

/** Uzupełnia pogodę na dziś i na kolejne dni prognozy. */
export function ensureWeather(state, data) {
  const w = state.weather;
  const today = dayOf(state.time.minute, data);
  while (w.ahead.length && w.ahead[0].day < today) w.ahead.shift();
  if (!w.today || w.today.day !== today) {
    w.today = w.ahead[0]?.day === today ? w.ahead.shift() : rollDay(state, data, today, w.today);
  }
  let last = w.ahead[w.ahead.length - 1] ?? w.today;
  while (w.ahead.length < data.weather.forecast.days) {
    last = rollDay(state, data, last.day + 1, last);
    w.ahead.push(last);
  }
  return w.today;
}

/** O północy: zapisujemy wczorajszą pogodę do historii i przechodzimy do nowego dnia. */
export function weatherMidnight(state, data, events) {
  const w = state.weather;
  if (w.today) {
    w.history.push({ day: w.today.day, type: w.today.type, hail: w.today.hail });
    while (w.history.length > 14) w.history.shift();
  }
  const today = ensureWeather(state, data);
  events.push({ type: 'weatherChanged', day: today.day, weather: today.type, hail: today.hail });
  return today;
}

/** Dzisiejsza pogoda (tylko odczyt – nie losuje, żeby widok nie wpływał na grę). */
export function todayWeather(state) {
  return state.weather?.today ?? { day: 0, type: 'cloudy', hail: false, season: 'spring' };
}

export function weatherDef(data, type) {
  return data.weather.types[type];
}

// prosta funkcja skrótu (0..1) – deterministyczna, bez stanu
function hash01(...nums) {
  let h = 2166136261;
  for (const n of nums) {
    h ^= n & 0xffffffff;
    h = Math.imul(h, 16777619);
    h ^= h >>> 13;
  }
  return ((h >>> 0) % 100000) / 100000;
}

/** Trafność prognozy dla gospodarstwa na k dni naprzód (k = 1..3). */
export function forecastAccuracy(data, farm, k) {
  const F = data.weather.forecast;
  return Math.max(0.2, Math.min(0.98, param(data, farm, 'forecastAccuracy', F.accuracy) - F.dropPerDay * (k - 1)));
}

/**
 * Prognoza widziana przez gospodarstwo: [{ day, type, hail?, sure }].
 * Gdy prognoza „nie trafi”, pokazuje inny typ pogody typowy dla tej pory roku.
 */
export function forecastFor(state, data, farm) {
  const idx = state.farms.indexOf(farm) + 1;
  return (state.weather?.ahead ?? []).map((d, i) => {
    const acc = forecastAccuracy(data, farm, i + 1);
    const ok = hash01(state.seed, d.day, idx, 7) < acc;
    if (ok) return { day: d.day, type: d.type, hail: d.hail, accuracy: acc };
    const options = Object.keys(data.weather.seasons[d.season].weights).filter((t) => t !== d.type);
    const type = options[Math.floor(hash01(state.seed, d.day, idx, 11) * options.length)] ?? d.type;
    return { day: d.day, type, hail: false, accuracy: acc };
  });
}

export function isRainy(data, type) {
  return Boolean(data.weather.types[type]?.rainy);
}
