// Teren: lekko pofalowana łąka w formie „dioramy” (z widocznymi bokami ziemi),
// polna droga i staw.
import * as THREE from 'three';
import { PALETTE } from './palette.js';
import { MAP, ROAD_DRAW, ROAD_WIDTH, POND } from './layout.js';
import { smoothCorners, measure, pointAtDistance } from '../sim/nav/geom.js';
import map from '../data/map.json' with { type: 'json' };
import { patchMaterial } from './wind.js';
import { makeRandom, smoothstep, lerp } from './rand.js';
import { mat } from './materials.js';
import { mergeStatic } from './merge.js';

// Drogi z grafu: łamane z łukami na zakrętach (te same łuki, po których jadą pojazdy), próbkowane co 0,8 m.
const roadSamples = ROAD_DRAW.map((r) => {
  const m = measure(smoothCorners(r.pts, map.roads.curveRadius ?? 3));
  const n = Math.max(2, Math.ceil(m.length / 0.8));
  const pts = [];
  for (let i = 0; i <= n; i++) {
    const p = pointAtDistance(m, (i / n) * m.length);
    pts.push(new THREE.Vector3(p.x, 0, p.z));
  }
  return pts;
});
const roadKinds = ROAD_DRAW.map((r) => r.kind);

/** Odległość od środka najbliższej drogi (w metrach). */
export function distToRoad(x, z) {
  let best = Infinity;
  for (const pts of roadSamples) {
    for (let i = 0; i < pts.length; i++) {
      const dx = pts[i].x - x;
      const dz = pts[i].z - z;
      const d = dx * dx + dz * dz;
      if (d < best) best = d;
    }
  }
  return Math.sqrt(best);
}

/** Punkty środka głównej drogi – mieszkańcy po nich spacerują. */
export function getRoadPath(which = 0) {
  return roadSamples[which].map((p) => new THREE.Vector3(p.x, heightAt(p.x, p.z), p.z));
}

/** Wysokość terenu w punkcie (x, z). Używana do stawiania wszystkiego na ziemi. */
export function heightAt(x, z) {
  const n =
    Math.sin(x * 0.08) * Math.cos(z * 0.07) * 0.6 +
    Math.sin(x * 0.17 + 1.3) * Math.sin(z * 0.13 + 0.7) * 0.3 +
    Math.sin((x + z) * 0.05 + 2.0) * 0.4;
  const edge = Math.max(Math.abs(x), Math.abs(z));
  // płasko we wsi, łagodne pagórki na obrzeżach, trochę wyżej na samym skraju mapy
  const amp = 0.25 + 1.2 * smoothstep(40, 70, edge) + 1.4 * smoothstep(85, 100, edge);
  let h = n * amp;
  const dp = Math.hypot(x - POND.x, z - POND.z);
  if (dp < POND.r + 3) h = lerp(h, -1.3, smoothstep(POND.r + 3, POND.r - 1.5, dp));
  return h;
}

export const WATER_LEVEL = -0.4;

function buildGround() {
  const seg = 150;
  const size = MAP.size;
  const geo = new THREE.PlaneGeometry(size, size, seg, seg).toNonIndexed();
  geo.rotateX(-Math.PI / 2);
  const pos = geo.attributes.position;
  for (let i = 0; i < pos.count; i++) pos.setY(i, heightAt(pos.getX(i), pos.getZ(i)));

  // Kolor na trójkąt – „patchworkowa” łąka.
  const rnd = makeRandom(7);
  const colors = new Float32Array(pos.count * 3);
  const c = new THREE.Color();
  const tmp = new THREE.Color();
  for (let i = 0; i < pos.count; i += 3) {
    const cx = (pos.getX(i) + pos.getX(i + 1) + pos.getX(i + 2)) / 3;
    const cz = (pos.getZ(i) + pos.getZ(i + 1) + pos.getZ(i + 2)) / 3;
    const patch = Math.sin(cx * 0.11 + Math.cos(cz * 0.09) * 2) * 0.5 + 0.5;
    const idx = Math.min(PALETTE.grass.length - 1, Math.floor(patch * PALETTE.grass.length * 0.999 + rnd() * 1.2));
    c.setHex(PALETTE.grass[Math.min(idx, PALETTE.grass.length - 1)]);
    // brzeg stawu – piasek, płycizna – ziemia
    const dp = Math.hypot(cx - POND.x, cz - POND.z);
    if (dp < POND.r + 1.4) c.lerp(tmp.setHex(PALETTE.sand), smoothstep(POND.r + 1.4, POND.r + 0.3, dp));
    if (dp < POND.r - 0.5) c.setHex(PALETTE.soilLight);
    // pobocza drogi trochę bardziej wydeptane
    const dr = distToRoad(cx, cz);
    if (dr < ROAD_WIDTH) c.lerp(tmp.setHex(0xb7c46a), 0.35 * smoothstep(ROAD_WIDTH, ROAD_WIDTH * 0.5, dr));
    c.offsetHSL(0, 0, (rnd() - 0.5) * 0.03);
    for (let k = 0; k < 3; k++) c.toArray(colors, (i + k) * 3);
  }
  geo.setAttribute('color', new THREE.BufferAttribute(colors, 3));
  geo.computeVertexNormals();
  const groundMat = patchMaterial(new THREE.MeshLambertMaterial({ vertexColors: true, flatShading: true }), { ground: true, snow: 1 });
  const mesh = new THREE.Mesh(geo, groundMat);
  mesh.receiveShadow = true;
  mesh.name = 'ground';
  return mesh;
}

/** Boki dioramy – warstwy ziemi pod łąką. */
function buildSides() {
  const half = MAP.half;
  const depth = -7;
  const steps = 80;
  const group = new THREE.Group();
  const layers = [
    { top: 0, bottom: 0.5, color: PALETTE.grassDark },
    { top: 0.5, bottom: 2.6, color: PALETTE.soil },
    { top: 2.6, bottom: 4.6, color: PALETTE.soilDark },
    { top: 4.6, bottom: -depth, color: 0x6a4a36 },
  ];
  const edges = [
    (t) => [lerp(-half, half, t), half], // południe
    (t) => [half, lerp(half, -half, t)], // wschód
    (t) => [lerp(half, -half, t), -half], // północ
    (t) => [-half, lerp(-half, half, t)], // zachód
  ];
  for (const layer of layers) {
    const verts = [];
    for (const edge of edges) {
      for (let i = 0; i < steps; i++) {
        const [x0, z0] = edge(i / steps);
        const [x1, z1] = edge((i + 1) / steps);
        const h0 = heightAt(x0, z0);
        const h1 = heightAt(x1, z1);
        const wobble = (x, z) => Math.sin(x * 0.7 + z * 0.9) * 0.15;
        const a0 = layer.top === 0 ? h0 : h0 - layer.top + wobble(x0, z0);
        const a1 = layer.top === 0 ? h1 : h1 - layer.top + wobble(x1, z1);
        const b0 = layer.bottom >= -depth ? depth : h0 - layer.bottom + wobble(x0, z0);
        const b1 = layer.bottom >= -depth ? depth : h1 - layer.bottom + wobble(x1, z1);
        verts.push(x0, a0, z0, x0, b0, z0, x1, a1, z1, x1, a1, z1, x0, b0, z0, x1, b1, z1);
      }
    }
    const geo = new THREE.BufferGeometry();
    geo.setAttribute('position', new THREE.Float32BufferAttribute(verts, 3));
    geo.computeVertexNormals();
    group.add(new THREE.Mesh(geo, mat(layer.color)));
  }
  // Spód – żeby z bardzo niskiego kąta nic nie prześwitywało.
  const bottom = new THREE.Mesh(new THREE.PlaneGeometry(MAP.size, MAP.size), mat(0x5a3e2e));
  bottom.rotation.x = Math.PI / 2;
  bottom.position.y = depth;
  group.add(bottom);
  return group;
}

/** Wstęga drogi na terenie. */
function ribbon(points, width, y, color, jitter = 0) {
  const verts = [];
  const rnd = makeRandom(3);
  const side = new THREE.Vector3();
  for (let i = 0; i < points.length - 1; i++) {
    const p0 = points[i];
    const p1 = points[i + 1];
    const dir = new THREE.Vector3().subVectors(p1, p0).normalize();
    side.set(-dir.z, 0, dir.x);
    const w0 = width / 2 + (rnd() - 0.5) * jitter;
    const w1 = width / 2 + (rnd() - 0.5) * jitter;
    const l0 = [p0.x + side.x * w0, p0.z + side.z * w0];
    const r0 = [p0.x - side.x * w0, p0.z - side.z * w0];
    const l1 = [p1.x + side.x * w1, p1.z + side.z * w1];
    const r1 = [p1.x - side.x * w1, p1.z - side.z * w1];
    const v = ([x, z]) => [x, heightAt(x, z) + y, z];
    verts.push(...v(l0), ...v(r0), ...v(l1), ...v(l1), ...v(r0), ...v(r1));
  }
  const geo = new THREE.BufferGeometry();
  geo.setAttribute('position', new THREE.Float32BufferAttribute(verts, 3));
  geo.computeVertexNormals();
  const m = patchMaterial(new THREE.MeshLambertMaterial({
    color,
    flatShading: true,
    polygonOffset: true,
    polygonOffsetFactor: -2,
    polygonOffsetUnits: -2,
    side: THREE.DoubleSide,
  }), { snow: 0.8 });
  const mesh = new THREE.Mesh(geo, m);
  mesh.receiveShadow = true;
  return mesh;
}

function buildRoads() {
  const group = new THREE.Group();
  roadSamples.forEach((pts, i) => {
    const kind = roadKinds[i];
    const w = map.roads.width?.[kind] ?? (i === 0 ? ROAD_WIDTH : ROAD_WIDTH * 0.75);
    group.add(ribbon(pts, w, kind === 'main' ? 0.06 : 0.055, kind === 'field' ? PALETTE.soilLight ?? PALETTE.road : PALETTE.road, 0.5));
    // pas trawy pośrodku polnej drogi
    const mid = ribbon(pts, 0.45, 0.1, 0x9cbf63, 0.15);
    mid.material.polygonOffsetFactor = -4;
    mid.material.polygonOffsetUnits = -4;
    group.add(mid);
  });
  return group;
}

function buildPond() {
  const group = new THREE.Group();
  const geo = new THREE.CircleGeometry(POND.r + 0.6, 40, 0, Math.PI * 2);
  geo.rotateX(-Math.PI / 2);
  // lekko nieregularny brzeg
  const pos = geo.attributes.position;
  for (let i = 1; i < pos.count; i++) {
    const x = pos.getX(i);
    const z = pos.getZ(i);
    const a = Math.atan2(z, x);
    const k = 1 + Math.sin(a * 3) * 0.06 + Math.sin(a * 5 + 1) * 0.04;
    pos.setXYZ(i, x * k, 0, z * k);
  }
  const water = new THREE.Mesh(
    geo,
    new THREE.MeshLambertMaterial({ color: PALETTE.water, transparent: true, opacity: 0.86, flatShading: true }),
  );
  water.userData.summerColor = new THREE.Color(PALETTE.water);
  water.userData.iceColor = new THREE.Color(0xdcecf4);
  water.position.set(POND.x, WATER_LEVEL, POND.z);
  water.receiveShadow = true;
  water.name = 'water';
  water.userData.basePositions = Float32Array.from(pos.array);
  water.userData.keep = true;
  group.add(water);

  // liście lilii wodnych
  const rnd = makeRandom(11);
  const padGeo = new THREE.CylinderGeometry(0.45, 0.45, 0.04, 7, 1, false, 0.4, Math.PI * 1.75);
  for (let i = 0; i < 9; i++) {
    const a = rnd() * Math.PI * 2;
    const r = rnd() * (POND.r - 1.5);
    const pad = new THREE.Mesh(padGeo, mat(0x5f9e4a));
    pad.position.set(POND.x + Math.cos(a) * r, WATER_LEVEL + 0.03, POND.z + Math.sin(a) * r);
    pad.rotation.y = rnd() * Math.PI * 2;
    pad.scale.setScalar(0.7 + rnd() * 0.6);
    group.add(pad);
    if (rnd() < 0.4) {
      const flower = new THREE.Mesh(new THREE.IcosahedronGeometry(0.14, 0), mat(0xf6c6d8));
      flower.position.copy(pad.position).add(new THREE.Vector3(0.1, 0.08, 0));
      group.add(flower);
    }
  }
  // kamienie i trzciny na brzegu
  const reedGeo = new THREE.CylinderGeometry(0.03, 0.05, 1.4, 4);
  reedGeo.translate(0, 0.7, 0);
  const reedTopGeo = new THREE.CylinderGeometry(0.09, 0.09, 0.35, 5);
  reedTopGeo.translate(0, 1.35, 0);
  for (let i = 0; i < 26; i++) {
    const a = rnd() * Math.PI * 2;
    const r = POND.r + (rnd() - 0.3) * 1.3;
    const x = POND.x + Math.cos(a) * r;
    const z = POND.z + Math.sin(a) * r;
    if (rnd() < 0.65) {
      const reed = new THREE.Group();
      for (let k = 0; k < 3; k++) {
        const stem = new THREE.Mesh(reedGeo, mat(0x7aa84e));
        stem.position.set((rnd() - 0.5) * 0.4, 0, (rnd() - 0.5) * 0.4);
        stem.rotation.z = (rnd() - 0.5) * 0.25;
        stem.scale.y = 0.7 + rnd() * 0.5;
        reed.add(stem);
        if (rnd() < 0.6) {
          const top = new THREE.Mesh(reedTopGeo, mat(0x8a5a3c));
          top.position.copy(stem.position);
          top.rotation.z = stem.rotation.z;
          top.scale.y = stem.scale.y;
          reed.add(top);
        }
      }
      reed.position.set(x, Math.max(heightAt(x, z), WATER_LEVEL), z);
      reed.userData.wind = true;
      group.add(reed);
    } else {
      const rock = new THREE.Mesh(new THREE.DodecahedronGeometry(0.3 + rnd() * 0.35, 0), mat(PALETTE.stone));
      rock.position.set(x, heightAt(x, z) + 0.05, z);
      rock.scale.y = 0.6;
      rock.rotation.set(rnd(), rnd() * 3, rnd());
      rock.castShadow = true;
      group.add(rock);
    }
  }
  // pomost
  const pier = new THREE.Group();
  for (let i = 0; i < 5; i++) {
    const plank = new THREE.Mesh(new THREE.BoxGeometry(1.4, 0.1, 0.42), mat(i % 2 ? PALETTE.plank : PALETTE.woodLight));
    plank.position.set(0, 0, i * 0.46);
    plank.castShadow = true;
    pier.add(plank);
  }
  for (const [px, pz] of [[-0.6, 0], [0.6, 0], [-0.6, 1.9], [0.6, 1.9]]) {
    const post = new THREE.Mesh(new THREE.CylinderGeometry(0.08, 0.08, 1.2, 5), mat(PALETTE.woodDark));
    post.position.set(px, -0.4, pz);
    pier.add(post);
  }
  pier.position.set(POND.x + 1.5, WATER_LEVEL + 0.3, POND.z - POND.r + 0.4);
  pier.rotation.y = -0.15;
  group.add(pier);
  mergeStatic(group);
  return { group, water };
}

export function createTerrain() {
  const group = new THREE.Group();
  group.name = 'terrain';
  const ground = buildGround();
  group.add(ground);
  group.add(buildSides());
  group.add(buildRoads());
  const pond = buildPond();
  group.add(pond.group);

  let t = 0;
  return {
    group,
    ground,
    water: pond.water,
    /** @param ice 0..1 – zamarznięcie stawu zimą */
    update(dt, ice = 0) {
      t += dt;
      const w = pond.water;
      w.material.color.copy(w.userData.summerColor).lerp(w.userData.iceColor, ice);
      w.material.opacity = 0.86 + ice * 0.12;
      // delikatne falowanie wody (zamarznięta nie faluje)
      const pos = w.geometry.attributes.position;
      const base = w.userData.basePositions;
      const amp = 0.03 * (1 - ice);
      for (let i = 1; i < pos.count; i++) {
        const x = base[i * 3];
        const z = base[i * 3 + 2];
        pos.setY(i, Math.sin(t * 1.4 + x * 1.3) * amp + Math.cos(t * 1.1 + z * 1.7) * amp);
      }
      pos.needsUpdate = true;
      w.geometry.computeVertexNormals();
    },
  };
}
