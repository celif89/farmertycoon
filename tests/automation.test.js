// Etap 5.1 (część 4): sprzęt automatyzujący, obchód gospodarza, ikony uwagi, pracownicy z rewirem i raportem, pomiar rutyny.
import { describe, it, expect } from 'vitest';
import { newSim, player, advanceTo, DAY, P, setLevel } from './helpers.js';
import { feederCapacity } from '../src/sim/animals.js';
import { attentionList, actionKind, routineShare, workPlaces } from '../src/sim/automation.js';
import { helperLoad, normalizeHelper } from '../src/sim/helpers.js';
import { migrateV7toV8 } from '../src/sim/save.js';

function coopOf(sim) {
  return player(sim).coops[0];
}

describe('sprzęt automatyzujący', () => {
  it('urządzenie wymaga szczebla drzewka; zasobnik zwiększa karmnik, zawór poi, opłata o północy', () => {
    const sim = newSim();
    const farm = player(sim);
    farm.cash = 1000;
    const coop = coopOf(sim);
    expect(sim.dispatch({ type: 'buyDevice', farmId: P, placeId: coop.id, device: 'coopValve' }).error).toBe('locked');
    farm.development.owned.push('poultry2', 'poultry3');
    expect(sim.dispatch({ type: 'buyDevice', farmId: P, placeId: coop.id, device: 'nippleDrinker' }).error).toBe('wrongPlace');
    const before = feederCapacity(sim.data, farm, coop);
    expect(sim.dispatch({ type: 'buyDevice', farmId: P, placeId: coop.id, device: 'coopHopper' }).ok).toBe(true);
    expect(feederCapacity(sim.data, farm, coop)).toBeGreaterThan(before * 2);
    expect(sim.dispatch({ type: 'buyDevice', farmId: P, placeId: coop.id, device: 'coopHopper' }).error).toBe('alreadyOwned');
    expect(sim.dispatch({ type: 'buyDevice', farmId: P, placeId: coop.id, device: 'coopValve' }).ok).toBe(true);
    coop.water = 0.1;
    advanceTo(sim, 12);
    expect(coop.water).toBeGreaterThan(0.95);
    const power0 = farm.stats.expense?.power ?? 0;
    advanceTo(sim, 0.1);
    expect((farm.stats.expense?.power ?? 0) - power0).toBeCloseTo(sim.data.automation.devices.coopValve.fee, 5);
  });

  it('taśma na jajka sama zbiera jajka, podłoga rusztowa – wolniej przybywa brudu', () => {
    const sim = newSim();
    const farm = player(sim);
    farm.cash = 1000;
    farm.development.owned.push('poultry2', 'poultry3', 'poultry4');
    const coop = coopOf(sim);
    sim.dispatch({ type: 'buyDevice', farmId: P, placeId: coop.id, device: 'eggBelt' });
    const collected = [];
    sim.on('eggsCollected', (e) => collected.push(e));
    advanceTo(sim, 20);
    expect(collected.length).toBeGreaterThan(0);
    // brud: ten sam kurnik z rusztem i bez
    const a = newSim();
    const b = newSim();
    const fb = player(b);
    fb.cash = 1000;
    fb.development.owned.push('poultry2', 'poultry3');
    b.dispatch({ type: 'buyDevice', farmId: P, placeId: coopOf(b).id, device: 'slattedFloor' });
    coopOf(a).dirt = 0;
    coopOf(b).dirt = 0;
    a.advance(DAY);
    b.advance(DAY);
    expect(coopOf(b).dirt).toBeLessThan(coopOf(a).dirt * 0.5);
  });
});

describe('obchód gospodarza i ikony uwagi', () => {
  it('obchód od poziomu 4: jedno polecenie robi proste czynności i liczy się jako jedna akcja rutynowa', () => {
    const sim = newSim();
    const farm = player(sim);
    const coop = coopOf(sim);
    advanceTo(sim, 18);
    coop.water = 0.2;
    coop.dirt = 0.8;
    expect(sim.dispatch({ type: 'farmRound', farmId: P }).error).toBe('locked');
    setLevel(farm, 4);
    // ikony uwagi: woda i brud (z akcją jednym stuknięciem)
    const att = attentionList(sim.state, sim.data, farm);
    expect(att.some((x) => x.reason === 'water' && x.action?.type === 'refillWater')).toBe(true);
    expect(att.some((x) => x.reason === 'dirty' && x.action?.type === 'cleanCoop')).toBe(true);
    const r0 = farm.actions?.routine ?? 0;
    const r = sim.dispatch({ type: 'farmRound', farmId: P });
    expect(r.ok).toBe(true);
    expect(coop.water).toBe(1);
    expect(coop.dirt).toBeLessThan(0.3);
    expect(coop.nest.length).toBe(0);
    expect(farm.actions.routine - r0).toBe(1);
    expect(r.events.at(-1).type).toBe('farmRoundDone');
    expect(sim.dispatch({ type: 'farmRound', farmId: P }).error).toBe('nothingToDo');
  });

  it('pomiar: rutyna vs decyzje', () => {
    const d = newSim().data;
    expect(actionKind(d, { type: 'collectEggs' })).toBe('routine');
    expect(actionKind(d, { type: 'fieldWork', action: 'water' })).toBe('routine');
    expect(actionKind(d, { type: 'fieldWork', action: 'sow' })).toBe('decision');
    expect(actionKind(d, { type: 'sell' })).toBe('decision');
    expect(actionKind(d, { type: 'collectEggs', byHelper: true })).toBe(null);
    expect(actionKind(d, { type: 'setHelperTasks' })).toBe(null);
    const sim = newSim();
    advanceTo(sim, 18);
    sim.dispatch({ type: 'collectEggs', farmId: P, coopId: coopOf(sim).id });
    sim.dispatch({ type: 'buy', farmId: P, item: 'feed', qty: 1 });
    const s = routineShare(player(sim));
    expect(s.routine).toBe(1);
    expect(s.decision).toBe(1);
    expect(s.share).toBe(0.5);
  });
});

describe('pracownicy: rewir, zadania, godziny, raport', () => {
  function withHelper() {
    const sim = newSim();
    const farm = player(sim);
    setLevel(farm, 6);
    farm.cash = 500;
    expect(sim.dispatch({ type: 'hireHelper', farmId: P }).ok).toBe(true);
    const h = farm.helpers[0];
    h.absentToday = false;
    return { sim, farm, h };
  }

  it('nowy pomocnik: złota rączka z całym gospodarstwem w rewirze; szablon i godziny zmieniają przydział i dniówkę', () => {
    const { sim, farm, h } = withHelper();
    expect(h.template).toBe('zlota');
    expect(h.rewir).toEqual(workPlaces(sim.data, farm).map((p) => p.id));
    const wage = h.wage;
    expect(sim.dispatch({ type: 'setHelperTasks', farmId: P, name: h.name, template: 'drobiarz', hours: 'morning' }).ok).toBe(true);
    expect(h.tasks).toEqual(sim.data.balance.helper.templates.drobiarz.tasks);
    expect(h.wage).toBeLessThan(wage);
    expect(sim.dispatch({ type: 'setHelperTasks', farmId: P, name: h.name, tasks: ['water', 'eggs'] }).ok).toBe(true);
    expect(h.tasks).toEqual(['water', 'eggs']);
    expect(h.template).toBe(null);
    expect(sim.dispatch({ type: 'setHelperTasks', farmId: P, name: h.name, tasks: ['dance'] }).error).toBe('unknownTask');
    expect(sim.dispatch({ type: 'setHelperTasks', farmId: P, name: h.name, rewir: ['nope'] }).error).toBe('unknownPlace');
  });

  it('pomocnik pracuje tylko w rewirze; czego nie zdąży albo nie ma czym – trafia do raportu dnia', () => {
    const { sim, farm, h } = withHelper();
    const coop = coopOf(sim);
    // pusty rewir – nic nie robi
    sim.dispatch({ type: 'setHelperTasks', farmId: P, name: h.name, rewir: [] });
    const byHelper = [];
    sim.on('*', (e) => e.byHelper && byHelper.push(e.type));
    advanceTo(sim, 11);
    expect(byHelper).toEqual([]);
    // rewir z kurnikiem, ale bez paszy w magazynie → „brak paszy”
    sim.dispatch({ type: 'setHelperTasks', farmId: P, name: h.name, template: 'drobiarz' });
    farm.inventory.feed = 0;
    coop.feeder = 0;
    advanceTo(sim, 14.5);
    expect(Object.values(h.report.missed).some((m) => m.task === 'feed' && m.reason === 'noFeed')).toBe(true);
    // za mało czasu: krótki dzień pracy
    sim.data.balance.helper.workShare = 0.001;
    coop.water = 0.1;
    advanceTo(sim, 18.5);
    expect(Object.values(h.report.missed).some((m) => m.reason === 'noTime')).toBe(true);
    const reports = [];
    sim.on('helperReport', (e) => reports.push(e));
    advanceTo(sim, 0.1);
    expect(reports.length).toBe(1);
    expect(reports[0].missed.length).toBeGreaterThan(0);
    expect(h.lastReport).not.toBe(null);
  });

  it('obciążenie: automaty zmniejszają pracę w rewirze; obchód pomija miejsca pomocnika', () => {
    const { sim, farm, h } = withHelper();
    farm.development.owned.push('poultry2', 'poultry3', 'poultry4');
    const before = helperLoad(sim.state, sim.data, farm, h).need;
    for (const d of ['coopValve', 'eggBelt']) sim.dispatch({ type: 'buyDevice', farmId: P, placeId: coopOf(sim).id, device: d });
    const after = helperLoad(sim.state, sim.data, farm, h);
    expect(after.need).toBeLessThan(before);
    expect(after.capacity).toBeGreaterThan(0);
    coopOf(sim).water = 0.1;
    expect(sim.dispatch({ type: 'farmRound', farmId: P }).error).toBe('nothingToDo'); // kurnik jest w rewirze pomocnika
  });

  it('stary zapis: grafik rano/po południu → godziny, zadania i rewir', () => {
    const sim = newSim();
    const farm = player(sim);
    const old = { name: 'Zośka', skills: { poultry: 0.4, barn: 0.3, field: 0.3, machines: 0.2 }, schedule: { morning: 'barn', afternoon: 'none' }, wage: 4, satisfaction: 0.7, daysWorked: 3, absentToday: false };
    farm.helpers = [old];
    const save = { version: 7, state: JSON.parse(JSON.stringify(sim.state)) };
    for (const f of save.state.farms) {
      f.stall = { egg: 0, price: null };
      delete f.holding;
      delete f.autoSell;
    }
    const s = migrateV7toV8(save, sim.data);
    const h = s.state.farms.find((f) => f.id === P).helpers[0];
    expect(h.hours).toBe('morning');
    expect(h.tasks).toEqual(sim.data.balance.helper.templates.oborowy.tasks);
    expect(h.schedule).toBeUndefined();
    expect(Array.isArray(h.rewir)).toBe(true);
    // normalizeHelper jest idempotentne
    expect(normalizeHelper(sim.data, farm, h)).toBe(h);
  });
});
