import { describe, it, expect } from 'vitest';
import { Simulation, gameData } from '../src/sim/index.js';

// Błąd z tabletu (po etapie 5): wyjątek w reakcji na zdarzenie nie może zatrzymać gry.
describe('odporność na błędy słuchaczy zdarzeń', () => {
  it('z onListenerError: błąd słuchacza trafia do obsługi, reszta słuchaczy i czas działają', () => {
    const sim = Simulation.newGame({ seed: 7 }, gameData);
    const errors = [];
    let seen = 0;
    sim.onListenerError = (err, e) => errors.push([err.message, e.type]);
    sim.on('*', () => { throw new Error('zepsuty dymek'); });
    sim.on('*', () => { seen += 1; });
    const before = sim.state.time.minute;
    for (let i = 0; i < 24 * 60; i++) sim.step();
    expect(sim.state.time.minute).toBe(before + 24 * 60);
    expect(seen).toBeGreaterThan(0);
    expect(errors.length).toBe(seen);
    expect(errors[0][0]).toBe('zepsuty dymek');
  });

  it('bez onListenerError (testy, npm run sim) błąd leci dalej', () => {
    const sim = Simulation.newGame({ seed: 7 }, gameData);
    sim.on('*', () => { throw new Error('bum'); });
    expect(() => { for (let i = 0; i < 24 * 60; i++) sim.step(); }).toThrow('bum');
  });
});

// Błąd z tabletu: po ataku lisa (na dowolny kurnik we wsi) świat znikał – sprzątanie po lisie rzucało wyjątek co klatkę.
describe('efekty: lis', () => {
  it('lis przebiega, znika z listy i ze sceny, bez wyjątku i bez psucia wspólnych materiałów', async () => {
    const THREE = await import('three');
    const { Effects } = await import('../src/view/effects.js');
    const { createModel } = await import('../src/view/models/registry.js');
    await import('../src/view/models/creatures.js'); // rejestracja modelu lisa
    const scene = new THREE.Scene();
    const fx = new Effects(scene);
    fx.foxRun(new THREE.Vector3(-10, 0, 10), new THREE.Vector3(0, 0, 0), createModel);
    expect(fx.particles.length).toBe(1);
    const fox = fx.particles[0].mesh;
    let disposed = 0;
    fox.traverse((o) => o.material?.addEventListener?.('dispose', () => (disposed += 1)));
    for (let i = 0; i < 100; i++) fx.update(0.1, 1); // 10 s > 6 s życia lisa (piórka też zdążą opaść)
    expect(fx.particles.length).toBe(0);
    expect(scene.children.includes(fox)).toBe(false);
    expect(disposed).toBe(0);
  });
});
