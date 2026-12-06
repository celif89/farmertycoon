// Symulacja bez grafiki – testy balansu.
//   npm run sim                                   – 1 przebieg, 3 lata gry, gracz-bot „ostrożny”
//   npm run sim -- --runs 50                      – 50 przebiegów z różnymi ziarnami, raport zbiorczy
//   npm run sim -- --days 28 --seed 7 --difficulty hard --strategy aggressive
//   --strategy all                                – każda strategia gracza po --runs przebiegów
//   --strategy farmer,dairy,mixed                 – wybrane strategie (etap 4: rolnik, oborowy, mieszany)
//   --start all|kurnik,pasieka  --scenario all|spadek  --worlds 200  – etap 5: starty, scenariusze, generator świata (scripts/sim-starts.js)
import { Simulation, gameData, ranking, daysPerYear, calendarOf, totalCapacity } from '../src/sim/index.js';

if (['--start', '--scenario', '--worlds'].some((a) => process.argv.includes(a))) {
  await import('./sim-starts.js');
  process.exit(0);
}

const args = process.argv.slice(2);
const arg = (name, fallback) => {
  const i = args.indexOf(`--${name}`);
  return i >= 0 && args[i + 1] !== undefined ? args[i + 1] : fallback;
};
const data = gameData;
const YEAR = daysPerYear(data);
const days = Number(arg('days', YEAR * 3));
const runs = Number(arg('runs', 1));
const seed0 = arg('seed', undefined);
const difficulty = arg('difficulty', 'normal');
const strategyArg = arg('strategy', runs > 1 ? 'all' : 'careful');
const ALL_STRATEGIES = ['careful', 'aggressive', 'breeder', 'orders', 'farmer', 'dairy', 'mixed'];
const strategies = strategyArg === 'all' ? ALL_STRATEGIES : strategyArg.split(',');
const MPD = data.balance.time.minutesPerDay;
const checkpoints = [YEAR, YEAR * 3].filter((d) => d <= days);

const NAMES = { farm1: 'Gracz', farm2: 'Heniek', farm3: 'Grażyna' };

// gałęzie gospodarstwa: kategorie przychodów (src/data/stats.json → financeCategories) → gałąź
const BRANCH = { eggs: 'kury', animals: 'kury', crops: 'pole', services: 'pole', insurance: 'pole', milk: 'obora', livestock: 'obora', orders: 'zamówienia', prizes: 'inne', other: 'inne' };
const BRANCHES = ['kury', 'pole', 'obora', 'zamówienia', 'inne'];

/** Stan liczników gracza na koniec roku (różnice liczy raport). */
function yearSnapshot(farm) {
  const income = {};
  for (const [k, v] of Object.entries(farm.stats.income ?? {})) income[BRANCH[k] ?? 'inne'] = (income[BRANCH[k] ?? 'inne'] ?? 0) + v;
  return {
    income,
    crops: { ...(farm.stats.cropUnits ?? {}) },
    hay: farm.stats.hayMown ?? 0,
    milk: farm.stats.milkLiters ?? 0,
    pigs: farm.stats.pigsSold ?? 0,
    cows: farm.livestock.filter((a) => a.role === 'cow').length,
    beds: farm.beds.length,
  };
}

/**
 * Ile kliknięć żywego gracza kryje jedno polecenie – tak jak w oknach gry:
 * każdy zaznaczony zagon osobno, „+1 worek” do karmnika osobno („do pełna” – jedno),
 * pasza w sklepie przyciskami „Kup 1 worek” / „Kup 5 worków”.
 */
function clicksOf(cmd, r) {
  if (cmd.type === 'fieldWork') return Math.max(1, r.queued ?? cmd.bedIds?.length ?? 1);
  if (cmd.type === 'fillFeeder') return cmd.bags ? cmd.bags : 1;
  if (cmd.type === 'buy' && cmd.item === 'feed' && (cmd.place ?? 'shop') === 'shop') return Math.max(1, Math.floor(cmd.qty / 5) + (cmd.qty % 5));
  return 1;
}

function runOnce(seed, strategy, verbose) {
  const sim = Simulation.newGame({ seed, difficulty }, data, { autopilot: { farmId: 'farm1', profile: strategy } });
  const out = { seed, strategy, snapshots: {}, levelDays: {}, bankrupt: {}, sessions: 0, sessionsAtMin: 0, seasonPrices: {}, hens24Day: null, goals: [], actionsY1: 0, actionsY2: 0, clicksY1: 0, clicksY2: 0, years: [], ordersDone: 0, ordersSeen: 0, rare: 0, firstPedigree: null, firstGolden: null };
  // licznik „sensownych decyzji” gracza-bota: udane polecenia (bez pomocnika).
  // Drugi licznik liczy jak żywy gracz – polecenie rozbite na kliknięcia w oknach (clicksOf).
  const origDispatch = sim.dispatch.bind(sim);
  sim.dispatch = (cmd) => {
    const r = origDispatch(cmd);
    if (r.ok && cmd.farmId === 'farm1' && !cmd.byHelper && !cmd.byMachine) {
      const n = clicksOf(cmd, r);
      if (sim.day <= YEAR) {
        out.actionsY1 += 1;
        out.clicksY1 += n;
      } else if (sim.day <= 2 * YEAR) {
        out.actionsY2 += 1;
        out.clicksY2 += n;
      }
    }
    return r;
  };
  sim.on('orderNew', () => (out.ordersSeen += 1));
  sim.on('orderDone', (e) => e.farmId === 'farm1' && (out.ordersDone += 1));
  const noteBreed = (farmId, breed) => {
    if (farmId !== 'farm1') return;
    const rank = data.breeds.rarities.find((r) => r.id === data.breeds.breeds[breed].rarity).rank;
    if (rank >= 1) {
      out.rare += 1;
      out.firstPedigree ??= sim.day;
    }
    if (rank >= 3) out.firstGolden ??= sim.day;
  };
  sim.on('rareHatched', (e) => noteBreed(e.farmId, e.breed));
  sim.on('collectorBought', (e) => noteBreed(e.farmId, e.breed));
  const minF = data.items.egg.trade.market.minFactor;
  let sessionMin = 1;
  sim.on('levelUp', (e) => {
    if (e.farmId === 'farm1' && !out.levelDays[e.level]) out.levelDays[e.level] = sim.day;
  });
  sim.on('farmBankrupt', (e) => (out.bankrupt[e.farmId] = sim.day));
  sim.on('goalCompleted', (e) => out.goals.push(`${e.goalId}@${sim.day}`));
  sim.on('marketOpened', () => (sessionMin = 1));
  sim.on('marketBatch', () => (sessionMin = Math.min(sessionMin, sim.state.market.items.egg.factor)));
  sim.on('marketClosed', () => {
    out.sessions += 1;
    if (sessionMin <= minF + 0.02) out.sessionsAtMin += 1;
    const cal = sim.calendar;
    const m = sim.state.market.items.egg;
    if (m.soldToday > 0) (out.seasonPrices[cal.season.id] ??= []).push(m.revenueToday / m.soldToday);
  });
  if (verbose) {
    console.log(`\n🐔 Symulacja ${days} dni (ziarno ${sim.state.seed}, trudność: ${difficulty}, strategia gracza: ${strategy})\n`);
    console.log(' dzień | pora   |   gracz: zł / kury / poz.  |  Heniek: zł / kury  | Grażyna: zł / kury | cena targ');
  }
  const end = sim.state.time.minute + days * MPD;
  while (sim.state.time.minute < end) {
    sim.step();
    if (sim.state.time.minute % MPD !== 0) continue;
    const d = sim.day - 1;
    const p = sim.farm('farm1');
    if (out.hens24Day === null && p.animals.filter((a) => a.stage === 'adult').length >= 24) out.hens24Day = d;
    if (d > 0 && d % YEAR === 0) out.years.push(yearSnapshot(p));
    if (checkpoints.includes(d)) {
      const rows = ranking(sim.state, data);
      out.snapshots[d] = Object.fromEntries(rows.map((r) => [r.farm.id, { cash: r.farm.cash, wealth: r.wealth, hens: r.hens, pos: r.position, level: r.farm.level }]));
    }
    if (verbose && d % 7 === 0) {
      const f = (id) => sim.farm(id);
      const hens = (id) => f(id).animals.filter((a) => a.stage === 'adult').length;
      const cal = calendarOf(sim.state.time.minute - 1, data);
      const fmt = (v) => v.toFixed(0).padStart(5);
      console.log(`  ${String(d).padStart(4)} | ${cal.season.name.padEnd(6)} | ${fmt(p.cash)} / ${String(hens('farm1')).padStart(2)}/${totalCapacity(p, data)} / lv${p.level} | ${fmt(f('farm2').cash)} / ${String(hens('farm2')).padStart(2)}${f('farm2').bankrupt ? ' ☠' : '  '} | ${fmt(f('farm3').cash)} / ${String(hens('farm3')).padStart(2)}${f('farm3').bankrupt ? ' ☠' : '  '} | ${sim.state.market.items.egg.history.at(-1)?.price.toFixed(2)}`);
    }
  }
  const pf = sim.farm('farm1');
  out.actionsByYear = pf.actions?.byYear ?? {};
  out.end = { beds: pf.beds.length, meadows: pf.meadows.length, buildings: pf.buildings.map((b) => `${b.type}${b.level}`), livestock: pf.livestock.length, tractor: pf.machines.tractor?.model ?? '-', tools: Object.keys(pf.machines.tools).length, helpers: pf.helpers.length, income: pf.stats.income, expense: pf.stats.expense, inv: Object.fromEntries(Object.entries(pf.inventory).filter(([, v]) => v > 0)) };
  for (const id of ['farm2', 'farm3']) {
    const f = sim.farm(id);
    out.end[id] = { beds: f.beds.length, livestock: f.livestock.length, buildings: f.buildings.map((b) => b.type), tractor: f.machines.tractor?.model ?? '-', income: f.stats.income };
  }
  if (verbose) console.log('\n  Gospodarstwo gracza na koniec:', JSON.stringify(out.end, null, 1));
  out.final = Object.fromEntries(ranking(sim.state, data).map((r) => [r.farm.id, { wealth: r.wealth, pos: r.position, hens: r.hens, level: r.farm.level, cash: r.farm.cash, skills: r.farm.skills.length }]));
  return out;
}

const median = (xs) => {
  if (!xs.length) return NaN;
  const s = [...xs].sort((a, b) => a - b);
  const m = Math.floor(s.length / 2);
  return s.length % 2 ? s[m] : (s[m - 1] + s[m]) / 2;
};
const pct = (xs, p) => {
  if (!xs.length) return NaN;
  const s = [...xs].sort((a, b) => a - b);
  return s[Math.min(s.length - 1, Math.floor(p * s.length))];
};
const f0 = (v) => (Number.isFinite(v) ? v.toFixed(0) : '–');
const f2 = (v) => (Number.isFinite(v) ? v.toFixed(2) : '–');

const all = [];
for (const strategy of strategies) {
  for (let r = 0; r < runs; r++) {
    const seed = seed0 !== undefined ? Number(seed0) + r : 1000 + r * 7919;
    all.push(runOnce(seed, strategy, runs === 1 && strategies.length === 1));
  }
}

console.log(`\n📊 RAPORT BALANSU – ${all.length} przebieg(ów), ${days} dni, trudność: ${difficulty}\n`);
const warnings = [];
for (const strategy of strategies) {
  const rs = all.filter((r) => r.strategy === strategy);
  console.log(`▶ Strategia gracza: ${strategy} (${data.ai.profiles[strategy].label})`);
  for (const cp of checkpoints) {
    console.log(`  Po ${cp / YEAR} ${cp / YEAR === 1 ? 'roku' : 'latach'} gry (dzień ${cp}):`);
    console.log('    gospodarstwo | gotówka: mediana (10–90%) | kury: mediana (10–90%) | majątek mediana | 1. miejsce');
    for (const id of ['farm1', 'farm2', 'farm3']) {
      const snaps = rs.map((r) => r.snapshots[cp]?.[id]).filter(Boolean);
      const cash = snaps.map((s) => s.cash);
      const hens = snaps.map((s) => s.hens);
      const wealth = snaps.map((s) => s.wealth);
      const first = snaps.filter((s) => s.pos === 1).length / Math.max(1, snaps.length);
      console.log(`    ${NAMES[id].padEnd(12)} | ${f0(median(cash)).padStart(6)} (${f0(pct(cash, 0.1))}–${f0(pct(cash, 0.9))})`.padEnd(48) + ` | ${f0(median(hens)).padStart(3)} (${f0(pct(hens, 0.1))}–${f0(pct(hens, 0.9))})`.padEnd(24) + ` | ${f0(median(wealth)).padStart(7)} | ${(first * 100).toFixed(0)}%`);
    }
  }
  const bk = { farm1: 0, farm2: 0, farm3: 0 };
  for (const r of rs) for (const id of Object.keys(r.bankrupt)) bk[id] += 1;
  console.log(`  Bankructwa: gracz ${bk.farm1}, Heniek ${bk.farm2}, Grażyna ${bk.farm3} (na ${rs.length})`);
  const lv = {};
  for (const r of rs) for (const [l, d] of Object.entries(r.levelDays)) (lv[l] ??= []).push(d);
  console.log(`  Poziomy gracza (mediana dnia): ${Object.entries(lv).map(([l, ds]) => `poz.${l}: dz.${f0(median(ds))}`).join(', ')}`);
  const seasonP = {};
  for (const r of rs) for (const [s, ps] of Object.entries(r.seasonPrices)) (seasonP[s] ??= []).push(...ps);
  console.log(`  Średnia cena jajek na targu: ${data.balance.time.seasons.map((s) => `${s.name} ${f2(seasonP[s.id] ? seasonP[s.id].reduce((a, b) => a + b, 0) / seasonP[s.id].length : NaN)} zł`).join(', ')}`);
  const sessions = rs.reduce((s, r) => s + r.sessions, 0);
  const atMin = rs.reduce((s, r) => s + r.sessionsAtMin, 0);
  console.log(`  Targi z ceną na minimum: ${f0((100 * atMin) / Math.max(1, sessions))}%`);
  const apd = rs.map((r) => r.actionsY1 / Math.min(YEAR, days));
  console.log(`  Akcje gracza-bota na dzień (1. rok): mediana ${f2(median(apd))} (10–90%: ${f2(pct(apd, 0.1))}–${f2(pct(apd, 0.9))})`);
  const od = rs.reduce((s, r) => s + r.ordersDone, 0);
  const os = rs.reduce((s, r) => s + r.ordersSeen, 0);
  console.log(`  Zamówienia zrealizowane przez gracza: ${f0((100 * od) / Math.max(1, os))}% wszystkich zamówień we wsi`);
  const apd2 = rs.map((r) => r.actionsY2 / YEAR).filter(() => days > YEAR);
  if (apd2.length) console.log(`  Akcje gracza-bota na dzień (2. rok): mediana ${f2(median(apd2))} (10–90%: ${f2(pct(apd2, 0.1))}–${f2(pct(apd2, 0.9))})`);
  // etap 5.1 (4d): udział rutyny w akcjach gracza-bota (automation.js → farm.actions.byYear)
  for (const y of [1, 2, 3]) {
    const rows = rs.map((r) => r.actionsByYear?.[y]).filter(Boolean);
    if (!rows.length) continue;
    const share = rows.reduce((s, x) => s + x.routine / Math.max(1, x.routine + x.decision), 0) / rows.length;
    const dpd = rows.reduce((s, x) => s + x.decision / Math.max(1, x.days), 0) / rows.length;
    console.log(`  Rutyna w akcjach gracza-bota (rok ${y}): ${f0(share * 100)}% · decyzji dziennie ${f2(dpd)}`);
  }
  const cpd2 = rs.map((r) => r.clicksY2 / YEAR).filter(() => days > YEAR);
  if (cpd2.length) console.log(`  Kliknięcia „jak żywy gracz” na dzień (2. rok, polecenia rozbite jak w oknach): mediana ${f2(median(cpd2))} (10–90%: ${f2(pct(cpd2, 0.1))}–${f2(pct(cpd2, 0.9))})`);
  // ---- etap 4: pole i obora ----
  const unlockDay = (lvl) => median(rs.map((r) => r.levelDays[lvl]).filter((x) => x !== undefined));
  console.log(`  Odblokowanie: pole (poz. 7) dz. ${f0(unlockDay(7))}, ciągnik (poz. 8) dz. ${f0(unlockDay(8))}, obora (poz. 9) dz. ${f0(unlockDay(9))}, chlewik (poz. 10) dz. ${f0(unlockDay(10))}`);
  const nYears = Math.floor(days / YEAR);
  for (let y = 0; y < nYears; y++) {
    const prev = (r) => (y > 0 ? r.years[y - 1] : null);
    const diff = (r, get) => (r.years[y] ? get(r.years[y]) - (prev(r) ? get(prev(r)) : 0) : NaN);
    const inc = {};
    for (const b of BRANCHES) inc[b] = median(rs.map((r) => diff(r, (x) => x.income[b] ?? 0)));
    const tot = Object.values(inc).reduce((a, b) => a + (Number.isFinite(b) ? b : 0), 0);
    const share = BRANCHES.map((b) => `${b} ${f0((100 * (inc[b] || 0)) / Math.max(1, tot))}%`).join(', ');
    const crops = ['wheat', 'barley', 'potato', 'silage', 'cabbage', 'pumpkin'].map((c) => `${data.items[c]?.name ?? c} ${f0(median(rs.map((r) => diff(r, (x) => x.crops[c] ?? 0))))}`).join(', ');
    console.log(`  Rok ${y + 1}: przychód ${f0(tot)} zł (${share})`);
    console.log(`          plony: ${crops}; siano ${f0(median(rs.map((r) => diff(r, (x) => x.hay))))} bel; mleko ${f0(median(rs.map((r) => diff(r, (x) => x.milk))))} l; tuczniki ${f0(median(rs.map((r) => diff(r, (x) => x.pigs))))}; krowy ${f0(median(rs.map((r) => r.years[y]?.cows ?? NaN)))}; zagony ${f0(median(rs.map((r) => r.years[y]?.beds ?? NaN)))}`);
  }
  const rarePerYear = rs.map((r) => r.rare / (days / YEAR));
  console.log(`  Rasowe/rzadkie kury gracza na rok: ${f2(median(rarePerYear))}; pierwsza rasowa: dzień ${f0(median(rs.map((r) => r.firstPedigree).filter((x) => x !== null)))} (${rs.filter((r) => r.firstPedigree !== null).length}/${rs.length}), Złotopióra: ${rs.filter((r) => r.firstGolden !== null).length}/${rs.length} przebiegów, mediana dnia ${f0(median(rs.map((r) => r.firstGolden).filter((x) => x !== null)))}`);
  const g = {};
  for (const r of rs) for (const x of r.goals) { const [id, d] = x.split('@'); (g[id] ??= []).push(Number(d)); }
  console.log(`  Cele gracza (mediana dnia): ${Object.entries(g).map(([id, ds]) => `${id}: ${f0(median(ds))} (${ds.length}/${rs.length})`).join(', ')}`);

  // ---- ostrzeżenia ----
  const lastCp = checkpoints.at(-1);
  // procenty wygranych mają sens dopiero przy kilku przebiegach
  if (lastCp && rs.length >= 5) {
    for (const id of ['farm2', 'farm3']) {
      const wins = rs.filter((r) => r.snapshots[lastCp]?.[id]?.pos === 1).length / rs.length;
      if (wins > 0.55) warnings.push(`[${strategy}] ${NAMES[id]} wygrywa w ${(wins * 100).toFixed(0)}% przebiegów (>55%) – bot za mocny.`);
    }
    const pWins = rs.filter((r) => r.snapshots[lastCp]?.farm1?.pos === 1).length / rs.length;
    if (pWins > 0.95 && strategy === 'careful') warnings.push(`[${strategy}] gracz-bot wygrywa w ${(pWins * 100).toFixed(0)}% przebiegów – może za łatwo.`);
  }
  if (sessions && atMin / sessions > 0.5) warnings.push(`[${strategy}] cena spada do minimum w ${(100 * atMin / sessions).toFixed(0)}% targów (częściej niż co drugi).`);
  const fast24 = rs.filter((r) => r.hens24Day !== null && r.hens24Day < YEAR).length / rs.length;
  if (fast24 > 0.5) warnings.push(`[${strategy}] gracz ma 24 kury przed końcem 1. roku w ${(fast24 * 100).toFixed(0)}% przebiegów (za łatwo).`);
  if (cpd2.length && median(cpd2) < 6) warnings.push(`[${strategy}] tylko ${f2(median(cpd2))} kliknięć gracza dziennie w 2. roku (cel ≥ 6; polecenia: ${f2(median(apd2))}).`);
  if (median(apd) < 3) warnings.push(`[${strategy}] tylko ${f2(median(apd))} akcji gracza-bota dziennie w 1. roku (za nudno, cel ≥ 3).`);
  if (strategy === 'breeder' && lastCp && rs.length >= 5) {
    const w = rs.filter((r) => r.snapshots[lastCp]?.farm1?.pos === 1).length / rs.length;
    if (w < 0.3 || w > 0.7) warnings.push(`[breeder] hodowca wygrywa w ${(w * 100).toFixed(0)}% przebiegów (cel 30–70%).`);
  }
  if (bk.farm1 / rs.length > 0.2) warnings.push(`[${strategy}] gracz bankrutuje w ${(100 * bk.farm1 / rs.length).toFixed(0)}% przebiegów.`);
  if ((bk.farm2 + bk.farm3) / (2 * rs.length) > 0.3) warnings.push(`[${strategy}] boty bankrutują zbyt często (${bk.farm2 + bk.farm3} razy).`);
  const l2 = median(lv[2] ?? []);
  const l5 = median(lv[5] ?? []);
  const l7 = median(lv[7] ?? []);
  if (!(l2 <= 2)) warnings.push(`[${strategy}] poziom 2 dopiero w dniu ${f0(l2)} (cel: 1–2).`);
  if (!(l5 >= 4 && l5 <= YEAR / 4 + 4)) warnings.push(`[${strategy}] poziom 5 w dniu ${f0(l5)} (cel: ok. końca 1. pory roku, dzień ${YEAR / 4}).`);
  if (!(l7 >= YEAR * 0.6 && l7 <= YEAR * 1.3)) warnings.push(`[${strategy}] poziom 7 w dniu ${f0(l7)} (cel: ok. końca 1. roku, dzień ${YEAR}).`);
  console.log('');
}

if (runs === 1 && strategies.length === 1) {
  const r = all[0];
  console.log('  Na koniec:', Object.entries(r.final).map(([id, v]) => `${NAMES[id]}: ${v.wealth.toFixed(0)} zł majątku, ${v.hens} kur, poz. ${v.level}, miejsce ${v.pos}`).join(' | '));
}
// ---- etap 4: wygrane strategii (cel: żadna > 55% ani < 15%, mieszana lekko najlepsza) ----
if (runs >= 5 && strategies.length > 1 && checkpoints.length) {
  const lastCp = checkpoints.at(-1);
  const line = strategies.map((st) => {
    const rs = all.filter((r) => r.strategy === st);
    const w = rs.filter((r) => r.snapshots[lastCp]?.farm1?.pos === 1).length / rs.length;
    const wealth = median(rs.map((r) => r.snapshots[lastCp]?.farm1?.wealth ?? NaN));
    if (w > 0.55 || w < 0.15) warnings.push(`[${st}] wygrywa w ${(w * 100).toFixed(0)}% przebiegów (cel 15–55%).`);
    return { st, w, text: `${st} ${(w * 100).toFixed(0)}% (majątek ${f0(wealth)})` };
  });
  console.log(`Wygrane gracza-bota po ${lastCp / YEAR} latach: ${line.map((x) => x.text).join(', ')}`);
  // mieszana ma być „lekko najlepsza” wśród strategii etapu 4
  const mixed = line.find((x) => x.st === 'mixed');
  const rival = line.filter((x) => ['farmer', 'dairy'].includes(x.st));
  if (mixed && rival.some((x) => x.w > mixed.w)) warnings.push(`[mixed] strategia mieszana nie jest najlepsza (${(mixed.w * 100).toFixed(0)}%).`);
}
console.log(warnings.length ? `⚠️  OSTRZEŻENIA BALANSU:\n${warnings.map((w) => `  - ${w}`).join('\n')}` : '✅ Brak ostrzeżeń balansu.');
console.log('');
