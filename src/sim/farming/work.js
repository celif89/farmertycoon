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
import { cropDef, findBed, isReady, plowBed, sowBed, fertilizeBed, weedBed, harvestBed, findMeadow, mowYield, canMow, canWorkFields } from './fields.js';
import { storeHarvest } from './storage.js';
import { tractorReady, tractorDef, fuelNeed, rollBreakdown, hasTool } from './machines.js';
import { todayWeather, isRainy } from './weather.js';
import { serviceTaskDone } from '../orders.js';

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
      if (!c.sowSeasons.includes(calendarOf(state.time.minute, data).season.id)) return 'wrongSeason';
      return null;
    }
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
  const slots = data.balance.helper.slots;
  for (const helper of farm.helpers ?? []) {
    if (helper.absentToday) continue;
    for (const [slotId, slot] of Object.entries(slots)) {
      if (helper.schedule?.[slotId] === 'field' && h >= slot.fieldFrom && h < slot.fieldTo) {
        out.push({ id: helper.name, field: helper.skills.field, machines: helper.skills.machines, helper });
        break;
      }
    }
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
  if (!q?.length) return;
  const mod = minuteOfDay(state.time.minute, data);
  const [from, to] = data.machines.workHours;
  const inHours = mod >= from * 60 && mod < to * 60 && canWorkFields(state, data);
  const workers = inHours ? workersNow(state, data, farm) : [];
  const present = new Set(workers.map((w) => w.id));
  // pracownik zszedł z pola – jego praca czeka
  for (const t of q) {
    if (t.status === 'running' && !present.has(t.worker)) {
      t.status = 'queued';
      t.worker = null;
    }
  }
  if (!inHours) return;
  for (const w of workers) {
    if (q.some((t) => t.status === 'running' && t.worker === w.id)) continue;
    const machineBusy = q.some((t) => t.status === 'running' && t.method === 'machine');
    for (const t of q) {
      if (t.status !== 'queued') continue;
      if (t.method === 'machine') {
        if (machineBusy || !tractorReady(state, farm)) continue;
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
    let speed;
    if (t.method === 'machine') speed = (tractorDef(data, farm)?.speed ?? 1) * (w.helper ? 0.8 + 0.4 * w.machines : 1);
    else speed = param(data, farm, 'handWorkSpeed', 1) * (w.helper ? 0.6 + 0.8 * w.field : 1);
    t.left = Math.max(0, t.left - speed);
    if (t.left <= 0) finishTask(state, data, farm, t, w, events);
  }
}

export function finishTask(state, data, farm, t, w, events) {
  farm.work.queue = farm.work.queue.filter((x) => x !== t);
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
    case 'harvest': {
      const crop = bed.crop;
      const out = harvestBed(state, data, owner, bed);
      const res = storeHarvest(state, data, owner, out.item, out.qty, { weights: out.weights });
      owner.stats.harvests = (owner.stats.harvests ?? 0) + 1;
      if (crop === 'potato') owner.stats.potatoesHarvested = (owner.stats.potatoesHarvested ?? 0) + out.qty;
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
