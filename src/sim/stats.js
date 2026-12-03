// Statystyki gospodarstwa GRACZA (karta „Statystyki”, klawisz I).
// Definicje i kategorie: src/data/stats.json. Wszystko liczymy w jednym miejscu – tutaj.
// Zapis nie puchnie: historia dzienna ~60 dni, starsza zagregowana per pora roku,
// a z kur, których już nie ma, trzymamy ograniczoną liczbę wpisów.
import { dayOf, calendarOf } from './time.js';

export function createStatsState() {
  return {
    counters: {},
    records: {},
    daily: [], // { day, wealth, cash, rep, rank, eggs, income, expense }
    seasons: [], // { key, year, season, days, eggs, income, expense, wealthEnd }
    hens: {}, // id → karta kury
    today: { eggs: 0, marketRevenue: 0, income0: 0, expense0: 0 },
    henOfMonth: null,
  };
}

const isPlayer = (farm) => farm?.ownerType === 'player';

/** Zwiększa licznik statystyki (tylko u gracza). */
export function recordStat(state, data, farm, id, amount = 1) {
  if (!isPlayer(farm) || !state.playerStats) return;
  const c = state.playerStats.counters;
  c[id] = Math.round(((c[id] ?? 0) + amount) * 100) / 100;
}

/** Rekord – zapamiętujemy tylko, gdy nowa wartość jest większa. */
export function recordBest(state, data, farm, id, value, label = '') {
  if (!isPlayer(farm) || !state.playerStats) return;
  const r = state.playerStats.records;
  if (!r[id] || value > r[id].value) r[id] = { value: Math.round(value * 100) / 100, day: dayOf(state.time.minute, data), label };
}

// ---------- kury ----------
export function registerAnimal(state, data, farm, a) {
  if (!isPlayer(farm) || !state.playerStats) return;
  state.playerStats.hens[a.id] = {
    id: a.id, name: a.name, breed: a.breed, sex: a.sex, stage: a.stage, origin: a.origin,
    day: dayOf(state.time.minute, data), ageAtStart: a.ageDays, motherId: a.motherId, fatherId: a.fatherId,
    eggs: 0, offspring: 0, bestWeek: 0, weekStart: dayOf(state.time.minute, data), weekEggs: 0, awards: [], endDay: null, endReason: null,
  };
}

/** Aktualizacja karty (np. pisklę dorosło i dostało imię). */
export function updateAnimalCard(state, farm, a) {
  const card = isPlayer(farm) ? state.playerStats?.hens[a.id] : null;
  if (!card) return;
  Object.assign(card, { name: a.name, sex: a.sex, stage: a.stage, breed: a.breed });
}

export function animalLaidEgg(state, data, farm, hen) {
  const card = isPlayer(farm) ? state.playerStats?.hens[hen.id] : null;
  if (!card) return;
  card.eggs += 1;
  const day = dayOf(state.time.minute, data);
  if (day - card.weekStart >= 7) {
    card.weekStart = day;
    card.weekEggs = 0;
  }
  card.weekEggs += 1;
  card.bestWeek = Math.max(card.bestWeek, card.weekEggs);
  state.playerStats.today.eggs += 1;
}

export function animalOffspring(state, farm, parentId) {
  const card = isPlayer(farm) ? state.playerStats?.hens[parentId] : null;
  if (card) card.offspring += 1;
}

export function animalAward(state, data, farm, animalId, text) {
  const card = isPlayer(farm) ? state.playerStats?.hens[animalId] : null;
  if (card) card.awards.push({ day: dayOf(state.time.minute, data), text });
}

/** Kura odeszła ze stada (sprzedana, lis, zamówienie...). */
export function animalGone(state, data, farm, a, reason, price = 0) {
  const ps = isPlayer(farm) ? state.playerStats : null;
  const card = ps?.hens[a.id];
  if (!card) return;
  card.endDay = dayOf(state.time.minute, data);
  card.endReason = reason;
  card.endAge = a.ageDays;
  card.soldFor = price;
  // ograniczamy liczbę wpisów o kurach, których już nie ma
  const gone = Object.values(ps.hens).filter((h) => h.endDay !== null).sort((x, y) => x.endDay - y.endDay);
  const max = data.stats.maxDepartedHens;
  for (const h of gone.slice(0, Math.max(0, gone.length - max))) delete ps.hens[h.id];
}

// ---------- doba ----------
/** O północy: wpis do historii dziennej, rekordy, agregacja starszych dni. */
export function dailySnapshot(state, data, farm, { wealth, rank }) {
  const ps = state.playerStats;
  if (!ps || !isPlayer(farm)) return;
  const day = dayOf(state.time.minute - 1, data);
  const income = farm.stats.moneyEarned - ps.today.income0;
  const expense = farm.stats.moneySpent - ps.today.expense0;
  ps.daily.push({ day, wealth, cash: farm.cash, rep: Math.round(farm.reputation), rank, eggs: ps.today.eggs, income: Math.round(income * 100) / 100, expense: Math.round(expense * 100) / 100 });
  recordBest(state, data, farm, 'maxEggsDay', ps.today.eggs);
  if (ps.today.marketRevenue > 0) recordBest(state, data, farm, 'biggestMarketDay', ps.today.marketRevenue);
  ps.today = { eggs: 0, marketRevenue: 0, income0: farm.stats.moneyEarned, expense0: farm.stats.moneySpent };
  while (ps.daily.length > data.stats.historyDays) {
    const old = ps.daily.shift();
    const cal = calendarOf((old.day - 1) * data.balance.time.minutesPerDay, data);
    const key = `${cal.year}-${cal.seasonIndex}`;
    let bucket = ps.seasons.find((s) => s.key === key);
    if (!bucket) {
      bucket = { key, year: cal.year, season: cal.season.name, days: 0, eggs: 0, income: 0, expense: 0, wealthEnd: 0 };
      ps.seasons.push(bucket);
    }
    bucket.days += 1;
    bucket.eggs += old.eggs;
    bucket.income = Math.round((bucket.income + old.income) * 100) / 100;
    bucket.expense = Math.round((bucket.expense + old.expense) * 100) / 100;
    bucket.wealthEnd = old.wealth;
  }
  // „Kura miesiąca” – najlepsza nioska ostatniej pory roku (ostatnie 10 dni)
  const alive = Object.values(ps.hens).filter((h) => h.endDay === null && h.sex === 'hen' && h.stage === 'adult');
  const best = alive.sort((x, y) => y.weekEggs - x.weekEggs || y.eggs - x.eggs)[0];
  ps.henOfMonth = best ? best.id : null;
}

/** Czy kategoria statystyk ma już dane (karta odkrywa się razem z grą). */
export function categoryRevealed(state, data, categoryId) {
  const cat = data.stats.categories.find((c) => c.id === categoryId);
  if (!cat || !cat.reveal) return true;
  const player = state.farms.find((f) => f.ownerType === 'player');
  return (state.playerStats?.counters[cat.reveal] ?? player?.stats[cat.reveal] ?? 0) > 0;
}
