// Etap 4 w pętli symulacji: co dzieje się o północy i co minutę na polu, łące, w oborze i chlewiku.
// Wołane z src/sim/rules.js.
import { calendarOf } from '../time.js';
import { earn, roundMoney } from '../economy.js';
import { weatherMidnight, todayWeather, isRainy } from './weather.js';
import { bedsMidnight, meadowsMidnight, damageBeds, expectedYield, cropDef, isReady, findBed } from './fields.js';
import { livestockMidnight, spoilMilk } from './livestock.js';
import { storageMidnight, quickSalePrice } from './storage.js';
import { townMidnight, dairyTruck } from './town.js';
import { workMinute, enqueueTask, finishTask } from './work.js';
import { herdMinute } from './herd.js';
import { rabbitsMidnight } from '../branches/rabbits.js';
import { orchardMidnight } from '../branches/orchard.js';
import { apiaryMidnight, apiaryMinute } from '../branches/apiary.js';
import { slugsMidnight, scrapsMinute, standMinute } from '../branches/village.js';

/** Czy gospodarstwo ma ubezpieczenie upraw na bieżącą porę roku. */
export function isInsured(state, data, farm) {
  const cal = calendarOf(state.time.minute, data);
  return farm.insurance === `${cal.year}-${cal.seasonIndex}`;
}

/** Wartość zagonów (oczekiwany plon × cena szybkiej sprzedaży) – do wypłaty odszkodowania. */
function bedsValue(state, data, farm, beds) {
  let v = 0;
  for (const bed of beds) {
    if (!bed.crop) continue;
    const c = cropDef(data, bed.crop);
    const full = expectedYield(state, data, farm, { ...bed, growth: 1, damage: 0 });
    v += full * quickSalePrice(state, data, c.item);
  }
  return v;
}

/**
 * Szkoda pogodowa na polach (przymrozek, grad). Ubezpieczony gospodarz dostaje część strat.
 * Zwraca zdarzenie albo null.
 */
export function weatherDamage(state, data, farm, kind) {
  const B = data.crops.bed;
  const filters = {
    frost: (bed) => !cropDef(data, bed.crop).winterHardy && bed.growth < B.frostMaxGrowth,
    hail: (bed) => bed.growth >= B.hailMinGrowth,
  };
  const ranges = { frost: B.frostDamage, hail: B.hailDamage };
  const before = new Map((farm.beds ?? []).map((b) => [b.id, b.damage]));
  const res = damageBeds(state, data, farm, ranges[kind], filters[kind], kind === 'frost' ? 'frostDamage' : null);
  if (!res.beds.length) return null;
  let lostValue = 0;
  for (const id of res.beds) {
    const bed = findBed(farm, id);
    const share = bed.damage - (before.get(id) ?? 0);
    lostValue += share * bedsValue(state, data, farm, [{ ...bed }]);
  }
  let payout = 0;
  if (isInsured(state, data, farm) && data.weather.insurance.covers.includes(kind)) {
    payout = roundMoney(lostValue * data.weather.insurance.payout);
    if (payout > 0) earn(farm, payout, 'insurance');
  }
  return { type: 'weatherDamage', farmId: farm.id, kind, beds: res.beds, lost: res.lost, lostValue: roundMoney(lostValue), payout };
}

/** O północy (po kurach i pomocnikach). */
export function farmingMidnight(state, data, events) {
  const yesterday = state.weather.today;
  weatherMidnight(state, data, events);
  townMidnight(state, data);
  const rainy = isRainy(data, yesterday?.type);
  for (const farm of state.farms) {
    if (farm.bankrupt) continue;
    // susza: ubezpieczenie wypłaca za każdy suchy dzień na zagonach
    if (yesterday?.type === 'drought' && (farm.beds ?? []).some((b) => b.crop)) {
      if (isInsured(state, data, farm) && data.weather.insurance.covers.includes('drought')) {
        const dry = farm.beds.filter((b) => b.crop && b.moisture + data.weather.types.drought.moisture < data.crops.bed.dryThreshold);
        const payout = roundMoney(bedsValue(state, data, farm, dry) * data.crops.bed.dryDayLoss * data.weather.insurance.payout);
        if (payout > 0) {
          earn(farm, payout, 'insurance');
          events.push({ type: 'insurancePaid', farmId: farm.id, kind: 'drought', payout });
        }
      }
    }
    bedsMidnight(state, data, farm, yesterday, events);
    meadowsMidnight(state, data, farm);
    livestockMidnight(state, data, farm, events);
    // etap 5: króliki, sad, pasieka (po zagonach – kwitnienie), ślimaki po deszczu
    rabbitsMidnight(state, data, farm, events);
    orchardMidnight(state, data, farm, events);
    apiaryMidnight(state, data, farm, events, yesterday);
    slugsMidnight(state, data, farm, yesterday, events);
    storageMidnight(state, data, farm, { rainy });
  }
}

/** Co minutę: prace polowe, mleko, wóz ze zlewni, przymrozek i grad, wynajęty kombajn. */
export function farmingMinute(state, data, events, mod) {
  for (const farm of state.farms) {
    if (farm.bankrupt) continue;
    workMinute(state, data, farm, events);
    herdMinute(state, data, farm, events);
    scrapsMinute(state, data, farm, events);
    standMinute(state, data, farm, events);
    apiaryMinute(state, data, farm, events);
    if (mod % 60 === 0 && farm.milk?.length) {
      const lost = spoilMilk(state, data, farm);
      if (lost > 0) events.push({ type: 'milkSpoiled', farmId: farm.id, liters: lost });
    }
  }
  if (mod === Math.round(data.town.dairy.truckHour * 60)) dairyTruck(state, data, events);
  const w = todayWeather(state);
  if ((w.type === 'frost' && mod === 5 * 60) || (w.hail && mod === 15 * 60)) {
    const kind = w.type === 'frost' ? 'frost' : 'hail';
    for (const farm of state.farms) {
      if (farm.bankrupt || !farm.beds?.length) continue;
      const e = weatherDamage(state, data, farm, kind);
      if (e) events.push(e);
    }
  }
  if (mod === data.machines.combineRental.hour * 60) {
    const day = calendarOf(state.time.minute, data).day;
    for (const farm of state.farms) {
      const r = farm.machines?.combineRental;
      if (!r || r.day !== day) continue;
      farm.machines.combineRental = null;
      let done = 0;
      for (const id of r.beds) {
        const bed = findBed(farm, id);
        if (!bed || !isReady(bed)) continue;
        // jeśli zagon czekał w kolejce na żniwa ręczne – kombajn je przejmuje
        farm.work.queue = farm.work.queue.filter((t) => t.bedId !== id);
        const t = enqueueTask(state, data, farm, { action: 'harvest', method: 'machine', bedId: id, bed });
        finishTask(state, data, farm, t, null, events);
        done += 1;
      }
      events.push({ type: 'combineDone', farmId: farm.id, beds: done });
    }
  }
}
