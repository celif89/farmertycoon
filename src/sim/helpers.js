// Pomocnicy ze wsi (kilku – limit zależy od poziomu). Każdy ma umiejętności (drób, obora, pole, maszyny),
// które rosną z doświadczeniem, dniówkę i zadowolenie (za niska dniówka → odchodzi, czasem do konkurencji).
// Grafik: rano / po południu – „kury”, „obora”, „pole” albo „wolne”.
// Pomocnik pracuje PRZEZ TE SAME POLECENIA co gracz (dispatch z byHelper: true). Na polu bierze zadania z kolejki
// (src/sim/farming/work.js).
import { random, pick } from './rng.js';
import { dayOf, minuteOfDay, calendarOf } from './time.js';
import { feederCapacity } from './animals.js';
import { isUnlocked } from './progression.js';
import { beastsIn, isLactating, milkingWindow, dailyNeed, troughCapacity, speciesOf, feedsOf } from './farming/livestock.js';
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
  return Math.round((c.wageBase + c.satisfaction.expectedPerSkill * avgSkill(h) + c.wagePerSkill * avgSkill(h) * 0.5) * 100) / 100;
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

export function createHelper(state, data, name) {
  const cfg = data.balance.helper;
  const h = {
    name,
    skills: candidateSkills(state, data, name),
    schedule: { morning: 'poultry', afternoon: 'poultry' },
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
    if (!h.absentToday) {
      pay(farm, h.wage);
      h.daysWorked += 1;
    }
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

/** Które zadanie ma pomocnik o tej godzinie (wg grafiku). */
export function helperDuty(data, h, hour) {
  return hour < 13 ? h.schedule.morning : h.schedule.afternoon;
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

/** Obchód pasieki: rój, miodobranie latem, dokarmianie jesienią, wylotki. Bez stroju – odmowa. */
function beeRound(state, data, farm, h, skip, by, cmds) {
  if (!(farm.hives ?? []).length) return;
  const fid = farm.id;
  if (!farm.upgrades?.beeSuit) {
    cmds.push({ type: 'helperRefuse', farmId: fid, reason: 'noBeeSuit', ...by });
    return;
  }
  const B = data.bees;
  const season = calendarOf(state.time.minute, data).season.id;
  if (farm.swarm && !skip()) cmds.push({ type: 'catchSwarm', farmId: fid, ...by });
  if (B.harvest.seasons.includes(season) && farm.hives.some((x) => hiveHoney(x) >= B.harvest.minKg * 2) && (farm.inventory.jar ?? 0) >= 1 && !skip()) cmds.push({ type: 'harvestHoney', farmId: fid, hiveId: null, ...by });
  if (B.feeding.seasons.includes(season)) {
    for (const x of farm.hives) if (x.stores < B.feeding.winterNeed && !skip()) cmds.push({ type: 'feedBees', farmId: fid, hiveId: x.id, portions: 1, ...by });
  }
  if (B.threats.miceSeasons.includes(season)) for (const x of farm.hives) if (!x.entranceReduced && !skip()) cmds.push({ type: 'setEntrance', farmId: fid, hiveId: x.id, reduced: true, ...by });
  for (const x of farm.hives) if (x.sickUntil > state.time.minute && isBeekeeper(data, h) && !skip()) cmds.push({ type: 'treatBees', farmId: fid, hiveId: x.id, ...by });
}

/** Polecenia pomocników na bieżący obchód (godziny w balance.json → helper.rounds). */
export function helperRound(state, data, farm) {
  if (!farm.helpers?.length) return [];
  const cfg = data.balance.helper;
  const cmds = [];
  const fid = farm.id;
  const hour = Math.floor(minuteOfDay(state.time.minute, data) / 60);
  const perBag = data.balance.feed.portionsPerBag;
  for (const h of farm.helpers) {
    if (h.absentToday) continue;
    const duty = helperDuty(data, h, hour);
    const skill = duty === 'poultry' ? h.skills.poultry : duty === 'bees' ? h.skills.bees ?? 0 : duty === 'field' ? h.skills.field : h.skills.barn;
    const skip = () => random(state) < cfg.taskSkipBase * (1 - skill);
    const by = { byHelper: true, helperName: h.name };
    if (duty === 'poultry') {
      for (const c of farm.coops) {
        if (c.nest.length && !skip()) cmds.push({ type: 'collectEggs', farmId: fid, coopId: c.id, ...by });
        if (c.water < 0.6 && !skip()) cmds.push({ type: 'refillWater', farmId: fid, coopId: c.id, ...by });
        if (c.dirt > 0.5 && !skip()) cmds.push({ type: 'cleanCoop', farmId: fid, coopId: c.id, ...by });
        if (feederCapacity(data, farm, c) - c.feeder >= perBag && !skip()) {
          if (farm.inventory.feed <= 0 && h.buyFeed) cmds.push({ type: 'buy', farmId: fid, item: 'feed', qty: 1, ...by });
          cmds.push({ type: 'fillFeeder', farmId: fid, coopId: c.id, bags: 1, ...by });
        }
      }
    } else if (duty === 'barn') {
      for (const b of farm.buildings ?? []) {
        if (!speciesOf(data, b.type)) continue;
        const herd = beastsIn(farm, b.id);
        if (!herd.length) continue;
        if (b.type === 'cowshed' && milkingWindow(state, data) && !hasTool(farm, 'milker') && herd.some((a) => isLactating(a)) && !skip()) cmds.push({ type: 'milk', farmId: fid, buildingId: b.id, ...by });
        if (b.water < 0.6 && !skip()) cmds.push({ type: 'waterBuilding', farmId: fid, buildingId: b.id, ...by });
        if (b.dirt > 0.5 && !skip()) cmds.push({ type: 'cleanBuilding', farmId: fid, buildingId: b.id, ...by });
        if (!skip()) for (const p of feedPlan(data, farm, b)) cmds.push({ type: 'feedTrough', farmId: fid, buildingId: b.id, item: p.item, qty: p.qty, ...by });
      }
      // resztki od sąsiadów dla świnki
      if (farm.scraps?.buckets && !skip()) cmds.push({ type: 'collectScraps', farmId: fid, ...by });
    } else if (duty === 'field') {
      // przy okazji pracy w polu – podlewanie suchych grządek konewką
      const dry = (farm.beds ?? []).filter((b) => b.garden && b.crop && b.moisture < 0.3 && !farm.work?.queue?.some((t) => t.bedId === b.id));
      if (dry.length && !skip()) cmds.push({ type: 'fieldWork', farmId: fid, bedIds: dry.map((b) => b.id), action: 'water', method: 'hand', ...by });
    } else if (duty === 'bees') {
      beeRound(state, data, farm, h, skip, by, cmds);
    }
  }
  return cmds;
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
