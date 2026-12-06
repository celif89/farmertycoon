// Pomocnicy ze wsi (kilku – limit zależy od poziomu). Każdy ma umiejętności (drób, obora, pole, maszyny),
// które rosną z doświadczeniem, dniówkę i zadowolenie (za niska dniówka → odchodzi, czasem do konkurencji).
// Etap 5.1: gracz wskazuje każdemu REWIR (kurniki, budynki, ogródek, pole, pasieka), ZADANIA w kolejności ważności
// (szablony: Drobiarz, Oborowy, Ogrodnik, Pszczelarz, Złota rączka) i GODZINY (rano / po południu / cały dzień).
// Pomocnik ma budżet minut na dzień (rośnie z umiejętnością – szybciej pracuje); czego nie zdąży, trafia do
// raportu dnia z powodem (brak czasu, paszy, umiejętności). Urządzenia (automation.js) zdejmują mu pracę.
// Pomocnik pracuje PRZEZ TE SAME POLECENIA co gracz (dispatch z byHelper: true). Na polu bierze zadania z kolejki
// (src/sim/farming/work.js), gdy ma zadanie „field” i pole/ogródek w rewirze.
import { random, pick } from './rng.js';
import { dayOf, minuteOfDay, calendarOf } from './time.js';
import { feederCapacity } from './animals.js';
import { isUnlocked } from './progression.js';
import { beastsIn, isLactating, milkingWindow, dailyNeed, troughCapacity, speciesOf, feedsOf } from './farming/livestock.js';
import { rabbitsIn } from './branches/rabbits.js';
import { workPlaces, deviceFor, autoFactor, fillDays } from './automation.js';
import { hasTool } from './farming/machines.js';
import { hiveHoney } from './branches/apiary.js';

const ABSENT_REASONS = ['zaspał', 'poszedł na urodziny babci', 'pomaga ojcu przy sianie', 'złapał katar', 'pojechał do miasteczka', 'ma wesele w rodzinie'];
const AREAS = ['poultry', 'barn', 'field', 'machines'];

export function helperCandidates(state, data) {
  const taken = new Set(state.farms.flatMap((f) => (f.helpers ?? []).map((h) => h.name)));
  return data.balance.helper.names.filter((n) => !taken.has(n));
}

/** Ilu pomocników może zatrudnić gospodarstwo (odblokowania: helper, helper2, helper3). */
export function helperSlots(data, farm) {
  return ['helper', 'helper2', 'helper3'].filter((f) => isUnlocked(data, farm, f)).length;
}

export function avgSkill(h) {
  return AREAS.reduce((s, a) => s + (h.skills?.[a] ?? 0), 0) / AREAS.length;
}

/** Dniówka, jakiej pomocnik oczekuje (rośnie z umiejętnościami). */
export function expectedWage(data, h) {
  const c = data.balance.helper;
  const factor = (c.hours?.[h.hours] ?? c.hours?.day)?.wageFactor ?? 1; // pół dnia = mniejsza dniówka
  return Math.round((c.wageBase + c.satisfaction.expectedPerSkill * avgSkill(h) + c.wagePerSkill * avgSkill(h) * 0.5) * factor * 100) / 100;
}

/** Zgodność ze starym API: dniówka pomocnika. */
export function helperWage(data, h) {
  return h.wage ?? expectedWage(data, h);
}

export function findHelper(farm, name) {
  return (farm.helpers ?? []).find((h) => h.name === name) ?? null;
}

/** Kandydat: umiejętności „losowe, ale stałe” dla imienia (żeby okno zatrudnienia nie zmieniało się co klatkę). */
export function candidateSkills(state, data, name) {
  const base = data.balance.helper.startSkill;
  let h = 0;
  for (const ch of `${name}${state.seed}`) h = (h * 31 + ch.charCodeAt(0)) >>> 0;
  const skills = {};
  AREAS.forEach((a, i) => {
    const r = ((h >>> (i * 5)) % 23) / 100; // 0..0.22
    skills[a] = Math.round((base - 0.12 + r) * 100) / 100;
  });
  const special = AREAS[h % AREAS.length];
  skills[special] = Math.min(0.8, Math.round((skills[special] + 0.25) * 100) / 100);
  // pasieka – osobna umiejętność (nie liczy się do dniówki); co piąty kandydat to „pszczelarz”
  const bees = base - 0.12 + ((h >>> 20) % 23) / 100 + (h % 5 === 0 ? data.balance.helper.beekeeperBonus : 0);
  skills.bees = Math.min(0.85, Math.round(bees * 100) / 100);
  return skills;
}

export function createHelper(state, data, name, farm = null) {
  const cfg = data.balance.helper;
  const plan = farm ? templatePlan(data, farm, 'zlota') : { tasks: [...cfg.templates.zlota.tasks], rewir: [] };
  const h = {
    name,
    skills: candidateSkills(state, data, name),
    hours: 'day',
    tasks: plan.tasks,
    rewir: plan.rewir,
    template: 'zlota',
    known: farm ? workPlaces(data, farm).map((p) => p.id) : [],
    trade: true,
    report: null,
    lastReport: null,
    buyFeed: false,
    hiredDay: dayOf(state.time.minute, data),
    absentToday: false,
    absentReason: '',
    daysWorked: 0,
    satisfaction: cfg.satisfaction.start,
    wage: 0,
  };
  h.wage = expectedWage(data, h);
  return h;
}

/** O północy: dniówki za wczoraj, zadowolenie, odejścia, nieobecności. pay(farm, amount). */
export function helperMidnight(state, data, farm, events, pay) {
  if (!farm.helpers?.length) return;
  const cfg = data.balance.helper;
  const S = cfg.satisfaction;
  const festival = state.events.festivalDay === dayOf(state.time.minute, data);
  for (const h of [...farm.helpers]) {
    normalizeHelper(data, farm, h);
    if (!h.absentToday) {
      pay(farm, h.wage);
      h.daysWorked += 1;
    }
    // raport dnia (etap 5.1): co zrobił i czego nie zdążył – z powodem
    if (h.report && !h.absentToday) {
      h.lastReport = h.report;
      const missed = Object.values(h.report.missed);
      events.push({ type: 'helperReport', farmId: farm.id, name: h.name, done: h.report.done, missed });
    }
    h.report = null;
    h.doing = null;
    const expected = expectedWage(data, h);
    if (h.wage < expected * S.lowWage) h.satisfaction = Math.max(0, h.satisfaction - S.dropPerDay * (1 - h.wage / expected) * 3);
    else h.satisfaction = Math.min(1, h.satisfaction + S.riseDaily);
    h.satisfaction = Math.round(h.satisfaction * 1000) / 1000;
    if (h.satisfaction < S.quitBelow) {
      farm.helpers = farm.helpers.filter((x) => x !== h);
      // odchodzi do konkurencji, jeśli ktoś ma wolne miejsce
      const rival = state.farms.find((f) => f !== farm && !f.bankrupt && f.ownerType === 'ai' && (f.helpers?.length ?? 0) < helperSlots(data, f) && data.ai.profiles[f.profile]?.helper);
      if (rival) {
        h.satisfaction = S.start;
        h.wage = Math.round(expected * 1.1 * 100) / 100;
        Object.assign(h, templatePlan(data, rival, 'zlota'), { template: 'zlota', known: workPlaces(data, rival).map((p) => p.id), hours: 'day' });
        rival.helpers.push(h);
      }
      events.push({ type: 'helperQuit', farmId: farm.id, name: h.name, toFarmId: rival?.id ?? null });
      continue;
    }
    const chance = festival ? cfg.festivalAbsent : cfg.absentBase * (1 - avgSkill(h));
    h.absentToday = random(state) < chance;
    h.absentReason = festival ? 'poszedł na festyn' : pick(state, ABSENT_REASONS);
    if (h.absentToday) events.push({ type: 'helperAbsent', farmId: farm.id, name: h.name, reason: h.absentReason });
  }
}

/** Plan karmienia budynku z zapasów: lista { item, qty } (najpierw własne pasze). */
export function feedPlan(data, farm, b, days = 1.3) {
  const sp = speciesOf(data, b.type);
  const need = dailyNeed(data, farm, b) * days * (sp === 'cow' ? 1 - Math.min(0.9, farm.grazeShare ?? 0) : 1);
  let missing = Math.min(troughCapacity(data, b), need) - b.trough;
  const plan = [];
  if (missing <= 0.5) return plan;
  const order = sp === 'cow' ? ['silage', 'hay', 'barley', 'feed'] : sp === 'rabbit' ? data.rabbits.feedOrder : ['potato', 'barley', 'wheat', 'silage', 'feed'];
  const feeds = feedsOf(data, sp);
  for (const item of order) {
    if (missing <= 0.5) break;
    const have = farm.inventory[item] ?? 0;
    if (have <= 0) continue;
    const per = feeds[item].value;
    const qty = Math.min(have, Math.ceil(missing / per));
    if (qty <= 0) continue;
    plan.push({ item, qty });
    missing -= qty * per;
  }
  return plan;
}

/** Czy pomocnik jest „pszczelarzem” (umiejętność pasieki co najmniej beekeeperSkill). */
export function isBeekeeper(data, h) {
  return (h.skills?.bees ?? 0) >= data.balance.helper.beekeeperSkill;
}

// ---------- etap 5.1: rewir, zadania, godziny, raport dnia ----------
/** Godziny pracy pomocnika: { name, from, to, wageFactor }. */
export function helperHours(data, h) {
  const H = data.balance.helper.hours;
  return H[h.hours] ?? H.day;
}

/** Czy pomocnik pracuje o tej godzinie (wg godzin pracy i obecności). */
export function helperWorksAt(data, h, hour) {
  if (h.absentToday) return false;
  const hrs = helperHours(data, h);
  return hour >= hrs.from && hour < hrs.to;
}

/** Ile minut pracy dziennie daje pomocnik (budżet czasu). */
export function helperCapacity(data, h) {
  const hrs = helperHours(data, h);
  return Math.round((hrs.to - hrs.from) * 60 * data.balance.helper.workShare);
}

/** Umiejętność pomocnika w danym rodzaju miejsca (kurnik → drób, obora → obora…). */
function skillFor(data, h, kind) {
  const area = data.balance.helper.areaByKind[kind] ?? 'barn';
  return h.skills?.[area] ?? 0;
}

/** Minuty na zadanie (wolniej, gdy pomocnik mało umie). */
function taskMinutes(data, h, kind, task, units = 1) {
  const def = data.balance.helper.taskDefs[task];
  return Math.round((def.minutes * units) / (0.5 + skillFor(data, h, kind)));
}

/** Szablon → { tasks, rewir } (rewir = wszystkie obecne miejsca rodzajów z szablonu). */
export function templatePlan(data, farm, templateId) {
  const t = data.balance.helper.templates[templateId];
  if (!t) return null;
  return { tasks: [...t.tasks], rewir: workPlaces(data, farm).filter((p) => t.kinds.includes(p.kind)).map((p) => p.id) };
}

/**
 * Uzupełnia pola etapu 5.1 (zapisy sprzed rewiru i boty): godziny z grafiku rano/po południu,
 * zadania i rewir ze starych zajęć (kury → Drobiarz, obora → Oborowy, pole → Ogrodnik, pasieka → Pszczelarz).
 */
export function normalizeHelper(data, farm, h) {
  if (Array.isArray(h.tasks) && Array.isArray(h.rewir) && h.hours) return h;
  const H = data.balance.helper;
  const sch = h.schedule ?? { morning: 'poultry', afternoon: 'poultry' };
  const m = sch.morning && sch.morning !== 'none';
  const a = sch.afternoon && sch.afternoon !== 'none';
  h.hours = h.hours ?? (m && a ? 'day' : m ? 'morning' : a ? 'afternoon' : 'day');
  const duties = [...new Set([sch.morning, sch.afternoon].filter((d) => d && d !== 'none'))];
  const templates = duties.map((d) => H.dutyTemplate[d]).filter(Boolean);
  const tasks = [];
  const kinds = new Set();
  for (const id of templates.length ? templates : ['drobiarz']) {
    for (const t of H.templates[id].tasks) if (!tasks.includes(t)) tasks.push(t);
    for (const k of H.templates[id].kinds) kinds.add(k);
  }
  h.tasks = h.tasks ?? tasks;
  h.rewir = h.rewir ?? workPlaces(data, farm).filter((p) => kinds.has(p.kind)).map((p) => p.id);
  h.template = h.template ?? (templates.length === 1 ? templates[0] : null);
  h.known = h.known ?? workPlaces(data, farm).map((p) => p.id);
  h.trade = h.trade ?? true;
  h.report = h.report ?? null;
  h.lastReport = h.lastReport ?? null;
  delete h.schedule;
  return h;
}

/** Nowe miejsca (zbudowane po ustawieniu szablonu) trafiają do rewiru pomocnika z tym szablonem. */
export function adoptNewPlaces(data, farm, h) {
  const places = workPlaces(data, farm);
  const known = new Set(h.known ?? []);
  const kinds = h.template ? data.balance.helper.templates[h.template]?.kinds ?? [] : [];
  for (const p of places) {
    if (known.has(p.id)) continue;
    if (kinds.includes(p.kind) && !h.rewir.includes(p.id)) h.rewir.push(p.id);
  }
  const ids = new Set(places.map((p) => p.id));
  h.rewir = h.rewir.filter((id) => ids.has(id)); // zburzone / sprzedane miejsca wypadają
  h.known = places.map((p) => p.id);
}

function report(state, data, h) {
  const day = dayOf(state.time.minute, data);
  if (!h.report || h.report.day !== day) h.report = { day, done: {}, missed: {}, minutes: 0 };
  return h.report;
}

function noteMissed(rep, task, placeId, reason) {
  rep.missed[`${task}:${placeId}`] = { task, placeId, reason };
}

/**
 * Obchód pomocników (godziny z balance.json → helper.rounds): każdy przechodzi swoje zadania w kolejności
 * ważności po miejscach z rewiru, dopóki starcza mu czasu na ten obchód. Zwraca polecenia (dispatch z byHelper).
 */
export function helperRound(state, data, farm) {
  if (!farm.helpers?.length) return [];
  const cfg = data.balance.helper;
  const cmds = [];
  const fid = farm.id;
  const hour = Math.floor(minuteOfDay(state.time.minute, data) / 60);
  const perBag = data.balance.feed.portionsPerBag;
  const season = calendarOf(state.time.minute, data).season.id;
  const B = data.bees;
  for (const h of farm.helpers) {
    normalizeHelper(data, farm, h);
    if (!helperWorksAt(data, h, hour)) continue;
    adoptNewPlaces(data, farm, h);
    const rep = report(state, data, h);
    const hrs = helperHours(data, h);
    const roundsLeft = cfg.rounds.filter((r) => r >= hour && r >= hrs.from && r < hrs.to).length || 1;
    let budget = Math.max(0, (helperCapacity(data, h) - rep.minutes) / roundsLeft);
    const by = { byHelper: true, helperName: h.name };
    const places = workPlaces(data, farm).filter((p) => h.rewir.includes(p.id));
    let feedBags = farm.inventory.feed ?? 0;
    const doing = [];
    /** Próba wykonania: koszt w minutach; brak czasu → raport. */
    const tryDo = (task, place, minutes, make) => {
      if (minutes > budget + 0.01) {
        noteMissed(rep, task, place.id, 'noTime');
        return false;
      }
      const made = make();
      if (!made) return false;
      budget -= minutes;
      rep.minutes += minutes;
      rep.done[task] = (rep.done[task] ?? 0) + 1;
      delete rep.missed[`${task}:${place.id}`];
      doing.push({ task, placeId: place.id });
      return true;
    };
    for (const task of h.tasks) {
      const def = cfg.taskDefs[task];
      if (!def) continue;
      for (const place of places) {
        if (!def.kinds.includes(place.kind)) continue;
        const o = place.obj;
        if (task === 'eggs' && o.nest.length && !deviceFor(data, farm, o, 'eggs')) {
          tryDo(task, place, taskMinutes(data, h, place.kind, task), () => cmds.push({ type: 'collectEggs', farmId: fid, coopId: o.id, ...by }));
        } else if (task === 'water' && o && !deviceFor(data, farm, o, 'water') && o.water < 0.6) {
          tryDo(task, place, taskMinutes(data, h, place.kind, task), () => cmds.push(place.kind === 'coop'
            ? { type: 'refillWater', farmId: fid, coopId: o.id, ...by }
            : { type: 'waterBuilding', farmId: fid, buildingId: o.id, ...by }));
        } else if (task === 'clean' && o && o.dirt > 0.5) {
          tryDo(task, place, taskMinutes(data, h, place.kind, task), () => cmds.push(place.kind === 'coop'
            ? { type: 'cleanCoop', farmId: fid, coopId: o.id, ...by }
            : { type: 'cleanBuilding', farmId: fid, buildingId: o.id, ...by }));
        } else if (task === 'feed' && place.kind === 'coop') {
          const cap = feederCapacity(data, farm, o);
          if (o.feeder >= cap * 0.7) continue;
          const fit = Math.floor((cap - o.feeder) / perBag + 1e-9);
          if (fit <= 0) continue;
          if (feedBags <= 0 && h.buyFeed) {
            cmds.push({ type: 'buy', farmId: fid, item: 'feed', qty: fit, ...by });
            feedBags += fit; // jeśli zakup się nie uda (brak pieniędzy), fillFeeder zwróci noFeed
          }
          if (feedBags <= 0) {
            noteMissed(rep, task, place.id, 'noFeed');
            continue;
          }
          const bags = Math.min(fit, feedBags);
          if (tryDo(task, place, taskMinutes(data, h, place.kind, task), () => cmds.push({ type: 'fillFeeder', farmId: fid, coopId: o.id, bags, ...by }))) feedBags -= bags;
        } else if (task === 'feed' && o) {
          if (o.auto?.feedWagon) continue; // wóz paszowy robi to sam
          const herd = place.kind === 'hutch' ? rabbitsIn(farm, o.id) : beastsIn(farm, o.id);
          if (!herd.length) continue;
          const need = dailyNeed(data, farm, o);
          if (need <= 0 || o.trough >= Math.min(troughCapacity(data, o), need * 1.3) * 0.7) continue;
          const plan = feedPlan(data, farm, o, fillDays(data, o));
          if (!plan.length) {
            noteMissed(rep, task, place.id, 'noFeed');
            continue;
          }
          tryDo(task, place, taskMinutes(data, h, place.kind, task), () => {
            for (const p of plan) cmds.push({ type: 'feedTrough', farmId: fid, buildingId: o.id, item: p.item, qty: p.qty, ...by });
            return true;
          });
        } else if (task === 'milk' && place.kind === 'cowshed') {
          if (!milkingWindow(state, data) || hasTool(farm, 'milker') || deviceFor(data, farm, o, 'milk')) continue;
          const win = milkingWindow(state, data);
          const cows = beastsIn(farm, o.id).filter((a) => isLactating(a) && !a.milked?.[win.id]);
          if (!cows.length) continue;
          tryDo(task, place, taskMinutes(data, h, place.kind, task, cows.length), () => cmds.push({ type: 'milk', farmId: fid, buildingId: o.id, ...by }));
        } else if (task === 'scraps' && place.kind === 'pig' && farm.scraps?.buckets) {
          tryDo(task, place, taskMinutes(data, h, place.kind, task), () => cmds.push({ type: 'collectScraps', farmId: fid, buildingId: o.id, ...by }));
        } else if (task === 'gardenWater' && place.kind === 'garden' && !deviceFor(data, farm, 'garden', 'water')) {
          const dry = (farm.beds ?? []).filter((b) => b.garden && b.crop && b.moisture < 0.3 && !farm.work?.queue?.some((t) => t.bedId === b.id));
          if (dry.length) tryDo(task, place, taskMinutes(data, h, place.kind, task, dry.length), () => cmds.push({ type: 'fieldWork', farmId: fid, bedIds: dry.map((b) => b.id), action: 'water', method: 'hand', ...by }));
        } else if (task === 'bees' && place.kind === 'apiary') {
          beeTasks(state, data, farm, h, season, B, (what, units, make) => tryDo(task, place, taskMinutes(data, h, place.kind, task, units), make), (reason) => noteMissed(rep, task, place.id, reason), cmds, by);
        }
      }
    }
    h.doing = { at: state.time.minute, list: doing };
  }
  return cmds;
}

/** Zadania przy pasiece (rój, miodobranie, dokarmianie, wylotki, leczenie). Bez stroju – odmowa. */
function beeTasks(state, data, farm, h, season, B, tryDo, missed, cmds, by) {
  const fid = farm.id;
  if (!farm.upgrades?.beeSuit) {
    cmds.push({ type: 'helperRefuse', farmId: fid, reason: 'noBeeSuit', ...by });
    missed('noSuit');
    return;
  }
  if (farm.swarm) tryDo('swarm', 2, () => cmds.push({ type: 'catchSwarm', farmId: fid, ...by }));
  if (B.harvest.seasons.includes(season) && farm.hives.some((x) => hiveHoney(x) >= B.harvest.minKg * 2) && (farm.inventory.jar ?? 0) >= 1) {
    tryDo('harvest', farm.hives.length, () => cmds.push({ type: 'harvestHoney', farmId: fid, hiveId: null, ...by }));
  }
  if (B.feeding.seasons.includes(season) && !deviceFor(data, farm, 'apiary', 'feedBees')) {
    for (const x of farm.hives) if (x.stores < B.feeding.winterNeed) tryDo('feed', 1, () => cmds.push({ type: 'feedBees', farmId: fid, hiveId: x.id, portions: 1, ...by }));
  }
  if ((farm.beeWater ?? 1) < 0.6 && !deviceFor(data, farm, 'apiary', 'water')) tryDo('water', 0.5, () => cmds.push({ type: 'waterBees', farmId: fid, ...by }));
  if (B.threats.miceSeasons.includes(season)) for (const x of farm.hives) if (!x.entranceReduced) tryDo('entrance', 0.3, () => cmds.push({ type: 'setEntrance', farmId: fid, hiveId: x.id, reduced: true, ...by }));
  for (const x of farm.hives) {
    if (x.sickUntil <= state.time.minute) continue;
    if (isBeekeeper(data, h)) tryDo('treat', 1, () => cmds.push({ type: 'treatBees', farmId: fid, hiveId: x.id, ...by }));
    else missed('noSkill');
  }
}

/**
 * Obciążenie pomocnika: ile minut pracy dziennie potrzeba w jego rewirze (bez tego, co robią urządzenia)
 * vs ile daje radę. Do paska „ile pracy vs ile pracownik daje radę”.
 */
export function helperLoad(state, data, farm, h) {
  normalizeHelper(data, farm, h);
  const cfg = data.balance.helper;
  let need = 0;
  const places = workPlaces(data, farm).filter((p) => h.rewir.includes(p.id));
  for (const task of h.tasks) {
    const def = cfg.taskDefs[task];
    if (!def) continue;
    for (const p of places) {
      if (!def.kinds.includes(p.kind)) continue;
      let units = 1;
      let perDay = def.perDay;
      const o = p.obj;
      if (task === 'eggs' && deviceFor(data, farm, o, 'eggs')) continue;
      if (task === 'water' && deviceFor(data, farm, o, 'water')) continue;
      if (task === 'clean') perDay *= autoFactor(data, o?.auto, 'dirtFactor');
      if (task === 'feed') {
        if (o?.auto?.feedWagon) continue;
        perDay /= autoFactor(data, o?.auto, 'capacityFactor');
        if (p.kind === 'coop') perDay *= 0.3; // karmnik kurnika mieści paszę na kilka dni
        const herd = p.kind === 'coop' ? 1 : (p.kind === 'hutch' ? rabbitsIn(farm, o.id) : beastsIn(farm, o.id)).length;
        if (!herd) continue;
      }
      if (task === 'milk') {
        if (hasTool(farm, 'milker') || deviceFor(data, farm, o, 'milk')) continue;
        units = beastsIn(farm, o.id).filter((a) => isLactating(a)).length;
      }
      if (task === 'scraps' && !farm.scraps) continue;
      if (task === 'gardenWater') {
        if (deviceFor(data, farm, 'garden', 'water')) continue;
        units = (farm.beds ?? []).filter((b) => b.garden && b.crop).length;
      }
      if (task === 'bees') units = (farm.hives ?? []).length;
      need += taskMinutes(data, h, p.kind, task, units) * perDay;
    }
  }
  return { need: Math.round(need), capacity: helperCapacity(data, h) };
}

/** Po każdej akcji gospodarza: nowe / zburzone miejsca w rewirach pomocników. */
export function syncHelperPlaces(data, farm) {
  for (const h of farm.helpers ?? []) {
    normalizeHelper(data, farm, h);
    adoptNewPlaces(data, farm, h);
  }
}

/** Co pomocnik robi teraz (dla widoku: dokąd idzie i jaka ikonka nad głową). */
export function helperNow(state, data, farm, h) {
  normalizeHelper(data, farm, h);
  const hour = Math.floor(minuteOfDay(state.time.minute, data) / 60);
  const working = helperWorksAt(data, h, hour);
  const recent = h.doing && state.time.minute - h.doing.at < 150 ? h.doing.list : [];
  return { working, list: recent, rewir: h.rewir, tasks: h.tasks };
}

/** Po wykonanym poleceniu pomocnik się uczy. */
export function helperLearn(data, farm, name, area) {
  const h = findHelper(farm, name);
  if (!h || !(AREAS.includes(area) || area === 'bees')) return;
  h.skills[area] = h.skills[area] ?? 0;
  h.skills[area] = Math.min(1, Math.round((h.skills[area] + data.balance.helper.skillPerTask) * 1000) / 1000);
}

export { AREAS as HELPER_AREAS };

/** Dojarka (maszyna): pół godziny po rozpoczęciu dojenia doi wszystkie obory gospodarstwa. */
export function machineRound(state, data, farm, mod) {
  if (!hasTool(farm, 'milker') || !farm.buildings?.length) return [];
  const win = data.livestock.cow.milkings.find((m) => Math.round(m.from * 60) + 30 === mod);
  if (!win) return [];
  return farm.buildings
    .filter((b) => b.type === 'cowshed' && beastsIn(farm, b.id).some((a) => isLactating(a) && !a.milked[win.id]))
    .map((b) => ({ type: 'milk', farmId: farm.id, buildingId: b.id, byMachine: true }));
}
