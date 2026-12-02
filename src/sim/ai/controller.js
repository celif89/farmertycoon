// Mózg gospodarstw komputerowych (i automatycznego gracza w npm run sim).
// Bot NIE zmienia stanu sam – zwraca listę poleceń, które idą przez ten sam dispatch co gracz.
// Parametry strategii: src/data/ai.json → profiles.
import { random } from '../rng.js';
import { getPrice, buildPrice } from '../economy.js';
import { calendarOf, dayOf } from '../time.js';
import { isUnlocked, canLearnSkill } from '../progression.js';
import { marketPrice, nextMarketDay, shopEggRoom, isMarketOpen, stallAsk } from '../market.js';
import { dailyFeedNeed, feederCapacity, hasRooster, isOld, ageLayFactor } from '../animals.js';
import { coopHasRoom, totalCapacity, coopLevelDef, coopOccupancy, playerFarm } from '../state.js';
import { difficultyParam } from '../params.js';

export function profileOf(data, farm, override) {
  return data.ai.profiles[override ?? farm.profile] ?? data.ai.profiles.careful;
}

/** Które fazy decyzji przypadają na tę minutę doby. */
export function aiPhasesAt(state, data, farm, mod, profile) {
  const phases = [];
  const session = state.market.session;
  if (profile.earlyShop && mod === 6 * 60 + 5) phases.push('earlyShop');
  if (mod === Math.round(profile.dailyHour * 60)) phases.push('daily');
  if (profile.collectTimes >= 2 && mod === 18 * 60) phases.push('evening');
  if (session.open && session.day === dayOf(state.time.minute, data)) {
    if (mod === session.openMinute + 2) phases.push('marketOpen');
    if (mod === session.openMinute + 180) phases.push('marketCheck');
  }
  return phases;
}

function feedStatus(data, farm, season) {
  const perDay = farm.animals.reduce((s, a) => s + dailyFeedNeed(data, farm, a, season), 0);
  const portions = farm.inventory.feed * data.balance.feed.portionsPerBag + farm.coops.reduce((s, c) => s + c.feeder, 0);
  return { perDay, portions, days: perDay > 0 ? portions / perDay : 99 };
}

/** Polecenia bota dla danej fazy. `exec` wykonuje polecenie od razu (kolejne decyzje widzą skutki). */
export function runAiPhase(state, data, farm, phase, exec, profileOverride) {
  const p = profileOf(data, farm, profileOverride);
  const A = difficultyParam(state, 'aiAggression');
  const cal = calendarOf(state.time.minute, data);
  const fid = farm.id;

  const collect = () => {
    for (const c of farm.coops) if (c.nest.length) exec({ type: 'collectEggs', farmId: fid, coopId: c.id });
  };
  // gdy targ blisko i płaci wyraźnie lepiej niż Krysia – większość jajek czeka na targ
  const shopShareNow = () => {
    if (!isUnlocked(data, farm, 'market')) return 1;
    const md = nextMarketDay(state, data);
    if (md === null || md - cal.day > 3) return 1;
    const better = marketPrice(state, data, 'egg') * Math.min(1, p.marketPriceFactor) > getPrice(state, data, 'shop', 'egg', fid, 'sell') * 1.1;
    return better ? p.shopShareBeforeMarket : 1;
  };
  const sellToShop = (share) => {
    const room = shopEggRoom(state, data, farm);
    const qty = Math.min(room, Math.floor(farm.inventory.egg * share));
    if (qty > 0) exec({ type: 'sell', farmId: fid, place: 'shop', item: 'egg', qty });
  };

  if (phase === 'earlyShop') {
    collect();
    sellToShop(p.shopShare * shopShareNow());
    return;
  }
  if (phase === 'evening') {
    collect();
    return;
  }
  if (phase === 'marketOpen' || phase === 'marketCheck') {
    if (!isUnlocked(data, farm, 'market') || !isMarketOpen(state)) return;
    const P = marketPrice(state, data, 'egg');
    const depressed = p.avoidDumpFactor > 0 && state.market.items.egg.factor < p.avoidDumpFactor;
    if (phase === 'marketOpen') {
      collect();
      if (depressed) return;
      const f = p.marketPriceFactor < 1 ? 1 - (1 - p.marketPriceFactor) * A : p.marketPriceFactor;
      const qty = Math.floor(farm.inventory.egg * p.marketShare);
      if (qty > 0) exec({ type: 'marketList', farmId: fid, qty, price: Math.max(0.05, Math.round(P * f * 100) / 100) });
      return;
    }
    // marketCheck: reakcja na gracza
    if (farm.stall.egg <= 0) return;
    if (depressed) {
      exec({ type: 'marketWithdraw', farmId: fid });
      sellToShop(1);
      return;
    }
    const player = playerFarm(state);
    if (p.followPlayer && player.id !== fid && player.stall.egg > 0) {
      const mine = stallAsk(state, data, farm);
      const theirs = stallAsk(state, data, player);
      if (theirs < mine) {
        const price = Math.max(P * p.minPriceFactor, theirs - p.undercutStep * P * A);
        exec({ type: 'marketSetPrice', farmId: fid, price: Math.round(price * 100) / 100 });
      }
    }
    return;
  }

  // ---------- codzienny obchód ----------
  // umiejętności
  for (const id of p.skillPriority) {
    if (farm.skillPoints <= 0) break;
    if (canLearnSkill(data, farm, id).ok) exec({ type: 'learnSkill', farmId: fid, skillId: id });
  }
  collect();

  // rozmnażanie
  if (p.breeding) {
    for (const c of farm.coops) {
      if (!c.nest.length) continue;
      const fertile = hasRooster(farm, c.id);
      if (!fertile) continue;
      if (farm.upgrades.candler) exec({ type: 'candleEggs', farmId: fid, coopId: c.id });
      const roomLeft = coopLevelDef(data, c).capacity - coopOccupancy(farm, c.id) - farm.animals.filter((a) => a.coopId === c.id && a.stage === 'chick').length;
      if (roomLeft < 3) continue;
      if (farm.upgrades.incubator && !farm.incubator.eggs.length) exec({ type: 'setForHatching', farmId: fid, coopId: c.id, target: 'incubator' });
      else if (!farm.animals.some((a) => a.coopId === c.id && a.brood) && cal.season.id !== 'winter') exec({ type: 'setForHatching', farmId: fid, coopId: c.id, target: 'broody' });
    }
    for (const c of farm.coops) if (c.nest.length) exec({ type: 'collectEggs', farmId: fid, coopId: c.id });
  }

  // pasza
  const fs = feedStatus(data, farm, cal.season);
  const perBag = data.balance.feed.portionsPerBag;
  const skipFeed = random(state) < p.skipFeedChance;
  if (!skipFeed && fs.days < p.feedReserveDays) {
    const bags = Math.ceil((p.feedReserveDays * fs.perDay - fs.portions) / perBag);
    const price = getPrice(state, data, 'shop', 'feed', fid, 'buy');
    const affordable = Math.floor((farm.cash - data.balance.shop.creditLimit * 0.5) / price);
    const n = Math.max(0, Math.min(bags, affordable));
    if (n > 0) exec({ type: 'buy', farmId: fid, item: 'feed', qty: n });
  }
  for (const c of farm.coops) {
    if (farm.inventory.feed <= 0) break;
    // „mało dba”: dosypuje dopiero, gdy karmnik prawie pusty (kury rano bywają głodne)
    const need = farm.animals.filter((a) => a.coopId === c.id).reduce((s, a) => s + dailyFeedNeed(data, farm, a, cal.season), 0);
    if (p.feedOnlyWhenEmpty && c.feeder >= need) continue;
    if (feederCapacity(data, farm, c) - c.feeder >= perBag) exec({ type: 'fillFeeder', farmId: fid, coopId: c.id, bags: p.feedOnlyWhenEmpty ? 1 : undefined });
  }

  // sprzedaż: sklep zawsze trochę, reszta czeka na targ (jeśli odblokowany i blisko)
  sellToShop(shopShareNow());

  // stare kury i zbędne koguty
  for (const a of [...farm.animals]) {
    if (p.sellOld && a.sex === 'hen' && isOld(data, a) && ageLayFactor(data, a) < 0.5 && !a.brood && a.activity !== 'roof') exec({ type: 'sellAnimal', farmId: fid, animalId: a.id });
  }
  for (const c of farm.coops) {
    const roosters = farm.animals.filter((a) => a.coopId === c.id && a.sex === 'rooster' && a.stage === 'adult');
    const keep = p.rooster ? 1 : 0;
    for (const r of roosters.slice(keep)) exec({ type: 'sellAnimal', farmId: fid, animalId: r.id });
  }

  // inwestycje
  const reserve = p.cashBuffer + Math.max(0, p.feedReserveDays * fs.perDay / perBag) * getPrice(state, data, 'shop', 'feed', fid, 'buy');
  const free = () => farm.cash - reserve;
  if (p.rooster && isUnlocked(data, farm, 'rooster')) {
    for (const c of farm.coops) {
      if (!hasRooster(farm, c.id) && coopHasRoom(farm, c, data) && free() >= getPrice(state, data, 'shop', 'rooster', fid, 'buy')) exec({ type: 'buyRooster', farmId: fid, coopId: c.id });
    }
  }
  const henPrice = getPrice(state, data, 'shop', 'hen', fid, 'buy');
  const adults = farm.animals.filter((a) => a.stage === 'adult').length;
  const chicks = farm.animals.filter((a) => a.stage === 'chick').length;
  const target = Math.floor(totalCapacity(farm, data) * p.henTargetShare);
  const brooding = farm.animals.filter((a) => a.brood).length;
  const room = totalCapacity(farm, data) - adults;
  const breederPause = p.breeding && room > 0 && chicks + brooding * 3 >= room;
  let wanted = target - adults - chicks;
  while (!breederPause && wanted > 0 && free() >= henPrice) {
    const before = farm.animals.length;
    exec({ type: 'buyHen', farmId: fid });
    if (farm.animals.length === before) break;
    wanted -= 1;
  }
  // jedna większa inwestycja dziennie, gdy kurniki są (prawie) pełne
  // „pełne” = bot ma tyle zwierząt, ile chciał przy obecnych kurnikach
  const full = adults + chicks >= Math.max(1, Math.min(target, totalCapacity(farm, data) * 0.85)) || breederPause;
  // inwestycje po kolei wg priorytetu: jeśli na pierwszą sensowną brakuje pieniędzy – oszczędzamy
  for (const item of p.upgradePriority) {
    const r = tryInvest(state, data, farm, item, free(), exec, full, cal);
    if (r !== 'skip') break;
  }
}

function tryInvest(state, data, farm, item, money, exec, full, cal) {
  const fid = farm.id;
  const levels = data.buildings.coop.levels;
  if (item === 'coopLevel2' || item === 'coopLevel3') {
    const lvl = item === 'coopLevel2' ? 2 : 3;
    const coop = farm.coops.find((c) => c.level === lvl - 1);
    if (!coop || !isUnlocked(data, farm, levels[lvl - 1].unlock)) return 'skip';
    if (!full) return 'skip';
    if (money < buildPrice(data, farm, levels[lvl - 1].cost)) return 'wait';
    exec({ type: 'upgradeCoop', farmId: fid, coopId: coop.id });
    return 'done';
  }
  if (item === 'secondCoop') {
    if (!full || !isUnlocked(data, farm, data.buildings.coop.newCoopUnlock)) return 'skip';
    if (farm.coops.some((c) => c.level < 2)) return 'skip';
    const slot = data.map.plots[farm.plotId].slots.find((s) => !farm.coops.some((c) => c.slotId === s.id));
    if (!slot) return 'skip';
    if (money < buildPrice(data, farm, data.buildings.coop.newCoopCost)) return 'wait';
    exec({ type: 'buildCoop', farmId: fid, slotId: slot.id });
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

/** Decyzja bota w zdarzeniu (np. weterynarz przy chorobie). */
export function aiEventDecision(state, data, farm, act) {
  const p = profileOf(data, farm);
  if (act.defId === 'disease') return p.vet && farm.cash > data.balance.shop.vetPrice + p.cashBuffer ? 'vet' : 'wait';
  return act.choices[act.choices.length - 1];
}

