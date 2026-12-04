// Etap 5: scenariusze, piaskownica, boty w nowych gałęziach, przegląd ula i poidło, resztki dom po domu.
import { describe, it, expect } from 'vitest';
import { Simulation, gameData } from '../src/sim/index.js';
import { scenarioStatus, unlockedScenarios, forceScenarioEnd, debtDue, nextInstallment } from '../src/sim/scenarios.js';
import { dayOf, calendarOf } from '../src/sim/time.js';
import { serializeSave, deserializeSave } from '../src/sim/save.js';
import { rungOrder } from '../src/sim/ai/branches.js';
import { DAY, advanceTo } from './helpers.js';

const P = 'farm1';
const scen = (id, extra = {}) => Simulation.newGame({ seed: 7, playSeed: 7, mode: 'scenario', scenario: id, ...extra }, gameData);
const days = (sim, n) => { for (let i = 0; i < n * DAY; i++) sim.step(); };

describe('scenariusze', () => {
  it('każdy scenariusz startuje: start, kod wsi, cele, stan w zapisie', () => {
    for (const id of gameData.scenarios.order) {
      const def = gameData.scenarios.scenarios[id];
      const sim = scen(id);
      const s = sim.state.scenario;
      expect(s.id).toBe(id);
      expect(sim.state.mode.type).toBe('scenario');
      expect(sim.state.world.code).toBe(def.code);
      expect(sim.player.development.start).toBe(def.start);
      expect(s.endDay - s.startDay).toBe(def.days);
      const st = scenarioStatus(sim.state, gameData);
      expect(st.goals.length).toBe(def.goals.length);
      expect(st.daysLeft).toBe(def.days);
      // zapis i wczytanie zachowują scenariusz
      const back = deserializeSave(serializeSave(sim.state, {}), gameData).state;
      expect(back.scenario.id).toBe(id);
    }
  });

  it('ten sam kod wsi, inne playSeed – ta sama wieś, inna losowość', () => {
    const a = scen('spadek', { playSeed: 1 });
    const b = scen('spadek', { playSeed: 2 });
    expect(JSON.stringify(a.state.world)).toBe(JSON.stringify(b.state.world));
    expect(a.state.rng).not.toBe(b.state.rng);
  });

  it('Zima stulecia zaczyna się pierwszego dnia zimy', () => {
    const sim = scen('zima');
    const cal = calendarOf(sim.state.time.minute, gameData);
    expect(cal.season.id).toBe('winter');
    expect(cal.dayInSeason).toBe(1);
    expect(sim.player.hives.length).toBe(1);
    expect(sim.player.livestock.filter((a) => a.species === 'rabbit').length).toBe(2);
  });

  it('Spadek: raty z danych, spłata, przegrana przy braku raty', () => {
    const sim = scen('spadek');
    const def = gameData.scenarios.scenarios.spadek;
    const d = sim.state.scenario.debt;
    expect(d.total).toBe(def.debt.total);
    expect(d.dues.reduce((s, x) => s + x.amount, 0)).toBe(def.debt.total);
    expect(nextInstallment(sim.state, gameData).amount).toBe(def.debt.dues[0].amount);
    // wcześniejsza wpłata
    sim.player.cash = 500;
    const r = sim.dispatch({ type: 'payDebt', farmId: P, amount: 60 });
    expect(r.ok).toBe(true);
    expect(sim.state.scenario.debt.left).toBe(def.debt.total - 60);
    expect(nextInstallment(sim.state, gameData).amount).toBe(def.debt.dues[0].amount - 60);
    // bez pieniędzy w dniu raty – przegrana
    sim.player.cash = 0;
    let ended = null;
    sim.on('scenarioEnded', (e) => (ended = e));
    days(sim, def.debt.dues[0].day);
    expect(ended?.result).toBe('lose');
    expect(ended.reason).toBe('missedInstallment');
    expect(debtDue(sim.state, gameData)).toBeGreaterThan(0);
  });

  it('Spadek: bank sam pobiera ratę, gdy są pieniądze; całość spłacona = wygrana z kłosami', () => {
    const sim = scen('spadek');
    sim.player.cash = 5000;
    let ended = null;
    sim.on('scenarioEnded', (e) => (ended = e));
    days(sim, 16);
    expect(sim.state.scenario.debt.paid).toBeGreaterThan(0);
    sim.dispatch({ type: 'payDebt', farmId: P, amount: sim.state.scenario.debt.left });
    days(sim, 1);
    expect(ended?.result).toBe('win');
    expect(ended.stars).toBeGreaterThanOrEqual(1);
    expect(ended.stars).toBeLessThanOrEqual(3);
  });

  it('Pszczelarz: reguła zabrania innych gałęzi drzewka (także botowi)', () => {
    const sim = scen('pszczelarz');
    const f = sim.player;
    f.development.points = 3;
    f.cash = 1000;
    expect(sim.dispatch({ type: 'buyRung', farmId: P, rungId: 'garden1' }).error).toBe('scenarioRule');
    expect(sim.dispatch({ type: 'buyRung', farmId: P, rungId: 'apiary2' }).ok).toBe(true);
    const order = rungOrder(sim.state, gameData, f, gameData.ai.profiles.careful);
    expect(order.every((id) => id.startsWith('apiary') || id.startsWith('orchard'))).toBe(true);
  });

  it('Z miasta: niska reputacja = gorsze ceny (modyfikator zaufania), potem znika', () => {
    const sim = scen('miasto');
    expect(sim.player.reputation).toBe(0);
    days(sim, 1);
    expect(sim.player.mods.some((m) => m.source === 'trust')).toBe(true);
    sim.player.reputation = 60;
    days(sim, 1);
    expect(sim.player.mods.some((m) => m.source === 'trust')).toBe(false);
  });

  it('Królowa dożynek: festyn i Święto miodu na pewno latem', () => {
    const sim = scen('dozynki');
    const seen = new Set();
    sim.on('eventHappened', (e) => seen.add(e.defId));
    days(sim, gameData.balance.time.daysPerSeason + 8);
    expect(seen.has('festival')).toBe(true);
    expect(seen.has('honeyFestival')).toBe(true);
  });

  it('F9: wygraj/przegraj od ręki; odblokowanie kolejnych po wygranej', () => {
    const sim = scen('miasto');
    const ev = forceScenarioEnd(sim.state, gameData, 'win');
    expect(ev[0].type).toBe('scenarioEnded');
    expect(sim.state.scenario.result).toBe('win');
    expect(forceScenarioEnd(sim.state, gameData, 'lose')).toEqual([]);
    const order = gameData.scenarios.order;
    expect(unlockedScenarios(gameData, {})).toEqual(order.slice(0, 2));
    expect(unlockedScenarios(gameData, { miasto: { stars: 2 } })).toEqual(order.slice(0, 3));
  });

  it('piaskownica: wszystko odblokowane i gotówka z suwaka', () => {
    const sim = Simulation.newGame({ seed: 3, mode: 'sandbox', sandboxCash: 7000 }, gameData);
    const f = sim.player;
    expect(f.cash).toBe(7000);
    expect(f.unlockAll).toBe(true);
    expect(sim.state.mode.type).toBe('sandbox');
    expect(sim.state.scenario).toBeNull();
  });
});

describe('pasieka: przegląd ula i poidło', () => {
  const beeSim = () => Simulation.newGame({ seed: 5, start: 'pasieka', code: 'MALA22', rivals: 'classic' }, gameData);

  it('przegląd raz dziennie na ul, zmniejsza szansę rójki, daje PD', () => {
    const sim = beeSim();
    const h = sim.player.hives[0];
    const xp = sim.player.xp;
    const r = sim.dispatch({ type: 'inspectHive', farmId: P, hiveId: h.id });
    expect(r.ok).toBe(true);
    expect(r.events[0].type).toBe('hiveInspected');
    expect(h.calmUntil).toBeGreaterThan(sim.state.time.minute);
    expect(sim.player.xp).toBeGreaterThan(xp);
    expect(sim.dispatch({ type: 'inspectHive', farmId: P, hiveId: h.id }).error).toBe('alreadyInspected');
  });

  it('poidło wysycha w ciepłe pory; puste = mniej miodu; dolewanie', () => {
    const sim = beeSim();
    expect(sim.dispatch({ type: 'waterBees', farmId: P }).error).toBe('beeWaterFull');
    days(sim, 3);
    expect(sim.player.beeWater).toBeLessThan(0.6);
    expect(sim.dispatch({ type: 'waterBees', farmId: P }).ok).toBe(true);
    expect(sim.player.beeWater).toBe(1);
  });
});

describe('świnka: resztki dom po domu', () => {
  it('wiadra spod jednego domu, potem z obiadu', () => {
    const sim = Simulation.newGame({ seed: 4, start: 'swinka', code: 'MALA22', rivals: 'classic' }, gameData);
    const f = sim.player;
    const pen = f.buildings.find((b) => b.type === 'pigPen');
    pen.trough = 0;
    advanceTo(sim, 8);
    expect(f.scraps.buckets).toBe(f.scraps.houses.length);
    const house = f.scraps.houses[0];
    const n = f.scraps.houses.filter((h) => h === house).length;
    const before = f.scraps.buckets;
    const r = sim.dispatch({ type: 'collectScraps', farmId: P, buildingId: pen.id, houseId: house });
    expect(r.ok).toBe(true);
    expect(f.scraps.buckets).toBe(before - n);
    expect(f.scraps.houses.includes(house)).toBe(false);
    expect(sim.dispatch({ type: 'collectScraps', farmId: P, buildingId: pen.id, houseId: house }).error).toBe('noScraps');
    // domy z resztkami pochodzą z wylosowanej wsi
    for (const h of f.scraps.houses) expect(sim.state.world.village.scrapsHouses).toContain(h);
    const left = f.scraps.buckets;
    advanceTo(sim, gameData.livestock.scraps.lunchHour + 0.1);
    expect(f.scraps.buckets).toBeGreaterThan(left);
  });
});

describe('wyposażenie i boty nowych gałęzi', () => {
  it('kupno kombinezonu przez „buy” to wyposażenie, nie towar w magazynie', () => {
    const sim = Simulation.newGame({ seed: 2, start: 'kurnik', code: 'MALA22' }, gameData);
    const f = sim.player;
    f.development.owned.push('apiary1');
    f.cash = 200;
    expect(sim.dispatch({ type: 'buy', farmId: P, item: 'beeSuit', qty: 1 }).ok).toBe(true);
    expect(f.upgrades.beeSuit).toBe(true);
    expect(f.inventory.beeSuit ?? 0).toBe(0);
  });

  it('gracz-bot z każdym startem dochodzi do poziomu 5 w pierwszym roku i nie bankrutuje', () => {
    for (const start of gameData.starts.order) {
      const sim = Simulation.newGame({ seed: 11, start, code: 'BABA56', rivals: 'classic' }, gameData, { autopilot: { farmId: P, profile: 'careful' } });
      days(sim, gameData.balance.time.daysPerSeason * 4);
      expect(sim.player.level, start).toBeGreaterThanOrEqual(5);
      expect(sim.player.bankrupt, start).toBeFalsy();
    }
  }, 60000);

  it('boty z nowymi startami kupują szczeble swojej gałęzi (aiRungs) i dbają o zwierzęta', () => {
    const sim = Simulation.newGame({ seed: 12, start: 'kurnik', code: 'KRWA34', rivals: 'classic' }, gameData);
    days(sim, 20);
    for (const f of sim.state.farms.filter((x) => x.ownerType === 'ai')) {
      const start = f.development.start;
      expect(f.development.owned.length, `${f.id} ${start}`).toBeGreaterThan(1);
      expect(f.stats.animalsLost ?? 0, `${f.id} ${start}`).toBeLessThan(5);
    }
    expect(dayOf(sim.state.time.minute, gameData)).toBeGreaterThan(20);
  }, 60000);
});

describe('zamówienia nowych gałęzi', () => {
  const tpl = (id) => gameData.orders.templates.find((t) => t.id === id);

  it('każda gałąź ma 5–8 szablonów zamówień', () => {
    const byUnlock = (keys) => gameData.orders.templates.filter((t) => keys.includes(t.unlock)).length;
    for (const [branch, keys] of Object.entries({ garden: ['garden'], rabbits: ['rabbits'], pigs: ['pigPen', 'potatoPatch'], apiary: ['bees'], orchard: ['orchard'] })) {
      const n = byUnlock(keys);
      expect(n, branch).toBeGreaterThanOrEqual(5);
      expect(n, branch).toBeLessThanOrEqual(8);
    }
  });

  it('króliki na zamówienie: najpierw młode, para rozpłodowa zostaje', async () => {
    const { createOrder } = await import('../src/sim/orders.js');
    const sim = Simulation.newGame({ seed: 4, start: 'ogrodek', code: 'MALA22' }, gameData);
    const f = sim.player;
    const o = createOrder(sim.state, gameData, { ...tpl('rabbitBreeder'), qty: [2, 2] });
    expect(canFulfillNow(sim, o)).toBe(false); // tylko para rozpłodowa
    const { createRabbit } = await import('../src/sim/branches/rabbits.js');
    const hutch = f.buildings.find((b) => b.type === 'hutch');
    for (let i = 0; i < 3; i++) createRabbit(sim.state, gameData, f, hutch.id, { breed: 'rabbitGrey', role: 'kit', ageDays: 6 });
    const cash = f.cash;
    expect(sim.dispatch({ type: 'fulfillOrder', farmId: P, orderId: o.id }).ok).toBe(true);
    expect(f.cash).toBeCloseTo(cash + o.total, 2);
    expect(f.livestock.filter((a) => a.species === 'rabbit' && a.role === 'kit').length).toBe(1);
    expect(f.livestock.some((a) => a.role === 'doe') && f.livestock.some((a) => a.role === 'buck')).toBe(true);
  });

  it('tucznik na zamówienie dopiero, gdy podrośnie; miód z magazynu', async () => {
    const { createOrder } = await import('../src/sim/orders.js');
    const sim = Simulation.newGame({ seed: 4, start: 'swinka', code: 'MALA22' }, gameData);
    const f = sim.player;
    const o = createOrder(sim.state, gameData, tpl('butcherZenek'));
    expect(sim.dispatch({ type: 'fulfillOrder', farmId: P, orderId: o.id }).error).toBe('notEnoughItems');
    f.livestock[0].weight = gameData.livestock.pig.targetWeight;
    expect(sim.dispatch({ type: 'fulfillOrder', farmId: P, orderId: o.id }).ok).toBe(true);
    expect(f.livestock.filter((a) => a.species === 'pig').length).toBe(0);
    const h = createOrder(sim.state, gameData, tpl('honeyCafe'));
    f.inventory.honeyMulti = h.qty;
    const sold = f.stats.honeyJarsSold ?? 0;
    expect(sim.dispatch({ type: 'fulfillOrder', farmId: P, orderId: h.id }).ok).toBe(true);
    expect(f.inventory.honeyMulti).toBe(0);
    expect(f.stats.honeyJarsSold).toBe(sold + h.qty);
  });
});

function canFulfillNow(sim, o) {
  return sim.dispatch({ type: 'fulfillOrder', farmId: P, orderId: o.id }).ok;
}

describe('drobne poprawki etapu 5', () => {
  it('konewka: podlewanie grządki bez niej trwa dłużej', async () => {
    const { workDuration } = await import('../src/sim/farming/work.js');
    const sim = Simulation.newGame({ seed: 4, start: 'ogrodek', code: 'MALA22' }, gameData);
    const f = sim.player;
    const bed = f.beds.find((b) => b.garden);
    const withCan = workDuration(sim.state, gameData, f, 'water', 'hand', { bed });
    f.upgrades.wateringCan = false;
    expect(workDuration(sim.state, gameData, f, 'water', 'hand', { bed })).toBeGreaterThan(withCan);
  });

  it('miodobranie zabiera pyłek do magazynu i liczy rekord pory roku', async () => {
    const { harvestHive } = await import('../src/sim/branches/apiary.js');
    const sim = Simulation.newGame({ seed: 5, start: 'pasieka', code: 'MALA22' }, gameData);
    const f = sim.player;
    const h = f.hives[0];
    h.honey = { multiflower: 6 };
    h.pollen = 0.4;
    f.inventory.jar = 20;
    const r = harvestHive(sim.state, gameData, f, h, { extractor: false });
    expect(r.jars).toBeGreaterThan(0);
    expect(f.inventory.pollen).toBeCloseTo(0.4, 3);
    expect(h.pollen).toBe(0);
    expect(sim.state.playerStats.records.honeySeason.value).toBe(r.jars);
  });
});
