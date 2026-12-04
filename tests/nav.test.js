// Etap 4.1: ścieżki zwierząt i pojazdów – sieć dróg, bramy, drzwi, gęsiego, dojazd ciągnika.
import { describe, it, expect } from 'vitest';
import { newSim, player, advanceTo, DAY, P, setLevel } from './helpers.js';
import { findFreeSpot, plotOwner } from '../src/sim/land.js';
import { roadGraph, roadPath, nearestRoad, roadWidth } from '../src/sim/nav/roads.js';
import { shedSite, plotFence, parkSpot, plotGate } from '../src/sim/nav/sites.js';
import { animalRoute } from '../src/sim/nav/animals.js';
import { segmentsCross, segmentHitsRect, inRect, grow } from '../src/sim/nav/geom.js';
import { yardObstacles } from '../src/sim/nav/yard.js';
import { driveRoute } from '../src/sim/farming/work.js';
import { herdCounts } from '../src/sim/farming/herd.js';
import { minuteOfDay } from '../src/sim/time.js';

function richFarm(sim, level = 14) {
  const farm = player(sim);
  setLevel(farm, level);
  farm.cash = 50000;
  return farm;
}

function build(sim, kind, opts = {}, level = 1) {
  const farm = player(sim);
  const spot = findFreeSpot(sim.state, sim.data, farm, level, kind, opts);
  expect(spot).not.toBeNull();
  const r = sim.dispatch({ type: 'build', farmId: P, kind, ...spot });
  expect(r.ok).toBe(true);
  return farm.buildings.at(-1);
}

function buyPlot(sim, plotId) {
  sim.state.land.owners[plotId] = P;
  return plotId;
}

/** Wszystkie „płoty”: płoty działek (z bramą) i wybiegów (z bramą). */
function allFences(sim) {
  const out = [];
  for (const id of Object.keys(sim.data.map.plots)) out.push(...plotFence(sim.data, id).map((s) => ({ s, what: `płot ${id}` })));
  for (const f of sim.state.farms) {
    for (const b of f.buildings ?? []) {
      if (b.type !== 'cowshed' && b.type !== 'pigsty') continue;
      const site = shedSite(sim.data, b);
      out.push(...site.fence().map((s) => ({ s, what: `wybieg ${b.id}` })));
      out.push(...site.walls().map((s) => ({ s, what: `ściana ${b.id}` })));
    }
  }
  return out;
}

function crossings(pts, fences) {
  const bad = [];
  for (let i = 1; i < pts.length; i++) {
    for (const f of fences) if (segmentsCross(pts[i - 1], pts[i], f.s[0], f.s[1])) bad.push({ i, what: f.what, a: pts[i - 1], b: pts[i] });
  }
  return bad;
}

/** Krowy z oborą i łąką – gotowe do chodzenia na pastwisko. */
function dairyFarm(sim, cows = 10) {
  const farm = richFarm(sim);
  const plot = 'p_e2';
  buyPlot(sim, plot);
  buyPlot(sim, 'p_n2');
  expect(sim.dispatch({ type: 'setMeadow', farmId: P, plotId: plot }).ok).toBe(true);
  const shed = build(sim, 'cowshed', { plots: ['p_n2'] }, 3);
  expect(sim.dispatch({ type: 'upgradeBuilding', farmId: P, buildingId: shed.id }).ok).toBe(true);
  expect(sim.dispatch({ type: 'upgradeBuilding', farmId: P, buildingId: shed.id }).ok).toBe(true);
  for (let i = 0; i < cows; i++) expect(sim.dispatch({ type: 'buyLivestock', farmId: P, kind: 'cow', breed: 'polishRed', buildingId: shed.id }).ok).toBe(true);
  const pigsty = build(sim, 'pigsty', { plots: ['p_n2'] });
  for (let i = 0; i < 3; i++) sim.dispatch({ type: 'buyLivestock', farmId: P, kind: 'piglet', breed: 'pulawska', buildingId: pigsty.id });
  return { farm, shed, pigsty, plot };
}

/** Krok symulacji z „wypasem” – krowy chcą na łąkę (normalnie ustala to północ z trawy). */
function stepGrazing(sim, minutes) {
  for (let i = 0; i < minutes; i++) {
    sim.step();
    for (const a of player(sim).livestock) {
      if (a.species === 'cow') a.activity = 'pasture';
      a.sickUntil = 0; // test ruchu: chore zwierzę zostaje w budynku, więc wyłączamy choroby
    }
    for (const m of player(sim).meadows) m.grass = 1;
  }
}

describe('sieć dróg', () => {
  it('każda brama działki ma węzeł drogi i z każdej da się dojechać do miasteczka', () => {
    const sim = newSim();
    const g = roadGraph(sim.data);
    for (const [id, plot] of Object.entries(sim.data.map.plots)) {
      expect(plot.gate.road, id).toBeTruthy();
      expect(g.nodes.has(plot.gate.road), id).toBe(true);
      expect(roadPath(sim.data, plot.gate.road, g.town), id).not.toBeNull();
      // węzeł bramy leży tuż przed bramą
      const n = g.nodes.get(plot.gate.road);
      expect(Math.hypot(n.x - plot.gate.x, n.z - plot.gate.z), id).toBeLessThan(1);
    }
  });

  it('drogi nie przecinają działek (poza wjazdem przez bramę)', () => {
    const sim = newSim();
    const g = roadGraph(sim.data);
    for (const e of g.edges) {
      for (const [id, plot] of Object.entries(sim.data.map.plots)) {
        const a = g.nodes.get(e.a);
        const b = g.nodes.get(e.b);
        expect(segmentHitsRect(a, b, grow(plot.rect, -0.5)), `${e.a}-${e.b} przez ${id}`).toBe(false);
      }
    }
  });
});

describe('ciągnik jeździ drogami', () => {
  it('każdy zagon na każdej działce ma osiągalny wjazd, a trasa leży na drogach, podwórku albo zagonie docelowym', () => {
    const sim = newSim();
    const farm = richFarm(sim);
    farm.machines.tractor = { model: 'old', condition: 1, tools: {} };
    const plots = Object.keys(sim.data.map.plots).filter((id) => !sim.data.map.plots[id].home && !plotOwner(sim.state, id));
    for (const id of plots) buyPlot(sim, id);
    for (const id of plots) expect(sim.dispatch({ type: 'layoutField', farmId: P, plotId: id }).ok, id).toBe(true);
    expect(farm.beds.length).toBeGreaterThan(50);
    const home = parkSpot(sim.state, sim.data, farm);
    let checked = 0;
    for (const bed of farm.beds) {
      const t = { action: 'plow', method: 'machine', bedId: bed.id };
      const r = driveRoute(sim.state, sim.data, farm, t, home);
      expect(r, bed.id).not.toBeNull();
      expect(r.blocked, `${bed.id} na ${bed.plotId}`).toBe(false);
      const others = yardObstacles(sim.state, sim.data, bed.plotId, [bed.id]).map((o) => grow(o.rect, -0.25));
      const homeObstacles = yardObstacles(sim.state, sim.data, farm.plotId).map((o) => grow(o.rect, -0.25));
      for (const p of r.pts) {
        const onRoad = nearestRoad(sim.data, p);
        const road = onRoad.dist <= roadWidth(sim.data, onRoad.kind) / 2 + 0.9;
        const inTarget = inRect(p, sim.data.map.plots[bed.plotId].rect) && !others.some((o) => inRect(p, o));
        const inHome = inRect(p, sim.data.map.plots[farm.plotId].rect) && !homeObstacles.some((o) => inRect(p, o));
        expect(road || inTarget || inHome, `${bed.id}: punkt ${p.x.toFixed(1)},${p.z.toFixed(1)} poza drogą`).toBe(true);
      }
      // przez płot tylko bramą
      expect(crossings(r.pts, allFences(sim)), bed.id).toEqual([]);
      checked++;
    }
    expect(checked).toBe(farm.beds.length);
  });

  it('dalsze pole = dłuższy dojazd; ciągnik wraca na podwórko po pracy', () => {
    const sim = newSim();
    const farm = richFarm(sim);
    sim.dispatch({ type: 'buyMachine', farmId: P, kind: 'tractor', model: 'old' });
    farm.machines.tractor ??= { model: 'old', condition: 1 };
    farm.machines.tools = { ...(farm.machines.tools ?? {}), plow: true };
    farm.inventory.fuel = 100;
    buyPlot(sim, 'p_s1');
    buyPlot(sim, 'p_ne');
    sim.dispatch({ type: 'layoutField', farmId: P, plotId: 'p_s1' });
    sim.dispatch({ type: 'layoutField', farmId: P, plotId: 'p_ne' });
    const home = parkSpot(sim.state, sim.data, farm);
    const near = farm.beds.find((b) => b.plotId === 'p_s1');
    const far = farm.beds.find((b) => b.plotId === 'p_ne');
    const rn = driveRoute(sim.state, sim.data, farm, { bedId: near.id }, home);
    const rf = driveRoute(sim.state, sim.data, farm, { bedId: far.id }, home);
    expect(rf.m.length).toBeGreaterThan(rn.m.length);
    // praca: dojazd liczy się w czasie zadania
    advanceTo(sim, 8);
    expect(sim.dispatch({ type: 'fieldWork', farmId: P, bedIds: [far.id], action: 'plow', method: 'machine' }).ok).toBe(true);
    sim.step();
    sim.step();
    const t = farm.work.queue[0];
    expect(t.status).toBe('running');
    expect(t.travel).toBeGreaterThan(5);
    const startMin = sim.state.time.minute;
    for (let i = 0; i < 600 && farm.work.queue.length; i++) sim.step();
    expect(farm.work.queue.length).toBe(0);
    const took = sim.state.time.minute - startMin;
    expect(took).toBeGreaterThanOrEqual(t.travel);
    expect(far.soil).toBe('plowed');
    // po pracy wraca do domu
    expect(farm.machines.tractor.trip || farm.machines.tractor.at).toBeTruthy();
    for (let i = 0; i < 400 && (farm.machines.tractor.trip || farm.machines.tractor.at); i++) sim.step();
    expect(farm.machines.tractor.at).toBeNull();
    expect(farm.machines.tractor.trip).toBeNull();
  });
});

describe('krowy i świnie chodzą ścieżkami', () => {
  it('trasy zwierząt nie przecinają żadnego płotu poza bramą (wybieg, podwórko, łąka)', () => {
    const sim = newSim();
    const { farm, plot } = dairyFarm(sim, 10);
    const fences = allFences(sim);
    for (const a of farm.livestock) {
      const places = a.species === 'cow' ? ['inside', 'pen', 'meadow'] : ['inside', 'pen'];
      for (const from of places) {
        for (const to of places) {
          if (from === to) continue;
          const r = animalRoute(sim.state, sim.data, farm, a, from, to, plot);
          expect(r.blocked, `${a.id} ${from}→${to}`).toBe(false);
          expect(crossings(r.pts, fences), `${a.id} ${from}→${to}`).toEqual([]);
          // nie przez cudze budynki ani kurniki (własny budynek: tylko przez drzwi)
          const solid = yardObstacles(sim.state, sim.data, 'p_n2').filter((o) => o.id !== a.buildingId).map((o) => grow(o.rect, -0.1));
          for (let i = 1; i < r.pts.length; i++) {
            for (const s of solid) expect(segmentHitsRect(r.pts[i - 1], r.pts[i], s), `${a.id} ${from}→${to} przez budynek`).toBe(false);
          }
        }
      }
    }
  });

  it('o północy wszystkie zwierzęta są w budynkach, rano wychodzą, latem krowy idą na łąkę gęsiego', () => {
    const sim = newSim();
    const { farm, shed, plot } = dairyFarm(sim, 10);
    // lato: przewijamy do 2. pory roku
    const dps = sim.data.balance.time.daysPerSeason;
    sim.state.time.minute = dps * DAY + 23 * 60;
    sim.state.weather.today = { type: 'sun' };
    for (const a of farm.livestock) {
      a.place = 'inside';
      a.trip = null;
    }
    for (let day = 0; day < 3; day++) {
      // do północy
      while (minuteOfDay(sim.state.time.minute, sim.data) !== 0) stepGrazing(sim, 1);
      for (const a of farm.livestock) {
        expect(a.place, `${a.name} o północy`).toBe('inside');
        expect(a.trip).toBeNull();
      }
      sim.state.weather.today = { type: 'sun' };
      // rano wychodzą: o 10:00 krowy na łące albo w drodze, świnie na wybiegu
      stepGrazing(sim, 10 * 60);
      for (const a of farm.livestock) {
        if (a.species === 'cow') expect(a.trip?.to ?? a.place, `${a.name} ${JSON.stringify(farm.meadows)} ${sim.state.weather.today.type} ${a.activity} ${a.role}`).toBe('meadow');
        else expect(a.place, a.name).toBe('pen');
      }
      const counts = herdCounts(farm, shed.id);
      expect(counts.inside).toBe(0);
      // gęsiego: starty przejść co najmniej co passGapMin
      stepGrazing(sim, 9 * 60);
      const starts = farm.livestock.filter((a) => a.buildingId === shed.id && a.trip).map((a) => a.trip.start).sort((x, y) => x - y);
      for (let i = 1; i < starts.length; i++) expect(starts[i] - starts[i - 1]).toBeGreaterThanOrEqual(sim.data.livestock.movement.passGapMin);
      stepGrazing(sim, 5 * 60 - 1);
    }
    expect(plot).toBe('p_e2');
  });

  it('pełna obora: wszyscy wchodzą przed zmrokiem, nikt nie utyka w drzwiach', () => {
    const sim = newSim();
    const { farm, shed } = dairyFarm(sim, 10);
    expect(farm.livestock.filter((a) => a.buildingId === shed.id).length).toBe(10);
    sim.state.weather.today = { type: 'sun' };
    advanceTo(sim, 12);
    for (const a of farm.livestock) {
      a.place = 'pen';
      a.trip = null;
      a.activity = 'barn';
    }
    // wieczorem – kolejka przez drzwi
    advanceTo(sim, 21.5);
    for (const a of farm.livestock) {
      expect(a.place, a.name).toBe('inside');
      expect(a.trip).toBeNull();
    }
    // każde przejście przez drzwi o innej minucie
    const ends = new Set();
    advanceTo(sim, 12);
    advanceTo(sim, 20);
    for (const a of farm.livestock.filter((x) => x.buildingId === shed.id)) if (a.trip) ends.add(a.trip.start);
    expect(ends.size).toBe(farm.livestock.filter((x) => x.buildingId === shed.id && x.trip).length);
  });

  it('zimą zwierzęta wychodzą tylko w południe na wybieg (nie na łąkę), w burzę zostają w środku', () => {
    const sim = newSim();
    const { farm } = dairyFarm(sim, 4);
    const dps = sim.data.balance.time.daysPerSeason;
    sim.state.time.minute = 3 * dps * DAY + 8 * 60;
    sim.state.weather.today = { type: 'cloudy' };
    stepGrazing(sim, 4 * 60 + 30); // 12:30
    for (const a of farm.livestock) expect(a.trip?.to ?? a.place).toBe('pen');
    stepGrazing(sim, 3 * 60); // 15:30
    for (const a of farm.livestock) expect(a.trip?.to ?? a.place).toBe('inside');
    // burza latem
    sim.state.time.minute = dps * DAY + 11 * 60;
    for (const a of farm.livestock) {
      a.place = 'pen';
      a.trip = null;
    }
    sim.state.weather.today = { type: 'storm' };
    stepGrazing(sim, 60);
    for (const a of farm.livestock) expect(a.trip?.to ?? a.place).toBe('inside');
  });

  it('brama działki i brama wybiegu: przejście na łąkę prowadzi przez obie', () => {
    const sim = newSim();
    const { farm, plot } = dairyFarm(sim, 2);
    const cow = farm.livestock.find((a) => a.species === 'cow');
    const r = animalRoute(sim.state, sim.data, farm, cow, 'inside', 'meadow', plot);
    const site = shedSite(sim.data, farm.buildings.find((b) => b.id === cow.buildingId));
    const near = (p, q, d = 1.2) => r.pts.some((x) => Math.hypot(x.x - p.x, x.z - p.z) < d) || q;
    expect(near(site.door)).toBe(true);
    expect(near(site.gate)).toBe(true);
    expect(near(plotGate(sim.data, 'p_n2').at, false)).toBe(true);
    expect(near(plotGate(sim.data, plot).at, false)).toBe(true);
  });
});
