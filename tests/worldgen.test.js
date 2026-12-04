// Etap 5: generator świata z kodu wsi i cztery starty.
import { describe, it, expect } from 'vitest';
import { Simulation, gameData } from '../src/sim/index.js';
import { generateWorld, isPlayable, normalizeCode, codeFromNumber, worldForage } from '../src/sim/worldgen.js';
import { currentGoal } from '../src/sim/goals.js';
import { canPlace } from '../src/sim/land.js';
import { serializeSave, deserializeSave } from '../src/sim/save.js';

const STARTS = gameData.starts.order;

describe('generator świata', () => {
  it('ten sam kod = ta sama wieś, inny kod = inna', () => {
    const a = generateWorld(gameData, 'KURA22', { start: 'kurnik' });
    const b = generateWorld(gameData, 'kura22', { start: 'kurnik' });
    expect(JSON.stringify(a)).toBe(JSON.stringify(b));
    const worlds = new Set(['AAAAAA', 'BBBBBB', 'CCCCCC', 'DDDDDD', 'EEEEEE'].map((c) => JSON.stringify({ ...generateWorld(gameData, c), code: '' })));
    expect(worlds.size).toBeGreaterThan(3);
    expect(normalizeCode(gameData, ' ab-c0o1 ')).toBe('ABC');
  });

  it('200 światów × 4 starty: każdy grywalny i poprawnie się generuje', () => {
    const counts = { soil: {}, features: {} };
    for (let i = 0; i < 200; i++) {
      const code = codeFromNumber(gameData, i * 7919 + 13);
      for (const start of STARTS) {
        const w = generateWorld(gameData, code, { start });
        expect(isPlayable(gameData, w, start) || w.fixed).toBe(true);
        if (start === 'pasieka') {
          expect(w.features).toContain('flowerMeadow');
          expect(worldForage(gameData, w, 'spring')).toBeGreaterThanOrEqual(0.7);
        }
        counts.soil[w.soil] = (counts.soil[w.soil] ?? 0) + 1;
        for (const f of w.features) counts.features[f] = (counts.features[f] ?? 0) + 1;
      }
    }
    // wszystkie gleby i cechy działki się pojawiają
    expect(Object.keys(counts.soil).length).toBe(Object.keys(gameData.worldgen.soils).length);
    expect(Object.keys(counts.features).length).toBe(Object.keys(gameData.worldgen.features.defs).length);
  });

  it('nowa gra z kodem: start, cechy działki na wolnym miejscu, boty ze startami wg charakteru', () => {
    for (let i = 0; i < 40; i++) {
      const code = codeFromNumber(gameData, i * 104729 + 7);
      const start = STARTS[i % STARTS.length];
      const sim = Simulation.newGame({ code, start, rivals: i % 2 ? 'random' : 'classic' }, gameData);
      const p = sim.player;
      expect(p.development.start).toBe(start);
      expect(p.development.owned).toEqual(gameData.starts.starts[start].freeRungs);
      // nic na siebie nie nachodzi: każdy budynek wciąż „mieści się” na swoim miejscu
      for (const b of p.buildings) {
        expect(canPlace(sim.state, gameData, p, { plotId: b.plotId, x: b.x, z: b.z, rot: b.rot, kind: b.type, ignoreId: b.id }).ok).toBe(true);
      }
      for (const f of p.features.filter((x) => x.rect)) {
        const [x0, z0, x1, z1] = gameData.map.plots[p.plotId].rect;
        expect(f.rect[0] >= x0 && f.rect[1] >= z0 && f.rect[2] <= x1 && f.rect[3] <= z1).toBe(true);
      }
      if (start === 'pasieka') expect(p.hives.length).toBe(2);
      if (start === 'swinka') expect(p.livestock.filter((a) => a.species === 'pig').length).toBe(1);
      if (start === 'ogrodek') expect(p.beds.filter((b) => b.garden).length).toBe(4);
      if (start === 'kurnik') expect(p.animals.length).toBe(gameData.starts.starts.kurnik.setup.hens);
      for (const bot of sim.state.farms.filter((f) => f.ownerType === 'ai')) expect(STARTS).toContain(bot.development.start);
      sim.advance(gameData.balance.time.minutesPerDay);
    }
  });

  it('każdy start ma własne pierwsze cele i samouczek 3–5 dymków', () => {
    for (const start of STARTS) {
      const def = gameData.starts.starts[start];
      expect(def.tutorial.length).toBeGreaterThanOrEqual(3);
      expect(def.tutorial.length).toBeLessThanOrEqual(5);
      const sim = Simulation.newGame({ code: 'TEST22', start }, gameData);
      const g = currentGoal(sim.player, gameData);
      expect(g).toBeTruthy();
      if (def.goals.length) expect(g.id).toBe(def.goals[0].id);
    }
  });

  it('zapis i wczytanie zachowuje świat i start', () => {
    const sim = Simulation.newGame({ code: 'MALA22', start: 'pasieka' }, gameData);
    sim.advance(600);
    const back = deserializeSave(serializeSave(sim.state), gameData).state;
    expect(back.world.code).toBe('MALA22');
    expect(back.farms[0].development.start).toBe('pasieka');
    expect(back.farms[0].hives.length).toBe(2);
  });

  it('remont zrujnowanej stodoły', () => {
    let sim = null;
    for (let i = 0; i < 400 && !sim; i++) {
      const s = Simulation.newGame({ code: codeFromNumber(gameData, i * 31 + 5), start: 'kurnik' }, gameData);
      if (s.player.features.some((f) => f.type === 'ruinedBarn' && f.rect)) sim = s;
    }
    expect(sim).toBeTruthy();
    const p = sim.player;
    p.cash = 500;
    const ruin = p.features.find((f) => f.type === 'ruinedBarn');
    const r = sim.dispatch({ type: 'repairRuin', farmId: p.id, featureId: ruin.id });
    expect(r.ok).toBe(true);
    expect(p.buildings.some((b) => b.type === 'barn')).toBe(true);
    expect(p.cash).toBeGreaterThan(500 - gameData.buildings.barn.levels[0].cost);
  });
});
