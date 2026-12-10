// Testy Godota bez okna: npm run godot:test [-- filtr]
import { runGodot } from './godot.js';

await runGodot(['--import'], { quiet: true, timeout: 600 });
const r = await runGodot(['--script', 'res://tests/run_tests.gd', '--', ...process.argv.slice(2)]);
if (r.scriptErrors) console.log(`\n✗ Błędy skryptów GDScript: ${r.scriptErrors}`);
process.exit(r.code !== 0 || r.scriptErrors ? 1 : 0);
