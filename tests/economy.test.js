import { describe, it, expect } from 'vitest';
import { getPrice, marketPrice, shopEggRoom, isMarketOpen, forecastPrice } from '../src/sim/index.js';
import { marketTick } from '../src/sim/market.js';
import { newSim, player, advanceTo, gameData, DAY, P } from './helpers.js';

describe('getPrice: sklep i targ', () => {
  it('sklep: różne ceny kupna i sprzedaży z danych JSON', () => {
    const sim = newSim();
    const shop = gameData.balance.shop;
    expect(getPrice(sim.state, sim.data, 'shop', 'egg', P, 'sell')).toBe(shop.buys.egg);
    expect(getPrice(sim.state, sim.data, 'shop', 'feed', P, 'buy')).toBe(shop.sells.feed);
    expect(getPrice(sim.state, sim.data, 'shop', 'hen', P, 'buy')).toBe(shop.sells.hen);
    expect(shop.villagerEggPrice).toBeGreaterThan(shop.buys.egg); // Krysia sprzedaje drożej, niż skupuje
    expect(() => getPrice(sim.state, sim.data, 'shop', 'egg', P, 'buy')).toThrow();
  });

  it('targ: cena = bazowa × pora roku × podaż; umiejętność „Targowy spryt” +5%', () => {
    const sim = newSim();
    const base = marketPrice(sim.state, sim.data, 'egg');
    expect(base).toBeCloseTo(gameData.balance.market.items.egg.basePrice * gameData.balance.time.seasons[0].eggPriceFactor, 2);
    player(sim).skills.push('marketWit');
    expect(getPrice(sim.state, sim.data, 'market', 'egg', P)).toBeCloseTo(base * 1.05, 2);
  });
});

describe('sklep: limit skupu', () => {
  it('Krysia skupuje ograniczoną liczbę jajek dziennie (od wszystkich razem)', () => {
    const sim = newSim();
    const farm = player(sim);
    farm.inventory.egg = 100;
    const room = shopEggRoom(sim.state, sim.data, farm);
    expect(room).toBeGreaterThan(0);
    const r = sim.dispatch({ type: 'sell', farmId: P, place: 'shop', item: 'egg', qty: 100 });
    expect(r.ok).toBe(true);
    expect(farm.inventory.egg).toBe(100 - room);
    expect(sim.dispatch({ type: 'sell', farmId: P, place: 'shop', item: 'egg', qty: 1 }).error).toBe('shopLimit');
    // limit globalny: inne gospodarstwo dostaje tylko resztę
    const other = sim.farm('farm3');
    other.inventory.egg = 100;
    sim.dispatch({ type: 'sell', farmId: 'farm3', place: 'shop', item: 'egg', qty: 100 });
    expect(sim.state.market.shop.eggsBoughtToday).toBeLessThanOrEqual(gameData.balance.shop.eggDailyLimit);
    // o północy limit się odnawia
    advanceTo(sim, 0);
    expect(shopEggRoom(sim.state, sim.data, farm)).toBe(room);
  });

  it('wyższa reputacja = większy limit u Krysi', () => {
    const sim = newSim();
    const farm = player(sim);
    farm.reputation = 10;
    const low = shopEggRoom(sim.state, sim.data, farm);
    farm.reputation = 90;
    expect(shopEggRoom(sim.state, sim.data, farm)).toBeGreaterThan(low);
  });

  it('pasza „na zeszyt”: gotówka może zejść poniżej zera, ale nie bez końca', () => {
    const sim = newSim();
    const farm = player(sim);
    farm.cash = 2;
    expect(sim.dispatch({ type: 'buy', farmId: P, item: 'feed', qty: 1 }).ok).toBe(true);
    expect(farm.cash).toBeLessThan(0);
    expect(sim.dispatch({ type: 'buy', farmId: P, item: 'feed', qty: 20 }).error).toBe('notEnoughCash');
    expect(sim.dispatch({ type: 'buyHen', farmId: P }).error).toBe('notEnoughCash'); // kur na zeszyt nie ma
  });
});

describe('targ: model ceny', () => {
  function openMarket(sim) {
    // dzień 3 = środa (targ)
    while (!isMarketOpen(sim.state)) sim.step();
  }

  it('targ działa w środy i soboty 6:00–13:00, a przed poziomem 2 jest zablokowany', () => {
    const sim = newSim();
    const farm = player(sim);
    farm.inventory.egg = 5;
    openMarket(sim);
    expect(sim.calendar.weekdayName).toBe('Środa');
    expect(sim.hour).toBeCloseTo(6, 1);
    expect(sim.dispatch({ type: 'marketList', farmId: P, qty: 5 }).error).toBe('locked');
    farm.level = 2;
    expect(sim.dispatch({ type: 'marketList', farmId: P, qty: 5 }).ok).toBe(true);
    advanceTo(sim, 13.5);
    expect(isMarketOpen(sim.state)).toBe(false);
  });

  it('sprzedaż ponad popyt obniża cenę (min. minFactor), a potem cena wraca do bazowej', () => {
    const sim = newSim();
    const def = gameData.balance.market.items.egg;
    const farm = player(sim);
    farm.level = 5;
    openMarket(sim);
    const before = marketPrice(sim.state, sim.data, 'egg');
    farm.inventory.egg = 1000;
    sim.dispatch({ type: 'marketList', farmId: P, qty: 1000, price: null });
    advanceTo(sim, 13.2);
    const m = sim.state.market.items.egg;
    expect(m.factor).toBeLessThan(1);
    expect(m.factor).toBeGreaterThanOrEqual(def.minFactor - 1e-9);
    expect(marketPrice(sim.state, sim.data, 'egg')).toBeLessThan(before);
    const low = m.factor;
    advanceTo(sim, 0.1);
    expect(m.factor - low).toBeCloseTo((1 - low) * def.recoveryPerDay, 5);
    expect(m.history.length).toBeGreaterThan(0);
  });

  it('kupujący wybierają tańszy stragan', () => {
    const sim = newSim();
    const a = player(sim);
    const b = sim.farm('farm2');
    a.level = b.level = 3;
    openMarket(sim);
    const P0 = marketPrice(sim.state, sim.data, 'egg');
    a.inventory.egg = 10;
    b.inventory.egg = 10;
    a.reputation = b.reputation = 50;
    sim.dispatch({ type: 'marketList', farmId: P, qty: 10, price: P0 * 0.9 });
    sim.dispatch({ type: 'marketList', farmId: 'farm2', qty: 10, price: P0 * 1.1 });
    sim.state.market.items.egg.demandToday = 10;
    sim.state.market.items.egg.demandAcc = 0;
    sim.state.market.session.openMinute = sim.state.time.minute % DAY - 30;
    sim.state.market.session.closeMinute = sim.state.market.session.openMinute + 60;
    marketTick(sim.state, sim.data, [], () => {});
    expect(a.stall.egg).toBeLessThan(b.stall.egg);
  });

  it('prognoza ceny na najbliższy targ', () => {
    const sim = newSim();
    const f = forecastPrice(sim.state, sim.data, 'egg');
    expect(f.day).toBe(3);
    expect(f.price).toBeGreaterThan(0);
  });
});
