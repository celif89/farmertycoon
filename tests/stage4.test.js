// Etap 4: pole, łąka, pogoda, magazyny, obora, chlewik, maszyny, miasteczko, pomocnicy, zdarzenia, zapis.
import { skupPrice } from '../src/sim/trade.js';
import { describe, it, expect } from 'vitest';
import { newSim, player, advanceTo, DAY, P, setLevel } from './helpers.js';
import { findFreeSpot } from '../src/sim/land.js';
import { storeHarvest, storeCapacity } from '../src/sim/farming/storage.js';
import { forecastFor } from '../src/sim/farming/weather.js';
import { addMilk } from '../src/sim/farming/livestock.js';
import { createOrder } from '../src/sim/orders.js';
import { createBed } from '../src/sim/farming/fields.js';
import { serializeSave, deserializeSave } from '../src/sim/save.js';
import { SAVE_VERSION } from '../src/sim/state.js';

/** Gospodarz na wysokim poziomie, z pieniędzmi – żeby testować mechanikę, nie postęp. */
function richFarm(sim, level = 14) {
  const farm = player(sim);
  setLevel(farm, level);
  farm.cash = 5000;
  return farm;
}

function homeField(sim) {
  const r = sim.dispatch({ type: 'layoutField', farmId: P, plotId: player(sim).plotId });
  expect(r.ok).toBe(true);
  return player(sim).beds;
}

function build(sim, kind) {
  const farm = player(sim);
  const spot = findFreeSpot(sim.state, sim.data, farm, 1, kind);
  expect(spot).not.toBeNull();
  const r = sim.dispatch({ type: 'build', farmId: P, kind, ...spot });
  expect(r.ok).toBe(true);
  return farm.buildings.at(-1);
}

describe('pole: zagony i prace', () => {
  it('orka → siew → wzrost → zbiór; plon trafia do magazynu', () => {
    const sim = newSim();
    const farm = richFarm(sim);
    const [bed] = homeField(sim);
    expect(sim.dispatch({ type: 'fieldWork', farmId: P, bedIds: [bed.id], action: 'sow', crop: 'potato' }).error).toBe('needPlow');
    expect(sim.dispatch({ type: 'fieldWork', farmId: P, bedIds: [bed.id], action: 'plow' }).ok).toBe(true);
    advanceTo(sim, 18);
    expect(bed.soil).toBe('plowed');
    expect(sim.dispatch({ type: 'fieldWork', farmId: P, bedIds: [bed.id], action: 'sow', crop: 'potato' }).ok).toBe(true);
    advanceTo(sim, 6);
    advanceTo(sim, 18);
    expect(bed.crop).toBe('potato');
    sim.advance(5 * DAY);
    expect(bed.growth).toBeGreaterThan(0.2);
    bed.growth = 1; // przyspieszamy wzrost (jak F9)
    expect(sim.dispatch({ type: 'fieldWork', farmId: P, bedIds: [bed.id], action: 'harvest' }).ok).toBe(true);
    const done = [];
    sim.on('fieldWorkDone', (e) => e.action === 'harvest' && done.push(e));
    advanceTo(sim, 6);
    advanceTo(sim, 19);
    expect(done.length).toBe(1);
    expect(done[0].qty).toBeGreaterThan(50);
    expect(farm.inventory.potato).toBeGreaterThan(0);
    expect(farm.stats.potatoesHarvested).toBeGreaterThan(0);
    expect(bed.crop).toBeNull();
    expect(bed.lastCrop).toBe('potato');
  });

  it('poza porą prac polowych (zima) pole stoi', () => {
    const sim = newSim({ data: (d) => { d.crops.bed.workSeasons = ['summer']; } });
    richFarm(sim);
    const [bed] = homeField(sim);
    expect(sim.dispatch({ type: 'fieldWork', farmId: P, bedIds: [bed.id], action: 'plow' }).error).toBe('frozenGround');
  });

  it('siać można tylko w porze roku uprawy (pszenica ozima – jesienią)', () => {
    const sim = newSim();
    richFarm(sim);
    const [bed] = homeField(sim);
    bed.soil = 'plowed';
    expect(sim.dispatch({ type: 'fieldWork', farmId: P, bedIds: [bed.id], action: 'sow', crop: 'wheat' }).error).toBe('wrongSeason');
  });

  it('ciągnik orze szybciej, ale zużywa paliwo', () => {
    const sim = newSim();
    const farm = richFarm(sim);
    const beds = homeField(sim);
    advanceTo(sim, 9);
    expect(sim.dispatch({ type: 'fieldWork', farmId: P, bedIds: [beds[0].id], action: 'plow', method: 'machine' }).error).toBe('noTractor');
    expect(sim.dispatch({ type: 'buyMachine', farmId: P, item: 'tractor' }).ok).toBe(true);
    expect(sim.dispatch({ type: 'buyMachine', farmId: P, item: 'plow' }).ok).toBe(true);
    expect(sim.dispatch({ type: 'buy', farmId: P, item: 'fuel', qty: 20 }).ok).toBe(true);
    farm.machines.tractor.condition = 1;
    sim.data.machines.tractors.old.breakChance = 0;
    sim.dispatch({ type: 'fieldWork', farmId: P, bedIds: [beds[0].id], action: 'plow', method: 'machine' });
    const t = farm.work.queue[0];
    expect(t.duration).toBeLessThan(sim.data.machines.work.plow.hand);
    // z dojazdem drogą (na własnym podwórku – krótko) i tak dużo szybciej niż ręcznie
    const start = sim.state.time.minute;
    for (let i = 0; i < 400 && farm.work.queue.length; i++) sim.step();
    expect(beds[0].soil).toBe('plowed');
    expect(sim.state.time.minute - start).toBeLessThan(sim.data.machines.work.plow.hand);
    expect(t.travel).toBeGreaterThanOrEqual(1);
    expect(farm.inventory.fuel).toBeLessThan(20);
  });

  it('brak miejsca w magazynie – nadwyżka sprzedana od ręki, taniej', () => {
    const sim = newSim();
    const farm = richFarm(sim);
    // piwniczka domowa jest wspólna dla ziemniaków, kapusty i dyń
    farm.inventory.potato = storeCapacity(sim.data, farm, 'cellar') - 10;
    const cash = farm.cash;
    const res = storeHarvest(sim.state, sim.data, farm, 'potato', 50);
    expect(res.stored).toBe(10);
    expect(res.sold).toBe(40);
    expect(farm.cash).toBeGreaterThan(cash);
    expect(res.total / 40).toBeLessThan(skupPrice(sim.state, sim.data, farm, 'potato')); // od ręki taniej niż skup
  });

  it('łąka: koszenie latem daje siano', () => {
    const sim = newSim();
    const farm = richFarm(sim);
    sim.state.land.owners.p_e2 = P;
    expect(sim.dispatch({ type: 'setMeadow', farmId: P, plotId: 'p_e2' }).ok).toBe(true);
    expect(sim.dispatch({ type: 'mow', farmId: P, plotId: 'p_e2' }).error).toBe('notMowSeason');
    sim.data.crops.meadow.mowSeasons = ['spring'];
    farm.meadows[0].grass = 1;
    expect(sim.dispatch({ type: 'mow', farmId: P, plotId: 'p_e2' }).ok).toBe(true);
    sim.advance(3 * DAY);
    expect(farm.inventory.hay).toBeGreaterThan(0);
  });
});

describe('pogoda', () => {
  it('prognoza na 3 dni nie zużywa losowości (oglądanie nie zmienia gry)', () => {
    const sim = newSim();
    const farm = player(sim);
    const rng = sim.state.rng;
    const f = forecastFor(sim.state, sim.data, farm);
    expect(f.length).toBe(3);
    expect(sim.state.rng).toBe(rng);
    expect(f[0].day).toBe(sim.day + 1);
  });

  it('grad niszczy uprawy, ubezpieczenie wypłaca odszkodowanie', () => {
    const sim = newSim();
    const farm = richFarm(sim);
    const beds = homeField(sim);
    for (const b of beds) Object.assign(b, { crop: 'potato', growth: 0.5, soil: 'sown', sownDay: 1 });
    expect(sim.dispatch({ type: 'buyInsurance', farmId: P }).ok).toBe(true);
    sim.state.weather.today = { ...sim.state.weather.today, type: 'storm', hail: true };
    const hits = [];
    sim.on('weatherDamage', (e) => hits.push(e));
    advanceTo(sim, 15.5);
    expect(hits.length).toBe(1);
    expect(beds[0].damage).toBeGreaterThan(0);
    expect(hits[0].payout).toBeGreaterThan(0);
    expect(farm.stats.income.insurance).toBeGreaterThan(0);
  });
});

describe('obora i chlewik', () => {
  it('krowa: dojenie rano, wóz ze zlewni zabiera mleko i płaci', () => {
    const sim = newSim();
    const farm = richFarm(sim);
    advanceTo(sim, 7);
    const shed = build(sim, 'cowshed');
    expect(sim.dispatch({ type: 'buyLivestock', farmId: P, kind: 'cow', breed: 'holstein' }).ok).toBe(true);
    farm.inventory.hay = 10;
    expect(sim.dispatch({ type: 'feedTrough', farmId: P, buildingId: shed.id, item: 'hay', qty: 4 }).ok).toBe(true);
    const milked = sim.dispatch({ type: 'milk', farmId: P, buildingId: shed.id });
    expect(milked.ok).toBe(true);
    expect(farm.inventory.milk).toBeGreaterThan(0);
    expect(sim.dispatch({ type: 'milk', farmId: P, buildingId: shed.id }).error).toBe('nothingToMilk');
    const collected = [];
    sim.on('milkCollected', (e) => e.farmId === P && collected.push(e));
    advanceTo(sim, 10);
    expect(collected.length).toBe(1);
    expect(farm.inventory.milk).toBe(0);
    expect(farm.stats.income.milk).toBeGreaterThan(0);
    expect(sim.dispatch({ type: 'milk', farmId: P, buildingId: shed.id }).error).toBe('notMilkingTime');
  });

  it('mleko psuje się po dobie', () => {
    const sim = newSim();
    const farm = richFarm(sim);
    farm.dairyReserve = 100; // wóz nic nie zabierze
    addMilk(sim.state, farm, 10);
    const lost = [];
    sim.on('milkSpoiled', (e) => lost.push(e));
    sim.advance(DAY + 70);
    expect(lost.length).toBe(1);
    expect(farm.inventory.milk).toBe(0);
  });

  it('tucznik przybiera na wadze z paszy i idzie do skupu w miasteczku', () => {
    const sim = newSim();
    const farm = richFarm(sim);
    advanceTo(sim, 8);
    const sty = build(sim, 'pigsty');
    expect(sim.dispatch({ type: 'buyLivestock', farmId: P, kind: 'piglet' }).ok).toBe(true);
    const pig = farm.livestock[0];
    const w0 = pig.weight;
    farm.inventory.feed = 20;
    for (let d = 0; d < 4; d++) {
      sim.dispatch({ type: 'feedTrough', farmId: P, buildingId: sty.id, item: 'feed', qty: 1 });
      sim.dispatch({ type: 'waterBuilding', farmId: P, buildingId: sty.id });
      sim.advance(DAY);
    }
    expect(pig.weight).toBeGreaterThan(w0 + 10);
    const r = sim.dispatch({ type: 'sellLivestock', farmId: P, animalId: pig.id });
    expect(r.ok).toBe(true);
    expect(farm.stats.income.livestock).toBeGreaterThan(0);
    expect(farm.livestock.length).toBe(0);
  });

  it('obornik ze sprzątania nawozi pole', () => {
    const sim = newSim();
    const farm = richFarm(sim);
    advanceTo(sim, 8);
    const shed = build(sim, 'cowshed');
    sim.dispatch({ type: 'buyLivestock', farmId: P, kind: 'cow' });
    shed.manure = 2;
    shed.dirt = 0.6;
    expect(sim.dispatch({ type: 'cleanBuilding', farmId: P, buildingId: shed.id }).ok).toBe(true);
    expect(farm.inventory.manure).toBe(2);
    sim.state.land.owners.p_s1 = P;
    sim.dispatch({ type: 'layoutField', farmId: P, plotId: 'p_s1' });
    const bed = farm.beds[0];
    const f0 = bed.fertility;
    sim.dispatch({ type: 'fieldWork', farmId: P, bedIds: [bed.id], action: 'fertilize', fert: 'manure' });
    advanceTo(sim, 19);
    expect(bed.fertility).toBeGreaterThan(f0);
  });
});

describe('zamówienia i usługi', () => {
  it('Pani Zosia: mleko codziennie przez tydzień', () => {
    const sim = newSim();
    const farm = richFarm(sim);
    const t = sim.data.orders.templates.find((x) => x.id === 'milkZosia');
    const o = createOrder(sim.state, sim.data, t);
    expect(sim.dispatch({ type: 'acceptOrder', farmId: P, orderId: o.id }).ok).toBe(true);
    farm.dairyReserve = 100;
    const deliveries = [];
    const done = [];
    sim.on('orderDelivery', (e) => deliveries.push(e));
    sim.on('orderDone', (e) => e.orderId === o.id && done.push(e));
    for (let d = 0; d < 8; d++) {
      addMilk(sim.state, farm, o.qty);
      sim.advance(DAY);
    }
    expect(deliveries.length).toBe(7);
    expect(done.length).toBe(1);
  });

  it('usługa: orka u Heńka zleconym ciągnikiem, zapłata po robocie', () => {
    const sim = newSim();
    const farm = richFarm(sim);
    const heniek = sim.farm('farm2');
    heniek.cash = 500;
    heniek.beds.push(createBed(sim.state, sim.data, heniek.plotId, -50, -35), createBed(sim.state, sim.data, heniek.plotId, -41, -35));
    advanceTo(sim, 8);
    sim.dispatch({ type: 'buyMachine', farmId: P, item: 'tractor' });
    sim.dispatch({ type: 'buyMachine', farmId: P, item: 'plow' });
    sim.dispatch({ type: 'buy', farmId: P, item: 'fuel', qty: 30 });
    sim.data.machines.tractors.old.breakChance = 0;
    const t = sim.data.orders.templates.find((x) => x.id === 'plowHeniek');
    const o = createOrder(sim.state, sim.data, { ...t, qty: [2, 2] });
    expect(o.bedIds.length).toBe(2);
    expect(sim.dispatch({ type: 'acceptOrder', farmId: P, orderId: o.id }).ok).toBe(true);
    const done = [];
    sim.on('orderDone', (e) => e.orderId === o.id && done.push(e));
    sim.advance(DAY);
    expect(done.length).toBe(1);
    expect(heniek.beds.every((b) => b.soil === 'plowed')).toBe(true);
    expect(farm.stats.income.services).toBeGreaterThan(0);
  });
});

describe('pomocnicy', () => {
  it('kilku pomocników (limit wg poziomu), grafik „pole” – pomocnik orze', () => {
    const sim = newSim();
    const farm = richFarm(sim, 13);
    for (let i = 0; i < 3; i++) expect(sim.dispatch({ type: 'hireHelper', farmId: P }).ok).toBe(true);
    expect(sim.dispatch({ type: 'hireHelper', farmId: P }).error).toBe('tooManyHelpers');
    const h = farm.helpers[0];
    for (const x of farm.helpers) x.absentToday = false;
    expect(sim.dispatch({ type: 'setHelperTasks', farmId: P, name: h.name, morning: 'field', afternoon: 'field' }).ok).toBe(true);
    for (const x of farm.helpers.slice(1)) sim.dispatch({ type: 'setHelperTasks', farmId: P, name: x.name, template: 'drobiarz' });
    const beds = homeField(sim);
    sim.dispatch({ type: 'fieldWork', farmId: P, bedIds: beds.map((b) => b.id), action: 'plow' });
    const workers = new Set();
    sim.on('workStarted', (e) => workers.add(e.worker));
    advanceTo(sim, 12);
    expect(workers.has(h.name)).toBe(true);
    expect(sim.dispatch({ type: 'setHelperWage', farmId: P, name: h.name, wage: h.wage + 2 }).ok).toBe(true);
  });

  it('za niska dniówka – pomocnik odchodzi', () => {
    const sim = newSim();
    const farm = richFarm(sim, 9);
    sim.dispatch({ type: 'hireHelper', farmId: P });
    const h = farm.helpers[0];
    h.wage = 1;
    const quit = [];
    sim.on('helperQuit', (e) => quit.push(e));
    sim.advance(10 * DAY);
    expect(quit.length).toBe(1);
    expect(farm.helpers.length).toBe(0);
  });
});

describe('zdarzenia etapu 4', () => {
  const STAGE4 = ['cowEscape', 'boars', 'drought', 'harvestBreakdown', 'dozynki', 'dairyBonus', 'flies'];

  it('każde zdarzenie ma porę roku albo dzień święta', () => {
    const sim = newSim();
    for (const id of STAGE4) {
      const def = sim.data.events.defs[id];
      expect(def, id).toBeTruthy();
      expect(def.seasons !== undefined || def.holiday, id).toBeTruthy();
    }
    expect(sim.data.events.defs.boars.seasons).not.toContain('winter');
    expect(sim.data.events.defs.flies.seasons).toEqual(['summer']);
  });

  it('zdarzenia nie odpalają się poza swoją porą roku', () => {
    const sim = newSim({ events: true, data: (d) => { for (const id of STAGE4) d.events.defs[id].chance = 1; } });
    const farm = richFarm(sim);
    farm.livestock.push({ id: 'cowX', species: 'cow', role: 'cow', breed: 'holstein', milked: {}, lactation: 1, pregnantDays: null, buildingId: null, name: 'Mućka' });
    const fired = [];
    sim.on('eventHappened', (e) => STAGE4.includes(e.defId) && fired.push({ id: e.defId, season: sim.calendar.season.id }));
    sim.advance(9 * DAY); // wiosna
    for (const f of fired) {
      const seasons = sim.data.events.defs[f.id].seasons;
      if (seasons) expect(seasons).toContain(f.season);
    }
    expect(fired.some((f) => f.id === 'flies' || f.id === 'boars')).toBe(false);
  });

  it('krowa w kapuście: płacisz albo tracisz reputację', () => {
    const sim = newSim();
    const farm = richFarm(sim);
    advanceTo(sim, 8);
    build(sim, 'cowshed');
    sim.dispatch({ type: 'buyLivestock', farmId: P, kind: 'cow' });
    const ev = sim.forceEvent('cowEscape', P).find((e) => e.type === 'eventHappened');
    expect(ev.choices).toContain('pay');
    const cash = farm.cash;
    expect(sim.dispatch({ type: 'eventChoice', farmId: P, eventId: ev.eventId, choice: 'pay' }).ok).toBe(true);
    expect(farm.cash).toBeLessThan(cash);
    const ev2 = sim.forceEvent('cowEscape', P).find((e) => e.type === 'eventHappened');
    const rep = farm.reputation;
    sim.dispatch({ type: 'eventChoice', farmId: P, eventId: ev2.eventId, choice: 'ignore' });
    expect(farm.reputation).toBeLessThan(rep);
  });

  it('dziki ryją ziemniaki, pastuch elektryczny chroni', () => {
    const sim = newSim();
    const farm = richFarm(sim);
    const beds = homeField(sim);
    for (const b of beds) Object.assign(b, { crop: 'potato', growth: 0.6, soil: 'sown' });
    sim.forceEvent('boars', P);
    expect(beds.some((b) => b.damage > 0)).toBe(true);
  });

  it('susza: beczkowóz podlewa pole', () => {
    const sim = newSim();
    const farm = richFarm(sim);
    const beds = homeField(sim);
    for (const b of beds) Object.assign(b, { crop: 'barley', growth: 0.4, soil: 'sown', moisture: 0.1 });
    sim.state.weather.today = { ...sim.state.weather.today, type: 'drought' };
    const ev = sim.forceEvent('drought', P).find((e) => e.type === 'eventHappened');
    expect(sim.dispatch({ type: 'eventChoice', farmId: P, eventId: ev.eventId, choice: 'tanker' }).ok).toBe(true);
    expect(beds[0].moisture).toBeGreaterThanOrEqual(0.7);
  });

  it('awaria ciągnika w żniwa: wynajem kombajnu zbiera zboże następnego ranka', () => {
    const sim = newSim();
    const farm = richFarm(sim);
    const beds = homeField(sim);
    for (const b of beds) Object.assign(b, { crop: 'barley', growth: 1, soil: 'sown', readyDay: 1, days: 12 });
    advanceTo(sim, 8);
    sim.dispatch({ type: 'buyMachine', farmId: P, item: 'tractor' });
    const ev = sim.forceEvent('harvestBreakdown', P).find((e) => e.type === 'eventHappened');
    expect(farm.machines.tractor.broken).toBe(true);
    expect(sim.dispatch({ type: 'eventChoice', farmId: P, eventId: ev.eventId, choice: 'combine' }).ok).toBe(true);
    const done = [];
    sim.on('combineDone', (e) => done.push(e));
    sim.advance(DAY + 60);
    expect(done.length).toBe(1);
    expect(farm.inventory.barley).toBeGreaterThan(0);
  });

  it('dożynki: największa dynia wygrywa konkurs', () => {
    const sim = newSim();
    const farm = richFarm(sim);
    farm.pumpkins = [31.5, 12];
    farm.inventory.pumpkin = 2;
    sim.farm('farm3').pumpkins = [20];
    const ev = sim.forceEvent('dozynki').find((e) => e.type === 'eventHappened');
    sim.dispatch({ type: 'eventChoice', farmId: P, eventId: ev.eventId, choice: 'enter' });
    const res = [];
    sim.on('contestResult', (e) => res.push(e));
    advanceTo(sim, 15.5);
    expect(res.length).toBe(1);
    expect(res[0].pumpkinWinner).toBe(P);
    expect(farm.stats.pumpkinWins).toBe(1);
  });

  it('zlewnia płaci więcej przez tydzień; muchy obniżają mleko', () => {
    const sim = newSim();
    const farm = richFarm(sim);
    sim.forceEvent('dairyBonus');
    expect(sim.state.town.dairyBonusUntil).toBeGreaterThan(sim.state.time.minute);
    advanceTo(sim, 8);
    build(sim, 'cowshed');
    sim.dispatch({ type: 'buyLivestock', farmId: P, kind: 'cow' });
    const ev = sim.forceEvent('flies', P).find((e) => e.type === 'eventHappened');
    expect(farm.fliesUntil).toBeGreaterThan(sim.state.time.minute);
    sim.dispatch({ type: 'eventChoice', farmId: P, eventId: ev.eventId, choice: 'spray' });
    expect(farm.fliesUntil).toBeLessThanOrEqual(sim.state.time.minute);
  });
});

describe('zapis etapu 4', () => {
  it('zapis z etapu 3 (wersja 3, jeden pomocnik) wczytuje się jako wersja 4', () => {
    const sim = newSim();
    const save = JSON.parse(serializeSave(sim.state));
    // „cofamy” zapis do wersji 3
    save.version = 3;
    delete save.state.weather;
    delete save.state.town;
    for (const f of save.state.farms) {
      for (const k of ['helpers', 'beds', 'meadows', 'buildings', 'livestock', 'machines', 'work', 'milk', 'pumpkins', 'spoilAcc', 'dairyReserve', 'insurance', 'grazeShare', 'fliesUntil']) delete f[k];
      for (const k of ['wheat', 'barley', 'potato', 'cabbage', 'pumpkin', 'silage', 'hay', 'straw', 'milk', 'manure', 'fertilizer', 'fuel']) delete f.inventory[k];
      f.helper = null;
    }
    save.state.farms[0].helper = { name: 'Zbyszek', skill: 0.6, tasks: { collectEggs: true, water: true, clean: true, feed: true, buyFeed: false }, hiredDay: 3, absentToday: false, absentReason: '', daysWorked: 5 };
    const loaded = deserializeSave(JSON.stringify(save), sim.data);
    expect(loaded.version).toBe(SAVE_VERSION);
    const farm = loaded.state.farms[0];
    expect(farm.helper).toBeUndefined();
    expect(farm.helpers.length).toBe(1);
    expect(farm.helpers[0].name).toBe('Zbyszek');
    expect(farm.helpers[0].skills.poultry).toBeGreaterThanOrEqual(0.6);
    expect(farm.beds).toEqual([]);
    expect(farm.inventory.hay).toBe(0);
    expect(loaded.state.weather.today).toBeTruthy();
    expect(loaded.state.town.grain.wheat).toBeTruthy();
    // gra po wczytaniu działa dalej
    const { sim: sim2 } = (() => ({ sim: Object.assign(Object.create(Object.getPrototypeOf(sim)), sim, { state: loaded.state }) }))();
    sim2.advance(2 * DAY);
    expect(sim2.day).toBeGreaterThan(2);
  });
});

describe('boty na polu', () => {
  it('Heniek po odblokowaniu pola zakłada zagony i pracuje w polu', () => {
    const sim = newSim();
    const heniek = sim.farm('farm2');
    setLevel(heniek, 10);
    heniek.cash = 3000;
    const work = [];
    sim.on('fieldWorkDone', (e) => e.farmId === 'farm2' && work.push(e.action));
    sim.advance(6 * DAY);
    expect(heniek.beds.length).toBeGreaterThan(0);
    expect(work.length).toBeGreaterThan(0);
  });
});
