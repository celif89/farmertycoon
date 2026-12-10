// TEST ZGODNOŚCI JS ↔ GODOT (etap 6a):  npm run parity [-- --case kurnik,scenariusz --jobs 4 --fresh]
// 1. Wersja JS (wzorzec) generuje złote przebiegi (scripts/parity/golden.js) → godot/tests/parity/golden/*.json
// 2. Godot bez okna odtwarza je dzień po dniu (godot/tests/parity_runner.gd), kilka procesów naraz.
// 3. Przy rozbieżności: pierwszy dzień i pierwsze różniące się pole stanu, z wartościami po obu stronach.
// Zgodność musi wynosić 100%. Złotych przebiegów NIE poprawiamy pod Godota – błąd szukamy w tłumaczeniu.
import { mkdirSync, writeFileSync, readFileSync, existsSync, readdirSync, statSync, rmSync } from 'node:fs';
import { join, relative } from 'node:path';
import { createHash } from 'node:crypto';
import { cpus } from 'node:os';
import { allCases } from './parity/cases.js';
import { runCase } from './parity/golden.js';
import { canonNum } from './parity/canon.js';
import { dataDiff } from './sync-data.js';
import { runGodot, ROOT } from './godot.js';

const args = process.argv.slice(2);
const arg = (name, fallback) => {
  const i = args.indexOf(`--${name}`);
  return i >= 0 && args[i + 1] !== undefined ? args[i + 1] : fallback;
};
const GOLDEN = join(ROOT, 'godot/tests/parity/golden');
const OUT = join(ROOT, 'godot/tests/parity/out');
const filter = arg('case', null);
const jobs = Number(arg('jobs', Math.max(1, Math.min(4, cpus().length))));

// --- 0. dane ---
const dd = dataDiff();
if (dd.length) {
  console.error(`✗ godot/data różni się od src/data – uruchom npm run sync-data:\n  ${dd.join('\n  ')}`);
  process.exit(1);
}

// --- 1. złote przebiegi (odświeżane, gdy zmieni się kod JS, dane albo skrypty testu) ---
function fingerprint() {
  const h = createHash('sha1');
  const walk = (dir) => {
    for (const f of readdirSync(dir).sort()) {
      const p = join(dir, f);
      if (statSync(p).isDirectory()) walk(p);
      else if (/\.(js|json)$/.test(f)) h.update(relative(ROOT, p)).update(readFileSync(p));
    }
  };
  for (const d of ['src/sim', 'src/data', 'scripts/parity', 'godot/tests/fixtures/saves']) walk(join(ROOT, d));
  return h.digest('hex');
}
let cases = allCases();
if (filter) cases = cases.filter((c) => filter.split(',').some((f) => c.id.includes(f)));
if (!cases.length) {
  console.error('Brak przypadków pasujących do --case');
  process.exit(1);
}
mkdirSync(GOLDEN, { recursive: true });
const fp = fingerprint();
const fpFile = join(GOLDEN, 'fingerprint.txt');
if (args.includes('--fresh') || !existsSync(fpFile) || readFileSync(fpFile, 'utf8') !== fp) {
  for (const f of readdirSync(GOLDEN)) rmSync(join(GOLDEN, f));
  writeFileSync(fpFile, fp);
}
const t0 = Date.now();
let made = 0;
for (const c of cases) {
  const file = join(GOLDEN, `${c.id}.json`);
  if (existsSync(file)) continue;
  writeFileSync(file, JSON.stringify(runCase(c)));
  made += 1;
}
console.log(`Złote przebiegi (JS): ${cases.length} przypadków${made ? `, wygenerowano ${made} w ${((Date.now() - t0) / 1000).toFixed(0)} s` : ' (z pamięci)'}`);

if (args.includes('--golden-only')) process.exit(0);

// --- 2. Godot ---
rmSync(OUT, { recursive: true, force: true });
mkdirSync(OUT, { recursive: true });
await runGodot(['--import'], { quiet: true, timeout: 600 });
const groups = Array.from({ length: Math.min(jobs, cases.length) }, () => []);
const weight = (c) => (c.id === 'rozbudowane' ? 12 : 1) * (c.days ?? 80);
const load = groups.map(() => 0);
for (const c of [...cases].sort((a, b) => weight(b) - weight(a))) {
  const i = load.indexOf(Math.min(...load));
  groups[i].push(c);
  load[i] += weight(c);
}
const t1 = Date.now();
const runs = await Promise.all(groups.map((g) => runGodot(['--script', 'res://tests/parity_runner.gd', '--', ...g.map((c) => `res://tests/parity/golden/${c.id}.json`)], {
  onLine: (l) => {
    if (/^[✓✗]/.test(l) || /SCRIPT ERROR|Parse Error/.test(l)) console.log(l);
  },
})));
const scriptErrors = runs.reduce((s, r) => s + r.scriptErrors, 0);

// --- 3. wyniki i dokładne miejsce rozbieżności ---
const short = (v) => {
  const s = JSON.stringify(v);
  return s === undefined ? 'brak' : s.length > 300 ? `${s.slice(0, 300)}…` : s;
};
/** Pierwsza różnica dwóch stanów (klucze w kolejności alfabetycznej, null = brak, liczby z dokładnością 1e-6). */
function firstDiff(a, b, path = 'state') {
  const isNull = (x) => x === null || x === undefined;
  if (isNull(a) && isNull(b)) return null;
  if (typeof a === 'number' && typeof b === 'number') return canonNum(a) === canonNum(b) ? null : { path, js: a, godot: b };
  if (typeof a !== typeof b || isNull(a) || isNull(b) || Array.isArray(a) !== Array.isArray(b)) return { path, js: a, godot: b };
  if (Array.isArray(a)) {
    for (let i = 0; i < Math.max(a.length, b.length); i++) {
      const d = firstDiff(a[i], b[i], `${path}[${i}]`);
      if (d) return d;
    }
    if (a.length !== b.length) return { path: `${path}.length`, js: a.length, godot: b.length };
    return null;
  }
  if (typeof a === 'object') {
    const keys = [...new Set([...Object.keys(a), ...Object.keys(b)])].sort();
    for (const k of keys) {
      const d = firstDiff(a[k], b[k], `${path}.${k}`);
      if (d) return d;
    }
    return null;
  }
  return a === b ? null : { path, js: a, godot: b };
}

const results = [];
for (const c of cases) {
  const f = join(OUT, `${c.id}.result.json`);
  const r = existsSync(f) ? JSON.parse(readFileSync(f, 'utf8')) : { id: c.id, ok: false, daysOk: 0, diff: { what: 'Godot nie skończył przypadku (błąd skryptu albo limit czasu)' } };
  results.push(r);
}
const failed = results.filter((r) => !r.ok);
const totalDays = results.reduce((s, r) => s + r.daysOk, 0);
console.log('');
for (const r of failed) {
  const d = r.diff ?? {};
  console.log(`✗ ${r.id}: zgodnych dni ${r.daysOk}, pierwsza rozbieżność – dzień ${d.day ?? '?'}: ${d.what ?? '?'}`);
  if (d.error) console.log(`    błąd: ${d.error}`);
  if (d.cmdIndex !== undefined) console.log(`    polecenie #${d.cmdIndex}:\n      JS:    ${short(d.cmdJs)}\n      Godot: ${short(d.cmdGodot)}`);
  for (const n of (d.numbers ?? []).slice(0, 6)) console.log(`    ${n.farm}.${n.field}: JS ${short(n.js)} | Godot ${short(n.godot)}`);
  for (const p of (d.prices ?? []).slice(0, 4)) console.log(`    cena ${p.item}: JS ${p.js} | Godot ${p.godot}`);
  if (d.parts?.length) console.log(`    różne części stanu: ${d.parts.slice(0, 12).join(', ')}${d.parts.length > 12 ? '…' : ''}`);
  // pełne porównanie pole po polu (JS liczy stan z tego dnia jeszcze raz)
  const dump = join(OUT, `${r.id}.day${d.day}.json`);
  if (d.day !== undefined && existsSync(dump) && !args.includes('--no-diff')) {
    const c = cases.find((x) => x.id === r.id);
    let jsState;
    if (d.day === 0) {
      jsState = JSON.parse(JSON.stringify((await import('./parity/golden.js')).startCase(c).sim.state));
    } else jsState = runCase(c, { dumpDay: d.day }).dump;
    const fd = firstDiff(jsState, JSON.parse(readFileSync(dump, 'utf8')));
    if (fd) console.log(`    PIERWSZE RÓŻNE POLE: ${fd.path}\n      JS:    ${short(fd.js)}\n      Godot: ${short(fd.godot)}`);
    else console.log('    (pełne stany równe – różnica w poleceniach albo zdarzeniach)');
  }
}
const okN = results.length - failed.length;
const summary = { cases: results.length, ok: okN, percent: Math.round((okN / results.length) * 1000) / 10, daysCompared: totalDays, seconds: Math.round((Date.now() - t1) / 1000), results };
writeFileSync(join(OUT, 'summary.json'), JSON.stringify(summary, null, 1));
console.log(`\nZgodność: ${okN}/${results.length} przypadków (${summary.percent}%), ${totalDays} dni porównanych, Godot ${summary.seconds} s${scriptErrors ? `, błędy skryptów: ${scriptErrors}` : ''}`);
process.exit(failed.length || scriptErrors ? 1 : 0);
