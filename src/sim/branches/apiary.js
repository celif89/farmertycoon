// Pasieka (etap 5): ule i pawilon na siatce, rodziny pszczele w farm.hives[].
// Rodzina: siła (strength), matka (rasa, wiek), zapasy na zimę (stores), nastrój (mood), miód w nadstawkach
// (honey: { rodzaj: kg }). Rodzaj miodu zależy od tego, co kwitnie w okolicy: uprawy (rzepak, gryka, truskawki),
// drzewa (lipa, akacja, sad), cechy działki (kwietna łąka, skraj lasu → spadź) i wsi (state.world.forage).
// Rytm roku: wiosną rozwój i rójki, latem miodobranie, jesienią dokarmianie, zimą straty.
// Liczby: src/data/bees.json, rasy matek: breeds.json → queens.
import { random, pick } from '../rng.js';
import { calendarOf, dayOf } from '../time.js';
import { param } from '../params.js';
import { nextId, countLoss } from '../state.js';
import { isUnlocked } from '../progression.js';
import { bedBlooming, bedAreaFactor } from '../farming/fields.js';
import { todayWeather } from '../farming/weather.js';
import { recordStat, recordBest } from '../stats.js';
import { addXp, markFirst } from '../progression.js';
import { autoFactor } from '../automation.js';

const r3 = (v) => Math.round(v * 1000) / 1000;
const clamp = (v, a, b) => Math.max(a, Math.min(b, v));

export function queenDef(data, breed) {
  return data.breeds.queens[breed] ?? data.breeds.queens.carnica;
}

export function honeyItem(data, type) {
  return data.bees.honeyTypes[type]?.item ?? null;
}

export const HONEY_ITEMS = (data) => Object.values(data.bees.honeyTypes).map((t) => t.item);

/** Ile rodzin może mieć gospodarstwo (szczeble: Ul → Pasieka → Pawilon). */
export function maxColonies(data, farm) {
  let n = 0;
  for (const [f, max] of Object.entries(data.bees.maxColonies)) if (isUnlocked(data, farm, f)) n = Math.max(n, max);
  return n;
}

/** Miejsca na rodziny w budynkach: ul = 1, pawilon = 8. */
export function hiveSlots(data, farm) {
  const out = [];
  for (const b of farm.buildings ?? []) {
    const n = data.buildings[b.type]?.colonies ?? 0;
    for (let i = 0; i < n; i++) out.push({ buildingId: b.id, slot: i });
  }
  return out;
}

export function freeHiveSlot(data, farm) {
  const used = new Set((farm.hives ?? []).map((h) => `${h.buildingId}:${h.slot}`));
  return hiveSlots(data, farm).find((s) => !used.has(`${s.buildingId}:${s.slot}`)) ?? null;
}

export function findHive(farm, id) {
  return (farm.hives ?? []).find((h) => h.id === id) ?? null;
}

/** Nowa rodzina w wolnym ulu. */
export function createColony(state, data, farm, slot, { strength = data.bees.colony.startStrength, queen = 'carnica', stores = 6, origin = 'bought' } = {}) {
  const h = {
    id: nextId(state, 'hive'), buildingId: slot.buildingId, slot: slot.slot,
    strength: r3(strength), stores, mood: 0.8, honey: {}, honeyTotal: 0,
    queen: { breed: queen, ageDays: 0 }, sickUntil: 0, entranceReduced: false, swarmAt: null, origin,
    bornDay: dayOf(state.time.minute, data),
  };
  farm.hives = farm.hives ?? [];
  farm.hives.push(h);
  recordQueenInBook(state, data, farm, queen);
  return h;
}

export function recordQueenInBook(state, data, farm, breed) {
  farm.book = farm.book ?? {};
  const key = `queen:${breed}`;
  const isNew = !farm.book[key];
  farm.book[key] = farm.book[key] ?? { firstDay: dayOf(state.time.minute, data), count: 0 };
  farm.book[key].count += 1;
  return isNew;
}

/** Miód gotowy do miodobrania (kg). */
export function hiveHoney(h) {
  return Object.values(h.honey ?? {}).reduce((s, v) => s + v, 0);
}

/** Dominujący rodzaj miodu w ulu (≥ dominantShare), inaczej wielokwiatowy. */
export function dominantHoney(data, h) {
  const total = hiveHoney(h);
  if (total <= 0) return null;
  let best = 'multiflower';
  let bestKg = 0;
  for (const [t, kg] of Object.entries(h.honey)) if (kg > bestKg) { best = t; bestKg = kg; }
  return bestKg / total >= data.bees.dominantShare ? best : 'multiflower';
}

/**
 * Pożytek w okolicy gospodarstwa w danej porze roku: { rodzaj: siła }. Suma ograniczona do forage.max.
 * Źródła: dzikie kwiaty, kwitnące zagony i grządki, drzewa w sadzie, cechy działki (farm.features), wieś (state.world.forage).
 */
/** Wartość pożytku: liczba albo [siła, od dnia, do dnia] (okno kwitnienia w porze roku). */
export function bloomValue(v, dayInSeason) {
  if (!Array.isArray(v)) return v ?? 0;
  return dayInSeason == null || (dayInSeason >= v[1] && dayInSeason <= v[2]) ? v[0] : 0;
}

export function forageSources(state, data, farm, season = calendarOf(state.time.minute, data).season.id, dayInSeason = calendarOf(state.time.minute - 1, data).dayInSeason) {
  const F = data.bees.forage;
  const out = { multiflower: F.wild[season] ?? 0 };
  const add = (type, v) => { if (v > 0) out[type] = (out[type] ?? 0) + v; };
  for (const bed of farm.beds ?? []) {
    const t = bedBlooming(data, bed);
    if (t) add(t, F.perBed * Math.max(0.15, bedAreaFactor(data, bed)) * (bed.garden ? 2 : 1));
  }
  for (const tree of farm.trees ?? []) {
    if (F.treeBloom[tree.kind] !== season || tree.age < (data.orchard.kinds[tree.kind]?.matureDays ?? 0) * 0.6) continue;
    add(F.treeHoney[tree.kind], F.perTree[tree.kind] ?? 0);
  }
  for (const f of farm.features ?? []) {
    for (const [type, bySeason] of Object.entries(F.features[f.type] ?? {})) add(type, bloomValue(bySeason[season], dayInSeason));
  }
  for (const [type, bySeason] of Object.entries(state.world?.forage ?? {})) add(type, bloomValue(bySeason[season], dayInSeason));
  const total = Object.values(out).reduce((s, v) => s + v, 0);
  if (total > F.max) for (const k of Object.keys(out)) out[k] = r3((out[k] * F.max) / total);
  return out;
}

/** Siła zapylania w gospodarstwie (0..1) – mnożnik plonu sadu, truskawek, rzepaku, gryki. */
export function pollinationOf(data, farm) {
  const s = (farm.hives ?? []).reduce((a, h) => a + h.strength, 0);
  return r3(clamp(s / 1.5, 0, 1));
}

// ---------- doba ----------
export function apiaryMidnight(state, data, farm, events, yesterday = null) {
  if (!farm.hives?.length) {
    farm.pollination = 0;
    return;
  }
  const B = data.bees;
  const C = B.colony;
  const prev = calendarOf(state.time.minute - 1, data);
  const season = prev.season.id;
  const now = state.time.minute;
  const weather = yesterday?.type ?? todayWeather(state)?.type;
  const fly = ['rain', 'storm', 'snow'].includes(weather) ? C.rainFly : 1;
  const sources = forageSources(state, data, farm, season);
  const totalForage = Object.values(sources).reduce((s, v) => s + v, 0);
  const need = Math.max(B.forage.minNeed, B.forage.perColonyNeed * farm.hives.length);
  const share = Math.min(1, totalForage / need);
  const pavilion = (b) => data.buildings[b?.type]?.levels?.[0]?.winterLoss ?? 1;
  // poidło: w ciepłe pory pszczoły piją; puste = mniej miodu i nerwowe rodziny
  const Wt = B.water;
  let dry = false;
  if (Wt && Wt.seasons.includes(season)) {
    farm.beeWater = Math.max(0, r3((farm.beeWater ?? 1) - param(data, farm, 'waterUse', Wt.perDay)));
    dry = farm.beeWater <= 0;
    if (dry) events.push({ type: 'beeWaterEmpty', farmId: farm.id });
  }
  for (const h of [...farm.hives]) {
    const q = queenDef(data, h.queen.breed);
    if (dry) h.mood = clamp(r3((h.mood ?? 0.8) - Wt.dryMood), 0, 1);
    h.queen.ageDays += 1;
    const old = h.queen.ageDays > B.queen.weakAfterDays ? B.queen.weakFactor : 1;
    // rozwój albo słabnięcie rodziny
    let g = C.growth[season] ?? 0;
    if (g > 0) g *= old * (0.5 + 0.5 * share) * (h.sickUntil > now ? 0.3 : 1);
    h.strength = clamp(r3(h.strength + g), 0, 1);
    // zbiór nektaru → miód w nadstawkach (część idzie na zapasy, gdy są małe)
    if (totalForage > 0) {
      const kg = C.honeyPerDay * h.strength * share * fly * q.honey * old * (h.mood ?? 1) * (dry ? Wt.dryHoney : 1) * param(data, farm, 'honeyYield', 1);
      if (kg > 0 && totalForage > 0) {
        const toStores = Math.min(kg * 0.3, Math.max(0, C.maxStores - h.stores));
        h.stores = r3(h.stores + toStores);
        const left = kg - toStores;
        // pszczoły wolą masowe kwitnienie (rzepak, akacja, lipa…) – dzikie kwiaty liczą się słabiej w składzie miodu
        const w = (type) => sources[type] * (type === 'multiflower' ? B.forage.wildPreference ?? 1 : 1);
        const wSum = Object.keys(sources).reduce((sum, t) => sum + w(t), 0);
        for (const type of Object.keys(sources)) {
          h.honey[type] = r3((h.honey[type] ?? 0) + (left * w(type)) / wSum);
        }
      }
    }
    // jedzenie zapasów
    h.stores = r3(h.stores - (C.eatPerDay[season] ?? 0) * (0.3 + h.strength));
    if (h.stores < 0) {
      h.stores = 0;
      h.strength = r3(h.strength * (1 - B.winter.starveLoss * 0.5));
      if (!h.hungryWarned) events.push({ type: 'beesHungry', farmId: farm.id, hiveId: h.id });
      h.hungryWarned = true;
    } else h.hungryWarned = false;
    // zima: straty (pawilon i rasa matki zmniejszają)
    if (season === 'winter') {
      const loss = param(data, farm, 'beeWinterLoss', B.winter.lossBase / 10) * pavilion(farm.buildings.find((b) => b.id === h.buildingId)) / q.winter;
      h.strength = r3(h.strength * (1 - loss));
    }
    h.mood = clamp(r3((h.mood ?? 0.8) + C.moodRecover), 0, 1);
    // pyłek
    if (B.pollen.seasons.includes(season) && h.strength > 0.6) h.pollen = r3((h.pollen ?? 0) + B.pollen.perDayStrong * h.strength * fly);
    // choroba
    if (h.sickUntil > now) h.strength = r3(h.strength * (1 - B.threats.diseaseLoss));
    else if (random(state) < B.threats.diseaseChance * (h.strength > 0.8 ? 1.5 : 1)) {
      h.sickUntil = now + 30 * data.balance.time.minutesPerDay; // do leczenia
      events.push({ type: 'beesSick', farmId: farm.id, hiveId: h.id });
    }
    // myszy zimą w ulu bez zwężonego wylotka
    if (B.threats.miceSeasons.includes(season) && !h.entranceReduced && random(state) < B.threats.miceChance) {
      h.stores = r3(Math.max(0, h.stores - B.threats.miceStores));
      events.push({ type: 'beesMice', farmId: farm.id, hiveId: h.id });
    }
    // rójka: silna rodzina wiosną/latem
    if (B.swarm.seasons.includes(season) && h.strength >= B.swarm.minStrength && !h.swarmAt) {
      const calm = (h.calmUntil ?? 0) > now ? B.inspect?.swarmFactor ?? 1 : 1; // świeży przegląd ula
      const chance = param(data, farm, 'swarmChance', B.swarm.chance) * q.swarm * calm * autoFactor(data, farm.auto?.apiary, 'swarmFactor');
      if (random(state) < chance) startSwarm(state, data, farm, h, events);
    }
    // rodzina wymarła
    if (h.strength < B.winter.deadBelow) {
      farm.hives = farm.hives.filter((x) => x !== h);
      recordStat(state, data, farm, 'coloniesLost');
      countLoss(farm, season === 'winter' ? 'winter' : 'weak');
      events.push({ type: 'colonyDied', farmId: farm.id, hiveId: h.id, reason: season === 'winter' ? 'winter' : 'weak' });
    }
  }
  // pierwsza wiosna po zimie z żywymi rodzinami = przezimowana pasieka
  if (prev.season.id === 'winter' && calendarOf(state.time.minute, data).season.id === 'spring' && farm.hives.length) {
    farm.stats.wintersSurvived = (farm.stats.wintersSurvived ?? 0) + 1;
    events.push({ type: 'beesWintered', farmId: farm.id, hives: farm.hives.length });
  }
  farm.pollination = pollinationOf(data, farm);
}

/** Rójka: połowa pszczół wylatuje z ulu i siada na drzewie – można ją złapać przez kilka godzin. */
export function startSwarm(state, data, farm, h, events) {
  const S = data.bees.swarm;
  const hour = 9 + Math.floor(random(state) * 5);
  const day = Math.floor(state.time.minute / data.balance.time.minutesPerDay);
  const at = day * data.balance.time.minutesPerDay + hour * 60;
  h.swarmAt = at;
  farm.swarm = { hiveId: h.id, at, until: at + S.catchHours * 60, strength: r3(h.strength * S.leave), queen: h.queen.breed };
  h.strength = r3(h.strength * (1 - S.leave));
  h.queen = { breed: h.queen.breed, ageDays: 0 }; // w ulu zostaje młoda matka
  recordStat(state, data, farm, 'swarms');
  events.push({ type: 'swarm', farmId: farm.id, hiveId: h.id, until: farm.swarm.until });
}

/**
 * Panel testowy F9: rójka od razu – najsilniejsza rodzina wypuszcza rój, który siada na drzewie teraz
 * (do złapania przez catchHours godzin). Zwraca zdarzenia (pusta lista, gdy nie ma uli albo rój już siedzi).
 */
export function debugSwarm(state, data, farm) {
  const hives = farm.hives ?? [];
  if (!hives.length || farm.swarm) return [];
  const h = hives.reduce((a, b) => (b.strength > a.strength ? b : a));
  h.strength = Math.max(h.strength, data.bees.swarm.minStrength);
  const events = [];
  startSwarm(state, data, farm, h, events);
  const now = state.time.minute;
  h.swarmAt = now;
  farm.swarm.at = now;
  farm.swarm.until = now + data.bees.swarm.catchHours * 60;
  events[events.length - 1].until = farm.swarm.until;
  return events;
}

/** Co minutę: rój ucieka, gdy nikt go nie złapał. */
export function apiaryMinute(state, data, farm, events) {
  const s = farm.swarm;
  if (!s) return;
  if (state.time.minute >= s.until) {
    farm.swarm = null;
    for (const h of farm.hives ?? []) h.swarmAt = null;
    events.push({ type: 'swarmLost', farmId: farm.id });
  }
}

/** Miodobranie z jednego ula: { jars: { item: n }, wax, kg } albo { error }. */
export function harvestHive(state, data, farm, h, { extractor }) {
  const H = data.bees.harvest;
  const season = calendarOf(state.time.minute, data).season.id;
  if (!H.seasons.includes(season)) return { error: 'notHoneySeason' };
  const total = hiveHoney(h);
  if (total < H.minKg) return { error: 'noHoney' };
  const factor = extractor ? H.extractorFactor : H.handFactor;
  const type = dominantHoney(data, h);
  const kg = Math.max(0, total - H.leaveKg) * factor;
  const jarsWanted = Math.round(kg / H.jarKg); // ostatni słoik może być niepełny
  const jars = Math.min(jarsWanted, Math.floor(farm.inventory.jar ?? 0));
  if (jars <= 0) return { error: jarsWanted > 0 ? 'noJars' : 'noHoney' };
  const item = honeyItem(data, type);
  farm.inventory.jar = Math.round((farm.inventory.jar - jars) * 100) / 100;
  farm.inventory[item] = (farm.inventory[item] ?? 0) + jars;
  const wax = r3(kg * H.waxPerKg);
  farm.inventory.wax = r3((farm.inventory.wax ?? 0) + wax);
  // pyłek zebrany przez silną rodzinę wiosną i latem – przy miodobraniu trafia do magazynu
  const pollen = r3(h.pollen ?? 0);
  if (pollen > 0) {
    farm.inventory.pollen = r3((farm.inventory.pollen ?? 0) + pollen);
    h.pollen = 0;
  }
  // co nie poszło do słoików, zostaje w ulu (proporcjonalnie)
  const keep = Math.max(0, total - (jars * H.jarKg) / factor);
  for (const t of Object.keys(h.honey)) h.honey[t] = r3((h.honey[t] / total) * keep);
  h.honeyTotal = r3((h.honeyTotal ?? 0) + jars * H.jarKg);
  h.mood = clamp(r3((h.mood ?? 0.8) - (farm.upgrades?.smoker ? 0.15 : 0.3) / queenDef(data, h.queen.breed).temper), 0, 1);
  farm.honeyTypes = farm.honeyTypes ?? {};
  const isNew = !farm.honeyTypes[type];
  farm.honeyTypes[type] = (farm.honeyTypes[type] ?? 0) + jars;
  farm.stats.honeyJars = (farm.stats.honeyJars ?? 0) + jars;
  recordStat(state, data, farm, 'honeyJars', jars);
  recordBest(state, data, farm, 'bestHive', h.honeyTotal, `ul ${h.id}`);
  // rekord: najwięcej słoików w jednej porze roku
  const cal = calendarOf(state.time.minute, data);
  const key = `${cal.year}:${cal.season.id}`;
  if (farm.stats.honeySeasonKey !== key) {
    farm.stats.honeySeasonKey = key;
    farm.stats.honeySeasonJars = 0;
  }
  farm.stats.honeySeasonJars += jars;
  recordBest(state, data, farm, 'honeySeason', farm.stats.honeySeasonJars, `${cal.season.name ?? cal.season.id}, rok ${cal.year}`);
  return { jars, item, type, wax, isNew, pollen };
}

export { random, pick };
