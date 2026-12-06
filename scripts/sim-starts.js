// Etap 5: symulacja startów i scenariuszy (wołana z scripts/simulate.js, gdy podano --start albo --scenario).
//   npm run sim -- --start all --runs 50             – każdy start (Kurnik, Ogródek, Świnka, Pasieka) po 50 przebiegów, 1 rok
//   npm run sim -- --start pasieka --runs 10 --days 80
//   npm run sim -- --scenario all --runs 50          – każdy scenariusz po 50 przebiegów (gra gracz-bot)
//   --rivals classic|random  --strategy careful  --worlds 200 (test generatora: 200 światów × 4 starty, poziom 5)
// Gracz-bot gra tymi samymi poleceniami co boty (src/sim/ai). Raport porównuje majątek po roku (cel: ±25% średniej),
// akcje w 1. tygodniu (≥ 4 dziennie), wygrane z botami (25–60%), udział miodu w przychodach (< 40%), scenariusze (40–80%, Zima 25–60%).
import { Simulation, gameData, ranking, daysPerYear } from '../src/sim/index.js';
import { codeFromNumber } from '../src/sim/worldgen.js';

const args = process.argv.slice(2);
const arg = (name, fallback) => {
  const i = args.indexOf(`--${name}`);
  return i >= 0 && args[i + 1] !== undefined ? args[i + 1] : fallback;
};
const data = gameData;
const YEAR = daysPerYear(data);
const MPD = data.balance.time.minutesPerDay;
const runs = Number(arg('runs', 10));
const seed0 = Number(arg('seed', 500));
const difficulty = arg('difficulty', 'normal');
const strategy = arg('strategy', 'careful');
const rivals = arg('rivals', 'classic');
const worlds = Number(arg('worlds', 0));
const startArg = arg('start', null);
const scenarioArg = arg('scenario', null);
const STARTS = data.starts.order;
const SCENARIOS = data.scenarios.order;

const median = (xs) => {
  const s = xs.filter(Number.isFinite).sort((a, b) => a - b);
  return s.length ? s[Math.floor(s.length / 2)] : NaN;
};
const mean = (xs) => (xs.length ? xs.reduce((a, b) => a + b, 0) / xs.length : NaN);
const pct = (x) => `${(x * 100).toFixed(0)}%`;
const f0 = (v) => (Number.isFinite(v) ? v.toFixed(0) : '–');
const f1 = (v) => (Number.isFinite(v) ? v.toFixed(1) : '–');

function play(sim, days, onDay) {
  for (let d = 0; d < days; d++) {
    for (let m = 0; m < MPD; m++) sim.step();
    if (onDay && onDay(sim.day) === false) break;
  }
}

function countActions(sim, out) {
  const orig = sim.dispatch.bind(sim);
  sim.dispatch = (cmd) => {
    const r = orig(cmd);
    if (r.ok && cmd.farmId === 'farm1' && !cmd.byHelper && !cmd.byMachine) {
      if (sim.day - out.day0 < 7) out.week1 += 1;
      out.actions += 1;
    }
    return r;
  };
}

/** Jeden przebieg startu: rok gry, majątek, poziomy, przychody. */
function runStart(start, seed, days, profile = strategy) {
  const code = codeFromNumber(data, seed * 7919 + start.length);
  const sim = Simulation.newGame({ seed, difficulty, start, code, rivals }, data, { autopilot: { farmId: 'farm1', profile } });
  const out = { start, seed, code, week1: 0, actions: 0, day0: sim.day, levels: {} };
  countActions(sim, out);
  sim.on('levelUp', (e) => {
    if (e.farmId === 'farm1' && !out.levels[e.level]) out.levels[e.level] = sim.day - out.day0 + 1;
  });
  play(sim, days);
  const rank = ranking(sim.state, data);
  const me = rank.find((r) => r.farm.id === 'farm1');
  const p = sim.player;
  const income = Object.values(p.stats.income ?? {}).reduce((a, b) => a + b, 0);
  return {
    ...out, wealth: me.wealth, actionsByYear: p.actions?.byYear ?? {}, pos: me.position ?? rank.indexOf(me) + 1, level: p.level, bankrupt: Boolean(p.bankrupt),
    honeyShare: income > 0 ? (p.stats.income?.honey ?? 0) / income : 0,
    income, rivalsWealth: rank.filter((r) => r.farm.id !== 'farm1').map((r) => r.wealth),
    rivalsStarts: sim.state.farms.filter((f) => f.id !== 'farm1').map((f) => f.development?.start),
  };
}

/** Jeden przebieg scenariusza (gracz-bot do końca scenariusza). */
function runScenario(id, seed) {
  const def = data.scenarios.scenarios[id];
  const sim = Simulation.newGame({ seed, playSeed: seed, difficulty, mode: 'scenario', scenario: id, rivals: 'classic' }, data, { autopilot: { farmId: 'farm1', profile: strategy } });
  const out = { id, seed, week1: 0, actions: 0, day0: sim.day };
  countActions(sim, out);
  play(sim, def.days + 1, () => !sim.state.scenario.result);
  const s = sim.state.scenario;
  return { ...out, result: s.result ?? 'none', reason: s.reason, stars: s.stars, day: (s.endedDay ?? sim.day) - s.startDay + 1, goalsDone: s.goalsDone ?? [] };
}

const warnings = [];
const report = [];
const log = (line = '') => {
  console.log(line);
  report.push(line);
};

if (startArg) {
  const starts = startArg === 'all' ? STARTS : startArg.split(',');
  const days = Number(arg('days', YEAR));
  log(`\n🌱 STARTY – ${runs} przebieg(ów) na start, ${days} dni, trudność ${difficulty}, gracz-bot „${strategy}”, konkurenci: ${rivals}\n`);
  const res = {};
  for (const st of starts) {
    res[st] = [];
    for (let r = 0; r < runs; r++) res[st].push(runStart(st, seed0 + r * 13, days));
  }
  log('| Start | Majątek (mediana) | Średni | Poziom 5 (dzień) | Poziom na koniec | Akcje/dzień w 1. tyg. | Wygrane z botami | Udział miodu | Bankructwa |');
  log('|---|---|---|---|---|---|---|---|---|');
  const means = {};
  for (const st of starts) {
    const rs = res[st];
    means[st] = mean(rs.map((r) => r.wealth));
    const wins = rs.filter((r) => r.pos === 1).length / rs.length;
    const l5 = median(rs.map((r) => r.levels[5] ?? Infinity));
    const apd = median(rs.map((r) => r.week1 / 7));
    const honey = mean(rs.map((r) => r.honeyShare));
    const bk = rs.filter((r) => r.bankrupt).length;
    log(`| ${data.starts.starts[st].name} | ${f0(median(rs.map((r) => r.wealth)))} zł | ${f0(means[st])} zł | ${f0(l5)} | ${f1(median(rs.map((r) => r.level)))} | ${f1(apd)} | ${pct(wins)} | ${pct(honey)} | ${bk} |`);
    if (apd < 4) warnings.push(`[${st}] tylko ${f1(apd)} akcji dziennie w 1. tygodniu (cel ≥ 4).`);
    if (runs >= 5 && (wins < 0.25 || wins > 0.6)) warnings.push(`[${st}] gracz-bot wygrywa w ${pct(wins)} przebiegów (cel 25–60%).`);
    if (honey > 0.4 && st !== 'pasieka') warnings.push(`[${st}] miód to ${pct(honey)} przychodów (cel < 40%).`);
    if (!(l5 <= days)) warnings.push(`[${st}] poziom 5 nie osiągnięty w ${days} dni.`);
  }
  // gracz wszechstronny (ai.json → profiles.allround): kury, ogródek, pasieka, świnka, króliki, sad – miód nie może zdominować (< 40%)
  {
    const rs = [];
    for (let r = 0; r < runs; r++) rs.push(runStart('kurnik', seed0 + r * 13, days * 3, 'allround'));
    const honey = mean(rs.map((r) => r.honeyShare));
    log(`\nGracz wszechstronny (start Kurnik, profil allround, ${days * 3} dni): udział miodu w przychodach ${pct(honey)} (cel < 40%), majątek ${f0(median(rs.map((r) => r.wealth)))} zł, wygrane ${pct(rs.filter((r) => r.pos === 1).length / rs.length)}`);
    if (honey >= 0.4) warnings.push(`[wszechstronny] miód to ${pct(honey)} przychodów (cel < 40%).`);
    // etap 5.1 (4d): rutyna vs decyzje – cel: w 2. roku rutyna < 30% akcji, a decyzji dziennie nie mniej niż w 1. roku
    const byYear = (y) => {
      const rows = rs.map((r) => r.actionsByYear[y]).filter(Boolean);
      const share = mean(rows.map((x) => x.routine / Math.max(1, x.routine + x.decision)));
      const dpd = mean(rows.map((x) => x.decision / Math.max(1, x.days)));
      const rpd = mean(rows.map((x) => x.routine / Math.max(1, x.days)));
      return { share, dpd, rpd, n: rows.length };
    };
    const y1 = byYear(1);
    const y2 = byYear(2);
    const y3 = byYear(3);
    log(`Rutyna vs decyzje (wszechstronny): rok 1 – rutyna ${pct(y1.share)}, ${f1(y1.rpd)} rutyn./dzień, ${f1(y1.dpd)} decyzji/dzień; rok 2 – rutyna ${pct(y2.share)}, ${f1(y2.rpd)} / ${f1(y2.dpd)}; rok 3 – rutyna ${pct(y3.share)}, ${f1(y3.rpd)} / ${f1(y3.dpd)} (cel: rok 2 < 30%, decyzji nie mniej)`);
    const types = {};
    for (const r of rs) for (const [t, n] of Object.entries(r.actionsByYear[2]?.types ?? {})) types[t] = (types[t] ?? 0) + n / rs.length;
    const top = Object.entries(types).sort((a, b) => b[1] - a[1]).slice(0, 6);
    if (top.length) log(`  Najczęstsza rutyna w 2. roku (średnio na grę): ${top.map(([t, n]) => `${t} ${f0(n)}`).join(', ')}`);
    if (y2.n && y2.share >= 0.3) warnings.push(`[wszechstronny] rutyna w 2. roku to ${pct(y2.share)} akcji (cel < 30%).`);
    if (y2.n && y2.dpd < y1.dpd * 0.9) warnings.push(`[wszechstronny] decyzji dziennie w 2. roku mniej niż w 1. (${f1(y2.dpd)} < ${f1(y1.dpd)}).`);
  }
  if (starts.length > 1) {
    const avg = mean(Object.values(means));
    log(`\nŚredni majątek wszystkich startów: ${f0(avg)} zł (cel: każdy start w ±25%: ${f0(avg * 0.75)}–${f0(avg * 1.25)} zł)`);
    for (const st of starts) {
      const dev = means[st] / avg - 1;
      if (Math.abs(dev) > 0.25) warnings.push(`[${st}] majątek po roku odbiega o ${pct(dev)} od średniej (cel ±25%).`);
    }
  }
}

if (scenarioArg) {
  const list = scenarioArg === 'all' ? SCENARIOS : scenarioArg.split(',');
  log(`\n📜 SCENARIUSZE – ${runs} przebieg(ów) na scenariusz, gracz-bot „${strategy}”\n`);
  log('| Scenariusz | Wygrane | Kłosy (średnio z wygranych) | Dzień końca (mediana) | Najczęstsza porażka | Niespełnione cele (w przegranych) |');
  log('|---|---|---|---|---|---|');
  for (const id of list) {
    const rs = [];
    for (let r = 0; r < runs; r++) rs.push(runScenario(id, seed0 + r * 13));
    const wins = rs.filter((r) => r.result === 'win');
    const w = wins.length / rs.length;
    const reasons = {};
    for (const r of rs.filter((x) => x.result !== 'win')) reasons[r.reason ?? r.result] = (reasons[r.reason ?? r.result] ?? 0) + 1;
    const top = Object.entries(reasons).sort((a, b) => b[1] - a[1])[0];
    const missing = {};
    for (const r of rs.filter((x) => x.result !== 'win')) data.scenarios.scenarios[id].goals.forEach((g, i) => { if (!r.goalsDone[i]) missing[g.title] = (missing[g.title] ?? 0) + 1; });
    const miss = Object.entries(missing).map(([t, n]) => `${t} (${n})`).join('; ') || '–';
    log(`| ${data.scenarios.scenarios[id].name} | ${pct(w)} | ${f1(mean(wins.map((r) => r.stars)))} | ${f0(median(rs.map((r) => r.day)))} | ${top ? `${top[0]} (${top[1]})` : '–'} | ${miss} |`);
    const [lo, hi] = id === 'zima' ? [0.25, 0.6] : [0.4, 0.8];
    if (runs >= 5 && (w < lo || w > hi)) warnings.push(`[${id}] gracz-bot wygrywa scenariusz w ${pct(w)} (cel ${pct(lo)}–${pct(hi)}).`);
  }
}

if (worlds > 0) {
  const days = Number(arg('days', YEAR));
  log(`\n🗺️  GENERATOR ŚWIATA – ${worlds} światów × ${STARTS.length} starty, gracz-bot przez ${days} dni (cel: poziom 5 w każdym)\n`);
  const fails = [];
  for (let i = 0; i < worlds; i++) {
    for (const st of STARTS) {
      const r = runStart(st, 9000 + i, days);
      if (!(r.levels[5] <= days) || r.bankrupt) fails.push(`${st}/${r.code} (poziom ${r.level}${r.bankrupt ? ', bankructwo' : ''})`);
    }
  }
  log(`Światy bez poziomu 5: ${fails.length} z ${worlds * STARTS.length}${fails.length ? `: ${fails.slice(0, 12).join(', ')}${fails.length > 12 ? '…' : ''}` : ''}`);
  if (fails.length) warnings.push(`${fails.length} światów, w których gracz-bot nie doszedł do poziomu 5.`);
}

log('');
log(warnings.length ? `⚠️  OSTRZEŻENIA BALANSU:\n${warnings.map((w) => `  - ${w}`).join('\n')}` : '✅ Brak ostrzeżeń balansu.');
