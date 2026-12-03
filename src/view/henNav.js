// Nawigacja kur – czysta logika (bez Three.js), żeby dało się ją testować w Node.
// Naprawa błędu „kury kręcą się przed kurnikiem”: wcześniej wszystkie kury celowały w TEN SAM
// punkt przed rampą, a „rozpychanie się” nie pozwalało żadnej do niego dojść. Teraz:
//  - kury ustawiają się w kolejce (każda ma swój punkt za rampą),
//  - kura idąca do kurnika nie jest rozpychana,
//  - punkt uznajemy za osiągnięty z małym promieniem tolerancji,
//  - jeśli kura przez dłuższą chwilę nie zbliża się do celu – „przeskakuje” do środka.

export const ARRIVE_RADIUS = 0.12;
export const QUEUE_GAP = 0.42;
export const STUCK_SECONDS = 2.5;

/**
 * Punkt w kolejce przed rampą. bottom – dół rampy {x,z}, dir – kierunek „od kurnika” (wektor jednostkowy {x,z}).
 * index 0 = sam dół rampy.
 */
export function queuePoint(bottom, dir, index) {
  const side = index === 0 ? 0 : (index % 2 ? 1 : -1) * 0.18;
  return { x: bottom.x + dir.x * index * QUEUE_GAP - dir.z * side, z: bottom.z + dir.z * index * QUEUE_GAP + dir.x * side };
}

/** Ruch w stronę celu: zwraca { x, z, arrived }. Nigdy nie zwraca NaN. */
export function stepTowards(pos, target, speed, dt, radius = ARRIVE_RADIUS) {
  const dx = target.x - pos.x;
  const dz = target.z - pos.z;
  const d = Math.hypot(dx, dz);
  if (!Number.isFinite(d) || d <= Math.max(radius, speed * dt)) return { x: target.x, z: target.z, arrived: true };
  const k = (speed * dt) / d;
  return { x: pos.x + dx * k, z: pos.z + dz * k, arrived: false };
}

/** Pilnuje postępu: jeśli przez STUCK_SECONDS odległość do celu nie zmalała – utknięcie. */
export class StuckWatch {
  constructor(seconds = STUCK_SECONDS) {
    this.seconds = seconds;
    this.reset();
  }

  reset() {
    this.best = Infinity;
    this.timer = 0;
  }

  /** dist – aktualna odległość do celu, dt – czas ruchu (0 w pauzie). Zwraca true przy utknięciu. */
  update(dist, dt) {
    if (dt <= 0) return false;
    if (dist < this.best - 0.05) {
      this.best = dist;
      this.timer = 0;
      return false;
    }
    this.timer += dt;
    return this.timer > this.seconds;
  }
}

/** Rozpychanie się kur. Kury idące do kurnika (busy) nie są rozpychane i nikogo nie blokują. */
export function separate(actors, minDist = 0.38) {
  for (const a of actors) {
    if (a.busy) continue;
    for (const o of actors) {
      if (o === a || o.busy || o.coopId !== a.coopId) continue;
      const dx = a.pos.x - o.pos.x;
      const dz = a.pos.z - o.pos.z;
      const d = Math.hypot(dx, dz);
      if (d > 0.001 && d < minDist) {
        const push = (minDist - d) * 0.5;
        a.pos.x += (dx / d) * push;
        a.pos.z += (dz / d) * push;
      }
    }
  }
}

/** Twarde ograniczenie pozycji do mapy i do liczb skończonych (zabezpieczenie przed zawieszeniem). */
export function clampToMap(pos, half, fallback = { x: 0, z: 0 }) {
  if (!Number.isFinite(pos.x) || !Number.isFinite(pos.z)) {
    pos.x = fallback.x;
    pos.z = fallback.z;
    return false;
  }
  pos.x = Math.max(-half, Math.min(half, pos.x));
  pos.z = Math.max(-half, Math.min(half, pos.z));
  return true;
}
