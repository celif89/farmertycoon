// System zdarzeń losowych. Definicje (szanse, teksty, parametry) – src/data/events.json.
// Zdarzenie dotyczy jednego gospodarstwa (scope: farm) albo całej wsi (scope: village).
// Przebieg: o północy losujemy → (zapowiedź dzień wcześniej) → o ustalonej godzinie zdarzenie
// się dzieje → jeśli wymaga decyzji, trafia do state.events.active aż do wyboru albo wygaśnięcia.
import { random, randomInt, pick } from '../rng.js';
import { param, difficultyParam } from '../params.js';
import { calendarOf, dayOf, dayStartMinute } from '../time.js';
import { findFarm, playerFarm, removeAnimal } from '../state.js';
import { addXp, addXpRaw } from '../progression.js';
import { marketPrice } from '../market.js';
import { spend, earn, canSpend, roundMoney } from '../economy.js';
import { isCoopSick, isCoopDirty } from '../animals.js';
import { breedDef, rarityRank } from '../breeds.js';
import { recordStat, animalAward, recordBest } from '../stats.js';
import { damageBeds, cropDef } from '../farming/fields.js';
import { hasTool, hasTractor } from '../farming/machines.js';
import { takeItem } from '../farming/storage.js';
import { beastBreed, rarityRankOf } from '../farming/livestock.js';
import { beastAward } from '../farming/records.js';
import { branchRequirement, branchChance, fireBranch, branchMinute, expireBranch, resolveBranch } from './branches.js';

const MPD = (data) => data.balance.time.minutesPerDay;

/** Podstawia {klucze} w tekście. */
export function fillText(text, vars) {
  return text.replace(/\{(\w+)\}/g, (_, k) => (vars[k] ?? `{${k}}`));
}

function farmGen(farm) {
  return farm.ownerType === 'player' ? 'twojego gospodarstwa' : farm.name.replace('Gospodarstwo', 'gospodarstwa');
}

function log(state, data, entry) {
  state.events.log.push({ day: dayOf(state.time.minute, data), ...entry });
  while (state.events.log.length > 40) state.events.log.shift();
}

function alreadyPending(state, defId, farmId) {
  const same = (e) => e.defId === defId && (farmId === undefined || e.farmId === farmId);
  return state.events.scheduled.some(same) || state.events.active.some(same);
}

const hasCows = (farm) => (farm.livestock ?? []).some((a) => a.species === 'cow' && a.role === 'cow');
const grainReady = (data, farm) => (farm.beds ?? []).filter((b) => b.crop && cropDef(data, b.crop).grain && b.growth >= 0.9);
const droughtBeds = (state, farm) => (farm.beds ?? []).filter((b) => b.crop && b.growth < 1 && b.moisture < 0.35);

/** Warunki zdarzeń etapu 4 (events.json → requires). */
function requirementMet(state, data, def, farm) {
  switch (def.requires) {
    case undefined: return true;
    case 'cows': return hasCows(farm);
    case 'anyCows': return state.farms.some((f) => !f.bankrupt && hasCows(f));
    case 'rootCrops': return (farm.beds ?? []).some((b) => b.crop && def.params.crops.includes(b.crop) && b.growth >= 0.3);
    case 'drought': return state.weather?.today?.type === 'drought' && droughtBeds(state, farm).length > 0;
    case 'harvestTractor': return hasTractor(farm) && !farm.machines.tractor.broken && grainReady(data, farm).length > 0;
    default: return branchRequirement(state, data, def, farm) ?? false;
  }
}

/** Szansa zdarzenia dla gospodarstwa (z umiejętnościami, ulepszeniami i poziomem trudności). */
function farmChance(state, data, def, defId, farm) {
  let c = def.chance * difficultyParam(state, 'eventFrequency');
  if (!requirementMet(state, data, def, farm)) return 0;
  if (defId === 'boars' && hasTool(farm, 'electricFence')) c *= def.params.fenceFactor;
  if (defId === 'flies') {
    if ((farm.buildings ?? []).some((b) => b.type === 'cowshed' && b.dirt > 0.5)) c *= def.params.dirtyFactor;
    if (hasTool(farm, 'ventilation')) c *= def.params.ventilationFactor;
    if (farm.fliesUntil > state.time.minute) c = 0;
  }
  if (defId === 'drought') c = def.chance; // susza to pogoda – poziom trudności jej nie zmienia
  if (defId === 'fox') {
    c = param(data, farm, 'foxChance', c);
    if (farm.upgrades.fenceUpgrade) c *= def.params.fenceFactor;
    if (!farm.animals.some((a) => a.stage === 'adult')) c = 0;
  }
  if (defId === 'disease') {
    c = param(data, farm, 'diseaseChance', c);
    // zaniedbane (głodne) stado i brudny kurnik chorują częściej, rasy odporne – rzadziej
    if (farm.animals.some((a) => a.hungryDays > 0)) c *= data.events.defs.disease.params.hungryFactor;
    if (farm.coops.some((co) => isCoopDirty(data, co))) c *= data.balance.coopCare.dirtyDiseaseFactor;
    const adults = farm.animals.filter((a) => a.stage === 'adult');
    if (adults.length) c /= adults.reduce((sum, a) => sum + breedDef(data, a.breed).health, 0) / adults.length;
    if (farm.vaccinatedUntil > state.time.minute || farm.coops.some((co) => isCoopSick(co, state.time.minute))) c = 0;
  }
  if (defId === 'roofHen' && (alreadyPending(state, 'roofHen') || !farm.animals.some((a) => a.stage === 'adult' && a.sex === 'hen'))) c = 0;
  if ((defId === 'kidsVisit' || defId === 'doubleYolk') && !farm.animals.some((a) => a.stage === 'adult' && a.sex === 'hen')) c = 0;
  return branchChance(state, data, defId, farm, c);
}

function schedule(state, data, defId, farmId, { forewarn, fireAt, extra = {} }, events) {
  const def = data.events.defs[defId];
  const item = { id: `ev${state.events.nextEventId++}`, defId, farmId, fireAt, forewarned: false, ...extra };
  state.events.scheduled.push(item);
  if (def.festival) state.events.festivalDay = dayOf(fireAt, data);
  const fw = def.forewarn === 'always' || (def.forewarn && forewarn && random(state) < difficultyParam(state, 'forewarnChance'));
  if (fw && def.texts.forewarn) {
    item.forewarned = true;
    const farm = farmId ? findFarm(state, farmId) : null;
    const text = fillText(def.texts.forewarn, { owner: pick(state, ['Sołtys', 'Pan Mietek', 'Babcia Jadzia', 'Listonosz']), farmGen: farm ? farmGen(farm) : 'wsi' });
    state.events.rumors = [...(state.events.rumors ?? []), { text, untilDay: dayOf(fireAt, data) }];
    events.push({ type: 'eventForewarned', defId, farmId, title: def.title, icon: def.icon, text, eventId: item.id });
  }
  return item;
}

/** O północy: losowanie nowych zdarzeń i rozprzestrzenianie choroby. */
export function eventsMidnight(state, data, events) {
  const cal = calendarOf(state.time.minute, data);
  const today = cal.day;
  state.events.rumors = (state.events.rumors ?? []).filter((r) => r.untilDay >= today);
  if (state.events.festivalDay && state.events.festivalDay < today) state.events.festivalDay = 0;
  for (const [defId, def] of Object.entries(data.events.defs)) {
    if (today < (def.minDay ?? 0)) continue;
    const fireDay = def.forewarn ? today + 1 : today;
    // pora roku liczy się w dniu, w którym zdarzenie NASTĄPI (zapowiedź może być jeszcze w poprzedniej porze)
    const fireSeason = calendarOf(dayStartMinute(fireDay, data), data).season.id;
    if (def.seasons && !def.seasons.includes(fireSeason)) continue;
    const fireAt = dayStartMinute(fireDay, data) + Math.round(def.hour * 60);
    // święta (dożynki) – zawsze w swoim dniu kalendarza
    if (def.holiday) {
      if (!(def.chance > 0)) continue; // wyłączone (np. w testach)
      const fireCal = calendarOf(dayStartMinute(fireDay, data), data);
      if (fireCal.holiday?.id === def.holiday && !alreadyPending(state, defId)) schedule(state, data, defId, null, { forewarn: true, fireAt }, events);
      continue;
    }
    if (def.scope === 'village') {
      if (!requirementMet(state, data, def, null)) continue;
      if (alreadyPending(state, defId)) continue;
      if (random(state) < def.chance * difficultyParam(state, 'eventFrequency')) schedule(state, data, defId, null, { forewarn: true, fireAt }, events);
    } else {
      for (const farm of state.farms) {
        if (farm.bankrupt || alreadyPending(state, defId, farm.id)) continue;
        if (random(state) < farmChance(state, data, def, defId, farm)) schedule(state, data, defId, farm.id, { forewarn: true, fireAt }, events);
      }
    }
  }
  // choroba przenosi się na inne gospodarstwa
  const spread = data.events.defs.disease.params.spreadChance;
  const sickFarms = state.farms.filter((f) => f.coops.some((c) => isCoopSick(c, state.time.minute)));
  if (sickFarms.length) {
    for (const farm of state.farms) {
      if (sickFarms.includes(farm) || farm.bankrupt || alreadyPending(state, 'disease', farm.id)) continue;
      if (farm.vaccinatedUntil > state.time.minute) continue;
      if (random(state) < param(data, farm, 'diseaseChance', spread)) {
        schedule(state, data, 'disease', farm.id, { forewarn: false, fireAt: dayStartMinute(today, data) + 8 * 60, extra: { spread: true } }, events);
      }
    }
  }
}

/** Co minutę: odpalanie zaplanowanych zdarzeń, wygasanie, decyzje botów. */
export function eventsMinute(state, data, events, aiDecide) {
  const now = state.time.minute;
  const due = state.events.scheduled.filter((e) => e.fireAt <= now);
  if (due.length) {
    state.events.scheduled = state.events.scheduled.filter((e) => e.fireAt > now);
    const season = calendarOf(now, data).season.id;
    for (const item of due) {
      const def = data.events.defs[item.defId];
      // zabezpieczenie: nigdy nie odpalamy zdarzenia poza jego porą roku
      if (def?.seasons && !def.seasons.includes(season)) continue;
      fire(state, data, item, events, aiDecide);
    }
  }
  for (const act of [...state.events.active]) {
    if (act.defId === 'festival' && !act.contestDone && now >= act.contestAt) runContest(state, data, act, events);
    if (act.defId === 'dozynki' && !act.contestDone && now >= act.contestAt) runHarvestContests(state, data, act, events);
    branchMinute(state, data, act, events, log);
    if (!state.events.active.includes(act)) continue;
    if (act.defId === 'roofHen' && !act.aiChecked && now >= act.aiRescueAt) {
      act.aiChecked = true;
      const farm = findFarm(state, act.farmId);
      if (farm?.ownerType === 'ai') {
        const profile = data.ai.profiles[farm.profile];
        if (random(state) < (profile?.roofRescueChance ?? 0.5)) resolveEvent(state, data, farm, act.id, 'rescue', events);
      }
    }
    if (act.expiresAt && now >= act.expiresAt && state.events.active.includes(act)) expire(state, data, act, events);
  }
}

/** Natychmiastowe wywołanie zdarzenia (panel testowy F9). */
export function forceEvent(state, data, defId, farmId = null, events = []) {
  const def = data.events.defs[defId];
  const fid = def.scope === 'village' ? null : farmId ?? playerFarm(state).id;
  const item = { id: `ev${state.events.nextEventId++}`, defId, farmId: fid, fireAt: state.time.minute, forewarned: false };
  if (def.festival) state.events.festivalDay = dayOf(state.time.minute, data);
  fire(state, data, item, events, null);
  return events;
}

function emitHappened(state, data, item, farm, text, extra = {}) {
  const def = data.events.defs[item.defId];
  log(state, data, { defId: item.defId, farmId: farm?.id ?? null, text });
  return { type: 'eventHappened', defId: item.defId, eventId: item.id, farmId: farm?.id ?? null, title: def.title, icon: def.icon, text, ...extra };
}

function fire(state, data, item, events, aiDecide) {
  const def = data.events.defs[item.defId];
  const farm = item.farmId ? findFarm(state, item.farmId) : null;
  const sev = difficultyParam(state, 'eventSeverity');
  const now = state.time.minute;
  if (farm?.bankrupt) return;
  switch (item.defId) {
    case 'fox': {
      const candidates = farm.animals.filter((a) => a.stage === 'adult' && a.activity !== 'roof');
      let count = Math.max(1, Math.round(randomInt(state, def.params.minKill, def.params.maxKill) * sev));
      if (farm.upgrades.fenceUpgrade && random(state) < 0.5) count = 0;
      const victims = [];
      for (let i = 0; i < count && candidates.length; i++) {
        const v = candidates.splice(Math.floor(random(state) * candidates.length), 1)[0];
        victims.push(v);
      }
      for (const v of victims) removeAnimal(state, data, farm, v, 'fox');
      farm.stats.hensLost += victims.length;
      recordStat(state, data, farm, 'foxes');
      recordStat(state, data, farm, 'villageActivity');
      const names = victims.map((v) => v.name).join(' i ');
      const text = victims.length === 0 ? def.texts.noVictims : farm.ownerType === 'player' ? fillText(def.texts.happened, { names }) : fillText(def.texts.happenedAi, { farmAcc: farm.name.replace('Gospodarstwo', 'gospodarstwo'), count: victims.length === 1 ? '1 kurę' : `${victims.length} kury` });
      events.push(emitHappened(state, data, item, farm, text, { victims: victims.map((v) => v.id), coopId: victims[0]?.coopId ?? farm.coops[0]?.id }));
      break;
    }
    case 'disease': {
      const coops = farm.coops.filter((c) => farm.animals.some((a) => a.coopId === c.id));
      if (!coops.length) return;
      const coop = coops[Math.floor(random(state) * coops.length)];
      coop.sickUntil = now + Math.round(def.params.days * sev * MPD(data));
      recordStat(state, data, farm, 'diseases');
      recordStat(state, data, farm, 'villageActivity');
      const text = farm.ownerType === 'player' ? def.texts.happened : fillText(def.texts.happenedAi, { farmGen: farmGen(farm) });
      const act = { id: item.id, defId: 'disease', farmId: farm.id, coopId: coop.id, expiresAt: coop.sickUntil, choices: ['vet', 'wait'] };
      state.events.active.push(act);
      events.push(emitHappened(state, data, item, farm, text, { coopId: coop.id, choices: act.choices, vetPrice: data.balance.shop.vetPrice }));
      if (farm.ownerType === 'ai') resolveEvent(state, data, farm, act.id, aiDecide?.(farm, act) ?? 'wait', events);
      break;
    }
    case 'roofHen': {
      const hens = farm.animals.filter((a) => a.stage === 'adult' && a.sex === 'hen' && !a.brood && a.activity !== 'nesting');
      if (!hens.length) return;
      const hen = hens[Math.floor(random(state) * hens.length)];
      hen.activity = 'roof';
      hen.layAt = null;
      const dayStart = dayStartMinute(dayOf(now, data), data);
      const act = { id: item.id, defId: 'roofHen', farmId: farm.id, henId: hen.id, expiresAt: Math.max(now + 120, dayStart + def.expiresHour * 60), aiRescueAt: dayStart + def.params.aiRescueHour * 60, choices: ['rescue'] };
      state.events.active.push(act);
      const text = fillText(farm.ownerType === 'player' ? def.texts.happened : def.texts.happenedAi, { name: hen.name, farmGen: farmGen(farm) });
      events.push(emitHappened(state, data, item, farm, text, { henId: hen.id }));
      break;
    }
    case 'wholesaler': {
      const qty = Math.round(randomInt(state, def.params.minQty, def.params.maxQty) / 5) * 5;
      const price = roundMoney(marketPrice(state, data, 'egg') * def.params.priceFactor);
      const act = { id: item.id, defId: 'wholesaler', farmId: farm.id, qty, price, expiresAt: now + def.expiresHours * 60, choices: ['accept', 'reject'] };
      state.events.active.push(act);
      const text = fillText(def.texts.happened, { qty, price: `${price.toFixed(2).replace('.', ',')} zł` });
      events.push(emitHappened(state, data, item, farm, text, { qty, price, choices: act.choices }));
      if (farm.ownerType === 'ai') resolveEvent(state, data, farm, act.id, farm.inventory.egg >= qty ? 'accept' : 'reject', events);
      break;
    }
    case 'festival': {
      const dayStart = dayStartMinute(dayOf(now, data), data);
      state.events.festivalDay = dayOf(now, data);
      const act = { id: item.id, defId: 'festival', farmId: null, entrants: [], contestAt: dayStart + def.params.contestHour * 60, expiresAt: dayStart + def.params.contestHour * 60 + 1, choices: ['enter', 'skip'] };
      for (const f of state.farms) {
        if (f.ownerType === 'ai' && !f.bankrupt && data.ai.profiles[f.profile]?.contest) act.entrants.push(f.id);
      }
      state.events.active.push(act);
      events.push(emitHappened(state, data, item, null, def.texts.happened, { choices: act.choices }));
      break;
    }
    case 'frost': {
      for (const f of state.farms) {
        let hit = false;
        for (const c of f.coops) {
          if (c.insulated) continue;
          c.frostUntil = now + Math.round(def.params.days * sev * MPD(data));
          hit = true;
        }
        if (f.ownerType === 'player') events.push(emitHappened(state, data, item, f, hit ? def.texts.happened : def.texts.insulated));
      }
      break;
    }
    case 'collector': {
      const dayStart = dayStartMinute(dayOf(now, data), data);
      const cfg = data.balance.collector;
      const pool = cfg.sells.filter((o) => o.chance === undefined || random(state) < o.chance);
      const offers = [];
      for (let i = 0; i < cfg.offersPerVisit && pool.length; i++) {
        const o = pool.splice(Math.floor(random(state) * pool.length), 1)[0];
        offers.push({ id: `of${i}`, breed: o.breed, sex: o.sex, price: o.price, sold: false });
      }
      const act = { id: item.id, defId: 'collector', farmId: null, offers, expiresAt: dayStart + cfg.closeHour * 60, choices: [] };
      state.events.active.push(act);
      events.push(emitHappened(state, data, item, null, def.texts.happened, { offers }));
      break;
    }
    case 'catThief': {
      const coop = farm.coops.find((c) => c.nest.length > 0);
      if (!coop) return;
      const n = Math.min(coop.nest.length, randomInt(state, def.params.min, def.params.max));
      coop.nest.splice(0, n);
      recordStat(state, data, farm, 'eggsStolen', n);
      events.push(emitHappened(state, data, item, farm, fillText(def.texts.happened, { count: n === 1 ? '1 jajko' : `${n} jajka` }), { minor: true, coopId: coop.id }));
      break;
    }
    case 'kidsVisit': {
      const hen = pick(state, farm.animals.filter((a) => a.stage === 'adult' && a.sex === 'hen'));
      farm.reputation = Math.min(100, farm.reputation + def.params.rep);
      addXpRaw(data, farm, def.params.xp, 'kidsVisit', events);
      recordStat(state, data, farm, 'villageActivity');
      events.push(emitHappened(state, data, item, farm, fillText(def.texts.happened, { name: hen?.name ?? 'Kura' }), { minor: true }));
      break;
    }
    case 'doubleYolk': {
      const hen = pick(state, farm.animals.filter((a) => a.stage === 'adult' && a.sex === 'hen'));
      const coop = farm.coops.find((c) => c.id === hen?.coopId);
      if (!hen || !coop) return;
      coop.nest.push({ laidAt: now, fertile: false, candled: false, breed: hen.breed, sire: null, motherId: hen.id, fatherId: null });
      addXpRaw(data, farm, def.params.xp, 'doubleYolk', events);
      events.push(emitHappened(state, data, item, farm, fillText(def.texts.happened, { name: hen.name }), { minor: true, coopId: coop.id }));
      break;
    }
    case 'cowEscape': {
      const cows = (farm.livestock ?? []).filter((a) => a.species === 'cow' && a.role === 'cow');
      if (!cows.length) return;
      const cow = pick(state, cows);
      const fine = Math.round(def.params.fine * sev);
      const act = { id: item.id, defId: 'cowEscape', farmId: farm.id, animalId: cow.id, fine, expiresAt: now + def.expiresHours * 60, choices: ['pay', 'crop', 'ignore'] };
      state.events.active.push(act);
      const text = fillText(farm.ownerType === 'player' ? def.texts.happened : def.texts.happenedAi, { name: cow.name, fine: `${fine} zł`, farmGen: farmGen(farm) });
      events.push(emitHappened(state, data, item, farm, text, { animalId: cow.id, choices: act.choices, fine }));
      if (farm.ownerType === 'ai') resolveEvent(state, data, farm, act.id, farm.cash > fine * 3 ? 'pay' : (farm.inventory.cabbage ?? 0) >= def.params.cropQty || (farm.inventory.potato ?? 0) >= def.params.altQty ? 'crop' : 'ignore', events);
      break;
    }
    case 'boars': {
      if (hasTool(farm, 'electricFence') && random(state) < 0.7) {
        events.push(emitHappened(state, data, item, farm, def.texts.fence, { minor: true }));
        break;
      }
      const res = damageBeds(state, data, farm, data.crops.bed.boarDamage.map((x) => x * sev), (b) => def.params.crops.includes(b.crop) && b.growth >= 0.3);
      if (!res.beds.length) return;
      recordStat(state, data, farm, 'villageActivity');
      const count = res.beds.length === 1 ? 'jeden zagon' : `${res.beds.length} zagony`;
      const text = fillText(farm.ownerType === 'player' ? def.texts.happened : def.texts.happenedAi, { count, farmGen: farmGen(farm) });
      events.push(emitHappened(state, data, item, farm, text, { beds: res.beds, lost: res.lost }));
      break;
    }
    case 'drought': {
      const beds = droughtBeds(state, farm);
      if (!beds.length) return;
      const price = roundMoney(beds.length * data.weather.waterTanker.costPerBed);
      const act = { id: item.id, defId: 'drought', farmId: farm.id, price, beds: beds.map((b) => b.id), expiresAt: now + def.expiresHours * 60, choices: ['tanker', 'wait'] };
      state.events.active.push(act);
      const text = fillText(def.texts.happened, { price: `${price} zł`, beds: beds.length === 1 ? 'jednego zagonu' : `${beds.length} zagonów` });
      events.push(emitHappened(state, data, item, farm, text, { choices: act.choices, price }));
      if (farm.ownerType === 'ai') resolveEvent(state, data, farm, act.id, farm.cash > price * 4 ? 'tanker' : 'wait', events);
      break;
    }
    case 'harvestBreakdown': {
      const t = farm.machines?.tractor;
      if (!t || t.broken) return;
      t.broken = true;
      t.brokenUntil = Number.MAX_SAFE_INTEGER;
      for (const task of farm.work.queue) if (task.method === 'machine' && task.status === 'running') { task.status = 'queued'; task.worker = null; }
      const R = data.machines.repair;
      const act = { id: item.id, defId: 'harvestBreakdown', farmId: farm.id, expiresAt: now + def.expiresHours * 60, choices: ['mechanic', 'slow', 'combine'] };
      state.events.active.push(act);
      const text = fillText(def.texts.happened, { fast: `${R.fast.price} zł`, slow: `${R.slow.price} zł` });
      events.push(emitHappened(state, data, item, farm, text, { choices: act.choices }));
      events.push({ type: 'tractorBroken', farmId: farm.id, action: 'harvest' });
      if (farm.ownerType === 'ai') resolveEvent(state, data, farm, act.id, farm.cash > R.fast.price * 3 ? 'mechanic' : 'slow', events);
      break;
    }
    case 'dozynki': {
      const dayStart = dayStartMinute(dayOf(now, data), data);
      state.events.festivalDay = dayOf(now, data);
      const act = { id: item.id, defId: 'dozynki', farmId: null, entrants: [], contestAt: dayStart + def.params.contestHour * 60, expiresAt: dayStart + def.params.contestHour * 60 + 1, choices: ['enter', 'skip'] };
      for (const f of state.farms) if (f.ownerType === 'ai' && !f.bankrupt) act.entrants.push(f.id);
      // wieniec dożynkowy: każdy, kto ma pole, dostaje odrobinę reputacji
      for (const f of state.farms) if (!f.bankrupt && (f.beds ?? []).length) f.reputation = Math.min(100, f.reputation + def.params.wreathRep);
      state.events.active.push(act);
      events.push(emitHappened(state, data, item, null, def.texts.happened, { choices: act.choices }));
      break;
    }
    case 'dairyBonus': {
      state.town.dairyBonusUntil = now + def.params.days * MPD(data);
      events.push(emitHappened(state, data, item, null, def.texts.happened, { minor: true }));
      break;
    }
    case 'flies': {
      farm.fliesUntil = now + Math.round(def.params.days * sev * MPD(data));
      const act = { id: item.id, defId: 'flies', farmId: farm.id, expiresAt: now + def.expiresHours * 60, choices: ['spray', 'wait'] };
      state.events.active.push(act);
      events.push(emitHappened(state, data, item, farm, fillText(def.texts.happened, { price: `${def.params.sprayPrice} zł` }), { choices: act.choices }));
      if (farm.ownerType === 'ai') resolveEvent(state, data, farm, act.id, farm.cash > 200 ? 'spray' : 'wait', events);
      break;
    }
    case 'fairAnnounce': {
      state.market.fair = { day: dayOf(now, data) + def.params.inDays, factor: def.params.demandFactor };
      events.push(emitHappened(state, data, item, null, def.texts.happened, { minor: true }));
      break;
    }
    default:
      fireBranch(state, data, item, events, { emit: emitHappened, resolve: resolveEvent, sev, farmGen });
  }
}

function runContest(state, data, act, events) {
  act.contestDone = true;
  const def = data.events.defs.festival;
  let best = null;
  for (const fid of act.entrants) {
    const f = findFarm(state, fid);
    const hens = f?.animals.filter((a) => a.stage === 'adult' && a.sex === 'hen') ?? [];
    if (!hens.length) continue;
    const healthy = f.coops.every((c) => !isCoopSick(c, state.time.minute)) ? 10 : 0;
    // na konkurs idzie najpiękniejsza kura gospodarstwa (rzadkie rasy mają przewagę)
    const hen = [...hens].sort((x, y) => (breedDef(data, y.breed).contestBonus ?? rarityRank(data, y.breed) * 8) - (breedDef(data, x.breed).contestBonus ?? rarityRank(data, x.breed) * 8))[0];
    const beauty = breedDef(data, hen.breed).contestBonus ?? rarityRank(data, hen.breed) * 8;
    const score = f.reputation + Math.min(30, hens.length * 1.5) + healthy + beauty + random(state) * 35;
    addXp(data, f, 'contestEntry', 1, events);
    if (!best || score > best.score) best = { f, score, hen };
  }
  if (!best) return;
  best.f.stats.henWins = (best.f.stats.henWins ?? 0) + 1;
  earn(best.f, def.params.prize, 'prizes');
  best.f.reputation = Math.min(100, best.f.reputation + def.params.rep);
  recordStat(state, data, best.f, 'contestsWon');
  recordStat(state, data, best.f, 'villageActivity');
  animalAward(state, data, best.f, best.hen.id, 'Najpiękniejsza kura festynu 🏆');
  addXp(data, best.f, 'contestWin', 1, events);
  const vars = { name: best.hen.name, farm: best.f.ownerType === 'player' ? 'twojego' : best.f.name.replace('Gospodarstwo ', ''), prize: `${def.params.prize} zł` };
  const player = playerFarm(state);
  const entered = act.entrants.includes(player.id);
  const text = fillText(best.f.id === player.id ? def.texts.won : def.texts.lost, vars);
  log(state, data, { defId: 'festival', farmId: best.f.id, text });
  events.push({ type: 'contestResult', winnerFarmId: best.f.id, henName: best.hen.name, text, playerEntered: entered, title: 'Konkurs na najładniejszą kurę', icon: '🏆' });
}

/** Konkursy dożynkowe: największa dynia (waga) i najpiękniejsza krowa (rasa, mleko, reputacja, los). */
function runHarvestContests(state, data, act, events) {
  act.contestDone = true;
  const def = data.events.defs.dozynki;
  const player = playerFarm(state);
  const farmName = (f) => (f.ownerType === 'player' ? 'twojego' : f.name.replace('Gospodarstwo ', ''));
  let pump = null;
  let cow = null;
  for (const fid of act.entrants) {
    const f = findFarm(state, fid);
    if (!f || f.bankrupt) continue;
    const kg = f.pumpkins?.[0] ?? 0;
    if (kg > 0 && (!pump || kg > pump.kg)) pump = { f, kg };
    const cows = (f.livestock ?? []).filter((a) => a.species === 'cow' && a.role === 'cow');
    for (const a of cows) {
      const b = beastBreed(data, a.breed);
      const score = rarityRankOf(data, a.breed) * 15 + (b.contestBonus ?? 0) + (a.lactation ?? 0.5) * 20 + f.reputation * 0.3 + random(state) * 25;
      if (!cow || score > cow.score) cow = { f, a, score };
    }
    addXp(data, f, 'contestEntry', 1, events);
  }
  const results = [];
  if (pump) {
    earn(pump.f, def.params.pumpkinPrize, 'prizes');
    pump.f.reputation = Math.min(100, pump.f.reputation + def.params.rep);
    pump.f.stats.pumpkinWins = (pump.f.stats.pumpkinWins ?? 0) + 1;
    recordStat(state, data, pump.f, 'contestsWon');
    recordBest(state, data, pump.f, 'contestPumpkin', pump.kg, 'dożynki');
    addXp(data, pump.f, 'contestWinPumpkin', 1, events);
    results.push(fillText(def.texts.pumpkinWon, { kg: pump.kg.toFixed(1).replace('.', ','), farm: farmName(pump.f), prize: `${def.params.pumpkinPrize} zł` }));
  }
  if (cow) {
    earn(cow.f, def.params.cowPrize, 'prizes');
    cow.f.reputation = Math.min(100, cow.f.reputation + def.params.rep);
    cow.f.stats.cowWins = (cow.f.stats.cowWins ?? 0) + 1;
    recordStat(state, data, cow.f, 'contestsWon');
    beastAward(state, data, cow.f, cow.a.id, 'Najpiękniejsza krowa dożynek 🏆');
    addXp(data, cow.f, 'contestWin', 1, events);
    results.push(fillText(def.texts.cowWon, { name: cow.a.name, farm: farmName(cow.f), prize: `${def.params.cowPrize} zł` }));
  }
  if (!results.length) return;
  const text = results.join(' ');
  log(state, data, { defId: 'dozynki', farmId: null, text });
  events.push({
    type: 'contestResult', title: 'Konkursy dożynkowe', icon: '🌾', text, playerEntered: act.entrants.includes(player.id),
    winnerFarmId: pump?.f.id ?? cow?.f.id, pumpkinWinner: pump?.f.id ?? null, cowWinner: cow?.f.id ?? null,
  });
}

function removeActive(state, act) {
  state.events.active = state.events.active.filter((a) => a !== act);
}

function expire(state, data, act, events) {
  const def = data.events.defs[act.defId];
  const farm = act.farmId ? findFarm(state, act.farmId) : null;
  removeActive(state, act);
  if (act.defId === 'roofHen') {
    const hen = farm?.animals.find((a) => a.id === act.henId);
    if (hen) hen.activity = 'sleeping';
    events.push({ type: 'eventExpired', defId: act.defId, eventId: act.id, farmId: act.farmId, text: fillText(def.texts.expired, { name: hen?.name ?? 'Kura' }) });
  } else if (act.defId === 'cowEscape') {
    if (farm) farm.reputation = Math.max(0, farm.reputation + def.params.rep);
    events.push({ type: 'eventExpired', defId: act.defId, eventId: act.id, farmId: act.farmId, text: def.texts.expired });
  } else if (['drought', 'flies', 'harvestBreakdown'].includes(act.defId)) {
    const t = farm?.machines?.tractor;
    if (act.defId === 'harvestBreakdown' && t?.broken) {
      // bez decyzji – mechanik przyjedzie „po taniości”, ale i tak trzeba zapłacić
      const r = data.machines.repair.slow;
      spend(farm, r.price, 'machines');
      t.broken = false;
      t.brokenUntil = state.time.minute + r.hours * 60;
      for (const task of farm.work.queue) if (task.blocked === 'broken') task.blocked = null;
      events.push({ type: 'eventExpired', defId: act.defId, eventId: act.id, farmId: act.farmId, text: def.texts.slow });
    }
  } else if (act.defId === 'wholesaler') {
    events.push({ type: 'eventExpired', defId: act.defId, eventId: act.id, farmId: act.farmId, text: def.texts.expired });
  } else expireBranch(state, data, act, events, farm);
}

/**
 * Decyzja w zdarzeniu (gracz przez polecenie eventChoice, bot – automatycznie).
 * Zwraca { ok, error? } i dopisuje zdarzenia do `events`.
 */
export function resolveEvent(state, data, farm, eventId, choice, events) {
  const act = state.events.active.find((a) => a.id === eventId);
  if (!act) return { ok: false, error: 'unknownEvent' };
  if (act.farmId && act.farmId !== farm.id) return { ok: false, error: 'notYourEvent' };
  if (!act.choices.includes(choice)) return { ok: false, error: 'badChoice' };
  const def = data.events.defs[act.defId];
  let text = '';
  switch (act.defId) {
    case 'disease': {
      if (choice === 'vet') {
        const price = data.balance.shop.vetPrice;
        if (!canSpend(data, farm, price)) return { ok: false, error: 'notEnoughCash' };
        spend(farm, price, 'vet');
        const coop = farm.coops.find((c) => c.id === act.coopId);
        if (coop) coop.sickUntil = Math.min(coop.sickUntil, state.time.minute + Math.round(def.params.vetDays * MPD(data)));
        text = def.texts.vet;
      } else text = def.texts.wait;
      addXp(data, farm, 'eventResolved', 1, events);
      removeActive(state, act);
      break;
    }
    case 'roofHen': {
      const hen = farm.animals.find((a) => a.id === act.henId);
      if (hen) hen.activity = 'out';
      farm.reputation = Math.min(100, farm.reputation + def.params.rep);
      addXp(data, farm, 'miniTask', 1, events);
      recordStat(state, data, farm, 'miniTasks');
      recordStat(state, data, farm, 'villageActivity');
      text = fillText(def.texts.rescued, { name: hen?.name ?? 'Kura' });
      removeActive(state, act);
      break;
    }
    case 'wholesaler': {
      if (choice === 'accept') {
        if (farm.inventory.egg < act.qty) return { ok: false, error: 'notEnoughItems' };
        const total = roundMoney(act.qty * act.price);
        farm.inventory.egg -= act.qty;
        earn(farm, total, 'eggs');
        farm.stats.eggsSoldWholesale += act.qty;
        recordStat(state, data, farm, 'soldCollector', act.qty);
        recordStat(state, data, farm, 'eggRevenue', total);
        addXp(data, farm, 'eggSoldWholesale', act.qty, events);
        addXp(data, farm, 'eventResolved', 1, events);
        text = fillText(def.texts.accepted, { total: `${total.toFixed(2).replace('.', ',')} zł` });
        events.push({ type: 'sold', farmId: farm.id, item: 'egg', qty: act.qty, total, place: 'wholesale' });
      } else text = def.texts.rejected;
      removeActive(state, act);
      break;
    }
    case 'cowEscape': {
      const P = def.params;
      if (choice === 'pay') {
        if (!canSpend(data, farm, act.fine)) return { ok: false, error: 'notEnoughCash' };
        spend(farm, act.fine, 'other');
        farm.reputation = Math.min(100, farm.reputation + P.repGood);
        text = def.texts.pay;
      } else if (choice === 'crop') {
        if ((farm.inventory[P.cropItem] ?? 0) >= P.cropQty) takeItem(farm, P.cropItem, P.cropQty);
        else if ((farm.inventory[P.altItem] ?? 0) >= P.altQty) takeItem(farm, P.altItem, P.altQty);
        else return { ok: false, error: 'notEnoughItems' };
        farm.reputation = Math.min(100, farm.reputation + P.repGood);
        text = def.texts.crop;
      } else {
        farm.reputation = Math.max(0, farm.reputation + P.rep);
        text = def.texts.ignore;
      }
      addXp(data, farm, 'eventResolved', 1, events);
      removeActive(state, act);
      break;
    }
    case 'drought': {
      if (choice === 'tanker') {
        if (!canSpend(data, farm, act.price)) return { ok: false, error: 'notEnoughCash' };
        spend(farm, act.price, 'crops');
        for (const b of farm.beds ?? []) if (act.beds.includes(b.id)) b.moisture = Math.max(b.moisture, data.weather.waterTanker.moisture);
        text = def.texts.tanker;
      } else text = def.texts.wait;
      addXp(data, farm, 'eventResolved', 1, events);
      removeActive(state, act);
      break;
    }
    case 'harvestBreakdown': {
      const R = data.machines.repair;
      const t = farm.machines.tractor;
      if (choice === 'mechanic' || choice === 'slow') {
        const r = choice === 'mechanic' ? R.fast : R.slow;
        if (!canSpend(data, farm, r.price)) return { ok: false, error: 'notEnoughCash' };
        spend(farm, r.price, 'machines');
        t.broken = false;
        t.brokenUntil = state.time.minute + r.hours * 60;
        text = choice === 'mechanic' ? def.texts.mechanic : def.texts.slow;
      } else {
        const ready = grainReady(data, farm).filter((b) => b.growth >= 1);
        const price = Math.max(1, ready.length) * data.machines.combineRental.pricePerBed;
        if (!canSpend(data, farm, price)) return { ok: false, error: 'notEnoughCash' };
        spend(farm, price, 'machines');
        farm.machines.combineRental = { day: dayOf(state.time.minute, data) + 1, beds: grainReady(data, farm).map((b) => b.id) };
        // ciągnik i tak trzeba kiedyś naprawić – tanio, za dwa dni
        t.broken = false;
        t.brokenUntil = state.time.minute + R.slow.hours * 60;
        text = def.texts.combine;
      }
      for (const task of farm.work.queue) if (task.blocked === 'broken') task.blocked = null;
      addXp(data, farm, 'eventResolved', 1, events);
      removeActive(state, act);
      break;
    }
    case 'flies': {
      if (choice === 'spray') {
        if (!canSpend(data, farm, def.params.sprayPrice)) return { ok: false, error: 'notEnoughCash' };
        spend(farm, def.params.sprayPrice, 'vet');
        farm.fliesUntil = state.time.minute;
        text = def.texts.spray;
      } else text = def.texts.wait;
      addXp(data, farm, 'eventResolved', 1, events);
      removeActive(state, act);
      break;
    }
    case 'dozynki':
    case 'festival': {
      if (choice === 'enter' && !act.entrants.includes(farm.id)) act.entrants.push(farm.id);
      if (choice === 'skip') act.entrants = act.entrants.filter((id) => id !== farm.id);
      act.decided = [...(act.decided ?? []), farm.id];
      if (act.defId === 'dozynki') text = choice === 'enter' ? 'Zgłoszono największą dynię i najpiękniejszą krowę. Wyniki o 15:00!' : 'Tym razem tylko oglądasz.';
      else text = choice === 'enter' ? 'Zgłoszono kurę do konkursu. Wyniki o 16:00!' : 'Tym razem bez konkursu.';
      break;
    }
    default: {
      const r = resolveBranch(state, data, farm, act, choice, events);
      if (!r) return { ok: false, error: 'badChoice' };
      if (r.error) return { ok: false, error: r.error };
      text = r.text;
      if (!r.keep) removeActive(state, act);
    }
  }
  log(state, data, { defId: act.defId, farmId: farm.id, text });
  events.push({ type: 'eventResolved', defId: act.defId, eventId: act.id, farmId: farm.id, choice, text });
  return { ok: true };
}
