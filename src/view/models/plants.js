// Geometrie roślin ogrodowych i polnych (etap 5) do rysowania jako InstancedMesh.
// Każda geometria: początek u podstawy (środek), wysokość = 1, szerokość (średnica) = 1,
// tylko pozycja i normalne (BEZ kolorów wierzchołków) – kolor nadaje widok na sztukę (instanceColor),
// wielkość: skala (w, h, w) z PLANT_VISUALS × wzrost.
import * as THREE from 'three';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';

/**
 * Sugerowany wygląd na grządce 2 × 2 m:
 * grid – roślin w rzędzie (grid × grid na grządce), w/h – szerokość/wysokość w metrach przy pełnym wzroście,
 * color – domyślny kolor (css).
 */
export const PLANT_VISUALS = {
  radish: { grid: 6, w: 0.22, h: 0.16, color: '#7cb556' },
  carrot: { grid: 6, w: 0.24, h: 0.32, color: '#6aa84e' },
  lettuce: { grid: 3, w: 0.38, h: 0.24, color: '#9ccc6c' },
  parsley: { grid: 4, w: 0.28, h: 0.3, color: '#4f9a45' },
  strawberry: { grid: 3, w: 0.4, h: 0.22, color: '#5f9e4a' },
  rapeseed: { grid: 5, w: 0.34, h: 1.25, color: '#e8cf3a' },
  buckwheat: { grid: 5, w: 0.32, h: 0.75, color: '#e6dcc8' },
  flowers: { grid: 4, w: 0.42, h: 0.45, color: '#f2a0c0' },
};

/** Tylko pozycja + normalne, bez indeksu (żeby dało się łączyć). */
function clean(geo) {
  const g = geo.index ? geo.toNonIndexed() : geo;
  for (const name of Object.keys(g.attributes)) if (name !== 'position' && name !== 'normal') g.deleteAttribute(name);
  return g;
}

const tmpM = new THREE.Matrix4();
const tmpQ = new THREE.Quaternion();
const tmpE = new THREE.Euler();

/** Geometria przesunięta, obrócona (Euler XYZ, kolejność YXZ – najpierw pochylenie, potem kierunek) i przeskalowana. */
function put(geo, { x = 0, y = 0, z = 0, sx = 1, sy = 1, sz = 1, rx = 0, ry = 0, rz = 0 } = {}) {
  tmpE.set(rx, ry, rz, 'YXZ');
  tmpM.compose(new THREE.Vector3(x, y, z), tmpQ.setFromEuler(tmpE), new THREE.Vector3(sx, sy, sz));
  return clean(geo).applyMatrix4(tmpM);
}

/** Łodyżka od podstawy (0,0,0) do punktu (x, y, z). */
function stem(x, y, z, r = 0.02, seg = 3, x0 = 0, y0 = 0, z0 = 0) {
  const dir = new THREE.Vector3(x - x0, y - y0, z - z0);
  const len = dir.length();
  const geo = new THREE.CylinderGeometry(r * 0.6, r, len, seg, 1, true);
  geo.translate(0, len / 2, 0);
  geo.applyQuaternion(new THREE.Quaternion().setFromUnitVectors(new THREE.Vector3(0, 1, 0), dir.normalize()));
  geo.translate(x0, y0, z0);
  return clean(geo);
}

/** Płaski listek (spłaszczony ośmiościan) od podstawy na zewnątrz pod kątem tilt (0 = pionowo). */
function leaf(len, wid, angle, tilt, { y0 = 0, r0 = 0, thick = 0.25 } = {}) {
  const geo = new THREE.OctahedronGeometry(0.5, 0);
  geo.scale(wid, len, wid * thick);
  geo.translate(0, len / 2, 0);
  geo.rotateX(tilt);
  geo.rotateY(angle);
  geo.translate(Math.sin(angle) * r0, y0, Math.cos(angle) * r0);
  return clean(geo);
}

/** Skaluje do wysokości 1 i średnicy 1, podstawa na y = 0, środek w (0, 0). */
function normalize(geo) {
  geo.computeBoundingBox();
  const b = geo.boundingBox;
  const cx = (b.max.x + b.min.x) / 2;
  const cz = (b.max.z + b.min.z) / 2;
  geo.translate(-cx, -b.min.y, -cz);
  const span = Math.max(b.max.x - b.min.x, b.max.z - b.min.z) || 1;
  const h = b.max.y - b.min.y || 1;
  geo.scale(1 / span, 1 / h, 1 / span);
  geo.computeBoundingBox();
  geo.computeBoundingSphere();
  return geo;
}

const GOLDEN = 2.39996;

const builders = {
  /** Rzodkiewka: rozetka 5 liści i mała bulwa wystająca z ziemi. */
  radish() {
    const parts = [put(new THREE.OctahedronGeometry(0.16, 0), { y: 0.1, sy: 0.9 })];
    for (let i = 0; i < 5; i++) parts.push(leaf(0.75, 0.32, i * GOLDEN, 0.55 + (i % 2) * 0.2, { y0: 0.12 }));
    return parts;
  },
  /** Marchewka: pierzaste, wąskie naćki w wachlarzu (każda z bocznymi listkami). */
  carrot() {
    const parts = [];
    for (let i = 0; i < 6; i++) {
      const a = i * GOLDEN;
      const tilt = 0.2 + (i % 3) * 0.18;
      const len = 0.85 + (i % 2) * 0.15;
      parts.push(leaf(len, 0.12, a, tilt, { thick: 0.5 }));
      // „pierzaste” boczne listki w połowie i na końcu naćki
      const tip = new THREE.Vector3(0, len * 0.75, 0).applyEuler(new THREE.Euler(tilt, a, 0, 'YXZ'));
      parts.push(put(new THREE.OctahedronGeometry(0.12, 0), { x: tip.x, y: tip.y, z: tip.z, sy: 1.3, sx: 1.2, ry: a }));
    }
    return parts;
  },
  /** Sałata: okrągła główka i kilka szerokich liści dookoła. */
  lettuce() {
    const parts = [put(new THREE.IcosahedronGeometry(0.5, 0), { y: 0.42, sy: 0.85 })];
    for (let i = 0; i < 5; i++) parts.push(leaf(0.75, 0.75, i * ((Math.PI * 2) / 5) + 0.3, 1.0, { y0: 0.05, r0: 0.1, thick: 0.18 }));
    return parts;
  },
  /** Pietruszka: kędzierzawa kępka – łodyżki zakończone kulkami listków. */
  parsley() {
    const parts = [];
    for (let i = 0; i < 9; i++) {
      const a = i * GOLDEN;
      const r = 0.12 + (i % 3) * 0.12;
      const h = 0.55 + ((i * 7) % 4) * 0.1;
      const x = Math.sin(a) * r;
      const z = Math.cos(a) * r;
      parts.push(stem(x, h, z, 0.03));
      parts.push(put(new THREE.OctahedronGeometry(0.17, 0), { x, y: h + 0.05, z, ry: a, rx: 0.4 }));
    }
    return parts;
  },
  /** Truskawka: niska, krzaczasta – liście na ogonkach i kilka owoców pod spodem. */
  strawberry() {
    const parts = [];
    for (let i = 0; i < 7; i++) {
      const a = i * ((Math.PI * 2) / 7);
      const r = 0.32 + (i % 2) * 0.08;
      const h = 0.55 + (i % 3) * 0.15;
      const x = Math.sin(a) * r;
      const z = Math.cos(a) * r;
      parts.push(stem(x, h, z, 0.03));
      parts.push(put(new THREE.OctahedronGeometry(0.22, 0), { x, y: h + 0.04, z, sy: 0.35, rx: 0.3, ry: a }));
    }
    for (let i = 0; i < 3; i++) {
      const a = i * 2.1 + 0.5;
      parts.push(put(new THREE.TetrahedronGeometry(0.09, 0), { x: Math.sin(a) * 0.45, y: 0.1, z: Math.cos(a) * 0.45, sy: 1.3, rx: Math.PI }));
    }
    return parts;
  },
  /** Rzepak: wysoka łodyga, rozgałęziony szczyt z gronami kwiatów, kilka liści u dołu. */
  rapeseed() {
    const parts = [stem(0, 0.75, 0, 0.035, 4)];
    const tips = [[0, 1, 0]];
    for (let i = 0; i < 4; i++) {
      const a = i * (Math.PI / 2) + 0.4;
      const x = Math.sin(a) * 0.22;
      const z = Math.cos(a) * 0.22;
      const y = 0.88 + (i % 2) * 0.06;
      parts.push(stem(x, y, z, 0.02, 3, 0, 0.6, 0));
      tips.push([x, y, z]);
    }
    parts.push(stem(0, 1, 0, 0.025, 3, 0, 0.74, 0));
    for (const [x, y, z] of tips) parts.push(put(new THREE.OctahedronGeometry(0.1, 0), { x, y: y - 0.02, z, sy: 1.4 }));
    for (let i = 0; i < 3; i++) parts.push(leaf(0.38, 0.2, i * 2.1, 0.9, { y0: 0.12 + i * 0.12, thick: 0.2 }));
    return parts;
  },
  /** Gryka: krzaczek z kilku łodyg, sercowate liście i kiście drobnych kwiatów na szczytach. */
  buckwheat() {
    const parts = [];
    for (let i = 0; i < 5; i++) {
      const a = i * GOLDEN;
      const r = i === 0 ? 0 : 0.28;
      const h = i === 0 ? 1 : 0.7 + (i % 2) * 0.15;
      const x = Math.sin(a) * r;
      const z = Math.cos(a) * r;
      parts.push(stem(x, h, z, 0.025));
      parts.push(put(new THREE.OctahedronGeometry(0.11, 0), { x, y: h, z, sx: 1.3, sz: 1.3, sy: 0.9 }));
      parts.push(leaf(0.28, 0.24, a + 0.8, 1.1, { y0: h * 0.45, r0: r * 0.45, thick: 0.15 }));
    }
    return parts;
  },
  /** Kwiaty łąkowe: kępka kilku łodyżek z kwiatkami różnej wysokości i źdźbła trawy. */
  flowers() {
    const parts = [];
    for (let i = 0; i < 6; i++) {
      const a = i * GOLDEN;
      const r = 0.1 + (i % 3) * 0.14;
      const h = 0.55 + ((i * 5) % 4) * 0.15;
      const x = Math.sin(a) * r;
      const z = Math.cos(a) * r;
      parts.push(stem(x, h, z, 0.018));
      parts.push(put(new THREE.OctahedronGeometry(0.09, 0), { x, y: h, z, sy: 0.55, ry: a }));
    }
    for (let i = 0; i < 4; i++) parts.push(leaf(0.5, 0.07, i * 1.7 + 0.3, 0.35, { thick: 0.6 }));
    return parts;
  },
};

const cache = new Map();

/**
 * Geometria rośliny do InstancedMesh (wysokość 1, średnica 1, podstawa w (0,0,0)).
 * @param visual 'radish' | 'carrot' | 'lettuce' | 'parsley' | 'strawberry' | 'rapeseed' | 'buckwheat' | 'flowers'
 * Nieznana nazwa → kępka kwiatów. Wynik jest wspólny (cache) – nie modyfikuj go, w razie potrzeby .clone().
 */
export function plantGeometry(visual) {
  const key = builders[visual] ? visual : 'flowers';
  if (!cache.has(key)) {
    const geo = normalize(mergeGeometries(builders[key]()));
    geo.name = `plant-${key}`;
    cache.set(key, geo);
  }
  return cache.get(key);
}
