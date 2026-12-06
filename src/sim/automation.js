// Etap 5.1 (4a, 4c, 4d): automatyzacja rutyny.
// - Sprzęt automatyzujący (automation.json → devices): urządzenie należy do miejsca – kurnika (coop.auto),
//   budynku ze zwierzętami (b.auto) albo do całego ogródka / pola / pasieki (farm.auto[kind]).
//   Działa przez współczynniki (autoFactor: pojemność zasobnika, brud, chwasty, rójki) albo przez
//   polecenia „byMachine” (taśma na jajka, dojarka przewodowa, wóz paszowy, podkarmiaczki) i proste
//   doglądanie co godzinę (poidła z zaworem, linia kroplująca). Opłaty dzienne – o północy.
// - Obchód gospodarza (farmRound): jednym kliknięciem proste czynności w miejscach bez pomocnika.
// - Ikony uwagi (attentionList): co wymaga ręki gospodarza i jaka akcja to załatwia.
// - Pomiar rutyny (countAction): udział czynności rutynowych w akcjach gracza i botów.
import { dayOf, calendarOf } from './time.js';
import { isUnlocked } from './progression.js';
import { canSpend, spend, roundMoney } from './economy.js';
import { feederCapacity, dailyFeedNeed } from './animals.js';
import { beastsIn, isLactating, milkingWindow, speciesOf, dailyNeed, troughCapacity, feedsOf } from './farming/livestock.js';
import { rabbitsIn } from './branches/rabbits.js';
import { hasTool } from './farming/machines.js';
import { capacityOf, usedPlaces } from './capacity.js';
import { coopLevelDef } from './state.js';

const fail = (error, extra = {}) => ({ ok: false, error, ...extra });
const r3 = (x) => Math.round(x * 1000) / 1000;

export function deviceDef(data, id) {
  return data.automation.devices[id] ?? null;
}

/** Rodzaj miejsca dla sprzętu: coop | hutch | pig | cowshed (budynek) albo garden | field | apiary. */
export function placeKind(data, place) {
  if (!place) return null;
  if (Array.isArray(place.nest)) return 'coop';
  const sp = speciesOf(data, place.type);
  if (sp === 'rabbit') return 'hutch';
  if (sp === 'pig') return 'pig';
  if (sp === 'cow') return 'cowshed';
  return null;
}

/** Urządzenia, które pasują do rodzaju miejsca: [[id, def]]. */
export function devicesFor(data, kind) {
  return Object.entries(data.automation.devices).filter(([, d]) => d.place === kind);
}

/** Obiekt z urządzeniami miejsca (place = kurnik/budynek albo nazwa: garden | field | apiary). */
export function devicesOf(farm, place) {
  if (typeof place === 'string') return farm.auto?.[place] ?? {};
  return place?.auto ?? {};
}

export function hasDevice(farm, place, id) {
  return Boolean(devicesOf(farm, place)[id]);
}

/** Iloczyn współczynnika (capacityFactor, dirtFactor, weedsFactor, swarmFactor) z urządzeń miejsca. */
export function autoFactor(data, auto, key) {
  let f = 1;
  for (const [id, on] of Object.entries(auto ?? {})) {
    const v = on ? data.automation.devices[id]?.[key] : undefined;
    if (typeof v === 'number') f *= v;
  }
  return f;
}

/** Najmniejsza wilgotność ziemi z linii kroplującej / deszczowni (0 = brak). */
export function autoMoisture(data, auto) {
  let m = 0;
  for (const [id, on] of Object.entries(auto ?? {})) if (on) m = Math.max(m, data.automation.devices[id]?.moistureMin ?? 0);
  return m;
}

/** Urządzenie miejsca wykonujące daną czynność (np. 'water'), albo null. */
export function deviceFor(data, farm, place, task) {
  for (const [id, on] of Object.entries(devicesOf(farm, place))) if (on && data.automation.devices[id]?.task === task) return id;
  return null;
}

/** Wszystkie miejsca pracy gospodarstwa (rewir pomocnika, obchód, ikony uwagi). */
export function workPlaces(data, farm) {
  const P = data.automation.places;
  const out = farm.coops.map((c, i) => ({ id: c.id, kind: 'coop', obj: c, icon: P.coop.icon, name: farm.coops.length > 1 ? `${P.coop.name} ${i + 1}` : P.coop.name }));
  const counts = {};
  for (const b of farm.buildings ?? []) {
    const kind = placeKind(data, b);
    if (!kind) continue;
    counts[kind] = (counts[kind] ?? 0) + 1;
    out.push({ id: b.id, kind, obj: b, icon: data.buildings[b.type]?.icon ?? P[kind].icon, name: `${data.buildings[b.type]?.name ?? P[kind].name}${counts[kind] > 1 ? ` ${counts[kind]}` : ''}` });
  }
  if ((farm.beds ?? []).some((b) => b.garden)) out.push({ id: 'garden', kind: 'garden', icon: P.garden.icon, name: P.garden.name });
  if ((farm.beds ?? []).some((b) => !b.garden)) out.push({ id: 'field', kind: 'field', icon: P.field.icon, name: P.field.name });
  if ((farm.hives ?? []).length) out.push({ id: 'apiary', kind: 'apiary', icon: P.apiary.icon, name: P.apiary.name });
  return out;
}

export function findWorkPlace(data, farm, id) {
  return workPlaces(data, farm).find((p) => p.id === id) ?? null;
}

// ---------- zakup sprzętu ----------
export const automationHandlers = {
  /** Zakup urządzenia do miejsca: { placeId, device }. */
  buyDevice(state, data, farm, { placeId, device }) {
    const def = deviceDef(data, device);
    if (!def) return fail('unknownDevice');
    const place = findWorkPlace(data, farm, placeId);
    if (!place || place.kind !== def.place) return fail('wrongPlace');
    if (!isUnlocked(data, farm, def.unlock)) return fail('locked');
    const target = place.obj ?? null;
    if (hasDevice(farm, target ?? placeId, device)) return fail('alreadyOwned');
    if (!canSpend(data, farm, def.cost)) return fail('notEnoughCash', { needed: def.cost });
    spend(farm, def.cost, 'upgrades');
    if (target) target.auto = { ...(target.auto ?? {}), [device]: true };
    else {
      farm.auto = farm.auto ?? {};
      farm.auto[placeId] = { ...(farm.auto[placeId] ?? {}), [device]: true };
    }
    return { ok: true, events: [{ type: 'deviceBought', farmId: farm.id, placeId, device }] };
  },
};

// ---------- działanie urządzeń ----------
/** Co godzinę: poidła z zaworem, linia kroplująca / deszczownia, poidło dla pszczół. */
export function automationHourly(state, data, farm) {
  for (const c of farm.coops) if (deviceFor(data, farm, c, 'water')) c.water = 1;
  for (const b of farm.buildings ?? []) if (b.auto && deviceFor(data, farm, b, 'water')) b.water = 1;
  if (farm.auto?.apiary && deviceFor(data, farm, 'apiary', 'water') && (farm.hives ?? []).length) farm.beeWater = 1;
  for (const kind of ['garden', 'field']) {
    const dev = deviceFor(data, farm, kind, 'water');
    if (!dev) continue;
    const min = deviceDef(data, dev).moistureMin ?? 0.5;
    for (const bed of farm.beds ?? []) if (Boolean(bed.garden) === (kind === 'garden') && bed.moisture < min) bed.moisture = min;
  }
}

/** O północy: opłaty dzienne za prąd, wodę i paliwo urządzeń. */
export function automationMidnight(state, data, farm, events) {
  let total = 0;
  const add = (auto) => {
    for (const [id, on] of Object.entries(auto ?? {})) if (on) total += data.automation.devices[id]?.fee ?? 0;
  };
  for (const c of farm.coops) add(c.auto);
  for (const b of farm.buildings ?? []) add(b.auto);
  for (const auto of Object.values(farm.auto ?? {})) add(auto);
  total = roundMoney(total);
  if (total > 0) {
    spend(farm, total, 'power');
    farm.autoFeesYesterday = total;
  } else farm.autoFeesYesterday = 0;
  return total;
}

/** Ile paszy zmieści koryto/karmnik z zasobnikiem (do planu karmienia: „do pełna”). */
export function fillDays(data, b) {
  return autoFactor(data, b?.auto, 'capacityFactor') > 1 ? 30 : 1.3;
}

/**
 * Polecenia urządzeń w tej minucie (przez zwykły dispatch, z byMachine): taśma na jajka, dojarka przewodowa,
 * wóz paszowy (o 6:00 z zapasów) i podkarmiaczki (jesienią o 9:00). planFeed – feedPlan z helpers.js.
 */
export function deviceCommands(state, data, farm, mod, planFeed) {
  const cmds = [];
  const fid = farm.id;
  const by = { byMachine: true };
  if (mod % 60 === 20) {
    for (const c of farm.coops) if (c.nest.length && deviceFor(data, farm, c, 'eggs')) cmds.push({ type: 'collectEggs', farmId: fid, coopId: c.id, ...by });
  }
  for (const b of farm.buildings ?? []) {
    if (!b.auto) continue;
    if (b.type === 'cowshed' && deviceFor(data, farm, b, 'milk')) {
      const win = data.livestock.cow.milkings.find((m) => Math.round(m.from * 60) + 5 === mod);
      if (win && beastsIn(farm, b.id).some((a) => isLactating(a) && !a.milked[win.id])) cmds.push({ type: 'milk', farmId: fid, buildingId: b.id, ...by });
    }
    if (mod === 6 * 60 && b.auto.feedWagon) {
      for (const p of planFeed(data, farm, b, fillDays(data, b))) cmds.push({ type: 'feedTrough', farmId: fid, buildingId: b.id, item: p.item, qty: p.qty, ...by });
    }
  }
  if (mod === 9 * 60 && (farm.hives ?? []).length && deviceFor(data, farm, 'apiary', 'feedBees')) {
    const F = data.bees.feeding;
    if (F.seasons.includes(calendarOf(state.time.minute, data).season.id) && farm.hives.some((h) => h.stores < F.winterNeed)) cmds.push({ type: 'feedBees', farmId: fid, hiveId: null, portions: 1, ...by });
  }
  return cmds;
}

// ---------- obchód gospodarza ----------
/** Miejsca, którymi zajmuje się dziś któryś z pomocników (obchód je pomija). */
export function helperCoveredPlaces(farm) {
  const s = new Set();
  for (const h of farm.helpers ?? []) {
    if (h.absentToday) continue;
    for (const id of h.rewir ?? []) s.add(id);
  }
  return s;
}

/**
 * Lista prostych poleceń obchodu (bez decyzji: nie sprzedaje, nie sieje, nie rozmnaża).
 * Zwraca { cmds, notes } – notes: czego nie dało się zrobić (np. brak paszy).
 */
export function roundCommands(state, data, farm, planFeed, { skip = helperCoveredPlaces(farm) } = {}) {
  const R = data.automation.round;
  const cmds = [];
  const notes = new Set();
  const fid = farm.id;
  const by = { byRound: true };
  const perBag = data.balance.feed.portionsPerBag;
  let feedBags = farm.inventory.feed ?? 0;
  for (const c of farm.coops) {
    if (skip.has(c.id)) continue;
    if (c.nest.length) cmds.push({ type: 'collectEggs', farmId: fid, coopId: c.id, ...by });
    if (c.water < R.waterBelow) cmds.push({ type: 'refillWater', farmId: fid, coopId: c.id, ...by });
    if (c.dirt > R.cleanAbove) cmds.push({ type: 'cleanCoop', farmId: fid, coopId: c.id, ...by });
    const fit = Math.floor((feederCapacity(data, farm, c) - c.feeder) / perBag + 1e-9);
    if (fit > 0 && c.feeder < feederCapacity(data, farm, c) * 0.7) {
      if (feedBags > 0) {
        const bags = Math.min(fit, feedBags);
        feedBags -= bags;
        cmds.push({ type: 'fillFeeder', farmId: fid, coopId: c.id, bags, ...by });
      } else notes.add('noFeed');
    }
  }
  for (const b of farm.buildings ?? []) {
    if (skip.has(b.id) || !placeKind(data, b)) continue;
    const herd = speciesOf(data, b.type) === 'rabbit' ? rabbitsIn(farm, b.id) : beastsIn(farm, b.id);
    if (!herd.length) continue;
    if (b.type === 'cowshed' && milkingWindow(state, data) && !hasTool(farm, 'milker') && !deviceFor(data, farm, b, 'milk') && herd.some((a) => isLactating(a))) {
      cmds.push({ type: 'milk', farmId: fid, buildingId: b.id, ...by });
    }
    if (b.water < R.waterBelow) cmds.push({ type: 'waterBuilding', farmId: fid, buildingId: b.id, ...by });
    if (b.dirt > R.cleanAbove) cmds.push({ type: 'cleanBuilding', farmId: fid, buildingId: b.id, ...by });
    const need = dailyNeed(data, farm, b);
    if (need > 0 && b.trough < Math.min(troughCapacity(data, b), need * 1.3) * 0.7) {
      const plan = planFeed(data, farm, b, fillDays(data, b));
      if (!plan.length) notes.add('noFeed');
      for (const p of plan) cmds.push({ type: 'feedTrough', farmId: fid, buildingId: b.id, item: p.item, qty: p.qty, ...by });
    }
  }
  if (farm.scraps?.buckets && !(farm.buildings ?? []).every((b) => speciesOf(data, b.type) !== 'pig' || skip.has(b.id))) cmds.push({ type: 'collectScraps', farmId: fid, ...by });
  if ((farm.hives ?? []).length && !skip.has('apiary') && (farm.beeWater ?? 1) < R.waterBelow) cmds.push({ type: 'waterBees', farmId: fid, ...by });
  if (!skip.has('garden')) {
    const dry = (farm.beds ?? []).filter((b) => b.garden && b.crop && b.moisture < 0.3 && !farm.work?.queue?.some((t) => t.bedId === b.id));
    if (dry.length) cmds.push({ type: 'fieldWork', farmId: fid, bedIds: dry.map((b) => b.id), action: 'water', method: 'hand', ...by });
  }
  return { cmds, notes: [...notes] };
}

/**
 * Czy obchód ma sens (dla botów – jak gracz, który rusza się, gdy widzi ikonę „!”): coś wymaga uwagi
 * w miejscu bez pomocnika, czekają resztki od sąsiadów albo trzeba podlać ogródek.
 */
export function needsRound(state, data, farm) {
  const skip = helperCoveredPlaces(farm);
  // puste koryto liczy się tylko wtedy, gdy w magazynie jest czym je napełnić
  const canFeed = (placeId) => {
    const b = (farm.buildings ?? []).find((x) => x.id === placeId);
    return Boolean(b && Object.keys(feedsOf(data, speciesOf(data, b.type)) ?? {}).some((it) => (farm.inventory[it] ?? 0) > 0));
  };
  if (attentionList(state, data, farm).some((a) => !skip.has(a.placeId) && (a.action || (a.reason === 'feed' && canFeed(a.placeId))))) return true;
  if (farm.scraps?.buckets && (farm.buildings ?? []).some((b) => speciesOf(data, b.type) === 'pig' && !skip.has(b.id))) return true;
  if ((farm.hives ?? []).length && !skip.has('apiary') && (farm.beeWater ?? 1) < data.automation.round.waterBelow) return true;
  return !skip.has('garden') && (farm.beds ?? []).some((b) => b.garden && b.crop && b.moisture < 0.3 && !farm.work?.queue?.some((t) => t.bedId === b.id));
}

/** Polecenie „farmRound”: apply – funkcja wykonująca pojedyncze polecenie (applyCommand). */
export function runFarmRound(state, data, farm, apply, planFeed) {
  if (!isUnlocked(data, farm, data.automation.round.unlock)) return fail('locked');
  const { cmds, notes } = roundCommands(state, data, farm, planFeed);
  const events = [];
  let done = 0;
  for (const c of cmds) {
    const r = apply(c);
    if (r.ok) {
      done += 1;
      events.push(...r.events);
    }
  }
  if (!done && !notes.length) return fail('nothingToDo');
  events.push({ type: 'farmRoundDone', farmId: farm.id, done, notes });
  return { ok: true, events };
}

// ---------- ikony uwagi ----------
/**
 * Co wymaga ręki gospodarza: [{ placeId, icon, reason, text, action }] – action to polecenie,
 * które załatwia sprawę jednym stuknięciem (albo null – wtedy UI otwiera okno miejsca).
 */
export function attentionList(state, data, farm) {
  const A = data.automation.attention;
  const out = [];
  const season = calendarOf(state.time.minute, data).season;
  const fid = farm.id;
  for (const c of farm.coops) {
    const hens = farm.animals.filter((a) => a.coopId === c.id && !a.escaped);
    const need = hens.reduce((s, a) => s + dailyFeedNeed(data, farm, a, season), 0);
    if (c.nest.length >= Math.max(4, coopLevelDef(data, c).nestCapacity * A.nestShare) && !deviceFor(data, farm, c, 'eggs')) out.push({ placeId: c.id, icon: '🥚', reason: 'nest', text: `${c.nest.length} jajek w gniazdach`, action: { type: 'collectEggs', farmId: fid, coopId: c.id } });
    if (need > 0 && c.feeder < need * A.feedDays) out.push({ placeId: c.id, icon: '🌾', reason: 'feed', text: 'Pusty karmnik', action: farm.inventory.feed > 0 ? { type: 'fillFeeder', farmId: fid, coopId: c.id } : null });
    if (c.water < A.water) out.push({ placeId: c.id, icon: '💧', reason: 'water', text: 'Brak wody', action: { type: 'refillWater', farmId: fid, coopId: c.id } });
    if (c.dirt >= A.dirt) out.push({ placeId: c.id, icon: '🧹', reason: 'dirty', text: 'Brudno', action: { type: 'cleanCoop', farmId: fid, coopId: c.id } });
  }
  for (const b of farm.buildings ?? []) {
    if (!placeKind(data, b)) continue;
    const herd = speciesOf(data, b.type) === 'rabbit' ? rabbitsIn(farm, b.id) : beastsIn(farm, b.id);
    if (!herd.length) continue;
    const need = dailyNeed(data, farm, b);
    if (need > 0 && b.trough < need * A.feedDays) out.push({ placeId: b.id, icon: '🌾', reason: 'feed', text: 'Puste koryto', action: null });
    if (b.water < A.water) out.push({ placeId: b.id, icon: '💧', reason: 'water', text: 'Brak wody', action: { type: 'waterBuilding', farmId: fid, buildingId: b.id } });
    if (b.dirt >= A.dirt) out.push({ placeId: b.id, icon: '🧹', reason: 'dirty', text: 'Brudno', action: { type: 'cleanBuilding', farmId: fid, buildingId: b.id } });
    if (b.type === 'cowshed' && milkingWindow(state, data) && !hasTool(farm, 'milker') && !deviceFor(data, farm, b, 'milk')) {
      const win = milkingWindow(state, data);
      if (herd.some((a) => isLactating(a) && !a.milked?.[win.id])) out.push({ placeId: b.id, icon: '🥛', reason: 'milk', text: 'Czas doić', action: { type: 'milk', farmId: fid, buildingId: b.id } });
    }
    if (usedPlaces(farm, b) >= capacityOf(data, b)) out.push({ placeId: b.id, icon: '🚧', reason: 'full', text: 'Pełna zagroda', action: null });
  }
  return out;
}

// ---------- pomiar: rutyna vs decyzje ----------
/** 'routine' | 'decision' | null (polecenie nie jest akcją gracza: pomocnik, maszyna, obchód, ustawienia). */
export function actionKind(data, cmd) {
  if (!cmd || cmd.byHelper || cmd.byMachine || cmd.byRound || cmd.auto) return null;
  const R = data.automation.routine;
  if (R.ignore.includes(cmd.type)) return null;
  if (cmd.type === 'fieldWork') return R.routineFieldActions.includes(cmd.action) ? 'routine' : 'decision';
  return R.commands.includes(cmd.type) ? 'routine' : 'decision';
}

/** Licznik akcji gospodarstwa: farm.actions = { day, routine, decision, log: [{ day, routine, decision }] }. */
export function countAction(state, data, farm, cmd) {
  const kind = actionKind(data, cmd);
  if (!kind) return;
  const day = dayOf(state.time.minute, data);
  const a = (farm.actions ??= { day, routine: 0, decision: 0, log: [] });
  if (a.day !== day) {
    a.log.push({ day: a.day, routine: a.routine, decision: a.decision });
    if (a.log.length > data.automation.routine.historyDays) a.log.shift();
    a.day = day;
    a.routine = 0;
    a.decision = 0;
  }
  a[kind] += 1;
  const year = calendarOf(state.time.minute, data).year;
  a.byYear ??= {};
  const y = (a.byYear[year] ??= { routine: 0, decision: 0, days: 0, lastDay: null });
  y[kind] += 1;
  if (kind === 'routine') {
    // które czynności są najczęstszą rutyną (raport balansu: npm run sim -- --start all)
    y.types ??= {};
    y.types[cmd.type] = (y.types[cmd.type] ?? 0) + 1;
  }
  if (y.lastDay !== day) {
    y.days += 1;
    y.lastDay = day;
  }
}

/** Udział rutyny w akcjach z ostatnich dni (lub z podanego zakresu dni). */
export function routineShare(farm, fromDay = -Infinity, toDay = Infinity) {
  const a = farm.actions;
  if (!a) return { routine: 0, decision: 0, share: 0, days: 0 };
  const rows = [...a.log, { day: a.day, routine: a.routine, decision: a.decision }].filter((r) => r.day >= fromDay && r.day <= toDay);
  const routine = rows.reduce((s, r) => s + r.routine, 0);
  const decision = rows.reduce((s, r) => s + r.decision, 0);
  return { routine, decision, share: routine + decision ? r3(routine / (routine + decision)) : 0, days: rows.length };
}

