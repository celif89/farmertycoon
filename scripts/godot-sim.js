// Raport balansu w Godocie + porównanie z wersją JS (etap 6a):  npm run godot:sim [-- --runs 3 --days 40 --start all --scenario all]
// Obie wersje grają te same przebiegi (ziarna, starty, scenariusze, gracz-bot) – wyniki muszą być identyczne.
import { Simulation, gameData, ranking, daysPerYear } from '../src/sim/index.js';
import { codeFromNumber } from '../src/sim/worldgen.js';
import { runGodot } from './godot.js';
import { canonNum } from './parity/canon.js';

const args = process.argv.slice(2);
const arg = (name, fallback) => {
  const i = args.indexOf(`--${name}`);
  return i >= 0 && args[i + 1] !== undefined ? args[i + 1] : fallback;
};
const data = gameData;
const MPD = data.balance.time.minutesPerDay;
const runs = Number(arg('runs', 3));
const days = Number(arg('days', daysPerYear(data)));
const seed0 = Number(arg('seed', 500));
const difficulty = arg('difficulty', 'normal');
const strategy = arg('strategy', 'careful');
const rivals = arg('rivals', 'classic');
const startArg = arg('start', 'all');
const scenArg = arg('scenario', 'all');
const starts = startArg === 'all' ? data.starts.order : startArg.split(',');
const scenarios = scenArg === 'all' ? data.scenarios.order : scenArg === 'none' ? [] : scenArg.split(',');

const js = [];
for (const st of starts) {
  for (let r = 0; r < runs; r++) {
    const seed = seed0 + r * 13;
    const code = codeFromNumber(data, seed * 7919 + st.length);
    const sim = Simulation.newGame({ seed, difficulty, start: st, code, rivals }, data, { autopilot: { farmId: 'farm1', profile: strategy } });
    for (let d = 0; d < days; d++) for (let m = 0; m < MPD; m++) sim.step();
    const rank = ranking(sim.state, data);
    const me = rank.find((x) => x.farm.id === 'farm1');
    const p = sim.player;
    js.push({ kind: 'start', start: st, seed, wealth: me.wealth, pos: me.position ?? rank.indexOf(me) + 1, level: p.level, bankrupt: Boolean(p.bankrupt), cash: p.cash });
  }
}
for (const id of scenarios) {
  const def = data.scenarios.scenarios[id];
  for (let r = 0; r < runs; r++) {
    const seed = seed0 + r * 13;
    const sim = Simulation.newGame({ seed, playSeed: seed, difficulty, mode: 'scenario', scenario: id, rivals: 'classic' }, data, { autopilot: { farmId: 'farm1', profile: strategy } });
    for (let d = 0; d < def.days + 1; d++) {
      for (let m = 0; m < MPD; m++) sim.step();
      if (sim.state.scenario.result) break;
    }
    const s = sim.state.scenario;
    js.push({ kind: 'scenario', scenario: id, seed, result: s.result ?? 'none', stars: s.stars ?? null, day: (s.endedDay ?? sim.day) - s.startDay + 1 });
  }
}

const godot = [];
const r = await runGodot(['--script', 'res://tests/balance_report.gd', '--', '--runs', String(runs), '--days', String(days), '--seed', String(seed0),
  '--difficulty', difficulty, '--strategy', strategy, '--rivals', rivals, '--start', startArg, '--scenario', scenArg], {
  onLine: (l) => {
    if (l.startsWith('RESULT ')) godot.push(JSON.parse(l.slice(7)));
    else if (!l.startsWith('Godot Engine')) console.log(l);
  },
});
const key = (o) => JSON.stringify(Object.keys(o).sort().map((k) => [k, typeof o[k] === 'number' ? canonNum(o[k]) : o[k] ?? null]));
let diff = 0;
for (let i = 0; i < Math.max(js.length, godot.length); i++) {
  if (!js[i] || !godot[i] || key(js[i]) !== key(godot[i])) {
    diff += 1;
    if (diff <= 5) console.log(`✗ przebieg ${i}: JS ${JSON.stringify(js[i])}\n            Godot ${JSON.stringify(godot[i])}`);
  }
}
console.log(diff || r.scriptErrors ? `\n✗ Raport Godota różni się od JS w ${diff} z ${js.length} przebiegów` : `\n✓ Raport Godota identyczny z JS (${js.length} przebiegów)`);
process.exit(diff || r.code || r.scriptErrors ? 1 : 0);
