// Scenariusze i piaskownica (etap 5). Dane: src/data/scenarios.json.
// Scenariusz = zwykła gra z ustalonym startem, kodem wsi, regułami, celami i warunkami porażki.
// Stan: state.scenario { id, startDay, endDay, debt, result, stars, ... } (zwykły JSON – zapis gry).
// Postęp scenariuszy (wygrane, kłosy, odblokowania) trzyma UI osobno (localStorage) – tu tylko czyste funkcje.
import { calendarOf, dayOf, minuteOfDay } from './time.js';
import { goalValue } from './goals.js';
import { rankOf } from './ranking.js';
import { spend, canSpend, roundMoney } from './economy.js';
import { forceEvent } from './events/index.js';

const MPD = (data) => data.balance.time.minutesPerDay;

export function scenarioDef(data, id) {
  return data.scenarios.scenarios[id] ?? null;
}

/** Nadpisania świata ze scenariusza (cechy działki, okolica, charakter roku) – przed położeniem cech na działce. */
export function applyScenarioWorld(data, world, def) {
  const W = def.world ?? {};
  if (W.features) world.features = [...W.features];
  if (W.year) world.year = W.year;
  if (W.surroundings) {
    world.surroundings = [...W.surroundings];
    world.forage = {};
    for (const s of W.surroundings) {
      for (const [type, bySeason] of Object.entries(data.worldgen.surroundings.defs[s].forage)) {
        world.forage[type] = { ...(world.forage[type] ?? {}), ...bySeason };
      }
    }
  }
  return world;
}

/** Stan scenariusza po utworzeniu gospodarstw. */
export function createScenarioState(state, data, id, farm) {
  const def = scenarioDef(data, id);
  const startDay = dayOf(state.time.minute, data);
  const debt = def.debt ? {
    total: def.debt.total, left: def.debt.total,
    // raty: lista z danych (dues: [{ day, amount }] – dzień scenariusza) albo równe co everyDays
    dues: def.debt.dues
      ? def.debt.dues.map((d) => ({ day: startDay + d.day - 1, amount: d.amount }))
      : Array.from({ length: def.debt.installments }, (_, i) => ({
        day: startDay + def.debt.firstDueDay - 1 + i * def.debt.everyDays,
        amount: roundMoney(def.debt.total / def.debt.installments),
      })),
    paid: 0, paidOffDay: null,
  } : null;
  if (def.reputation !== undefined) farm.reputation = def.reputation;
  return {
    id, startDay, endDay: startDay + def.days, debt,
    animalsLostAtStart: farm.stats.animalsLost ?? 0,
    result: null, stars: 0, endedDay: null, goalsDone: [],
  };
}

/** Czy reguła scenariusza blokuje gałąź drzewka (np. „Pszczelarz z pasją”: tylko pasieka i sad). */
export function scenarioForbidsBranch(state, data, branchId) {
  const s = state.scenario;
  if (!s) return false;
  const allowed = scenarioDef(data, s.id)?.rules?.allowedBranches;
  return Boolean(allowed && !allowed.includes(branchId));
}

/** Ile jeszcze trzeba zapłacić do dziś (zaległe raty). */
export function debtDue(state, data) {
  const d = state.scenario?.debt;
  if (!d) return 0;
  const today = dayOf(state.time.minute, data);
  const due = d.dues.filter((x) => x.day <= today).reduce((s, x) => s + x.amount, 0);
  return roundMoney(Math.max(0, due - d.paid));
}

/** Najbliższa rata: { day, amount } (amount = ile brakuje do spłaty tej raty). */
export function nextInstallment(state, data) {
  const d = state.scenario?.debt;
  if (!d || d.left <= 0) return null;
  let sum = 0;
  for (const x of d.dues) {
    sum += x.amount;
    if (sum > d.paid + 0.001) return { day: x.day, amount: roundMoney(sum - d.paid) };
  }
  return null;
}

/** Spłata długu (polecenie payDebt albo automatycznie przy racie). */
export function payDebt(state, data, farm, amount) {
  const d = state.scenario?.debt;
  if (!d || d.left <= 0) return { error: 'noDebt' };
  const pay = roundMoney(Math.min(amount, d.left));
  if (!(pay > 0)) return { error: 'badQty' };
  if (!canSpend(data, farm, pay) || farm.cash < pay) return { error: 'notEnoughCash' };
  spend(farm, pay, 'other');
  d.paid = roundMoney(d.paid + pay);
  d.left = roundMoney(d.total - d.paid);
  if (d.left <= 0) d.paidOffDay = dayOf(state.time.minute, data);
  return { paid: pay, left: d.left };
}

/** Ile gotówki gracz-bot odkłada na najbliższą ratę (pełna kwota na 8 dni przed terminem, wcześniej część). */
export function debtReserve(state, data, farm) {
  if (farm.ownerType !== 'player') return 0;
  const n = nextInstallment(state, data);
  if (!n) return 0;
  const days = n.day - dayOf(state.time.minute, data);
  return days <= 8 ? n.amount : days <= 14 ? n.amount * 0.5 : 0;
}

/** Wartość celu scenariusza (cele HUD + własne typy scenariuszy). */
export function scenarioGoalValue(state, data, farm, goal) {
  const s = state.scenario;
  switch (goal.type) {
    case 'debtPaid': return s.debt && s.debt.left <= 0 ? 1 : 0;
    case 'reputation': return Math.floor(farm.reputation);
    case 'rank': return rankOf(state, data, farm.id) === 1 ? 1 : 0;
    case 'statSum': return goal.stats.reduce((sum, k) => sum + (farm.stats[k] ?? 0), 0);
    case 'survive': return dayOf(state.time.minute, data) >= s.endDay ? 1 : 0;
    default: return goalValue(state, data, farm, goal);
  }
}

function animalCount(farm) {
  return farm.animals.length + (farm.livestock ?? []).length + (farm.hives ?? []).length;
}

function starMet(state, data, farm, st) {
  const s = state.scenario;
  const today = dayOf(state.time.minute, data);
  switch (st.type) {
    case 'cashAtEnd': return farm.cash >= st.min;
    case 'debtPaidBy': return s.debt?.paidOffDay != null && s.debt.paidOffDay - s.startDay + 1 <= st.day;
    case 'daysLeft': return s.endDay - today >= st.min;
    case 'animalsAtEnd': return animalCount(farm) >= st.min;
    case 'hivesAtEnd': return (farm.hives ?? []).length >= st.min;
    case 'statAtEnd': return (farm.stats[st.stat] ?? 0) >= st.min;
    default: return false;
  }
}

function lost(state, data, farm, def, endOfTime) {
  const s = state.scenario;
  for (const l of def.lose ?? []) {
    if (l.type === 'bankrupt' && farm.bankrupt) return 'bankrupt';
    if (l.type === 'animalLost' && (farm.stats.animalsLost ?? 0) > s.animalsLostAtStart) return 'animalLost';
    if (l.type === 'negativeCash' && endOfTime && farm.cash < 0) return 'negativeCash';
    if (l.type === 'timeUp' && endOfTime) return 'timeUp';
  }
  return null;
}

function finish(state, data, farm, def, result, reason, events) {
  const s = state.scenario;
  s.result = result;
  s.reason = reason;
  s.endedDay = dayOf(state.time.minute, data);
  s.stars = result === 'win' ? 1 + (def.stars ?? []).filter((st) => starMet(state, data, farm, st)).length : 0;
  s.starsDone = result === 'win' ? (def.stars ?? []).map((st) => starMet(state, data, farm, st)) : [];
  events.push({ type: 'scenarioEnded', farmId: farm.id, scenarioId: s.id, result, reason, stars: s.stars, title: def.name });
}

/** Sprawdzenie scenariusza – co minutę (raty o dueHour) i przy każdej zmianie dnia. */
export function scenarioTick(state, data, events) {
  const s = state.scenario;
  if (!s || s.result) return;
  const def = scenarioDef(data, s.id);
  const farm = state.farms.find((f) => f.ownerType === 'player');
  const now = state.time.minute;
  const mod = minuteOfDay(now, data);
  const today = dayOf(now, data);
  // raty: o godzinie dueHour bank pobiera zaległą kwotę z konta; jak nie ma – przegrana
  if (s.debt && def.debt && mod === def.debt.dueHour * 60) {
    const due = debtDue(state, data);
    if (due > 0) {
      if (farm.cash >= due) {
        payDebt(state, data, farm, due);
        events.push({ type: 'debtInstallment', farmId: farm.id, amount: due, left: s.debt.left });
      } else if (def.lose?.some((l) => l.type === 'missedInstallment')) {
        finish(state, data, farm, def, 'lose', 'missedInstallment', events);
        return;
      }
    }
  }
  // scenariusz z konkursami: festyn i święto miodu na pewno w każdym roku (rules.festivals: [{ event, season, day }])
  if (mod === 6 * 60) {
    const cal = calendarOf(now, data);
    for (const f of def.rules?.festivals ?? []) {
      if (f.season === cal.season.id && f.day === cal.dayInSeason && !state.events.active.some((a) => a.defId === f.event)) events.push(...forceEvent(state, data, f.event));
    }
  }
  if (mod !== 0 && mod !== def.debt?.dueHour * 60 + 1) return; // pełne sprawdzenie raz na dobę (i po racie)
  // reguła zaufania („Z miasta na wieś”): gorsze ceny, dopóki reputacja jest niska
  const trust = def.rules?.trust;
  if (trust) {
    const has = farm.mods.some((m) => m.source === 'trust');
    if (farm.reputation < trust.below && !has) farm.mods.push(...trust.mods.map((m) => ({ ...m, source: 'trust' })));
    if (farm.reputation >= trust.below && has) farm.mods = farm.mods.filter((m) => m.source !== 'trust');
  }
  const endOfTime = today >= s.endDay;
  s.goalsDone = def.goals.map((g) => scenarioGoalValue(state, data, farm, g) >= g.target);
  const reason = lost(state, data, farm, def, false);
  if (reason) return finish(state, data, farm, def, 'lose', reason, events);
  if (s.goalsDone.every(Boolean)) return finish(state, data, farm, def, 'win', null, events);
  if (endOfTime) {
    const r = lost(state, data, farm, def, true) ?? 'timeUp';
    finish(state, data, farm, def, 'lose', r, events);
  }
}

/** Panel F9: wygraj / przegraj scenariusz od ręki. */
export function forceScenarioEnd(state, data, result) {
  const s = state.scenario;
  if (!s || s.result) return [];
  const events = [];
  const farm = state.farms.find((f) => f.ownerType === 'player');
  finish(state, data, farm, scenarioDef(data, s.id), result, result === 'lose' ? 'debug' : null, events);
  return events;
}

/** Opis postępu scenariusza dla HUD: cele z wartościami, dni do końca, dług. */
export function scenarioStatus(state, data) {
  const s = state.scenario;
  if (!s) return null;
  const def = scenarioDef(data, s.id);
  const farm = state.farms.find((f) => f.ownerType === 'player');
  const today = dayOf(state.time.minute, data);
  return {
    id: s.id, name: def.name, icon: def.icon, result: s.result, stars: s.stars,
    daysLeft: Math.max(0, s.endDay - today),
    goals: def.goals.map((g) => ({ title: g.title, value: Math.min(g.target, scenarioGoalValue(state, data, farm, g)), target: g.target })),
    debt: s.debt ? { left: s.debt.left, next: nextInstallment(state, data) } : null,
    season: calendarOf(state.time.minute, data).season.name,
  };
}

/** Postęp scenariuszy (osobny zapis w UI): które są odblokowane. Pierwsze dwa od razu, kolejne po wygraniu poprzedniego. */
export function unlockedScenarios(data, progress = {}) {
  const order = data.scenarios.order;
  return order.filter((id, i) => scenarioDef(data, id).unlocked || (i > 0 && (progress[order[i - 1]]?.stars ?? 0) > 0));
}

export { MPD };
