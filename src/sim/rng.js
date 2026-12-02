// Generator liczb losowych z ziarnem (mulberry32).
// Stan generatora to jedna liczba 32-bitowa trzymana w stanie gry (state.rng),
// więc zapis/wczytanie gry odtwarza dokładnie tę samą „losowość”.
// UWAGA: w src/sim/ nigdy nie używamy wbudowanego losowania przeglądarki (Math.random).

/** Zwraca liczbę z przedziału [0, 1) i przesuwa stan generatora w obiekcie `state`. */
export function random(state) {
  let t = (state.rng + 0x6d2b79f5) | 0;
  state.rng = t >>> 0;
  t = Math.imul(t ^ (t >>> 15), t | 1);
  t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
  return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
}

/** Losowa liczba całkowita z przedziału [min, max] (włącznie). */
export function randomInt(state, min, max) {
  return min + Math.floor(random(state) * (max - min + 1));
}

/** Losowy element tablicy. */
export function pick(state, array) {
  return array[Math.floor(random(state) * array.length)];
}

/** Zamienia dowolne ziarno (liczbę lub tekst) na liczbę 32-bitową. */
export function seedToUint32(seed) {
  if (typeof seed === 'number' && Number.isFinite(seed)) return seed >>> 0;
  const text = String(seed);
  let h = 2166136261;
  for (let i = 0; i < text.length; i++) {
    h ^= text.charCodeAt(i);
    h = Math.imul(h, 16777619);
  }
  return h >>> 0;
}
