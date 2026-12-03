// Testy błędów zgłoszonych po etapie 2.
import { describe, it, expect } from 'vitest';
import { calendarOf } from '../src/sim/index.js';
import { queuePoint, stepTowards, StuckWatch, separate, clampToMap } from '../src/view/henNav.js';
import { angleDamp, wrapAngle } from '../src/view/rand.js';
import { newSim, gameData, DAY } from './helpers.js';

describe('kury nie kręcą się przed kurnikiem', () => {
  // Mini-symulacja tego, co robi widok: kury idą do kurnika przez kolejkę i rampę, rozpychają się na wybiegu.
  // Odtworzenie błędu: jedna kura dziobie (stoi) tuż przy rampie, a pozostałe wieczorem idą do kurnika.
  // Dawniej idące kury były od niej odpychane i krążyły wokół wejścia bez końca.
  function simulate({ useQueue, n = 6, seconds = 30 }) {
    const bottom = { x: 0, z: 2 };
    const top = { x: 0, z: 0.4 };
    const dir = { x: 0, z: 1 };
    const blocker = { pos: { x: 0.05, z: 2.1 }, coopId: 'c', busy: false, pinned: true };
    const hens = Array.from({ length: n }, (_, i) => ({ pos: { x: Math.cos(i) * 4, z: 6 + Math.sin(i) * 3 }, coopId: 'c', inside: false, busy: useQueue, watch: new StuckWatch() }));
    hens.forEach((h, i) => (h.path = [...(useQueue ? [queuePoint(bottom, dir, i)] : []), bottom, top]));
    const dt = 1 / 30;
    let jumps = 0;
    for (let t = 0; t < seconds; t += dt) {
      for (const h of hens) {
        if (h.inside) continue;
        const target = h.path[0];
        const before = Math.hypot(target.x - h.pos.x, target.z - h.pos.z);
        const s = stepTowards(h.pos, target, 0.9, dt, useQueue ? undefined : 0.001);
        h.pos.x = s.x;
        h.pos.z = s.z;
        if (s.arrived) {
          h.path.shift();
          h.watch.reset();
          if (!h.path.length) h.inside = true;
        } else if (useQueue && h.watch.update(before, dt)) {
          h.inside = true; // „przeskok” do środka po utknięciu
          jumps += 1;
        }
      }
      separate([blocker, ...hens.filter((h) => !h.inside)]);
      blocker.pos = { x: 0.05, z: 2.1 }; // dziobiąca kura stoi w miejscu
    }
    return { inside: hens.filter((h) => h.inside).length, jumps };
  }

  it('stary sposób (wszystkie do jednego punktu + rozpychanie) zostawia kury na zewnątrz', () => {
    expect(simulate({ useQueue: false }).inside).toBeLessThan(6);
  });

  it('kolejka przy rampie: wszystkie kury wchodzą, bez przeskakiwania', () => {
    const r = simulate({ useQueue: true });
    expect(r.inside).toBe(6);
    expect(r.jumps).toBe(0);
  });

  it('wykrywanie utknięcia: kura, która nie może dojść, po chwili przeskakuje', () => {
    const w = new StuckWatch(2.5);
    let stuck = false;
    for (let t = 0; t < 4 && !stuck; t += 0.1) stuck = w.update(3, 0.1); // odległość się nie zmienia
    expect(stuck).toBe(true);
    // w pauzie (dt = 0) nie uznajemy utknięcia
    const p = new StuckWatch(2.5);
    for (let t = 0; t < 100; t++) expect(p.update(3, 0)).toBe(false);
  });
});

describe('brak zawieszeń (lis, pozycje, kąty)', () => {
  it('1000 zdarzeń „lis” z różnymi ziarnami – bez błędu i bez zawieszenia', () => {
    const t0 = Date.now();
    for (let seed = 1; seed <= 1000; seed++) {
      const sim = newSim({ seed });
      sim.forceEvent('fox', 'farm' + ((seed % 3) + 1));
      sim.advance(30);
      for (const f of sim.state.farms) for (const a of f.animals) expect(Number.isFinite(a.ageDays)).toBe(true);
    }
    expect(Date.now() - t0).toBeLessThan(20000);
  });

  it('kąty: ogromne i niepoprawne wartości nie powodują nieskończonej pętli', () => {
    expect(Number.isFinite(angleDamp(1e18, 0, 5, 0.016))).toBe(true);
    expect(Number.isFinite(angleDamp(-1e300, 1e300, 5, 0.016))).toBe(true);
    expect(angleDamp(NaN, 1, 5, 0.016)).not.toBeNaN();
    expect(wrapAngle(Infinity)).toBe(0);
    expect(Math.abs(wrapAngle(7 * Math.PI))).toBeCloseTo(Math.PI);
  });

  it('pozycje poza mapą i NaN są przycinane', () => {
    const p = { x: 500, z: -500 };
    clampToMap(p, 100);
    expect(p).toEqual({ x: 100, z: -100 });
    const q = { x: NaN, z: 3 };
    expect(clampToMap(q, 100, { x: 1, z: 2 })).toBe(false);
    expect(q).toEqual({ x: 1, z: 2 });
    expect(stepTowards({ x: 0, z: 0 }, { x: NaN, z: 0 }, 1, 0.1).arrived).toBe(true);
  });
});

describe('zdarzenia tylko w dozwolonych porach roku', () => {
  it('3 lata gry z częstymi zdarzeniami: każde zdarzenie w swojej porze', () => {
    const sim = newSim({ seed: 5, events: true });
    sim.state.settings.difficulty.params.eventFrequency = 4;
    const bad = [];
    let count = 0;
    sim.on('eventHappened', (e) => {
      const def = gameData.events.defs[e.defId];
      const season = calendarOf(sim.state.time.minute, gameData).season.id;
      count += 1;
      if (def.seasons && !def.seasons.includes(season)) bad.push(`${e.defId}@${season}`);
    });
    sim.advance(3 * 4 * gameData.balance.time.daysPerSeason * DAY);
    expect(count).toBeGreaterThan(50);
    expect(bad).toEqual([]);
  });

  it('mróz zapowiedziany ostatniego dnia zimy nie przychodzi wiosną', () => {
    const sim = newSim({ events: true });
    const d = gameData.balance.time.daysPerSeason;
    // przewijamy do wieczoru ostatniego dnia zimy i ręcznie planujemy mróz na jutro
    sim.advance((4 * d - 1) * DAY + 20 * 60 - sim.state.time.minute);
    sim.state.events.scheduled.push({ id: 'evX', defId: 'frost', farmId: null, fireAt: sim.state.time.minute + 26 * 60 });
    let frost = false;
    sim.on('eventHappened', (e) => e.defId === 'frost' && calendarOf(sim.state.time.minute, gameData).season.id !== 'winter' && (frost = true));
    sim.advance(2 * DAY);
    expect(calendarOf(sim.state.time.minute, gameData).season.id).toBe('spring');
    expect(frost).toBe(false);
  });
});
