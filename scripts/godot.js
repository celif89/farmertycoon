// Uruchamianie Godota bez okna (testy, test zgodności, raport balansu).
//   node scripts/godot.js <argumenty dla Godota...>
// Szuka programu Godot: zmienna GODOT, potem `godot` w PATH, potem /Applications/Godot.app (Mac).
// Godot przy błędzie skryptu potrafi się „zawiesić” zamiast zakończyć – dlatego: limit czasu (GODOT_TIMEOUT, s)
// i błąd, gdy w wyjściu pojawi się „SCRIPT ERROR” / „Parse Error”.
import { spawn, spawnSync } from 'node:child_process';
import { existsSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { join, dirname } from 'node:path';

export const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..');
export const PROJECT = join(ROOT, 'godot');

export function godotBin() {
  if (process.env.GODOT) return process.env.GODOT;
  for (const name of ['godot', 'godot4']) {
    const r = spawnSync(process.platform === 'win32' ? 'where' : 'which', [name], { encoding: 'utf8' });
    if (r.status === 0 && r.stdout.trim()) return r.stdout.trim().split('\n')[0];
  }
  for (const p of ['/Applications/Godot.app/Contents/MacOS/Godot', '/Applications/Godot_mono.app/Contents/MacOS/Godot']) if (existsSync(p)) return p;
  throw new Error('Nie znalazłem Godota. Ustaw zmienną GODOT (ścieżka do programu Godot 4).');
}

/** Uruchamia Godota; zwraca { code, out, scriptErrors }. */
export function runGodot(args, { timeout = Number(process.env.GODOT_TIMEOUT ?? 1800), quiet = false, onLine } = {}) {
  return new Promise((resolve) => {
    const child = spawn(godotBin(), ['--headless', '--path', PROJECT, ...args], { stdio: ['ignore', 'pipe', 'pipe'] });
    let out = '';
    let scriptErrors = 0;
    let buf = '';
    const onData = (d) => {
      const s = d.toString();
      out += s;
      buf += s;
      let i;
      while ((i = buf.indexOf('\n')) >= 0) {
        const line = buf.slice(0, i);
        buf = buf.slice(i + 1);
        if (/SCRIPT ERROR|Parse Error|Failed to load script/.test(line)) scriptErrors += 1;
        if (onLine) onLine(line);
        else if (!quiet && !line.startsWith('Godot Engine v')) console.log(line);
      }
    };
    child.stdout.on('data', onData);
    child.stderr.on('data', onData);
    const timer = setTimeout(() => {
      out += `\n[przekroczony limit czasu ${timeout} s – Godot zatrzymany]\n`;
      if (!quiet) console.log(`[przekroczony limit czasu ${timeout} s – Godot zatrzymany]`);
      child.kill('SIGKILL');
    }, timeout * 1000);
    child.on('close', (code) => {
      clearTimeout(timer);
      if (buf && !quiet) console.log(buf);
      resolve({ code: code ?? 1, out, scriptErrors });
    });
  });
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const r = await runGodot(process.argv.slice(2));
  process.exit(r.code !== 0 ? r.code : r.scriptErrors ? 1 : 0);
}
