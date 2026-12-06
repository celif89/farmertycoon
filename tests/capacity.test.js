// Etap 5.1: pojemność budynków to twardy limit – dla wszystkich gatunków i wszystkich dróg, którymi zwierzę trafia do budynku.
// Błąd z etapu 5: w klatce na 6 miejsc było 26 królików (narodziny nie sprawdzały miejsca).
import { describe, it, expect } from 'vitest';
import { newSim, player, DAY, P, gameData } from './helpers.js';
import { Simulation, serializeSave } from '../src/sim/index.js';
import { findFreeSpot } from '../src/sim/land.js';
import { animalPlaces, capacityOf, usedPlaces, isCoopPlace, freePlaces } from '../src/sim/capacity.js';
import { hatchEggs } from '../src/sim/animals.js';
import { createRabbit, rabbitsIn } from '../src/sim/branches/rabbits.js';
import { createBeast } from '../src/sim/farming/livestock.js';

function farmWith(sim, rungs) {
  const farm = player(sim);
  farm.cash = 20000;
  farm.development.owned.push(...rungs);
  return farm;
}

function build(sim, kind) {
  const farm = player(sim);
  const spot = findFreeSpot(sim.state, sim.data, farm, 1, kind);
  expect(spot).not.toBeNull();
  const r = sim.dispatch({ type: 'build', farmId: P, kind, ...spot });
  expect(r.ok).toBe(true);
  return farm.buildings.at(-1);
}

/** Karmi, poi i sprząta wszystkie budynki co rano (testujemy rozród, nie głód). */
function careEveryDay(sim, farm) {
  sim.on('dayStarted', () => {
    for (const b of farm.buildings) {
      b.water = 1;
      b.dirt = 0;
      b.trough = 1000;
      b.troughQ = 1;
    }
  });
}

/** Sprawdza wszystkie kurniki i budynki: zajęte miejsca ≤ pojemność. */
function expectWithinCapacity(sim) {
  for (const farm of sim.state.farms) {
    for (const place of animalPlaces(sim.data, farm)) {
      const used = usedPlaces(farm, place);
      const cap = capacityOf(sim.data, place);
      if (used > cap) throw new Error(`${farm.id} ${isCoopPlace(place) ? 'kurnik' : place.type} ${place.id}: ${used} > ${cap} (dzień ${sim.day})`);
    }
  }
}

describe('pojemność – króliki', () => {
  it('przez 60 dni klatka nigdy nie ma więcej królików niż miejsc; rozród się wstrzymuje i gracz o tym wie', () => {
    const sim = newSim({ seed: 3 });
    const farm = farmWith(sim, ['rabbits1']);
    const hutch = build(sim, 'hutch');
    for (const sex of ['f', 'm', 'f']) expect(sim.dispatch({ type: 'buyRabbit', farmId: P, breed: 'rabbitGrey', sex }).ok).toBe(true);
    careEveryDay(sim, farm);
    const paused = [];
    const crowded = [];
    sim.on('breedingPaused', (e) => paused.push(e));
    sim.on('placeCrowded', (e) => crowded.push(e));
    sim.on('dayStarted', () => expectWithinCapacity(sim));
    sim.advance(DAY * 60);
    expect(rabbitsIn(farm, hutch.id).length).toBeLessThanOrEqual(capacityOf(sim.data, hutch));
    expect(paused.length).toBeGreaterThan(0);
    expect(paused[0].buildingId).toBe(hutch.id);
    // „ciasno” ostrzega zawczasu (raz, a nie co godzinę)
    expect(crowded.length).toBeGreaterThan(0);
    expect(crowded.length).toBeLessThan(10);
    expect(crowded[0].placeId).toBe(hutch.id);
    expect(farm.holding.length).toBe(0); // nic nie musiało uciekać do kojca – limit działa u źródła
  });

  it('„Oddziel samca” – żadnych nowych ciąż; „Połącz parę” – rozród wraca', () => {
    const sim = newSim({ seed: 5 });
    const farm = farmWith(sim, ['rabbits1', 'rabbits2']);
    const hutch = build(sim, 'hutch');
    expect(sim.dispatch({ type: 'upgradeBuilding', farmId: P, buildingId: hutch.id }).ok).toBe(true);
    for (const sex of ['f', 'm', 'f']) expect(sim.dispatch({ type: 'buyRabbit', farmId: P, breed: 'rabbitGrey', sex }).ok).toBe(true);
    careEveryDay(sim, farm);
    expect(sim.dispatch({ type: 'setBreeding', farmId: P, buildingId: hutch.id, on: false }).ok).toBe(true);
    sim.advance(DAY * 12);
    expect(farm.livestock.some((a) => a.pregnantDays !== null)).toBe(false);
    expect(farm.livestock.filter((a) => a.role === 'kit').length).toBe(0);
    expect(sim.dispatch({ type: 'setBreeding', farmId: P, buildingId: hutch.id, on: true }).ok).toBe(true);
    sim.advance(DAY * 12);
    expect(farm.livestock.filter((a) => a.role === 'kit' || a.ageDays < 20).length).toBeGreaterThan(0);
  });

  it('zakup do pełnej klatki i przeniesienie do pełnej klatki – odmowa', () => {
    const sim = newSim({ seed: 2 });
    const farm = farmWith(sim, ['rabbits1']);
    const h1 = build(sim, 'hutch');
    const cap = capacityOf(sim.data, h1);
    for (let i = 0; i < cap; i++) expect(sim.dispatch({ type: 'buyRabbit', farmId: P, breed: 'rabbitGrey', sex: 'f', buildingId: h1.id }).ok).toBe(true);
    expect(sim.dispatch({ type: 'buyRabbit', farmId: P, breed: 'rabbitGrey', sex: 'f', buildingId: h1.id }).error).toBe('shedFull');
    const h2 = build(sim, 'hutch');
    expect(sim.dispatch({ type: 'buyRabbit', farmId: P, breed: 'rabbitGrey', sex: 'f', buildingId: h2.id }).ok).toBe(true);
    const r = rabbitsIn(farm, h2.id)[0];
    expect(sim.dispatch({ type: 'moveLivestock', farmId: P, animalId: r.id, buildingId: h1.id }).error).toBe('shedFull');
  });
});

describe('pojemność – kury', () => {
  it('pisklęta zajmują miejsca: sklep nie sprzeda kury na miejsce pisklęcia, wylęg daje tylko tyle piskląt, ile miejsc', () => {
    const sim = newSim({ seed: 4 });
    const farm = player(sim);
    const coop = farm.coops[0];
    const cap = capacityOf(sim.data, coop);
    const free = cap - usedPlaces(farm, coop);
    const born = hatchEggs(sim.state, sim.data, farm, Array.from({ length: 40 }, () => ({ fertile: true })), 1, coop.id, null, []);
    expect(born.length).toBe(free);
    expect(usedPlaces(farm, coop)).toBe(cap);
    farm.cash = 1000;
    expect(sim.dispatch({ type: 'buyHen', farmId: P }).error).toBe('coopFull');
    const events = [];
    hatchEggs(sim.state, sim.data, farm, [{ fertile: true }], 1, coop.id, null, events);
    expect(events.some((e) => e.type === 'youngNoRoom' && e.lost === 1)).toBe(true);
  });
});

describe('pojemność – świnie i krowy', () => {
  it('maciora nie zostanie pokryta, gdy w chlewiku nie ma miejsca na najmniejszy miot', () => {
    const sim = newSim({ seed: 6 });
    const farm = farmWith(sim, ['pigs1', 'pigs2', 'pigs3']);
    const sty = build(sim, 'pigsty');
    expect(sim.dispatch({ type: 'buyLivestock', farmId: P, kind: 'sow', buildingId: sty.id }).ok).toBe(true);
    const sow = farm.livestock.find((a) => a.role === 'sow');
    // chlewik poz. 1: 4 miejsca, najmniejszy miot 6 → odmowa
    expect(capacityOf(sim.data, sty)).toBeLessThan(1 + gameData.livestock.pig.litter[0]);
    expect(sim.dispatch({ type: 'breedAnimal', farmId: P, animalId: sow.id }).error).toBe('noRoomForYoung');
    // poród przy braku miejsca: tylu prosiąt, ile się zmieści
    sim.dispatch({ type: 'upgradeBuilding', farmId: P, buildingId: sty.id });
    expect(capacityOf(sim.data, sty)).toBeGreaterThanOrEqual(1 + gameData.livestock.pig.litter[0]);
    sow.pregnantDays = 1;
    for (let i = 0; i < 3; i++) createBeast(sim.state, sim.data, farm, sty.id, { species: 'pig', role: 'fattener', breed: 'whitePig', origin: 'town', weight: 40 });
    careEveryDay(sim, farm);
    const lost = [];
    sim.on('youngNoRoom', (e) => lost.push(e));
    sim.advance(DAY + 10);
    expect(usedPlaces(farm, sty)).toBeLessThanOrEqual(capacityOf(sim.data, sty));
    expect(lost.length).toBe(1);
  });

  it('byk kryje tylko, gdy jest miejsce na cielę; obora nigdy się nie przepełnia', () => {
    const sim = newSim({ seed: 8 });
    const farm = farmWith(sim, ['garden3', 'dairy1', 'dairy2']);
    farm.inventory.hay = 500;
    const shed = build(sim, 'cowshed');
    const cap = capacityOf(sim.data, shed);
    expect(sim.dispatch({ type: 'buyLivestock', farmId: P, kind: 'bull', buildingId: shed.id }).ok).toBe(true);
    for (let i = 0; i < cap - 1; i++) expect(sim.dispatch({ type: 'buyLivestock', farmId: P, kind: 'cow', buildingId: shed.id }).ok).toBe(true);
    careEveryDay(sim, farm);
    const paused = [];
    sim.on('breedingPaused', (e) => paused.push(e));
    sim.on('dayStarted', () => expectWithinCapacity(sim));
    sim.advance(DAY * 20);
    expect(farm.livestock.some((a) => a.pregnantDays !== null)).toBe(false);
    expect(paused.length).toBe(1);
    expect(freePlaces(sim.data, farm, shed)).toBe(0);
  });
});

describe('pojemność – stary zapis z przepełnieniem', () => {
  it('nadwyżka trafia do tymczasowego kojca (bez straty zwierząt); można je sprzedać albo przenieść', () => {
    const sim = newSim({ seed: 9 });
    const farm = farmWith(sim, ['rabbits1']);
    const hutch = build(sim, 'hutch');
    for (let i = 0; i < 26; i++) createRabbit(sim.state, sim.data, farm, hutch.id, { breed: 'rabbitGrey', role: i % 2 ? 'doe' : 'kit', origin: 'born' });
    const save = JSON.parse(serializeSave(sim.state));
    save.version = 6; // zapis sprzed etapu 5.1
    for (const f of save.state.farms) delete f.holding;
    const { sim: loaded } = Simulation.fromSave(JSON.stringify(save), sim.data);
    const f = loaded.farm(P);
    const cap = capacityOf(loaded.data, f.buildings.find((b) => b.id === hutch.id));
    expect(rabbitsIn(f, hutch.id).length).toBe(cap);
    expect(f.holding.length).toBe(26 - cap);
    expect(f.holdingNotice).toBe(26 - cap);
    // kojec: przeniesienie do nowej klatki i sprzedaż reszty
    const h2 = (() => {
      const spot = findFreeSpot(loaded.state, loaded.data, f, 1, 'hutch');
      expect(loaded.dispatch({ type: 'build', farmId: P, kind: 'hutch', ...spot }).ok).toBe(true);
      return f.buildings.at(-1);
    })();
    const first = f.holding[0].animal.id;
    expect(loaded.dispatch({ type: 'holdingPlace', farmId: P, animalId: first, placeId: h2.id }).ok).toBe(true);
    expect(rabbitsIn(f, h2.id).some((a) => a.id === first)).toBe(true);
    const cash = f.cash;
    const r = loaded.dispatch({ type: 'holdingSell', farmId: P, all: true });
    expect(r.ok).toBe(true);
    expect(f.holding.length).toBe(0);
    expect(f.cash).toBeGreaterThan(cash);
    expect(loaded.dispatch({ type: 'holdingSell', farmId: P, all: true }).error).toBe('holdingEmpty');
  });
});

describe('pojemność – wszystkie starty i boty (60 dni)', () => {
  for (const start of ['kurnik', 'ogrodek', 'swinka', 'pasieka']) {
    it(`start ${start}: żaden kurnik ani budynek nie ma więcej zwierząt niż miejsc, kojec pusty`, () => {
      const sim = Simulation.newGame({ seed: 21, start, code: 'POJEM1', rivals: 'classic' }, gameData, { autopilot: { farmId: P, profile: 'allround' } });
      let held = 0;
      sim.on('holdingPen', (e) => { held += e.count; });
      for (let d = 0; d < 60; d++) {
        sim.advance(DAY);
        expectWithinCapacity(sim);
      }
      expect(held).toBe(0);
      for (const f of sim.state.farms) expect(f.holding.length).toBe(0);
    });
  }
});
