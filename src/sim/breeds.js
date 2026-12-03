// Rasy i rzadkość kur (src/data/breeds.json) oraz prosta dziedziczność.
// Pisklę dziedziczy rasę po matce albo ojcu (50/50), z małą szansą na „awans” rzadkości.
import { random, pick } from './rng.js';
import { param } from './params.js';

export function breedDef(data, breedId) {
  return data.breeds.breeds[breedId] ?? data.breeds.breeds.white;
}

export function rarityDef(data, rarityId) {
  return data.breeds.rarities.find((r) => r.id === rarityId) ?? data.breeds.rarities[0];
}

export function rarityOf(data, breedId) {
  return breedDef(data, breedId).rarity;
}

export function rarityRank(data, breedId) {
  return rarityDef(data, rarityOf(data, breedId)).rank;
}

/** Rasy danej rzadkości. */
export function breedsOfRarity(data, rarityId) {
  return Object.entries(data.breeds.breeds).filter(([, b]) => b.rarity === rarityId).map(([id]) => id);
}

/** Klasa jajek danej rasy: 'egg' | 'eggPremium' | 'eggGolden'. */
export function eggClassOf(data, breedId) {
  return breedDef(data, breedId).eggClass ?? 'egg';
}

/**
 * Rasa pisklęcia. mother/father – id ras (ojciec może być null).
 * Zwraca { breed, upgraded }.
 */
export function inheritBreed(state, data, farm, motherBreed, fatherBreed) {
  const inh = data.breeds.inheritance;
  let breed = fatherBreed && random(state) < 0.5 ? fatherBreed : motherBreed;
  const rank = rarityRank(data, breed);
  const pure = fatherBreed && fatherBreed === motherBreed && rank >= 1;
  let chance = (inh.upgrade[rank] ?? 0) * (pure ? inh.pureBredBonus : 1);
  chance = param(data, farm, 'rareChance', chance);
  const rarities = data.breeds.rarities;
  if (rank < rarities.length - 1 && random(state) < chance) {
    const options = breedsOfRarity(data, rarities[rank + 1].id);
    if (options.length) return { breed: pick(state, options), upgraded: true };
  }
  // bardzo mała szansa na legendę z każdego rasowego wylęgu
  if (rank >= 1 && random(state) < param(data, farm, 'rareChance', inh.legendaryFromAny)) {
    const legends = breedsOfRarity(data, rarities.at(-1).id);
    if (legends.length) return { breed: pick(state, legends), upgraded: true };
  }
  return { breed, upgraded: false };
}

/** Wpis do Księgi kur gospodarstwa. */
export function recordInBook(state, data, farm, breedId) {
  const day = Math.floor(state.time.minute / data.balance.time.minutesPerDay) + 1;
  const entry = farm.book[breedId];
  if (entry) {
    entry.count += 1;
    return false;
  }
  farm.book[breedId] = { firstDay: day, count: 1 };
  return true;
}
