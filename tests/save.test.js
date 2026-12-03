import { describe, it, expect } from 'vitest';
import fs from 'node:fs';
import path from 'node:path';
import { Simulation, SAVE_VERSION } from '../src/sim/index.js';
import { newSim, gameData, DAY, P } from './helpers.js';

// Prawdziwy kształt zapisu z etapu 1 (wersja 1).
const V1_SAVE = {
  version: 1,
  savedAt: '2026-12-02T16:00:00.000Z',
  ui: { tutorialStep: 4 },
  state: {
    version: 1, seed: 20240601, rng: 123456789, time: { minute: 3000 }, nextId: 6, villageId: 'kokoszkowo',
    player: { cash: 37.5, inventory: { egg: 7, feed: 2 } },
    coops: [{ id: 'coop1', type: 'coopSmall', nest: [2900, 2950], feeder: 12 }],
    hens: [
      { id: 'hen2', name: 'Zosia', coopId: 'coop1', variant: 'white', fedToday: true, hungryDays: 0, layAt: null },
      { id: 'hen3', name: 'Kazia', coopId: 'coop1', variant: 'brown', fedToday: false, hungryDays: 1, layAt: 700 },
      { id: 'hen5', name: 'Halinka', coopId: 'coop1', variant: 'ginger', fedToday: true, hungryDays: 0, layAt: null },
    ],
    goals: { completed: [] },
    stats: { eggsLaid: 20, eggsCollected: 18, eggsSpoiled: 1, eggsSold: 15, feedBought: 2, feedUsedPortions: 30, hensBought: 1, moneyEarned: 15, moneySpent: 36 },
  },
};

describe('zapis gry', () => {
  it('zapis i wczytanie odtwarza grę co do minuty (także boty i losowość)', () => {
    const a = newSim({ seed: 11, events: true });
    a.advance(3 * DAY + 123);
    const { sim: b, save } = Simulation.fromSave(a.toSave({ ui: { tutorialStep: 2 } }), a.data);
    expect(save.ui.tutorialStep).toBe(2);
    a.advance(5 * DAY);
    b.advance(5 * DAY);
    expect(JSON.stringify(b.state)).toBe(JSON.stringify(a.state));
  });

  it('stary zapis z etapu 1 wczytuje się jako gospodarstwo gracza', () => {
    const { sim, save } = Simulation.fromSave(JSON.stringify(V1_SAVE), gameData);
    expect(save.version).toBe(SAVE_VERSION);
    expect(save.migratedFrom).toBe(1);
    expect(save.ui.tutorialStep).toBe(4);
    const farm = sim.farm(P);
    expect(farm.ownerType).toBe('player');
    expect(farm.cash).toBe(37.5);
    expect(farm.inventory).toMatchObject({ egg: 7, feed: 2 });
    expect(farm.animals.map((a) => a.name)).toEqual(['Zosia', 'Kazia', 'Halinka']);
    expect(farm.coops[0].nest).toHaveLength(2);
    expect(farm.coops[0].nest[0]).toMatchObject({ laidAt: 2900, fertile: false });
    expect(sim.state.time.minute).toBe(3000);
    expect(sim.state.farms).toHaveLength(3); // dochodzą Heniek i Grażyna
    // gra po migracji działa dalej
    sim.advance(2 * DAY);
    expect(sim.dispatch({ type: 'buy', farmId: P, item: 'feed', qty: 1 }).ok).toBe(true);
  });

  it('uszkodzony zapis daje czytelny błąd', () => {
    expect(() => Simulation.fromSave('nie json')).toThrow(/uszkodzony/);
    expect(() => Simulation.fromSave('{"a":1}')).toThrow();
  });
});

describe('architektura', () => {
  it('src/sim nie importuje Three.js ani nie używa DOM/Math.random', () => {
    const files = [];
    const walk = (dir) => fs.readdirSync(dir, { withFileTypes: true }).forEach((d) => (d.isDirectory() ? walk(path.join(dir, d.name)) : files.push(path.join(dir, d.name))));
    walk('src/sim');
    for (const f of files) {
      const src = fs.readFileSync(f, 'utf8');
      expect(src, f).not.toMatch(/from ['"]three/);
      expect(src, f).not.toMatch(/Math\.random\(/);
      expect(src, f).not.toMatch(/\b(document|window|localStorage)\./);
      expect(src, f).not.toMatch(/level === ['"](easy|normal|hard)/); // trudność tylko przez parametry
    }
  });

  it('gracz i boty działają przez ten sam dispatch (boty wysyłają polecenia z farmId)', () => {
    const sim = newSim();
    const byFarm = {};
    const orig = sim.dispatch.bind(sim);
    sim.dispatch = (cmd) => {
      byFarm[cmd.farmId] = (byFarm[cmd.farmId] ?? 0) + 1;
      return orig(cmd);
    };
    sim.advance(2 * DAY);
    expect(byFarm.farm2).toBeGreaterThan(0);
    expect(byFarm.farm3).toBeGreaterThan(0);
    expect(sim.dispatch({ type: 'buyHen' }).error).toBe('unknownFarm'); // bez farmId nic się nie da
  });
});
