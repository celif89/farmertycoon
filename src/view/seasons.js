// Pory roku w grafice: płynna zmiana odcieni (świeża wiosna, pełne lato, złota i rdzawa jesień,
// biała zima), śnieg na ziemi i dachach, padający śnieg, spadające liście, zamarznięty staw.
// Pora roku pochodzi z kalendarza symulacji; tu tylko wygląd.
import * as THREE from 'three';
import { seasonUniforms } from './wind.js';
import { smoothstep } from './rand.js';

// Wygląd każdej pory (kolejność jak w balance.json: wiosna, lato, jesień, zima)
const LOOKS = [
  { foliage: [0.98, 1.1, 0.85], ground: [1.0, 1.07, 0.92], rust: 0, snow: 0, flowers: 1, leaves: 0, snowfall: 0, ice: 0 },
  { foliage: [1.05, 1.0, 0.85], ground: [1.04, 1.0, 0.86], rust: 0, snow: 0, flowers: 0.8, leaves: 0, snowfall: 0, ice: 0 },
  { foliage: [1.75, 0.98, 0.42], ground: [1.18, 0.98, 0.66], rust: 0.85, snow: 0, flowers: 0.15, leaves: 1, snowfall: 0, ice: 0 },
  { foliage: [0.85, 0.78, 0.7], ground: [0.92, 0.94, 0.98], rust: 0, snow: 0.92, flowers: 0, leaves: 0, snowfall: 1, ice: 1 },
];

function mix(a, b, t) {
  if (Array.isArray(a)) return a.map((v, i) => v + (b[i] - v) * t);
  return a + (b - a) * t;
}

/** Wygląd dla danej chwili: płynne przejście w ostatnich ~1,5 dnia pory. */
export function seasonLook(cal, hour) {
  const s = cal.seasonIndex;
  const progress = (cal.dayInSeason - 1 + hour / 24) / 7;
  const t = smoothstep(0.8, 1.0, progress);
  const a = LOOKS[s];
  const b = LOOKS[(s + 1) % 4];
  const out = {};
  for (const k of Object.keys(a)) out[k] = mix(a[k], b[k], t);
  return out;
}

export class SeasonsView {
  constructor(scene, world) {
    this.scene = scene;
    this.world = world;
    this.look = LOOKS[0];
    this.flowers = world.nature.getObjectByName('flowers');
    this.initSnow();
    this.initLeaves();
  }

  initSnow() {
    const n = 1400;
    const geo = new THREE.BufferGeometry();
    this.snowBase = new Float32Array(n * 4);
    for (let i = 0; i < n; i++) {
      this.snowBase[i * 4] = (Math.random() - 0.5) * 90;
      this.snowBase[i * 4 + 1] = Math.random() * 30;
      this.snowBase[i * 4 + 2] = (Math.random() - 0.5) * 90;
      this.snowBase[i * 4 + 3] = Math.random() * 10;
    }
    geo.setAttribute('position', new THREE.BufferAttribute(new Float32Array(n * 3), 3));
    this.snow = new THREE.Points(geo, new THREE.PointsMaterial({ color: 0xffffff, size: 0.22, transparent: true, opacity: 0.9, depthWrite: false }));
    this.snow.frustumCulled = false;
    this.scene.add(this.snow);
  }

  initLeaves() {
    const n = 220;
    const geo = new THREE.PlaneGeometry(0.22, 0.16);
    const mat = new THREE.MeshLambertMaterial({ color: 0xffffff, side: THREE.DoubleSide });
    this.leaves = new THREE.InstancedMesh(geo, mat, n);
    const palette = [0xe0902a, 0xc9572e, 0xe8b83a, 0xa8471f, 0xd9a441];
    const trees = this.world.treePositions ?? [];
    this.leafData = [];
    for (let i = 0; i < n; i++) {
      const t = trees.length ? trees[i % trees.length] : { x: 0, z: 0 };
      this.leafData.push({ x: t.x + (Math.random() - 0.5) * 3, z: t.z + (Math.random() - 0.5) * 3, h: Math.random() * 4, phase: Math.random() * 10, speed: 0.4 + Math.random() * 0.4 });
      this.leaves.setColorAt(i, new THREE.Color(palette[i % palette.length]));
    }
    this.leaves.frustumCulled = false;
    this.scene.add(this.leaves);
    this.tmp = new THREE.Object3D();
  }

  /**
   * @param cal     kalendarz z symulacji (calendarOf)
   * @param camera  do obliczenia kierunku „w górę” w przestrzeni widoku (śnieg na dachach)
   */
  update(dt, cal, hour, camera, focus, timeScale) {
    const L = seasonLook(cal, hour);
    this.look = L;
    seasonUniforms.uSnow.value = L.snow;
    seasonUniforms.uFoliageTint.value.setRGB(...L.foliage);
    seasonUniforms.uGroundTint.value.setRGB(...L.ground);
    seasonUniforms.uAutumnRust.value = L.rust;
    seasonUniforms.uViewUp.value.set(0, 1, 0).transformDirection(camera.matrixWorldInverse);
    if (this.flowers) {
      this.flowers.visible = L.flowers > 0.05;
      this.flowers.scale.y = Math.max(0.05, L.flowers);
    }
    // padający śnieg wokół miejsca, na które patrzy kamera
    this.snow.visible = L.snowfall > 0.05;
    if (this.snow.visible) {
      this.snow.material.opacity = 0.9 * L.snowfall;
      const pos = this.snow.geometry.attributes.position;
      const t = performance.now() / 1000;
      const sp = 1 + Math.min(3, timeScale) * 0.3;
      for (let i = 0; i < pos.count; i++) {
        const b = i * 4;
        const y = (this.snowBase[b + 1] - t * 1.6 * sp + 3000) % 30;
        pos.setXYZ(i, focus.x + this.snowBase[b] + Math.sin(t * 0.7 + this.snowBase[b + 3]) * 0.8, y, focus.z + this.snowBase[b + 2] + Math.cos(t * 0.5 + this.snowBase[b + 3]) * 0.8);
      }
      pos.needsUpdate = true;
    }
    // spadające liście jesienią
    this.leaves.visible = L.leaves > 0.05;
    if (this.leaves.visible) {
      const t = performance.now() / 1000;
      this.leafData.forEach((d, i) => {
        const fall = (d.h + t * d.speed * 0.6) % 5;
        const y = 5 - fall;
        this.tmp.position.set(d.x + Math.sin(t * 1.3 + d.phase) * 0.8, y + 0.05, d.z + Math.cos(t + d.phase) * 0.5);
        this.tmp.rotation.set(Math.sin(t * 2 + d.phase) * 1.4, t + d.phase, Math.cos(t * 1.7 + d.phase));
        this.tmp.scale.setScalar(L.leaves);
        this.tmp.updateMatrix();
        this.leaves.setMatrixAt(i, this.tmp.matrix);
      });
      this.leaves.instanceMatrix.needsUpdate = true;
    }
  }
}
