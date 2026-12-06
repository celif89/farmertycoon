// Króliki (etap 5): klatki → zagroda z wybiegiem → króliczarnia (budynek 'hutch', species: rabbit).
// Króliki żyją w farm.livestock (species 'rabbit', role: doe | buck | kit), więc karmienie, woda, sprzątanie,
// pomocnicy i karty zwierząt działają jak w oborze. Tu: doba królików – jedzenie, ścisk i choroby,
// szybkie rozmnażanie, dorastanie; zakup i sprzedaż (sklep, hodowca, skup, targ).
// Liczby: src/data/rabbits.json, rasy: src/data/breeds.json → rabbits.
import { random, randomInt, pick } from '../rng.js';
import { calendarOf, dayOf } from '../time.js';
import { param } from '../params.js';
import { nextId, countLoss } from '../state.js';
import { registerBeast, beastGone } from '../farming/records.js';
import { recordStat, recordBest } from '../stats.js';
import { addXp, markFirst } from '../progression.js';
import { freePlaces, roomNow, canBreedIn, isNearlyFull } from '../capacity.js';
import { breedingPaused } from '../farming/livestock.js';
import { autoFactor } from '../automation.js';

const r3 = (v) => Math.round(v * 1000) / 1000;
const clamp = (v, a, b) => Math.max(a, Math.min(b, v));

export function rabbitBreed(data, breed) {
  return data.breeds.rabbits[breed] ?? null;
}

function rarityRank(data, breed) {
  return data.breeds.rarities.find((r) => r.id === rabbitBreed(data, breed)?.rarity)?.rank ?? 0;
}

export function isRabbitHutch(data, b) {
  return data.buildings[b.type]?.species === 'rabbit';
}

export function rabbitsIn(farm, buildingId) {
  return (farm.livestock ?? []).filter((a) => a.species === 'rabbit' && a.buildingId === buildingId);
}

export function allRabbits(farm) {
  return (farm.livestock ?? []).filter((a) => a.species === 'rabbit');
}

/** Dzienne zapotrzebowanie klatki w jednostkach paszy. */
export function rabbitDailyNeed(data, farm, b) {
  const R = data.rabbits;
  return rabbitsIn(farm, b.id).reduce((s, a) => s + param(data, farm, 'livestockFeed', R.feedPerDay * (a.role === 'kit' ? R.kitFeedFactor : 1)), 0);
}

function rabbitName(state, data, farm, sex) {
  const list = data.rabbits.names[sex === 'm' ? 'buck' : 'doe'];
  const used = new Set((farm.livestock ?? []).map((a) => a.name));
  const free = list.filter((n) => !used.has(n));
  return free.length ? pick(state, free) : `${pick(state, list)} ${state.nextId}`;
}

/** Nowy królik w klatce. role: doe | buck | kit. */
export function createRabbit(state, data, farm, buildingId, { breed, role = 'doe', sex = null, ageDays = null, origin = 'shop', motherId = null }) {
  const R = data.rabbits;
  const s = sex ?? (role === 'buck' ? 'm' : role === 'doe' ? 'f' : random(state) < 0.5 ? 'f' : 'm');
  const a = {
    id: nextId(state, 'rabbit'),
    species: 'rabbit', role, sex: s, breed, buildingId, origin, motherId,
    ageDays: ageDays ?? (role === 'kit' ? 0 : R.adultDays + 2),
    name: role === 'kit' ? 'Króliczek' : rabbitName(state, data, farm, s),
    pregnantDays: null, sireBreed: null, restDays: 0,
    sickUntil: 0, hungry: 0, fedQ: 1, activity: 'barn', place: 'inside', trip: null,
    milked: { am: false, pm: false }, yieldToday: 0, nurseDays: 0, weight: null, lactation: 0,
  };
  farm.livestock.push(a);
  if (role !== 'kit') {
    recordRabbitInBook(state, data, farm, breed);
    registerBeast(state, data, farm, a); // karty tylko dla kupionych/dorosłych – młodych bywa dużo
  }
  return a;
}

/** Księga zwierząt: pierwszy królik danej rasy. Zwraca true, gdy rasa jest nowa. */
export function recordRabbitInBook(state, data, farm, breed) {
  farm.book = farm.book ?? {};
  const isNew = !farm.book[breed];
  farm.book[breed] = farm.book[breed] ?? { firstDay: dayOf(state.time.minute, data), count: 0 };
  farm.book[breed].count += 1;
  return isNew;
}

export function removeRabbit(state, data, farm, a, reason, price = 0) {
  countLoss(farm, reason);
  farm.livestock = farm.livestock.filter((x) => x !== a);
  beastGone(state, data, farm, a, reason, price);
}

/** Rasa młodego: po matce albo ojcu, czasem „awans” rzadkości (rabbits.json → inheritanceUpgrade). */
function inheritRabbitBreed(state, data, farm, motherBreed, sireBreed) {
  let breed = sireBreed && random(state) < 0.5 ? sireBreed : motherBreed;
  const rank = rarityRank(data, breed);
  const chance = param(data, farm, 'rabbitRareChance', data.rabbits.inheritanceUpgrade[rank] ?? 0);
  if (chance && random(state) < chance) {
    const nextRank = data.breeds.rarities.find((r) => r.rank === rank + 1)?.id;
    const options = Object.entries(data.breeds.rabbits).filter(([, b]) => b.rarity === nextRank).map(([id]) => id);
    if (options.length) breed = pick(state, options);
  }
  return breed;
}

/** Czy w klatce jest „ciasno” (≥ capacityRules.crowdShare miejsc, licząc młode w drodze) – więcej chorób. */
export function isCrowded(data, farm, b) {
  return isNearlyFull(data, farm, b);
}

/** Wartość królika (żywego, u hodowcy). */
export function rabbitValue(data, a) {
  const br = rabbitBreed(data, a.breed);
  return Math.round(br.value * (a.role === 'kit' ? 0.4 : 1) * 100) / 100;
}

/** Waga królika (kg) – dorastanie liniowe do wagi rasy. */
export function rabbitKg(data, a) {
  const br = rabbitBreed(data, a.breed);
  return r3(br.kg * clamp(0.15 + (0.85 * a.ageDays) / data.rabbits.adultDays, 0.15, 1));
}

/** Cena sprzedaży: town – skup mięsa (waga), breeder – hodowca (rasowe), market – żywy na targu. */
export function rabbitSalePrice(state, data, farm, a, place) {
  const S = data.rabbits.shop;
  const k = param(data, farm, 'rabbitPrice', 1);
  if (place === 'town') return Math.round(rabbitKg(data, a) * S.meatPerKg * k * 100) / 100;
  if (place === 'breeder') return rarityRank(data, a.breed) >= 1 ? Math.round(rabbitValue(data, a) * S.breederSellFactor * k * 100) / 100 : 0;
  if (place === 'market') return Math.round(rabbitValue(data, a) * S.marketLiveFactor * k * 100) / 100;
  return 0;
}

// ---------- doba ----------
export function rabbitsMidnight(state, data, farm, events) {
  const hutches = (farm.buildings ?? []).filter((b) => isRabbitHutch(data, b));
  if (!hutches.length) return;
  recordBest(state, data, farm, 'rabbitFamily', allRabbits(farm).length, 'wszystkie króliki naraz');
  const R = data.rabbits;
  const now = state.time.minute;
  const MPD = data.balance.time.minutesPerDay;
  const prev = calendarOf(now - 1, data);
  for (const b of hutches) {
    const lvl = data.buildings[b.type].levels[b.level - 1];
    const herd = rabbitsIn(farm, b.id);
    const count = herd.length;
    const crowded = isCrowded(data, farm, b);
    if (b.breedPaused && canBreedIn(data, farm, b, 'rabbit')) b.breedPaused = false; // znów jest miejsce
    b.water = clamp(r3(b.water - param(data, farm, 'waterUse', R.waterUsePerDay * count)), 0, 1);
    b.dirt = clamp(r3(b.dirt + R.dirtPerDay * count * (4 / Math.max(4, lvl.capacity)) * (crowded ? R.crowdDirt : 1) * autoFactor(data, b.auto, 'dirtFactor')), 0, 1);
    b.manure = r3((b.manure ?? 0) + R.manurePerDay * count);
    // wybieg w zagrodzie: część jedzenia to trawa
    const graze = lvl.run && R.runGrazeSeasons.includes(prev.season.id) ? R.runGraze : 0;
    const need = rabbitDailyNeed(data, farm, b) * (1 - graze);
    const eaten = Math.min(need, b.trough);
    b.trough = r3(b.trough - eaten);
    const fedShare = graze + (1 - graze) * (need > 0 ? eaten / need : 1);
    const quality = graze + (1 - graze) * (b.troughQ ?? 1);
    const dirty = b.dirt >= data.balance.coopCare.dirtyThreshold;
    const noWater = b.water <= 0;
    const sickNow = herd.filter((a) => a.sickUntil > now).length;
    for (const a of [...herd]) {
      a.ageDays += 1;
      a.hungry = fedShare < 0.6 || noWater ? (a.hungry ?? 0) + 1 : 0;
      a.fedQ = r3(quality * (0.4 + 0.6 * fedShare));
      // za długo głodny albo bardzo stary – odchodzi
      if (a.hungry >= R.hungryLossDays || a.ageDays > R.maxAgeDays) {
        removeRabbit(state, data, farm, a, a.hungry ? 'hunger' : 'age');
        events.push({ type: 'rabbitDied', farmId: farm.id, animalId: a.id, name: a.name, reason: a.hungry ? 'hunger' : 'age' });
        continue;
      }
      // choroba: brud, ścisk, głód, zarażenie od chorych
      if (a.sickUntil <= now) {
        if (a.sickUntil > 0 && a.sickUntil > now - MPD && random(state) < R.sickDeathChance) {
          removeRabbit(state, data, farm, a, 'disease');
          events.push({ type: 'rabbitDied', farmId: farm.id, animalId: a.id, name: a.name, reason: 'disease' });
          continue;
        }
        let chance = R.sickChance * (dirty ? R.sickDirtyFactor : 1) * (crowded ? R.crowdSick : 1) * (a.hungry ? 2 : 1);
        chance += sickNow * R.sickSpread / Math.max(1, count);
        chance = param(data, farm, 'rabbitDisease', chance) / (rabbitBreed(data, a.breed)?.health ?? 1);
        if (random(state) < chance) {
          a.sickUntil = now + R.sickDays * MPD;
          events.push({ type: 'beastSick', farmId: farm.id, animalId: a.id, name: a.name, species: 'rabbit' });
        }
      }
      // dorastanie
      if (a.role === 'kit' && a.ageDays >= R.adultDays) {
        a.role = a.sex === 'm' ? 'buck' : 'doe';
        a.name = rabbitName(state, data, farm, a.sex);
        recordRabbitInBook(state, data, farm, a.breed);
      }
      if (a.restDays > 0) a.restDays -= 1;
      // ciąża i poród
      if (a.pregnantDays !== null) {
        a.pregnantDays -= 1;
        if (a.pregnantDays <= 0) giveBirth(state, data, farm, b, a, events);
      }
    }
    // krycie: samiec w tej samej klatce, rozród włączony (samiec nie oddzielony) i miejsce na cały najmniejszy miot
    const buck = herd.find((a) => a.role === 'buck' && a.sickUntil <= now && farm.livestock.includes(a));
    if (buck && !noWater && b.breeding !== false) {
      for (const a of herd) {
        if (a.role !== 'doe' || a.pregnantDays !== null || a.restDays > 0 || a.sickUntil > now || !farm.livestock.includes(a)) continue;
        if (!canBreedIn(data, farm, b, 'rabbit')) {
          // stres z ciasnoty: samica nie zachodzi w ciążę – gracz dostaje znać („Zagroda pełna – rozród wstrzymany”)
          breedingPaused(farm, b, events);
          break;
        }
        if (random(state) < R.mateChance * fedShare) {
          a.pregnantDays = R.pregnancyDays;
          a.sireBreed = buck.breed;
        }
      }
    }
  }
}

function giveBirth(state, data, farm, b, mother, events) {
  const R = data.rabbits;
  mother.pregnantDays = null;
  mother.restDays = R.restDays;
  const base = randomInt(state, R.litter[0], R.litter[1]) + (rabbitBreed(data, mother.breed)?.litter ?? 0);
  const wanted = Math.max(1, Math.round(param(data, farm, 'rabbitLitter', base)));
  // twardy limit: młodych tyle, ile wolnych miejsc (krycie zarezerwowało miejsca na najmniejszy miot)
  const n = Math.min(wanted, roomNow(data, farm, b));
  if (n < wanted) events.push({ type: 'youngNoRoom', farmId: farm.id, motherId: mother.id, motherName: mother.name, species: 'rabbit', lost: wanted - n, buildingId: b.id });
  if (!n) return;
  const ids = [];
  let rare = null;
  for (let i = 0; i < n; i++) {
    const breed = inheritRabbitBreed(state, data, farm, mother.breed, mother.sireBreed);
    const kit = createRabbit(state, data, farm, b.id, { breed, role: 'kit', ageDays: 0, origin: 'born', motherId: mother.id });
    ids.push(kit.id);
    if (rarityRank(data, breed) > rarityRank(data, mother.breed)) rare = breed;
  }
  farm.stats.kitsBorn = (farm.stats.kitsBorn ?? 0) + n;
  recordStat(state, data, farm, 'kits', n);
  recordBest(state, data, farm, 'biggestLitter', n, mother.name);
  addXp(data, farm, 'kitsBorn', 1, events);
  markFirst(data, farm, 'kits', events);
  const isNew = rare ? !farm.book?.[rare] : false;
  if (rare) recordRabbitInBook(state, data, farm, rare);
  events.push({ type: 'kitsBorn', farmId: farm.id, motherId: mother.id, motherName: mother.name, count: n, ids, buildingId: b.id, rare, isNew });
}

/** Panel testowy F9: dorosła samica w klatce rodzi młode od razu. Zwraca zdarzenia (pusta lista – brak samicy). */
export function debugKits(state, data, farm) {
  const hutches = (farm.buildings ?? []).filter((b) => isRabbitHutch(data, b));
  for (const b of hutches) {
    const doe = rabbitsIn(farm, b.id).find((a) => a.role === 'doe');
    if (!doe || roomNow(data, farm, b) < 1) continue;
    const events = [];
    if (!doe.sireBreed) doe.sireBreed = rabbitsIn(farm, b.id).find((a) => a.role === 'buck')?.breed ?? doe.breed;
    giveBirth(state, data, farm, b, doe, events);
    return events;
  }
  return [];
}

/** Klatka z wolnym miejscem (licząc młode w drodze) albo null. */
export function hutchFor(data, farm) {
  const hs = (farm.buildings ?? []).filter((b) => isRabbitHutch(data, b));
  return hs.find((b) => freePlaces(data, farm, b) > 0) ?? null;
}

export { recordStat };
