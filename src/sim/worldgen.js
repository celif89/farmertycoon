// Generator świata z kodu wsi (etap 5). Dane i wagi: src/data/worldgen.json.
// Ten sam kod wsi (i ten sam start) = ta sama wieś: gleba, teren, położenie działki, cechy działki
// (stary sad, staw, skraj lasu, łąka kwietna, zrujnowana stodoła), mieszkańcy i ich upodobania,
// najbliższy sąsiad, charakter roku (podpowiadany plotkami) i to, co kwitnie w okolicy (dla pszczół).
// Generator ma własny generator liczb z ziarnem (nie rusza state.rng), a niegrywalne światy odrzuca.
import { random, randomInt, seedToUint32 } from './rng.js';

const W = (data) => data.worldgen;

/** Kod wsi: wielkie litery i cyfry z alfabetu (bez mylących O/0, I/1). */
export function normalizeCode(data, code) {
  const alpha = W(data).code.alphabet;
  return String(code ?? '').toUpperCase().split('').filter((ch) => alpha.includes(ch)).join('').slice(0, W(data).code.length);
}

/** Kod z liczby (np. z losowania w UI albo z ziarna starej gry). */
export function codeFromNumber(data, n) {
  const { alphabet, length } = W(data).code;
  let v = Math.abs(Math.floor(n)) >>> 0;
  let out = '';
  for (let i = 0; i < length; i++) {
    out += alphabet[v % alphabet.length];
    v = Math.floor(v / alphabet.length) ^ (i * 2654435761 >>> 7);
    v >>>= 0;
  }
  return out;
}

/** Ziarno gry z kodu wsi. */
export function codeToSeed(data, code) {
  return seedToUint32(`wies:${normalizeCode(data, code)}`);
}

function weighted(rs, defs) {
  const entries = Object.entries(defs).filter(([k, d]) => !k.startsWith('_') && (d.weight ?? 1) > 0);
  const total = entries.reduce((s, [, d]) => s + (d.weight ?? 1), 0);
  let r = random(rs) * total;
  for (const [k, d] of entries) if ((r -= d.weight ?? 1) <= 0) return k;
  return entries[0][0];
}

function weightedCount(rs, table) {
  return Number(weighted(rs, Object.fromEntries(Object.entries(table).map(([k, w]) => [k, { weight: w }]))));
}

function pickDistinct(rs, defs, n, exclude = []) {
  const pool = Object.fromEntries(Object.entries(defs).filter(([k]) => !k.startsWith('_') && !exclude.includes(k)));
  const out = [];
  while (out.length < n && Object.keys(pool).length) {
    const k = weighted(rs, pool);
    out.push(k);
    delete pool[k];
  }
  return out;
}

function shuffle(rs, list) {
  const a = [...list];
  for (let i = a.length - 1; i > 0; i--) {
    const j = Math.floor(random(rs) * (i + 1));
    [a[i], a[j]] = [a[j], a[i]];
  }
  return a;
}

/** Jedna próba losowania świata. */
function rollWorld(data, code, attempt, start) {
  const G = W(data);
  const rs = { rng: seedToUint32(`swiat:${code}:${attempt}`) };
  const soil = weighted(rs, G.soils);
  const terrain = weighted(rs, G.terrains);
  const location = weighted(rs, G.locations);
  const nFeat = weightedCount(rs, G.features.count);
  const forced = data.starts?.starts?.[start]?.setup?.feature;
  const features = pickDistinct(rs, G.features.defs, nFeat, forced ? [forced] : []);
  if (forced) features.unshift(forced);
  while (features.length > 2) features.pop();
  const year = weighted(rs, G.years);
  const surroundings = pickDistinct(rs, G.surroundings.defs, weightedCount(rs, G.surroundings.count));
  // mieszkańcy: imiona i upodobania przypisane do domów; najbliższy sąsiad – dom najbliżej bramy gracza
  const names = shuffle(rs, G.village.firstNames);
  const houses = G.village.houses.map((h, i) => ({
    id: h.id,
    name: names[i % names.length],
    trait: weighted(rs, G.village.traits),
    style: randomInt(rs, 0, G.village.styles - 1),
  }));
  const gate = data.map.plots[data.balance.start.playerPlotId].gate;
  const dist = (h) => Math.hypot(h.x - gate.x, h.z - gate.z);
  const nearest = [...G.village.houses].sort((a, b) => dist(a) - dist(b));
  const neighbour = nearest[randomInt(rs, 0, Math.min(2, nearest.length - 1))].id;
  // resztki: kilka domów (oszczędni zawsze), najbliższe częściej
  const scrapsHouses = houses.filter((h) => G.village.traits[h.trait].scraps).map((h) => h.id);
  for (const h of shuffle(rs, nearest.slice(0, 6))) {
    if (scrapsHouses.length >= G.village.scrapsHouses) break;
    if (!scrapsHouses.includes(h.id) && random(rs) < 0.6) scrapsHouses.push(h.id);
  }
  const forage = {};
  for (const s of surroundings) {
    for (const [type, bySeason] of Object.entries(G.surroundings.defs[s].forage)) {
      forage[type] = forage[type] ?? {};
      for (const [season, v] of Object.entries(bySeason)) forage[type][season] = v; // okno kwitnienia [siła, od, do]
    }
  }
  return {
    code, attempt, soil, terrain, location,
    features, year, surroundings, forage,
    village: { houses, neighbour, scrapsHouses },
    featureSeed: randomInt(rs, 0, 1e9),
  };
}

/** Pożytek z okolicy i cech działki w danej porze (bez upraw gracza) – do odrzucania światów. */
export function worldForage(data, world, season) {
  const F = data.bees.forage;
  const v = (x) => (Array.isArray(x) ? x[0] * ((x[2] - x[1] + 1) / data.balance.time.daysPerSeason) : x ?? 0); // średnio w porze roku
  let sum = F.wild[season] ?? 0;
  for (const f of world.features) for (const bySeason of Object.values(F.features[f] ?? {})) sum += v(bySeason[season]);
  for (const bySeason of Object.values(world.forage)) sum += v(bySeason[season]);
  return sum;
}

/** Czy świat nadaje się do wybranego startu (worldgen.json → rules). */
export function isPlayable(data, world, start) {
  const R = W(data).rules[start];
  if (!R) return true;
  if (R.minForage) for (const [season, min] of Object.entries(R.minForage)) if (worldForage(data, world, season) < min) return false;
  if (R.minScrapsHouses && world.village.scrapsHouses.length < R.minScrapsHouses) return false;
  if (R.forbid?.some(([soil, terrain]) => world.soil === soil && world.terrain === terrain)) return false;
  return true;
}

/** Świat dla kodu wsi i startu: losuje, aż trafi na grywalny (maks. maxTries prób, potem bezpieczna poprawka). */
export function generateWorld(data, code, { start = 'kurnik' } = {}) {
  const norm = normalizeCode(data, code) || codeFromNumber(data, 1);
  let world = null;
  for (let attempt = 0; attempt < W(data).maxTries; attempt++) {
    world = rollWorld(data, norm, attempt, start);
    if (isPlayable(data, world, start)) return world;
  }
  // awaryjnie: dokładamy łąkę kwietną / pola rzepaku / domy z resztkami, żeby start miał sens
  if (start === 'pasieka') {
    if (!world.features.includes('flowerMeadow')) world.features = ['flowerMeadow', ...world.features].slice(0, 2);
    world.forage.rapeseed = { spring: Math.max(world.forage.rapeseed?.spring ?? 0, 0.25) };
    world.surroundings = [...new Set([...world.surroundings, 'rapeseedFields'])];
  }
  if (start === 'swinka') world.village.scrapsHouses = world.village.houses.slice(0, W(data).village.scrapsHouses).map((h) => h.id);
  if (start === 'ogrodek' && world.soil === 'light' && world.terrain === 'hill') world.terrain = 'flat';
  world.fixed = true;
  return world;
}

/** Modyfikatory parametrów ze świata (gleba, teren, położenie, cechy) – dla farm.mods gracza. */
export function worldMods(data, world) {
  const G = W(data);
  const mods = [
    ...(G.soils[world.soil]?.mods ?? []),
    ...(G.terrains[world.terrain]?.mods ?? []),
    ...(G.locations[world.location]?.mods ?? []),
  ];
  for (const f of world.features) mods.push(...(G.features.defs[f]?.mods ?? []));
  return mods.map((m) => ({ ...m, source: 'world' }));
}

/** Krótki opis świata (ekran nowej gry, panel F9). */
export function describeWorld(data, world) {
  const G = W(data);
  const featureNames = world.features.map((f) => `${G.features.defs[f].icon} ${G.features.defs[f].name}`);
  const neighbour = world.village.houses.find((h) => h.id === world.village.neighbour);
  return {
    soil: G.soils[world.soil].name,
    soilDesc: G.soils[world.soil].desc,
    terrain: G.terrains[world.terrain].name,
    location: G.locations[world.location].name,
    features: featureNames,
    surroundings: world.surroundings.map((s) => G.surroundings.defs[s].name),
    neighbour: neighbour ? `${neighbour.name} (${G.village.traits[neighbour.trait].text})` : '',
  };
}

/** Plotka o charakterze roku (nie zdradzamy wprost). */
export function yearGossip(data, world, rs) {
  const lines = W(data).years[world?.year]?.gossip ?? [];
  return lines.length ? lines[Math.floor(random(rs) * lines.length)] : null;
}

/** Mnożnik wagi pogody dla charakteru roku. */
export function yearWeatherFactor(data, world, type) {
  return W(data).years[world?.year]?.weather?.[type] ?? 1;
}

export function yearFactor(data, world, key) {
  return W(data).years[world?.year]?.[key] ?? 1;
}

/** Ile razy mieszkańcy lubią daną kategorię towaru (zamówienia, stoisko): 1 + (likeFactor−1) × udział domów. */
export function villageLikes(data, world, category) {
  if (!world?.village) return 1;
  const G = W(data).village;
  const n = world.village.houses.filter((h) => G.traits[h.trait]?.likes?.includes(category)).length;
  return 1 + (G.likeFactor - 1) * (n / Math.max(1, world.village.houses.length)) * 3;
}
