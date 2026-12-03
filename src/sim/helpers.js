// Pomocnik ze wsi: zatrudniany od wyższego poziomu, ma dniówkę i umiejętność, która rośnie z czasem.
// Sam wykonuje zadania z listy (balance.json → helper.tasks) PRZEZ TE SAME POLECENIA co gracz.
// Zadania są ogólne – w etapie 4 dojdą obora i pola (nowe wpisy, ten sam mechanizm).
import { random, pick } from './rng.js';
import { dayOf } from './time.js';
import { feederCapacity } from './animals.js';

const ABSENT_REASONS = ['zaspał', 'poszedł na urodziny babci', 'pomaga ojcu przy sianie', 'złapał katar'];

export function helperCandidates(state, data) {
  const taken = new Set(state.farms.map((f) => f.helper?.name).filter(Boolean));
  return data.balance.helper.names.filter((n) => !taken.has(n));
}

export function helperWage(data, helper) {
  const h = data.balance.helper;
  return Math.round((h.wageBase + h.wagePerSkill * helper.skill) * 100) / 100;
}

export function createHelper(state, data, name) {
  const tasks = {};
  for (const t of data.balance.helper.tasks) tasks[t.id] = t.id !== 'buyFeed';
  return { name, skill: data.balance.helper.startSkill, tasks, hiredDay: dayOf(state.time.minute, data), absentToday: false, absentReason: '', daysWorked: 0 };
}

/** O północy: dniówka za wczoraj, nauka, czy jutro przyjdzie. pay(farm, amount). */
export function helperMidnight(state, data, farm, events, pay) {
  const h = farm.helper;
  if (!h) return;
  const cfg = data.balance.helper;
  if (!h.absentToday) {
    pay(farm, helperWage(data, h));
    h.daysWorked += 1;
    h.skill = Math.min(1, h.skill + cfg.skillPerDay);
  }
  const festival = state.events.festivalDay === dayOf(state.time.minute, data);
  const chance = festival ? cfg.festivalAbsent : cfg.absentBase * (1 - h.skill);
  h.absentToday = random(state) < chance;
  h.absentReason = festival ? 'poszedł na festyn' : pick(state, ABSENT_REASONS);
  if (h.absentToday) events.push({ type: 'helperAbsent', farmId: farm.id, name: h.name, reason: h.absentReason });
}

/** Polecenia pomocnika na bieżący obchód (godziny w balance.json → helper.rounds). */
export function helperRound(state, data, farm) {
  const h = farm.helper;
  if (!h || h.absentToday) return [];
  const cfg = data.balance.helper;
  const skip = () => random(state) < cfg.taskSkipBase * (1 - h.skill);
  const cmds = [];
  const fid = farm.id;
  const perBag = data.balance.feed.portionsPerBag;
  for (const c of farm.coops) {
    if (h.tasks.collectEggs && c.nest.length && !skip()) cmds.push({ type: 'collectEggs', farmId: fid, coopId: c.id, byHelper: true });
    if (h.tasks.water && c.water < 0.6 && !skip()) cmds.push({ type: 'refillWater', farmId: fid, coopId: c.id, byHelper: true });
    if (h.tasks.clean && c.dirt > 0.5 && !skip()) cmds.push({ type: 'cleanCoop', farmId: fid, coopId: c.id, byHelper: true });
    if (h.tasks.feed && feederCapacity(data, farm, c) - c.feeder >= perBag && !skip()) {
      if (farm.inventory.feed <= 0 && h.tasks.buyFeed) cmds.push({ type: 'buy', farmId: fid, item: 'feed', qty: 1, byHelper: true });
      cmds.push({ type: 'fillFeeder', farmId: fid, coopId: c.id, bags: 1, byHelper: true });
    }
  }
  return cmds;
}
