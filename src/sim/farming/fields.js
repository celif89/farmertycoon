// Pole: zagony 8×8 m na działkach i łąki.
// Zagon: orka → siew → (nawożenie, odchwaszczanie) → zbiór. Wzrost zależy od pory roku i wilgotności,
// plon – od żyzności (płodozmian, nawóz), chwastów, suszy i szkód (grad, przymrozek, dziki).
import { random, randomInt } from '../rng.js';
import { calendarOf, dayOf, dayStartMinute } from '../time.js';
import { param } from '../params.js';
import { nextId } from '../state.js';
import { plotArea, kindFootprint, rotateRect } from '../land.js';
import { isRainy } from './weather.js';

const clamp = (v, a, b) => Math.max(a, Math.min(b, v));
const r2 = (v) => Math.round(v * 1000) / 1000;

export function cropDef(data, cropId) {
  return data.crops.crops[cropId] ?? null;
}

export function createBed(state, data, plotId, x, z) {
  const B = data.crops.bed;
  return {
    id: nextId(state, 'bed'), plotId, x, z,
    soil: 'grass', // grass | plowed | sown | stubble
    crop: null, growth: 0, moisture: 0.5, fertility: B.startFertility, weeds: 0.1,
    weedSum: 0, days: 0, dryDays: 0, damage: 0, overripe: 0,
    lastCrop: null, sownDay: null, readyDay: null, fertilizedAt: null,
  };
}

export function findBed(farm, bedId) {
  return farm?.beds?.find((b) => b.id === bedId) ?? null;
}

/** Faza wzrostu: -1 brak uprawy, 0 kiełki, 1 młode rośliny, 2 dojrzewanie, 3 gotowe. */
export function bedPhase(data, bed) {
  if (!bed.crop) return -1;
  const at = data.crops.bed.phaseAt;
  let p = 0;
  for (let i = 0; i < at.length; i++) if (bed.growth >= at[i]) p = i;
  return p;
}

export function isReady(bed) {
  return Boolean(bed.crop) && bed.growth >= 1;
}

/** Czy w tę porę roku można pracować w polu (zimą ziemia zamarznięta). */
export function canWorkFields(state, data, minute = state.time.minute) {
  return data.crops.bed.workSeasons.includes(calendarOf(minute, data).season.id);
}

export function canSow(state, data, cropId, minute = state.time.minute) {
  const c = cropDef(data, cropId);
  return Boolean(c) && c.sowSeasons.includes(calendarOf(minute, data).season.id);
}

/** Przybliżony dzień zbioru (bez pogody – zakładamy dobrą wilgotność). Null = nie zdąży przed zimą. */
export function estimateReadyDay(state, data, cropId, fromDay = dayOf(state.time.minute, data), growth = 0) {
  const c = cropDef(data, cropId);
  const B = data.crops.bed;
  let g = growth;
  for (let d = fromDay; d < fromDay + 80; d++) {
    const season = calendarOf(dayStartMinute(d, data), data).season.id;
    if (season === 'winter' && !c.winterHardy && g > 0) return null;
    g += (B.seasonGrowth[season] ?? 0) / c.growDays;
    if (g >= 1) return d + 1;
  }
  return null;
}

// ---------- doba ----------
/**
 * O północy: wilgotność wg wczorajszej pogody, wzrost, chwasty, susza, przejrzałe plony, zima.
 * Zwraca listę zdarzeń o zagonach.
 */
export function bedsMidnight(state, data, farm, yesterday, events) {
  const B = data.crops.bed;
  const cal = calendarOf(state.time.minute, data); // nowy dzień
  const prevSeason = calendarOf(state.time.minute - 1, data).season.id;
  const wType = data.weather.types[yesterday?.type ?? 'cloudy'];
  for (const bed of farm.beds ?? []) {
    bed.moisture = clamp(r2(bed.moisture + (wType?.moisture ?? 0)), 0, 1);
    if (!bed.crop) {
      if (bed.soil !== 'grass') bed.weeds = clamp(r2(bed.weeds + B.weedsPerDay * 0.5), 0, 1);
      continue;
    }
    const c = cropDef(data, bed.crop);
    const sg = B.seasonGrowth[prevSeason] ?? 0;
    if (sg > 0 && bed.growth < 1) {
      const dry = bed.moisture < B.dryThreshold;
      if (dry) bed.dryDays += 1;
      bed.growth = r2(Math.min(1, bed.growth + (sg / c.growDays) * (dry ? B.dryGrowthFactor : 1)));
      bed.weeds = clamp(r2(bed.weeds + B.weedsPerDay + (isRainy(data, yesterday?.type) ? B.weedsRainBonus : 0)), 0, 1);
      bed.weedSum = r2(bed.weedSum + bed.weeds);
      bed.days += 1;
      if (bed.growth >= 1 && !bed.readyDay) {
        bed.readyDay = cal.day;
        events.push({ type: 'cropReady', farmId: farm.id, bedId: bed.id, crop: bed.crop });
      }
    } else if (bed.growth >= 1) {
      // gotowe i niezebrane – po kilku dniach traci na jakości
      if (cal.day - (bed.readyDay ?? cal.day) > B.holdDays) bed.overripe = clamp(r2(bed.overripe + B.overripeLossPerDay), 0, 0.9);
    }
    // nadeszła zima: uprawy nieodporne giną pod śniegiem
    if (cal.season.id === 'winter' && prevSeason !== 'winter' && !c.winterHardy) {
      events.push({ type: 'cropLost', farmId: farm.id, bedId: bed.id, crop: bed.crop, reason: 'winter' });
      clearBed(bed, 'stubble');
    }
  }
}

function clearBed(bed, soil) {
  Object.assign(bed, { crop: null, growth: 0, weedSum: 0, days: 0, dryDays: 0, damage: 0, overripe: 0, sownDay: null, readyDay: null, soil });
}

/** Szkoda na zagonach (przymrozek, grad, dziki). filter(bed) → czy dotyczy. Zwraca utracony „udział zagonu”. */
export function damageBeds(state, data, farm, range, filter, paramName = null) {
  let lost = 0;
  const hit = [];
  for (const bed of farm.beds ?? []) {
    if (!bed.crop || !filter(bed)) continue;
    let d = range[0] + random(state) * (range[1] - range[0]);
    if (paramName) d = param(data, farm, paramName, d);
    const before = bed.damage;
    bed.damage = clamp(r2(1 - (1 - bed.damage) * (1 - d)), 0, 0.95);
    lost += bed.damage - before;
    hit.push(bed.id);
  }
  return { lost: r2(lost), beds: hit };
}

/** Przewidywany plon zagonu (bez losowości). */
export function expectedYield(state, data, farm, bed) {
  if (!bed.crop) return 0;
  const B = data.crops.bed;
  const c = cropDef(data, bed.crop);
  const fert = clamp(bed.fertility, B.minFertilityFactor, B.maxFertility);
  const rotation = bed.lastCrop === bed.crop ? B.sameCropFactor : 1;
  const weeds = 1 - B.weedYieldLoss * (bed.days ? bed.weedSum / bed.days : bed.weeds);
  const dry = Math.max(B.minDryFactor, 1 - param(data, farm, 'dryDayLoss', B.dryDayLoss) * bed.dryDays);
  const growth = Math.min(1, bed.growth);
  return c.yield * fert * rotation * weeds * dry * (1 - bed.damage) * (1 - bed.overripe) * param(data, farm, 'cropYield', 1) * growth;
}

/** Zbiór: zwraca { item, qty, weights? } i czyści zagon (ściernisko, spadek żyzności). */
export function harvestBed(state, data, farm, bed) {
  const c = cropDef(data, bed.crop);
  const B = data.crops.bed;
  const noise = 1 + (random(state) * 2 - 1) * B.yieldNoise;
  const exp = expectedYield(state, data, farm, bed) * noise;
  const out = { item: c.item, crop: bed.crop, qty: 0 };
  if (c.pumpkin) {
    const n = Math.max(0, Math.round(exp));
    const k = exp / Math.max(1, c.yield);
    out.weights = [];
    for (let i = 0; i < n; i++) {
      let w = c.pumpkin.minKg + random(state) * (c.pumpkin.maxKg - c.pumpkin.minKg);
      w *= 0.7 + 0.5 * Math.min(1.3, k);
      if (random(state) < c.pumpkin.giantChance) w *= c.pumpkin.giantFactor;
      out.weights.push(Math.round(w * 10) / 10);
    }
    out.qty = n;
  } else {
    out.qty = Math.max(0, Math.round(exp));
  }
  bed.fertility = clamp(r2(bed.fertility - c.drain), 0.2, B.maxFertility);
  bed.lastCrop = bed.crop;
  clearBed(bed, 'stubble');
  return out;
}

export function plowBed(bed) {
  clearBed(bed, 'plowed');
  bed.weeds = 0.03;
}

export function sowBed(state, data, bed, cropId) {
  bed.crop = cropId;
  bed.soil = 'sown';
  bed.growth = 0;
  bed.sownDay = dayOf(state.time.minute, data);
  bed.readyDay = null;
  bed.weedSum = 0;
  bed.days = 0;
  bed.dryDays = 0;
  bed.damage = 0;
  bed.overripe = 0;
}

export function fertilizeBed(state, data, bed, kind) {
  const f = data.crops.fertilizers[kind];
  bed.fertility = clamp(r2(bed.fertility + f.fertility), 0, data.crops.bed.maxFertility);
  bed.weeds = clamp(r2(bed.weeds + f.weeds), 0, 1);
  bed.fertilizedAt = dayOf(state.time.minute, data);
}

export function weedBed(bed) {
  bed.weeds = 0;
}

// ---------- łąki ----------
/** Powierzchnia łąki = działka bez budynków i zagonów. */
export function meadowArea(state, data, farm, plotId) {
  let area = plotArea(data, plotId);
  for (const b of farm.beds ?? []) if (b.plotId === plotId) area -= data.crops.bed.size ** 2;
  for (const b of farm.buildings ?? []) {
    if (b.plotId !== plotId) continue;
    const r = kindFootprint(data, b.type, b.level, b.x, b.z, b.rot);
    area -= (r[2] - r[0]) * (r[3] - r[1]);
  }
  for (const c of farm.coops) {
    if (c.plotId !== plotId) continue;
    const r = rotateRect(data.buildings.coop.levels[c.level - 1].footprint, c.x, c.z, c.rot);
    area -= (r[2] - r[0]) * (r[3] - r[1]);
  }
  return Math.max(0, area);
}

export function findMeadow(farm, plotId) {
  return (farm.meadows ?? []).find((m) => m.plotId === plotId) ?? null;
}

/** Łączna „trawa do wypasu” w m² (powierzchnia × trawa). */
export function pastureAvailable(state, data, farm) {
  return (farm.meadows ?? []).reduce((s, m) => s + meadowArea(state, data, farm, m.plotId) * m.grass, 0);
}

export function meadowsMidnight(state, data, farm) {
  const prev = calendarOf(state.time.minute - 1, data);
  const year = calendarOf(state.time.minute, data).year;
  const g = data.crops.meadow.growth[prev.season.id] ?? 0;
  for (const m of farm.meadows ?? []) {
    m.grass = clamp(r2(m.grass + g), 0, 1);
    if (m.year !== year) {
      m.year = year;
      m.cuts = 0;
    }
  }
}

/** Wypas: krowy zjadają trawę z łąk (proporcjonalnie). Zwraca, jaką część potrzeb pokryto (0..1). */
export function grazeMeadows(state, data, farm, cows) {
  if (!cows || !farm.meadows?.length) return 0;
  const M = data.crops.meadow;
  const need = cows * M.grazePerCowM2;
  const avail = pastureAvailable(state, data, farm);
  if (avail <= 0) return 0;
  const share = Math.min(1, avail / need);
  const eat = need * share;
  for (const m of farm.meadows) {
    const area = meadowArea(state, data, farm, m.plotId);
    if (area <= 0) continue;
    const part = (area * m.grass) / avail;
    m.grass = clamp(r2(m.grass - (eat * part) / area), 0, 1);
  }
  return share;
}

/** Ile kostek siana da skoszenie łąki teraz. */
export function mowYield(state, data, farm, meadow) {
  const M = data.crops.meadow;
  return Math.floor((meadowArea(state, data, farm, meadow.plotId) / 100) * meadow.grass * M.balesPer100m2 * param(data, farm, 'cropYield', 1));
}

/** Czy łąkę można teraz kosić: { ok, reason }. */
export function canMow(state, data, farm, meadow) {
  const M = data.crops.meadow;
  const cal = calendarOf(state.time.minute, data);
  if (!M.mowSeasons.includes(cal.season.id)) return { ok: false, reason: 'notMowSeason' };
  if (meadow.cuts >= M.cutsPerYear && meadow.year === cal.year) return { ok: false, reason: 'mownEnough' };
  if (meadow.grass < M.minGrassToMow) return { ok: false, reason: 'grassTooShort' };
  return { ok: true };
}

/** Pozycje zagonów, które zmieszczą się na działce (siatka co rozmiar zagonu + ścieżka). */
export function bedLayout(state, data, farm, plotId, canPlaceFn) {
  const size = data.crops.bed.size;
  const gap = 1;
  const rect = data.map.plots[plotId].rect;
  const out = [];
  for (let z = rect[1] + 1 + size / 2; z + size / 2 <= rect[3] - 1; z += size + gap) {
    for (let x = rect[0] + 1 + size / 2; x + size / 2 <= rect[2] - 1; x += size + gap) {
      if (canPlaceFn({ plotId, x, z, kind: 'bed' }).ok) out.push({ x, z });
    }
  }
  return out;
}

export { randomInt };
