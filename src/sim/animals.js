// Kury, koguty i pisklęta: jedzenie, woda, czystość, znoszenie jajek (z wizytą w gnieździe),
// wysiadywanie, wylęg z dziedziczeniem rasy, dorastanie i starzenie.
import { random } from './rng.js';
import { param } from './params.js';
import { findCoop, coopLevelDef, createAnimal, growUpChick, scheduleLayTime, coopOccupancy, roostersIn } from './state.js';
import { addXp, markFirst } from './progression.js';
import { breedDef, inheritBreed, rarityRank, rarityOf } from './breeds.js';
import { recordStat, animalLaidEgg, animalOffspring, updateAnimalCard } from './stats.js';
import { autoFactor } from './automation.js';

const MPD = (data) => data.balance.time.minutesPerDay;

export function isHenSad(animal, data) {
  return animal.hungryDays >= data.balance.hens.sadAfterHungryDays;
}

export function isCoopSick(coop, minute) {
  return coop.sickUntil > minute;
}

export function hasRooster(farm, coopId) {
  return roostersIn(farm, coopId).length > 0;
}

/** Ile porcji paszy zjada zwierzę dziennie (pora roku, rasa, pisklę, własny chów, umiejętność „Oszczędny”). */
export function dailyFeedNeed(data, farm, animal, season) {
  const b = data.balance.hens;
  let base = b.feedPortionsPerDay * season.feedFactor * breedDef(data, animal.breed).feed;
  if (animal.stage === 'chick') base *= b.chickFeedShare;
  else if (animal.homegrown) base *= b.homegrownFeedFactor;
  return Math.round(param(data, farm, 'feedUse', base) * 100) / 100;
}

export function feederCapacity(data, farm, coop) {
  return Math.round(param(data, farm, 'feederCapacity', coopLevelDef(data, coop).feederCapacityPortions) * autoFactor(data, coop.auto, 'capacityFactor'));
}

export function ageLayFactor(data, animal) {
  const b = data.balance.hens;
  if (animal.ageDays <= b.layDeclineStartDays) return 1;
  if (animal.ageDays >= b.layStopDays) return 0;
  return 1 - (animal.ageDays - b.layDeclineStartDays) / (b.layStopDays - b.layDeclineStartDays);
}

export function isOld(data, animal) {
  return animal.stage === 'adult' && animal.ageDays >= data.balance.hens.oldAgeDays;
}

export function isCoopDirty(data, coop) {
  return coop.dirt >= data.balance.coopCare.dirtyThreshold;
}

export function isCoopClean(data, coop) {
  return coop.dirt < data.balance.coopCare.cleanThreshold;
}

/** Szansa na jajko danego dnia (wszystkie mnożniki w jednym miejscu). */
export function layChance(state, data, farm, hen, season) {
  const coop = findCoop(farm, hen.coopId);
  if (!coop) return 0;
  const care = data.balance.coopCare;
  let chance = data.balance.hens.eggChancePerDay * season.layFactor * ageLayFactor(data, hen) * breedDef(data, hen.breed).layRate;
  chance = param(data, farm, 'layRate', chance);
  if (coop.frostUntil > state.time.minute) chance *= data.events.defs.frost.params.layFactor;
  if (coopOccupancy(farm, coop.id) > coopLevelDef(data, coop).capacity) chance *= data.balance.hens.overcrowdLayFactor;
  if (coop.water <= 0) chance *= care.noWaterLayFactor;
  if (isCoopClean(data, coop)) chance *= care.cleanLayBonus;
  return Math.min(1, chance);
}

// ---------------- co minutę ----------------
export function farmMinute(state, data, farm, ctx, events) {
  const b = data.balance.hens;
  const { minute, mod, season, daytime } = ctx;
  for (const a of farm.animals) {
    const coop = findCoop(farm, a.coopId);
    if (!coop || a.activity === 'roof') continue;
    if (!a.brood) {
      if (!daytime && a.activity !== 'sleeping' && a.activity !== 'nesting') {
        a.activity = 'sleeping';
        a.layAt = null;
      } else if (daytime && a.activity === 'sleeping') a.activity = 'out';
    }
    if ((daytime || a.brood) && !a.fedToday) {
      const need = dailyFeedNeed(data, farm, a, season);
      if (coop.feeder + 1e-9 >= need) {
        coop.feeder = Math.round((coop.feeder - need) * 100) / 100;
        a.fedToday = true;
        a.hungryDays = 0;
        farm.stats.feedUsedPortions += need;
        events.push({ type: 'henAte', farmId: farm.id, henId: a.id, coopId: coop.id });
      }
    }
    if (a.layAt !== null && a.sex === 'hen' && a.stage === 'adult' && !a.brood) {
      const goAt = a.layAt - b.nestWalkMinutes;
      const sitAt = a.layAt - Math.round(b.nestSitMinutes / 2);
      if (mod === goAt) {
        if (a.activity !== 'out' || !a.fedToday || isCoopSick(coop, minute)) a.layAt = null;
        else {
          a.activity = 'toNest';
          events.push({ type: 'henToNest', farmId: farm.id, henId: a.id, coopId: coop.id });
        }
      } else if (mod === sitAt && a.activity === 'toNest') {
        a.activity = 'nesting';
        events.push({ type: 'henNesting', farmId: farm.id, henId: a.id, coopId: coop.id });
      } else if (mod === a.layAt) {
        a.layAt = null;
        if (a.activity === 'nesting') {
          layEgg(state, data, farm, coop, a, events);
          a.leaveAt = minute + Math.round(b.nestSitMinutes / 2);
        } else if (a.activity === 'toNest') a.activity = 'out';
      }
    }
    if (a.activity === 'nesting' && a.leaveAt !== undefined && minute >= a.leaveAt) {
      a.activity = daytime ? 'out' : 'sleeping';
      delete a.leaveAt;
      events.push({ type: 'henLeftNest', farmId: farm.id, henId: a.id, coopId: coop.id });
    }
    if (a.brood?.hatchAt && minute >= a.brood.hatchAt) {
      const born = hatchEggs(state, data, farm, a.brood.eggs, data.balance.hatching.broodyRate, coop.id, a.id, events, 'broody');
      events.push({ type: 'broodHatched', farmId: farm.id, henId: a.id, coopId: coop.id, chicks: born.length, eggs: a.brood.eggs.length });
      a.brood = null;
      a.activity = daytime ? 'out' : 'sleeping';
    }
  }

  const inc = farm.incubator;
  if (inc.eggs.length && inc.hatchAt && minute >= inc.hatchAt) {
    const coop = farm.coops.reduce((best, c) => (coopOccupancy(farm, c.id) < coopOccupancy(farm, best.id) ? c : best), farm.coops[0]);
    const born = hatchEggs(state, data, farm, inc.eggs, data.balance.hatching.incubatorRate, coop.id, null, events, 'incubator');
    events.push({ type: 'incubatorHatched', farmId: farm.id, chicks: born.length, eggs: inc.eggs.length, coopId: coop.id });
    inc.eggs = [];
    inc.hatchAt = 0;
  }

  // co godzinę: woda się kończy, kurnik się brudzi
  if (mod % 60 === 0) {
    const care = data.balance.coopCare;
    for (const coop of farm.coops) {
      const fill = Math.min(1.5, coopOccupancy(farm, coop.id) / coopLevelDef(data, coop).capacity);
      const before = coop.water;
      coop.water = Math.max(0, coop.water - param(data, farm, 'waterUse', (care.waterUseBase + care.waterUsePerFullCoop * fill) / 24));
      coop.dirt = Math.min(1, coop.dirt + (care.dirtBase + care.dirtPerFullCoop * fill) / 24 * autoFactor(data, coop.auto, 'dirtFactor'));
      if (before > 0 && coop.water <= 0) events.push({ type: 'waterEmpty', farmId: farm.id, coopId: coop.id });
    }
  }

  const spoilAfter = data.balance.eggs.spoilAfterDays * MPD(data);
  for (const coop of farm.coops) {
    if (!coop.nest.length) continue;
    const before = coop.nest.length;
    coop.nest = coop.nest.filter((e) => minute - e.laidAt < spoilAfter);
    const spoiled = before - coop.nest.length;
    if (spoiled > 0) {
      farm.stats.eggsSpoiled += spoiled;
      recordStat(state, data, farm, 'eggsSpoiled', spoiled);
      events.push({ type: 'eggsSpoiled', farmId: farm.id, coopId: coop.id, count: spoiled, reason: 'old' });
    }
  }
}

function layEgg(state, data, farm, coop, hen, events) {
  const cap = coopLevelDef(data, coop).nestCapacity;
  if (coop.nest.length >= cap) {
    farm.stats.eggsSpoiled += 1;
    events.push({ type: 'eggsSpoiled', farmId: farm.id, coopId: coop.id, count: 1, reason: 'nestFull' });
    return;
  }
  const roosters = roostersIn(farm, coop.id);
  const father = roosters.length ? roosters[Math.floor(random(state) * roosters.length)] : null;
  const fertile = !!father && random(state) < data.balance.eggs.fertileChance;
  coop.nest.push({ laidAt: state.time.minute, fertile, candled: false, breed: hen.breed, sire: fertile ? father.breed : null, motherId: hen.id, fatherId: fertile ? father.id : null });
  farm.stats.eggsLaid += 1;
  recordStat(state, data, farm, 'eggsLaid');
  animalLaidEgg(state, data, farm, hen);
  events.push({ type: 'eggLaid', farmId: farm.id, henId: hen.id, coopId: coop.id, breed: hen.breed, fertile });
}

/** Wykluwa pisklęta. eggs: [{ fertile, breed, sire, motherId, fatherId }]. */
export function hatchEggs(state, data, farm, eggs, baseRate, coopId, followMotherId, events, source = 'broody') {
  const rate = Math.min(1, param(data, farm, 'hatchRate', baseRate));
  const born = [];
  // twardy limit (etap 5.1): pisklęta zajmują miejsca – wykluwa się tyle, ile mieści kurnik
  const coop = findCoop(farm, coopId);
  let room = coop ? coopLevelDef(data, coop).capacity - coopOccupancy(farm, coop.id) : 0;
  let noRoom = 0;
  for (const egg of eggs) {
    if (!egg.fertile || random(state) >= rate) continue;
    if (room <= 0) {
      noRoom += 1;
      continue;
    }
    room -= 1;
    const { breed, upgraded } = inheritBreed(state, data, farm, egg.breed ?? 'white', egg.sire ?? null);
    const chick = createAnimal(state, data, farm, coopId, { stage: 'chick', ageDays: 0, motherId: followMotherId, breed, origin: 'hatch' });
    const card = state.playerStats?.hens[chick.id];
    if (card) {
      card.motherId = egg.motherId ?? null;
      card.fatherId = egg.fatherId ?? null;
    }
    if (egg.motherId) animalOffspring(state, farm, egg.motherId);
    if (egg.fatherId) animalOffspring(state, farm, egg.fatherId);
    born.push(chick);
    const rank = rarityRank(data, breed);
    if (rank >= 1) {
      farm.stats.rareHatched += 1;
      recordStat(state, data, farm, 'rareHatched');
      addXp(data, farm, rank >= 3 ? 'legendaryHatched' : 'rareHatched', 1, events);
      events.push({ type: 'rareHatched', farmId: farm.id, chickId: chick.id, breed, rarity: rarityOf(data, breed), upgraded, coopId });
    }
  }
  if (noRoom) events.push({ type: 'youngNoRoom', farmId: farm.id, species: 'hen', lost: noRoom, coopId });
  recordStat(state, data, farm, 'hatches');
  recordStat(state, data, farm, 'hatchEggs', eggs.length);
  recordStat(state, data, farm, source === 'incubator' ? 'incubatorEggs' : 'broodyEggs', eggs.length);
  if (born.length) {
    farm.stats.chicksHatched += born.length;
    recordStat(state, data, farm, 'chicksHatched', born.length);
    recordStat(state, data, farm, source === 'incubator' ? 'incubatorChicks' : 'broodyChicks', born.length);
    addXp(data, farm, 'chickHatched', born.length, events);
    markFirst(data, farm, 'hatch', events);
  }
  return born;
}

/** Ile miejsc w kurniku zostało na przyszłe kury (pisklęta się liczą – kiedyś dorosną). */
export function nurseryRoom(data, farm, coop) {
  const hens = farm.animals.filter((a) => a.coopId === coop.id && a.sex === 'hen' && a.stage === 'adult').length;
  const chicks = farm.animals.filter((a) => a.coopId === coop.id && a.stage === 'chick').length;
  const eggs = farm.animals.filter((a) => a.coopId === coop.id && a.brood).reduce((s, a) => s + a.brood.eggs.length, 0);
  return coopLevelDef(data, coop).capacity - hens - chicks - eggs * 0.5;
}

/** Jajka do wylęgu z gniazda (najpierw prześwietlone zapłodnione, potem dowolne). */
export function takeEggsForBrooding(coop, max, { onlyFertileIfCandled = true } = {}) {
  const candled = coop.nest.filter((e) => e.candled);
  let pool;
  if (onlyFertileIfCandled && candled.length) pool = coop.nest.filter((e) => e.candled && e.fertile);
  else pool = coop.nest.filter((e) => !(e.candled && !e.fertile));
  // najpierw jajka najrzadszych ras
  pool = [...pool].sort((x, y) => (y.sire ? 1 : 0) - (x.sire ? 1 : 0));
  const taken = pool.slice(0, max);
  coop.nest = coop.nest.filter((e) => !taken.includes(e));
  return taken.map((e) => ({ fertile: e.fertile, breed: e.breed, sire: e.sire, motherId: e.motherId ?? null, fatherId: e.fatherId ?? null }));
}

export function maxBroodEggs(data, farm) {
  return Math.round(param(data, farm, 'broodEggs', data.balance.hens.maxBroodEggs));
}

export function startBrood(state, data, hen, eggs) {
  const minute = state.time.minute;
  hen.brood = {
    eggs,
    since: minute,
    hatchAt: eggs.length ? minute + data.balance.hatching.days * MPD(data) : 0,
    giveUpAt: minute + data.balance.hens.broodGiveUpDays * MPD(data),
  };
  hen.activity = 'brooding';
  hen.layAt = null;
}

// ---------------- o północy ----------------
export function farmMidnight(state, data, farm, ctx, events) {
  const b = data.balance.hens;
  const { season, minute } = ctx;
  for (const a of [...farm.animals]) {
    a.ageDays += 1;
    if (!a.fedToday) {
      a.hungryDays += 1;
      if (a.hungryDays === b.sadAfterHungryDays) events.push({ type: 'henSad', farmId: farm.id, henId: a.id });
    }
    a.fedToday = false;
    if (a.stage === 'chick' && a.ageDays >= param(data, farm, 'chickGrowDays', b.chickGrowDays)) {
      const { isNew } = growUpChick(state, data, farm, a);
      a.motherId = null;
      // młoda kura w przepełnionym kurniku przenosi się tam, gdzie jest miejsce
      const home = findCoop(farm, a.coopId);
      if (a.sex === 'hen' && home && coopOccupancy(farm, home.id) > coopLevelDef(data, home).capacity) {
        const free = farm.coops.find((c) => coopOccupancy(farm, c.id) < coopLevelDef(data, c).capacity);
        if (free) a.coopId = free.id;
      }
      updateAnimalCard(state, farm, a);
      addXp(data, farm, 'chickGrown', 1, events);
      events.push({ type: 'chickGrown', farmId: farm.id, animalId: a.id, sex: a.sex, name: a.name, breed: a.breed, newInBook: isNew });
    }
    if (a.brood && !a.brood.eggs.length && minute >= a.brood.giveUpAt) {
      a.brood = null;
      a.activity = 'sleeping';
    }
    if (a.stage === 'adult' && a.sex === 'hen' && !a.brood && a.activity !== 'roof') {
      const nestCoop = findCoop(farm, a.coopId);
      if (season.broodyChance > 0 && nestCoop.nest.length >= b.broodyMinNestEggs && nurseryRoom(data, farm, nestCoop) >= 2 && random(state) < season.broodyChance) {
        const eggs = takeEggsForBrooding(nestCoop, maxBroodEggs(data, farm), { onlyFertileIfCandled: false });
        startBrood(state, data, a, eggs);
        events.push({ type: 'henBroody', farmId: farm.id, henId: a.id, eggs: eggs.length });
        continue;
      }
      if (random(state) < layChance(state, data, farm, a, season)) scheduleLayTime(state, data, a, season);
      else a.layAt = null;
    } else a.layAt = null;
  }
  // czysty kurnik = trochę reputacji
  const care = data.balance.coopCare;
  if (farm.coops.length && farm.coops.every((c) => isCoopClean(data, c))) farm.reputation = Math.min(100, farm.reputation + care.cleanRepPerDay);
  if (farm.incubator.eggs.length) {
    const cost = data.balance.hatching.incubatorPowerPerDay;
    farm.cash = Math.round((farm.cash - cost) * 100) / 100;
    farm.stats.moneySpent = Math.round((farm.stats.moneySpent + cost) * 100) / 100;
    farm.stats.expense = farm.stats.expense ?? {};
    farm.stats.expense.power = Math.round(((farm.stats.expense.power ?? 0) + cost) * 100) / 100;
  }
}
