// Doświadczenie (PD), poziomy, odblokowania i drzewko umiejętności.
// Liczby w src/data/progression.json i src/data/skills.json.

/** Ile PD potrzeba, żeby z poziomu `level` wejść na następny. */
export function xpForNextLevel(data, level) {
  const c = data.progression.xpCurve;
  return Math.round(c.base * level ** c.exponent);
}

/** Łączna liczba PD potrzebna do osiągnięcia poziomu `level` od zera. */
export function totalXpForLevel(data, level) {
  let sum = 0;
  for (let l = 1; l < level; l++) sum += xpForNextLevel(data, l);
  return sum;
}

/** Postęp w obrębie poziomu: { level, into, need }. */
export function levelProgress(data, farm) {
  const base = totalXpForLevel(data, farm.level);
  return { level: farm.level, into: farm.xp - base, need: xpForNextLevel(data, farm.level) };
}

/** Na którym poziomie odblokowuje się dana rzecz (np. 'market'); null = od początku. */
export function unlockLevel(data, feature) {
  for (const [lvl, list] of Object.entries(data.progression.unlocks)) if (list.includes(feature)) return Number(lvl);
  return null;
}

export function isUnlocked(data, farm, feature) {
  if (!feature) return true;
  const lvl = unlockLevel(data, feature);
  return lvl === null || farm.level >= lvl;
}

/** Odblokowania na danym poziomie (lista nazw). */
export function unlocksAt(data, level) {
  return (data.progression.unlocks[level] ?? []).map((id) => ({ id, name: data.progression.unlockNames[id] ?? id }));
}

/**
 * Dodaje PD (ilość = progression.json → xp[reason] × qty). Zwraca zdarzenia (awanse).
 * @param reason klucz z progression.json → xp, np. 'eggCollected'
 */
export function addXp(data, farm, reason, qty = 1, events = []) {
  const per = data.progression.xp[reason];
  if (per === undefined) throw new Error(`Nieznane źródło PD: ${reason}`);
  return addXpRaw(data, farm, per * qty, reason, events);
}

export function addXpRaw(data, farm, amount, reason, events = []) {
  if (amount <= 0) return events;
  farm.xp += amount;
  events.push({ type: 'xpGained', farmId: farm.id, amount, reason });
  while (farm.level < data.progression.maxLevel && farm.xp >= totalXpForLevel(data, farm.level + 1)) {
    farm.level += 1;
    farm.skillPoints += 1;
    events.push({ type: 'levelUp', farmId: farm.id, level: farm.level, unlocks: unlocksAt(data, farm.level) });
  }
  return events;
}

/** Premia za pierwszy raz (np. pierwsza sprzedaż na targu). */
export function markFirst(data, farm, key, events = []) {
  if (farm.firsts.includes(key)) return events;
  farm.firsts.push(key);
  events.push({ type: 'firstTime', farmId: farm.id, key, title: data.progression.firsts[key] ?? key });
  return addXp(data, farm, 'firstTime', 1, events);
}

// ---------- umiejętności ----------
export function skillNode(data, id) {
  return data.skills.nodes.find((n) => n.id === id) ?? null;
}

/** Czy można wykupić umiejętność: { ok, reason }. */
export function canLearnSkill(data, farm, id) {
  const node = skillNode(data, id);
  if (!node) return { ok: false, reason: 'unknownSkill' };
  if (farm.skills.includes(id)) return { ok: false, reason: 'skillOwned' };
  if (farm.skillPoints < node.cost) return { ok: false, reason: 'noSkillPoints' };
  if (!node.requires.every((r) => farm.skills.includes(r))) return { ok: false, reason: 'skillLocked' };
  return { ok: true };
}
