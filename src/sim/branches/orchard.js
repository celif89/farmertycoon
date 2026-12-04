// Sad (etap 5): drzewa owocowe, lipy i akacje na działce (farm.trees[]). Drzewa rosną latami,
// kwitną wiosną (lipa latem – miód lipowy), owoce dojrzewają i trzeba je zebrać, zanim spadną.
// Przycinanie zimą/wiosną daje większy plon, przymrozek w czasie kwitnienia go zmniejsza, pszczoły zwiększają.
// Liczby: src/data/orchard.json.
import { random } from '../rng.js';
import { calendarOf } from '../time.js';
import { param } from '../params.js';
import { nextId } from '../state.js';
import { recordStat, recordBest } from '../stats.js';

const r2 = (v) => Math.round(v * 100) / 100;
const clamp = (v, a, b) => Math.max(a, Math.min(b, v));

export function treeKind(data, kind) {
  return data.orchard.kinds[kind] ?? null;
}

export function findTree(farm, id) {
  return (farm.trees ?? []).find((t) => t.id === id) ?? null;
}

export function createTree(state, data, farm, { kind, plotId, x, z, age = 0, old = false }) {
  const t = { id: nextId(state, 'tree'), kind, plotId, x, z, age, old, fruit: 0, ripe: 0, set: 0, pruned: null, frost: 0, seed: state.nextId % 97 };
  farm.trees = farm.trees ?? [];
  farm.trees.push(t);
  return t;
}

/** Ile owoców (kg) drzewo może dać w pełni sezonu: wiek, stare drzewo, przycięcie, zapylenie. */
export function treePotential(data, farm, t, year) {
  const K = treeKind(data, t.kind);
  const O = data.orchard;
  if (!K?.yieldKg || t.age < K.matureDays) return 0;
  const grown = clamp((t.age - K.matureDays) / Math.max(1, K.fullDays - K.matureDays), 0.2, 1);
  const old = t.old ? O.oldTreeYield : 1;
  const pruned = t.pruned === year ? 1 + O.pruneBonus : 1;
  const bees = 1 + data.bees.pollinationBonus * (farm.pollination ?? 0);
  return K.yieldKg * grown * old * pruned * bees * (1 - (t.frost ?? 0));
}

/** Czy drzewo kwitnie (dla widoku i pszczół). */
export function isBlooming(data, t, season) {
  const K = treeKind(data, t.kind);
  return Boolean(K) && K.bloom === season && t.age >= K.matureDays * 0.6;
}

/** Owoce gotowe do zbioru. */
export function isRipe(t) {
  return t.fruit > 0 && t.ripe >= 1;
}

// ---------- doba ----------
export function orchardMidnight(state, data, farm, events) {
  if (!farm.trees?.length) return;
  const O = data.orchard;
  const prev = calendarOf(state.time.minute - 1, data);
  const cal = calendarOf(state.time.minute, data);
  const season = prev.season.id;
  for (const t of farm.trees) {
    const K = treeKind(data, t.kind);
    if (!K) continue;
    t.age = r2(t.age + param(data, farm, 'treeGrowth', O.growth[season] ?? 1));
    // nowy rok: drzewo zaczyna od nowa (kwiaty → owoce)
    if (t.year !== cal.year) {
      t.year = cal.year;
      t.fruit = 0;
      t.ripe = 0;
      t.frost = 0;
      t.picked = false;
    }
    if (!K.yieldKg || t.picked) continue;
    // po kwitnieniu zawiązują się owoce i dojrzewają od pory ripenFrom
    const seasons = data.balance.time.seasons.map((s) => s.id);
    const after = seasons.indexOf(season) >= seasons.indexOf(K.ripenFrom);
    if (season !== 'winter' && after && t.age >= K.matureDays) {
      if (t.fruit === 0) t.fruit = r2(treePotential(data, farm, t, cal.year));
      if (t.fruit > 0 && t.ripe < 1) {
        t.ripe = r2(Math.min(1, t.ripe + 1 / K.ripeDays));
        if (t.ripe >= 1) {
          t.ripeDay = cal.day;
          events.push({ type: 'fruitRipe', farmId: farm.id, treeId: t.id, kind: t.kind });
        }
      } else if (t.ripe >= 1 && cal.day - (t.ripeDay ?? cal.day) > O.overripeDays) {
        // przejrzałe owoce spadają
        t.fruit = r2(t.fruit * (1 - O.dropPerDay));
      }
    }
    if (season === 'winter' && t.fruit > 0) t.fruit = 0;
  }
}

/** Przymrozek w czasie kwitnienia (zdarzenie): część kwiatów przemarza. */
export function blossomFrost(state, data, farm, loss) {
  const season = calendarOf(state.time.minute, data).season.id;
  let hit = 0;
  for (const t of farm.trees ?? []) {
    if (!isBlooming(data, t, season) || !treeKind(data, t.kind)?.yieldKg) continue;
    t.frost = r2(Math.min(0.9, 1 - (1 - (t.frost ?? 0)) * (1 - loss)));
    hit += 1;
  }
  return hit;
}

/** Zbiór owoców z dojrzałych drzew: { item: kg }. */
export function pickFruit(state, data, farm, trees) {
  const out = {};
  for (const t of trees) {
    if (!isRipe(t)) continue;
    const item = treeKind(data, t.kind).item;
    const kg = Math.round(t.fruit * (0.9 + random(state) * 0.2));
    out[item] = (out[item] ?? 0) + kg;
    farm.inventory[item] = (farm.inventory[item] ?? 0) + kg;
    t.fruit = 0;
    t.picked = true;
    recordBest(state, data, farm, 'bestTree', kg, treeKind(data, t.kind).name);
  }
  const total = Object.values(out).reduce((s, v) => s + v, 0);
  if (total) {
    farm.stats.fruitKg = (farm.stats.fruitKg ?? 0) + total;
    recordStat(state, data, farm, 'fruitKg', total);
  }
  return out;
}
