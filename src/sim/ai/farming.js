// Boty na polu i w oborze (etap 4). Te same polecenia co gracz – tylko przez exec (dispatch).
// Strategię opisuje profil w src/data/ai.json → profiles.*.farming:
//   field / meadow – czy uprawia pole / kosi łąkę; crops – co sieje w danej porze roku;
//   cows / pigs / sows – ile zwierząt chce mieć; cowBreed / pigBreed – rasy;
//   grain: 'sellNow' (Heniek – sprzedaje zaraz po żniwach) | 'hold' (czeka na przednówek);
//   machines – kolejność zakupów maszyn; buildings – kolejność budowy; insure – ubezpieczenie upraw.
import { calendarOf } from '../time.js';
import { isUnlocked } from '../progression.js';
import { findFreeSpot, plotsForSale, plotPrice, plotDef, farmPlots } from '../land.js';
import { cropDef, findMeadow, canMow, canSow, isReady, estimateReadyDay } from '../farming/fields.js';
import { bedTask, machineTool } from '../farming/work.js';
import { hasTool, hasTractor } from '../farming/machines.js';
import { beastsIn, isLactating, milkingWindow, occupancy, buildingDef, dailyNeed } from '../farming/livestock.js';
import { isTownOpen, grainPrice } from '../farming/town.js';
import { storeRoom } from '../farming/storage.js';
import { isMarketOpen, marketPrice } from '../market.js';
import { feedPlan } from '../helpers.js';
import { isInsured } from '../farming/tick.js';
import { canRound, aiRound } from './automation.js';

const SHEDS = { cowshed: 'cow', pigsty: 'pig' };

/** Czy bot w ogóle zajmuje się gospodarstwem rolnym (pole albo obora odblokowane). */
export function farmingActive(data, farm, p) {
  return Boolean(p.farming) && (isUnlocked(data, farm, 'field') || isUnlocked(data, farm, 'cowshed'));
}

/** Dojenie rano i wieczorem (bez dojarki). */
export function aiMilking(state, data, farm, exec) {
  if (hasTool(farm, 'milker') || !milkingWindow(state, data)) return;
  for (const b of farm.buildings) {
    if (b.type !== 'cowshed') continue;
    if (beastsIn(farm, b.id).some((a) => isLactating(a))) exec({ type: 'milk', farmId: farm.id, buildingId: b.id });
  }
}

/** Codzienna obsługa zwierząt gospodarskich: woda, sprzątanie, karmienie, zakupy paszy. */
export function careLivestock(state, data, farm, p, exec) {
  const fid = farm.id;
  const round = canRound(data, farm, p); // etap 5.1: woda, sprzątanie i koryta – obchodem, bot tylko dokupuje paszę
  for (const b of farm.buildings) {
    if (!data.buildings[b.type]?.species || !beastsIn(farm, b.id).length) continue;
    if (!round && b.water < 0.7) exec({ type: 'waterBuilding', farmId: fid, buildingId: b.id });
    if (!round && b.dirt > 0.4) exec({ type: 'cleanBuilding', farmId: fid, buildingId: b.id });
    const herdSize = beastsIn(farm, b.id).length;
    // zapas siana na ok. 3 dni – kupujemy, kiedy miasteczko otwarte, a nie dopiero gdy żłób pusty
    if (b.type === 'cowshed' && isTownOpen(state, data) && (farm.inventory.hay ?? 0) + (farm.inventory.silage ?? 0) < herdSize * 2) {
      exec({ type: 'buy', farmId: fid, item: 'hay', qty: herdSize * 6, place: 'town' });
    }
    let plan = feedPlan(data, farm, b, 1.6);
    // brak własnej paszy, a koryto na mniej niż dzień (np. same resztki od sąsiadów) – dokupujemy
    if (!plan.length && b.trough < Math.max(1, dailyNeed(data, farm, b) * 0.9)) {
      // nie ma własnej paszy – kupujemy (siano dla krów w miasteczku, paszę dla świń w sklepie)
      if (b.type === 'cowshed' && isTownOpen(state, data)) exec({ type: 'buy', farmId: fid, item: 'hay', qty: Math.max(2, beastsIn(farm, b.id).length * 3), place: 'town' });
      if (data.buildings[b.type].species === 'pig') exec({ type: 'buy', farmId: fid, item: 'feed', qty: Math.max(1, Math.ceil(beastsIn(farm, b.id).length / 2)) });
      plan = feedPlan(data, farm, b, 1.6);
    }
    if (!round) for (const it of plan) exec({ type: 'feedTrough', farmId: fid, buildingId: b.id, item: it.item, qty: it.qty });
  }
  if (round) aiRound(state, data, farm, exec, p);
}

function sellIfOpen(state, data, farm, place, item, qty, exec) {
  const n = Math.floor(qty);
  if (n > 0) exec({ type: 'sell', farmId: farm.id, place, item, qty: n });
}

/** Ile zboża bot zostawia na paszę (świnie, śrutownik). */
function grainReserve(data, farm) {
  const pigs = farm.livestock.filter((a) => a.species === 'pig').length;
  return pigs * 25 + (hasTool(farm, 'mill') ? 60 : 0);
}

/** Sprzedaż płodów: zboże w miasteczku, warzywa na targu (albo „od ręki” w miasteczku), dynie po dożynkach. */
function sellProduce(state, data, farm, p, exec) {
  const F = p.farming;
  const cal = calendarOf(state.time.minute, data);
  if (isTownOpen(state, data)) {
    for (const g of ['wheat', 'barley']) {
      const spare = (farm.inventory[g] ?? 0) - grainReserve(data, farm) / 2;
      if (spare < 10) continue;
      const room = storeRoom(data, farm, g);
      const goodPrice = grainPrice(state, data, g) >= data.town.grain[g].base * (F.grainMinFactor ?? 1);
      if (F.grain === 'sellNow' || goodPrice || room < 20) sellIfOpen(state, data, farm, 'town', g, spare, exec);
    }
    if (!F.marketProduce || cal.season.id === 'winter') {
      for (const v of ['potato', 'cabbage']) {
        const keep = v === 'potato' ? farm.livestock.filter((a) => a.species === 'pig').length * 30 : 0;
        if ((farm.inventory[v] ?? 0) - keep > 40) sellIfOpen(state, data, farm, 'town', v, farm.inventory[v] - keep - 20, exec);
      }
    }
  }
  if (isMarketOpen(state)) {
    for (const v of ['potato', 'cabbage', 'pumpkin']) {
      const m = state.market.items[v];
      if (!m) continue;
      const keep = v === 'pumpkin' ? (cal.season.id === 'autumn' && cal.dayInSeason <= 3 ? 1 : 0) : v === 'potato' ? farm.livestock.filter((a) => a.species === 'pig').length * 30 + 20 : 10;
      const room = Math.max(0, Math.ceil(m.demandToday - m.soldToday));
      const qty = Math.min(room, (farm.inventory[v] ?? 0) - keep);
      if (qty > 0 && marketPrice(state, data, v) > 0) sellIfOpen(state, data, farm, 'market', v, qty, exec);
    }
  }
}

/** Zakupy maszyn i budynków (po kolei wg profilu). Zwraca 'done' (kupiono), 'saving' (odkładamy) albo 'none'. */
function invest(state, data, farm, p, exec, free) {
  const F = p.farming;
  const fid = farm.id;
  const steps = F.invest ?? [];
  for (const [i, step] of steps.entries()) {
    if (step === 'fieldPlot' || step === 'meadowPlot') {
      const want = step === 'fieldPlot' ? F.fieldPlots ?? 1 : F.meadowPlots ?? 0;
      const have = step === 'fieldPlot' ? fieldPlots(state, data, farm).length : farm.meadows.length;
      const unlock = step === 'fieldPlot' ? 'field' : 'meadow';
      if (have >= want || !isUnlocked(data, farm, unlock)) continue;
      // wolna (nie-domowa) działka bez zagonów i budynków → pod pole albo łąkę
      const freePlot = farmPlots(state, farm).find((id) => !plotDef(data, id).home && !findMeadow(farm, id) && !farm.beds.some((b) => b.plotId === id) && !farm.buildings.some((b) => b.plotId === id) && !farm.coops.some((c) => c.plotId === id));
      if (freePlot) {
        exec(step === 'fieldPlot' ? { type: 'layoutField', farmId: fid, plotId: freePlot } : { type: 'setMeadow', farmId: fid, plotId: freePlot });
        return 'done';
      }
      if (state.land.auction) continue;
      const cheapest = plotsForSale(state, data).sort((x, y) => plotPrice(data, x) - plotPrice(data, y))[0];
      if (!cheapest) continue;
      if (free() < plotPrice(data, cheapest) + 20) return 'saving';
      exec({ type: 'buyPlot', farmId: fid, plotId: cheapest });
      return 'done';
    }
    if (step === 'homeField') {
      if (!isUnlocked(data, farm, 'field') || farm.beds.some((b) => b.plotId === farm.plotId && !b.garden)) continue;
      // budynek wcześniej w kolejce profilu (np. obora) jeszcze nie stoi – zagony nie mogą zająć mu miejsca na podwórku
      if (steps.slice(0, i).some((s) => data.buildings[s] && !farm.buildings.some((b) => b.type === s))) continue;
      if (free() < 20) return 'saving';
      const r = exec({ type: 'layoutField', farmId: fid, plotId: farm.plotId });
      if (r?.ok) return 'done';
      continue;
    }
    if (data.buildings[step]) {
      const def = data.buildings[step];
      const want = F.buildingCount?.[step] ?? 1;
      const own = farm.buildings.filter((b) => b.type === step);
      if (!isUnlocked(data, farm, def.unlock)) continue;
      if (own.length >= want) {
        // rozbudowa, gdy pełno
        const full = own.find((b) => SHEDS[b.type] && occupancy(farm, b.id) >= buildingDef(data, b).capacity && def.levels[b.level] && isUnlocked(data, farm, def.levels[b.level].unlock));
        if (!full || (SHEDS[step] === 'cow' && (F.cows ?? 0) <= buildingDef(data, full).capacity) || (SHEDS[step] === 'pig' && (F.pigs ?? 0) + (F.sows ?? 0) <= buildingDef(data, full).capacity)) continue;
        if (free() < def.levels[full.level].cost * 1.05) return 'saving';
        exec({ type: 'upgradeBuilding', farmId: fid, buildingId: full.id });
        return 'done';
      }
      const spot = findFreeSpot(state, data, farm, 1, step);
      if (!spot) continue;
      if (free() < def.levels[0].cost + 20) return 'saving';
      exec({ type: 'build', farmId: fid, kind: step, ...spot });
      return 'done';
    }
    // maszyny
    if (step === 'tractor' || step === 'newTractor') {
      const model = step === 'tractor' ? 'old' : 'new';
      const def = data.machines.tractors[model];
      if (!isUnlocked(data, farm, def.unlock) || farm.machines.tractor?.model === model || (model === 'old' && farm.machines.tractor)) continue;
      if (free() < def.price + 20) return 'saving';
      if (!isTownOpen(state, data)) return 'none';
      exec({ type: 'buyMachine', farmId: fid, item: step });
      return 'done';
    }
    const tool = data.machines.tools[step];
    if (tool) {
      if (hasTool(farm, step) || !isUnlocked(data, farm, tool.unlock)) continue;
      if (free() < tool.price + 15) return 'saving';
      if (!isTownOpen(state, data)) return 'none';
      exec({ type: 'buyMachine', farmId: fid, item: step });
      return 'done';
    }
  }
  return 'none';
}

/** Dokupione działki pod pole (bez działki domowej – ta jest osobnym krokiem 'homeField'). */
function fieldPlots(state, data, farm) {
  return [...new Set(farm.beds.filter((b) => !b.garden).map((b) => b.plotId))].filter((id) => !plotDef(data, id).home);
}

/** Co posiać na zagonie teraz (wg profilu, z płodozmianem). */
function chooseCrop(state, data, farm, p, bed) {
  const cal = calendarOf(state.time.minute, data);
  const list = p.farming.crops?.[cal.season.id] ?? [];
  // tylko to, co zdąży urosnąć przed zimą (ozimina zimuje)
  const ok = list.filter((c) => canSow(state, data, c) && (cropDef(data, c).winterHardy || estimateReadyDay(state, data, c, cal.day + 1) !== null));
  if (!ok.length) return null;
  // kolejny zagon – kolejna uprawa z listy; płodozmian: nie to samo co poprzednio
  const idx = farm.beds.filter((b) => !b.garden).indexOf(bed);
  const options = ok.filter((c) => c !== bed.lastCrop);
  const pool = options.length ? options : ok;
  return pool[idx % pool.length];
}

/** Prace polowe: zbiór, orka, nawożenie, siew, odchwaszczanie. */
function fieldWork(state, data, farm, p, exec, free) {
  const fid = farm.id;
  const cal = calendarOf(state.time.minute, data);
  // grządki ogródka (garden) obsługuje ai/branches.js – tu tylko zagony polowe
  const beds = farm.beds.filter((b) => !b.garden);
  if (cal.season.id === 'winter' || !beds.length) return;
  const machine = (action, bed) => hasTractor(farm) && hasTool(farm, machineTool(data, action, bed));
  const queued = farm.work.queue.length;
  const limit = hasTractor(farm) ? 14 : 6;
  if (queued >= limit) return;
  const go = (bed, action, extra = {}) => {
    if (bedTask(farm, bed.id)) return false;
    return exec({ type: 'fieldWork', farmId: fid, bedIds: [bed.id], action, method: machine(action, bed) ? 'machine' : 'hand', ...extra })?.ok;
  };
  // żniwa zbożowe bez kombajnu – wynajem, gdy dużo gotowych zagonów
  const grainReady = beds.filter((b) => isReady(b) && cropDef(data, b.crop).grain && !bedTask(farm, b.id));
  if (grainReady.length >= 3 && !hasTool(farm, 'combine') && !farm.machines.combineRental && free() > grainReady.length * data.machines.combineRental.pricePerBed + 30) {
    exec({ type: 'rentCombine', farmId: fid });
  }
  const rented = new Set(farm.machines.combineRental?.beds ?? []);
  for (const bed of beds) {
    if (farm.work.queue.length >= limit) break;
    if (bedTask(farm, bed.id) || rented.has(bed.id)) continue;
    if (isReady(bed)) { go(bed, 'harvest'); continue; }
    if (bed.crop) {
      if (bed.weeds > 0.35 && bed.growth < 0.85 && (machine('weed', bed) ? free() > 5 : true)) go(bed, 'weed');
      continue;
    }
    const crop = chooseCrop(state, data, farm, p, bed);
    if (!crop) {
      // na zapas: zaoranie ścierniska jesienią pod oziminę albo wiosną
      continue;
    }
    if (bed.soil !== 'plowed') { go(bed, 'plow'); continue; }
    if (bed.fertility < 0.85 && (farm.inventory.manure ?? 0) >= 1) { go(bed, 'fertilize', { fert: 'manure' }); continue; }
    if (free() < cropDef(data, crop).seedCost + 5) continue;
    go(bed, 'sow', { crop });
  }
  // łąka
  for (const m of farm.meadows) {
    if (!canMow(state, data, farm, m).ok || farm.work.queue.some((t) => t.plotId === m.plotId)) continue;
    exec({ type: 'mow', farmId: fid, plotId: m.plotId, method: hasTractor(farm) && hasTool(farm, 'mower') ? 'machine' : 'hand' });
  }
}

/** Zwierzęta: zakup do celu z profilu, krycie, sprzedaż tuczników i cieląt. */
function herd(state, data, farm, p, exec, free) {
  const F = p.farming;
  const fid = farm.id;
  const cows = farm.livestock.filter((a) => a.species === 'cow' && a.role === 'cow');
  const pigs = farm.livestock.filter((a) => a.species === 'pig');
  // sprzedaż (skup żywca w miasteczku)
  if (isTownOpen(state, data)) {
    for (const a of pigs) if (a.role === 'fattener' && a.weight >= data.livestock.pig.targetWeight * (F.sellWeightFactor ?? 1)) exec({ type: 'sellLivestock', farmId: fid, animalId: a.id });
    const shed = farm.buildings.find((b) => b.type === 'cowshed');
    for (const a of farm.livestock) {
      if (a.species !== 'cow' || a.role !== 'calf') continue;
      // cielę zostaje, jeśli w oborze będzie miejsce na krowę, a profil chce więcej krów
      if (cows.length < (F.cows ?? 0) && shed && occupancy(farm, shed.id) < buildingDef(data, shed).capacity) continue;
      if (a.ageDays >= 3) exec({ type: 'sellLivestock', farmId: fid, animalId: a.id });
    }
    for (const a of farm.livestock) if (a.species === 'cow' && a.role === 'bull' && !F.bull) exec({ type: 'sellLivestock', farmId: fid, animalId: a.id });
    // zakupy
    if (isUnlocked(data, farm, 'cowshed') && cows.length < (F.cows ?? 0)) {
      const price = data.livestock.shop.cow[F.cowBreed ?? 'holstein'];
      if (free() > price + 60) exec({ type: 'buyLivestock', farmId: fid, kind: 'cow', breed: F.cowBreed ?? 'holstein' });
    }
    if (F.bull && isUnlocked(data, farm, 'bull') && cows.length >= 3 && !farm.livestock.some((a) => a.role === 'bull') && free() > data.livestock.shop.bull + 100) {
      exec({ type: 'buyLivestock', farmId: fid, kind: 'bull' });
    }
    const fatteners = pigs.filter((a) => a.role === 'fattener').length;
    if (isUnlocked(data, farm, 'pigsty') && fatteners < (F.pigs ?? 0)) {
      const price = data.livestock.shop.piglet[F.pigBreed ?? 'whitePig'];
      for (let i = fatteners; i < F.pigs && free() > price + 30; i++) {
        if (!exec({ type: 'buyLivestock', farmId: fid, kind: 'piglet', breed: F.pigBreed ?? 'whitePig' })?.ok) break;
      }
    }
    if (isUnlocked(data, farm, 'sow') && pigs.filter((a) => a.role === 'sow').length < (F.sows ?? 0) && free() > data.livestock.shop.sow[F.pigBreed ?? 'whitePig'] + 60) {
      exec({ type: 'buyLivestock', farmId: fid, kind: 'sow', breed: F.pigBreed ?? 'whitePig' });
    }
  }
  // krycie: krowy bez byka – inseminacja, gdy laktacja słabnie; maciory – zawsze
  const bull = farm.livestock.some((a) => a.role === 'bull');
  for (const a of farm.livestock) {
    if (a.pregnantDays !== null) continue;
    if (a.role === 'cow' && !bull && (a.lactation ?? 0) < 0.7 && free() > 60) exec({ type: 'breedAnimal', farmId: fid, animalId: a.id });
    if (a.role === 'sow' && !farm.livestock.some((x) => x.motherId === a.id && x.role === 'piglet') && free() > 50) exec({ type: 'breedAnimal', farmId: fid, animalId: a.id });
  }
}

/**
 * Czy bot ma do zrobienia albo odkłada na odblokowaną już inwestycję z profilu (obora, ciągnik, działka…)?
 * Próba „na sucho” – polecenia nie są wysyłane. Profil z rungsAfterInvest nie kupuje wtedy szczebli drzewka,
 * żeby szczeble nie zjadały pieniędzy odkładanych na budynek.
 */
export function investSaving(state, data, farm, p) {
  if (!farmingActive(data, farm, p)) return false;
  // 'done' (stać nas na inwestycję) też wstrzymuje szczeble – inwestycja ma pierwszeństwo
  return invest(state, data, farm, p, () => ({ ok: false }), () => farm.cash - (p.cashBuffer ?? 0)) !== 'none';
}

/** Codzienny obchód gospodarstwa rolnego bota. */
export function aiFarmingDaily(state, data, farm, p, exec, freeCash) {
  if (!farmingActive(data, farm, p)) return 'none';
  const F = p.farming;
  const fid = farm.id;
  const free = freeCash;
  const t = farm.machines.tractor;
  if (t?.broken && isTownOpen(state, data)) exec({ type: 'repairTractor', farmId: fid, mode: free() > 300 ? 'fast' : 'slow' });
  else if (t && !t.broken && t.condition < 0.35 && free() > 120) exec({ type: 'repairTractor', farmId: fid, mode: 'service' });
  if (t && (farm.inventory.fuel ?? 0) < 25 && free() > 30) exec({ type: 'buy', farmId: fid, item: 'fuel', qty: 40 });
  careLivestock(state, data, farm, p, exec);
  herd(state, data, farm, p, exec, free);
  fieldWork(state, data, farm, p, exec, free);
  sellProduce(state, data, farm, p, exec);
  if (F.insure && farm.beds.some((b) => b.crop) && !isInsured(state, data, farm) && free() > 120) exec({ type: 'buyInsurance', farmId: fid });
  // śrutownik: pasza dla kur z własnego zboża
  if (hasTool(farm, 'mill') && farm.animals.length && farm.inventory.feed < 3) exec({ type: 'millFeed', farmId: fid, bags: 3 });
  // mleko na zamówienia: rezerwa = przyjęte dostawy
  const milkOrders = state.orders.active.filter((o) => o.takenBy === fid && o.item === 'milk').reduce((s, o) => s + o.qty, 0);
  if (farm.dairyReserve !== milkOrders) exec({ type: 'setDairyReserve', farmId: fid, liters: milkOrders });
  return invest(state, data, farm, p, exec, free);
}

/** Zamówienia rolne, które bot chce przyjąć (mleko na abonament, usługi, płody). */
export function aiAcceptFarmOrder(state, data, farm, p, o) {
  const F = p.farming;
  if (!F) return false;
  if (o.service) return hasTractor(farm) && hasTool(farm, o.service) && (F.services ?? 0) > 0;
  if (o.item === 'milk') {
    const daily = farm.livestock.filter((a) => isLactating(a)).reduce((s, a) => s + (a.yieldToday ?? 0), 0);
    return daily >= o.qty * (o.subscription ? 1.4 : 0.6) && (F.milkOrders ?? 0) > 0;
  }
  return false;
}
