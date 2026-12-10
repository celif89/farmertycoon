// Przypadki testu zgodności JS ↔ Godot (etap 6a).
// Każdy przypadek: nowa gra (opcje jak w Simulation.newGame) albo start z zapisu, gracz-bot (autopilot) z profilem
// strategii, 2 lata gry (80 dni). Boty-sąsiedzi grają same – tymi samymi regułami.
import { gameData } from '../../src/sim/index.js';

const data = gameData;
export const YEARS = 2;
export const DAYS = YEARS * data.balance.time.daysPerSeason * data.balance.time.seasons.length;
const STRATEGIES = ['careful', 'aggressive', 'breeder', 'orders', 'farmer', 'dairy', 'mixed', 'allround'];

export function allCases() {
  const cases = [];
  let s = 0;
  // każdy start × każdy poziom trudności × 2 ziarna (raz konkurenci klasyczni, raz losowi)
  for (const start of data.starts.order) {
    for (const lvl of data.difficulty.levels) {
      for (const [k, seed] of [[0, 101], [1, 202]]) {
        const profile = STRATEGIES[s++ % STRATEGIES.length];
        cases.push({
          id: `${start}-${lvl.id}-${seed}`,
          start: { kind: 'new', options: { seed, difficulty: lvl.id, start, code: null, rivals: k ? 'random' : 'classic' } },
          profile,
        });
      }
    }
  }
  // każdy scenariusz
  for (const id of data.scenarios.order) {
    cases.push({ id: `scenariusz-${id}`, start: { kind: 'new', options: { seed: 77, playSeed: 77, difficulty: 'normal', mode: 'scenario', scenario: id, rivals: 'classic' } }, profile: 'careful' });
  }
  // piaskownica
  cases.push({ id: 'piaskownica', start: { kind: 'new', options: { seed: 33, difficulty: 'normal', mode: 'sandbox', start: 'kurnik', rivals: 'classic' } }, profile: 'allround' });
  // własny poziom trudności
  cases.push({ id: 'wlasna-trudnosc', start: { kind: 'new', options: { seed: 55, difficulty: 'custom', customDifficulty: { startCash: 120, eventFrequency: 1.8, priceVolatility: 0.12 }, start: 'swinka', rivals: 'random' } }, profile: 'mixed' });
  // rozbudowane gospodarstwo (40 kur, obora, chlewik, zagony) – stan startowy buduje JS, Godot zaczyna z tego zapisu
  cases.push({ id: 'rozbudowane', start: { kind: 'bigfarm', options: { seed: 9, difficulty: 'normal', start: 'kurnik', rivals: 'classic' } }, profile: 'mixed' });
  // zapis z przeglądarki: JS gra 20 dni, zapisuje (serializeSave), Godot wczytuje i oba grają dalej 30 dni
  cases.push({ id: 'zapis-js', start: { kind: 'saveAfter', options: { seed: 404, difficulty: 'normal', start: 'pasieka', rivals: 'classic' }, days: 20 }, profile: 'careful', days: 30 });
  // stare zapisy z przeglądarki (wersja 4 i 6) – migracje, potem 30 dni
  cases.push({ id: 'zapis-v4', start: { kind: 'file', file: 'godot/tests/fixtures/saves/browser-v4.json' }, profile: 'careful', days: 30 });
  cases.push({ id: 'zapis-v6', start: { kind: 'file', file: 'godot/tests/fixtures/saves/browser-v6-sandbox.json' }, profile: 'mixed', days: 30 });
  return cases;
}
