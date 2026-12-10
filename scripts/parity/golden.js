// Złote przebiegi testu zgodności: wersja JS (wzorzec) gra przypadek z cases.js i zapisuje dzień po dniu
// skrót całego stanu, skróty jego części, kluczowe liczby i listę poleceń. Godot (tests/parity_runner.gd)
// gra to samo i porównuje.
import { Simulation, gameData, ranking, findFreeSpot, plotsForSale, marketPrice, marketGoods, serializeSave } from '../../src/sim/index.js';
import { readFileSync } from 'node:fs';
import { canon, hashOf } from './canon.js';
import { DAYS } from './cases.js';

const data = gameData;
const MPD = data.balance.time.minutesPerDay;

/** Skrót dnia – IDENTYCZNY format jak `snapshot()` w godot/tests/parity_runner.gd. */
export function snapshot(sim, day, rec) {
  const st = sim.state;
  const rank = ranking(st, data);
  const parts = {};
  for (const k of Object.keys(st)) if (k !== 'farms') parts[k] = hashOf(st[k]);
  for (const f of st.farms) for (const k of Object.keys(f)) parts[`farms.${f.id}.${k}`] = hashOf(f[k]);
  const prices = {};
  for (const it of marketGoods(data)) prices[it] = marketPrice(st, data, it);
  return {
    day,
    minute: st.time.minute,
    hash: hashOf(st),
    parts,
    farms: st.farms.map((f) => {
      const r = rank.find((x) => x.farm.id === f.id);
      return {
        id: f.id, cash: f.cash, xp: f.xp ?? null, level: f.level ?? null, animals: f.animals?.length ?? 0, livestock: f.livestock?.length ?? 0,
        inventory: f.inventory, wealth: r?.wealth ?? null, position: r?.position ?? null,
      };
    }),
    prices,
    cmdCount: rec.cmds.length,
    cmdHash: hashOf(rec.cmds),
    cmds: rec.cmds,
    eventCount: rec.events.length,
    eventHash: hashOf(rec.events),
  };
}

/** „Rozbudowane gospodarstwo” (jak F9 w grze, ale tylko poleceniami): 40 kur, obora, chlewik, zagony, ciągnik. */
function buildBigFarm(sim) {
  const st = sim.state;
  const p = sim.player;
  p.unlockAll = true;
  p.cash += 20000;
  const go = (cmd) => sim.dispatch({ farmId: p.id, ...cmd });
  const coopLevels = data.buildings.coop.levels;
  const coopCap = () => p.coops.reduce((s, c) => s + coopLevels[c.level - 1].capacity, 0);
  for (const c of p.coops) while (c.level < coopLevels.length && go({ type: 'upgradeCoop', coopId: c.id }).ok);
  for (let n = 0; n < 6 && coopCap() < 42; n++) {
    const spot = findFreeSpot(st, data, p, coopLevels.length, 'coop') ?? findFreeSpot(st, data, p, 1, 'coop');
    if (!spot || !go({ type: 'buildCoop', plotId: spot.plotId, x: spot.x, z: spot.z, rot: spot.rot }).ok) break;
    const c = p.coops[p.coops.length - 1];
    while (c.level < coopLevels.length && go({ type: 'upgradeCoop', coopId: c.id }).ok);
  }
  const adults = () => p.animals.filter((a) => a.stage === 'adult' && a.sex === 'hen').length;
  for (let i = 0; i < 80 && adults() < 40; i++) if (!go({ type: 'buyHen' }).ok) break;
  const forSale = plotsForSale(st, data).filter((id) => st.land.auction?.plotId !== id);
  const barnPlot = forSale.shift();
  if (barnPlot) go({ type: 'buyPlot', plotId: barnPlot });
  for (const kind of ['cowshed', 'pigsty']) {
    let spot = findFreeSpot(st, data, p, 3, kind, { plots: barnPlot ? [barnPlot] : null });
    if (!spot && forSale.length) {
      const extra = forSale.shift();
      if (go({ type: 'buyPlot', plotId: extra }).ok) spot = findFreeSpot(st, data, p, 3, kind, { plots: [extra] });
    }
    spot ??= findFreeSpot(st, data, p, 3, kind) ?? findFreeSpot(st, data, p, 1, kind);
    if (spot) go({ type: 'build', kind, ...spot });
    const b = p.buildings.find((x) => x.type === kind);
    if (b) while (go({ type: 'upgradeBuilding', buildingId: b.id }).ok);
  }
  for (const plotId of forSale) {
    if (p.beds.length >= 30) break;
    go({ type: 'buyPlot', plotId });
    go({ type: 'layoutField', plotId });
  }
  if (p.beds.length < 30) go({ type: 'layoutField', plotId: p.plotId });
  const cs = p.buildings.find((b) => b.type === 'cowshed');
  const ps = p.buildings.find((b) => b.type === 'pigsty');
  for (let i = 0; cs && i < 10; i++) go({ type: 'buyLivestock', kind: 'cow', breed: i % 3 ? 'holstein' : 'polishRed', buildingId: cs.id });
  for (let i = 0; ps && i < 10; i++) go({ type: 'buyLivestock', kind: i < 2 ? 'sow' : 'piglet', breed: ['whitePig', 'pulawska', 'zlotnicka'][i % 3], buildingId: ps.id });
  go({ type: 'buyMachine', item: 'tractor' });
  Object.assign(p.inventory, { hay: (p.inventory.hay ?? 0) + 40, feed: p.inventory.feed + 40, barley: (p.inventory.barley ?? 0) + 60 });
}

function play(sim, days) {
  for (let d = 0; d < days; d++) for (let m = 0; m < MPD; m++) sim.step();
}

/** Stan startowy przypadku: { sim, startSave } (startSave – tekst zapisu, z którego Godot ma zacząć, albo null). */
export function startCase(c) {
  const autopilot = { farmId: 'farm1', profile: c.profile };
  const s = c.start;
  if (s.kind === 'new') return { sim: Simulation.newGame(s.options, data, { autopilot }), startSave: null };
  let text;
  if (s.kind === 'file') text = readFileSync(s.file, 'utf8');
  else {
    const sim0 = Simulation.newGame(s.options, data);
    if (s.kind === 'bigfarm') buildBigFarm(sim0);
    else if (s.kind === 'saveAfter') {
      sim0.autopilot = autopilot;
      play(sim0, s.days);
    }
    text = serializeSave(sim0.state);
  }
  const { sim } = Simulation.fromSave(text, data);
  sim.autopilot = autopilot;
  return { sim, startSave: text };
}

/** Rejestrator poleceń i zdarzeń (polecenia wszystkich gospodarstw, w kolejności wysłania). */
export function attachRecorder(sim) {
  const rec = { cmds: [], events: [] };
  const orig = sim.dispatch.bind(sim);
  sim.dispatch = (cmd) => {
    const r = orig(cmd);
    rec.cmds.push([sim.state.time.minute, canon(cmd), r.ok ? 1 : 0]);
    return r;
  };
  sim.on('*', (e) => rec.events.push([e.type, e.farmId ?? null]));
  return rec;
}

/** Cały złoty przebieg przypadku. dumpDay – zwraca też pełny stan z końca tego dnia (do porównania pola po polu). */
export function runCase(c, { dumpDay = null } = {}) {
  const { sim, startSave } = startCase(c);
  const rec = attachRecorder(sim);
  const days = c.days ?? DAYS;
  const out = { id: c.id, profile: c.profile, start: c.start, startSave, days: [], dump: null };
  out.initial = { minute: sim.state.time.minute, hash: hashOf(sim.state) };
  for (let d = 1; d <= days; d++) {
    rec.cmds = [];
    rec.events = [];
    for (let m = 0; m < MPD; m++) sim.step();
    out.days.push(snapshot(sim, d, rec));
    if (dumpDay === d) {
      out.dump = JSON.parse(JSON.stringify(sim.state));
      break;
    }
  }
  return out;
}
