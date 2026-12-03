// Geometria ścieżek (czysta, bez Three.js): długości, punkt na łamanej, łuki na zakrętach, przecięcia.
// Punkt = { x, z }. Używają jej i symulacja (czas dojazdu), i widok (ruch na ekranie).

export const dist = (a, b) => Math.hypot(b.x - a.x, b.z - a.z);

export function polyLength(pts) {
  let s = 0;
  for (let i = 1; i < pts.length; i++) s += dist(pts[i - 1], pts[i]);
  return s;
}

/** Usuwa punkty-duplikaty (bliżej niż eps). */
export function dedupe(pts, eps = 0.05) {
  const out = [];
  for (const p of pts) if (!out.length || dist(out.at(-1), p) > eps) out.push({ x: p.x, z: p.z });
  return out;
}

/**
 * Zaokrągla narożniki łamanej łukami (krzywa Béziera w każdym narożniku).
 * radius – jak daleko od narożnika zaczyna się łuk (nie więcej niż połowa sąsiednich odcinków).
 */
export function smoothCorners(points, radius, step = 0.7) {
  const pts = dedupe(points);
  if (pts.length < 3 || radius <= 0) return pts;
  const out = [pts[0]];
  for (let i = 1; i < pts.length - 1; i++) {
    const a = pts[i - 1];
    const v = pts[i];
    const b = pts[i + 1];
    const la = dist(a, v);
    const lb = dist(v, b);
    const r = Math.min(radius, la / 2, lb / 2);
    // prawie prosto – bez łuku
    const dot = ((v.x - a.x) * (b.x - v.x) + (v.z - a.z) * (b.z - v.z)) / (la * lb || 1);
    if (r < 0.05 || dot > 0.995) {
      out.push(v);
      continue;
    }
    const p0 = { x: v.x + ((a.x - v.x) / la) * r, z: v.z + ((a.z - v.z) / la) * r };
    const p2 = { x: v.x + ((b.x - v.x) / lb) * r, z: v.z + ((b.z - v.z) / lb) * r };
    const n = Math.max(2, Math.ceil((2 * r) / step));
    for (let k = 0; k <= n; k++) {
      const t = k / n;
      const u = 1 - t;
      out.push({ x: u * u * p0.x + 2 * u * t * v.x + t * t * p2.x, z: u * u * p0.z + 2 * u * t * v.z + t * t * p2.z });
    }
  }
  out.push(pts.at(-1));
  return dedupe(out, 0.02);
}

/**
 * Pomiar trasy: długości narastająco i „koszt” (czas) narastająco.
 * turnSlow > 0 – na zakrętach pojazd zwalnia: odcinek po skręcie o kąt φ kosztuje len × (1 + turnSlow × φ / krok).
 * Widok i symulacja liczą czas tak samo, więc to, co widać, zgadza się z czasem dojazdu.
 */
export function measure(points, { turnSlow = 0 } = {}) {
  const pts = points;
  const cum = [0];
  const cost = [0];
  let prevHeading = null;
  for (let i = 1; i < pts.length; i++) {
    const len = dist(pts[i - 1], pts[i]);
    const h = Math.atan2(pts[i].x - pts[i - 1].x, pts[i].z - pts[i - 1].z);
    let k = 1;
    if (turnSlow > 0 && prevHeading !== null && len > 0) {
      let d = Math.abs(h - prevHeading);
      if (d > Math.PI) d = Math.PI * 2 - d;
      k += turnSlow * Math.min(3, d / Math.max(0.3, len));
    }
    if (len > 0) prevHeading = h;
    cum.push(cum[i - 1] + len);
    cost.push(cost[i - 1] + len * k);
  }
  return { pts, cum, cost, length: cum.at(-1), totalCost: cost.at(-1) };
}

/**
 * Punkt na zmierzonej trasie dla ułamka czasu f (0..1). Zwraca { x, z, heading, s } (s – przebyta droga w metrach).
 * byCost=false – ułamek drogi zamiast czasu.
 */
export function pointAt(m, f, byCost = true) {
  const pts = m.pts;
  if (pts.length === 0) return { x: 0, z: 0, heading: 0, s: 0 };
  if (pts.length === 1) return { x: pts[0].x, z: pts[0].z, heading: 0, s: 0 };
  const arr = byCost ? m.cost : m.cum;
  const total = arr.at(-1);
  const target = Math.max(0, Math.min(1, f)) * total;
  let lo = 0;
  let hi = arr.length - 1;
  while (hi - lo > 1) {
    const mid = (lo + hi) >> 1;
    if (arr[mid] <= target) lo = mid;
    else hi = mid;
  }
  const seg = arr[hi] - arr[lo];
  const t = seg > 0 ? (target - arr[lo]) / seg : 0;
  const a = pts[lo];
  const b = pts[hi];
  return {
    x: a.x + (b.x - a.x) * t,
    z: a.z + (b.z - a.z) * t,
    heading: Math.atan2(b.x - a.x, b.z - a.z),
    s: m.cum[lo] + (m.cum[hi] - m.cum[lo]) * t,
  };
}

/** Punkt w odległości s (metry) od początku trasy. */
export function pointAtDistance(m, s) {
  return pointAt(m, m.length > 0 ? s / m.length : 0, false);
}

/** Czy odcinek AB przecina wnętrze prostokąta [x0, z0, x1, z1] (Liang–Barsky). */
export function segmentHitsRect(a, b, r) {
  let t0 = 0;
  let t1 = 1;
  const dx = b.x - a.x;
  const dz = b.z - a.z;
  const p = [-dx, dx, -dz, dz];
  const q = [a.x - r[0], r[2] - a.x, a.z - r[1], r[3] - a.z];
  for (let i = 0; i < 4; i++) {
    if (Math.abs(p[i]) < 1e-12) {
      if (q[i] <= 0) return false;
    } else {
      const t = q[i] / p[i];
      if (p[i] < 0) {
        if (t > t1) return false;
        if (t > t0) t0 = t;
      } else {
        if (t < t0) return false;
        if (t < t1) t1 = t;
      }
    }
  }
  return t1 - t0 > 1e-9;
}

/** Czy odcinki AB i CD się przecinają (właściwie, nie tylko stykają). */
export function segmentsCross(a, b, c, d) {
  const o = (p, q, r) => (q.x - p.x) * (r.z - p.z) - (q.z - p.z) * (r.x - p.x);
  const d1 = o(c, d, a);
  const d2 = o(c, d, b);
  const d3 = o(a, b, c);
  const d4 = o(a, b, d);
  return ((d1 > 1e-9 && d2 < -1e-9) || (d1 < -1e-9 && d2 > 1e-9)) && ((d3 > 1e-9 && d4 < -1e-9) || (d3 < -1e-9 && d4 > 1e-9));
}

/** Odległość punktu od odcinka. */
export function distToSegment(p, a, b) {
  const dx = b.x - a.x;
  const dz = b.z - a.z;
  const l2 = dx * dx + dz * dz;
  const t = l2 > 0 ? Math.max(0, Math.min(1, ((p.x - a.x) * dx + (p.z - a.z) * dz) / l2)) : 0;
  return Math.hypot(p.x - (a.x + dx * t), p.z - (a.z + dz * t));
}

export const inRect = (p, r, pad = 0) => p.x > r[0] - pad && p.x < r[2] + pad && p.z > r[1] - pad && p.z < r[3] + pad;
export const grow = (r, pad) => [r[0] - pad, r[1] - pad, r[2] + pad, r[3] + pad];
