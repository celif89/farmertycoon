// Etap 5: pomocnicze funkcje panelu testowego F9 (rójka teraz, młode króliki teraz) – czyste, z ziarnem.
import { describe, it, expect } from 'vitest';
import { Simulation, gameData, debugSwarm, debugKits, describeWorld, generateWorld, normalizeCode, codeFromNumber } from '../src/sim/index.js';

const P = 'farm1';

describe('panel testowy F9 (etap 5)', () => {
  it('rójka teraz: rój siedzi na drzewie od zaraz i można go złapać', () => {
    const sim = Simulation.newGame({ seed: 3, code: 'PSZCZA', start: 'pasieka' }, gameData);
    const farm = sim.farm(P);
    expect(farm.hives.length).toBeGreaterThan(0);
    const before = farm.hives.length;
    const events = debugSwarm(sim.state, gameData, farm);
    expect(events.map((e) => e.type)).toContain('swarm');
    expect(farm.swarm.at).toBe(sim.state.time.minute);
    expect(farm.swarm.until).toBeGreaterThan(sim.state.time.minute);
    // drugi raz nic nie robi (rój już siedzi)
    expect(debugSwarm(sim.state, gameData, farm)).toEqual([]);
    // do pustego ula (pierwszy szczebel pasieki ma miejsce na kolejne rodziny)
    const r = sim.dispatch({ type: 'catchSwarm', farmId: P });
    if (r.ok) expect(farm.hives.length).toBe(before + 1);
    else expect(r.error).toBe('noEmptyHive');
  });

  it('króliki: młode teraz – samica rodzi, licznik młodych rośnie', () => {
    const sim = Simulation.newGame({ seed: 4, code: 'KRLK22', start: 'ogrodek' }, gameData);
    const farm = sim.farm(P);
    const n = farm.livestock.filter((a) => a.species === 'rabbit').length;
    const events = debugKits(sim.state, gameData, farm);
    const born = events.find((e) => e.type === 'kitsBorn');
    expect(born).toBeTruthy();
    expect(farm.livestock.filter((a) => a.species === 'rabbit').length).toBe(n + born.count);
    expect(farm.stats.kitsBorn).toBe(born.count);
    // bez królików – nic się nie dzieje
    const kurnik = Simulation.newGame({ seed: 4, code: 'KRLK22', start: 'kurnik' }, gameData);
    expect(debugKits(kurnik.state, gameData, kurnik.farm(P))).toEqual([]);
  });

  it('kod wsi: ten sam kod = ten sam opis świata (ekran nowej gry)', () => {
    const code = normalizeCode(gameData, ' ab-c d23 ');
    expect(code).toBe('ABCD23');
    const a = describeWorld(gameData, generateWorld(gameData, code, { start: 'swinka' }));
    const b = describeWorld(gameData, generateWorld(gameData, code, { start: 'swinka' }));
    expect(a).toEqual(b);
    expect(codeFromNumber(gameData, 123456)).toHaveLength(gameData.worldgen.code.length);
  });
});
