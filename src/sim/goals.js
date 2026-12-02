// Cele (na razie jeden mini-cel: „Zbierz 6 kur”). Opisane w balance.json → goals.

const goalChecks = {
  henCount: (state, goal) => ({ value: state.hens.length, done: state.hens.length >= goal.target }),
};

/** Aktualny (pierwszy nieukończony) cel albo null. */
export function currentGoal(state, data) {
  return data.balance.goals.find((g) => !state.goals.completed.includes(g.id)) ?? null;
}

/** Postęp celu: { goal, value, target, done }. */
export function goalProgress(state, data, goal = currentGoal(state, data)) {
  if (!goal) return null;
  const check = goalChecks[goal.type];
  const { value, done } = check(state, goal);
  return { goal, value: Math.min(value, goal.target), target: goal.target, done };
}

/** Sprawdza cele i oznacza ukończone. Zwraca zdarzenia goalCompleted. */
export function updateGoals(state, data) {
  const events = [];
  for (const goal of data.balance.goals) {
    if (state.goals.completed.includes(goal.id)) continue;
    if (goalChecks[goal.type](state, goal).done) {
      state.goals.completed.push(goal.id);
      events.push({ type: 'goalCompleted', goalId: goal.id, title: goal.title, message: goal.message });
    }
  }
  return events;
}
