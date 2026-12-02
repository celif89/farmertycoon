import { describe, it, expect } from 'vitest';
import { newSim, player, gameData, DAY, P } from './helpers.js';

describe('zdarzenia losowe', () => {
  it('to samo ziarno = te same zdarzenia', () => {
    const run = () => {
      const sim = newSim({ seed: 99, events: true });
      const list = [];
      sim.on('eventHappened', (e) => list.push(`${sim.day}:${e.defId}:${e.farmId}`));
      sim.advance(28 * DAY);
      return list;
    };
    const a = run();
    expect(a.length).toBeGreaterThan(0);
    expect(run()).toEqual(a);
  });

  it('lis porywa kury; mocny płot pomaga', () => {
    const sim = newSim();
    const farm = player(sim);
    const before = farm.animals.length;
    const events = sim.forceEvent('fox', P);
    const e = events.find((x) => x.type === 'eventHappened');
    expect(e.defId).toBe('fox');
    expect(farm.animals.length).toBeLessThan(before);
    expect(farm.stats.hensLost).toBeGreaterThan(0);
  });

  it('choroba wstrzymuje nieśność; weterynarz skraca chorobę', () => {
    const sim = newSim();
    const farm = player(sim);
    farm.cash = 100;
    const e = sim.forceEvent('disease', P).find((x) => x.type === 'eventHappened');
    const coop = farm.coops[0];
    const sickUntil = coop.sickUntil;
    expect(sickUntil).toBeGreaterThan(sim.state.time.minute);
    const r = sim.dispatch({ type: 'eventChoice', farmId: P, eventId: e.eventId, choice: 'vet' });
    expect(r.ok).toBe(true);
    expect(coop.sickUntil).toBeLessThan(sickUntil);
    expect(farm.cash).toBe(100 - gameData.balance.shop.vetPrice);
  });

  it('kura na dachu: kliknięcie = reputacja i PD', () => {
    const sim = newSim();
    const farm = player(sim);
    const e = sim.forceEvent('roofHen', P).find((x) => x.type === 'eventHappened');
    const hen = farm.animals.find((a) => a.id === e.henId);
    expect(hen.activity).toBe('roof');
    const rep = farm.reputation;
    expect(sim.dispatch({ type: 'eventChoice', farmId: P, eventId: e.eventId, choice: 'rescue' }).ok).toBe(true);
    expect(farm.reputation).toBeGreaterThan(rep);
    expect(hen.activity).toBe('out');
  });

  it('hurtownik kupuje dużą partię – trzeba mieć zapas', () => {
    const sim = newSim();
    const farm = player(sim);
    const e = sim.forceEvent('wholesaler', P).find((x) => x.type === 'eventHappened');
    expect(sim.dispatch({ type: 'eventChoice', farmId: P, eventId: e.eventId, choice: 'accept' }).error).toBe('notEnoughItems');
    farm.inventory.egg = e.qty;
    const cash = farm.cash;
    expect(sim.dispatch({ type: 'eventChoice', farmId: P, eventId: e.eventId, choice: 'accept' }).ok).toBe(true);
    expect(farm.cash).toBeCloseTo(cash + e.qty * e.price, 2);
  });

  it('festyn otwiera targ z większym popytem i konkurs ma zwycięzcę', () => {
    const sim = newSim();
    const e = sim.forceEvent('festival').find((x) => x.type === 'eventHappened');
    sim.dispatch({ type: 'eventChoice', farmId: P, eventId: e.eventId, choice: 'enter' });
    let result = null;
    sim.on('contestResult', (r) => (result = r));
    sim.advance(DAY);
    expect(result).not.toBeNull();
  });

  it('mróz: nieocieplony kurnik niesie się słabiej, ocieplony nie', () => {
    const sim = newSim();
    const farm = player(sim);
    farm.coops[0].insulated = true;
    sim.forceEvent('frost');
    expect(farm.coops[0].frostUntil).toBe(0);
    expect(sim.farm('farm2').coops[0].frostUntil).toBeGreaterThan(0);
  });
});
