// Widok gałęzi etapu 5: króliki w klatkach i na wybiegu (kicają, strzygą uszami, „słupkują”),
// pszczoły nad ulami (jedna chmurka punktów na całą wieś), rój na gałęzi, drzewa owocowe
// (kwitną wiosną, owocują latem/jesienią, zimą gołe), cechy działki (staw, łąka kwietna, stary sad,
// ruina stodoły, skraj lasu) i wiadra z resztkami przy domach sąsiadów (dla świnki gracza).
// Tylko CZYTA stan symulacji. Ruchy zwierząt i pszczół – losowość widoku (fx z view/rand.js),
// układ kwiatów i drzew – stałe ziarno (makeRandom), więc nic tu nie wpływa na wynik gry.
// Wydajność: pszczoły to jeden obiekt Points, kwiaty łąki – InstancedMesh, przebudowa tylko po zmianie „podpisu”;
// króliki z daleka nie są animowane, w jednej klatce widać najwyżej MAX_RABBITS sztuk.
import * as THREE from 'three';
import { createModel } from './models/registry.js';
import { plantGeometry } from './models/plants.js';
import { Batch } from './farmView.js';
import { heightAt } from './terrain.js';
import { mergeStatic } from './merge.js';
import { PALETTE } from './palette.js';
import { patchMaterial } from './wind.js';
import { makeRandom, fx, damp, angleDamp } from './rand.js';
import { PLOTS, HOUSES, ROAD_DRAW } from './layout.js';
import { makeBadgeSprite } from './sprites.js';
import { calendarOf } from '../sim/index.js';
import { isBlooming } from '../sim/branches/orchard.js';
import { gateSide } from '../sim/nav/sites.js';
import { removeAndDispose } from './dispose.js';

const MAX_RABBITS = 18; // na klatkę – reszta „siedzi w budce”
const BEE_CAP = 1200;
const BEE_SEASON = { spring: 0.8, summer: 1, autumn: 0.45, winter: 0 };
const NO_FLY = new Set(['rain', 'storm', 'snow']);

function hash(str) {
  let h = 2166136261;
  for (let i = 0; i < str.length; i++) h = Math.imul(h ^ str.charCodeAt(i), 16777619);
  return h >>> 0;
}

const clamp = (v, a, b) => Math.max(a, Math.min(b, v));

/** Obrót budynku z symulacji (rot × 90°) → cos i sin. */
function rotOf(b) {
  const a = ((b.rot ?? 0) * Math.PI) / 2;
  return { c: Math.cos(a), s: Math.sin(a), a };
}

export class BranchesView {
  constructor(scene, data, farmView, effects, playerFarmId) {
    this.scene = scene;
    this.data = data;
    this.farmView = farmView;
    this.effects = effects;
    this.playerFarmId = playerFarmId;
    this.hitMat = new THREE.MeshBasicMaterial({ visible: false });
    this.time = 0;
    this.beeClock = 0;

    this.rabbits = new Map(); // id → aktor
    this.trees = new Map(); // id → { model, key, farmId, t }
    this.features = new Map(); // id → { group, hit, kind, farmId, pos }
    this.scraps = new Map(); // houseId → { group, sprite, hit, pos }
    this.scrapsSig = '';
    this.swarms = new Map(); // farmId → { model, key, cluster, anchor }
    this.flowerSig = '';
    this.flowers = new Batch(scene, plantGeometry('flowers'), patchMaterial(new THREE.MeshLambertMaterial({ color: 0xffffff, flatShading: true }), { wind: { amount: 0.12, maxHeight: 0.8 }, snow: 0.8 }), { shadow: false });
    this.initBees();
  }

  // =====================================================================================
  // klikanie i strzałki samouczka
  // =====================================================================================
  get pickables() {
    const out = [];
    for (const t of this.trees.values()) out.push(t.model);
    for (const f of this.features.values()) out.push(f.hit ?? f.group);
    for (const s of this.scraps.values()) out.push(s.hit, s.sprite);
    for (const s of this.swarms.values()) if (s.model.visible) out.push(s.model);
    return out;
  }

  get beastPickables() {
    const out = [];
    for (const a of this.rabbits.values()) if (a.model.visible) out.push(a.model);
    return out;
  }

  clear() {
    for (const a of this.rabbits.values()) removeAndDispose(this.scene, a.model);
    this.rabbits.clear();
    for (const t of this.trees.values()) removeAndDispose(this.scene, t.model);
    this.trees.clear();
    for (const f of this.features.values()) {
      removeAndDispose(this.scene, f.group);
      if (f.hit) removeAndDispose(this.scene, f.hit);
    }
    this.features.clear();
    this.clearScraps();
    for (const s of this.swarms.values()) removeAndDispose(this.scene, s.model);
    this.swarms.clear();
    this.flowerSig = '';
    this.flowers.begin();
    this.flowers.end();
    this.beeSig = '';
    this.beeCount = 0;
  }

  /**
   * Pozycja w świecie dla strzałek samouczka i „pokaż”: id drzewa, id cechy działki, id rodziny pszczelej,
   * 'hive' (pierwszy ul gracza), 'scraps' (pierwsze wiadro z resztkami), 'scraps:h3', 'swarm', id królika.
   */
  worldPos(what, state) {
    if (typeof what !== 'string') return null;
    const t = this.trees.get(what);
    if (t) return t.model.position.clone().setY(t.model.position.y + (t.model.userData.size?.h ?? 3) * 0.7);
    const f = this.features.get(what);
    if (f) return f.pos.clone().setY(f.pos.y + 1.5);
    const r = this.rabbits.get(what);
    if (r && r.model.visible) return r.model.position.clone().setY(r.model.position.y + 0.6);
    if (what === 'scraps' || what.startsWith('scraps:')) {
      const s = what === 'scraps' ? this.scraps.values().next().value : this.scraps.get(what.slice(7));
      return s ? s.pos.clone().setY(s.pos.y + 1) : null;
    }
    if (what === 'swarm') {
      const s = this.swarms.get(this.playerFarmId);
      return s && s.model.visible ? s.anchor.clone() : null;
    }
    const pf = state?.farms.find((x) => x.id === this.playerFarmId);
    if (what === 'hive' && pf) {
      const b = (pf.buildings ?? []).find((x) => x.type === 'hive' || x.type === 'beePavilion');
      return b ? this.farmView.worldPos(b.id) : null;
    }
    // id rodziny pszczelej → jej ul
    for (const farm of state?.farms ?? []) {
      const h = (farm.hives ?? []).find((x) => x.id === what);
      if (h) return this.farmView.worldPos(h.buildingId);
    }
    return null;
  }

  // =====================================================================================
  // synchronizacja ze stanem (co ~0,25 s; przebudowa tylko po zmianie)
  // =====================================================================================
  sync(state) {
    const cal = calendarOf(state.time.minute, this.data);
    const season = cal.season.id;
    this.syncRabbits(state);
    this.syncTrees(state, season);
    this.syncFeatures(state, season);
    this.syncScraps(state);
    this.syncSwarms(state);
    this.syncBees(state, cal);
  }

  // ---------- króliki ----------
  syncRabbits(state) {
    const seen = new Set();
    const breeds = this.data.breeds.rabbits ?? {};
    for (const farm of state.farms) {
      const perHutch = new Map();
      for (const a of farm.livestock ?? []) {
        if (a.species !== 'rabbit') continue;
        seen.add(a.id);
        const n = perHutch.get(a.buildingId) ?? 0;
        perHutch.set(a.buildingId, n + 1);
        const key = `${a.role === 'kit' ? 'kit' : 'adult'}|${a.breed}`;
        let actor = this.rabbits.get(a.id);
        if (!actor || actor.key !== key) {
          const br = breeds[a.breed] ?? {};
          const model = createModel('rabbit', { body: br.colors?.body, belly: br.colors?.belly, lop: Boolean(br.lop), giant: Boolean(br.giant), kit: a.role === 'kit' });
          model.userData.pick = { type: 'beast', id: a.id, farmId: farm.id };
          model.visible = false;
          this.scene.add(model);
          if (actor) removeAndDispose(this.scene, actor.model);
          actor = actor ?? { lx: 0, lz: 0, heading: fx() * 6, state: 'sit', timer: fx.range(0.5, 3), target: { x: 0, z: 0 }, hop: 0, up: 0, graze: 0, twitch: 0, placed: false };
          Object.assign(actor, { key, model, parts: model.userData.parts, farmId: farm.id, size: model.scale.x });
          this.rabbits.set(a.id, actor);
        }
        if (actor.buildingId !== a.buildingId) actor.placed = false;
        actor.buildingId = a.buildingId;
        actor.slot = n;
      }
    }
    for (const [id, a] of this.rabbits) {
      if (!seen.has(id)) {
        removeAndDispose(this.scene, a.model);
        this.rabbits.delete(id);
      }
    }
  }

  /** Prostokąt (lokalnie w klatce), po którym kica królik: przegródka klatki albo wybieg. */
  rabbitArea(ref, slot) {
    const ud = ref.object.userData;
    if (ud.compartments?.length) {
      const c = ud.compartments[slot % ud.compartments.length];
      return { x0: c.x - c.w / 2 + 0.12, x1: c.x + c.w / 2 - 0.12, z0: c.z - c.d / 2 + 0.1, z1: c.z + c.d / 2 - 0.1, y: c.y, cage: true };
    }
    const r = ud.run;
    if (r) return { x0: r.minX + 0.2, x1: r.maxX - 0.2, z0: r.minZ + 0.25, z1: r.maxZ - 0.2, y: r.y ?? 0, cage: false };
    return { x0: -0.8, x1: 0.8, z0: 0.5, z1: 1.5, y: 0, cage: false };
  }

  // ---------- drzewa owocowe ----------
  syncTrees(state, season) {
    const seen = new Set();
    for (const farm of state.farms) {
      for (const t of farm.trees ?? []) {
        seen.add(t.id);
        const K = this.data.orchard?.kinds?.[t.kind];
        const age = Math.round(clamp(t.age / Math.max(1, K?.fullDays ?? 60), 0, 1) * 6) / 6;
        const unripe = t.fruit > 0 && t.ripe < 1;
        const key = `${t.kind}|${age}|${unripe}|${t.x}|${t.z}|${Boolean(t.old)}`;
        let cur = this.trees.get(t.id);
        if (!cur || cur.key !== key) {
          const seed = t.seed ?? hash(t.id);
          const model = createModel('fruitTree', { kind: t.kind, age, seed, unripe, leafColor: t.old ? 0x5f9a48 : undefined });
          model.position.set(t.x, heightAt(t.x, t.z) - 0.03, t.z);
          model.rotation.y = (seed % 628) / 100;
          model.userData.pick = { type: 'tree', id: t.id, farmId: farm.id };
          this.scene.add(model);
          if (cur) removeAndDispose(this.scene, cur.model);
          cur = { model, key, farmId: farm.id };
          this.trees.set(t.id, cur);
        }
        // pora roku: zimą gołe gałęzie, wiosną kwiaty, owoce gdy wiszą na drzewie (lipa „owocuje” kwiatami latem)
        const ud = cur.model.userData;
        const winter = season === 'winter';
        const bloom = isBlooming(this.data, t, season);
        ud.leaves.visible = !winter;
        ud.bare.visible = winter;
        ud.blossom.visible = bloom && t.kind !== 'lime';
        ud.fruit.visible = t.kind === 'lime' ? bloom : t.kind === 'acacia' ? false : !winter && t.fruit > 0;
      }
    }
    for (const [id, t] of this.trees) {
      if (!seen.has(id)) {
        removeAndDispose(this.scene, t.model);
        this.trees.delete(id);
      }
    }
  }

  // ---------- cechy działki ----------
  syncFeatures(state, season) {
    const seen = new Set();
    for (const farm of state.farms) {
      for (const f of farm.features ?? []) {
        seen.add(f.id);
        if (this.features.has(f.id)) continue;
        const ref = this.buildFeature(farm, f);
        if (ref) this.features.set(f.id, ref);
      }
    }
    for (const [id, f] of this.features) {
      if (!seen.has(id)) {
        removeAndDispose(this.scene, f.group);
        if (f.hit) removeAndDispose(this.scene, f.hit);
        this.features.delete(id);
      }
    }
    // kwiaty łąki kwietnej: przebudowa tylko po zmianie pory roku albo listy łąk
    const meadows = [];
    for (const farm of state.farms) for (const f of farm.features ?? []) if (f.type === 'flowerMeadow' && f.x !== undefined) meadows.push(f);
    const sig = `${season}|${meadows.map((f) => f.id).join(',')}`;
    if (sig !== this.flowerSig) {
      this.flowerSig = sig;
      this.buildFlowers(meadows, season);
    }
  }

  buildFeature(farm, f) {
    const pick = { type: 'feature', id: f.id, farmId: farm.id, kind: f.type };
    const seed = hash(f.id);
    const hitBox = (w, h, d, x, z) => {
      const hit = new THREE.Mesh(new THREE.BoxGeometry(w, h, d), this.hitMat);
      hit.position.set(x, heightAt(x, z) + h / 2, z);
      hit.userData.pick = pick;
      this.scene.add(hit);
      return hit;
    };
    if (f.type === 'forestEdge' || f.edge) return this.buildForestEdge(farm, f, pick);
    if (f.x === undefined) return null;
    const pos = new THREE.Vector3(f.x, heightAt(f.x, f.z), f.z);
    const group = new THREE.Group();
    group.position.copy(pos);
    let hit = null;
    if (f.type === 'pond') {
      group.add(createModel('pond', { w: f.w ?? 7, d: f.d ?? 5, seed }));
      group.position.y += 0.02;
      hit = hitBox((f.w ?? 7) * 0.9, 0.3, (f.d ?? 5) * 0.9, f.x, f.z);
    } else if (f.type === 'ruinedBarn') {
      const m = createModel('ruinedBarn', { w: Math.max(4, (f.w ?? 9) - 2), d: Math.max(3, (f.d ?? 7) - 2), seed });
      mergeStatic(m);
      group.add(m);
      m.userData.pick = pick;
    } else if (f.type === 'flowerMeadow') {
      hit = hitBox(f.w ?? 9, 0.35, f.d ?? 6, f.x, f.z);
    } else if (f.type === 'oldOrchard') {
      // sam obszar sadu (drzewa to farm.trees) – płaskie pole do kliknięcia pod drzewami
      hit = hitBox(f.w ?? 10, 0.12, f.d ?? 8, f.x, f.z);
    } else {
      hit = hitBox(f.w ?? 4, 0.3, f.d ?? 4, f.x, f.z);
    }
    if (hit) hit.userData.pick = pick;
    else group.userData.pick = pick;
    this.scene.add(group);
    return { group, hit, kind: f.type, farmId: farm.id, pos };
  }

  /** Skraj lasu: rząd sosen i brzóz tuż za tylnym płotem działki (z daleka od dróg). */
  buildForestEdge(farm, f, pick) {
    const plot = PLOTS[f.plotId ?? farm.plotId];
    if (!plot) return null;
    const [x0, z0, x1, z1] = plot.rect;
    const { ix, iz } = gateSide(plot);
    const rnd = makeRandom(hash(f.id));
    const group = new THREE.Group();
    const along = ix !== 0 ? [z0 + 1, z1 - 1] : [x0 + 1, x1 - 1];
    const nearRoad = (x, z) => ROAD_DRAW.some((c) => c.pts.some((p, i) => {
      const q = c.pts[i + 1];
      if (!q) return false;
      const dx = q.x - p.x;
      const dz = q.z - p.z;
      const l2 = dx * dx + dz * dz || 1;
      const u = clamp(((x - p.x) * dx + (z - p.z) * dz) / l2, 0, 1);
      return Math.hypot(x - (p.x + dx * u), z - (p.z + dz * u)) < 3.6;
    }));
    for (let s = along[0]; s <= along[1]; s += rnd.range(2.2, 3.4)) {
      for (let row = 0; row < 2; row++) {
        const out = 2 + row * 2.6 + rnd.range(-0.6, 0.6);
        // tył działki: strona przeciwna do bramy
        const x = ix !== 0 ? (ix > 0 ? x1 + out : x0 - out) : s + rnd.range(-0.6, 0.6);
        const z = iz !== 0 ? (iz > 0 ? z1 + out : z0 - out) : s + rnd.range(-0.6, 0.6);
        if (nearRoad(x, z)) continue;
        const pine = rnd() < 0.75;
        const t = createModel('tree', { type: pine ? 'pine' : 'birch', color: pine ? rnd.pick(PALETTE.pine) : rnd.pick(PALETTE.leaf) });
        const sc = rnd.range(0.75, 1.15);
        t.scale.setScalar(sc);
        t.position.set(x, heightAt(x, z) - 0.05, z);
        t.rotation.y = rnd() * 6;
        group.add(t);
      }
    }
    group.userData.pick = pick;
    this.scene.add(group);
    const cx = ix !== 0 ? (ix > 0 ? x1 + 3 : x0 - 3) : (x0 + x1) / 2;
    const cz = iz !== 0 ? (iz > 0 ? z1 + 3 : z0 - 3) : (z0 + z1) / 2;
    return { group, hit: null, kind: f.type, farmId: farm.id, pos: new THREE.Vector3(cx, heightAt(cx, cz) + 2, cz) };
  }

  /** Kępki kwiatów na łące kwietnej (kolor zależny od pory roku; zimą pod śniegiem nic nie widać). */
  buildFlowers(meadows, season) {
    this.flowers.begin();
    const col = new THREE.Color();
    const dry = new THREE.Color(0xc9b070);
    for (const f of meadows) {
      if (season === 'winter') continue;
      const rnd = makeRandom(hash(f.id));
      const w = f.w ?? 9;
      const d = f.d ?? 6;
      const step = 0.75;
      for (let x = -w / 2 + 0.4; x <= w / 2 - 0.4; x += step) {
        for (let z = -d / 2 + 0.4; z <= d / 2 - 0.4; z += step) {
          const px = f.x + x + rnd.range(-0.3, 0.3);
          const pz = f.z + z + rnd.range(-0.3, 0.3);
          const green = rnd() < (season === 'spring' ? 0.35 : season === 'summer' ? 0.15 : 0.5);
          col.setHex(green ? rnd.pick(PALETTE.bush) : rnd.pick(PALETTE.flower));
          if (season === 'autumn') col.lerp(dry, 0.55);
          const s = rnd.range(0.55, 1) * (season === 'autumn' ? 0.75 : 1);
          this.flowers.add(px, heightAt(px, pz), pz, rnd() * 6, s * 0.7, s * (green ? 0.5 : 0.75), s * 0.7, col);
        }
      }
    }
    this.flowers.end();
  }

  // ---------- resztki dla świnki ----------
  clearScraps() {
    for (const s of this.scraps.values()) {
      removeAndDispose(this.scene, s.group);
      removeAndDispose(this.scene, s.hit);
      removeAndDispose(this.scene, s.sprite);
    }
    this.scraps.clear();
    this.scrapsSig = '';
  }

  syncScraps(state) {
    const pf = state.farms.find((f) => f.id === this.playerFarmId);
    const houses = pf?.scraps?.buckets > 0 ? pf.scraps.houses ?? [] : [];
    const counts = new Map();
    for (const h of houses) counts.set(h, (counts.get(h) ?? 0) + 1);
    const sig = [...counts].map(([h, n]) => `${h}:${n}`).join('|');
    if (sig === this.scrapsSig) return;
    this.clearScraps();
    this.scrapsSig = sig;
    const spots = this.data.worldgen?.village?.houses ?? [];
    counts.forEach((n, houseId) => {
      const idx = spots.findIndex((h) => h.id === houseId);
      const spot = spots[idx];
      if (!spot) return;
      // dom z dekoracji wsi (ten sam punkt) – stąd obrót i front domu
      const house = HOUSES.find((h) => Math.abs(h.x - spot.x) < 0.5 && Math.abs(h.z - spot.z) < 0.5) ?? HOUSES[idx] ?? { x: spot.x, z: spot.z, rot: 0, w: 5.6, d: 4.4 };
      const lx = house.w * 0.28;
      const lz = house.d / 2 + 0.9;
      const c = Math.cos(house.rot);
      const s = Math.sin(house.rot);
      const x = house.x + lx * c + lz * s;
      const z = house.z - lx * s + lz * c;
      const pos = new THREE.Vector3(x, heightAt(x, z), z);
      const pick = { type: 'scraps', houseId, farmId: this.playerFarmId };
      const group = new THREE.Group();
      for (let i = 0; i < Math.min(3, n); i++) {
        const bucket = createModel('scrapsBucket');
        bucket.scale.setScalar(1.8);
        bucket.position.set((i - (Math.min(3, n) - 1) / 2) * 0.6, 0, 0);
        bucket.rotation.y = i * 1.3;
        group.add(bucket);
      }
      mergeStatic(group);
      group.position.copy(pos);
      group.rotation.y = house.rot;
      group.userData.pick = pick;
      this.scene.add(group);
      const hit = new THREE.Mesh(new THREE.BoxGeometry(1.6, 1.4, 1.6), this.hitMat);
      hit.position.copy(pos).setY(pos.y + 0.7);
      hit.userData.pick = pick;
      this.scene.add(hit);
      const sprite = makeBadgeSprite();
      sprite.userData.draw('scraps', n);
      sprite.userData.pick = pick;
      const top = new THREE.Vector3(house.x, heightAt(house.x, house.z) + 6.6, house.z).lerp(pos, 0.35);
      sprite.position.copy(top);
      this.scene.add(sprite);
      this.scraps.set(houseId, { group, sprite, hit, pos, top, phase: idx });
    });
  }

  // ---------- rój ----------
  syncSwarms(state) {
    const now = state.time.minute;
    const seen = new Set();
    for (const farm of state.farms) {
      const s = farm.swarm;
      if (!s || now < s.at || now >= s.until) continue;
      seen.add(farm.id);
      const key = `${s.hiveId}|${s.at}`;
      const cur = this.swarms.get(farm.id);
      if (cur && cur.key === key) continue;
      if (cur) removeAndDispose(this.scene, cur.model);
      this.swarms.set(farm.id, this.buildSwarm(farm, s, key));
    }
    for (const [id, s] of this.swarms) {
      if (!seen.has(id)) {
        removeAndDispose(this.scene, s.model);
        this.swarms.delete(id);
      }
    }
  }

  buildSwarm(farm, s, key) {
    const colony = (farm.hives ?? []).find((h) => h.id === s.hiveId);
    const hiveRef = colony && this.farmView.buildings.get(colony.buildingId);
    const from = hiveRef ? hiveRef.object.position : new THREE.Vector3(PLOTS[farm.plotId].rect[0] + 4, 0, PLOTS[farm.plotId].rect[1] + 4);
    // najbliższe drzewo gospodarstwa (w promieniu 30 m) – rój siada na jego konarze
    let best = null;
    let bestD = 30;
    for (const t of farm.trees ?? []) {
      const ref = this.trees.get(t.id);
      if (!ref) continue;
      const d = Math.hypot(t.x - from.x, t.z - from.z);
      if (d < bestD) {
        best = ref;
        bestD = d;
      }
    }
    let model;
    if (best) {
      // pod brzegiem korony, od strony domyślnej kamery (południowy wschód), żeby korona go nie zasłaniała; konar biegnie do pnia
      const p = best.model.position;
      const cr = best.model.userData.crown ?? { y: 2, r: 1.4, ry: 1.2 };
      const dir = Math.PI / 4;
      const out = cr.r * 0.95;
      model = createModel('swarm', { seed: hash(key), branch: out * 0.9 });
      model.position.set(p.x + Math.sin(dir) * out, p.y + cr.y - cr.ry * 0.42, p.z + Math.cos(dir) * out);
      model.rotation.y = dir - Math.PI / 2;
    } else {
      model = createModel('swarm', { seed: hash(key), post: true });
      const x = from.x + 3;
      const z = from.z + 1.5;
      model.position.set(x, heightAt(x, z), z);
    }
    mergeStatic(model);
    model.userData.pick = { type: 'swarm', farmId: farm.id };
    // większe pole do kliknięcia wokół roju
    const top = model.userData.top;
    const hit = new THREE.Mesh(new THREE.BoxGeometry(1.2, 1.4, 1.2), this.hitMat);
    hit.position.set(top.x, top.y - 0.4, top.z);
    model.add(hit);
    this.scene.add(model);
    model.updateMatrixWorld(true);
    const anchor = model.localToWorld(new THREE.Vector3(top.x, top.y - 0.3, top.z));
    return { model, key, cluster: model.userData.cluster, anchor, farmId: farm.id };
  }

  // ---------- pszczoły ----------
  initBees() {
    const geo = new THREE.BufferGeometry();
    this.beePos = new Float32Array(BEE_CAP * 3);
    const colors = new Float32Array(BEE_CAP * 3);
    const yellow = new THREE.Color(0xe8b830);
    const brown = new THREE.Color(0x5a3a1e);
    for (let i = 0; i < BEE_CAP; i++) (i % 3 === 0 ? brown : yellow).toArray(colors, i * 3);
    const posAttr = new THREE.BufferAttribute(this.beePos, 3);
    posAttr.setUsage(THREE.DynamicDrawUsage);
    geo.setAttribute('position', posAttr);
    geo.setAttribute('color', new THREE.BufferAttribute(colors, 3));
    geo.setDrawRange(0, 0);
    // okrągła kropka (tekstura liczona w kodzie – bez płótna, działa też w testach)
    const N = 16;
    const px = new Uint8Array(N * N * 4);
    for (let y = 0; y < N; y++) {
      for (let x = 0; x < N; x++) {
        const d = Math.hypot(x + 0.5 - N / 2, y + 0.5 - N / 2) / (N / 2);
        px.set([255, 255, 255, d < 0.85 ? 255 : 0], (y * N + x) * 4);
      }
    }
    const dot = new THREE.DataTexture(px, N, N);
    dot.needsUpdate = true;
    this.bees = new THREE.Points(geo, new THREE.PointsMaterial({ size: 0.17, vertexColors: true, sizeAttenuation: true, map: dot, alphaTest: 0.5 }));
    this.bees.frustumCulled = false;
    this.bees.visible = false;
    this.scene.add(this.bees);
    // parametry lotu: kotwica (x, y, z), cel (x, z), prędkość, faza, rodzaj+promień
    this.beeParam = new Float32Array(BEE_CAP * 8);
    this.beeCount = 0;
    this.beeSig = '';
  }

  /** Ile pszczół i skąd lata (przebudowa listy tylko, gdy zmieni się siła rodzin, pora dnia/roku albo pogoda). */
  syncBees(state, cal) {
    const hour = ((state.time.minute % this.data.balance.time.minutesPerDay) / 60);
    const weather = state.weather?.today?.type;
    const seasonK = BEE_SEASON[cal.season.id] ?? 0;
    // lot tylko w dzień (od rana do wieczora), bez deszczu i śniegu
    const day = hour >= 7.5 && hour < 19.5 ? clamp(Math.min(hour - 7.5, 19.5 - hour) / 1.5, 0.25, 1) : 0;
    const act = NO_FLY.has(weather) ? 0 : seasonK * day;
    const anchors = [];
    for (const farm of state.farms) {
      // cel lotu zbieraczek: łąka kwietna, kwitnące drzewa i grządki gospodarstwa
      const targets = [];
      for (const f of farm.features ?? []) if (f.type === 'flowerMeadow' && f.x !== undefined) targets.push([f.x, f.z]);
      for (const t of farm.trees ?? []) if (isBlooming(this.data, t, cal.season.id)) targets.push([t.x, t.z]);
      for (const h of farm.hives ?? []) {
        const ref = this.farmView.buildings.get(h.buildingId);
        const ent = ref?.entrances?.[h.slot ?? 0] ?? ref?.entrances?.[0];
        if (!ent) continue;
        const n = Math.round((6 + 24 * clamp(h.strength ?? 0.5, 0, 1)) * act);
        if (n > 0) anchors.push({ ent, n, targets, id: h.id });
      }
      const sw = this.swarms.get(farm.id);
      if (sw) anchors.push({ ent: sw.anchor, n: 34, swarm: true, targets: [], id: `swarm-${farm.id}` });
    }
    const sig = anchors.map((a) => `${a.id}:${a.n}:${a.targets.length}`).join('|');
    if (sig === this.beeSig) return;
    this.beeSig = sig;
    const P = this.beeParam;
    let k = 0;
    for (const a of anchors) {
      const rnd = makeRandom(hash(a.id));
      for (let i = 0; i < a.n && k < BEE_CAP; i++, k++) {
        const o = k * 8;
        P[o] = a.ent.x;
        P[o + 1] = a.ent.y;
        P[o + 2] = a.ent.z;
        const forager = !a.swarm && rnd() < 0.4;
        if (forager) {
          // zbieraczka: leci do kwiatów (albo w losowym kierunku) i wraca
          const tg = a.targets.length ? a.targets[Math.floor(rnd() * a.targets.length)] : null;
          const ang = rnd() * Math.PI * 2;
          const dist = 5 + rnd() * 9;
          P[o + 3] = tg ? tg[0] + rnd.range(-3, 3) : a.ent.x + Math.cos(ang) * dist;
          P[o + 4] = tg ? tg[1] + rnd.range(-2, 2) : a.ent.z + Math.sin(ang) * dist;
          P[o + 5] = rnd.range(0.05, 0.09); // okrążeń na sekundę
          P[o + 7] = -1;
        } else {
          // przy wylotku (albo wokół roju): ósemki w powietrzu
          P[o + 3] = rnd() * Math.PI * 2;
          P[o + 4] = rnd.range(0.4, a.swarm ? 1.1 : 1.6);
          P[o + 5] = rnd.range(0.6, 1.3) * (a.swarm ? 1.6 : 1);
          P[o + 7] = 1;
        }
        P[o + 6] = rnd() * 10;
      }
    }
    this.beeCount = k;
    this.bees.geometry.setDrawRange(0, k);
    this.bees.visible = k > 0;
  }

  updateBees(dt, speed) {
    if (!this.beeCount) return;
    this.beeClock += dt * Math.min(3, Math.max(0, speed));
    const t = this.beeClock;
    const P = this.beeParam;
    const out = this.beePos;
    for (let i = 0; i < this.beeCount; i++) {
      const o = i * 8;
      const ax = P[o];
      const ay = P[o + 1];
      const az = P[o + 2];
      const ph = P[o + 6];
      if (P[o + 7] < 0) {
        // tam i z powrotem: u 0→1, lot po łuku w górę, kołysanie na boki
        const u = (t * P[o + 5] + ph) % 1;
        const f = Math.sin(Math.PI * u);
        const sway = Math.sin(t * 5 + ph * 3) * 0.35;
        out[i * 3] = ax + (P[o + 3] - ax) * f + sway;
        out[i * 3 + 1] = ay + 0.2 + f * 2.2 + Math.sin(t * 7 + ph) * 0.12;
        out[i * 3 + 2] = az + (P[o + 4] - az) * f + Math.cos(t * 4.3 + ph * 2) * 0.35;
      } else {
        const a = t * P[o + 5] * 2 + ph;
        const r = P[o + 4];
        const s = Math.sin(a);
        const lx = r * s;
        const lz = r * s * Math.cos(a) * 0.9;
        const c = Math.cos(P[o + 3]);
        const sn = Math.sin(P[o + 3]);
        out[i * 3] = ax + lx * c - lz * sn;
        out[i * 3 + 1] = ay + 0.25 + r * 0.35 * (1 + Math.sin(a * 1.7 + ph));
        out[i * 3 + 2] = az + lx * sn + lz * c;
      }
    }
    this.bees.geometry.attributes.position.needsUpdate = true;
  }

  // =====================================================================================
  // klatka
  // =====================================================================================
  update(dt, state, { hour, speed, cameraDistance, focus }) {
    this.time += dt;
    const moveDt = dt * Math.min(4, speed);
    const farR2 = (cameraDistance * 1.6 + 25) ** 2;
    const night = hour < 6.5 || hour >= 20.5;
    const wet = NO_FLY.has(state.weather?.today?.type);
    this.updateRabbits(dt, moveDt, focus, farR2, night || wet);
    this.updateBees(dt, speed);
    // rój lekko się kołysze
    for (const s of this.swarms.values()) {
      if (s.cluster) s.cluster.rotation.z = Math.sin(this.time * 1.3) * 0.06;
    }
    // dymki „resztki dla świnki” podskakują nad domami
    const k = Math.min(1.6, Math.max(0.35, cameraDistance * 0.035));
    for (const s of this.scraps.values()) {
      s.sprite.scale.set(1.6 * k, 0.8 * k, 1);
      s.sprite.position.copy(s.top);
      s.sprite.position.y += Math.sin(this.time * 2.5 + s.phase) * 0.15;
    }
  }

  updateRabbits(dt, moveDt, focus, farR2, hideInRun) {
    for (const a of this.rabbits.values()) {
      const ref = this.farmView.buildings.get(a.buildingId);
      const b = ref?.building;
      if (!ref || !b || a.slot >= MAX_RABBITS) {
        a.model.visible = false;
        continue;
      }
      // obszar i obrót klatki liczone raz (bez nowych obiektów w każdej klatce)
      if (a.areaRef !== ref || a.areaSlot !== a.slot) {
        a.area = this.rabbitArea(ref, a.slot);
        a.rot = rotOf(b);
        a.areaRef = ref;
        a.areaSlot = a.slot;
        a.placed = false;
      }
      const area = a.area;
      // na wybiegu tylko za dnia i bez deszczu – w nocy siedzą w domku (w klatkach widać je zawsze)
      if (!area.cage && hideInRun) {
        a.model.visible = false;
        a.placed = false;
        continue;
      }
      const { c, s, a: rotA } = a.rot;
      if (!a.placed) {
        a.lx = fx.range(area.x0, area.x1);
        a.lz = fx.range(area.z0, area.z1);
        a.state = 'sit';
        a.timer = fx.range(0.5, 3);
        a.placed = true;
      }
      a.model.visible = true;
      const wx = b.x + a.lx * c + a.lz * s;
      const wz = b.z - a.lx * s + a.lz * c;
      const gy = (area.cage ? heightAt(b.x, b.z) : heightAt(wx, wz)) + area.y;
      const dx = wx - focus.x;
      const dz = wz - focus.z;
      const far = dx * dx + dz * dz > farR2;
      let hopY = 0;
      if (!far && moveDt > 0) hopY = this.animateRabbit(a, area, dt, moveDt);
      a.model.position.set(wx, gy + hopY, wz);
      a.model.rotation.y = a.heading + rotA;
    }
  }

  /** Jeden królik: siedzi (strzyże uszami), kica do celu, staje „słupka”, skubie trawę. Zwraca wysokość skoku. */
  animateRabbit(a, area, dt, moveDt) {
    const p = a.parts;
    a.timer -= moveDt;
    let hopY = 0;
    let wantUp = 0;
    let wantGraze = 0;
    if (a.state === 'hop') {
      const tx = a.target.x - a.lx;
      const tz = a.target.z - a.lz;
      const d = Math.hypot(tx, tz);
      const sp = (area.cage ? 0.6 : 1.1) * a.size;
      a.heading = angleDamp(a.heading, Math.atan2(tx, tz), 10, dt);
      a.hop += moveDt * 2.8; // skoki na sekundę
      if (d < 0.03 || a.timer <= 0) {
        a.state = 'sit';
        a.timer = fx.range(1.5, 5);
        a.hop = 0;
      } else {
        const step = Math.min(d, sp * moveDt);
        a.lx += (tx / d) * step;
        a.lz += (tz / d) * step;
        const ph = a.hop % 1;
        hopY = Math.sin(Math.PI * ph) * 0.13 * a.size;
        p.pivot.rotation.x = -Math.sin(Math.PI * 2 * ph) * 0.22;
      }
    } else if (a.state === 'up') {
      wantUp = 1;
      p.head.rotation.y = Math.sin(this.time * 1.6 + a.lx * 9) * 0.6;
      if (a.timer <= 0) this.nextRabbitState(a, area);
    } else if (a.state === 'graze') {
      wantGraze = 1;
      if (a.timer <= 0) this.nextRabbitState(a, area);
    } else if (a.timer <= 0) {
      this.nextRabbitState(a, area);
    }
    if (a.state !== 'hop') {
      a.up = damp(a.up, wantUp, 6, dt);
      p.pivot.rotation.x = -0.62 * a.up;
      if (!wantUp) p.head.rotation.y = damp(p.head.rotation.y, 0, 4, dt);
    }
    a.graze = damp(a.graze, wantGraze, 5, dt);
    p.head.rotation.x = 0.45 * a.graze + (wantGraze ? Math.sin(this.time * 9) * 0.04 : Math.sin(this.time * 3 + a.lz * 7) * 0.02);
    // strzyżenie uszami: krótkie drgnięcie co jakiś czas (raz jedno, raz oba)
    a.twitch -= dt;
    if (a.twitch < -fx.range(1.5, 6)) a.twitch = 0.35;
    const tw = a.twitch > 0 ? Math.sin((0.35 - a.twitch) * 30) * 0.35 : 0;
    p.earL.rotation.x = tw;
    p.earR.rotation.x = a.twitch > 0 && a.slot % 2 ? tw : 0;
    p.tail.rotation.x = a.state === 'hop' ? 0.3 : 0;
    return hopY;
  }

  nextRabbitState(a, area) {
    const r = fx();
    if (r < 0.45) {
      a.state = 'hop';
      a.target.x = clamp(a.lx + fx.range(-1.6, 1.6), area.x0, area.x1);
      a.target.z = clamp(a.lz + fx.range(-1.4, 1.4), area.z0, area.z1);
      a.timer = 4;
      a.hop = 0;
    } else if (r < 0.62) {
      a.state = 'up';
      a.timer = fx.range(1.5, 3.5);
    } else if (r < 0.85 && !area.cage) {
      a.state = 'graze';
      a.timer = fx.range(2, 5);
    } else {
      a.state = 'sit';
      a.timer = fx.range(1.5, 4);
    }
  }
}
