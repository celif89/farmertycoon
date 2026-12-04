import { describe, it, expect } from 'vitest';
import fs from 'node:fs';
import path from 'node:path';
import { Simulation, SAVE_VERSION, isUnlocked } from '../src/sim/index.js';
import { newSim, gameData, DAY, P, setLevel } from './helpers.js';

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

describe('zapis etapu 4 → 4.1', () => {
  it('zapis z etapu 4 (wersja 4: krowy bez miejsca, ciągnik bez pozycji) wczytuje się i zwierzęta rano wychodzą', () => {
    const a = newSim({ seed: 5 });
    const farm = a.farm(P);
    setLevel(farm, 14);
    farm.cash = 9000;
    a.state.land.owners.p_n2 = P;
    const spot = { plotId: 'p_n2', x: 34, z: -66, rot: 0 };
    expect(a.dispatch({ type: 'build', farmId: P, kind: 'cowshed', ...spot }).ok).toBe(true);
    const shed = farm.buildings.at(-1);
    expect(a.dispatch({ type: 'buyLivestock', farmId: P, kind: 'cow', breed: 'polishRed', buildingId: shed.id }).ok).toBe(true);
    farm.machines.tractor = { model: 'old', condition: 1 };
    // „cofamy” zapis do wersji 4
    const save = JSON.parse(a.toSave());
    save.version = 4;
    save.state.version = 4;
    for (const f of save.state.farms) {
      for (const b of f.livestock ?? []) {
        delete b.place;
        delete b.trip;
      }
      if (f.machines?.tractor) {
        delete f.machines.tractor.at;
        delete f.machines.tractor.trip;
      }
      delete f.herdNext;
    }
    const { sim: b } = Simulation.fromSave(JSON.stringify(save), a.data);
    expect(b.state.version).toBe(SAVE_VERSION);
    const cow = b.farm(P).livestock[0];
    expect(cow.place).toBe('inside');
    expect(cow.trip).toBeNull();
    expect(b.farm(P).machines.tractor.at).toBeNull();
    // do południa następnego dnia (pogoda bez burzy) – krowa jest na dworze albo w drodze
    b.state.weather.today = { type: 'sun' };
    const target = (Math.floor(b.state.time.minute / DAY) + 1) * DAY + 12 * 60;
    while (b.state.time.minute < target) b.step();
    if (!['storm', 'snow'].includes(b.state.weather.today.type) && !b.farm(P).livestock[0].sickUntil) {
      const c = b.farm(P).livestock[0];
      expect(c.trip?.to ?? c.place).not.toBe('inside');
    }
  });
});

describe('zapis etapu 4.x → 5 (drzewko rozwoju)', () => {
  it('stara gra = start „Kurnik” ze szczeblami odpowiadającymi poziomowi', () => {
    const a = newSim({ seed: 7 });
    const farm = a.farm(P);
    farm.level = 9;
    const save = JSON.parse(a.toSave());
    save.version = 5;
    save.state.version = 5;
    for (const f of save.state.farms) {
      delete f.development;
      delete f.mods;
    }
    const { sim: b } = Simulation.fromSave(JSON.stringify(save), a.data);
    expect(b.state.version).toBe(SAVE_VERSION);
    const p = b.farm(P);
    expect(p.development.start).toBe('kurnik');
    expect(p.development.points).toBe(0);
    const has = (f) => isUnlocked(gameData, p, f);
    // na poziomie 9 stara drabina dawała: inkubator (6), pole (7), ciągnik (8), oborę (9)
    expect(['coop', 'incubator', 'field', 'tractor', 'cowshed'].every(has)).toBe(true);
    // a jeszcze nie: chlewika (10), kombajnu (12), nowych gałęzi
    expect(['pigsty', 'combine', 'rabbits', 'bees'].some(has)).toBe(false);
    // boty na poziomie 1 mają tylko kurnik
    expect(b.farm('farm2').development.owned).toEqual(['poultry1']);
  });
});
