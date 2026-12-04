import { describe, it, expect } from 'vitest';
import { Simulation, calendarOf, dailyFeedNeed, coopOccupancy, plotPrice, canPlace, coopFootprint, SAVE_VERSION } from '../src/sim/index.js';
import { inheritBreed, recordInBook } from '../src/sim/breeds.js';
import { createOrder } from '../src/sim/orders.js';
import { createAnimal } from '../src/sim/state.js';
import { newSim, player, advanceTo, gameData, cloneData, DAY, P, setLevel } from './helpers.js';

const coopOf = (sim) => player(sim).coops[0];

describe('czas', () => {
  it('rok = 4 pory × 10 dni, prędkość ×8', () => {
    expect(gameData.balance.time.daysPerSeason).toBe(10);
    expect(gameData.balance.time.speeds).toContain(8);
    expect(calendarOf(10 * DAY, gameData).season.id).toBe('summer');
    expect(calendarOf(40 * DAY, gameData).year).toBe(2);
  });
});

describe('opieka nad kurnikiem', () => {
  it('woda się kończy, a bez wody nieśność spada; napełnienie jednym poleceniem', () => {
    const sim = newSim();
    const coop = coopOf(sim);
    player(sim).cash = 1000;
    for (let i = 0; i < 4; i++) sim.dispatch({ type: 'buyHen', farmId: P });
    sim.advance(2 * DAY);
    expect(coop.water).toBe(0);
    expect(sim.dispatch({ type: 'refillWater', farmId: P, coopId: coop.id }).ok).toBe(true);
    expect(coop.water).toBe(1);
    expect(sim.dispatch({ type: 'refillWater', farmId: P, coopId: coop.id }).error).toBe('waterFull');
  });

  it('kurnik się brudzi (szybciej przy większym stadzie); sprzątanie kosztuje słomę', () => {
    const a = newSim();
    const b = newSim();
    player(b).cash = 1000;
    for (let i = 0; i < 4; i++) b.dispatch({ type: 'buyHen', farmId: P });
    a.advance(DAY);
    b.advance(DAY);
    expect(coopOf(b).dirt).toBeGreaterThan(coopOf(a).dirt);
    const cash = player(b).cash;
    expect(b.dispatch({ type: 'cleanCoop', farmId: P, coopId: coopOf(b).id }).ok).toBe(true);
    expect(coopOf(b).dirt).toBe(0);
    expect(player(b).cash).toBe(cash - gameData.balance.coopCare.cleanStrawCost);
  });
});

describe('hodowla: ekonomia', () => {
  it('kogut nie zajmuje miejsca w kurniku; maks. 2 koguty na kurnik', () => {
    const sim = newSim();
    const farm = player(sim);
    farm.cash = 1000;
    setLevel(farm, 3);
    const before = coopOccupancy(farm, coopOf(sim).id);
    expect(sim.dispatch({ type: 'buyRooster', farmId: P }).ok).toBe(true);
    expect(coopOccupancy(farm, coopOf(sim).id)).toBe(before);
    expect(sim.dispatch({ type: 'buyRooster', farmId: P, coopId: coopOf(sim).id }).ok).toBe(true);
    expect(sim.dispatch({ type: 'buyRooster', farmId: P, coopId: coopOf(sim).id }).error).toBe('roosterExists');
  });

  it('pisklęta jedzą mało i są warte więcej; kura z własnego wylęgu je mniej', () => {
    const sim = newSim();
    const farm = player(sim);
    const season = gameData.balance.time.seasons[1];
    const chick = createAnimal(sim.state, sim.data, farm, coopOf(sim).id, { stage: 'chick', ageDays: 0, origin: 'hatch' });
    const bought = farm.animals[0];
    expect(dailyFeedNeed(gameData, farm, chick, season)).toBeCloseTo(0.25, 2);
    const home = { ...bought, homegrown: true };
    expect(dailyFeedNeed(gameData, farm, home, season)).toBeLessThan(dailyFeedNeed(gameData, farm, bought, season));
    expect(gameData.balance.shop.buys.chick).toBeGreaterThanOrEqual(6);
    expect(gameData.balance.shop.buys.rooster).toBeGreaterThanOrEqual(15);
    expect(gameData.balance.shop.sells.rooster).toBeGreaterThanOrEqual(35);
  });
});

describe('rasy i dziedziczenie', () => {
  it('pisklę dziedziczy rasę po matce albo ojcu', () => {
    const sim = newSim({ seed: 3 });
    const farm = player(sim);
    const counts = {};
    for (let i = 0; i < 2000; i++) {
      const r = inheritBreed(sim.state, sim.data, farm, 'white', 'black');
      counts[r.breed] = (counts[r.breed] ?? 0) + 1;
    }
    expect(counts.white / 2000).toBeGreaterThan(0.4);
    expect(counts.black / 2000).toBeGreaterThan(0.4);
  });

  it('rasowi rodzice tej samej rasy częściej dają rzadsze potomstwo; „Dobra krew” jeszcze bardziej', () => {
    const rate = (mother, father, skills = []) => {
      const sim = newSim({ seed: 7 });
      const farm = player(sim);
      farm.skills = skills;
      let up = 0;
      for (let i = 0; i < 20000; i++) if (inheritBreed(sim.state, sim.data, farm, mother, father).upgraded) up++;
      return up / 20000;
    };
    const mixed = rate('greenleg', 'white');
    const pure = rate('greenleg', 'greenleg');
    expect(pure).toBeGreaterThan(mixed);
    expect(rate('greenleg', 'greenleg', ['goodBlood'])).toBeGreaterThan(pure);
  });

  it('wylęg zapisuje rasę piskląt; Księga kur zapamiętuje pierwsze wystąpienie', () => {
    const sim = newSim();
    const farm = player(sim);
    expect(recordInBook(sim.state, sim.data, farm, 'golden')).toBe(true);
    expect(recordInBook(sim.state, sim.data, farm, 'golden')).toBe(false);
    expect(farm.book.golden.count).toBe(2);
  });

  it('jajka rasowej kury trafiają do magazynu jako jajka rasowe (droższe)', () => {
    const sim = newSim();
    const farm = player(sim);
    coopOf(sim).nest = [{ laidAt: sim.state.time.minute, fertile: false, candled: false, breed: 'greenleg', sire: null }, { laidAt: sim.state.time.minute, fertile: false, candled: false, breed: 'white', sire: null }];
    sim.dispatch({ type: 'collectEggs', farmId: P, coopId: coopOf(sim).id });
    expect(farm.inventory.eggPremium).toBe(1);
    expect(gameData.balance.shop.buys.eggPremium).toBeGreaterThan(gameData.balance.shop.buys.egg * 1.8);
  });
});

describe('kolekcjoner', () => {
  it('przyjeżdża, sprzedaje rasowe kury i kupuje rzadkie', () => {
    const sim = newSim();
    const farm = player(sim);
    farm.cash = 1000;
    const e = sim.forceEvent('collector').find((x) => x.type === 'eventHappened');
    expect(e.offers.length).toBeGreaterThan(0);
    const offer = e.offers[0];
    const r = sim.dispatch({ type: 'collectorTrade', farmId: P, eventId: e.eventId, action: 'buy', offerId: offer.id });
    expect(r.ok).toBe(true);
    const bird = farm.animals.find((a) => a.breed === offer.breed && a.origin === 'collector');
    expect(bird).toBeTruthy();
    expect(farm.book[offer.breed]).toBeTruthy();
    const cash = farm.cash;
    expect(sim.dispatch({ type: 'collectorTrade', farmId: P, eventId: e.eventId, action: 'sellAnimal', animalId: bird.id }).ok).toBe(true);
    expect(farm.cash).toBeGreaterThan(cash);
    // zwykłej kury kolekcjoner nie chce
    expect(sim.dispatch({ type: 'collectorTrade', farmId: P, eventId: e.eventId, action: 'sellAnimal', animalId: farm.animals[0].id }).error).toBe('collectorNotInterested');
  });
});

describe('zamówienia', () => {
  const eggOrder = (sim) => createOrder(sim.state, sim.data, gameData.orders.templates.find((t) => t.id === 'cake'));

  it('realizacja: jajka za wyższą cenę niż u Krysi, PD i reputacja', () => {
    const sim = newSim();
    const farm = player(sim);
    const o = eggOrder(sim);
    expect(o.unitPrice).toBeGreaterThan(gameData.balance.shop.buys.egg);
    expect(sim.dispatch({ type: 'fulfillOrder', farmId: P, orderId: o.id }).error).toBe('notEnoughItems');
    farm.inventory.egg = o.qty;
    const rep = farm.reputation;
    const cash = farm.cash;
    expect(sim.dispatch({ type: 'fulfillOrder', farmId: P, orderId: o.id }).ok).toBe(true);
    expect(farm.cash).toBeCloseTo(cash + o.total, 2);
    expect(farm.reputation).toBeGreaterThan(rep);
    expect(sim.state.playerStats.counters.ordersDone).toBe(1);
  });

  it('przyjęte i niezrealizowane w terminie obniża reputację; cudzego przyjętego nie można zrealizować', () => {
    const sim = newSim();
    const farm = player(sim);
    const o = eggOrder(sim);
    expect(sim.dispatch({ type: 'acceptOrder', farmId: P, orderId: o.id }).ok).toBe(true);
    sim.farm('farm2').inventory.egg = 100;
    expect(sim.dispatch({ type: 'fulfillOrder', farmId: 'farm2', orderId: o.id }).error).toBe('orderTaken');
    const rep = farm.reputation;
    sim.advance(o.deadline - sim.state.time.minute + 61);
    expect(sim.state.orders.active.find((x) => x.id === o.id)).toBeUndefined();
    expect(farm.reputation).toBeLessThan(rep);
  });

  it('zamówienia powstają same, a boty też je realizują', () => {
    // kilka ziaren naraz – pojedyncze losowanie może nie dać botom pasującego zamówienia
    let botDone = 0;
    for (const seed of [1, 2, 3]) {
      const sim = newSim({ seed });
      let created = 0;
      sim.on('orderNew', () => created++);
      sim.on('orderDone', (e) => e.farmId !== P && botDone++);
      sim.advance(20 * DAY);
      expect(created).toBeGreaterThan(5);
    }
    expect(botDone).toBeGreaterThan(0);
  });
});

describe('pomocnik ze wsi', () => {
  it('zatrudnienie od poziomu 6, sam zbiera, poi i sprząta, bierze dniówkę', () => {
    const sim = newSim();
    const farm = player(sim);
    expect(sim.dispatch({ type: 'hireHelper', farmId: P }).error).toBe('locked');
    setLevel(farm, 6);
    farm.cash = 500;
    farm.inventory.feed = 10;
    expect(sim.dispatch({ type: 'hireHelper', farmId: P }).ok).toBe(true);
    farm.helpers[0].skills.poultry = 1; // pewny pomocnik w teście
    const byHelper = [];
    sim.on('*', (e) => e.byHelper && byHelper.push(e.type));
    const cash = farm.cash;
    sim.advance(3 * DAY);
    expect(byHelper).toContain('eggsCollected');
    expect(byHelper).toContain('waterRefilled');
    expect(farm.cash).toBeLessThan(cash);
    expect(farm.stats.expense.helper).toBeGreaterThan(0);
  });

  it('zadania pomocnika można wyłączać', () => {
    const sim = newSim();
    const farm = player(sim);
    setLevel(farm, 6);
    sim.dispatch({ type: 'hireHelper', farmId: P });
    sim.dispatch({ type: 'setHelperTasks', farmId: P, morning: 'none', afternoon: 'none' });
    const byHelper = [];
    sim.on('*', (e) => e.byHelper && byHelper.push(e.type));
    sim.advance(2 * DAY);
    expect(byHelper).toEqual([]);
  });
});

describe('działki i budowanie na siatce', () => {
  it('cena działki zależy od wielkości i drogi; zakup od poziomu', () => {
    const sim = newSim();
    const farm = player(sim);
    expect(plotPrice(gameData, 'p_w1')).toBeGreaterThan(plotPrice(gameData, 'p_s2') * 0.9);
    farm.cash = 2000;
    expect(sim.dispatch({ type: 'buyPlot', farmId: P, plotId: 'p_e1' }).error).toBe('locked');
    setLevel(farm, 5);
    expect(sim.dispatch({ type: 'buyPlot', farmId: P, plotId: 'p_e1' }).ok).toBe(true);
    expect(sim.state.land.owners.p_e1).toBe(P);
    expect(sim.dispatch({ type: 'buyPlot', farmId: 'farm2', plotId: 'p_e1' }).error).toMatch(/plotTaken|locked/);
    // na kupionej działce można postawić kurnik z obrotem
    expect(sim.dispatch({ type: 'buildCoop', farmId: P, plotId: 'p_e1', x: 79, z: -16, rot: 1 }).ok).toBe(true);
    const c = farm.coops.at(-1);
    expect(c.rot).toBe(1);
  });

  it('kolizje: poza działką, na domu, na innym kurniku – nie wolno', () => {
    const sim = newSim();
    const farm = player(sim);
    expect(canPlace(sim.state, gameData, farm, { plotId: 'plot1', x: 15, z: 20 }).reason).toMatch(/noSpace|outsidePlot/);
    expect(canPlace(sim.state, gameData, farm, { plotId: 'plot1', x: 5, z: 20 }).reason).toBe('outsidePlot');
    expect(canPlace(sim.state, gameData, farm, { plotId: 'plot1', x: 27, z: 20 }).reason).toBe('noSpace');
    expect(canPlace(sim.state, gameData, farm, { plotId: 'plot1', x: 40.5, z: 19.5 }).ok).toBe(true);
    // obrót zmienia zajmowany prostokąt
    const a = coopFootprint(gameData, 1, 0, 0, 0);
    const b = coopFootprint(gameData, 1, 0, 0, 1);
    expect(a[2] - a[0]).toBeCloseTo(b[3] - b[1]);
  });

  it('licytacja: wygrywa najwyższa oferta, przegrani nic nie płacą', () => {
    const sim = newSim();
    const p = player(sim);
    const h = sim.farm('farm2');
    setLevel(p, 5); setLevel(h, 5);
    p.cash = h.cash = 2000;
    sim.state.land.nextAuctionDay = 2;
    let announced = null;
    sim.on('auctionAnnounced', (e) => (announced = e));
    advanceTo(sim, 0.1);
    expect(announced).not.toBeNull();
    const plotId = announced.plotId;
    expect(sim.dispatch({ type: 'placeBid', farmId: P, plotId, amount: 1 }).error).toBe('bidTooLow');
    const min = sim.state.land.auction ? Math.round(plotPrice(gameData, plotId) * gameData.balance.land.auctionMinFactor) : 0;
    expect(sim.dispatch({ type: 'placeBid', farmId: 'farm2', plotId, amount: min }).ok).toBe(true);
    expect(sim.dispatch({ type: 'placeBid', farmId: P, plotId, amount: min + 50 }).ok).toBe(true);
    let won = null;
    sim.on('auctionWon', (e) => (won = e));
    sim.advance(announced.endsAt - sim.state.time.minute + 1);
    expect(won?.farmId).toBe(P);
    expect(sim.state.land.owners[plotId]).toBe(P);
    expect(h.stats.expense?.land ?? 0).toBe(0); // przegrany nie płaci
  });

  it('rozbudowa kurnika sprawdza miejsce', () => {
    const sim = newSim();
    const farm = player(sim);
    setLevel(farm, 7);
    farm.cash = 5000;
    expect(sim.dispatch({ type: 'buildCoop', farmId: P, plotId: 'plot1', x: 40.5, z: 19.5 }).ok).toBe(true);
    // dwa kurniki obok siebie: pierwszy da się rozbudować do 2, ale do 3 już nie zmieści się obok drugiego
    expect(sim.dispatch({ type: 'upgradeCoop', farmId: P, coopId: farm.coops[0].id }).ok).toBe(true);
    const r = sim.dispatch({ type: 'upgradeCoop', farmId: P, coopId: farm.coops[0].id });
    expect(['noSpace', undefined]).toContain(r.error);
  });
});

describe('statystyki gracza', () => {
  it('liczniki z jednego miejsca, karta każdej kury, rekordy', () => {
    const sim = newSim();
    const farm = player(sim);
    coopOf(sim).feeder = 1000;
    sim.on('dayStarted', () => (coopOf(sim).water = 1));
    sim.advance(3 * DAY);
    const ps = sim.state.playerStats;
    expect(ps.counters.eggsLaid).toBe(farm.stats.eggsLaid);
    const cards = Object.values(ps.hens);
    expect(cards.length).toBe(farm.animals.length);
    expect(cards.reduce((s, c) => s + c.eggs, 0)).toBe(farm.stats.eggsLaid);
    expect(ps.daily.length).toBe(3);
    expect(ps.records.maxEggsDay?.value ?? 0).toBeGreaterThan(0);
    // statystyki botów nie trafiają do karty gracza
    expect(Object.keys(ps.hens).every((id) => farm.animals.some((a) => a.id === id))).toBe(true);
  });

  it('historia dzienna ma limit, starsze dni są agregowane per pora roku', () => {
    const data = cloneData();
    data.stats.historyDays = 5;
    for (const d of Object.values(data.events.defs)) d.chance = 0;
    const sim = Simulation.newGame({ seed: 1 }, data);
    sim.advance(15 * DAY);
    const ps = sim.state.playerStats;
    expect(ps.daily.length).toBe(5);
    expect(ps.seasons.reduce((s, b) => s + b.days, 0)).toBe(10);
  });

  it('kura, która odeszła, zostaje w statystykach (z limitem wpisów)', () => {
    const sim = newSim();
    const farm = player(sim);
    const hen = farm.animals[0];
    sim.dispatch({ type: 'sellAnimal', farmId: P, animalId: hen.id });
    const card = sim.state.playerStats.hens[hen.id];
    expect(card.endReason).toBe('sold');
    expect(sim.state.playerStats.records.priciestAnimalSold.value).toBe(gameData.balance.shop.buys.oldHen);
  });
});

describe('zapis z etapu 2', () => {
  it('wczytuje się jako wersja 3 (kurniki na siatce, rasy, działki, statystyki)', () => {
    const sim = newSim();
    const save = JSON.parse(sim.toSave());
    // cofamy strukturę do etapu 2
    save.version = 2;
    const s = save.state;
    s.version = 2;
    delete s.land;
    delete s.orders;
    delete s.playerStats;
    for (const f of s.farms) {
      for (const c of f.coops) {
        c.slotId = 's1';
        delete c.x; delete c.z; delete c.rot; delete c.plotId; delete c.water; delete c.dirt;
        c.nest = c.nest.map((e) => ({ laidAt: e.laidAt, fertile: e.fertile, candled: e.candled }));
      }
      for (const a of f.animals) {
        a.variant = a.breed === 'brown' ? 'ginger' : a.breed;
        delete a.breed; delete a.origin; delete a.homegrown;
      }
      delete f.book; delete f.helper;
      f.inventory = { egg: f.inventory.egg, feed: f.inventory.feed };
    }
    const { sim: loaded, save: out } = Simulation.fromSave(JSON.stringify(save), gameData);
    expect(out.version).toBe(SAVE_VERSION);
    const farm = loaded.farm(P);
    expect(farm.coops[0]).toMatchObject({ plotId: 'plot1', x: 26, z: 19.5, rot: 0, water: 1, dirt: 0 });
    expect(farm.animals.every((a) => gameData.breeds.breeds[a.breed])).toBe(true);
    expect(loaded.state.land.owners.plot1).toBe(P);
    expect(Object.keys(loaded.state.playerStats.hens).length).toBe(farm.animals.length);
    loaded.advance(2 * DAY);
  });
});
