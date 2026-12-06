// Kolejka prac polowych. Gracz (i bot) zleca prace przez polecenie fieldWork / mow – trafiają do kolejki.
// Pracują: gospodarz (zawsze, ręcznie albo ciągnikiem) i pomocnicy z grafikiem „pole”.
// Ręcznie wolno, ciągnikiem szybko (paliwo, zużycie, awarie). Prace idą tylko w godzinach pracy
// i nie zimą. Widok czyta zadania „running” (kto, gdzie, postęp) i odgrywa orkę / jazdę ciągnika.
import { calendarOf, minuteOfDay } from '../time.js';
import { param } from '../params.js';
import { findFarm } from '../state.js';
import { addXp, markFirst } from '../progression.js';
import { recordStat, recordBest } from '../stats.js';
import { addCash } from '../economy.js';
import { cropDef, findBed, isReady, plowBed, sowBed, fertilizeBed, weedBed, harvestBed, findMeadow, mowYield, canMow, canWorkFields, canSow } from './fields.js';
import { storeHarvest } from './storage.js';
import { tractorReady, tractorDef, fuelNeed, rollBreakdown, hasTool } from './machines.js';
import { todayWeather, isRainy } from './weather.js';
import { serviceTaskDone } from '../orders.js';
import { parkSpot, workArea, serpentinePath } from '../nav/sites.js';
import { measuredRoute, routeMinutes } from '../nav/routes.js';
import { pointAt, measure } from '../nav/geom.js';
import { normalizeHelper, helperWorksAt } from '../helpers.js';

export function createWorkState() {
  return { queue: [], nextId: 1 };
}

/** Narzędzie potrzebne do pracy maszynowej (null = brak takiej możliwości). */
export function machineTool(data, action, bed) {
  const w = data.machines.work[action];
  if (action === 'harvest' && bed?.crop && cropDef(data, bed.crop)?.grain) return w.grainTool;
  return w.tool;
}

/** Czas pracy w minutach (bez prędkości pracownika). */
export function workDuration(state, data, farm, action, method, target) {
  const w = data.machines.work[action];
  if (action === 'mow') {
    const area = target.area ?? 0;
    return Math.max(20, Math.round(area * (method === 'machine' ? w.machinePerM2 : w.handPerM2)));
  }
  if (method === 'machine') return w.machine;
  // grządka 2×2 w ogródku: ułamek czasu pracy na zagonie
  if (target.bed?.garden) {
    // bez konewki podlewa się wiadrem – wolniej (crops.json → garden.noCanWaterFactor)
    const can = action === 'water' && !farm?.upgrades?.wateringCan ? data.crops.garden.noCanWaterFactor ?? 1 : 1;
    return Math.max(4, Math.round(w.hand * data.crops.garden.workFactor * can));
  }
  if (action === 'harvest' && target.bed?.crop && cropDef(data, target.bed.crop)?.grain) return w.grainHand;
  return w.hand;
}

export function bedTask(farm, bedId) {
  return farm.work?.queue.find((t) => t.bedId === bedId) ?? null;
}

/** Sprawdzenie, czy praca na zagonie jest możliwa (bez kolejki i kosztów). Zwraca kod błędu albo null. */
export function checkBedAction(state, data, bed, action, { crop } = {}) {
  if (!bed) return 'unknownBed';
  switch (action) {
    case 'plow':
      if (bed.crop) return 'bedHasCrop';
      return null;
    case 'sow': {
      if (bed.crop) return 'bedHasCrop';
      if (bed.soil !== 'plowed') return 'needPlow';
      const c = cropDef(data, crop);
      if (!c) return 'unknownCrop';
      if (bed.garden && c.fieldOnly) return 'fieldOnlyCrop';
      if (!canSow(state, data, crop, state.time.minute, bed)) return 'wrongSeason';
      return null;
    }
    case 'water':
      if (!bed.garden) return 'gardenOnly';
      if (bed.moisture >= 0.9) return 'wetEnough';
      return null;
    case 'fertilize':
      if (bed.fertility >= data.crops.bed.maxFertility - 0.05) return 'fertileEnough';
      return null;
    case 'weed':
      if (bed.weeds < 0.05) return 'noWeeds';
      return null;
    case 'harvest':
      if (!isReady(bed)) return 'notReady';
      return null;
    default:
      return 'badCommand';
  }
}

/** Pracownicy dostępni w tej minucie: gospodarz + pomocnicy z grafikiem „pole”. */
export function workersNow(state, data, farm) {
  const mod = minuteOfDay(state.time.minute, data);
  const h = mod / 60;
  const out = [{ id: 'farmer', field: 1, machines: 1 }];
  // etap 5.1: pomocnik z zadaniem „field” i polem albo ogródkiem w rewirze – w swoich godzinach pracy
  for (const helper of farm.helpers ?? []) {
    normalizeHelper(data, farm, helper);
    if (!helper.tasks.includes('field') || !helper.rewir.some((id) => id === 'field' || id === 'garden')) continue;
    if (!helperWorksAt(data, helper, h)) continue;
    out.push({ id: helper.name, field: helper.skills.field, machines: helper.skills.machines, helper });
  }
  return out;
}

function targetOf(state, farm, task) {
  const owner = task.targetFarmId ? findFarm(state, task.targetFarmId) : farm;
  return { owner, bed: task.bedId ? findBed(owner, task.bedId) : null, meadow: task.plotId ? findMeadow(owner, task.plotId) : null };
}

/** Co minutę: przydział prac i postęp. */
export function workMinute(state, data, farm, events) {
  const q = farm.work?.queue;
  const mod = minuteOfDay(state.time.minute, data);
  const [from, to] = data.machines.workHours;
  const hours = mod >= from * 60 && mod < to * 60;
  const inHours = hours && canWorkFields(state, data);
  if (farm.machines?.tractor) tractorMinute(state, data, farm, inHours);
  if (!q?.length) return;
  // zimą (ziemia zamarznięta) można pracować tylko w szklarni
  const workers = hours ? workersNow(state, data, farm) : [];
  const workable = (t) => inHours || Boolean(t.bedId && findBed(targetOf(state, farm, t).owner, t.bedId)?.cover);
  const present = new Set(workers.map((w) => w.id));
  // pracownik zszedł z pola – jego praca czeka
  for (const t of q) {
    if (t.status === 'running' && (!present.has(t.worker) || !workable(t))) {
      if (t.method === 'machine') stopTractorMidway(state, data, farm, t);
      t.status = 'queued';
      t.worker = null;
    }
  }
  if (!hours) return;
  for (const w of workers) {
    if (q.some((t) => t.status === 'running' && t.worker === w.id)) continue;
    const machineBusy = q.some((t) => t.status === 'running' && t.method === 'machine');
    for (const t of q) {
      if (t.status !== 'queued' || !workable(t)) continue;
      if (t.method === 'machine') {
        if (machineBusy || !tractorReady(state, farm) || farm.machines.tractor.trip) continue;
        if (w.id !== 'farmer' && w.machines < data.machines.machineSkillToDrive) continue;
        if (!t.fuelPaid) {
          const need = t.fuel ?? 0;
          if ((farm.inventory.fuel ?? 0) < need) {
            if (!t.blocked) events.push({ type: 'workBlocked', farmId: farm.id, reason: 'noFuel', action: t.action });
            t.blocked = 'noFuel';
            continue;
          }
          farm.inventory.fuel = Math.round((farm.inventory.fuel - need) * 10) / 10;
          t.fuelPaid = true;
          if (rollBreakdown(state, data, farm)) {
            t.blocked = 'broken';
            events.push({ type: 'tractorBroken', farmId: farm.id, action: t.action, bedId: t.bedId });
            continue;
          }
        }
      }
      t.blocked = null;
      if (t.method === 'machine') startDrive(state, data, farm, t);
      t.status = 'running';
      t.worker = w.id;
      t.startedAt = t.startedAt ?? state.time.minute;
      events.push({ type: 'workStarted', farmId: farm.id, taskId: t.id, action: t.action, method: t.method, worker: w.id, bedId: t.bedId, plotId: t.plotId, targetFarmId: t.targetFarmId ?? farm.id });
      break;
    }
  }
  // postęp
  for (const t of [...q]) {
    if (t.status !== 'running') continue;
    const w = workers.find((x) => x.id === t.worker);
    // ciągnik najpierw dojeżdża drogami na pole
    if (t.method === 'machine' && t.travelLeft > 0) {
      t.travelLeft -= 1;
      continue;
    }
    let speed;
    if (t.method === 'machine') speed = (tractorDef(data, farm)?.speed ?? 1) * (w.helper ? 0.8 + 0.4 * w.machines : 1);
    else speed = param(data, farm, 'handWorkSpeed', 1) * (w.helper ? 0.6 + 0.8 * w.field : 1);
    t.left = Math.max(0, t.left - speed);
    if (t.left <= 0) finishTask(state, data, farm, t, w, events);
  }
}

export function finishTask(state, data, farm, t, w, events) {
  farm.work.queue = farm.work.queue.filter((x) => x !== t);
  if (t.method === 'machine' && farm.machines?.tractor && t.travel !== undefined && t.travel !== null) {
    // ciągnik zostaje na końcu „wężyka” – stąd pojedzie do następnej pracy albo wróci na podwórko
    const area = workArea(data, targetOf(state, farm, t).owner, t);
    if (area) {
      const end = serpentinePath(area).at(-1);
      farm.machines.tractor.at = { plotId: area.plotId, x: end.x, z: end.z };
    }
  }
  finishTaskEffect(state, data, farm, t, w, events);
  if (t.service) serviceTaskDone(state, data, farm, t.service, events);
}

function finishTaskEffect(state, data, farm, t, w, events) {
  const { owner, bed, meadow } = targetOf(state, farm, t);
  if (w?.helper) {
    const area = t.method === 'machine' ? 'machines' : 'field';
    w.helper.skills[area] = Math.min(1, Math.round((w.helper.skills[area] + data.balance.helper.skillPerTask * 3) * 1000) / 1000);
  }
  const base = { type: 'fieldWorkDone', farmId: farm.id, targetFarmId: owner.id, action: t.action, method: t.method, bedId: t.bedId, plotId: t.plotId, taskId: t.id, byHelper: Boolean(w?.helper) };
  if (t.action === 'mow') {
    if (!meadow) return;
    const ok = canMow(state, data, owner, meadow);
    if (!ok.ok && ok.reason !== 'mownEnough') return events.push({ ...base, failed: ok.reason });
    let bales = mowYield(state, data, owner, meadow);
    const rainy = isRainy(data, todayWeather(state, data).type);
    if (rainy) bales = Math.floor(bales * (1 - data.crops.meadow.rainLoss));
    meadow.grass = 0.05;
    meadow.cuts = (meadow.cuts ?? 0) + 1;
    const res = storeHarvest(state, data, owner, 'hay', bales);
    owner.stats.hayMown = (owner.stats.hayMown ?? 0) + bales;
    recordStat(state, data, owner, 'hayMown', bales);
    addXp(data, owner, 'hayMown', 1, events);
    markFirst(data, owner, 'mow', events);
    events.push({ ...base, item: 'hay', qty: bales, rainy, ...res });
    return;
  }
  if (!bed) return;
  const err = checkBedAction(state, data, bed, t.action, { crop: t.crop });
  // siew opłacony przy zleceniu – przy błędzie (np. zmieniła się pora roku) zwracamy nasiona
  if (err && !(t.action === 'fertilize' && err === 'fertileEnough')) {
    if (t.paid) addCash(farm, t.paid);
    if (t.action === 'fertilize' && t.fert) farm.inventory[t.fert] = (farm.inventory[t.fert] ?? 0) + 1;
    events.push({ ...base, failed: err });
    return;
  }
  addXp(data, farm, 'fieldWork', 1, events);
  switch (t.action) {
    case 'plow':
      plowBed(bed);
      markFirst(data, farm, 'plowBed', events);
      events.push(base);
      break;
    case 'sow':
      sowBed(state, data, bed, t.crop);
      addXp(data, owner, 'bedSown', 1, events);
      markFirst(data, owner, 'sowBed', events);
      recordStat(state, data, owner, 'bedsSown');
      events.push({ ...base, crop: t.crop });
      break;
    case 'fertilize':
      fertilizeBed(state, data, bed, t.fert);
      markFirst(data, owner, 'fertilize', events);
      events.push({ ...base, fert: t.fert });
      break;
    case 'weed':
      weedBed(bed);
      events.push(base);
      break;
    case 'water':
      bed.moisture = 1;
      events.push(base);
      break;
    case 'harvest': {
      const crop = bed.crop;
      const out = harvestBed(state, data, owner, bed);
      const res = storeHarvest(state, data, owner, out.item, out.qty, { weights: out.weights });
      owner.stats.harvests = (owner.stats.harvests ?? 0) + 1;
      if (crop === 'potato') owner.stats.potatoesHarvested = (owner.stats.potatoesHarvested ?? 0) + out.qty;
      if (bed.garden && !bed.patch) owner.stats.gardenKg = (owner.stats.gardenKg ?? 0) + out.qty;
      owner.stats.cropUnits = owner.stats.cropUnits ?? {};
      owner.stats.cropUnits[out.item] = (owner.stats.cropUnits[out.item] ?? 0) + out.qty;
      recordStat(state, data, owner, 'harvests');
      recordStat(state, data, owner, `harvest_${out.item}`, out.qty);
      recordBest(state, data, owner, `bestBed_${crop}`, out.qty, cropDef(data, crop).name);
      if (out.weights?.length) recordBest(state, data, owner, 'biggestPumpkin', Math.max(...out.weights), 'dynia');
      addXp(data, owner, 'bedHarvested', 1, events);
      markFirst(data, owner, 'harvest', events);
      events.push({ ...base, crop, item: out.item, qty: out.qty, ...res });
      break;
    }
    default:
  }
}

/** Tworzy zadanie w kolejce. */
export function enqueueTask(state, data, farm, { action, method, bedId = null, plotId = null, crop = null, fert = null, targetFarmId = null, area = 0, bed = null, service = null, paid = 0 }) {
  const duration = workDuration(state, data, farm, action, method, { bed, area });
  const w = data.machines.work[action];
  const fuel = method === 'machine' ? fuelNeed(data, farm, action === 'mow' ? area * w.fuelPerM2 : w.fuel) : 0;
  const task = {
    id: `w${farm.work.nextId++}`, action, method, bedId, plotId, crop, fert, targetFarmId, service, paid,
    duration, left: duration, fuel, fuelPaid: false, status: 'queued', worker: null, startedAt: null, blocked: null,
  };
  farm.work.queue.push(task);
  return task;
}

export { hasTool };

// ---------- dojazd ciągnika ----------
/** Prędkość jazdy ciągnika drogą (m na minutę gry). */
export function driveSpeed(data, farm) {
  return data.machines.travel.speed * (tractorDef(data, farm)?.speed ?? 1);
}

/** Gdzie stoi ciągnik (podwórko, gdy nie wiadomo). */
export function tractorAt(state, data, farm) {
  return farm.machines.tractor.at ?? parkSpot(state, data, farm);
}

/** Trasa dojazdu do pracy (ta sama w widoku): z miejsca postoju na początek „wężyka”. */
export function driveRoute(state, data, farm, t, from = t.from) {
  const owner = targetOf(state, farm, t).owner;
  const area = workArea(data, owner, t);
  if (!area || !from) return null;
  const start = serpentinePath(area)[0];
  return measuredRoute(state, data, from, { plotId: area.plotId, x: start.x, z: start.z }, { mode: 'vehicle', ignore: area.bedId ? [area.bedId] : [] });
}

function startDrive(state, data, farm, t) {
  if (t.travel !== undefined && t.travel !== null) return;
  t.from = tractorAt(state, data, farm);
  const r = driveRoute(state, data, farm, t);
  t.travel = r ? Math.max(1, Math.ceil(routeMinutes(r.m, driveSpeed(data, farm)))) : 1;
  t.travelLeft = t.travel;
}

/** Przerwana praca: ciągnik zostaje tam, gdzie dojechał; dojazd policzy się od nowa. */
function stopTractorMidway(state, data, farm, t) {
  const tr = farm.machines.tractor;
  if (t.travel && t.travelLeft > 0) {
    const r = driveRoute(state, data, farm, t);
    if (r) {
      const p = pointAt(r.m, (t.travel - t.travelLeft) / t.travel);
      tr.at = { x: Math.round(p.x * 100) / 100, z: Math.round(p.z * 100) / 100 };
    }
  } else if (t.travel) {
    const area = workArea(data, targetOf(state, farm, t).owner, t);
    if (area) {
      const path = measure(serpentinePath(area));
      const p = pointAt(path, 1 - t.left / Math.max(1, t.duration), false);
      tr.at = { plotId: area.plotId, x: Math.round(p.x * 100) / 100, z: Math.round(p.z * 100) / 100 };
    }
  }
  t.travel = null;
  t.travelLeft = 0;
}

/** Powrót ciągnika na podwórko, gdy nie ma już pracy (albo po godzinach). */
function tractorMinute(state, data, farm, inHours) {
  const tr = farm.machines.tractor;
  const now = state.time.minute;
  if (tr.trip) {
    if (now >= tr.trip.end) {
      tr.at = null;
      tr.trip = null;
    }
    return;
  }
  if (!tr.at || !tractorReady(state, farm)) return;
  const q = farm.work?.queue ?? [];
  if (q.some((t) => t.status === 'running' && t.method === 'machine')) return;
  const waiting = inHours && q.some((t) => t.status === 'queued' && t.method === 'machine' && !t.blocked);
  if (waiting) return;
  const home = parkSpot(state, data, farm);
  if (tr.at.plotId === home.plotId && Math.hypot(tr.at.x - home.x, tr.at.z - home.z) < 0.5) {
    tr.at = null;
    return;
  }
  const r = measuredRoute(state, data, tr.at, home, { mode: 'vehicle' });
  const minutes = Math.max(1, Math.ceil(routeMinutes(r.m, driveSpeed(data, farm))));
  tr.trip = { from: tr.at, to: home, start: now, end: now + minutes };
}
