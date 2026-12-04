// Zdarzenia losowe etapu 5 (gałęzie: ogródek, króliki, pasieka, sad). Definicje i teksty – src/data/events.json.
// Ten moduł dokłada do silnika z events/index.js: warunki (requires), szanse, odpalenie, decyzje i wygaśnięcie.
// Zdarzenia: szerszenie, kuna, lis przy wybiegu królików, ucieczka królika, święto miodu, Dziadek Józek,
// urodzaj w sadzie, przymrozek na kwiaty. Rójka i ślimaki są mechaniką gałęzi (apiary.js, village.js).
import { random, pick } from '../rng.js';
import { param } from '../params.js';
import { dayOf, dayStartMinute } from '../time.js';
import { spend, earn, canSpend } from '../economy.js';
import { addXp, addXpRaw } from '../progression.js';
import { recordStat } from '../stats.js';
import { damageBeds } from '../farming/fields.js';
import { allRabbits, removeRabbit } from '../branches/rabbits.js';
import { blossomFrost, treeKind } from '../branches/orchard.js';
import { findBeast } from '../farming/livestock.js';

const clampRep = (v) => Math.max(0, Math.min(100, Math.round(v * 100) / 100));
const fill = (text, vars) => text.replace(/\{(\w+)\}/g, (_, k) => (vars[k] ?? `{${k}}`));

const hasHives = (farm) => (farm.hives ?? []).length > 0;
const hasRabbits = (farm) => allRabbits(farm).some((a) => !a.escaped);
const hasRun = (data, farm) => (farm.buildings ?? []).some((b) => data.buildings[b.type]?.species === 'rabbit' && data.buildings[b.type].levels[b.level - 1]?.run);
const fruitTrees = (data, farm) => (farm.trees ?? []).filter((t) => treeKind(data, t.kind)?.yieldKg && t.age >= treeKind(data, t.kind).matureDays);
const anyFarm = (state, fn) => state.farms.some((f) => !f.bankrupt && fn(f));

/** Lista identyfikatorów zdarzeń obsługiwanych przez ten moduł. */
export const BRANCH_EVENTS = ['hornets', 'marten', 'rabbitFox', 'rabbitEscape', 'honeyFestival', 'dziadekJozek', 'orchardBumper', 'blossomFrost'];

/** Warunek z events.json → requires (dla scope: village farm = null). */
export function branchRequirement(state, data, def, farm) {
  switch (def.requires) {
    case 'hives': return farm ? hasHives(farm) : anyFarm(state, hasHives);
    case 'rabbits': return farm ? hasRabbits(farm) : anyFarm(state, hasRabbits);
    case 'rabbitRun': return farm ? hasRabbits(farm) && hasRun(data, farm) : false;
    case 'rabbitsOrHives': return farm ? hasRabbits(farm) || hasHives(farm) : false;
    case 'fruitTrees': return anyFarm(state, (f) => fruitTrees(data, f).length > 0);
    case 'blossoms': return anyFarm(state, (f) => fruitTrees(data, f).length > 0 || (f.beds ?? []).some((b) => b.crop === 'strawberry' && !b.cover));
    case 'honey': return anyFarm(state, (f) => Object.keys(f.honeyTypes ?? {}).length > 0 || hasHives(f));
    case 'branches': return farm ? (farm.development?.owned ?? []).some((id) => !id.startsWith('poultry')) : false;
    default: return null; // nie nasze – decyduje silnik
  }
}

/** Mnożnik szansy zdarzenia gałęzi (umiejętności, ulepszenia). */
export function branchChance(state, data, defId, farm, c) {
  c = param(data, farm, `eventChance_${defId}`, c); // świat: skraj lasu, położenie działki
  if (defId === 'marten' || defId === 'rabbitFox') c = param(data, farm, 'rabbitThreat', c);
  if (defId === 'rabbitEscape' && hasRun(data, farm)) c *= data.events.defs.rabbitEscape.params.runFactor;
  if (defId === 'dziadekJozek' && (farm.firsts ?? []).includes('jozek')) c *= data.events.defs.dziadekJozek.params.repeatFactor;
  return c;
}

function happened(state, data, item, farm, text, extra, emit) {
  return emit(state, data, item, farm, text, extra);
}

/** Odpalenie zdarzenia gałęzi. Zwraca true, gdy obsłużone. */
export function fireBranch(state, data, item, events, ctx) {
  const { emit, resolve, sev, farmGen } = ctx;
  const def = data.events.defs[item.defId];
  const farm = item.farmId ? state.farms.find((f) => f.id === item.farmId) : null;
  const now = state.time.minute;
  const P = def.params;
  const isAi = farm?.ownerType === 'ai';
  switch (item.defId) {
    case 'hornets': {
      if (!hasHives(farm)) return true;
      const act = { id: item.id, defId: 'hornets', farmId: farm.id, expiresAt: now + def.expiresHours * 60, choices: ['trap', 'reduce', 'wait'] };
      state.events.active.push(act);
      const text = fill(isAi ? def.texts.happenedAi : def.texts.happened, { price: `${P.trapPrice} zł`, farmGen: farmGen(farm) });
      events.push(happened(state, data, item, farm, text, { choices: act.choices, price: P.trapPrice }, emit));
      if (isAi) resolve(state, data, farm, act.id, farm.cash > P.trapPrice * 4 ? 'trap' : 'reduce', events);
      return true;
    }
    case 'marten': {
      // kuna: w klatkach dusi króliki, w pasiece wyjada zapasy z ula
      const rabbits = allRabbits(farm).filter((a) => !a.escaped);
      const hall = (farm.buildings ?? []).some((b) => data.buildings[b.type]?.species === 'rabbit' && b.level >= P.safeLevel);
      if (rabbits.length && !(hall && random(state) < P.hallSafe)) {
        const n = Math.min(rabbits.length, Math.max(1, Math.round((P.minKill + random(state) * (P.maxKill - P.minKill)) * sev)));
        const victims = [];
        for (let i = 0; i < n; i++) victims.push(rabbits.splice(Math.floor(random(state) * rabbits.length), 1)[0]);
        for (const v of victims) removeRabbit(state, data, farm, v, 'marten');
        recordStat(state, data, farm, 'villageActivity');
        const text = fill(isAi ? def.texts.happenedAi : def.texts.rabbits, { count: n === 1 ? '1 królika' : `${n} króliki`, names: victims.map((v) => v.name).join(' i '), farmGen: farmGen(farm) });
        events.push(happened(state, data, item, farm, text, { victims: victims.map((v) => v.id), buildingId: victims[0]?.buildingId }, emit));
      } else if (hasHives(farm)) {
        const h = pick(state, farm.hives);
        h.stores = Math.max(0, Math.round((h.stores - P.hiveStores * sev) * 1000) / 1000);
        h.mood = Math.max(0, (h.mood ?? 0.8) - 0.3);
        events.push(happened(state, data, item, farm, fill(isAi ? def.texts.happenedAi : def.texts.hive, { farmGen: farmGen(farm) }), { minor: true, hiveId: h.id }, emit));
      } else {
        events.push(happened(state, data, item, farm, def.texts.noVictims, { minor: true }, emit));
      }
      return true;
    }
    case 'rabbitFox': {
      const inRun = allRabbits(farm).filter((a) => !a.escaped && a.role !== 'kit');
      if (!inRun.length || !hasRun(data, farm)) return true;
      if (farm.upgrades?.fenceUpgrade && random(state) < P.fenceSafe) {
        events.push(happened(state, data, item, farm, def.texts.fence, { minor: true }, emit));
        return true;
      }
      const v = pick(state, inRun);
      removeRabbit(state, data, farm, v, 'fox');
      recordStat(state, data, farm, 'foxes');
      events.push(happened(state, data, item, farm, fill(isAi ? def.texts.happenedAi : def.texts.happened, { name: v.name, farmGen: farmGen(farm) }), { victims: [v.id], buildingId: v.buildingId }, emit));
      return true;
    }
    case 'rabbitEscape': {
      const candidates = allRabbits(farm).filter((a) => !a.escaped && a.role !== 'kit');
      if (!candidates.length) return true;
      const r = pick(state, candidates);
      const house = pick(state, P.houses);
      r.escaped = { at: now, house };
      const act = { id: item.id, defId: 'rabbitEscape', farmId: farm.id, animalId: r.id, house, expiresAt: now + def.expiresHours * 60, choices: ['catch', 'pay', 'ignore'], fine: Math.round(P.fine * sev) };
      state.events.active.push(act);
      const text = fill(isAi ? def.texts.happenedAi : def.texts.happened, { name: r.name, fine: `${act.fine} zł`, farmGen: farmGen(farm) });
      events.push(happened(state, data, item, farm, text, { animalId: r.id, house, choices: act.choices, fine: act.fine }, emit));
      if (isAi) resolve(state, data, farm, act.id, 'catch', events);
      return true;
    }
    case 'honeyFestival': {
      // święto miodu: na najbliższym targu miód schodzi jak świeże bułeczki + konkurs na najlepszy miód
      const day = dayOf(now, data);
      state.market.boost = { fromDay: day, items: P.items, factor: P.demandFactor };
      const dayStart = dayStartMinute(day, data);
      const act = { id: item.id, defId: 'honeyFestival', farmId: null, entrants: [], contestAt: dayStart + P.contestHour * 60, expiresAt: dayStart + P.contestHour * 60 + 1, choices: ['enter', 'skip'] };
      for (const f of state.farms) if (f.ownerType === 'ai' && !f.bankrupt && Object.keys(f.honeyTypes ?? {}).length) act.entrants.push(f.id);
      state.events.active.push(act);
      events.push(happened(state, data, item, null, def.texts.happened, { choices: act.choices }, emit));
      return true;
    }
    case 'dziadekJozek': {
      // stary sąsiad przychodzi z radą i drobnym prezentem dopasowanym do tego, co hodujesz
      const gifts = P.gifts.filter((g) => !g.requires || (farm.development?.owned ?? []).includes(g.requires));
      const g = pick(state, gifts.length ? gifts : P.gifts);
      farm.inventory[g.item] = (farm.inventory[g.item] ?? 0) + g.qty;
      farm.reputation = clampRep(farm.reputation + P.rep);
      addXpRaw(data, farm, P.xp, 'dziadekJozek', events);
      if (!(farm.firsts ?? []).includes('jozek')) farm.firsts.push('jozek');
      const text = fill(g.text, { qty: g.qty });
      events.push(happened(state, data, item, farm, `${def.texts.happened} ${text}`, { minor: true, item: g.item, qty: g.qty }, emit));
      return true;
    }
    case 'orchardBumper': {
      let hit = 0;
      for (const f of state.farms) {
        for (const t of fruitTrees(data, f)) {
          if (t.fruit > 0 && !t.picked) { t.fruit = Math.round(t.fruit * P.factor * 100) / 100; hit += 1; }
        }
      }
      if (!hit) return true;
      events.push(happened(state, data, item, null, def.texts.happened, { minor: true }, emit));
      return true;
    }
    case 'blossomFrost': {
      let hit = 0;
      for (const f of state.farms) {
        if (f.bankrupt) continue;
        hit += blossomFrost(state, data, f, P.loss * sev);
        // truskawki kwitnące na grządkach bez tunelu też marzną
        const r = damageBeds(state, data, f, [P.bedDamage[0] * sev, P.bedDamage[1] * sev], (b) => b.crop === 'strawberry' && !b.cover && b.growth > 0.2 && b.growth < 0.9);
        hit += r.beds.length;
      }
      if (!hit) return true;
      events.push(happened(state, data, item, null, def.texts.happened, {}, emit));
      return true;
    }
    default:
      return false;
  }
}

/** Co minutę: konkurs miodów. */
export function branchMinute(state, data, act, events, log) {
  if (act.defId !== 'honeyFestival' || act.contestDone || state.time.minute < act.contestAt) return;
  act.contestDone = true;
  const def = data.events.defs.honeyFestival;
  const P = def.params;
  // ocena: liczba rodzajów miodu (×2) + słoiki w magazynie (do 10) + los
  const score = (f) => Object.keys(f.honeyTypes ?? {}).length * 2 + Math.min(10, P.items.reduce((s, i) => s + (f.inventory[i] ?? 0), 0)) / 2 + random(state) * 2;
  const entrants = act.entrants.map((id) => state.farms.find((f) => f.id === id)).filter((f) => f && P.items.some((i) => (f.inventory[i] ?? 0) > 0));
  state.events.active = state.events.active.filter((a) => a !== act);
  if (!entrants.length) {
    events.push({ type: 'eventExpired', defId: 'honeyFestival', eventId: act.id, farmId: null, text: def.texts.noEntrants });
    return;
  }
  const best = entrants.map((f) => ({ f, s: score(f) })).sort((a, b) => b.s - a.s)[0].f;
  earn(best, P.prize, 'prizes');
  best.stats.honeyWins = (best.stats.honeyWins ?? 0) + 1;
  best.reputation = clampRep(best.reputation + P.rep);
  recordStat(state, data, best, 'contestsWon');
  addXp(data, best, 'contestWin', 1, events);
  const text = fill(def.texts.winner, { owner: best.ownerType === 'player' ? 'Ty' : best.owner ?? best.name, prize: `${P.prize} zł` });
  log(state, data, { defId: 'honeyFestival', farmId: best.id, text });
  const player = state.farms.find((f) => f.ownerType === 'player');
  events.push({
    type: 'contestResult', defId: 'honeyFestival', farmId: best.id, winnerId: best.id, winnerFarmId: best.id, prize: P.prize, text,
    title: 'Konkurs miodów', icon: '🍯', playerEntered: Boolean(player && act.entrants.includes(player.id)),
  });
}

/** Wygaśnięcie zdarzenia bez decyzji. Zwraca true, gdy obsłużone. */
export function expireBranch(state, data, act, events, farm) {
  const def = data.events.defs[act.defId];
  if (act.defId === 'hornets') {
    if (farm) hornetLoss(data, farm, def.params.loss);
    events.push({ type: 'eventExpired', defId: act.defId, eventId: act.id, farmId: act.farmId, text: def.texts.expired });
    return true;
  }
  if (act.defId === 'rabbitEscape') {
    const r = farm ? findBeast(farm, act.animalId) : null;
    if (r?.escaped) removeRabbit(state, data, farm, r, 'escaped');
    if (farm) farm.reputation = clampRep(farm.reputation + def.params.rep);
    events.push({ type: 'eventExpired', defId: act.defId, eventId: act.id, farmId: act.farmId, animalId: act.animalId, text: fill(def.texts.expired, { name: r?.name ?? 'Królik' }) });
    return true;
  }
  return BRANCH_EVENTS.includes(act.defId);
}

function hornetLoss(data, farm, loss) {
  for (const h of farm.hives ?? []) h.strength = Math.round(h.strength * (1 - loss) * 1000) / 1000;
}

/** Decyzja gracza/bota. Zwraca { text } albo { error } albo null (nie nasze zdarzenie). */
export function resolveBranch(state, data, farm, act, choice, events) {
  const def = data.events.defs[act.defId];
  const P = def?.params;
  switch (act.defId) {
    case 'hornets': {
      if (choice === 'trap') {
        if (!canSpend(data, farm, P.trapPrice)) return { error: 'notEnoughCash' };
        spend(farm, P.trapPrice, 'animals');
      } else if (choice === 'reduce') {
        for (const h of farm.hives ?? []) h.entranceReduced = true;
        hornetLoss(data, farm, P.loss * P.reduceFactor);
      } else hornetLoss(data, farm, P.loss);
      addXp(data, farm, 'eventResolved', 1, events);
      return { text: def.texts[choice] };
    }
    case 'rabbitEscape': {
      const r = findBeast(farm, act.animalId);
      if (choice === 'catch') {
        if (r) r.escaped = null;
        farm.reputation = clampRep(farm.reputation + P.repGood);
        addXp(data, farm, 'miniTask', 1, events);
        recordStat(state, data, farm, 'miniTasks');
        events.push({ type: 'rabbitCaught', farmId: farm.id, animalId: act.animalId, name: r?.name });
      } else if (choice === 'pay') {
        if (!canSpend(data, farm, act.fine)) return { error: 'notEnoughCash' };
        spend(farm, act.fine, 'other');
        if (r) r.escaped = null; // sąsiad sam odniósł uciekiniera
        events.push({ type: 'rabbitCaught', farmId: farm.id, animalId: act.animalId, name: r?.name });
      } else {
        if (r) removeRabbit(state, data, farm, r, 'escaped');
        farm.reputation = clampRep(farm.reputation + P.rep);
      }
      addXp(data, farm, 'eventResolved', 1, events);
      return { text: fill(def.texts[choice], { name: r?.name ?? 'Królik' }) };
    }
    case 'honeyFestival': {
      if (choice === 'enter' && !act.entrants.includes(farm.id)) act.entrants.push(farm.id);
      if (choice === 'skip') act.entrants = act.entrants.filter((id) => id !== farm.id);
      act.decided = [...(act.decided ?? []), farm.id];
      return { text: choice === 'enter' ? def.texts.entered : def.texts.skipped, keep: true };
    }
    default:
      return null;
  }
}
