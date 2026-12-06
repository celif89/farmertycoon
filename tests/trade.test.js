// Etap 5.1: handel – skup kupuje wszystko zawsze, każdy towar z targu ma stragan i własną cenę,
// automatyczna sprzedaż nadwyżek, boty handlują różnymi towarami, stary zapis (stragan tylko z jajkami) się wczytuje.
import { describe, it, expect } from 'vitest';
import { newSim, player, DAY, P, gameData, setLevel, advanceTo } from './helpers.js';
import { Simulation, serializeSave, isMarketOpen, marketPrice, tradeGoods, marketGoods, stockOf, skupPrice, stallQty } from '../src/sim/index.js';
import { createRabbit, rabbitsIn } from '../src/sim/branches/rabbits.js';
import { createAnimal } from '../src/sim/state.js';
import { createBeast, addMilk } from '../src/sim/farming/livestock.js';
import { findFreeSpot } from '../src/sim/land.js';

function openMarket(sim) {
  while (!isMarketOpen(sim.state)) sim.step();
}

function hutchWith(sim, farm, n, role = 'kit') {
  farm.development.owned.push('rabbits1');
  farm.cash += 500;
  const spot = findFreeSpot(sim.state, sim.data, farm, 1, 'hutch');
  expect(sim.dispatch({ type: 'build', farmId: P, kind: 'hutch', ...spot }).ok).toBe(true);
  const h = farm.buildings.at(-1);
  for (let i = 0; i < n; i++) {
    const a = createRabbit(sim.state, sim.data, farm, h.id, { breed: 'rabbitGrey', role, origin: 'born' });
    a.ageDays = 30;
  }
  return h;
}

describe('skup w miasteczku – pewny zbyt', () => {
  it('każdy towar z katalogu ma cenę skupu, a skup towarów z targu płaci 50–70% ceny targowej', () => {
    const sim = newSim();
    const farm = player(sim);
    for (const item of marketGoods(gameData)) {
      const def = gameData.items[item].trade;
      if (def.skupRef) continue; // zwierzęta z indywidualną wyceną (waga) – osobny test
      expect(def.skup, item).toBeGreaterThanOrEqual(0.5);
      expect(def.skup, item).toBeLessThanOrEqual(0.7);
      expect(skupPrice(sim.state, sim.data, farm, item), item).toBeLessThan(marketPrice(sim.state, sim.data, item));
    }
    for (const item of tradeGoods(gameData)) expect(gameData.items[item].trade.cat, item).toBeTruthy();
  });

  it('kupuje każdy produkt w każdej chwili (także w niedzielę w nocy), bez limitu', () => {
    const sim = newSim();
    const farm = player(sim);
    // niedziela, 23:00
    while (sim.calendar.weekday !== 0) sim.advance(DAY);
    advanceTo(sim, 23);
    for (const item of tradeGoods(gameData)) {
      if (gameData.items[item].trade.animal) continue;
      farm.inventory[item] = 500;
      if (item === 'pumpkin') farm.pumpkins = Array(500).fill(5);
      if (item === 'milk') addMilk(sim.state, farm, 500 - (farm.inventory.milk = 0));
      const cash = farm.cash;
      const r = sim.dispatch({ type: 'skupSell', farmId: P, item, qty: 500 });
      expect(r.ok, `${item}: ${r.error}`).toBe(true);
      expect(farm.cash, item).toBeGreaterThan(cash);
      expect(Math.floor(farm.inventory[item] ?? 0), item).toBe(0);
    }
  });

  it('kupuje zwierzęta każdego gatunku (kury, pisklęta, koguty, króliki, prosięta, tuczniki, krowy, cielęta)', () => {
    const sim = newSim();
    const farm = player(sim);
    farm.development.owned.push('rooster');
    const coop = farm.coops[0];
    createAnimal(sim.state, sim.data, farm, coop.id, { stage: 'chick', origin: 'born' });
    createAnimal(sim.state, sim.data, farm, coop.id, { sex: 'rooster', origin: 'shop' });
    hutchWith(sim, farm, 2);
    const shed = { id: 'testShed' };
    for (const [species, role] of [['pig', 'piglet'], ['pig', 'fattener'], ['cow', 'cow'], ['cow', 'calf']]) {
      const a = createBeast(sim.state, sim.data, farm, shed.id, { species, role, breed: species === 'cow' ? 'holstein' : 'whitePig' });
      a.nurseDays = 0;
      a.weight = species === 'pig' ? (role === 'fattener' ? 110 : 25) : a.weight;
    }
    for (const item of ['hen', 'chick', 'rooster', 'rabbit', 'piglet', 'pig', 'cow', 'calf']) {
      const have = stockOf(sim.data, farm, item);
      expect(have, item).toBeGreaterThan(0);
      const price = skupPrice(sim.state, sim.data, farm, item);
      expect(price, item).toBeGreaterThan(0);
      const cash = farm.cash;
      const r = sim.dispatch({ type: 'skupSell', farmId: P, item, qty: 1 });
      expect(r.ok, `${item}: ${r.error}`).toBe(true);
      expect(farm.cash, item).toBeCloseTo(cash + price, 2);
      expect(stockOf(sim.data, farm, item), item).toBe(have - 1);
    }
  });

  it('króliki: najpierw idą podrośnięte młode, para rozrodcza zostaje', () => {
    const sim = newSim();
    const farm = player(sim);
    const h = hutchWith(sim, farm, 0);
    for (const role of ['doe', 'buck', 'kit', 'kit']) createRabbit(sim.state, sim.data, farm, h.id, { breed: 'rabbitGrey', role, origin: 'born' }).ageDays = 30;
    expect(sim.dispatch({ type: 'skupSell', farmId: P, item: 'rabbit', qty: 2 }).ok).toBe(true);
    expect(rabbitsIn(farm, h.id).map((a) => a.role).sort()).toEqual(['buck', 'doe']);
  });
});

describe('targ: każdy towar jak jajka', () => {
  it('ziemniaki i króliki na straganie z własną ceną; sprzedane zwierzę znika, niesprzedany towar wraca', () => {
    const sim = newSim();
    const farm = player(sim);
    setLevel(farm, 5);
    const h = hutchWith(sim, farm, 3);
    openMarket(sim);
    farm.inventory.potato = 400; // po otwarciu targu (nadwyżkę ponad magazyn gra sprzedaje o północy)
    const pp = marketPrice(sim.state, sim.data, 'potato');
    expect(sim.dispatch({ type: 'marketList', farmId: P, item: 'potato', qty: 400, price: Math.round(pp * 0.95 * 100) / 100 }).ok).toBe(true);
    expect(sim.dispatch({ type: 'marketList', farmId: P, item: 'rabbit', qty: 3 }).ok).toBe(true);
    expect(stallQty(farm, 'rabbit')).toBe(3);
    expect(stockOf(sim.data, farm, 'rabbit')).toBe(0); // na straganie – drugi raz nie wystawimy
    expect(sim.dispatch({ type: 'marketList', farmId: P, item: 'rabbit', qty: 1 }).error).toBe('notEnoughItems');
    expect(farm.inventory.potato).toBe(0);
    const sold = [];
    sim.on('sold', (e) => e.farmId === P && sold.push(e));
    const cash = farm.cash;
    advanceTo(sim, 13.5);
    expect(isMarketOpen(sim.state)).toBe(false);
    expect(sold.map((e) => e.item), JSON.stringify(sim.state.market.items.rabbit)).toContain('potato');
    expect(sold.some((e) => e.item === 'rabbit')).toBe(true);
    expect(farm.cash).toBeGreaterThan(cash);
    const soldRabbits = sold.filter((e) => e.item === 'rabbit').reduce((s, e) => s + e.qty, 0);
    expect(rabbitsIn(farm, h.id).length).toBe(3 - soldRabbits);
    // stragan pusty, reszta wróciła do magazynu
    expect(stallQty(farm, 'potato') + stallQty(farm, 'rabbit')).toBe(0);
    const soldPotato = sold.filter((e) => e.item === 'potato').reduce((s, e) => s + e.qty, 0);
    expect(farm.inventory.potato).toBe(400 - soldPotato);
    // historia ceny – dla każdego towaru z targu
    sim.advance(DAY);
    for (const item of marketGoods(gameData)) expect(sim.state.market.items[item].history.length, item).toBeGreaterThan(0);
  });

  it('cena „+5%” powyżej maxOverPrice odstrasza kupujących, cena rynkowa sprzedaje', () => {
    const sim = newSim();
    const farm = player(sim);
    setLevel(farm, 5);
    farm.inventory.carrot = 30;
    openMarket(sim);
    const P0 = marketPrice(sim.state, sim.data, 'carrot');
    expect(sim.dispatch({ type: 'marketList', farmId: P, item: 'carrot', qty: 30, price: Math.round(P0 * 2 * 100) / 100 }).ok).toBe(true);
    sim.advance(120);
    expect(stallQty(farm, 'carrot')).toBe(30);
    expect(sim.dispatch({ type: 'marketSetPrice', farmId: P, item: 'carrot', price: null }).ok).toBe(true);
    sim.advance(120);
    expect(stallQty(farm, 'carrot')).toBeLessThan(30);
  });

  it('zabierz ze straganu jeden towar – reszta zostaje', () => {
    const sim = newSim();
    const farm = player(sim);
    setLevel(farm, 5);
    farm.inventory.egg = 10;
    farm.inventory.apple = 10;
    openMarket(sim);
    sim.dispatch({ type: 'marketList', farmId: P, item: 'egg', qty: 10 });
    sim.dispatch({ type: 'marketList', farmId: P, item: 'apple', qty: 10 });
    expect(sim.dispatch({ type: 'marketWithdraw', farmId: P, item: 'apple' }).ok).toBe(true);
    expect(farm.inventory.apple).toBe(10);
    expect(stallQty(farm, 'egg')).toBe(10);
  });

  it('boty wystawiają na targu nie tylko jajka', () => {
    const sim = Simulation.newGame({ seed: 4, start: 'ogrodek', code: 'TARG01', rivals: 'classic' }, gameData);
    const items = new Set();
    sim.on('stallListed', (e) => { if (e.farmId !== P) items.add(e.item); });
    sim.advance(DAY * 40);
    expect([...items].filter((i) => i !== 'egg').length).toBeGreaterThan(0);
  });
});

describe('automatyczna sprzedaż nadwyżek', () => {
  it('nadwyżka ponad „zostaw” idzie do skupu; bez pomocnika pośrednik bierze prowizję', () => {
    const sim = newSim();
    const farm = player(sim);
    farm.inventory.potato = 300;
    expect(sim.dispatch({ type: 'setAutoSell', farmId: P, item: 'potato', keep: 50, to: 'skup' }).ok).toBe(true);
    const sold = [];
    sim.on('sold', (e) => e.farmId === P && sold.push(e));
    advanceTo(sim, gameData.balance.trade.autoSellHour + 0.1);
    expect(farm.inventory.potato).toBe(50);
    expect(sold[0].auto).toBe(true);
    expect(sold[0].qty).toBe(250);
    expect(sold[0].fee).toBeCloseTo(sold[0].total * gameData.balance.trade.brokerFee, 1);
    expect(sim.dispatch({ type: 'setAutoSell', farmId: P, item: 'potato', to: null }).ok).toBe(true);
    expect(farm.autoSell.potato).toBeUndefined();
  });

  it('„na targ”: w dzień targowy nadwyżka sama ląduje na straganie', () => {
    const sim = newSim();
    const farm = player(sim);
    setLevel(farm, 5);
    farm.inventory.egg = 0;
    farm.inventory.honeyMulti = 20;
    sim.dispatch({ type: 'setAutoSell', farmId: P, item: 'honeyMulti', keep: 5, to: 'market' });
    openMarket(sim);
    sim.advance(30);
    expect(stallQty(farm, 'honeyMulti')).toBeGreaterThan(0);
    expect(stallQty(farm, 'honeyMulti') + farm.inventory.honeyMulti).toBeLessThanOrEqual(20);
  });
});

describe('zapis v7 → v8', () => {
  it('stragan z jajkami i własną ceną przechodzi na nowy kształt', () => {
    const sim = newSim();
    const save = JSON.parse(serializeSave(sim.state));
    save.version = 7;
    for (const f of save.state.farms) {
      f.stall = { egg: 4, price: 2.1 };
      delete f.autoSell;
    }
    delete save.state.market.items.rabbit;
    const { sim: loaded } = Simulation.fromSave(JSON.stringify(save), sim.data);
    const f = player(loaded);
    expect(f.stall.goods.egg).toBe(4);
    expect(f.stall.prices.egg).toBe(2.1);
    expect(f.autoSell).toEqual({});
    expect(loaded.state.market.items.rabbit).toBeTruthy();
    loaded.advance(DAY * 3);
  });
});
