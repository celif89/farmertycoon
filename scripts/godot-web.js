// Eksport gry z Godota do przeglądarki: dist/godot/ (na stronie: …/farmertycoon/godot/).
//   npm run godot:web [-- --out folder] [--debug]
// Potrzebne szablony eksportu „Web” (w edytorze: Edytor → Zarządzaj szablonami eksportu; w CI pobiera je workflow).
// Uruchamiaj PO `npm run build` – Vite czyści folder dist/.
import { existsSync, mkdirSync, rmSync, statSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { ROOT, runGodot } from './godot.js';

const args = process.argv.slice(2);
const i = args.indexOf('--out');
const out = i >= 0 ? resolve(args[i + 1]) : join(ROOT, 'dist', 'godot');
rmSync(out, { recursive: true, force: true });
mkdirSync(out, { recursive: true });
const quiet = { quiet: true, timeout: 600 };
await runGodot(['--import'], quiet);
const r = await runGodot([args.includes('--debug') ? '--export-debug' : '--export-release', 'Web', join(out, 'index.html')], quiet);
const files = ['index.html', 'index.js', 'index.wasm', 'index.pck'];
if (r.code !== 0 || r.scriptErrors || /^ERROR:/m.test(r.out) || files.some((f) => !existsSync(join(out, f)))) {
  console.log(r.out.split('\n').filter((l) => !/savepack|Storing File/.test(l)).join('\n'));
  console.error('Eksport do przeglądarki nie powiódł się.');
  process.exit(1);
}
console.log(`Gra w przeglądarce: ${out}`);
for (const f of files) console.log(`  ${f}  ${(statSync(join(out, f)).size / 1e6).toFixed(1)} MB`);
