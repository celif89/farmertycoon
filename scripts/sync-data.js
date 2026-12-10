// Jedno źródło danych gry: src/data/*.json. Godot czyta tylko pliki z własnego projektu,
// więc ten skrypt kopiuje dane do godot/data/ (npm run sync-data).
// Test tests/godotData.test.js (w CI) pilnuje, żeby obie kopie były identyczne.
//   node scripts/sync-data.js          – kopiuje
//   node scripts/sync-data.js --check  – tylko sprawdza (kod wyjścia 1 przy różnicy)
import { readdirSync, readFileSync, writeFileSync, mkdirSync, existsSync, unlinkSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { join, dirname } from 'node:path';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
export const SRC = join(root, 'src/data');
export const DST = join(root, 'godot/data');

export function dataDiff() {
  const src = readdirSync(SRC).filter((f) => f.endsWith('.json')).sort();
  const dst = existsSync(DST) ? readdirSync(DST).filter((f) => f.endsWith('.json')).sort() : [];
  const diff = [];
  for (const f of src) {
    if (!dst.includes(f)) diff.push(`brak godot/data/${f}`);
    else if (readFileSync(join(SRC, f), 'utf8') !== readFileSync(join(DST, f), 'utf8')) diff.push(`różni się ${f}`);
  }
  for (const f of dst) if (!src.includes(f)) diff.push(`nadmiarowy godot/data/${f}`);
  return diff;
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  if (process.argv.includes('--check')) {
    const d = dataDiff();
    if (d.length) {
      console.error(`Dane Godota nie są zsynchronizowane (npm run sync-data):\n  ${d.join('\n  ')}`);
      process.exit(1);
    }
    console.log('Dane Godota zgodne z src/data ✓');
  } else {
    mkdirSync(DST, { recursive: true });
    for (const f of readdirSync(DST)) if (f.endsWith('.json') && !existsSync(join(SRC, f))) unlinkSync(join(DST, f));
    for (const f of readdirSync(SRC).filter((x) => x.endsWith('.json'))) writeFileSync(join(DST, f), readFileSync(join(SRC, f)));
    console.log(`Skopiowano dane do godot/data/ (${readdirSync(SRC).length} plików)`);
  }
}
