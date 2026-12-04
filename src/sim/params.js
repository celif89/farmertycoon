// Parametry symulacji z modyfikatorami.
// Umiejętności (skills.json) i poziom trudności (difficulty.json) NIE są sprawdzane
// w kodzie przez if-y – zamiast tego każda liczba, którą mogą zmienić, przechodzi przez param().
// Przykład: param(data, farm, 'layRate', 0.8) → 0.88, jeśli gospodarz ma „Dobrą nioskę”.

/** Wszystkie efekty umiejętności danego gospodarstwa dla parametru `name`. */
function skillEffects(data, farm, name) {
  const out = [];
  if (!farm) return out;
  for (const id of farm.skills) {
    const node = data.skills.nodes.find((n) => n.id === id);
    if (!node) continue;
    for (const e of node.effects) if (e.param === name) out.push(e);
  }
  // etap 5: szczeble drzewka rozwoju też mogą mieć efekty (np. „Tucz na skalę” – szybszy przyrost)
  for (const id of farm.development?.owned ?? []) {
    for (const br of data.development?.branches ?? []) {
      const r = br.rungs.find((x) => x.id === id);
      if (r?.effects) for (const e of r.effects) if (e.param === name) out.push(e);
    }
  }
  // modyfikatory gospodarstwa: start, scenariusz, gleba (zwykła lista { param, op, value } w stanie)
  for (const e of farm.mods ?? []) if (e.param === name) out.push(e);
  return out;
}

/** Wartość parametru po zastosowaniu umiejętności gospodarstwa. */
export function param(data, farm, name, base = 0) {
  let value = base;
  for (const e of skillEffects(data, farm, name)) {
    if (e.op === 'mul') value *= e.value;
    else if (e.op === 'add') value += e.value;
  }
  return value;
}

/** Parametr poziomu trudności (gotówka startowa, częstość zdarzeń, agresja botów...). */
export function difficultyParam(state, name) {
  return state.settings.difficulty.params[name];
}

/** Rozwiązuje ustawienia trudności: preset albo własne ustawienia. */
export function resolveDifficulty(data, level = data.difficulty.default, custom = null) {
  const preset = data.difficulty.levels.find((l) => l.id === level) ?? data.difficulty.levels.find((l) => l.id === data.difficulty.default);
  if (level === 'custom' && custom) {
    const base = data.difficulty.levels.find((l) => l.id === data.difficulty.default);
    return { level: 'custom', rank: 3, params: { ...base.params, ...custom } };
  }
  return { level: preset.id, rank: preset.rank, params: { ...preset.params } };
}
