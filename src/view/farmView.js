// Widok etapu 4: zagony z uprawami, łąki, budynki gospodarskie z wybiegami, krowy i świnie,
// ciągnik jeżdżący po polu, bańki z mlekiem i wóz ze zlewni, drogowskaz do miasteczka oraz pogoda
// (deszcz, burza z błyskawicami, grad, susza, przymrozek). Tylko CZYTA stan symulacji.
// Wydajność: rośliny, trawa, chwasty i siano to InstancedMesh (kilka wywołań rysowania na całą wieś),
// przebudowywane tylko gdy zmieni się „podpis” zagonów; zwierzęta z daleka nie są animowane.
import * as THREE from 'three';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';
import { createModel } from './models/registry.js';
import { makeFence } from './models/buildings.js';
import { BUILDING_BODY } from './models/farm.js';
import { heightAt } from './terrain.js';
import { mergeStatic } from './merge.js';
import { mat, matPlain } from './materials.js';
import { patchMaterial, seasonUniforms } from './wind.js';
import { PALETTE } from './palette.js';
import { makeRandom, fx, damp, angleDamp, smoothstep } from './rand.js';
import { PLOTS, ROAD_MAIN, ROAD_BRANCHES } from './layout.js';
import { makeBadgeSprite } from './sprites.js';
import { rotatePoint, kindFootprint, coopFootprint, troughCapacity } from '../sim/index.js';

const SHEDS = new Set(['cowshed', 'pigsty']);
const SOIL = { grass: 0x93c768, plowed: 0x8a5e40, sown: 0x9a6b4a, stubble: 0xcdb474 };
const YOUNG = new THREE.Color(0x7fbf55);
const OVERRIPE = new THREE.Color(0xa08a5a);
const BROKEN = new THREE.Color(0x9a8050);
const BED_INNER = 7.4;

/** Rodzaje roślin: siatka na zagonie, maks. wysokość, szerokość. */
const VISUALS = {
  grain: { grid: 8, h: 1.0, w: 1.0, color: 'ripen' },
  corn: { grid: 5, h: 2.3, w: 1.0, color: 'ripen' },
  bush: { grid: 5, h: 0.75, w: 1.15, color: 'leaf' },
  cabbage: { grid: 5, h: 0.75, w: 1.1, color: 'leaf' },
  pumpkin: { grid: 4, h: 0.45, w: 1.5, color: 'leaf' },
};

function hash(str) {
  let h = 2166136261;
  for (let i = 0; i < str.length; i++) h = Math.imul(h ^ str.charCodeAt(i), 16777619);
  return h >>> 0;
}

function instMaterial(patch) {
  const m = new THREE.MeshLambertMaterial({ color: 0xffffff, flatShading: true });
  return patchMaterial(m, patch);
}

/** Zbiór instancji jednego kształtu (rośnie, gdy brakuje miejsca). */
class Batch {
  constructor(scene, geo, material, { shadow = true } = {}) {
    this.scene = scene;
    this.geo = geo;
    this.material = material;
    this.shadow = shadow;
    this.mesh = null;
    this.cap = 0;
    this.items = [];
  }

  add(x, y, z, ry, sx, sy, sz, color) {
    this.items.push(x, y, z, ry, sx, sy, sz, color.r, color.g, color.b);
  }

  begin() {
    this.items.length = 0;
  }

  end() {
    const n = this.items.length / 10;
    if (n > this.cap) {
      if (this.mesh) {
        this.scene.remove(this.mesh);
        this.mesh.dispose();
      }
      this.cap = Math.max(64, Math.ceil(n * 1.4));
      this.mesh = new THREE.InstancedMesh(this.geo, this.material, this.cap);
      this.mesh.instanceColor = new THREE.InstancedBufferAttribute(new Float32Array(this.cap * 3), 3);
      this.mesh.castShadow = this.shadow;
      this.mesh.receiveShadow = true;
      this.scene.add(this.mesh);
    }
    if (!this.mesh) return;
    const o = Batch.tmp;
    const it = this.items;
    for (let i = 0; i < n; i++) {
      const b = i * 10;
      o.position.set(it[b], it[b + 1], it[b + 2]);
      o.rotation.set(0, it[b + 3], 0);
      o.scale.set(it[b + 4], it[b + 5], it[b + 6]);
      o.updateMatrix();
      this.mesh.setMatrixAt(i, o.matrix);
      this.mesh.instanceColor.setXYZ(i, it[b + 7], it[b + 8], it[b + 9]);
    }
    this.mesh.count = n;
    this.mesh.instanceMatrix.needsUpdate = true;
    this.mesh.instanceColor.needsUpdate = true;
    this.mesh.computeBoundingSphere();
    this.mesh.visible = n > 0;
  }
}
Batch.tmp = new THREE.Object3D();

/** Punkt lokalny budynku → świat (zgodnie z obrotem z symulacji). */
function toWorld(b, lx, lz) {
  const [dx, dz] = rotatePoint(lx, lz, b.rot);
  return new THREE.Vector3(b.x + dx, heightAt(b.x + dx, b.z + dz), b.z + dz);
}

/** Z = funkcja X na głównej drodze (do jazdy wozu ze zlewni). */
function roadZ(x) {
  for (let i = 0; i < ROAD_MAIN.length - 1; i++) {
    const [x0, z0] = ROAD_MAIN[i];
    const [x1, z1] = ROAD_MAIN[i + 1];
    if (x >= x0 && x <= x1) return z0 + ((x - x0) / (x1 - x0)) * (z1 - z0);
  }
  return 0;
}

export class FarmView {
  constructor(scene, data, effects) {
    this.scene = scene;
    this.data = data;
    this.effects = effects;
    this.hitMat = new THREE.MeshBasicMaterial({ visible: false });
    this.time = 0;

    // ---- zagony ----
    // ziemia zagonów: jedna siatka dopasowana do terenu (bruzdy po zaoraniu), kolory w wierzchołkach
    this.soilMat = patchMaterial(new THREE.MeshLambertMaterial({ vertexColors: true, flatShading: true }), { snow: 0.9 });
    this.soil = null;
    const cropMat = instMaterial({ wind: { amount: 0.07, maxHeight: 1.5 }, snow: 0.6 });
    const leafMat = instMaterial({ snow: 0.5 });
    const geo = {
      grain: new THREE.ConeGeometry(0.42, 1, 5).translate(0, 0.5, 0),
      corn: new THREE.ConeGeometry(0.38, 1, 4).translate(0, 0.5, 0),
      bush: new THREE.IcosahedronGeometry(0.5, 0).scale(1, 0.8, 1).translate(0, 0.4, 0),
      cabbage: new THREE.IcosahedronGeometry(0.45, 1).translate(0, 0.45, 0),
      pumpkin: new THREE.IcosahedronGeometry(0.55, 0).scale(1, 0.5, 1).translate(0, 0.27, 0),
    };
    this.crops = {
      grain: new Batch(scene, geo.grain, cropMat),
      corn: new Batch(scene, geo.corn, cropMat),
      bush: new Batch(scene, geo.bush, leafMat),
      cabbage: new Batch(scene, geo.cabbage, leafMat),
      pumpkin: new Batch(scene, geo.pumpkin, leafMat),
    };
    this.pumpkins = new Batch(scene, new THREE.SphereGeometry(0.42, 8, 6).scale(1, 0.8, 1).translate(0, 0.32, 0), leafMat);
    this.weeds = new Batch(scene, new THREE.IcosahedronGeometry(0.2, 0).translate(0, 0.2, 0), leafMat, { shadow: false });
    this.grass = new Batch(scene, new THREE.ConeGeometry(0.28, 1, 4).translate(0, 0.5, 0), instMaterial({ wind: { amount: 0.12, maxHeight: 1 }, snow: 0.9, ground: true }), { shadow: false });
    this.bales = new Batch(scene, new THREE.BoxGeometry(0.9, 0.45, 0.5).translate(0, 0.225, 0), instMaterial({ snow: 0.9 }));
    this.bedHits = new Map(); // bedId → mesh
    this.meadowHits = new Map(); // farmId:plotId → mesh
    this.meadowSpots = new Map(); // farmId → [Vector3] (gdzie krowy pasą się na łące)
    this.bedSig = '';
    this.meadowSig = '';
    this.baleSig = '';

    // ---- budynki, zwierzęta, maszyny ----
    this.buildings = new Map(); // id → ref
    this.beasts = new Map(); // id → actor
    this.tractors = new Map(); // farmId → actor
    this.cans = new Map(); // farmId → { group, cans }
    this.farmIds = new Set();

    // wóz ze zlewni
    this.truck = createModel('dairyTruck');
    this.truck.visible = false;
    scene.add(this.truck);
    // drogowskaz i miasteczko na wschodnim końcu drogi
    this.townSign = createModel('townSign');
    mergeStatic(this.townSign);
    this.townSign.position.set(86, heightAt(86, 2.6), 2.6);
    this.townSign.userData.pick = { type: 'town' };
    scene.add(this.townSign);

    this.initWeather();
  }

  get pickables() {
    const out = [this.townSign];
    for (const r of this.buildings.values()) out.push(r.object);
    for (const t of this.tractors.values()) if (t.model.visible) out.push(t.model);
    for (const c of this.cans.values()) if (c.group.visible) out.push(c.group);
    for (const h of this.bedHits.values()) out.push(h);
    for (const h of this.meadowHits.values()) out.push(h);
    return out;
  }

  get beastPickables() {
    const out = [];
    for (const a of this.beasts.values()) if (a.model.visible) out.push(a.model);
    return out;
  }

  clear() {
    for (const r of this.buildings.values()) this.scene.remove(r.group);
    this.buildings.clear();
    for (const a of this.beasts.values()) this.scene.remove(a.model);
    this.beasts.clear();
    for (const t of this.tractors.values()) this.scene.remove(t.model);
    this.tractors.clear();
    for (const c of this.cans.values()) this.scene.remove(c.group);
    this.cans.clear();
    for (const h of [...this.bedHits.values(), ...this.meadowHits.values()]) this.scene.remove(h);
    this.bedHits.clear();
    this.meadowHits.clear();
    this.bedSig = this.meadowSig = this.baleSig = '';
  }

  /** Pozycja obiektu w świecie (strzałki samouczka, „pokaż”). */
  worldPos(what) {
    if (typeof what !== 'string') return null;
    if (what.startsWith('bed:')) what = what.slice(4);
    const hit = this.bedHits.get(what);
    if (hit) return hit.position.clone().setY(hit.position.y + 1);
    const b = this.buildings.get(what);
    if (b) return b.object.position.clone().setY(b.object.position.y + b.height * 0.6);
    const a = this.beasts.get(what);
    if (a && a.model.visible) return a.model.position.clone().setY(a.model.position.y + 1.5);
    if (what === 'town') return this.townSign.position.clone().setY(3);
    return null;
  }

  // =====================================================================================
  // synchronizacja ze stanem (wywoływana co chwilę – sama sprawdza, czy coś się zmieniło)
  // =====================================================================================
  sync(state) {
    this.syncBuildings(state);
    this.syncBeds(state);
    this.syncMeadows(state);
    this.syncBeasts(state);
    this.syncMachines(state);
  }

  syncBuildings(state) {
    const seen = new Set();
    for (const farm of state.farms) {
      for (const b of farm.buildings ?? []) {
        seen.add(b.id);
        const key = `${b.level}|${b.x}|${b.z}|${b.rot}`;
        const cur = this.buildings.get(b.id);
        if (cur && cur.key === key) continue;
        if (cur) this.scene.remove(cur.group);
        const ref = this.buildBuilding(farm, b, farm.ownerType === 'player');
        ref.key = key;
        if (cur) this.effects?.sparkle(ref.object.position.clone().setY(ref.object.position.y + ref.height), 24);
        this.buildings.set(b.id, ref);
      }
    }
    for (const [id, r] of this.buildings) {
      if (!seen.has(id)) {
        this.scene.remove(r.group);
        this.buildings.delete(id);
      }
    }
  }

  buildBuilding(farm, b, isPlayer) {
    const group = new THREE.Group();
    const object = createModel(b.type, { level: b.level });
    object.position.set(b.x, heightAt(b.x, b.z), b.z);
    object.rotation.y = (b.rot * Math.PI) / 2;
    mergeStatic(object);
    object.userData.pick = { type: 'building', id: b.id, farmId: farm.id, kind: b.type };
    group.add(object);
    const body = BUILDING_BODY[b.type][b.level - 1];
    const ref = { group, object, height: object.userData.size?.h ?? 4, type: b.type, farmId: farm.id, isPlayer, door: toWorld(b, 0, body.d / 2 + 0.9) };
    if (SHEDS.has(b.type)) {
      const fp = this.data.buildings[b.type].levels[b.level - 1].footprint;
      const pen = [fp[0] + 0.4, body.d / 2 + 0.3, fp[2] - 0.4, fp[3] - 0.4];
      ref.pen = pen;
      ref.building = b;
      const corners = [[pen[0], pen[1]], [pen[2], pen[1]], [pen[2], pen[3]], [pen[0], pen[3]]].map(([x, z]) => {
        const p = toWorld(b, x, z);
        return [p.x, p.z];
      });
      const gate = toWorld(b, 0, pen[3]);
      const fence = makeFence(corners, heightAt, { closed: true, gaps: [{ x: gate.x, z: gate.z, width: 2 }], spacing: 1.6, height: b.type === 'pigsty' ? 0.8 : 1.1 });
      mergeStatic(fence);
      group.add(fence);
      // koryto (z paszą) i poidło przy ścianie, na wybiegu
      const local = new THREE.Group();
      local.position.copy(object.position);
      local.rotation.y = object.rotation.y;
      group.add(local);
      const tx = pen[0] + 1.4;
      const tz = pen[1] + 0.7;
      const trough = new THREE.Group();
      trough.position.set(tx, 0, tz);
      const tw = Math.min(3, (pen[2] - pen[0]) * 0.35);
      for (const [w, h, d, x, y, z] of [[tw, 0.1, 0.6, 0, 0.1, 0], [tw, 0.35, 0.08, 0, 0.25, 0.27], [tw, 0.35, 0.08, 0, 0.25, -0.27], [0.08, 0.35, 0.6, tw / 2, 0.25, 0], [0.08, 0.35, 0.6, -tw / 2, 0.25, 0]]) {
        const m = new THREE.Mesh(new THREE.BoxGeometry(w, h, d), mat(PALETTE.woodDark));
        m.position.set(x, y, z);
        trough.add(m);
      }
      const fill = new THREE.Mesh(new THREE.BoxGeometry(tw - 0.1, 0.25, 0.44), matPlain(b.type === 'pigsty' ? PALETTE.feed : PALETTE.straw));
      fill.geometry.translate(0, 0.125, 0);
      fill.position.y = 0.14;
      trough.add(fill);
      local.add(trough);
      const tub = new THREE.Group();
      tub.position.set(pen[2] - 1.2, 0, pen[1] + 0.8);
      const tubM = new THREE.Mesh(new THREE.CylinderGeometry(0.45, 0.4, 0.45, 10, 1, true), mat(0x8a8f96));
      tubM.position.y = 0.22;
      tub.add(tubM);
      const water = new THREE.Mesh(new THREE.CircleGeometry(0.42, 10), matPlain(0x6fc3d8));
      water.rotation.x = -Math.PI / 2;
      tub.add(water);
      local.add(tub);
      ref.fill = fill;
      ref.water = water;
      // błotko dla świń / kupka obornika za budynkiem
      if (b.type === 'pigsty') {
        const mud = new THREE.Mesh(new THREE.CircleGeometry(1, 12), matPlain(0x7a5238));
        mud.rotation.x = -Math.PI / 2;
        mud.scale.set(Math.min(2.4, (pen[2] - pen[0]) * 0.3), Math.min(1.6, (pen[3] - pen[1]) * 0.3), 1);
        const mx = (pen[0] + pen[2]) / 2 + 1;
        const mz = (pen[1] + pen[3]) / 2 + 0.6;
        mud.position.set(mx, 0.06, mz);
        local.add(mud);
        ref.mud = toWorld(b, mx, mz);
      }
      const heap = new THREE.Mesh(new THREE.ConeGeometry(1, 0.8, 7), mat(0x6a4a30));
      heap.geometry.translate(0, 0.4, 0);
      heap.position.set(body.w / 2 - 1, 0, -body.d / 2 - 0.9);
      local.add(heap);
      ref.heap = heap;
      // plakietki (tylko gracz): puste koryto, brak wody, brudno
      if (isPlayer) {
        ref.badges = {};
        for (const kind of ['feed', 'water', 'dirt']) {
          const s = makeBadgeSprite();
          s.userData.draw(kind);
          s.visible = false;
          group.add(s);
          ref.badges[kind] = s;
        }
        ref.top = object.position.clone().setY(object.position.y + ref.height + 1.2);
      }
    }
    this.scene.add(group);
    return ref;
  }

  /** Losowy punkt na wybiegu budynku. */
  penPoint(ref, margin = 0.8) {
    const p = ref.pen;
    return toWorld(ref.building, fx.range(p[0] + margin, p[2] - margin), fx.range(p[1] + margin + 0.6, p[3] - margin));
  }

  // ---------- zagony ----------
  syncBeds(state) {
    const parts = [];
    for (const farm of state.farms) for (const b of farm.beds ?? []) parts.push(`${b.id}:${b.soil}:${b.crop}:${Math.round(b.growth * 40)}:${Math.round(b.weeds * 10)}:${Math.round(b.damage * 10)}:${Math.round(b.overripe * 5)}:${Math.round(b.moisture * 4)}`);
    const sig = parts.join('|');
    if (sig === this.bedSig) return;
    this.bedSig = sig;
    const crops = this.data.crops.crops;
    const soilParts = [];
    for (const batch of Object.values(this.crops)) batch.begin();
    this.pumpkins.begin();
    this.weeds.begin();
    const seen = new Set();
    const col = new THREE.Color();
    const tmp = new THREE.Color();
    for (const farm of state.farms) {
      for (const b of farm.beds ?? []) {
        seen.add(b.id);
        const y = heightAt(b.x, b.z);
        col.setHex(SOIL[b.soil] ?? SOIL.plowed);
        if (b.soil !== 'grass' && b.soil !== 'stubble') col.multiplyScalar(1.08 - b.moisture * 0.22);
        soilParts.push(bedSoilGeometry(b, col));
        if (!this.bedHits.has(b.id)) {
          const hit = new THREE.Mesh(new THREE.BoxGeometry(BED_INNER, 0.5, BED_INNER), this.hitMat);
          hit.position.set(b.x, y + 0.25, b.z);
          hit.userData.pick = { type: 'bed', id: b.id, farmId: farm.id, plotId: b.plotId };
          this.scene.add(hit);
          this.bedHits.set(b.id, hit);
        }
        const rnd = makeRandom(hash(b.id));
        // chwasty
        const nWeeds = Math.round(b.weeds * 14);
        col.setHex(0x5f9a4a);
        for (let i = 0; i < nWeeds; i++) {
          const s = rnd.range(0.7, 1.4);
          const wx = b.x + rnd.range(-3.4, 3.4);
          const wz = b.z + rnd.range(-3.4, 3.4);
          this.weeds.add(wx, heightAt(wx, wz) + 0.1, wz, rnd() * 6, s, s, s, col);
        }
        if (!b.crop) continue;
        const def = crops[b.crop];
        const vis = VISUALS[def?.visual] ?? VISUALS.grain;
        const batch = this.crops[def?.visual] ?? this.crops.grain;
        const g = Math.max(0, Math.min(1, b.growth));
        const grow = 0.12 + 0.88 * smoothstep(0, 1, g);
        const ripe = vis.color === 'ripen' ? smoothstep(0.5, 1, g) : 0.35 + 0.65 * smoothstep(0, 0.6, g);
        // dynia: liście zostają zielone (pomarańczowe są tylko owoce)
        tmp.set(def?.visual === 'pumpkin' ? '#6f9a48' : def?.color ?? '#e8c860');
        const n = vis.grid;
        const step = (BED_INNER - 0.6) / n;
        for (let i = 0; i < n; i++) {
          for (let j = 0; j < n; j++) {
            const jx = rnd.range(-0.18, 0.18) * step;
            const jz = rnd.range(-0.18, 0.18) * step;
            const px = b.x - BED_INNER / 2 + 0.3 + step * (i + 0.5) + jx;
            const pz = b.z - BED_INNER / 2 + 0.3 + step * (j + 0.5) + jz;
            const broken = rnd() < b.damage;
            const v = rnd.range(0.85, 1.12);
            col.copy(YOUNG).lerp(tmp, ripe);
            if (b.overripe > 0) col.lerp(OVERRIPE, Math.min(0.8, b.overripe * 1.5));
            if (broken) col.lerp(BROKEN, 0.6);
            const w = vis.w * grow * v * step * 0.8;
            const h = vis.h * grow * v * (broken ? 0.35 : 1);
            const gy = heightAt(px, pz) + 0.12;
            batch.add(px, gy, pz, rnd() * 6, w, h, w, col);
            // dynie: owoce między liśćmi, gdy dojrzewają
            if (def?.visual === 'pumpkin' && g > 0.5 && (i + j) % 2 === 0 && !broken) {
              const s = 0.3 + 0.9 * smoothstep(0.5, 1, g);
              col.set(def.color).lerp(YOUNG, 1 - smoothstep(0.6, 1, g));
              this.pumpkins.add(px + 0.3, gy, pz - 0.3, rnd() * 6, s, s, s, col);
            }
          }
        }
      }
    }
    if (this.soil) {
      this.scene.remove(this.soil);
      this.soil.geometry.dispose();
      this.soil = null;
    }
    if (soilParts.length) {
      this.soil = new THREE.Mesh(mergeGeometries(soilParts, false), this.soilMat);
      this.soil.receiveShadow = true;
      this.scene.add(this.soil);
      for (const g of soilParts) g.dispose();
    }
    for (const batch of Object.values(this.crops)) batch.end();
    this.pumpkins.end();
    this.weeds.end();
    for (const [id, hit] of this.bedHits) {
      if (!seen.has(id)) {
        this.scene.remove(hit);
        this.bedHits.delete(id);
      }
    }
  }

  // ---------- łąki (trawa rośnie, po koszeniu niska) i siano przy stodole ----------
  syncMeadows(state) {
    const parts = [];
    for (const farm of state.farms) {
      for (const m of farm.meadows ?? []) parts.push(`${farm.id}:${m.plotId}:${Math.round(m.grass * 12)}`);
      parts.push(`${(farm.beds ?? []).length}:${(farm.buildings ?? []).length}:${farm.coops.length}`);
    }
    const sig = parts.join('|');
    if (sig !== this.meadowSig) {
      this.meadowSig = sig;
      this.grass.begin();
      const seen = new Set();
      const col = new THREE.Color();
      for (const farm of state.farms) {
        const spots = [];
        for (const m of farm.meadows ?? []) {
          const key = `${farm.id}:${m.plotId}`;
          seen.add(key);
          const plot = PLOTS[m.plotId];
          if (!plot) continue;
          const [x0, z0, x1, z1] = plot.rect;
          const busy = this.occupied(state, m.plotId);
          const rnd = makeRandom(hash(key));
          const h = 0.12 + 0.75 * m.grass;
          for (let x = x0 + 1; x < x1 - 0.8; x += 1.5) {
            for (let z = z0 + 1; z < z1 - 0.8; z += 1.5) {
              const px = x + rnd.range(-0.5, 0.5);
              const pz = z + rnd.range(-0.5, 0.5);
              const s = rnd.range(0.7, 1.3);
              const c = rnd();
              if (busy.some((r) => px > r[0] - 0.6 && px < r[2] + 0.6 && pz > r[1] - 0.6 && pz < r[3] + 0.6)) continue;
              col.setHex(PALETTE.grass[Math.floor(c * PALETTE.grass.length)]);
              if (m.grass < 0.3) col.lerp(new THREE.Color(0xc9c070), 0.4);
              this.grass.add(px, heightAt(px, pz), pz, c * 6, s, h * s, s, col);
              if (rnd() < 0.08) spots.push(new THREE.Vector3(px, heightAt(px, pz), pz));
            }
          }
          if (!this.meadowHits.has(key)) {
            const hit = new THREE.Mesh(new THREE.BoxGeometry(x1 - x0, 0.2, z1 - z0), this.hitMat);
            const cx = (x0 + x1) / 2;
            const cz = (z0 + z1) / 2;
            hit.position.set(cx, heightAt(cx, cz) + 0.1, cz);
            hit.userData.pick = { type: 'meadow', plotId: m.plotId, farmId: farm.id };
            this.scene.add(hit);
            this.meadowHits.set(key, hit);
          }
        }
        this.meadowSpots.set(farm.id, spots);
      }
      this.grass.end();
      for (const [key, hit] of this.meadowHits) {
        if (!seen.has(key)) {
          this.scene.remove(hit);
          this.meadowHits.delete(key);
        }
      }
    }
    // kostki siana przed stodołą (ile – zależy od zapasu)
    const baleParts = [];
    for (const farm of state.farms) {
      const barn = (farm.buildings ?? []).find((b) => b.type === 'barn');
      if (barn) baleParts.push(`${barn.id}:${barn.level}:${Math.min(12, Math.floor((farm.inventory.hay ?? 0) / 15))}`);
    }
    const bsig = baleParts.join('|');
    if (bsig !== this.baleSig) {
      this.baleSig = bsig;
      this.bales.begin();
      const col = new THREE.Color(PALETTE.straw);
      for (const farm of state.farms) {
        const barn = (farm.buildings ?? []).find((b) => b.type === 'barn');
        if (!barn) continue;
        const n = Math.min(12, Math.floor((farm.inventory.hay ?? 0) / 15));
        const body = BUILDING_BODY.barn[barn.level - 1];
        for (let i = 0; i < n; i++) {
          const layer = Math.floor(i / 4);
          const k = i % 4;
          const p = toWorld(barn, body.w / 2 - 0.8 - (k % 2) * 0.95 - layer * 0.3, body.d / 2 + 0.6 + Math.floor(k / 2) * 0.55);
          this.bales.add(p.x, p.y + layer * 0.45, p.z, (barn.rot * Math.PI) / 2, 1, 1, 1, col);
        }
      }
      this.bales.end();
    }
  }

  occupied(state, plotId) {
    const out = [];
    for (const f of state.farms) {
      for (const c of f.coops) if (c.plotId === plotId) out.push(coopFootprint(this.data, c.level, c.x, c.z, c.rot));
      for (const b of f.buildings ?? []) if (b.plotId === plotId) out.push(kindFootprint(this.data, b.type, b.level, b.x, b.z, b.rot));
      for (const b of f.beds ?? []) if (b.plotId === plotId) out.push([b.x - 4, b.z - 4, b.x + 4, b.z + 4]);
    }
    return out;
  }

  // ---------- krowy i świnie ----------
  syncBeasts(state) {
    const seen = new Set();
    for (const farm of state.farms) {
      for (const a of farm.livestock ?? []) {
        seen.add(a.id);
        const key = `${a.role}|${a.breed}`;
        const cur = this.beasts.get(a.id);
        if (cur && cur.key === key) continue;
        const model = a.species === 'cow'
          ? createModel('cow', { breed: a.breed, calf: a.role === 'calf', bull: a.role === 'bull' })
          : createModel('pig', { breed: a.breed, piglet: a.role === 'piglet' });
        model.userData.pick = { type: 'beast', id: a.id, farmId: farm.id };
        model.visible = false;
        this.scene.add(model);
        const actor = cur ?? { pos: new THREE.Vector3(), heading: fx() * 6, target: null, timer: 0, phase: fx() * 6, lie: 0, area: null };
        if (cur) {
          this.scene.remove(cur.model);
          model.visible = cur.model.visible;
        }
        Object.assign(actor, { key, model, parts: model.userData.parts, species: a.species, farmId: farm.id });
        this.beasts.set(a.id, actor);
      }
    }
    for (const [id, a] of this.beasts) {
      if (!seen.has(id)) {
        this.scene.remove(a.model);
        this.beasts.delete(id);
      }
    }
  }

  // ---------- ciągniki i bańki ----------
  syncMachines(state) {
    for (const farm of state.farms) {
      const tr = farm.machines?.tractor;
      const cur = this.tractors.get(farm.id);
      if (!tr) {
        if (cur) {
          this.scene.remove(cur.model);
          this.tractors.delete(farm.id);
        }
      } else if (!cur || cur.modelName !== tr.model) {
        if (cur) this.scene.remove(cur.model);
        const model = createModel('tractor', { model: tr.model });
        model.userData.pick = { type: 'tractor', farmId: farm.id };
        this.scene.add(model);
        const park = this.parkSpot(farm);
        model.position.copy(park);
        this.tractors.set(farm.id, { model, parts: model.userData.parts, modelName: tr.model, pos: park.clone(), heading: Math.PI, park, dustT: 0 });
      }
      const hasCows = (farm.buildings ?? []).some((b) => b.type === 'cowshed');
      const c = this.cans.get(farm.id);
      if (hasCows && !c) {
        const group = createModel('milkCans');
        const plot = PLOTS[farm.plotId];
        const gx = plot.gate.x - plot.gate.width / 2 - 1.4;
        const gz = plot.gate.z + (plot.gate.z === plot.rect[1] ? 1.2 : -1.2);
        group.position.set(gx, heightAt(gx, gz), gz);
        group.userData.pick = { type: 'milkCans', farmId: farm.id };
        this.scene.add(group);
        this.cans.set(farm.id, { group, cans: group.userData.cans });
      } else if (!hasCows && c) {
        this.scene.remove(c.group);
        this.cans.delete(farm.id);
      }
    }
  }

  /** Miejsce postoju ciągnika: przy bramie działki domowej, od środka. */
  parkSpot(farm) {
    const plot = PLOTS[farm.plotId];
    const [x0, z0, x1, z1] = plot.rect;
    const inward = plot.gate.z === z0 ? 1 : -1;
    const x = Math.min(x1 - 3, plot.gate.x + 4.5);
    const z = plot.gate.z + inward * 4;
    void x0;
    void z1;
    return new THREE.Vector3(x, heightAt(x, z), z);
  }

  // =====================================================================================
  // klatka
  // =====================================================================================
  update(dt, state, data, { hour, speed, cameraDistance, focus, season }) {
    this.time += dt;
    const moveDt = dt * Math.min(4, speed);
    const night = hour < 6 || hour >= 20.5;
    const winter = season?.id === 'winter';
    const now = state.time.minute;
    const k = Math.min(1.6, Math.max(0.35, cameraDistance * 0.035));
    const bob = Math.sin(this.time * 2.5) * 0.12;
    const farAway = (p) => p.distanceToSquared(focus) > (cameraDistance * 1.6 + 25) ** 2;

    // budynki: paśnik, woda, obornik, plakietki
    for (const farm of state.farms) {
      for (const b of farm.buildings ?? []) {
        const r = this.buildings.get(b.id);
        if (!r || !r.pen) continue;
        const cap = troughCapacity(data, b) || 1;
        r.fill.visible = b.trough > 0.01;
        r.fill.scale.y = Math.max(0.1, Math.min(1, b.trough / cap));
        r.water.visible = (b.water ?? 1) > 0.03;
        r.water.position.y = 0.05 + 0.35 * (b.water ?? 1);
        const manure = b.manure ?? 0;
        r.heap.visible = manure > 0.5 || (b.dirt ?? 0) > 0.3;
        r.heap.scale.setScalar(0.5 + Math.min(1, manure / 20 + (b.dirt ?? 0) * 0.5));
        if (r.badges) {
          const anyone = (farm.livestock ?? []).some((a) => a.buildingId === b.id);
          const show = [];
          if (anyone && b.trough <= 0.01 && !night) show.push(r.badges.feed);
          if (anyone && (b.water ?? 1) <= 0.05) show.push(r.badges.water);
          if ((b.dirt ?? 0) >= data.balance.coopCare.dirtyThreshold) show.push(r.badges.dirt);
          for (const s of Object.values(r.badges)) s.visible = show.includes(s);
          show.forEach((s, i) => {
            s.scale.set(1.6 * k, 0.8 * k, 1);
            s.position.copy(r.top).add(new THREE.Vector3((i - (show.length - 1) / 2) * 1.7 * k, bob, 0));
          });
        }
      }
    }

    // zwierzęta: w dzień na wybiegu albo na łące, nocą (i zimą poza południem) w środku
    const byId = new Map();
    for (const farm of state.farms) for (const a of farm.livestock ?? []) byId.set(a.id, a);
    for (const [id, actor] of this.beasts) {
      const a = byId.get(id);
      const home = a && this.buildings.get(a.buildingId);
      const inside = !a || !home || !home.pen || night || (winter && (hour < 10 || hour > 15)) || a.sickUntil > now;
      if (inside) {
        actor.model.visible = false;
        actor.area = null;
        continue;
      }
      const spots = a.activity === 'pasture' ? this.meadowSpots.get(actor.farmId) : null;
      const area = spots?.length ? 'meadow' : `pen:${a.buildingId}`;
      if (!actor.model.visible) {
        actor.model.visible = true;
        actor.pos.copy(actor.seen ? home.door : this.penPoint(home));
        actor.seen = true;
        actor.target = null;
      }
      if (actor.area !== area) {
        actor.area = area;
        actor.target = null;
        actor.timer = 0;
      }
      actor.timer -= moveDt;
      if (!actor.target && actor.timer <= 0) {
        if (actor.species === 'pig' && home.mud && fx() < 0.35) {
          actor.target = home.mud.clone().add(new THREE.Vector3(fx.range(-1, 1), 0, fx.range(-0.6, 0.6)));
          actor.wantLie = true;
        } else {
          actor.target = area === 'meadow' ? fx.pick(spots).clone().add(new THREE.Vector3(fx.range(-1, 1), 0, fx.range(-1, 1))) : this.penPoint(home);
          actor.wantLie = false;
        }
      }
      const far = farAway(actor.pos);
      let moving = false;
      if (actor.target) {
        const dx = actor.target.x - actor.pos.x;
        const dz = actor.target.z - actor.pos.z;
        const d = Math.hypot(dx, dz);
        const sp = (actor.species === 'cow' ? 0.8 : 0.9) * moveDt;
        if (d <= sp || d < 0.05) {
          actor.target = null;
          actor.timer = fx.range(4, 14);
        } else {
          actor.pos.x += (dx / d) * sp;
          actor.pos.z += (dz / d) * sp;
          actor.heading = angleDamp(actor.heading, Math.atan2(dx, dz), 5, dt);
          moving = true;
        }
      }
      actor.pos.y = heightAt(actor.pos.x, actor.pos.z);
      actor.lie = damp(actor.lie, !moving && actor.wantLie ? 1 : 0, 3, dt);
      actor.model.position.copy(actor.pos);
      actor.model.position.y -= actor.lie * 0.18;
      actor.model.rotation.set(0, actor.heading, actor.lie * 1.35);
      if (far) continue;
      // animacja: nogi, ogon, głowa (z daleka pomijamy)
      const p = actor.parts;
      actor.phase += moveDt * (moving ? 6 : 0);
      const s = moving ? Math.sin(actor.phase) * 0.45 : 0;
      p.legs[0].rotation.x = damp(p.legs[0].rotation.x, s, 12, dt);
      p.legs[3].rotation.x = damp(p.legs[3].rotation.x, s, 12, dt);
      p.legs[1].rotation.x = damp(p.legs[1].rotation.x, -s, 12, dt);
      p.legs[2].rotation.x = damp(p.legs[2].rotation.x, -s, 12, dt);
      const t = this.time + actor.phase;
      p.tail.rotation.z = Math.sin(t * (actor.species === 'cow' ? 2.2 : 5)) * (actor.species === 'cow' ? 0.35 : 0.5);
      const graze = !moving && actor.species === 'cow' && actor.timer % 7 < 4.5;
      p.head.rotation.x = damp(p.head.rotation.x, graze ? 0.75 : moving ? 0.1 : Math.sin(t * 0.7) * 0.15, 4, dt);
      p.head.rotation.y = moving ? 0 : Math.sin(t * 0.4) * 0.35;
      p.body.position.y = (actor.species === 'cow' ? 0.94 : 0.49) + (moving ? Math.abs(Math.cos(actor.phase)) * 0.04 : Math.sin(t * 1.3) * 0.01);
    }

    // ciągniki: praca maszynowa → jazda „wężykiem” po zagonie lub łące
    for (const farm of state.farms) {
      const actor = this.tractors.get(farm.id);
      if (!actor) continue;
      const tr = farm.machines.tractor;
      const task = farm.work?.queue.find((t) => t.status === 'running' && t.method === 'machine');
      let target = actor.park;
      let working = false;
      if (task) {
        const owner = task.targetFarmId ? state.farms.find((f) => f.id === task.targetFarmId) : farm;
        const p = 1 - task.left / Math.max(1, task.duration);
        const area = this.workArea(owner, task);
        if (area) {
          target = serpentine(area, p);
          working = actor.pos.distanceTo(target) < 3;
        }
      }
      const before = actor.pos.clone();
      const d = actor.pos.distanceTo(target);
      if (d > 0.02) {
        // przy pracy jedzie za postępem; dojazd na pole / powrót – szybko (praca trwa tylko kilka sekund)
        const step = Math.min(d, working ? 6 * moveDt : Math.max(9 * moveDt, d * (1 - Math.exp(-2.5 * moveDt))));
        actor.pos.lerp(target, step / d);
        actor.pos.y = heightAt(actor.pos.x, actor.pos.z);
      }
      const moved = before.distanceTo(actor.pos);
      if (moved > 0.01) actor.heading = angleDamp(actor.heading, Math.atan2(actor.pos.x - before.x, actor.pos.z - before.z), 6, dt);
      else if (!task) actor.heading = angleDamp(actor.heading, Math.PI, 2, dt);
      actor.model.position.copy(actor.pos);
      actor.model.rotation.set(tr.broken ? 0.06 : 0, actor.heading, tr.broken ? 0.08 : 0);
      actor.parts.driver.visible = moved > 0.01 || working;
      actor.parts.tool.visible = Boolean(task);
      for (const w of actor.parts.wheels) w.rotation.x += moved * 1.6;
      actor.dustT -= dt;
      if (working && moved > 0.005 && actor.dustT <= 0 && !farAway(actor.pos)) {
        actor.dustT = 0.3;
        this.effects?.burst(actor.pos.clone().add(new THREE.Vector3(0, 0.4, 0)), task.action === 'harvest' || task.action === 'mow' ? PALETTE.straw : PALETTE.soilLight, 4);
      }
      if (tr.broken) {
        actor.dustT -= dt;
        if (actor.dustT <= -0.6) {
          actor.dustT = 0;
          this.effects?.puff(actor.pos.clone().add(new THREE.Vector3(0, 1.6, 0.6)));
        }
      }
    }

    // bańki z mlekiem i wóz ze zlewni
    for (const farm of state.farms) {
      const c = this.cans.get(farm.id);
      if (!c) continue;
      const milk = farm.inventory.milk ?? 0;
      c.cans.forEach((can, i) => (can.visible = milk > i * 15));
    }
    this.updateTruck(state, data, hour);

    this.updateWeather(dt, state, focus, speed, hour);
  }

  /** Prostokąt pracy (zagon albo łąka) dla zadania. */
  workArea(owner, task) {
    if (task.bedId) {
      const b = owner?.beds?.find((x) => x.id === task.bedId);
      return b ? [b.x - 3.2, b.z - 3.2, b.x + 3.2, b.z + 3.2, 1.6] : null;
    }
    if (task.plotId && PLOTS[task.plotId]) {
      const r = PLOTS[task.plotId].rect;
      return [r[0] + 2, r[1] + 2, r[2] - 2, r[3] - 2, 4];
    }
    return null;
  }

  updateTruck(state, data, hour) {
    const th = data.town.dairy.truckHour;
    const anyCows = state.farms.some((f) => (f.livestock ?? []).some((a) => a.species === 'cow'));
    const t = (hour - (th - 0.6)) / 1.2;
    this.truck.visible = anyCows && t > 0 && t < 1;
    if (!this.truck.visible) return;
    // przyjeżdża ze wschodu, staje przy dróżce do gracza, odjeżdża na zachód
    const stopX = ROAD_BRANCHES[0][0][0] + 2;
    let x;
    let dir;
    if (t < 0.4) {
      x = 100 - (100 - stopX) * smoothstep(0, 0.4, t);
      dir = -1;
    } else if (t < 0.6) {
      x = stopX;
      dir = -1;
    } else {
      x = stopX - (stopX + 100) * smoothstep(0.6, 1, t);
      dir = -1;
    }
    const z = roadZ(x) + 0.9;
    this.truck.position.set(x, heightAt(x, z), z);
    this.truck.rotation.y = dir < 0 ? Math.PI : 0;
  }

  // ---------- pogoda ----------
  initWeather() {
    const n = 1600;
    const pos = new Float32Array(n * 6);
    this.rainBase = new Float32Array(n * 4);
    for (let i = 0; i < n; i++) {
      this.rainBase[i * 4] = (Math.random() - 0.5) * 90;
      this.rainBase[i * 4 + 1] = Math.random() * 28;
      this.rainBase[i * 4 + 2] = (Math.random() - 0.5) * 90;
      this.rainBase[i * 4 + 3] = 0.7 + Math.random() * 0.6;
    }
    const geo = new THREE.BufferGeometry();
    geo.setAttribute('position', new THREE.BufferAttribute(pos, 3));
    this.rain = new THREE.LineSegments(geo, new THREE.LineBasicMaterial({ color: 0xbfd8ea, transparent: true, opacity: 0.55, depthWrite: false }));
    this.rain.frustumCulled = false;
    this.rain.visible = false;
    this.scene.add(this.rain);
    const hg = new THREE.BufferGeometry();
    hg.setAttribute('position', new THREE.BufferAttribute(new Float32Array(600 * 3), 3));
    this.hail = new THREE.Points(hg, new THREE.PointsMaterial({ color: 0xf4f8ff, size: 0.35, transparent: true, opacity: 0.95, depthWrite: false }));
    this.hail.frustumCulled = false;
    this.hail.visible = false;
    this.scene.add(this.hail);
    this.flash = new THREE.HemisphereLight(0xe8f0ff, 0x8090a0, 0);
    this.scene.add(this.flash);
    this.flashT = 3;
    this.rainAmount = 0;
  }

  updateWeather(dt, state, focus, speed, hour) {
    const w = state.weather?.today;
    const type = w?.type;
    const wantRain = type === 'rain' ? 1 : type === 'storm' ? 1.4 : 0;
    this.rainAmount = damp(this.rainAmount, wantRain, 0.8, dt);
    const t = performance.now() / 1000;
    const sp = 1 + Math.min(4, speed) * 0.15;
    this.rain.visible = this.rainAmount > 0.03;
    if (this.rain.visible) {
      const n = Math.floor((this.rainBase.length / 4) * Math.min(1, this.rainAmount));
      const pos = this.rain.geometry.attributes.position;
      const slant = type === 'storm' ? 0.35 : 0.1;
      for (let i = 0; i < pos.count / 2; i++) {
        const b = i * 4;
        if (i >= n) {
          pos.setXYZ(i * 2, 0, -100, 0);
          pos.setXYZ(i * 2 + 1, 0, -100, 0);
          continue;
        }
        const y = (this.rainBase[b + 1] - t * 22 * sp * this.rainBase[b + 3] + 30000) % 28;
        const x = focus.x + this.rainBase[b];
        const z = focus.z + this.rainBase[b + 2];
        pos.setXYZ(i * 2, x, y, z);
        pos.setXYZ(i * 2 + 1, x + slant * 0.6, y + 0.7, z);
      }
      pos.needsUpdate = true;
      this.rain.material.opacity = 0.5 * Math.min(1, this.rainAmount);
    }
    // grad – białe kulki przy burzy z gradem
    this.hail.visible = Boolean(w?.hail) && (type === 'storm' || type === 'rain');
    if (this.hail.visible) {
      const pos = this.hail.geometry.attributes.position;
      for (let i = 0; i < pos.count; i++) {
        const b = i * 4;
        const y = (this.rainBase[b + 1] - t * 16 * sp + 30000) % 28;
        pos.setXYZ(i, focus.x + this.rainBase[b] * 0.7, y, focus.z + this.rainBase[b + 2] * 0.7);
      }
      pos.needsUpdate = true;
    }
    // błyskawice
    if (type === 'storm') {
      this.flashT -= dt;
      if (this.flashT <= 0) {
        this.flashT = fx.range(3, 9) / Math.min(2, Math.max(1, speed));
        this.flash.intensity = hour > 6 && hour < 20 ? 2.2 : 3.2;
      }
    }
    this.flash.intensity = damp(this.flash.intensity, 0, 9, dt);
    // susza – żółtawa, spalona trawa; przymrozek – szron rano
    if (type === 'drought') seasonUniforms.uGroundTint.value.multiply(new THREE.Color(1.12, 0.98, 0.7));
    if (type === 'frost' && hour < 11) seasonUniforms.uSnow.value = Math.max(seasonUniforms.uSnow.value, 0.4 * (1 - smoothstep(8, 11, hour)));
    if (type === 'rain' || type === 'storm') seasonUniforms.uGroundTint.value.multiplyScalar(0.92);
  }
}

/** Pozycja na „wężyku” (rzędy tam i z powrotem) w prostokącie [x0,z0,x1,z1,rozstaw] dla postępu p 0..1. */
function serpentine(area, p) {
  const [x0, z0, x1, z1, gap] = area;
  const rows = Math.max(1, Math.round((z1 - z0) / gap) + 1);
  const total = rows * (x1 - x0);
  let d = Math.max(0, Math.min(1, p)) * total;
  const row = Math.min(rows - 1, Math.floor(d / (x1 - x0)));
  d -= row * (x1 - x0);
  const x = row % 2 === 0 ? x0 + d : x1 - d;
  const z = z0 + (rows > 1 ? (row * (z1 - z0)) / (rows - 1) : (z1 - z0) / 2);
  return new THREE.Vector3(x, heightAt(x, z), z);
}

/**
 * Ziemia jednego zagonu: siatka 12×12 dopasowana do terenu. Zaorany / obsiany zagon ma bruzdy (fala wzdłuż Z),
 * ściernisko i darń są płaskie. Brzeg lekko wpuszczony w ziemię, żeby nie było szpar.
 */
function bedSoilGeometry(b, color) {
  const n = 12;
  const geo = new THREE.PlaneGeometry(BED_INNER, BED_INNER, n, n);
  geo.rotateX(-Math.PI / 2);
  const pos = geo.attributes.position;
  const ridged = b.soil === 'plowed' || b.soil === 'sown';
  const colors = new Float32Array(pos.count * 3);
  const c = new THREE.Color();
  for (let i = 0; i < pos.count; i++) {
    const lx = pos.getX(i);
    const lz = pos.getZ(i);
    const edge = Math.abs(lx) > BED_INNER / 2 - 0.01 || Math.abs(lz) > BED_INNER / 2 - 0.01;
    const wave = ridged ? (Math.sin((lz / BED_INNER) * Math.PI * 12) * 0.5 + 0.5) : 0.5;
    const x = b.x + lx;
    const z = b.z + lz;
    pos.setXYZ(i, x, heightAt(x, z) + (edge ? 0.02 : 0.1 + wave * (ridged ? 0.12 : 0)), z);
    c.copy(color).multiplyScalar(ridged ? 0.86 + wave * 0.2 : 1);
    c.toArray(colors, i * 3);
  }
  geo.setAttribute('color', new THREE.BufferAttribute(colors, 3));
  geo.deleteAttribute('uv');
  geo.computeVertexNormals();
  return geo;
}
