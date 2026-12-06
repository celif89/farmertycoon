import { describe, it, expect, onTestFinished } from 'vitest';
import { isHenSad, ageLayFactor, hasRooster } from '../src/sim/index.js';
import { hatchEggs } from '../src/sim/animals.js';
import { createAnimal } from '../src/sim/state.js';
import { newSim, player, advanceTo, gameData, DAY, P, keepTidy, setLevel } from './helpers.js';

const coopOf = (sim) => player(sim).coops[0];

describe('znoszenie jajek', () => {
  it('kura idzie do gniazda, znosi jajko i wraca – jajko pojawia się dopiero wtedy', () => {
    const sim = newSim({ data: (d) => d.balance.time.seasons.forEach((s) => (s.broodyChance = 0)) });
    const farm = player(sim);
    coopOf(sim).feeder = 100;
    coopOf(sim).nest = [];
    const seen = [];
    sim.on('*', (e) => ['henToNest', 'henNesting', 'eggLaid', 'henLeftNest'].includes(e.type) && seen.push(e.type));
    sim.advance(2 * DAY);
    expect(seen.length).toBeGreaterThan(0);
    // kolejność dla każdej kury: do gniazda → siada → jajko → wychodzi
    const i = seen.indexOf('eggLaid');
    expect(seen.slice(0, i)).toContain('henNesting');
    expect(seen.indexOf('henToNest')).toBeLessThan(seen.indexOf('henNesting'));
    expect(farm.stats.eggsLaid).toBe(coopOf(sim).nest.length);
  });

  it('jajko NIE powstaje, gdy kura jest poza kurnikiem', () => {
    const sim = newSim();
    const farm = player(sim);
    coopOf(sim).feeder = 100;
    coopOf(sim).nest = [];
    advanceTo(sim, 0.5);
    for (const h of farm.animals) h.layAt = 9 * 60; // wszystkie chcą znieść o 9:00
    advanceTo(sim, 8.6);
    coopOf(sim).nest = [];
    for (const h of farm.animals) h.activity = 'roof'; // ...ale są poza kurnikiem (np. na dachu)
    advanceTo(sim, 9.5);
    expect(coopOf(sim).nest.length).toBe(0);
  });

  it('nakarmione kury znoszą średnio ok. 0,8 jajka dziennie wiosną/latem (×mnożnik pory)', () => {
    // bez kwok – wysiadywanie wstrzymuje nieśność i zaburzyłoby pomiar
    const sim = newSim({ seed: 42, data: (d) => d.balance.time.seasons.forEach((s) => (s.broodyChance = 0)) });
    const farm = player(sim);
    farm.cash = 1000;
    keepTidy(sim);
    for (let i = 0; i < 4; i++) sim.dispatch({ type: 'buyHen', farmId: P });
    coopOf(sim).feeder = 1e6;
    advanceTo(sim, 0);
    let laid = 0;
    sim.on('eggLaid', (e) => e.farmId === P && laid++);
    sim.on('dayStarted', () => (coopOf(sim).nest = []));
    sim.advance(14 * DAY); // wiosna + lato
    const perHenDay = laid / (14 * farm.animals.length);
    expect(perHenDay).toBeGreaterThan(0.72);
    expect(perHenDay).toBeLessThan(0.96);
  });

  it('głodne kury nie znoszą jajek i po 3 dniach smutnieją', () => {
    const sim = newSim({ seed: 3 });
    const farm = player(sim);
    coopOf(sim).feeder = 0;
    farm.animals.forEach((h) => (h.fedToday = false));
    let laid = 0;
    sim.on('eggLaid', (e) => e.farmId === P && laid++);
    sim.advance(4 * DAY);
    expect(laid).toBe(0);
    expect(farm.animals.every((h) => isHenSad(h, gameData))).toBe(true);
  });

  it('niezebrane jajka psują się po 2 dniach', () => {
    const sim = newSim({ seed: 9 });
    coopOf(sim).feeder = 0;
    player(sim).animals.forEach((h) => (h.fedToday = false));
    expect(coopOf(sim).nest.length).toBeGreaterThan(0);
    sim.advance(2 * DAY + 1);
    expect(coopOf(sim).nest.length).toBe(0);
  });

  it('zimą kury niosą się słabiej i jedzą więcej', () => {
    const w = gameData.balance.time.seasons[3];
    expect(w.layFactor).toBeLessThan(1);
    expect(w.feedFactor).toBeGreaterThan(1);
  });
});

describe('kogut, owoskop i wylęg', () => {
  it('bez koguta żadne jajko nie jest zapłodnione', () => {
    const sim = newSim({ seed: 5 });
    coopOf(sim).feeder = 1e6;
    // każde zniesione jajko sprawdzamy w zdarzeniu (kwoka albo zepsucie mogą opróżnić gniazdo)
    const laid = [];
    sim.on('eggLaid', (e) => e.farmId === player(sim).id && laid.push(e)); // tylko kury gracza – boty mogą mieć koguta
    sim.advance(5 * DAY);
    expect(laid.length).toBeGreaterThan(0);
    expect(laid.every((e) => e.fertile === false)).toBe(true);
  });

  it('z kogutem zapłodniona jest część jajek (ok. 70%)', () => {
    const sim = newSim({ seed: 5 });
    const farm = player(sim);
    setLevel(farm, 3);
    farm.cash = 1000;
    expect(sim.dispatch({ type: 'buyRooster', farmId: P }).ok).toBe(true);
    expect(hasRooster(farm, coopOf(sim).id)).toBe(true);
    for (let i = 0; i < 3; i++) sim.dispatch({ type: 'buyHen', farmId: P });
    coopOf(sim).feeder = 1e6;
    const eggs = [];
    sim.on('dayStarted', () => {
      eggs.push(...coopOf(sim).nest);
      coopOf(sim).nest = [];
    });
    sim.advance(20 * DAY);
    const share = eggs.filter((e) => e.fertile).length / eggs.length;
    expect(share).toBeGreaterThan(0.55);
    expect(share).toBeLessThan(0.85);
  });

  it('owoskop pokazuje zapłodnione jajka; do wylęgu idą tylko one', () => {
    const sim = newSim();
    const farm = player(sim);
    const coop = coopOf(sim);
    coop.nest = [true, false, true, false, false].map((f) => ({ laidAt: sim.state.time.minute, fertile: f, candled: false }));
    expect(sim.dispatch({ type: 'candleEggs', farmId: P, coopId: coop.id }).error).toBe('noCandler');
    farm.upgrades.candler = true;
    const r = sim.dispatch({ type: 'candleEggs', farmId: P, coopId: coop.id });
    expect(r.events[0]).toMatchObject({ type: 'eggsCandled', total: 5, fertile: 2 });
    expect(sim.dispatch({ type: 'setForHatching', farmId: P, coopId: coop.id, target: 'broody' }).ok).toBe(true);
    const hen = farm.animals.find((a) => a.brood);
    expect(hen.brood.eggs.every((e) => e.fertile)).toBe(true);
    expect(hen.brood.eggs.length).toBe(2);
    expect(coop.nest.length).toBe(3); // niezapłodnione zostają do zebrania
  });

  it('wylęg daje określony procent piskląt (kwoka 80%, inkubator 70%)', () => {
    const sim = newSim({ seed: 11 });
    const farm = player(sim);
    // sama skuteczność wylęgu – kurnik „bez dna” (miejsca sprawdza osobny test w capacity.test.js)
    const lvl = sim.data.buildings.coop.levels[coopOf(sim).level - 1];
    const cap0 = lvl.capacity;
    lvl.capacity = 1e6;
    onTestFinished(() => { lvl.capacity = cap0; });
    const eggs = Array.from({ length: 2000 }, () => ({ fertile: true }));
    const broody = hatchEggs(sim.state, sim.data, farm, eggs, gameData.balance.hatching.broodyRate, coopOf(sim).id, null, []);
    expect(broody.length / 2000).toBeCloseTo(gameData.balance.hatching.broodyRate, 1);
    farm.animals = farm.animals.filter((a) => a.stage !== 'chick');
    const inc = hatchEggs(sim.state, sim.data, farm, eggs, gameData.balance.hatching.incubatorRate, coopOf(sim).id, null, []);
    expect(inc.length / 2000).toBeCloseTo(gameData.balance.hatching.incubatorRate, 1);
    // jajka „w ciemno”: niezapłodnione się nie wyklują
    const blind = hatchEggs(sim.state, sim.data, farm, [{ fertile: false }, { fertile: false }], 1, coopOf(sim).id, null, []);
    expect(blind.length).toBe(0);
  });

  it('kwoka wysiaduje ok. 3 dni, pisklęta dorastają po ok. 7 dniach', () => {
    const sim = newSim({ seed: 2 });
    const farm = player(sim);
    const coop = coopOf(sim);
    coop.feeder = 1e6;
    coop.nest = Array.from({ length: 5 }, () => ({ laidAt: sim.state.time.minute, fertile: true, candled: true }));
    expect(sim.dispatch({ type: 'setForHatching', farmId: P, coopId: coop.id, target: 'broody' }).ok).toBe(true);
    const mother = farm.animals.find((a) => a.brood);
    sim.advance(3 * DAY - 60);
    expect(farm.animals.filter((a) => a.stage === 'chick').length).toBe(0);
    sim.advance(120);
    const chicks = farm.animals.filter((a) => a.stage === 'chick');
    expect(chicks.length).toBeGreaterThan(0);
    expect(chicks.every((c) => c.motherId === mother.id)).toBe(true);
    expect(farm.stats.chicksHatched).toBe(chicks.length);
    sim.advance(8 * DAY);
    expect(farm.animals.filter((a) => a.stage === 'chick').length).toBe(0);
    expect(farm.animals.length).toBe(2 + chicks.length);
  });

  it('inkubator wymaga zakupu i zużywa prąd', () => {
    const sim = newSim();
    const farm = player(sim);
    const coop = coopOf(sim);
    coop.nest = Array.from({ length: 4 }, () => ({ laidAt: sim.state.time.minute, fertile: true, candled: false }));
    expect(sim.dispatch({ type: 'setForHatching', farmId: P, coopId: coop.id, target: 'incubator' }).error).toBe('noIncubator');
    setLevel(farm, 6);
    farm.cash = 500;
    expect(sim.dispatch({ type: 'buyUpgrade', farmId: P, item: 'incubator' }).ok).toBe(true);
    expect(sim.dispatch({ type: 'setForHatching', farmId: P, coopId: coop.id, target: 'incubator' }).ok).toBe(true);
    const cash = farm.cash;
    advanceTo(sim, 0.1);
    expect(farm.cash).toBeLessThan(cash);
  });
});

describe('starzenie i sprzedaż na rosół', () => {
  it('nieśność spada po ok. 2 latach i znika u bardzo starej kury', () => {
    const b = gameData.balance.hens;
    const young = { ageDays: 20 };
    expect(ageLayFactor(gameData, young)).toBe(1);
    expect(ageLayFactor(gameData, { ageDays: (b.layDeclineStartDays + b.layStopDays) / 2 })).toBeCloseTo(0.5);
    expect(ageLayFactor(gameData, { ageDays: b.layStopDays + 1 })).toBe(0);
  });

  it('kura się starzeje, nie umiera, można ją sprzedać na rosół', () => {
    const sim = newSim();
    const farm = player(sim);
    const hen = farm.animals[0];
    const age = hen.ageDays;
    sim.advance(3 * DAY);
    expect(hen.ageDays).toBe(age + 3);
    const cash = farm.cash;
    const r = sim.dispatch({ type: 'sellAnimal', farmId: P, animalId: hen.id });
    expect(r.ok).toBe(true);
    expect(farm.cash).toBe(cash + gameData.balance.shop.buys.oldHen);
  });
});

describe('rozbudowa', () => {
  it('kurnik: poziom 1 → 2 → 3 (zablokowane do poziomu gracza)', () => {
    const sim = newSim();
    const farm = player(sim);
    const coop = coopOf(sim);
    farm.cash = 2000;
    expect(sim.dispatch({ type: 'upgradeCoop', farmId: P, coopId: coop.id }).error).toBe('locked');
    setLevel(farm, 7);
    expect(sim.dispatch({ type: 'upgradeCoop', farmId: P, coopId: coop.id }).ok).toBe(true);
    expect(sim.dispatch({ type: 'upgradeCoop', farmId: P, coopId: coop.id }).ok).toBe(true);
    expect(coop.level).toBe(3);
    expect(sim.dispatch({ type: 'upgradeCoop', farmId: P, coopId: coop.id }).error).toBe('maxLevel');
  });

  it('drugi kurnik na wolnym miejscu działki', () => {
    const sim = newSim();
    const farm = player(sim);
    farm.cash = 2000;
    setLevel(farm, 5);
    expect(sim.dispatch({ type: 'buildCoop', farmId: P, plotId: 'plot1', x: 27, z: 20 }).error).toBe('noSpace');
    expect(sim.dispatch({ type: 'buildCoop', farmId: P, plotId: 'p_e1', x: 80, z: -20 }).error).toBe('notYourPlot');
    expect(sim.dispatch({ type: 'buildCoop', farmId: P, plotId: 'plot1', x: 40.5, z: 19.5 }).ok).toBe(true);
    expect(farm.coops.length).toBe(2);
  });

  it('umiejętność „Złota rączka” obniża koszt rozbudowy', () => {
    const sim = newSim();
    const farm = player(sim);
    farm.cash = 1000;
    setLevel(farm, 4);
    farm.skills.push('handyman');
    sim.dispatch({ type: 'upgradeCoop', farmId: P, coopId: coopOf(sim).id });
    expect(farm.cash).toBeCloseTo(1000 - gameData.buildings.coop.levels[1].cost * 0.85, 2);
  });
});

describe('pisklęta jako zwierzęta', () => {
  it('pisklę nie zajmuje miejsca w kurniku, a dorosłe dostaje płeć i imię', () => {
    const sim = newSim({ seed: 4 });
    const farm = player(sim);
    const c = createAnimal(sim.state, sim.data, farm, coopOf(sim).id, { stage: 'chick', ageDays: 6 });
    expect(c.name).toBe('Pisklę');
    advanceTo(sim, 0.1);
    expect(c.stage).toBe('adult');
    expect(['hen', 'rooster']).toContain(c.sex);
    expect(c.name).not.toBe('Pisklę');
  });
});
