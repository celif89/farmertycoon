// Cele gracza w HUD (po kolei): własne cele startu (starts.json → goals), potem wspólne (balance.json → goals, lista starts.json → then).
import { farmWealth } from './ranking.js';
import { findFarm } from './state.js';
import { addXp } from './progression.js';

const goalChecks = {
  henCount: (state, data, farm, goal) => farm.animals.filter((a) => a.stage === 'adult' && a.sex === 'hen').length,
  stat: (state, data, farm, goal) => farm.stats[goal.stat] ?? 0,
  inventory: (state, data, farm, goal) => Math.floor(farm.inventory[goal.item] ?? 0),
  coopLevel: (state, data, farm) => Math.max(0, ...farm.coops.map((c) => c.level)),
  wealthAbove: (state, data, farm, goal) => {
    const other = findFarm(state, goal.farmId);
    return other && farmWealth(data, farm, state) > farmWealth(data, other, state) ? 1 : 0;
  },
  gardenBeds: (state, data, farm) => (farm.beds ?? []).filter((b) => b.garden && !b.cover && !b.patch).length,
  pigWeight: (state, data, farm) => Math.floor(Math.max(0, ...(farm.livestock ?? []).filter((a) => a.species === 'pig').map((a) => a.weight ?? 0))),
  hiveCount: (state, data, farm) => (farm.hives ?? []).length,
  honeyTypes: (state, data, farm) => Object.keys(farm.honeyTypes ?? {}).length,
  rabbitCount: (state, data, farm) => (farm.livestock ?? []).filter((a) => a.species === 'rabbit').length,
  bookRarity: (state, data, farm, goal) => Object.keys(farm.book ?? {}).filter((b) => data.breeds.breeds[b]?.rarity === goal.rarity || (data.breeds.rarities.find((r) => r.id === data.breeds.breeds[b]?.rarity)?.rank ?? 0) >= (data.breeds.rarities.find((r) => r.id === goal.rarity)?.rank ?? 9)).length,
};

/** Lista celów gospodarstwa: cele startu + wybrane wspólne. */
export function goalList(data, farm) {
  const start = data.starts?.starts?.[farm.development?.start];
  if (!start) return data.balance.goals;
  const common = (start.then ?? []).map((id) => data.balance.goals.find((g) => g.id === id)).filter(Boolean);
  return [...(start.goals ?? []), ...common];
}

export function currentGoal(farm, data) {
  return goalList(data, farm).find((g) => !farm.goals.completed.includes(g.id)) ?? null;
}

/** Wartość dowolnego celu (też dla scenariuszy). */
export function goalValue(state, data, farm, goal) {
  return goalChecks[goal.type]?.(state, data, farm, goal) ?? 0;
}

export function goalProgress(state, data, farm, goal = currentGoal(farm, data)) {
  if (!goal) return null;
  const value = goalValue(state, data, farm, goal);
  return { goal, value: Math.min(value, goal.target), target: goal.target, done: value >= goal.target };
}

/** Sprawdza bieżący cel każdego gospodarstwa gracza (cele są po kolei). */
export function updateGoals(state, data) {
  const events = [];
  for (const farm of state.farms) {
    if (farm.ownerType !== 'player' || state.mode?.type !== 'free' && state.mode) continue; // scenariusz i piaskownica mają własne cele
    let g = currentGoal(farm, data);
    while (g && goalProgress(state, data, farm, g).done) {
      farm.goals.completed.push(g.id);
      events.push({ type: 'goalCompleted', farmId: farm.id, goalId: g.id, title: g.title, message: g.message });
      addXp(data, farm, 'goalCompleted', 1, events);
      g = currentGoal(farm, data);
    }
  }
  return events;
}
