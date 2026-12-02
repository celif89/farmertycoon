import { describe, it, expect } from 'vitest';
import { Simulation, gameData, isHenSad } from '../src/sim/index.js';

const DAY = gameData.balance.time.minutesPerDay;

describe('kury i jajka', () => {
  it('nakarmione kury znoszą średnio ok. 0,8 jajka dziennie', () => {
    const sim = Simulation.newGame({ seed: 42 });
    sim.state.coops[0].nest = [];
    const days = 200;
    sim.state.coops[0].feeder = 1e9; // nieskończony karmnik
    let laid = 0;
    sim.on('eggLaid', () => laid++);
    sim.on('dayStarted', () => { sim.state.coops[0].nest = []; }); // zbieramy, by nic się nie psuło
    sim.advance(days * DAY);
    const perHenDay = laid / (days * sim.state.hens.length);
    expect(perHenDay).toBeGreaterThan(0.7);
    expect(perHenDay).toBeLessThan(0.9);
  });

  it('głodne kury nie znoszą jajek i po 3 dniach smutnieją', () => {
    const sim = Simulation.newGame({ seed: 3 });
    sim.state.coops[0].feeder = 0;
    sim.state.hens.forEach((h) => { h.fedToday = false; });
    let laid = 0;
    sim.on('eggLaid', () => laid++);
    sim.advance(4 * DAY);
    expect(laid).toBe(0);
    expect(sim.state.hens.every((h) => isHenSad(h, gameData))).toBe(true);
    // Po nakarmieniu humor wraca.
    sim.dispatch({ type: 'fillFeeder', coopId: 'coop1' });
    sim.advance(DAY);
    expect(sim.state.hens.some((h) => isHenSad(h, gameData))).toBe(false);
  });

  it('kura zjada jedną porcję dziennie', () => {
    const sim = Simulation.newGame({ seed: 5 });
    const coop = sim.state.coops[0];
    coop.feeder = 10;
    sim.advance(3 * DAY);
    expect(coop.feeder).toBe(10 - 3 * sim.state.hens.length);
  });

  it('niezebrane jajka psują się po 2 dniach', () => {
    const sim = Simulation.newGame({ seed: 9 });
    const coop = sim.state.coops[0];
    coop.feeder = 0;
    sim.state.hens.forEach((h) => { h.fedToday = false; });
    expect(coop.nest.length).toBeGreaterThan(0);
    let spoiled = 0;
    sim.on('eggsSpoiled', (e) => (spoiled += e.count));
    sim.advance(2 * DAY + 1);
    expect(coop.nest.length).toBe(0);
    expect(spoiled).toBe(gameData.balance.start.eggsInNest);
  });

  it('zbieranie jajek przenosi je do magazynu', () => {
    const sim = Simulation.newGame({ seed: 1 });
    const n = sim.state.coops[0].nest.length;
    expect(sim.dispatch({ type: 'collectEggs', coopId: 'coop1' }).ok).toBe(true);
    expect(sim.state.player.inventory.egg).toBe(n);
    expect(sim.dispatch({ type: 'collectEggs', coopId: 'coop1' }).error).toBe('nestEmpty');
  });

  it('karmnik przyjmuje tylko tyle worków, ile się zmieści', () => {
    const sim = Simulation.newGame({ seed: 1 });
    sim.state.player.inventory.feed = 10;
    const { portionsPerBag } = gameData.balance.feed;
    const cap = gameData.buildings.coopSmall.feederCapacityPortions;
    const r = sim.dispatch({ type: 'fillFeeder', coopId: 'coop1' });
    expect(r.ok).toBe(true);
    expect(sim.state.coops[0].feeder).toBe(Math.floor(cap / portionsPerBag) * portionsPerBag);
    expect(sim.dispatch({ type: 'fillFeeder', coopId: 'coop1' }).error).toBe('feederFull');
  });
});

describe('ziarno losowości i zapis', () => {
  it('ta sama gra z tym samym ziarnem daje ten sam wynik', () => {
    const run = () => {
      const sim = Simulation.newGame({ seed: 777 });
      sim.state.coops[0].feeder = 1000;
      sim.advance(10 * DAY);
      return JSON.stringify(sim.state);
    };
    expect(run()).toBe(run());
  });

  it('zapis i wczytanie odtwarza grę co do minuty (także losowość)', () => {
    const a = Simulation.newGame({ seed: 11 });
    a.state.coops[0].feeder = 1000;
    a.advance(3 * DAY + 123);
    const { sim: b, save } = Simulation.fromSave(a.toSave({ ui: { tutorialStep: 2 } }));
    expect(save.ui.tutorialStep).toBe(2);
    a.advance(5 * DAY);
    b.advance(5 * DAY);
    expect(JSON.stringify(b.state)).toBe(JSON.stringify(a.state));
  });

  it('uszkodzony zapis daje czytelny błąd', () => {
    expect(() => Simulation.fromSave('nie json')).toThrow(/uszkodzony/);
    expect(() => Simulation.fromSave('{"a":1}')).toThrow();
  });
});

describe('architektura', () => {
  it('src/sim nie importuje Three.js ani nie używa DOM/Math.random', async () => {
    const fs = await import('node:fs');
    const path = await import('node:path');
    const files = [];
    const walk = (dir) => fs.readdirSync(dir, { withFileTypes: true }).forEach((d) =>
      d.isDirectory() ? walk(path.join(dir, d.name)) : files.push(path.join(dir, d.name)));
    walk('src/sim');
    for (const f of files) {
      const src = fs.readFileSync(f, 'utf8');
      expect(src, f).not.toMatch(/from ['"]three/);
      expect(src, f).not.toMatch(/Math\.random\(/);
      expect(src, f).not.toMatch(/\b(document|window|localStorage)\./);
    }
  });
});
