// Kury, koguty i pisklęta: jedzenie, znoszenie jajek (z wizytą w gnieździe), wysiadywanie,
// wylęg, dorastanie i starzenie. Wszystko co minutę gry albo o północy.
import { random, randomInt } from './rng.js';
import { param } from './params.js';
import { findCoop, coopLevelDef, createAnimal, growUpChick, scheduleLayTime, coopOccupancy } from './state.js';
import { addXp, markFirst } from './progression.js';

const MPD = (data) => data.balance.time.minutesPerDay;

export function isHenSad(animal, data) {
  return animal.hungryDays >= data.balance.hens.sadAfterHungryDays;
}

export function isCoopSick(coop, minute) {
  return coop.sickUntil > minute;
}

export function hasRooster(farm, coopId) {
  return farm.animals.some((a) => a.coopId === coopId && a.sex === 'rooster' && a.stage === 'adult');
}

/** Ile porcji paszy zjada zwierzę dziennie (pora roku, pisklę, umiejętność „Oszczędny”). */
export function dailyFeedNeed(data, farm, animal, season) {
  const b = data.balance.hens;
  const base = b.feedPortionsPerDay * season.feedFactor * (animal.stage === 'chick' ? b.chickFeedShare : 1);
  return Math.round(param(data, farm, 'feedUse', base) * 100) / 100;
}

/** Pojemność karmnika (umiejętność „Duży karmnik”). */
export function feederCapacity(data, farm, coop) {
  return Math.round(param(data, farm, 'feederCapacity', coopLevelDef(data, coop).feederCapacityPortions));
}

/** Spadek nieśności z wiekiem: 1 do ok. 2 lat, potem stopniowo do 0. */
export function ageLayFactor(data, animal) {
  const b = data.balance.hens;
  if (animal.ageDays <= b.layDeclineStartDays) return 1;
  if (animal.ageDays >= b.layStopDays) return 0;
  return 1 - (animal.ageDays - b.layDeclineStartDays) / (b.layStopDays - b.layDeclineStartDays);
}

export function isOld(data, animal) {
  return animal.stage === 'adult' && animal.ageDays >= data.balance.hens.oldAgeDays;
}

/** Szansa na jajko danego dnia dla kury (wszystkie mnożniki w jednym miejscu). */
export function layChance(state, data, farm, hen, season) {
  const coop = findCoop(farm, hen.coopId);
  if (!coop) return 0;
  const lvl = coopLevelDef(data, coop);
  let chance = data.balance.hens.eggChancePerDay * season.layFactor * ageLayFactor(data, hen);
  chance = param(data, farm, 'layRate', chance);
  if (coop.frostUntil > state.time.minute) chance *= data.events.defs.frost.params.layFactor;
  if (coopOccupancy(farm, coop.id) > lvl.capacity) chance *= data.balance.hens.overcrowdLayFactor;
  return Math.min(1, chance);
}

// ---------------- co minutę ----------------
export function farmMinute(state, data, farm, ctx, events) {
  const b = data.balance.hens;
  const { minute, mod, season, daytime } = ctx;
  for (const a of farm.animals) {
    const coop = findCoop(farm, a.coopId);
    if (!coop || a.activity === 'roof') continue;

    // pora snu / pobudki
    if (!a.brood) {
      if (!daytime && a.activity !== 'sleeping' && a.activity !== 'nesting') {
        a.activity = 'sleeping';
        a.layAt = null;
      } else if (daytime && a.activity === 'sleeping') {
        a.activity = 'out';
      }
    }

    // jedzenie: raz dziennie, w dzień (kwoka też je)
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

    // znoszenie: kura idzie do kurnika, siada w gnieździe, znosi jajko, wraca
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

    // wylęg pod kwoką
    if (a.brood?.hatchAt && minute >= a.brood.hatchAt) {
      const born = hatchEggs(state, data, farm, a.brood.eggs, data.balance.hatching.broodyRate, coop.id, a.id, events);
      events.push({ type: 'broodHatched', farmId: farm.id, henId: a.id, coopId: coop.id, chicks: born.length, eggs: a.brood.eggs.length });
      a.brood = null;
      a.activity = daytime ? 'out' : 'sleeping';
    }
  }

  // inkubator
  const inc = farm.incubator;
  if (inc.eggs.length && inc.hatchAt && minute >= inc.hatchAt) {
    const coop = farm.coops.reduce((best, c) => (coopOccupancy(farm, c.id) < coopOccupancy(farm, best.id) ? c : best), farm.coops[0]);
    const born = hatchEggs(state, data, farm, inc.eggs, data.balance.hatching.incubatorRate, coop.id, null, events);
    events.push({ type: 'incubatorHatched', farmId: farm.id, chicks: born.length, eggs: inc.eggs.length, coopId: coop.id });
    inc.eggs = [];
    inc.hatchAt = 0;
  }

  // psucie się niezebranych jajek
  const spoilAfter = data.balance.eggs.spoilAfterDays * MPD(data);
  for (const coop of farm.coops) {
    if (!coop.nest.length) continue;
    const before = coop.nest.length;
    coop.nest = coop.nest.filter((e) => minute - e.laidAt < spoilAfter);
    const spoiled = before - coop.nest.length;
    if (spoiled > 0) {
      farm.stats.eggsSpoiled += spoiled;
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
  const fertile = hasRooster(farm, coop.id) && random(state) < data.balance.eggs.fertileChance;
  coop.nest.push({ laidAt: state.time.minute, fertile, candled: false });
  farm.stats.eggsLaid += 1;
  events.push({ type: 'eggLaid', farmId: farm.id, henId: hen.id, coopId: coop.id });
}

/** Wykluwa pisklęta z listy jajek ({ fertile }). Zwraca listę piskląt. */
export function hatchEggs(state, data, farm, eggs, baseRate, coopId, motherId, events) {
  const rate = Math.min(1, param(data, farm, 'hatchRate', baseRate));
  const born = [];
  for (const egg of eggs) {
    if (egg.fertile && random(state) < rate) {
      born.push(createAnimal(state, data, farm, coopId, { stage: 'chick', ageDays: 0, motherId }));
    }
  }
  if (born.length) {
    farm.stats.chicksHatched += born.length;
    addXp(data, farm, 'chickHatched', born.length, events);
    markFirst(data, farm, 'hatch', events);
  }
  return born;
}

/** Kwoka bierze jajka z gniazda (najpierw prześwietlone zapłodnione, potem dowolne). */
export function takeEggsForBrooding(coop, max, { onlyFertileIfCandled = true } = {}) {
  const candled = coop.nest.filter((e) => e.candled);
  let pool;
  if (onlyFertileIfCandled && candled.length) pool = coop.nest.filter((e) => e.candled && e.fertile);
  else pool = coop.nest.filter((e) => !(e.candled && !e.fertile));
  const taken = pool.slice(0, max);
  coop.nest = coop.nest.filter((e) => !taken.includes(e));
  return taken.map((e) => ({ fertile: e.fertile }));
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
      growUpChick(state, data, farm, a);
      a.motherId = null;
      addXp(data, farm, 'chickGrown', 1, events);
      events.push({ type: 'chickGrown', farmId: farm.id, animalId: a.id, sex: a.sex, name: a.name });
    }
    // kwoka bez jajek po kilku dniach się poddaje
    if (a.brood && !a.brood.eggs.length && minute >= a.brood.giveUpAt) {
      a.brood = null;
      a.activity = 'sleeping';
    }
    if (a.stage === 'adult' && a.sex === 'hen' && !a.brood && a.activity !== 'roof') {
      // czy kura zostaje kwoką?
      const nestCoop = findCoop(farm, a.coopId);
      if (season.broodyChance > 0 && nestCoop.nest.length >= b.broodyMinNestEggs && random(state) < season.broodyChance) {
        const coop = nestCoop;
        const eggs = takeEggsForBrooding(coop, b.maxBroodEggs, { onlyFertileIfCandled: false });
        startBrood(state, data, a, eggs);
        events.push({ type: 'henBroody', farmId: farm.id, henId: a.id, eggs: eggs.length });
        continue;
      }
      if (random(state) < layChance(state, data, farm, a, season)) scheduleLayTime(state, data, a, season);
      else a.layAt = null;
    } else a.layAt = null;
  }
  // prąd do inkubatora
  if (farm.incubator.eggs.length) {
    const cost = data.balance.hatching.incubatorPowerPerDay;
    farm.cash = Math.round((farm.cash - cost) * 100) / 100;
    farm.stats.moneySpent = Math.round((farm.stats.moneySpent + cost) * 100) / 100;
  }
}

/** Losowa liczba z przedziału – pomocnik dla zdarzeń. */
export function randomBetween(state, a, b) {
  return randomInt(state, a, b);
}
