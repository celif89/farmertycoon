// System zdarzeń losowych. Definicje (szanse, teksty, parametry) – src/data/events.json.
// Zdarzenie dotyczy jednego gospodarstwa (scope: farm) albo całej wsi (scope: village).
// Przebieg: o północy losujemy → (zapowiedź dzień wcześniej) → o ustalonej godzinie zdarzenie
// się dzieje → jeśli wymaga decyzji, trafia do state.events.active aż do wyboru albo wygaśnięcia.
import { random, randomInt, pick } from '../rng.js';
import { param, difficultyParam } from '../params.js';
import { calendarOf, dayOf, dayStartMinute } from '../time.js';
import { findFarm, playerFarm } from '../state.js';
import { addXp } from '../progression.js';
import { marketPrice } from '../market.js';
import { spend, earn, canSpend, roundMoney } from '../economy.js';
import { isCoopSick } from '../animals.js';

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

/** Szansa zdarzenia dla gospodarstwa (z umiejętnościami, ulepszeniami i poziomem trudności). */
function farmChance(state, data, def, defId, farm) {
  let c = def.chance * difficultyParam(state, 'eventFrequency');
  if (defId === 'fox') {
    c = param(data, farm, 'foxChance', c);
    if (farm.upgrades.fenceUpgrade) c *= def.params.fenceFactor;
    if (!farm.animals.some((a) => a.stage === 'adult')) c = 0;
  }
  if (defId === 'disease') {
    c = param(data, farm, 'diseaseChance', c);
    // zaniedbane (głodne) stado choruje częściej
    if (farm.animals.some((a) => a.hungryDays > 0)) c *= data.events.defs.disease.params.hungryFactor;
    if (farm.vaccinatedUntil > state.time.minute || farm.coops.some((co) => isCoopSick(co, state.time.minute))) c = 0;
  }
  if (defId === 'roofHen' && (alreadyPending(state, 'roofHen') || !farm.animals.some((a) => a.stage === 'adult' && a.sex === 'hen'))) c = 0;
  return c;
}

function schedule(state, data, defId, farmId, { forewarn, fireAt, extra = {} }, events) {
  const def = data.events.defs[defId];
  const item = { id: `ev${state.events.nextEventId++}`, defId, farmId, fireAt, forewarned: false, ...extra };
  state.events.scheduled.push(item);
  if (defId === 'festival') state.events.festivalDay = dayOf(fireAt, data);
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
    if (def.seasons && !def.seasons.includes(cal.season.id)) continue;
    if (today < (def.minDay ?? 0)) continue;
    const fireDay = def.forewarn ? today + 1 : today;
    const fireAt = dayStartMinute(fireDay, data) + Math.round(def.hour * 60);
    if (def.scope === 'village') {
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
    for (const item of due) fire(state, data, item, events, aiDecide);
  }
  for (const act of [...state.events.active]) {
    if (act.defId === 'festival' && !act.contestDone && now >= act.contestAt) runContest(state, data, act, events);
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
  if (defId === 'festival') state.events.festivalDay = dayOf(state.time.minute, data);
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
      farm.animals = farm.animals.filter((a) => !victims.includes(a));
      for (const a of farm.animals) if (victims.some((v) => v.id === a.motherId)) a.motherId = null;
      farm.stats.hensLost += victims.length;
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
    default:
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
    const score = f.reputation + Math.min(30, hens.length * 1.5) + healthy + random(state) * 35;
    addXp(data, f, 'contestEntry', 1, events);
    if (!best || score > best.score) best = { f, score, hen: hens[Math.floor(random(state) * hens.length)] };
  }
  if (!best) return;
  earn(best.f, def.params.prize);
  best.f.reputation = Math.min(100, best.f.reputation + def.params.rep);
  addXp(data, best.f, 'contestWin', 1, events);
  const vars = { name: best.hen.name, farm: best.f.ownerType === 'player' ? 'twojego' : best.f.name.replace('Gospodarstwo ', ''), prize: `${def.params.prize} zł` };
  const player = playerFarm(state);
  const entered = act.entrants.includes(player.id);
  const text = fillText(best.f.id === player.id ? def.texts.won : def.texts.lost, vars);
  log(state, data, { defId: 'festival', farmId: best.f.id, text });
  events.push({ type: 'contestResult', winnerFarmId: best.f.id, henName: best.hen.name, text, playerEntered: entered, title: 'Konkurs na najładniejszą kurę', icon: '🏆' });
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
  } else if (act.defId === 'wholesaler') {
    events.push({ type: 'eventExpired', defId: act.defId, eventId: act.id, farmId: act.farmId, text: def.texts.expired });
  }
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
        spend(farm, price);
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
      text = fillText(def.texts.rescued, { name: hen?.name ?? 'Kura' });
      removeActive(state, act);
      break;
    }
    case 'wholesaler': {
      if (choice === 'accept') {
        if (farm.inventory.egg < act.qty) return { ok: false, error: 'notEnoughItems' };
        const total = roundMoney(act.qty * act.price);
        farm.inventory.egg -= act.qty;
        earn(farm, total);
        farm.stats.eggsSoldWholesale += act.qty;
        addXp(data, farm, 'eggSoldWholesale', act.qty, events);
        addXp(data, farm, 'eventResolved', 1, events);
        text = fillText(def.texts.accepted, { total: `${total.toFixed(2).replace('.', ',')} zł` });
        events.push({ type: 'sold', farmId: farm.id, item: 'egg', qty: act.qty, total, place: 'wholesale' });
      } else text = def.texts.rejected;
      removeActive(state, act);
      break;
    }
    case 'festival': {
      if (choice === 'enter' && !act.entrants.includes(farm.id)) act.entrants.push(farm.id);
      if (choice === 'skip') act.entrants = act.entrants.filter((id) => id !== farm.id);
      act.decided = [...(act.decided ?? []), farm.id];
      text = choice === 'enter' ? 'Zgłoszono kurę do konkursu. Wyniki o 16:00!' : 'Tym razem bez konkursu.';
      break;
    }
    default:
      return { ok: false, error: 'badChoice' };
  }
  log(state, data, { defId: act.defId, farmId: farm.id, text });
  events.push({ type: 'eventResolved', defId: act.defId, eventId: act.id, farmId: farm.id, choice, text });
  return { ok: true };
}
