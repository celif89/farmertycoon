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

/** Na którym poziomie odblokowuje się dana rzecz (np. 'land'); null = od początku albo w drzewku rozwoju. */
export function unlockLevel(data, feature) {
  for (const [lvl, list] of Object.entries(data.progression.unlocks)) if (list.includes(feature)) return Number(lvl);
  return null;
}

// ---------- drzewko rozwoju gospodarstwa (etap 5, src/data/development.json) ----------
let rungIndex = null; // dane są stałe – indeks liczymy raz (dla danych z testów – od nowa)
function index(data) {
  if (rungIndex?.data === data.development) return rungIndex;
  const rungs = new Map();
  const byFeature = new Map();
  for (const br of data.development?.branches ?? []) {
    br.rungs.forEach((r, i) => {
      rungs.set(r.id, { ...r, branch: br, step: i });
      for (const f of r.unlocks ?? []) {
        if (!byFeature.has(f)) byFeature.set(f, []);
        byFeature.get(f).push(r.id);
      }
    });
  }
  rungIndex = { data: data.development, rungs, byFeature };
  return rungIndex;
}

export function rungDef(data, id) {
  return index(data).rungs.get(id) ?? null;
}

/** Szczeble, które odblokowują daną funkcję (pusta lista = funkcja spoza drzewka). */
export function rungsFor(data, feature) {
  return index(data).byFeature.get(feature) ?? [];
}

export function ownsRung(farm, id) {
  return Boolean(farm.development?.owned.includes(id));
}

/**
 * Czy funkcja jest dostępna: funkcje z drzewka rozwoju – po kupionym szczeblu (dowolnej gałęzi, która ją daje),
 * pozostałe – od poziomu gospodarza (progression.json → unlocks).
 */
export function isUnlocked(data, farm, feature) {
  if (!feature || farm.unlockAll) return true; // piaskownica: wszystko odblokowane
  const rungs = rungsFor(data, feature);
  if (rungs.length) return rungs.some((id) => ownsRung(farm, id));
  const lvl = unlockLevel(data, feature);
  return lvl === null || farm.level >= lvl;
}

/** Podpowiedź „skąd to wziąć” do okien: „Rozwój: Drób → Wylęg” albo „od poziomu 4”. */
export function unlockHint(data, feature) {
  const id = rungsFor(data, feature)[0];
  if (id) {
    const r = rungDef(data, id);
    return `w Rozwoju: ${r.branch.icon} ${r.branch.name} → ${r.name}`;
  }
  const lvl = unlockLevel(data, feature);
  return lvl ? `od poziomu ${lvl}` : '';
}

/** Czy spełniony jest jeden warunek szczebla: { rung } | { anyOf: [...] } | { item, qty }. */
function requirementMet(farm, req) {
  if (req.rung) return ownsRung(farm, req.rung);
  if (req.anyOf) return req.anyOf.some((r) => requirementMet(farm, r));
  if (req.item) return (farm.inventory[req.item] ?? 0) >= (req.qty ?? 1);
  return true;
}

/** Czy można kupić szczebel: { ok, reason }. */
export function canBuyRung(data, farm, id) {
  const r = rungDef(data, id);
  if (!r) return { ok: false, reason: 'unknownRung' };
  if (ownsRung(farm, id)) return { ok: false, reason: 'rungOwned' };
  const prev = r.branch.rungs[r.step - 1];
  if (prev && !ownsRung(farm, prev.id)) return { ok: false, reason: 'rungLocked' };
  if (!(r.requires ?? []).every((q) => requirementMet(farm, q))) return { ok: false, reason: 'rungRequires' };
  if ((farm.development?.points ?? 0) < (r.points ?? 1)) return { ok: false, reason: 'noDevPoints' };
  if (farm.cash + 1e-9 < (r.cash ?? 0)) return { ok: false, reason: 'notEnoughCash' };
  return { ok: true };
}

/**
 * Szczeble, które odpowiadają poziomowi ze starej drabiny (progression.json → legacyUnlocks):
 * każda gałąź do ostatniego szczebla z funkcją odblokowaną na tym poziomie (z poprzednimi).
 * Używa tego migracja starych zapisów (i testy, które ustawiają poziom wprost).
 */
export function legacyRungs(data, level) {
  const had = new Set();
  for (const [lvl, list] of Object.entries(data.progression.legacyUnlocks ?? {})) {
    if (Number(lvl) <= level) for (const f of list) had.add(f);
  }
  const owned = [];
  for (const br of data.development.branches) {
    let last = br.id === 'poultry' ? 0 : -1; // kurnik był zawsze
    br.rungs.forEach((r, i) => {
      if ((r.unlocks ?? []).some((f) => had.has(f))) last = Math.max(last, i);
    });
    for (let i = 0; i <= last; i++) owned.push(br.rungs[i].id);
  }
  return owned;
}

/** Ustawia poziom gospodarza razem ze szczeblami ze starej drabiny (testy, panel F9). */
export function setLegacyLevel(data, farm, level) {
  farm.level = level;
  const owned = new Set(farm.development.owned);
  for (const id of legacyRungs(data, level)) owned.add(id);
  farm.development.owned = [...owned];
}

/** Pusty stan rozwoju (nowe gospodarstwo). */
export function createDevelopment(start = 'kurnik', freeRungs = []) {
  return { start, points: 0, owned: [...freeRungs] };
}

/** Funkcje odblokowane przez szczebel (nazwy do okien). */
export function rungUnlockNames(data, id) {
  return (rungDef(data, id)?.unlocks ?? []).map((f) => data.progression.unlockNames[f] ?? f);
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
    const dev = data.development?.pointsPerLevel ?? 0;
    if (farm.development) farm.development.points += dev;
    events.push({ type: 'levelUp', farmId: farm.id, level: farm.level, unlocks: unlocksAt(data, farm.level), devPoints: dev });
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
