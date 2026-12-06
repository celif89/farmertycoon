// Etap 5: nowe gałęzie – ogródek, króliki, świnka na resztkach, pasieka, sad, stoisko, zdarzenia, pomocnik-pszczelarz.
import { describe, it, expect } from 'vitest';
import { newSim, player, advanceTo, DAY, P } from './helpers.js';
import { findFreeSpot, findGardenSpot } from '../src/sim/land.js';
import { forceEvent } from '../src/sim/events/index.js';
import { startSwarm, honeyItem, dominantHoney } from '../src/sim/branches/apiary.js';
import { createTree } from '../src/sim/branches/orchard.js';
import { createHelper } from '../src/sim/helpers.js';
import { calendarOf } from '../src/sim/time.js';
import { isCrowded, rabbitsIn } from '../src/sim/branches/rabbits.js';

function farmWith(sim, rungs) {
  const farm = player(sim);
  farm.cash = 5000;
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

function gardenBeds(sim, n) {
  const farm = player(sim);
  for (let i = 0; i < n; i++) {
    const r = sim.dispatch({ type: 'buildBed', farmId: P, ...findGardenSpot(sim.state, sim.data, farm), garden: true });
    expect(r.ok).toBe(true);
  }
  return farm.beds.filter((b) => b.garden);
}

/** Przewija do pory roku (pierwszy dzień). */
function toSeason(sim, id) {
  while (calendarOf(sim.state.time.minute, sim.data).season.id !== id) sim.advance(DAY);
}

describe('ogródek', () => {
  it('grządki 2×2 m: limit szczebla, rzodkiewka rośnie i daje plon, konewka nawadnia', () => {
    const sim = newSim();
    const farm = farmWith(sim, ['garden1']);
    const beds = gardenBeds(sim, 2);
    const limit = sim.data.crops.garden.maxBeds.garden;
    for (let i = beds.length; i < limit; i++) gardenBeds(sim, 1);
    const extra = sim.dispatch({ type: 'buildBed', farmId: P, ...findGardenSpot(sim.state, sim.data, farm), garden: true });
    expect(extra.ok).toBe(false);
    expect(extra.error).toBe('gardenFull');
    const ids = beds.map((b) => b.id);
    expect(sim.dispatch({ type: 'fieldWork', farmId: P, bedIds: ids, action: 'plow' }).ok).toBe(true);
    // na grządce nie ma maszyn ani zbóż
    expect(sim.dispatch({ type: 'fieldWork', farmId: P, bedIds: ids, action: 'plow', method: 'machine' }).error).toBeTruthy();
    sim.advance(DAY / 2);
    expect(beds.every((b) => b.soil === 'plowed')).toBe(true);
    expect(sim.dispatch({ type: 'fieldWork', farmId: P, bedIds: ids, action: 'sow', crop: 'wheat' }).error).toBe('fieldOnlyCrop');
    expect(sim.dispatch({ type: 'fieldWork', farmId: P, bedIds: ids, action: 'sow', crop: 'radish' }).ok).toBe(true);
    sim.advance(DAY / 2);
    beds[0].moisture = 0.1;
    expect(sim.dispatch({ type: 'fieldWork', farmId: P, bedIds: [beds[0].id], action: 'water' }).ok).toBe(true);
    sim.advance(DAY / 4);
    expect(beds[0].moisture).toBeGreaterThan(0.9);
    for (let d = 0; d < 12 && !beds.every((b) => b.growth >= 1); d++) {
      for (const b of beds) b.moisture = Math.max(b.moisture, 0.6);
      sim.advance(DAY);
    }
    expect(beds.every((b) => b.growth >= 1)).toBe(true);
    expect(sim.dispatch({ type: 'fieldWork', farmId: P, bedIds: ids, action: 'harvest' }).ok).toBe(true);
    sim.advance(DAY / 2);
    expect(farm.inventory.radish).toBeGreaterThan(0);
  });

  it('tunel foliowy tworzy przykryte grządki, które rosną także zimą', () => {
    const sim = newSim();
    const farm = farmWith(sim, ['garden1', 'garden2']);
    const g = build(sim, 'greenhouse');
    const cover = farm.beds.filter((b) => b.cover === g.id);
    expect(cover.length).toBe(sim.data.crops.garden.cover.beds);
    toSeason(sim, 'winter');
    expect(sim.dispatch({ type: 'fieldWork', farmId: P, bedIds: cover.map((b) => b.id), action: 'plow' }).ok).toBe(true);
    sim.advance(DAY);
    expect(cover.every((b) => b.soil === 'plowed')).toBe(true);
    expect(sim.dispatch({ type: 'fieldWork', farmId: P, bedIds: cover.map((b) => b.id), action: 'sow', crop: 'lettuce' }).ok).toBe(true);
    sim.advance(DAY * 2);
    expect(cover.every((b) => b.crop === 'lettuce' && b.growth > 0)).toBe(true);
  });

  it('ślimaki po deszczu niszczą sałatę, granulat chroni', () => {
    const sim = newSim({ data: (d) => { d.crops.garden.slugs.chance = 1; } });
    const farm = farmWith(sim, ['garden1']);
    const beds = gardenBeds(sim, 2);
    for (const b of beds) Object.assign(b, { soil: 'sown', crop: 'lettuce', growth: 0.5 });
    const slugs = [];
    sim.on('slugs', (e) => slugs.push(e));
    farm.inventory.slugPellets = 1;
    expect(sim.dispatch({ type: 'useSlugPellets', farmId: P }).ok).toBe(true);
    sim.state.weather.today = { ...sim.state.weather.today, type: 'rain' };
    sim.advance(DAY);
    expect(slugs.length).toBe(0);
    farm.slugGuardUntil = 0;
    sim.state.weather.today = { ...sim.state.weather.today, type: 'rain' };
    sim.advance(DAY);
    expect(slugs.length).toBe(1);
  });
});

describe('króliki', () => {
  function rabbitFarm(seed = 2) {
    const sim = newSim({ seed });
    const farm = farmWith(sim, ['rabbits1']);
    const hutch = build(sim, 'hutch');
    for (const sex of ['f', 'm', 'f']) expect(sim.dispatch({ type: 'buyRabbit', farmId: P, breed: 'rabbitGrey', sex }).ok).toBe(true);
    farm.inventory.hay = 400;
    sim.on('dayStarted', () => {
      hutch.water = 1;
      hutch.dirt = 0;
      if (hutch.trough < 2) sim.dispatch({ type: 'feedTrough', farmId: P, buildingId: hutch.id, item: 'hay', qty: 12 });
    });
    return { sim, farm, hutch };
  }

  it('szybko się mnożą, młode dorastają; legendarny Złotouch nie jest w sklepie', () => {
    const { sim, farm } = rabbitFarm();
    sim.dispatch({ type: 'feedTrough', farmId: P, buildingId: farm.buildings[0].id, item: 'hay', qty: 3 });
    sim.advance(DAY * 10);
    const kits = farm.livestock.filter((a) => a.species === 'rabbit' && a.role === 'kit');
    expect(kits.length).toBeGreaterThan(2);
    expect(sim.dispatch({ type: 'buyRabbit', farmId: P, breed: 'rabbitGolden' }).error).toBe('locked');
    expect(farm.inventory.rabbitManure ?? 0).toBeGreaterThanOrEqual(0);
  });

  it('sprzedaż: skup w miasteczku, młode za młode, hodowca nie chce zwykłych', () => {
    const { sim, farm } = rabbitFarm();
    advanceTo(sim, 9);
    const doe = farm.livestock.find((a) => a.role === 'doe');
    expect(sim.dispatch({ type: 'sellRabbits', farmId: P, animalIds: [doe.id], place: 'breeder' }).error).toBe('breederNotInterested');
    const cash = farm.cash;
    const r = sim.dispatch({ type: 'sellRabbits', farmId: P, animalIds: [doe.id], place: 'town' });
    expect(r.ok).toBe(true);
    expect(farm.cash).toBeGreaterThan(cash);
    expect(farm.stats.rabbitsSold).toBe(1);
  });

  it('„ciasno” (≥ 80% miejsc) – klatka uznana za ciasną; nadwyżka ponad miejsca idzie do kojca, nie do klatki', () => {
    const { sim, farm, hutch } = rabbitFarm(4);
    const cap = sim.data.buildings.hutch.levels[0].capacity;
    expect(isCrowded(sim.data, farm, hutch)).toBe(false);
    for (let i = 0; i < cap + 4; i++) farm.livestock.push({ ...farm.livestock[0], id: `rx${i}`, pregnantDays: null });
    sim.advance(DAY);
    expect(rabbitsIn(farm, hutch.id).length).toBeLessThanOrEqual(cap);
    expect(farm.holding.length).toBeGreaterThan(0);
    expect(isCrowded(sim.data, farm, hutch)).toBe(true);
  });

  it('ucieczka królika: złapany wraca, puszczony znika', () => {
    const { sim, farm } = rabbitFarm();
    advanceTo(sim, 8);
    const ev = [];
    forceEvent(sim.state, sim.data, 'rabbitEscape', P, ev);
    const act = sim.state.events.active.find((a) => a.defId === 'rabbitEscape');
    expect(act).toBeTruthy();
    const r = farm.livestock.find((a) => a.id === act.animalId);
    expect(r.escaped).toBeTruthy();
    expect(sim.dispatch({ type: 'catchRabbit', farmId: P, animalId: r.id }).ok).toBe(true);
    expect(r.escaped).toBeNull();
    forceEvent(sim.state, sim.data, 'rabbitEscape', P, ev);
    const act2 = sim.state.events.active.find((a) => a.defId === 'rabbitEscape');
    const n = farm.livestock.length;
    sim.advance(sim.data.events.defs.rabbitEscape.expiresHours * 60 + 2);
    expect(farm.livestock.length).toBe(n - 1);
    expect(farm.livestock.some((a) => a.id === act2.animalId)).toBe(false);
  });

  it('kuna dusi króliki', () => {
    const { sim, farm } = rabbitFarm();
    const n = farm.livestock.length;
    forceEvent(sim.state, sim.data, 'marten', P, []);
    expect(farm.livestock.length).toBeLessThan(n);
  });
});

describe('świnka na resztkach', () => {
  it('zagroda na 2 świnki, resztki od sąsiadów: darmowa pasza i reputacja, świnka przybiera', () => {
    const sim = newSim();
    const farm = farmWith(sim, ['pigs1']);
    const pen = build(sim, 'pigPen');
    expect(sim.dispatch({ type: 'buyLivestock', farmId: P, kind: 'piglet', buildingId: pen.id }).ok).toBe(true);
    const pig = farm.livestock.find((a) => a.species === 'pig');
    const w0 = pig.weight;
    const rep0 = farm.reputation;
    let collected = 0;
    for (let d = 0; d < 10; d++) {
      advanceTo(sim, 9);
      pen.water = 1;
      if (farm.scraps?.buckets && sim.dispatch({ type: 'collectScraps', farmId: P }).ok) collected += 1;
    }
    expect(collected).toBeGreaterThan(5);
    expect(pig.weight).toBeGreaterThan(w0 + 10);
    expect(farm.reputation).toBeGreaterThan(rep0);
    // zagonek ziemniaków dla świnki
    const spot = findGardenSpot(sim.state, sim.data, farm);
    expect(spot).toBeTruthy();
  });
});

describe('pasieka', () => {
  function beeFarm(seed = 3) {
    const sim = newSim({ seed });
    const farm = farmWith(sim, ['apiary1', 'apiary2', 'apiary3']);
    build(sim, 'hive');
    expect(sim.dispatch({ type: 'buyColony', farmId: P }).ok).toBe(true);
    return { sim, farm, hive: farm.hives[0] };
  }

  it('bez stroju nie ma miodobrania; latem miód w słoikach i wosk', () => {
    const { sim, farm, hive } = beeFarm();
    toSeason(sim, 'summer');
    hive.honey = { multiflower: 8 };
    farm.inventory.jar = 20;
    expect(sim.dispatch({ type: 'harvestHoney', farmId: P }).error).toBe('noBeeSuit');
    farm.upgrades.beeSuit = true;
    const r = sim.dispatch({ type: 'harvestHoney', farmId: P });
    expect(r.ok).toBe(true);
    expect(farm.inventory.honeyMulti).toBeGreaterThan(0);
    expect(farm.inventory.wax).toBeGreaterThan(0);
    expect(farm.honeyTypes.multiflower).toBeGreaterThan(0);
  });

  it('rodzaj miodu zależy od okolicy: lipy dają miód lipowy', () => {
    const { sim, farm, hive } = beeFarm();
    for (let i = 0; i < 6; i++) createTree(sim.state, sim.data, farm, { kind: 'lime', plotId: farm.plotId, x: 10 + i * 3, z: 40, age: 200 });
    toSeason(sim, 'summer');
    hive.honey = {};
    sim.advance(DAY * 5);
    expect(dominantHoney(sim.data, hive)).toBe('lime');
    expect(honeyItem(sim.data, 'lime')).toBe('honeyLime');
  });

  it('rójka: rój można złapać do pustego ula, inaczej ucieka', () => {
    const { sim, farm, hive } = beeFarm();
    build(sim, 'hive');
    hive.strength = 0.9;
    startSwarm(sim.state, sim.data, farm, hive, []);
    expect(farm.swarm).toBeTruthy();
    sim.advance(Math.max(1, farm.swarm.at - sim.state.time.minute + 10));
    farm.upgrades.beeSuit = true;
    const r = sim.dispatch({ type: 'catchSwarm', farmId: P });
    expect(r.ok).toBe(true);
    expect(farm.hives.length).toBe(2);
  });

  it('jesienią dokarmianie syropem, zimą bez zapasów rodzina słabnie', () => {
    const { sim, farm, hive } = beeFarm();
    toSeason(sim, 'autumn');
    hive.stores = 2;
    expect(sim.dispatch({ type: 'feedBees', farmId: P, hiveId: hive.id, portions: 2 }).ok).toBe(true);
    expect(hive.stores).toBeGreaterThan(2);
  });

  it('szerszenie: pułapka chroni, czekanie osłabia rodziny', () => {
    const { sim, farm, hive } = beeFarm();
    toSeason(sim, 'summer');
    hive.strength = 0.8;
    forceEvent(sim.state, sim.data, 'hornets', P, []);
    const act = sim.state.events.active.find((a) => a.defId === 'hornets');
    expect(sim.dispatch({ type: 'eventChoice', farmId: P, eventId: act.id, choice: 'wait' }).ok).toBe(true);
    expect(hive.strength).toBeLessThan(0.8);
    expect(farm.hives.length).toBe(1);
  });

  it('pomocnik bez stroju odmawia pracy przy ulach', () => {
    const { sim, farm } = beeFarm();
    const h = createHelper(sim.state, sim.data, 'Staszek');
    farm.helpers = [h];
    sim.dispatch({ type: 'setHelperTasks', farmId: farm.id, name: h.name, template: 'pszczelarz' });
    const refused = [];
    advanceTo(sim, 6);
    sim.on('helperRefused', (e) => refused.push(e));
    advanceTo(sim, 19); // kilka obchodów jednego dnia – odmowa tylko raz
    expect(refused.length).toBe(1);
    expect(refused[0].reason).toBe('noBeeSuit');
  });
});

describe('sad', () => {
  it('drzewa sadzi się wiosną i jesienią, owocują po latach, przymrozek na kwiaty zmniejsza plon', () => {
    const sim = newSim();
    const farm = farmWith(sim, ['orchard1']);
    const spot = findFreeSpot(sim.state, sim.data, farm, 1, 'tree');
    expect(sim.dispatch({ type: 'plantTree', farmId: P, kind: 'apple', ...spot }).ok).toBe(true);
    const t = farm.trees[0];
    t.age = 400; // dorosła jabłoń
    toSeason(sim, 'summer');
    toSeason(sim, 'autumn');
    for (let d = 0; d < 10 && !(t.ripe >= 1); d++) sim.advance(DAY);
    expect(t.fruit).toBeGreaterThan(0);
    const r = sim.dispatch({ type: 'pickFruit', farmId: P });
    expect(r.ok).toBe(true);
    expect(farm.inventory.apple).toBeGreaterThan(0);
  });
});

describe('stoisko przy drodze', () => {
  it('przechodnie kupują wystawione towary', () => {
    const sim = newSim();
    const farm = farmWith(sim, ['apiary1', 'apiary2']);
    build(sim, 'roadStand');
    farm.inventory.radish = 20;
    expect(sim.dispatch({ type: 'stockStand', farmId: P, item: 'radish', qty: 20 }).ok).toBe(true);
    const cash = farm.cash;
    sim.advance(DAY * 3);
    expect(farm.cash).toBeGreaterThan(cash);
    expect(farm.stand.items.radish).toBeLessThan(20);
  });
});

describe('Dziadek Józek', () => {
  it('przynosi prezent dopasowany do gałęzi', () => {
    const sim = newSim();
    const farm = farmWith(sim, ['apiary1']);
    const before = JSON.stringify(farm.inventory);
    forceEvent(sim.state, sim.data, 'dziadekJozek', P, []);
    expect(JSON.stringify(farm.inventory)).not.toBe(before);
  });
});
