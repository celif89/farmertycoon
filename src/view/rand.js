// Losowość dla grafiki (rozmieszczenie drzew, ruchy kur itp.).
// Grafika ma własny generator – nie wpływa na wynik symulacji.
export function makeRandom(seed = 1) {
  let s = seed >>> 0;
  const next = () => {
    let t = (s += 0x6d2b79f5);
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
  next.range = (a, b) => a + next() * (b - a);
  next.int = (a, b) => a + Math.floor(next() * (b - a + 1));
  next.pick = (arr) => arr[Math.floor(next() * arr.length)];
  return next;
}

/** Losowość niepowtarzalna (do drobnych zachowań kur i ludzi). */
export const fx = makeRandom(Date.now() & 0xffffffff);

export function smoothstep(a, b, x) {
  const t = Math.min(1, Math.max(0, (x - a) / (b - a)));
  return t * t * (3 - 2 * t);
}

export function lerp(a, b, t) {
  return a + (b - a) * t;
}

export function damp(current, target, lambda, dt) {
  return lerp(current, target, 1 - Math.exp(-lambda * dt));
}

/** Kąt do przedziału (-π, π] – bez pętli (pętla while przy ogromnych liczbach potrafiła zawiesić grę). */
export function wrapAngle(a) {
  if (!Number.isFinite(a)) return 0;
  const t = Math.PI * 2;
  return a - t * Math.floor((a + Math.PI) / t);
}

export function angleDamp(current, target, lambda, dt) {
  const c = wrapAngle(current);
  const d = wrapAngle(target - c);
  return c + d * (1 - Math.exp(-lambda * dt));
}
