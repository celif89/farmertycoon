// Obora i chlewik: krowy (pastwisko, siano, kiszonka, woda, czystość, dojenie 2× dziennie, cielęta)
// i świnie (tucz zależny od jakości paszy, maciora i prosięta). Sprzątanie daje obornik na pole.
// Zwierzęta gospodarskie są w farm.livestock (kury zostają w farm.animals – inne zasady).
import { random, randomInt, pick } from '../rng.js';
import { calendarOf, dayOf, minuteOfDay } from '../time.js';
import { param } from '../params.js';
import { nextId, countLoss } from '../state.js';
import { grazeMeadows } from './fields.js';
import { registerBeast, beastGone } from './records.js';
import { recordStat, recordBest } from '../stats.js';
import { addXp, markFirst } from '../progression.js';
import { rabbitDailyNeed } from '../branches/rabbits.js';
import { freePlaces, roomNow, canBreedIn, isNearlyFull } from '../capacity.js';
import { autoFactor } from '../automation.js';

const r3 = (v) => Math.round(v * 1000) / 1000;
const clamp = (v, a, b) => Math.max(a, Math.min(b, v));

export function beastBreed(data, breed) {
  // etap 5: króliki mają rasy w breeds.json → rabbits (ten sam kształt: name, rarity, health, value)
  return data.livestock.breeds[breed] ?? data.breeds.rabbits?.[breed];
}

export function rarityRankOf(data, breed) {
  const r = data.breeds.rarities.find((x) => x.id === beastBreed(data, breed)?.rarity);
  return r?.rank ?? 0;
}

export function buildingDef(data, b) {
  return data.buildings[b.type].levels[b.level - 1];
}

export function findBuilding(farm, id) {
  return farm?.buildings?.find((b) => b.id === id) ?? null;
}

export function findBeast(farm, id) {
  return farm?.livestock?.find((a) => a.id === id) ?? null;
}

export function beastsIn(farm, buildingId) {
  return (farm.livestock ?? []).filter((a) => a.buildingId === buildingId);
}

/** Zajęte miejsca: wszystkie zwierzęta w budynku, także młode (etap 5.1 – pojemność to twardy limit, capacity.js). */
export function occupancy(farm, buildingId) {
  return beastsIn(farm, buildingId).length;
}

/** Jest wolne miejsce – licząc też młode w drodze (ciąże rezerwują miejsca). */
export function hasRoom(data, farm, b) {
  return freePlaces(data, farm, b) > 0;
}

/** Gatunek zwierząt budynku (buildings.json → species): obora – cow, chlewik i zagroda świnki – pig, klatki – rabbit. */
export function speciesOf(data, type) {
  return data.buildings[type]?.species ?? null;
}

/** Pasze gatunku: krowy i świnie – livestock.json, króliki – rabbits.json. */
export function feedsOf(data, species) {
  return species === 'rabbit' ? data.rabbits.feeds : data.livestock[species].feeds;
}

export function shedFor(data, farm, species) {
  return (farm.buildings ?? []).find((b) => speciesOf(data, b.type) === species && hasRoom(data, farm, b)) ?? null;
}

export function isLactating(a) {
  return a.species === 'cow' && a.role === 'cow' && a.lactation > 0;
}

export function isBeastSick(state, a) {
  return a.sickUntil > state.time.minute;
}

function beastName(state, data, farm, kind) {
  const list = data.livestock.names[kind];
  const used = new Set((farm.livestock ?? []).map((a) => a.name));
  const free = list.filter((n) => !used.has(n));
  return free.length ? pick(state, free) : `${pick(state, list)} ${state.nextId}`;
}

/**
 * Nowe zwierzę gospodarskie.
 * role: cow | bull | calf (krowy), sow | fattener | piglet (świnie)
 */
export function createBeast(state, data, farm, buildingId, { species, role, breed, ageDays = 0, weight = null, origin = 'town', motherId = null, sex = null }) {
  const L = data.livestock;
  const s = sex ?? (role === 'bull' ? 'm' : role === 'sow' || role === 'cow' ? 'f' : random(state) < 0.5 ? 'f' : 'm');
  const nameKind = species === 'cow' ? (s === 'm' && role === 'bull' ? 'bull' : 'cow') : 'pig';
  const a = {
    id: nextId(state, species === 'cow' ? 'cow' : 'pig'),
    species, role, sex: s, breed, ageDays, buildingId, origin, motherId,
    name: role === 'piglet' ? 'Prosiaczek' : role === 'calf' ? 'Cielaczek' : beastName(state, data, farm, nameKind),
    weight: species === 'pig' ? weight ?? L.pig.pigletWeight : null,
    lactation: species === 'cow' && role === 'cow' ? 0.6 + random(state) * 0.4 : 0,
    pregnantDays: null, sireBreed: null,
    milked: { am: false, pm: false }, yieldToday: 0,
    nurseDays: role === 'piglet' ? L.pig.weanDays : 0,
    sickUntil: 0, hungry: 0, activity: 'barn', fedQ: 1,
    place: 'inside', trip: null, // gdzie jest (inside | pen | meadow) i przejście – farming/herd.js
  };
  farm.livestock.push(a);
  farm.book = farm.book ?? {};
  if (role !== 'piglet' && role !== 'calf') recordBeastInBook(state, data, farm, breed);
  registerBeast(state, data, farm, a);
  return a;
}

export function recordBeastInBook(state, data, farm, breed) {
  const day = dayOf(state.time.minute, data);
  const isNew = !farm.book[breed];
  farm.book[breed] = farm.book[breed] ?? { firstDay: day, count: 0 };
  farm.book[breed].count += 1;
  return isNew;
}

export function removeBeast(state, data, farm, a, reason, price = 0) {
  countLoss(farm, reason);
  farm.livestock = farm.livestock.filter((x) => x !== a);
  beastGone(state, data, farm, a, reason, price);
}

/** Rasa młodego: po matce albo ojcu (50/50), czasem „awans” rzadkości. */
function inheritBeastBreed(state, data, motherBreed, sireBreed) {
  let breed = sireBreed && random(state) < 0.5 ? sireBreed : motherBreed;
  const species = beastBreed(data, breed).species;
  const rank = rarityRankOf(data, breed);
  const chance = data.livestock.inheritanceUpgrade[rank];
  if (chance && random(state) < chance) {
    const nextRank = data.breeds.rarities.find((r) => r.rank === rank + 1)?.id;
    const options = Object.entries(data.livestock.breeds).filter(([, b]) => b.species === species && b.rarity === nextRank).map(([id]) => id);
    if (options.length) breed = pick(state, options);
  }
  return breed;
}

// ---------- karmienie ----------
/** Wrzucenie paszy do koryta: zwraca ile JP dodano. Jakość koryta = średnia ważona. */
export function addToTrough(data, b, species, item, qty) {
  const f = feedsOf(data, species)[item];
  const add = qty * f.value;
  const total = b.trough + add;
  b.troughQ = total > 0 ? r3((b.trough * (b.troughQ ?? 1) + add * f.quality) / total) : 1;
  b.trough = r3(total);
  return add;
}

export function troughCapacity(data, b) {
  return Math.round(buildingDef(data, b).troughCapacity * autoFactor(data, b.auto, 'capacityFactor'));
}

/** Dzienne zapotrzebowanie budynku w JP. */
export function dailyNeed(data, farm, b) {
  const sp = speciesOf(data, b.type);
  if (sp === 'rabbit') return rabbitDailyNeed(data, farm, b);
  const L = data.livestock[sp];
  return beastsIn(farm, b.id).reduce((s, a) => s + beastNeed(data, farm, a, L), 0);
}

function beastNeed(data, farm, a, L) {
  if (a.role === 'piglet' && a.nurseDays > 0) return 0;
  const k = a.role === 'calf' ? 0.5 : a.role === 'piglet' ? 0.6 : 1;
  return param(data, farm, 'livestockFeed', L.feedPerDay * k);
}

// ---------- doba ----------
export function livestockMidnight(state, data, farm, events) {
  const isBarn = (b) => speciesOf(data, b.type) === 'cow' || speciesOf(data, b.type) === 'pig';
  if (!farm.livestock?.length && !(farm.buildings ?? []).some(isBarn)) return;
  const prev = calendarOf(state.time.minute - 1, data);
  const now = state.time.minute;
  const MPD = data.balance.time.minutesPerDay;
  const L = data.livestock;
  // wypas krów: wiosna–jesień, gdy gospodarstwo ma łąkę
  const cows = farm.livestock.filter((a) => a.species === 'cow');
  let grazeShare = 0;
  if (data.crops.meadow.grazeSeasons.includes(prev.season.id) && cows.length) {
    const units = cows.reduce((s, a) => s + (a.role === 'calf' ? 0.5 : 1), 0);
    grazeShare = grazeMeadows(state, data, farm, units);
  }
  farm.grazeShare = grazeShare;
  for (const b of farm.buildings ?? []) {
    if (!isBarn(b)) continue;
    const sp = speciesOf(data, b.type);
    const C = L[sp];
    const herd = beastsIn(farm, b.id);
    const cap = buildingDef(data, b).capacity;
    const count = herd.filter((a) => !(a.role === 'piglet' && a.nurseDays > 0)).length;
    // woda i brud
    b.water = clamp(r3(b.water - param(data, farm, 'waterUse', C[sp === 'cow' ? 'waterUsePerCowDay' : 'waterUsePerPigDay'] * count)), 0, 1);
    b.dirt = clamp(r3(b.dirt + C[sp === 'cow' ? 'dirtPerCowDay' : 'dirtPerPigDay'] * count * (3 / Math.max(3, cap)) * (count > cap ? 1.5 : 1) * autoFactor(data, b.auto, 'dirtFactor')), 0, 1);
    b.manure = r3((b.manure ?? 0) + herd.reduce((s, a) => s + (a.role === 'piglet' && a.nurseDays > 0 ? 0 : C.manurePerDay * (a.role === 'calf' || a.role === 'piglet' ? 0.5 : 1)), 0));
    // jedzenie z koryta
    const share = sp === 'cow' ? grazeShare : 0;
    const need = herd.reduce((s, a) => s + beastNeed(data, farm, a, C), 0) * (1 - share);
    const eaten = Math.min(need, b.trough);
    b.trough = r3(b.trough - eaten);
    const fedShare = need > 0 ? eaten / need : 1;
    const quality = share * (sp === 'cow' ? C.pastureQuality : 1) + (1 - share) * (b.troughQ ?? 1);
    const fullShare = share + (1 - share) * fedShare;
    const noWater = b.water <= 0;
    const dirty = b.dirt >= data.balance.coopCare.dirtyThreshold;
    const flies = (farm.fliesUntil ?? 0) > now && sp === 'cow' && !farm.machines?.tools?.ventilation;
    const crowded = isNearlyFull(data, farm, b);
    if (b.breedPaused && canBreedIn(data, farm, b, sp)) b.breedPaused = false; // znów jest miejsce
    for (const a of herd) {
      a.ageDays += 1;
      a.activity = sp === 'cow' && share > 0.3 && a.role !== 'bull' ? 'pasture' : 'barn';
      a.hungry = fullShare < 0.6 ? (a.hungry ?? 0) + 1 : 0;
      a.fedQ = r3(quality * (0.4 + 0.6 * fullShare));
      // choroba
      if (!isBeastSick(state, a)) {
        const chance = param(data, farm, 'livestockDisease', C.sickChance * (dirty ? C.sickDirtyFactor : 1) * (a.hungry ? 2 : 1) * (crowded ? C.crowdSick ?? 1 : 1)) / beastBreed(data, a.breed).health;
        if (random(state) < chance) {
          a.sickUntil = now + C.sickDays * MPD;
          events.push({ type: 'beastSick', farmId: farm.id, animalId: a.id, name: a.name, species: sp });
        }
      }
      if (sp === 'cow') cowDay(state, data, farm, b, a, { fullShare, noWater, dirty, flies }, events);
      else pigDay(state, data, farm, b, a, { fullShare, noWater, dirty }, events);
    }
    // byk kryje krowy w swojej oborze – tylko gdy rozród włączony (byk nie oddzielony) i jest miejsce na cielę
    if (sp === 'cow' && herd.some((a) => a.role === 'bull')) {
      const bull = herd.find((a) => a.role === 'bull');
      for (const a of herd) {
        if (a.role !== 'cow' || a.pregnantDays !== null) continue;
        if (!canBreedIn(data, farm, b, 'cow')) {
          breedingPaused(farm, b, events);
          break;
        }
        if (random(state) < L.cow.bullDailyChance) {
          a.pregnantDays = L.cow.pregnancyDays;
          a.sireBreed = bull.breed;
        }
      }
    }
  }
}

function cowDay(state, data, farm, b, a, f, events) {
  const L = data.livestock.cow;
  const breed = beastBreed(data, a.breed);
  if (a.role === 'calf' && a.ageDays >= L.calfAdultDays) {
    a.role = a.sex === 'm' ? 'bull' : 'cow';
    a.lactation = 0;
    a.name = beastName(state, data, farm, a.role === 'bull' ? 'bull' : 'cow');
    recordBeastInBook(state, data, farm, a.breed);
    events.push({ type: 'calfGrown', farmId: farm.id, animalId: a.id, name: a.name, role: a.role });
  }
  if (a.role === 'cow') {
    // niewydojone wczoraj = mniej mleka
    const missed = ['am', 'pm'].filter((k) => !a.milked[k]).length;
    if (a.lactation > 0) a.lactation = r3(Math.max(L.minLactation, a.lactation - L.lactationDecline - missed * L.missedMilkingDrop));
    a.milked = { am: false, pm: false };
    if (a.pregnantDays !== null) {
      a.pregnantDays -= 1;
      if (a.pregnantDays <= 0) {
        a.pregnantDays = null;
        a.lactation = 1;
        // twardy limit: cielę rodzi się tylko na wolne miejsce (rezerwacja z krycia zwykle je zapewnia)
        if (roomNow(data, farm, b) < 1) {
          events.push({ type: 'youngNoRoom', farmId: farm.id, motherId: a.id, motherName: a.name, species: 'cow', lost: 1, buildingId: b.id });
          return;
        }
        const calfBreed = inheritBeastBreed(state, data, a.breed, a.sireBreed);
        const calf = createBeast(state, data, farm, b.id, { species: 'cow', role: 'calf', breed: calfBreed, origin: 'born', motherId: a.id });
        farm.stats.calvesBorn = (farm.stats.calvesBorn ?? 0) + 1;
        recordStat(state, data, farm, 'calves');
        addXp(data, farm, 'calfBorn', 1, events);
        markFirst(data, farm, 'calf', events);
        const isNew = recordBeastInBook(state, data, farm, calfBreed);
        events.push({ type: 'calfBorn', farmId: farm.id, animalId: calf.id, motherId: a.id, motherName: a.name, breed: calfBreed, rare: rarityRankOf(data, calfBreed) >= 2, isNew });
      }
    }
    let k = a.lactation * breed.milk * a.fedQ;
    if (f.fullShare < 0.6) k *= L.hungryMilkFactor;
    if (f.noWater) k *= L.noWaterMilkFactor;
    if (f.dirty) k *= L.dirtyMilkFactor;
    if (f.flies) k *= data.events.defs.flies.params.milkFactor;
    if (isBeastSick(state, a)) k *= L.sickMilkFactor;
    a.yieldToday = Math.round(param(data, farm, 'milkYield', L.milkPerDay * k) * 10) / 10;
  } else a.yieldToday = 0;
}

function pigDay(state, data, farm, b, a, f, events) {
  const L = data.livestock.pig;
  const breed = beastBreed(data, a.breed);
  if (a.role === 'piglet' && a.nurseDays > 0) {
    a.nurseDays -= 1;
    a.weight = r3(a.weight + (L.weanWeight - L.newbornWeight) / L.weanDays);
    if (a.nurseDays <= 0) {
      a.role = 'fattener';
      a.name = beastName(state, data, farm, 'pig');
      events.push({ type: 'pigletsWeaned', farmId: farm.id, animalId: a.id });
    }
    return;
  }
  if (a.role === 'fattener' || a.role === 'piglet') {
    let gain = L.gainPerDay * breed.gain * a.fedQ;
    if (f.noWater) gain *= L.noWaterGainFactor;
    if (f.dirty) gain *= L.dirtyGainFactor;
    if (isBeastSick(state, a)) gain *= L.sickGainFactor;
    if (f.fullShare < 0.6) gain = -L.hungryLossPerDay;
    gain = gain > 0 ? param(data, farm, 'pigGain', gain) : gain;
    // powyżej wagi docelowej tuczniki rosną wolniej
    if (a.weight > L.targetWeight) gain *= 0.5;
    a.weight = r3(Math.max(10, a.weight + gain));
    a.gainToday = r3(gain);
  }
  if (a.role === 'sow' && a.pregnantDays !== null) {
    a.pregnantDays -= 1;
    if (a.pregnantDays <= 0) {
      a.pregnantDays = null;
      const born = Math.round(param(data, farm, 'litterSize', randomInt(state, L.litter[0], L.litter[1])));
      // twardy limit: prosiąt tyle, ile wolnych miejsc w chlewiku
      const n = Math.min(born, roomNow(data, farm, b));
      if (n < born) events.push({ type: 'youngNoRoom', farmId: farm.id, motherId: a.id, motherName: a.name, species: 'pig', lost: born - n, buildingId: b.id });
      const ids = [];
      for (let i = 0; i < n; i++) {
        const breedId = inheritBeastBreed(state, data, a.breed, a.sireBreed);
        const p = createBeast(state, data, farm, b.id, { species: 'pig', role: 'piglet', breed: breedId, weight: L.newbornWeight, origin: 'born', motherId: a.id });
        ids.push(p.id);
      }
      if (!n) return;
      farm.stats.pigletsBorn = (farm.stats.pigletsBorn ?? 0) + n;
      recordStat(state, data, farm, 'piglets', n);
      events.push({ type: 'pigletsBorn', farmId: farm.id, motherId: a.id, motherName: a.name, count: n, ids });
    }
  }
}

// ---------- dojenie i mleko ----------
export function milkingWindow(state, data, minute = state.time.minute) {
  const h = minuteOfDay(minute, data) / 60;
  return data.livestock.cow.milkings.find((m) => h >= m.from && h < m.to) ?? null;
}

/** Doi krowy w budynku (w bieżącym oknie). Zwraca { liters, cows }. */
export function milkBuilding(state, data, farm, b) {
  const win = milkingWindow(state, data);
  if (!win) return { error: 'notMilkingTime' };
  let liters = 0;
  let cows = 0;
  for (const a of beastsIn(farm, b.id)) {
    if (!isLactating(a) || a.milked[win.id]) continue;
    a.milked[win.id] = true;
    const l = Math.round(a.yieldToday * win.share * 10) / 10;
    if (l <= 0) continue;
    liters += l;
    cows += 1;
    addMilk(state, farm, l, beastBreed(data, a.breed).milkPrice);
    a.milkTotal = Math.round(((a.milkTotal ?? 0) + l) * 10) / 10;
    beastMilked(state, farm, a, l);
    recordBest(state, data, farm, 'bestCowMilk', a.milkTotal, a.name);
  }
  if (!cows) return { error: 'nothingToMilk' };
  return { liters: Math.round(liters * 10) / 10, cows, window: win.id };
}

function beastMilked(state, farm, a, l) {
  const card = farm.ownerType === 'player' ? state.playerStats?.herd?.[a.id] : null;
  if (card) card.milk = Math.round(((card.milk ?? 0) + l) * 10) / 10;
}

export function addMilk(state, farm, liters, q = 1) {
  farm.milk = farm.milk ?? [];
  farm.milk.push({ l: liters, q, at: state.time.minute });
  farm.inventory.milk = Math.round(farm.milk.reduce((s, x) => s + x.l, 0) * 10) / 10;
}

/** Zabiera mleko (najstarsze najpierw). Zwraca { liters, value } – value = suma l × mnożnik rasy. */
export function takeMilk(farm, liters) {
  let left = liters;
  let value = 0;
  let taken = 0;
  for (const batch of farm.milk ?? []) {
    if (left <= 0) break;
    const n = Math.min(batch.l, left);
    batch.l = Math.round((batch.l - n) * 10) / 10;
    left -= n;
    taken += n;
    value += n * batch.q;
  }
  farm.milk = (farm.milk ?? []).filter((b) => b.l > 0.05);
  farm.inventory.milk = Math.round(farm.milk.reduce((s, x) => s + x.l, 0) * 10) / 10;
  return { liters: Math.round(taken * 10) / 10, value };
}

/** Mleko psuje się po dobie. Zwraca ile litrów przepadło. */
export function spoilMilk(state, data, farm) {
  const limit = data.livestock.cow.milkSpoilHours * 60;
  const old = (farm.milk ?? []).filter((b) => state.time.minute - b.at >= limit);
  if (!old.length) return 0;
  const lost = old.reduce((s, b) => s + b.l, 0);
  farm.milk = farm.milk.filter((b) => !old.includes(b));
  farm.inventory.milk = Math.round(farm.milk.reduce((s, x) => s + x.l, 0) * 10) / 10;
  return Math.round(lost * 10) / 10;
}

// ---------- wartości ----------
export function beastValue(data, a, state = null) {
  const breed = beastBreed(data, a.breed);
  if (a.species === 'cow') {
    if (a.role === 'calf') return breed.value * 0.35;
    if (a.role === 'bull') return breed.value * 1.4;
    return breed.value;
  }
  const kg = state?.town?.pigPrice ?? data.town.pigPricePerKg;
  if (a.role === 'sow') return breed.value * 4;
  if (a.role === 'piglet' && a.nurseDays > 0) return data.livestock.shop.pigletSell * 0.6;
  return Math.max(breed.value * 0.6, a.weight * kg * breed.price * 0.85);
}

/** Cena sprzedaży w skupie żywca w miasteczku. */
export function beastSalePrice(state, data, a) {
  const breed = beastBreed(data, a.breed);
  const S = data.livestock.shop;
  if (a.species === 'cow') {
    if (a.role === 'calf') return Math.round(S.calfSell * (0.7 + 0.3 * breed.value / 220) * 100) / 100;
    return Math.round(beastValue(data, a) * S.cowSellFactor * 100) / 100;
  }
  if (a.role === 'piglet' && a.nurseDays > 0) return 0;
  if (a.role === 'piglet' || (a.role === 'fattener' && a.weight < data.livestock.pig.weanWeight + 6)) return S.pigletSell;
  const L = data.livestock.pig;
  const over = a.weight > L.overweight ? L.overweightPriceFactor : 1;
  if (a.role === 'sow') return Math.round(a.weight * state.town.pigPrice * 0.7 * 100) / 100 || breed.value * 2;
  return Math.round(a.weight * state.town.pigPrice * breed.price * over * 100) / 100;
}

/**
 * Rozród wstrzymany z braku miejsca – zdarzenie raz, aż znów zrobi się miejsce (b.breedPaused).
 * Wołane z dobowego tyknięcia obory i klatek królików.
 */
export function breedingPaused(farm, b, events) {
  if (b.breeding === false || b.breedPaused) return;
  b.breedPaused = true;
  events.push({ type: 'breedingPaused', farmId: farm.id, buildingId: b.id, kind: b.type });
}
