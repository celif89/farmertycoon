import { describe, it, expect } from 'vitest';
import { Simulation, getPrice, gameData } from '../src/sim/index.js';
import { cloneData } from '../src/sim/data.js';

const newSim = (seed = 1, data = gameData) => Simulation.newGame({ seed }, data);

describe('getPrice', () => {
  it('bierze ceny z danych JSON', () => {
    const sim = newSim();
    expect(getPrice(sim.state, gameData, 'kokoszkowo', 'egg')).toBe(gameData.items.egg.basePrice);
    expect(getPrice(sim.state, gameData, 'kokoszkowo', 'feed')).toBe(gameData.items.feed.basePrice);
    expect(getPrice(sim.state, gameData, 'kokoszkowo', 'hen')).toBe(gameData.animals.hen.price);
  });

  it('rzuca błąd dla nieznanej wsi lub towaru', () => {
    const sim = newSim();
    expect(() => getPrice(sim.state, gameData, 'atlantyda', 'egg')).toThrow();
    expect(() => getPrice(sim.state, gameData, 'kokoszkowo', 'złoto')).toThrow();
  });
});

describe('sprzedaż i zakup', () => {
  it('sprzedaż jajek dodaje gotówkę i zabiera jajka', () => {
    const sim = newSim();
    sim.state.player.inventory.egg = 10;
    const cash = sim.state.player.cash;
    const r = sim.dispatch({ type: 'sell', item: 'egg', qty: 10 });
    expect(r.ok).toBe(true);
    expect(sim.state.player.inventory.egg).toBe(0);
    expect(sim.state.player.cash).toBe(cash + 10 * gameData.items.egg.basePrice);
  });

  it('nie da się sprzedać więcej jajek niż mamy', () => {
    const sim = newSim();
    sim.state.player.inventory.egg = 2;
    const r = sim.dispatch({ type: 'sell', item: 'egg', qty: 3 });
    expect(r).toMatchObject({ ok: false, error: 'notEnoughItems' });
    expect(sim.state.player.inventory.egg).toBe(2);
  });

  it('odrzuca dziwne ilości i towary, których sklep nie skupuje', () => {
    const sim = newSim();
    sim.state.player.inventory.egg = 5;
    expect(sim.dispatch({ type: 'sell', item: 'egg', qty: -1 }).error).toBe('badQty');
    expect(sim.dispatch({ type: 'sell', item: 'egg', qty: 1.5 }).error).toBe('badQty');
    expect(sim.dispatch({ type: 'sell', item: 'feed', qty: 1 }).error).toBe('cannotSell');
  });

  it('zakup paszy kosztuje i dodaje worki', () => {
    const sim = newSim();
    const cash = sim.state.player.cash;
    const feed = sim.state.player.inventory.feed;
    expect(sim.dispatch({ type: 'buy', item: 'feed', qty: 2 }).ok).toBe(true);
    expect(sim.state.player.inventory.feed).toBe(feed + 2);
    expect(sim.state.player.cash).toBe(cash - 2 * gameData.items.feed.basePrice);
  });

  it('nie da się kupić bez pieniędzy', () => {
    const sim = newSim();
    sim.state.player.cash = 3;
    expect(sim.dispatch({ type: 'buy', item: 'feed', qty: 1 }).error).toBe('notEnoughCash');
    expect(sim.dispatch({ type: 'buyHen' }).error).toBe('notEnoughCash');
    expect(sim.state.player.cash).toBe(3);
  });

  it('zakup kury respektuje pojemność kurnika', () => {
    const sim = newSim();
    sim.state.player.cash = 10000;
    const cap = gameData.buildings.coopSmall.capacity;
    while (sim.state.hens.length < cap) expect(sim.dispatch({ type: 'buyHen' }).ok).toBe(true);
    expect(sim.dispatch({ type: 'buyHen' }).error).toBe('coopFull');
    expect(sim.state.hens.length).toBe(cap);
    expect(new Set(sim.state.hens.map((h) => h.name)).size).toBe(cap); // imiona się nie powtarzają
  });

  it('cel „6 kur” kończy się zdarzeniem goalCompleted', () => {
    const sim = newSim();
    sim.state.player.cash = 10000;
    const done = [];
    sim.on('goalCompleted', (e) => done.push(e.goalId));
    for (let i = 0; i < 4; i++) sim.dispatch({ type: 'buyHen' });
    expect(done).toEqual(['sixHens']);
  });

  it('kwoty nie mają błędów zaokrągleń', () => {
    const data = cloneData();
    data.items.egg.basePrice = 0.1;
    const sim = newSim(1, data);
    sim.state.player.cash = 0.2;
    sim.state.player.inventory.egg = 1;
    sim.dispatch({ type: 'sell', item: 'egg', qty: 1 });
    expect(sim.state.player.cash).toBe(0.3);
  });
});
