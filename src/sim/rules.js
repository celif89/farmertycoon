// Reguły „tykające” co minutę gry: jedzenie, znoszenie jajek, psucie się jajek, północ.
import { minuteOfDay, isDaytimeForHens, dayOf } from './time.js';
import { findCoop, rollDailyEgg } from './state.js';

/** Czy kura jest smutna (zbyt długo głodna). */
export function isHenSad(hen, data) {
  return hen.hungryDays >= data.balance.hens.sadAfterHungryDays;
}

/** Jeden krok symulacji = 1 minuta gry. Zwraca listę zdarzeń. */
export function stepMinute(state, data) {
  const events = [];
  state.time.minute += 1;
  const minute = state.time.minute;
  const mod = minuteOfDay(minute, data);

  if (mod === 0) midnight(state, data, events);

  const daytime = isDaytimeForHens(minute, data);
  const perDay = data.animals.hen.feedPortionsPerDay;

  for (const hen of state.hens) {
    const coop = findCoop(state, hen.coopId);
    if (!coop) continue;

    // Jedzenie: raz dziennie, w ciągu dnia, jeśli w karmniku jest pasza.
    if (daytime && !hen.fedToday && coop.feeder >= perDay) {
      coop.feeder -= perDay;
      hen.fedToday = true;
      const wasSad = isHenSad(hen, data);
      hen.hungryDays = 0;
      state.stats.feedUsedPortions += perDay;
      events.push({ type: 'henAte', henId: hen.id, coopId: coop.id, wasSad });
    }

    // Znoszenie jajka o wylosowanej godzinie – tylko przez nakarmioną kurę.
    if (hen.layAt !== null && mod === hen.layAt) {
      hen.layAt = null;
      if (hen.fedToday) {
        const cap = data.buildings[coop.type].nestCapacity;
        if (coop.nest.length < cap) {
          coop.nest.push(minute);
          state.stats.eggsLaid += 1;
          events.push({ type: 'eggLaid', henId: hen.id, coopId: coop.id });
        } else {
          state.stats.eggsSpoiled += 1;
          events.push({ type: 'eggsSpoiled', coopId: coop.id, count: 1, reason: 'nestFull' });
        }
      }
    }
  }

  // Psucie się niezebranych jajek.
  const spoilAfter = data.balance.eggs.spoilAfterDays * data.balance.time.minutesPerDay;
  for (const coop of state.coops) {
    const before = coop.nest.length;
    if (before === 0) continue;
    coop.nest = coop.nest.filter((laidAt) => minute - laidAt < spoilAfter);
    const spoiled = before - coop.nest.length;
    if (spoiled > 0) {
      state.stats.eggsSpoiled += spoiled;
      events.push({ type: 'eggsSpoiled', coopId: coop.id, count: spoiled, reason: 'old' });
    }
  }

  return events;
}

function midnight(state, data, events) {
  for (const hen of state.hens) {
    if (!hen.fedToday) {
      hen.hungryDays += 1;
      if (hen.hungryDays === data.balance.hens.sadAfterHungryDays) {
        events.push({ type: 'henSad', henId: hen.id });
      }
    }
    hen.fedToday = false;
    rollDailyEgg(state, data, hen);
  }
  events.push({ type: 'dayStarted', day: dayOf(state.time.minute, data) });
}
