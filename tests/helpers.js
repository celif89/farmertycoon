import { Simulation, gameData, cloneData } from '../src/sim/index.js';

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
