// Mózg gospodarstw komputerowych (i automatycznego gracza w npm run sim).
// Bot NIE zmienia stanu sam – wysyła polecenia przez ten sam dispatch co gracz (`exec`).
// Parametry strategii: src/data/ai.json → profiles.
import { random } from '../rng.js';
import { getPrice, buildPrice } from '../economy.js';
import { calendarOf, dayOf } from '../time.js';
import { isUnlocked, canLearnSkill, canBuyRung, rungDef } from '../progression.js';
import { marketPrice, nextMarketDay, shopEggRoom, isMarketOpen, stallAsk } from '../market.js';
import { dailyFeedNeed, feederCapacity, hasRooster, isOld, ageLayFactor, nurseryRoom } from '../animals.js';
import { totalCapacity, coopLevelDef, coopOccupancy, playerFarm, roostersIn } from '../state.js';
import { difficultyParam } from '../params.js';
import { rarityRank, rarityOf } from '../breeds.js';
import { canFulfill, animalsForOrder } from '../orders.js';
import { findFreeSpot, plotsForSale, plotPrice, auctionMinBid, canPlace } from '../land.js';
import { helperCandidates, expectedWage as helperWage, helperSlots, templatePlan } from '../helpers.js';
import { aiRound, aiBuyDevices, canRound } from './automation.js';
import { aiFarmingDaily, aiMilking, aiAcceptFarmOrder, farmingActive, investSaving } from './farming.js';
import { rungOrder, aiBranchesDaily, aiBranchesSell, aiBranchesNoon } from './branches.js';
import { debtReserve, nextInstallment } from '../scenarios.js';
import { stallQty, marketGoods } from '../goods.js';

export function profileOf(data, farm, override) {
  return data.ai.profiles[override ?? farm.profile] ?? data.ai.profiles.careful;
}

/** Które fazy decyzji przypadają na tę minutę doby. */
export function aiPhasesAt(state, data, farm, mod, profile) {
  const phases = [];
  const session = state.market.session;
  const today = dayOf(state.time.minute, data);
  if (profile.earlyShop && mod === 6 * 60 + 5) phases.push('earlyShop');
  if (mod === Math.round(profile.dailyHour * 60)) phases.push('daily');
  // dojenie rano i wieczorem (gdy są krowy)
  if ((mod === 6 * 60 + 30 || mod === 17 * 60 + 30) && farm.livestock?.some((a) => a.role === 'cow')) phases.push('milk');
  if (profile.collectTimes >= 3 && mod === 9 * 60 + 15) phases.push('morning');
  if (profile.collectTimes >= 2 && mod === 18 * 60) phases.push('evening');
  if (session.open && session.day === today) {
    if (mod === session.openMinute + 2) phases.push('marketOpen');
    if (mod === session.openMinute + 180) phases.push('marketCheck');
  }
  if (profile.contest && mod === 11 * 60 && state.events.active.some((a) => a.farmId === null && a.choices?.includes('enter') && !a.entrants?.includes(farm.id))) phases.push('contest');
  // etap 5: rój trzeba złapać w kilka godzin, resztki stoją do wieczora
  if ((mod === 12 * 60 + 30 || mod === 16 * 60) && (farm.swarm || farm.scraps?.buckets)) phases.push('noon');
  if (mod === 9 * 60 + 30 && state.events.active.some((a) => a.defId === 'collector')) phases.push('collector');
  const a = state.land.auction;
  if (a && mod === Math.round(data.balance.land.auctionHour * 60) - 30 && dayOf(a.endsAt, data) === today) phases.push('auction');
  return phases;
}

function feedStatus(data, farm, season) {
  const perDay = farm.animals.reduce((s, a) => s + dailyFeedNeed(data, farm, a, season), 0);
  const portions = farm.inventory.feed * data.balance.feed.portionsPerBag + farm.coops.reduce((s, c) => s + c.feeder, 0);
  return { perDay, portions, days: perDay > 0 ? portions / perDay : 99 };
}

/** Jajka zarezerwowane na przyjęte zamówienia. */
function reserved(state, farm, item = 'egg') {
  return state.orders.active.filter((o) => o.takenBy === farm.id && o.item === item).reduce((s, o) => s + o.qty, 0);
}

export function runAiPhase(state, data, farm, phase, exec, profileOverride) {
  const p = profileOf(data, farm, profileOverride);
  const A = difficultyParam(state, 'aiAggression');
  const cal = calendarOf(state.time.minute, data);
  const fid = farm.id;
  const roll = (chance) => random(state) < chance;

  const collect = () => {
    // etap 5.1: z obchodem jajka zbiera jedno polecenie (razem z resztą prostych czynności)
    if (canRound(data, farm, p)) {
      aiRound(state, data, farm, exec, p); // tylko gdy coś wymaga uwagi (np. pełne gniazda)
      return;
    }
    for (const c of farm.coops) if (c.nest.length) exec({ type: 'collectEggs', farmId: fid, coopId: c.id });
  };
  const care = () => {
    for (const c of farm.coops) {
      if (c.water < 0.5 && roll(p.careChance)) exec({ type: 'refillWater', farmId: fid, coopId: c.id });
      if (c.dirt > 0.6 && roll(p.careChance)) exec({ type: 'cleanCoop', farmId: fid, coopId: c.id });
    }
  };
  // hodowla (PRZED zbieraniem – jajka do wylęgu bierzemy prosto z gniazda)
  const breed = () => {
    if (p.pedigreeFocus) arrangeBreeding(data, farm, exec);
    if (p.breeding) {
      for (const c of farm.coops) {
        if (!c.nest.length || !hasRooster(farm, c.id)) continue;
        if (farm.upgrades.candler) exec({ type: 'candleEggs', farmId: fid, coopId: c.id });
        // hodowca nastawiony na rasy podkłada jajka nawet przy 1 wolnym miejscu (nadmiar zwykłych kur i tak sprzeda)
        if (nurseryRoom(data, farm, c) < (p.pedigreeFocus ? 1 : 2)) continue;
        if (farm.upgrades.incubator && !farm.incubator.eggs.length) exec({ type: 'setForHatching', farmId: fid, coopId: c.id, target: 'incubator' });
        else if (farm.animals.filter((a) => a.coopId === c.id && a.brood).length < 1 + (p.pedigreeFocus ? 1 : 0) && cal.season.id !== 'winter') exec({ type: 'setForHatching', farmId: fid, coopId: c.id, target: 'broody' });
      }
    }
  };
  const available = (item = 'egg') => Math.max(0, (farm.inventory[item] ?? 0) - reserved(state, farm, item));
  const shopShareNow = () => {
    if (!isUnlocked(data, farm, 'market')) return 1;
    const md = nextMarketDay(state, data);
    if (md === null || md - cal.day > 3) return 1;
    const better = marketPrice(state, data, 'egg') * Math.min(1, p.marketPriceFactor) > getPrice(state, data, 'shop', 'egg', fid, 'sell') * 1.1;
    return better ? p.shopShareBeforeMarket : 1;
  };
  const sellToShop = (share) => {
    const room = shopEggRoom(state, data, farm);
    const qty = Math.min(room, Math.floor(available() * share));
    if (qty > 0) exec({ type: 'sell', farmId: fid, place: 'shop', item: 'egg', qty });
  };

  if (phase === 'earlyShop') {
    collect();
    sellToShop(p.shopShare * shopShareNow());
    return;
  }
  // obchód przed południem (gracz, który częściej zagląda do kurnika)
  if (phase === 'morning') {
    breed();
    // etap 5.1: obchód jednym poleceniem (gdy odblokowany i coś wymaga uwagi) zamiast pojedynczych kliknięć
    if (!aiRound(state, data, farm, exec, p)) {
      care();
      collect();
    }
    return;
  }
  if (phase === 'evening') {
    if (!aiRound(state, data, farm, exec, p)) {
      collect();
      care();
    }
    doOrders(state, data, farm, p, exec, roll);
    return;
  }
  if (phase === 'contest') {
    // festyn, dożynki, święto miodu: gracz-bot zgłasza się sam (boty-sąsiedzi są zapisywani przy ogłoszeniu)
    for (const act of state.events.active) {
      if (act.farmId === null && act.choices?.includes('enter') && !act.entrants?.includes(fid)) exec({ type: 'eventChoice', farmId: fid, eventId: act.id, choice: 'enter' });
    }
    return;
  }
  if (phase === 'noon') {
    aiBranchesNoon(state, data, farm, p, exec);
    return;
  }
  if (phase === 'marketOpen' || phase === 'marketCheck') {
    if (!isUnlocked(data, farm, 'market') || !isMarketOpen(state)) return;
    if (phase === 'marketOpen') aiBranchesSell(state, data, farm, p, exec, true);
    const P = marketPrice(state, data, 'egg');
    const depressed = p.avoidDumpFactor > 0 && state.market.items.egg.factor < p.avoidDumpFactor;
    if (phase === 'marketOpen') {
      collect();
      if (depressed) return;
      const f = p.marketPriceFactor < 1 ? 1 - (1 - p.marketPriceFactor) * A : p.marketPriceFactor;
      const qty = Math.floor(available() * p.marketShare);
      if (qty > 0) exec({ type: 'marketList', farmId: fid, qty, price: Math.max(0.05, Math.round(P * f * 100) / 100) });
      return;
    }
    // etap 5.1: odpowiedź na ceny gracza – dla każdego towaru, który bot ma na straganie
    if (phase === 'marketCheck') followPlayerPrices(state, data, farm, p, exec, A);
    if (stallQty(farm, 'egg') <= 0) return;
    if (depressed) {
      exec({ type: 'marketWithdraw', farmId: fid, item: 'egg' });
      sellToShop(1);
    }
    return;
  }
  if (phase === 'collector') {
    doCollector(state, data, farm, p, exec);
    return;
  }
  if (phase === 'milk') {
    if (!aiRound(state, data, farm, exec, p)) aiMilking(state, data, farm, exec);
    return;
  }
  if (phase === 'auction') {
    doAuction(state, data, farm, p, exec, true);
    return;
  }

  // ---------- codzienny obchód ----------
  // etap 5: rozwój gospodarstwa – szczeble w kolejności z profilu (ai.json → development)
  const savingForInvest = p.rungsAfterInvest && (farm.development?.points ?? 0) > 0 && investSaving(state, data, farm, p);
  for (const id of savingForInvest ? [] : rungOrder(state, data, farm, p)) {
    if ((farm.development?.points ?? 0) <= 0) break;
    if (farm.development.owned.includes(id)) continue;
    const r = rungDef(data, id);
    if (farm.cash - (r?.cash ?? 0) < (p.cashBuffer ?? 0) + debtReserve(state, data, farm)) break; // czeka na pieniądze, nie przeskakuje kolejki
    const can = canBuyRung(data, farm, id);
    if (can.ok) exec({ type: 'buyRung', farmId: fid, rungId: id });
    else if (r?.requires || can.reason === 'rungLocked') continue; // warunek (np. siano) albo brak poprzedniego szczebla – dalej w kolejce
    else break;
  }
  for (const id of p.skillPriority) {
    if (farm.skillPoints <= 0) break;
    if (canLearnSkill(data, farm, id).ok) exec({ type: 'learnSkill', farmId: fid, skillId: id });
  }
  breed();
  if (!aiRound(state, data, farm, exec, p)) {
    care();
    collect();
  }

  // pasza
  const fs = feedStatus(data, farm, cal.season);
  const perBag = data.balance.feed.portionsPerBag;
  if (!roll(p.skipFeedChance) && fs.days < p.feedReserveDays) {
    const bags = Math.ceil((p.feedReserveDays * fs.perDay - fs.portions) / perBag);
    const price = getPrice(state, data, 'shop', 'feed', fid, 'buy');
    const affordable = Math.floor((farm.cash - data.balance.shop.creditLimit * 0.5) / price);
    const n = Math.max(0, Math.min(bags, affordable));
    if (n > 0) exec({ type: 'buy', farmId: fid, item: 'feed', qty: n });
  }
  for (const c of farm.coops) {
    if (farm.inventory.feed <= 0) break;
    const need = farm.animals.filter((a) => a.coopId === c.id).reduce((s, a) => s + dailyFeedNeed(data, farm, a, cal.season), 0);
    if (p.feedOnlyWhenEmpty && c.feeder >= need) continue;
    if (!canRound(data, farm, p) && feederCapacity(data, farm, c) - c.feeder >= perBag) exec({ type: 'fillFeeder', farmId: fid, coopId: c.id, bags: p.feedOnlyWhenEmpty ? 1 : undefined });
  }

  doOrders(state, data, farm, p, exec, roll);
  sellToShop(shopShareNow());
  for (const cls of ['eggPremium', 'eggGolden']) {
    const q = Math.floor(available(cls) * (p.pedigreeFocus ? 0.5 : 1));
    if (q > 0 && cls === 'eggGolden') exec({ type: 'sell', farmId: fid, place: 'shop', item: cls, qty: q });
    else if (q > 0) exec({ type: 'sell', farmId: fid, place: 'shop', item: cls, qty: q });
  }

  // stare kury, zbędne koguty, nadmiar piskląt
  for (const a of [...farm.animals]) {
    if (p.sellOld && a.sex === 'hen' && isOld(data, a) && ageLayFactor(data, a) < 0.5 && !a.brood && a.activity !== 'roof' && rarityRank(data, a.breed) === 0) exec({ type: 'sellAnimal', farmId: fid, animalId: a.id });
  }
  // przepełniony kurnik: sprzedajemy najmniej cenne kury (zwykłe, najstarsze)
  for (const c of farm.coops) {
    let over = coopOccupancy(farm, c.id) - coopLevelDef(data, c).capacity;
    const cheap = farm.animals.filter((a) => a.coopId === c.id && a.sex === 'hen' && a.stage === 'adult' && !a.brood && a.activity !== 'roof').sort((x, y) => rarityRank(data, x.breed) - rarityRank(data, y.breed) || y.ageDays - x.ageDays);
    for (const a of cheap) {
      if (over-- <= 0) break;
      exec({ type: 'sellAnimal', farmId: fid, animalId: a.id });
    }
  }
  for (const c of farm.coops) {
    const roosters = roostersIn(farm, c.id).sort((x, y) => rarityRank(data, y.breed) - rarityRank(data, x.breed));
    const keep = p.rooster || p.breeding ? 1 : 0;
    for (const r of roosters.slice(keep)) if (!p.pedigreeFocus || rarityRank(data, r.breed) === 0) exec({ type: 'sellAnimal', farmId: fid, animalId: r.id });
  }

  // inwestycje
  const reserve = p.cashBuffer + Math.max(0, (p.feedReserveDays * fs.perDay) / perBag) * getPrice(state, data, 'shop', 'feed', fid, 'buy')
    + debtReserve(state, data, farm); // scenariusz „Spadek”: pieniądze na ratę
  const free = () => farm.cash - reserve;
  if ((p.rooster || p.breeding) && isUnlocked(data, farm, 'rooster')) {
    for (const c of farm.coops) {
      if (!hasRooster(farm, c.id) && free() >= getPrice(state, data, 'shop', 'rooster', fid, 'buy')) exec({ type: 'buyRooster', farmId: fid, coopId: c.id });
    }
  }
  const henPrice = getPrice(state, data, 'shop', 'hen', fid, 'buy');
  const adults = farm.animals.filter((a) => a.stage === 'adult' && a.sex === 'hen').length;
  const chicks = farm.animals.filter((a) => a.stage === 'chick').length;
  // hodowca zostawia wolne miejsca na pisklęta dopiero, gdy ma większy kurnik (breedFromCapacity)
  const share = totalCapacity(farm, data) < (p.breedFromCapacity ?? 0) ? 1 : p.henTargetShare;
  const target = Math.floor(totalCapacity(farm, data) * share);
  let wanted = target - adults - Math.round(chicks * (1 - data.balance.hens.roosterShare));
  let guard = 0;
  while (wanted > 0 && free() >= henPrice && guard++ < 30) {
    const before = farm.animals.length;
    exec({ type: 'buyHen', farmId: fid });
    if (farm.animals.length === before) break;
    wanted -= 1;
  }
  // pomocnicy: pierwszy przy dużym stadzie kur, kolejni przy oborze i polu
  const helpers = farm.helpers ?? [];
  const busy = p.helperEarly || farm.animals.filter((a) => a.stage === 'adult').length >= 18 || (farm.livestock?.length ?? 0) >= 4 || (farm.beds?.length ?? 0) >= 8;
  const wantHelpers = Math.min(helperSlots(data, farm), p.maxHelpers ?? 1, busy ? 1 + ((farm.livestock?.length ?? 0) >= 6 ? 1 : 0) : 0);
  if (p.helper && helpers.length < wantHelpers && helperCandidates(state, data).length && free() > (p.helperCashMin ?? 100)) {
    exec({ type: 'hireHelper', farmId: fid });
  }
  if (helpers.length && farm.cash < 0) exec({ type: 'fireHelper', farmId: fid, name: helpers[helpers.length - 1].name });
  // przydział (etap 5.1): pierwszy pomocnik – złota rączka (wszystko), drugi – ogrodnik przy polu albo oborowy
  (farm.helpers ?? []).forEach((h, i) => {
    const hasBarn = (farm.livestock?.length ?? 0) > 0;
    const hasField = (farm.beds ?? []).some((b) => !b.garden);
    const template = i === 0 ? 'zlota' : hasField ? 'ogrodnik' : hasBarn ? 'oborowy' : 'drobiarz';
    const plan = templatePlan(data, farm, template);
    if (h.template !== template || h.hours !== 'day' || plan.rewir.some((id) => !h.rewir?.includes(id))) exec({ type: 'setHelperTasks', farmId: fid, name: h.name, template, hours: 'day' });
    if (h.wage < helperWage(data, h) * 0.95 && farm.cash > 50) exec({ type: 'setHelperWage', farmId: fid, name: h.name, wage: Math.ceil(helperWage(data, h) * 100) / 100 });
  });

  // etap 4: najpierw pole i obora – gdy bot odkłada na budynek albo maszynę, kurniki czekają
  aiBuyDevices(data, farm, exec, free, p); // etap 5.1: sprzęt automatyzujący
  const farming = farmingActive(data, farm, p) ? aiFarmingDaily(state, data, farm, p, exec, free) : 'none';
  // etap 5: ogródek, króliki, świnka na resztkach, pasieka, sad, stoisko
  aiBranchesDaily(state, data, farm, p, exec, free);
  // scenariusz z długiem: nadwyżkę spłacamy od razu (zimą dochody są małe)
  const debt = farm.ownerType === 'player' ? state.scenario?.debt : null;
  const spare = free() + debtReserve(state, data, farm); // odłożone na ratę też można wpłacić od razu
  const soon = debt?.left > 0 && (nextInstallment(state, data)?.day ?? 1e9) - dayOf(state.time.minute, data) <= 10;
  if (debt?.left > 0 && (spare > 150 || (soon && spare > 25))) exec({ type: 'payDebt', farmId: fid, amount: Math.min(debt.left, Math.floor(spare - (soon ? 10 : 40))) });
  const full = adults >= Math.max(1, Math.min(target, totalCapacity(farm, data) * 0.85));
  for (const item of farming === 'saving' ? [] : p.upgradePriority) {
    const r = tryInvest(state, data, farm, item, free(), exec, full, cal, p);
    if (r !== 'skip') break;
  }
  doAuction(state, data, farm, p, exec, false);
}

/**
 * Świadome kojarzenie: najrzadszy kogut dostaje „swój” kurnik, a do niego trafiają kury tej samej rasy
 * (zwykłe kury i zwykłe koguty są wyprowadzane do innych kurników). Para tej samej rasy = większa szansa na rzadsze pisklę.
 */
function arrangeBreeding(data, farm, exec) {
  if (farm.coops.length < 2) return;
  const fid = farm.id;
  const rank = (a) => rarityRank(data, a.breed);
  const top = farm.animals.filter((a) => a.sex === 'rooster' && a.stage === 'adult' && !a.brood).sort((x, y) => rank(y) - rank(x))[0];
  if (!top || rank(top) < 1) return;
  const target = top.coopId;
  const others = () => farm.coops.filter((c) => c.id !== target);
  // zwykły kogut w kurniku hodowlanym rozcieńcza krew – wyprowadzamy go
  for (const r of roostersIn(farm, target)) {
    if (r.id === top.id || rank(r) >= rank(top)) continue;
    const dest = others().find((c) => roostersIn(farm, c.id).length < data.balance.hens.maxRoostersPerCoop);
    if (dest) exec({ type: 'moveAnimal', farmId: fid, animalId: r.id, coopId: dest.id });
  }
  const mates = farm.animals.filter((a) => a.sex === 'hen' && a.stage === 'adult' && a.breed === top.breed && a.coopId !== target && !a.brood && a.activity !== 'roof');
  let guard = 0;
  for (const h of mates) {
    if (guard++ > 30) break;
    const targetCoop = farm.coops.find((c) => c.id === target);
    if (coopOccupancy(farm, target) >= coopLevelDef(data, targetCoop).capacity) {
      const out = farm.animals.find((a) => a.coopId === target && a.sex === 'hen' && a.stage === 'adult' && a.breed !== top.breed && !a.brood && a.activity !== 'roof');
      const dest = others().find((c) => coopOccupancy(farm, c.id) < coopLevelDef(data, c).capacity);
      if (!out || !dest) break;
      exec({ type: 'moveAnimal', farmId: fid, animalId: out.id, coopId: dest.id });
    }
    exec({ type: 'moveAnimal', farmId: fid, animalId: h.id, coopId: target });
  }
}

/** Zamówienia: realizuj, co się da; przyjmuj te, które da się zrobić przed terminem. */
function doOrders(state, data, farm, p, exec, roll) {
  const fid = farm.id;
  for (const o of [...state.orders.active]) {
    if (o.notFor === fid || (o.takenBy && o.takenBy !== fid)) continue;
    if (!o.takenBy && aiAcceptFarmOrder(state, data, farm, p, o) && roll(p.farming?.milkOrders ?? p.orders)) {
      exec({ type: 'acceptOrder', farmId: fid, orderId: o.id });
      continue;
    }
    if (o.subscription || o.service) continue;
    if (canFulfill(data, farm, o) && spareForOrder(data, farm, o, p)) {
      // jajka na zamówienie opłacają się, gdy płacą więcej niż Krysia
      if (o.takenBy === fid || roll(p.orders)) exec({ type: 'fulfillOrder', farmId: fid, orderId: o.id });
      continue;
    }
    if (o.takenBy || o.item !== 'egg' || !roll(p.orders * 0.6)) continue;
    const daysLeft = (o.deadline - state.time.minute) / data.balance.time.minutesPerDay;
    const perDay = farm.animals.filter((a) => a.stage === 'adult' && a.sex === 'hen').length * 0.6;
    if (farm.inventory.egg + perDay * daysLeft >= o.qty * 1.3) exec({ type: 'acceptOrder', farmId: fid, orderId: o.id });
  }
}

/**
 * Czy bot może oddać zwierzęta z zamówienia, nie psując sobie gospodarstwa:
 * nie oddaje ostatniego koguta w kurniku, rasowych zwierząt (chyba że zamówienie ich chce
 * i ma nadmiar), a „na rosół” tylko stare albo nadmiarowe kury.
 */
function spareForOrder(data, farm, o, p) {
  if (['egg', 'eggPremium', 'eggGolden'].includes(o.item)) return true;
  const list = animalsForOrder(data, farm, o).slice(0, o.qty);
  for (const a of list) {
    const rank = rarityRank(data, a.breed);
    if (rank >= 1 && !(o.breed && farm.animals.filter((b) => b.breed === a.breed && b.sex === a.sex && b.stage === 'adult').length > 2)) return false;
    if (a.sex === 'rooster' && a.stage === 'adult' && roostersIn(farm, a.coopId).filter((r) => !list.includes(r)).length < ((p.rooster || p.breeding) ? 1 : 0)) return false;
    if (o.item === 'oldHen' && !isOld(data, a) && !p.sellOld) return false;
  }
  return true;
}

function doCollector(state, data, farm, p, exec) {
  const act = state.events.active.find((a) => a.defId === 'collector');
  if (!act) return;
  const fid = farm.id;
  const cfg = data.balance.collector;
  for (const cls of ['eggPremium', 'eggGolden']) {
    const q = Math.floor((farm.inventory[cls] ?? 0) * (p.pedigreeFocus ? 0.6 : 1));
    if (q > 0) exec({ type: 'collectorTrade', farmId: fid, eventId: act.id, action: 'sellEggs', item: cls, qty: q });
  }
  // sprzedaż nadmiarowych rasowych kogutów; kury rasowe sprzedaje tylko bot nienastawiony na hodowlę
  for (const a of [...farm.animals]) {
    if (a.stage !== 'adult' || a.brood || rarityRank(data, a.breed) < 1) continue;
    const price = cfg.buys[a.sex]?.[rarityOf(data, a.breed)] ?? 0;
    if (!price) continue;
    const spareRooster = a.sex === 'rooster' && roostersIn(farm, a.coopId).length > 1;
    if ((!p.pedigreeFocus && rarityRank(data, a.breed) >= 1) || spareRooster || (p.pedigreeFocus && rarityRank(data, a.breed) >= 3)) {
      exec({ type: 'collectorTrade', farmId: fid, eventId: act.id, action: 'sellAnimal', animalId: a.id });
    }
  }
  if (!p.collectorBuy) return;
  // przed rozbudową kurnika kupujemy tylko rasowego koguta (nie zajmuje miejsca, a „uszlachetnia” pisklęta)
  // i tylko wtedy, gdy zostanie zapas na rozbudowę
  const early = p.collectorAfterUpgrade && !farm.coops.some((c) => c.level >= 2);
  for (const o of act.offers) {
    if (o.sold || farm.cash - o.price < p.cashBuffer || (early && farm.cash - o.price < 40)) continue;
    if (o.sex === 'rooster' && farm.animals.some((a) => a.sex === 'rooster' && a.breed === o.breed)) continue;
    exec({ type: 'collectorTrade', farmId: fid, eventId: act.id, action: 'buy', offerId: o.id });
  }
}

/** Działki: gdy na własnych działkach brakuje miejsca, kupujemy albo licytujemy. */
function doAuction(state, data, farm, p, exec, finalCall) {
  if (!p.expand || !isUnlocked(data, farm, 'land')) return;
  const needLand = isUnlocked(data, farm, data.buildings.coop.unlock) && !findFreeSpot(state, data, farm, 1) && farm.coops.every((c) => c.level >= 2);
  if (!needLand) return;
  const a = state.land.auction;
  if (a) {
    const cap = plotPrice(data, a.plotId) * p.landBidFactor;
    const min = auctionMinBid(state, data);
    const mine = a.bids[farm.id] ?? 0;
    const top = Math.max(0, ...Object.values(a.bids));
    if (mine < top || mine === 0) {
      if (min <= cap && farm.cash - min >= p.cashBuffer) exec({ type: 'placeBid', farmId: farm.id, plotId: a.plotId, amount: min + (finalCall ? 5 : 0) });
    }
    return;
  }
  if (finalCall) return;
  const cheapest = plotsForSale(state, data).sort((x, y) => plotPrice(data, x) - plotPrice(data, y))[0];
  if (cheapest && farm.cash - plotPrice(data, cheapest) >= p.cashBuffer + 150) exec({ type: 'buyPlot', farmId: farm.id, plotId: cheapest });
}

function tryInvest(state, data, farm, item, money, exec, full, cal) {
  const fid = farm.id;
  const levels = data.buildings.coop.levels;
  if (item === 'coopLevel2' || item === 'coopLevel3') {
    const lvl = item === 'coopLevel2' ? 2 : 3;
    const coop = farm.coops.find((c) => c.level === lvl - 1 && canPlace(state, data, farm, { plotId: c.plotId, x: c.x, z: c.z, rot: c.rot, level: lvl, ignoreCoopId: c.id }).ok);
    if (!coop || !isUnlocked(data, farm, levels[lvl - 1].unlock)) return 'skip';
    if (!full) return 'skip';
    if (money < buildPrice(data, farm, levels[lvl - 1].cost)) return 'wait';
    exec({ type: 'upgradeCoop', farmId: fid, coopId: coop.id });
    return 'done';
  }
  if (item === 'secondCoop') {
    if (!full || !isUnlocked(data, farm, data.buildings.coop.unlock)) return 'skip';
    if (farm.coops.some((c) => c.level < 2)) return 'skip';
    const spot = findFreeSpot(state, data, farm, 1);
    if (!spot) return 'skip';
    if (money < buildPrice(data, farm, data.buildings.coop.buildCost)) return 'wait';
    exec({ type: 'buildCoop', farmId: fid, ...spot });
    return 'done';
  }
  const def = data.items[item];
  if (!def?.kind || !isUnlocked(data, farm, def.unlock)) return 'skip';
  const price = getPrice(state, data, 'shop', item, fid, 'buy');
  let coop = null;
  if (def.kind === 'farmUpgrade' && farm.upgrades[item]) return 'skip';
  if (item === 'vaccination' && farm.vaccinatedUntil > state.time.minute + data.balance.time.minutesPerDay * 2) return 'skip';
  if (item === 'insulation') {
    if (cal.season.id !== 'autumn' && cal.season.id !== 'winter') return 'skip';
    coop = farm.coops.find((c) => !c.insulated);
    if (!coop) return 'skip';
  }
  if (money < price) return 'wait';
  exec({ type: 'buyUpgrade', farmId: fid, item, coopId: coop?.id });
  return 'done';
}

export function aiEventDecision(state, data, farm, act) {
  const p = profileOf(data, farm);
  if (act.defId === 'disease') return p.vet && farm.cash > data.balance.shop.vetPrice + p.cashBuffer ? 'vet' : 'wait';
  return act.choices[act.choices.length - 1];
}

/**
 * Bot podcina cenę gracza (profil followPlayer): dla każdego towaru, który obaj mają na straganie,
 * a gracz sprzedaje taniej – schodzi poniżej jego ceny, ale nie niżej niż minPriceFactor × cena rynkowa.
 */
function followPlayerPrices(state, data, farm, p, exec, A) {
  const player = playerFarm(state);
  if (!p.followPlayer || player.id === farm.id) return;
  for (const item of marketGoods(data)) {
    if (stallQty(farm, item) <= 0 || stallQty(player, item) <= 0) continue;
    const P = marketPrice(state, data, item);
    const mine = stallAsk(state, data, farm, item);
    const theirs = stallAsk(state, data, player, item);
    if (theirs < mine) exec({ type: 'marketSetPrice', farmId: farm.id, item, price: Math.round(Math.max(P * p.minPriceFactor, theirs - p.undercutStep * P * A) * 100) / 100 });
  }
}
