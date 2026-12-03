// Przyroda: drzewa, krzaki, kępy trawy, kwiatki, kamienie.
// Wszystko jako InstancedMesh – tysiące obiektów rysowane kilkoma wywołaniami.
import * as THREE from 'three';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';
import { PALETTE } from '../palette.js';
import { patchMaterial } from '../wind.js';
import { makeRandom } from '../rand.js';
import { registerModel } from './registry.js';

function clean(geo) {
  const g = geo.index ? geo.toNonIndexed() : geo;
  for (const name of Object.keys(g.attributes)) if (name !== 'position' && name !== 'normal') g.deleteAttribute(name);
  return g;
}

function icoAt(r, x, y, z, sx = 1, sy = 1, sz = 1) {
  const g = new THREE.IcosahedronGeometry(r, 0);
  g.scale(sx, sy, sz);
  g.translate(x, y, z);
  return clean(g);
}

// --- geometrie ---
const geos = {
  oakTrunk: (() => {
    const g = new THREE.CylinderGeometry(0.16, 0.26, 2.2, 5);
    g.translate(0, 1.1, 0);
    return clean(g);
  })(),
  oakCrown: mergeGeometries([
    icoAt(1.5, 0, 3.1, 0, 1, 0.9, 1),
    icoAt(1.05, 0.9, 2.6, 0.3),
    icoAt(1.0, -0.8, 2.8, -0.4),
    icoAt(0.9, 0.1, 4.0, -0.2),
  ]),
  pineTrunk: (() => {
    const g = new THREE.CylinderGeometry(0.12, 0.2, 1.6, 5);
    g.translate(0, 0.8, 0);
    return clean(g);
  })(),
  pineCrown: mergeGeometries(
    [[1.5, 1.8, 1.6], [1.15, 1.6, 2.6], [0.8, 1.4, 3.5]].map(([r, h, y]) => {
      const c = new THREE.ConeGeometry(r, h, 6);
      c.translate(0, y, 0);
      return clean(c);
    }),
  ),
  birchTrunk: (() => {
    const g = new THREE.CylinderGeometry(0.1, 0.15, 3.2, 5);
    g.translate(0, 1.6, 0);
    return clean(g);
  })(),
  birchCrown: mergeGeometries([icoAt(0.9, 0, 3.4, 0, 1, 1.3, 1), icoAt(0.7, 0.4, 2.7, 0.2), icoAt(0.6, -0.4, 3.0, -0.2)]),
  bush: mergeGeometries([icoAt(0.6, 0, 0.45, 0), icoAt(0.45, 0.5, 0.35, 0.1), icoAt(0.42, -0.45, 0.32, -0.15)]),
  tuft: mergeGeometries(
    [0, 1, 2, 3].map((i) => {
      const c = new THREE.ConeGeometry(0.06, 0.45 + (i % 2) * 0.15, 3);
      c.translate(0, 0.22, 0);
      c.rotateZ((i - 1.5) * 0.25);
      c.rotateY(i * 1.7);
      c.translate(Math.cos(i * 2.1) * 0.08, 0, Math.sin(i * 2.1) * 0.08);
      return clean(c);
    }),
  ),
  flower: mergeGeometries([
    (() => {
      const s = new THREE.CylinderGeometry(0.015, 0.015, 0.35, 3);
      s.translate(0, 0.17, 0);
      return clean(s);
    })(),
    icoAt(0.085, 0, 0.38, 0),
  ]),
  rock: clean(new THREE.DodecahedronGeometry(0.5, 0)),
};

function instanced(geo, material, transforms, colors, { castShadow = true, receiveShadow = true } = {}) {
  const mesh = new THREE.InstancedMesh(geo, material, transforms.length);
  transforms.forEach((m, i) => mesh.setMatrixAt(i, m));
  if (colors) colors.forEach((c, i) => mesh.setColorAt(i, c));
  mesh.castShadow = castShadow;
  mesh.receiveShadow = receiveShadow;
  mesh.instanceMatrix.needsUpdate = true;
  mesh.computeBoundingSphere();
  return mesh;
}

function windMat(amount, maxH, opts = {}, season = {}) {
  return patchMaterial(new THREE.MeshLambertMaterial({ color: 0xffffff, flatShading: true, ...opts }), { wind: { amount, maxHeight: maxH }, snow: 0.9, ...season });
}

/**
 * Tworzy całą roślinność.
 * @param heightAt  (x, z) => wysokość terenu
 * @param isFree    (x, z, margin) => czy w tym miejscu można coś posadzić
 */
export function createNature(heightAt, isFree, { half = 97 } = {}) {
  const rnd = makeRandom(1234);
  const group = new THREE.Group();
  group.name = 'nature';
  const m4 = () => new THREE.Matrix4();
  const q = new THREE.Quaternion();
  const up = new THREE.Vector3(0, 1, 0);
  const place = (x, z, s, sy = s, rotY = rnd() * Math.PI * 2, sink = 0.05) =>
    m4().compose(new THREE.Vector3(x, heightAt(x, z) - sink, z), q.setFromAxisAngle(up, rotY).clone(), new THREE.Vector3(s, sy, s));
  const col = (hex, jitter = 0.04) => new THREE.Color(hex).offsetHSL((rnd() - 0.5) * 0.02, 0, (rnd() - 0.5) * jitter);

  // --- drzewa: kępy przy brzegach mapy + pojedyncze w środku ---
  const trees = { oak: [], pine: [], birch: [] };
  const clusters = [];
  for (let i = 0; i < 30; i++) {
    const a = rnd() * Math.PI * 2;
    const r = 40 + rnd() * 55;
    clusters.push([Math.cos(a) * r, Math.sin(a) * r]);
  }
  // las na skraju (zachód i północny wschód) i kępy przy działkach „skraj lasu”
  for (let i = 0; i < 10; i++) clusters.push([-92 + rnd() * 6, -90 + i * 18], [92 - rnd() * 6, -90 + i * 18], [-90 + i * 18, -93 + rnd() * 5], [-90 + i * 18, 93 - rnd() * 5]);
  clusters.push([-48, -40], [48, 40], [-50, 42], [30, 48], [-15, -42], [45, -38], [5, 45], [-50, -12]);
  const tryTree = (x, z) => {
    if (Math.abs(x) > half || Math.abs(z) > half) return;
    if (!isFree(x, z, 2.2)) return;
    for (const list of Object.values(trees)) for (const t of list) if (Math.hypot(t.x - x, t.z - z) < 2.6) return;
    const k = rnd();
    const type = k < 0.5 ? 'oak' : k < 0.8 ? 'pine' : 'birch';
    trees[type].push({ x, z, s: 0.75 + rnd() * 0.55 });
  };
  for (const [cx, cz] of clusters) {
    const n = 4 + Math.floor(rnd() * 6);
    for (let i = 0; i < n * 2; i++) tryTree(cx + (rnd() - 0.5) * 14, cz + (rnd() - 0.5) * 14);
  }
  for (let i = 0; i < 70; i++) tryTree((rnd() - 0.5) * 2 * half, (rnd() - 0.5) * 2 * half);
  // drzewa owocowe w obejściu gracza i kilka przy domach
  for (const [x, z] of [[-30, 22], [-40, 30], [20, 40], [-10, -22], [30, -25], [-46, 20], [18, 8], [40, 14], [-27, -8], [-2, 14]]) tryTree(x, z);

  const trunkMat = windMat(0.01, 4, {}, { snow: 0.3 });
  const crownMat = windMat(0.035, 5, {}, { foliage: 1 });
  const pineMat = windMat(0.03, 5, {}, { foliage: 0.2 });
  for (const [type, list] of Object.entries(trees)) {
    if (!list.length) continue;
    const tr = list.map((t) => place(t.x, t.z, t.s));
    const trunkColor = type === 'birch' ? PALETTE.birch : PALETTE.trunk;
    const crownPalette = type === 'pine' ? PALETTE.pine : PALETTE.leaf;
    group.add(instanced(geos[`${type}Trunk`], trunkMat, tr, list.map(() => col(trunkColor))));
    group.add(instanced(geos[`${type}Crown`], type === 'pine' ? pineMat : crownMat, tr, list.map(() => col(rnd.pick(crownPalette), 0.08))));
  }
  group.userData.treePositions = Object.values(trees).flat();

  // --- krzaki ---
  const bushes = [];
  for (let i = 0; i < 900 && bushes.length < 160; i++) {
    const x = (rnd() - 0.5) * 2 * half;
    const z = (rnd() - 0.5) * 2 * half;
    if (isFree(x, z, 1.2)) bushes.push(place(x, z, 0.7 + rnd() * 0.7, 0.6 + rnd() * 0.6));
  }
  group.add(instanced(geos.bush, windMat(0.03, 1.2, {}, { foliage: 0.9 }), bushes, bushes.map(() => col(rnd.pick(PALETTE.bush), 0.08))));

  // --- kępy trawy ---
  const tufts = [];
  for (let i = 0; i < 22000 && tufts.length < 8000; i++) {
    const x = (rnd() - 0.5) * 2 * half;
    const z = (rnd() - 0.5) * 2 * half;
    if (isFree(x, z, 0.3, true)) tufts.push(place(x, z, 0.8 + rnd() * 0.9, 0.6 + rnd() * 0.9, undefined, 0.02));
  }
  group.add(
    instanced(geos.tuft, windMat(0.12, 0.6, {}, { foliage: 0.8, snow: 1 }), tufts, tufts.map(() => col(rnd.pick([0x7db85a, 0x8cc265, 0x6faa52, 0x9ccc6c]), 0.08)), { castShadow: false }),
  );

  // --- kwiatki (w gromadkach) ---
  const flowers = [];
  const flowerColors = [];
  for (let c = 0; c < 130; c++) {
    const cx = (rnd() - 0.5) * 2 * half;
    const cz = (rnd() - 0.5) * 2 * half;
    const color = rnd.pick(PALETTE.flower);
    for (let i = 0; i < 14; i++) {
      const x = cx + (rnd() - 0.5) * 4;
      const z = cz + (rnd() - 0.5) * 4;
      if (!isFree(x, z, 0.3, true)) continue;
      flowers.push(place(x, z, 0.8 + rnd() * 0.6));
      flowerColors.push(col(color, 0.06));
    }
  }
  const flowerMesh = instanced(geos.flower, windMat(0.15, 0.45), flowers, flowerColors, { castShadow: false });
  flowerMesh.name = 'flowers';
  group.add(flowerMesh);

  // --- kamienie ---
  const rocks = [];
  for (let i = 0; i < 600 && rocks.length < 70; i++) {
    const x = (rnd() - 0.5) * 2 * half;
    const z = (rnd() - 0.5) * 2 * half;
    if (isFree(x, z, 1)) rocks.push(place(x, z, 0.4 + rnd() * 0.6, 0.3 + rnd() * 0.3, undefined, 0.1));
  }
  group.add(instanced(geos.rock, patchMaterial(new THREE.MeshLambertMaterial({ flatShading: true }), { snow: 1 }), rocks, rocks.map(() => col(PALETTE.stone, 0.1))));

  return group;
}

// Pojedyncze drzewo (np. do ozdoby obok budynku) – też przez rejestr modeli.
registerModel('tree', ({ type = 'oak', color } = {}) => {
  const g = new THREE.Group();
  const trunk = new THREE.Mesh(geos[`${type}Trunk`], new THREE.MeshLambertMaterial({ color: PALETTE.trunk, flatShading: true }));
  const crown = new THREE.Mesh(geos[`${type}Crown`], windMat(0.035, 5, { color: color ?? PALETTE.leaf[0] }, { foliage: 1 }));
  trunk.castShadow = crown.castShadow = true;
  g.add(trunk, crown);
  return g;
});
