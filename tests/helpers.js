import { Simulation, gameData, cloneData } from '../src/sim/index.js';
import { setLegacyLevel } from '../src/sim/progression.js';

export const DAY = gameData.balance.time.minutesPerDay;
export const P = 'farm1';

/** Nowa gra z wyłączonymi zdarzeniami losowymi (chyba że events: true). */
export function newSim({ seed = 1, events = false, difficulty = 'normal', data: patch } = {}) {
  const data = cloneData();
  if (!events) for (const d of Object.values(data.events.defs)) d.chance = 0;
  patch?.(data);
  const sim = Simulation.newGame({ seed, difficulty }, data);
  if (!events) sim.state.settings.difficulty.params.eventFrequency = 0;
  return sim;
}

/** Utrzymuje kurniki w porządku (woda i czystość), żeby nie zaburzały testów nieśności. */
export function keepTidy(sim) {
  sim.on('dayStarted', () => {
    for (const f of sim.state.farms) for (const c of f.coops) {
      c.water = 1;
      c.dirt = 0;
    }
  });
}

export function player(sim) {
  return sim.farm(P);
}

/** Przewija czas do konkretnej godziny (dziś albo jutro). */
export function advanceTo(sim, hour) {
  const target = Math.round(hour * 60);
  do sim.step();
  while (sim.state.time.minute % DAY !== target);
}

export { gameData, cloneData };

/** Ustawia poziom gospodarstwa razem ze szczeblami drzewka rozwoju, które odpowiadały mu na starej drabinie. */
export function setLevel(farm, level) {
  setLegacyLevel(gameData, farm, level);
}
