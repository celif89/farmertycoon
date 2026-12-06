// Kurniki wszystkich gospodarstw: model wg poziomu i obrotu, wybieg, karmnik, poidło (poziom wody),
// brud na wybiegu, jajka w gnieździe, plakietki i podgląd stawiania nowego kurnika na siatce.
import * as THREE from 'three';
import { createModel } from './models/registry.js';
import { makeFence, makeInsulation } from './models/buildings.js';
import { heightAt } from './terrain.js';
import { mergeStatic } from './merge.js';
import { mat, matPlain } from './materials.js';
import { PALETTE } from './palette.js';
import { makeBadgeSprite } from './sprites.js';
import { feederCapacity, isCoopSick, rotateRect, rotatePoint, canPlace, farmPlots, plotDef } from '../sim/index.js';
import { removeAndDispose } from './dispose.js';

function localToWorld(obj, v) {
  obj.updateMatrixWorld(true);
  return v.clone().applyMatrix4(obj.matrixWorld);
}

export class CoopsView {
  constructor(scene, data, effects) {
    this.scene = scene;
    this.data = data;
    this.effects = effects;
    this.coops = new Map();
    this.ghost = null;
    this.eggGeo = new THREE.SphereGeometry(0.07, 8, 6);
    this.eggGeo.scale(1, 1.3, 1);
    this.time = 0;
  }

  get pickables() {
    const out = [];
    for (const r of this.coops.values()) out.push(r.object, r.feeder);
    return out;
  }

  get ghosts() {
    return [];
  }

  get(coopId) {
    return this.coops.get(coopId) ?? null;
  }

  clear() {
    for (const r of this.coops.values()) removeAndDispose(this.scene, r.group, ...r.sprites);
    this.coops.clear();
  }

  sync(state, playerFarmId) {
    const seen = new Set();
    for (const farm of state.farms) {
      for (const coop of farm.coops) {
        seen.add(coop.id);
        const r = this.coops.get(coop.id);
        const key = `${coop.level}|${coop.insulated}|${coop.x}|${coop.z}|${coop.rot}`;
        if (r && r.key === key) continue;
        if (r) removeAndDispose(this.scene, r.group, ...r.sprites);
        const fresh = this.build(farm, coop, farm.id === playerFarmId);
        fresh.key = key;
        if (r) this.effects?.sparkle(fresh.object.position.clone().setY(fresh.object.position.y + 2.5), 24);
        this.coops.set(coop.id, fresh);
      }
    }
    for (const [id, r] of this.coops) {
      if (!seen.has(id)) {
        removeAndDispose(this.scene, r.group, ...r.sprites);
        this.coops.delete(id);
      }
    }
  }

  build(farm, coop, isPlayer) {
    const levelDef = this.data.buildings.coop.levels[coop.level - 1];
    const group = new THREE.Group();
    group.name = `coop-${coop.id}`;
    const object = createModel('coop', { level: coop.level, color: farm.color });
    object.position.set(coop.x, heightAt(coop.x, coop.z), coop.z);
    object.rotation.y = (coop.rot * Math.PI) / 2;
    if (coop.insulated) object.add(makeInsulation(object.userData.size));
    mergeStatic(object);
    object.userData.pick = { type: 'coop', id: coop.id, farmId: farm.id };
    group.add(object);
    const [rx0, rz0, rx1, rz1] = rotateRect(levelDef.run, coop.x, coop.z, coop.rot);
    const run = { minX: rx0, maxX: rx1, minZ: rz0, maxZ: rz1 };
    const rampBottom = localToWorld(object, object.userData.rampBottom);
    const rampTop = localToWorld(object, object.userData.rampTop);
    // brama wybiegu na tej krawędzi, przy której jest rampa
    const edges = [[rx0, rz0, rx1, rz0], [rx1, rz0, rx1, rz1], [rx1, rz1, rx0, rz1], [rx0, rz1, rx0, rz0]];
    const fence = makeFence([[rx0, rz0], [rx1, rz0], [rx1, rz1], [rx0, rz1]], heightAt, {
      closed: true, color: 0xd8d0c0, postColor: PALETTE.woodLight, height: 0.75, spacing: 1.25, gaps: [nearestEdgePoint(edges, rampBottom, rampTop)],
    });
    mergeStatic(fence);
    group.add(fence);
    const cx = (rx0 + rx1) / 2;
    const cz = (rz0 + rz1) / 2;
    const dirt = new THREE.Mesh(new THREE.PlaneGeometry(rx1 - rx0 - 0.4, rz1 - rz0 - 0.4, 6, 6), mat(0xc7a26e, { polygonOffset: true, polygonOffsetFactor: -1, polygonOffsetUnits: -1 }, { snow: 0.9 }));
    dirt.rotation.x = -Math.PI / 2;
    dirt.position.set(cx, heightAt(cx, cz) + 0.03, cz);
    dirt.receiveShadow = true;
    group.add(dirt);
    // plamy brudu (pokazujemy ich tyle, ile wynosi zabrudzenie)
    const mess = [];
    for (let i = 0; i < 14; i++) {
      const x = rx0 + 0.6 + ((i * 7.31) % 1) * (rx1 - rx0 - 1.2);
      const z = rz0 + 0.6 + ((i * 3.77) % 1) * (rz1 - rz0 - 1.2);
      const blob = new THREE.Mesh(new THREE.CircleGeometry(0.25 + (i % 3) * 0.12, 7), matPlain(0x7a5a3a, { polygonOffset: true, polygonOffsetFactor: -2, polygonOffsetUnits: -2 }));
      blob.rotation.x = -Math.PI / 2;
      blob.position.set(x, heightAt(x, z) + 0.045, z);
      blob.visible = false;
      group.add(blob);
      mess.push(blob);
    }
    const local = (lx, lz) => {
      const [wx, wz] = rotatePoint(lx, lz, coop.rot);
      return [coop.x + wx, coop.z + wz];
    };
    const [L0, , L2, L3] = levelDef.run;
    const [fx, fz] = local(L0 + 2.2, L3 - 2.6);
    const feeder = mergeStatic(createModel('feeder'));
    feeder.position.set(fx, heightAt(fx, fz), fz);
    feeder.rotation.y = object.rotation.y;
    feeder.userData.pick = { type: 'coop', id: coop.id, farmId: farm.id, part: 'feeder' };
    group.add(feeder);
    const water = new THREE.Group();
    const bowl = new THREE.Mesh(new THREE.CylinderGeometry(0.35, 0.3, 0.18, 8), mat(0x8a8f96));
    bowl.position.y = 0.09;
    const wtr = new THREE.Mesh(new THREE.CircleGeometry(0.3, 8), new THREE.MeshLambertMaterial({ color: PALETTE.water }));
    wtr.rotation.x = -Math.PI / 2;
    wtr.position.y = 0.17;
    water.add(bowl, wtr);
    const [wx, wz] = local(L2 - 1.4, L3 - 1.6);
    water.position.set(wx, heightAt(wx, wz), wz);
    water.userData.pick = { type: 'coop', id: coop.id, farmId: farm.id, part: 'water' };
    group.add(water);
    this.scene.add(group);

    const nest = object.userData.nest;
    const eggs = object.userData.eggSlots.map((slotPos, i) => {
      const egg = new THREE.Mesh(this.eggGeo, matPlain(i % 3 === 1 ? PALETTE.eggWhite : PALETTE.egg));
      egg.position.copy(slotPos);
      egg.rotation.set(0.3 * (i % 2), i, 0.2);
      egg.castShadow = true;
      egg.visible = false;
      egg.userData.pop = 1;
      nest.add(egg);
      return egg;
    });
    const sprites = [];
    const mk = (kind) => {
      const s = makeBadgeSprite();
      if (kind !== 'eggs') s.userData.draw(kind);
      s.visible = false;
      this.scene.add(s);
      sprites.push(s);
      return s;
    };
    // kierunek „od kurnika” przy rampie – do kolejki kur
    const out = rampBottom.clone().sub(rampTop).setY(0).normalize();
    return {
      coopId: coop.id, farmId: farm.id, isPlayer, group, object, feeder, nest, eggs, run, mess, waterMesh: wtr,
      badges: { eggs: mk('eggs'), feed: mk('feed'), sick: mk('sick'), water: mk('water'), dirt: mk('dirt') }, sprites,
      frost: object.userData.frost ?? null,
      shownEggs: -1, badgeCount: -1,
      nestSeats: object.userData.nestSeats,
      rampBottom, rampTop, queueDir: { x: out.x, z: out.z },
      feederPos: feeder.position.clone(), waterPos: water.position.clone(),
      top: object.position.clone().setY(object.position.y + object.userData.size.h + 0.9),
    };
  }

  nestSeat(coopId, index) {
    const r = this.coops.get(coopId);
    if (!r) return null;
    return localToWorld(r.nest, r.nestSeats[index % r.nestSeats.length]);
  }

  // ---------- stawianie nowego kurnika ----------
  /** Włącza podgląd (kurnik albo budynek etapu 4 – kind): duch podąża za kursorem, R obraca, kolor mówi, czy wolno tu stawiać. */
  startPlacement(kind = 'coop') {
    this.stopPlacement();
    const ghost = createModel(kind, { level: 1 });
    const okMat = new THREE.MeshBasicMaterial({ color: 0x9fe08a, transparent: true, opacity: 0.5, depthWrite: false });
    ghost.traverse((o) => {
      if (o.isMesh) {
        o.material = okMat;
        o.castShadow = false;
      }
    });
    const fp = this.data.buildings[kind].levels[0].footprint;
    const outline = new THREE.Mesh(new THREE.PlaneGeometry(fp[2] - fp[0], fp[3] - fp[1]), okMat);
    outline.rotation.x = -Math.PI / 2;
    outline.position.set((fp[0] + fp[2]) / 2, 0.08, (fp[1] + fp[3]) / 2);
    ghost.add(outline);
    ghost.visible = false;
    this.scene.add(ghost);
    this.ghost = { object: ghost, mat: okMat, rot: 0, pos: null, valid: false, plotId: null, reason: '', kind };
    return this.ghost;
  }

  stopPlacement() {
    if (this.ghost) removeAndDispose(this.scene, this.ghost.object);
    this.ghost = null;
  }

  rotateGhost() {
    if (this.ghost) this.ghost.rot = (this.ghost.rot + 1) % 4;
  }

  /** Aktualizacja ducha dla punktu na ziemi (siatka co 1 m). */
  updateGhost(point, state, farm) {
    const g = this.ghost;
    if (!g) return;
    if (!point) {
      g.object.visible = false;
      return;
    }
    const grid = this.data.balance.land.grid;
    const x = Math.round(point.x / grid) * grid;
    const z = Math.round(point.z / grid) * grid;
    const plotId = farmPlots(state, farm).find((p) => {
      const r = plotDef(this.data, p).rect;
      return x >= r[0] && x <= r[2] && z >= r[1] && z <= r[3];
    }) ?? null;
    const check = plotId ? canPlace(state, this.data, farm, { plotId, x, z, rot: g.rot, level: 1, kind: g.kind }) : { ok: false, reason: 'notYourPlot' };
    g.pos = { x, z };
    g.plotId = plotId;
    g.valid = check.ok;
    g.reason = check.reason ?? '';
    g.object.visible = true;
    g.object.position.set(x, heightAt(x, z) + 0.05, z);
    g.object.rotation.y = (g.rot * Math.PI) / 2;
    g.mat.color.setHex(check.ok ? 0x9fe08a : 0xe87a6a);
  }

  update(dt, state, data, { daytime, cameraDistance }) {
    this.time += dt;
    const k = Math.min(1.6, Math.max(0.35, cameraDistance * 0.035));
    const now = state.time.minute;
    for (const farm of state.farms) {
      for (const coop of farm.coops) {
        const r = this.coops.get(coop.id);
        if (!r) continue;
        const n = coop.nest.length;
        if (n !== r.shownEggs) {
          r.eggs.forEach((egg, i) => {
            const show = i < n;
            if (show && !egg.visible && r.shownEggs >= 0) egg.userData.pop = 0;
            egg.visible = show;
          });
          r.shownEggs = n;
        }
        for (const egg of r.eggs) {
          if (egg.userData.pop < 1) {
            egg.userData.pop = Math.min(1, egg.userData.pop + dt * 2);
            const t = egg.userData.pop;
            egg.scale.setScalar(1 + Math.sin(t * Math.PI) * 0.6 - (1 - t) * 0.5);
          }
        }
        const fill = r.feeder.userData.fill;
        fill.visible = coop.feeder > 0;
        fill.scale.y = Math.max(0.08, Math.min(1, coop.feeder / feederCapacity(data, farm, coop)));
        // woda i brud
        r.waterMesh.visible = coop.water > 0.02;
        r.waterMesh.position.y = 0.06 + 0.11 * coop.water;
        const blobs = Math.round(coop.dirt * r.mess.length);
        r.mess.forEach((b, i) => (b.visible = i < blobs));
        // plakietki: jajka, karmnik, woda, brud – u gracza; choroba – u wszystkich (mróz widać na dachu)
        const bob = Math.sin(this.time * 2.5) * 0.12;
        const show = [];
        if (r.isPlayer && n > 0) {
          if (n !== r.badgeCount) {
            r.badges.eggs.userData.draw('eggs', n);
            r.badgeCount = n;
          }
          show.push(r.badges.eggs);
        }
        if (r.isPlayer && coop.water <= 0.05 && farm.animals.some((a) => a.coopId === coop.id)) show.push(r.badges.water);
        if (r.isPlayer && coop.dirt >= data.balance.coopCare.dirtyThreshold) show.push(r.badges.dirt);
        if (isCoopSick(coop, now)) show.push(r.badges.sick);
        // mróz – zamiast plakietki szron i sople na dachu kurnika
        if (r.frost) r.frost.visible = coop.frostUntil > now;
        for (const s of r.sprites) if (s !== r.badges.feed) s.visible = show.includes(s);
        show.forEach((s, i) => {
          s.scale.set(1.6 * k, 0.8 * k, 1);
          s.position.copy(r.top).add(new THREE.Vector3((i - (show.length - 1) / 2) * 1.7 * k, bob, 0));
        });
        r.badges.feed.visible = r.isPlayer && coop.feeder < 0.5 && daytime && farm.animals.some((a) => a.coopId === coop.id);
        r.badges.feed.scale.set(1.2 * k, 0.6 * k, 1);
        r.badges.feed.position.copy(r.feederPos).add(new THREE.Vector3(0, 1.3 + bob, 0));
      }
    }
  }
}

/** Punkt przerwy w płocie wybiegu: rzut dołu rampy na najbliższą krawędź. */
function nearestEdgePoint(edges, _bottom, top) {
  let best = null;
  for (const [x0, z0, x1, z1] of edges) {
    const dx = x1 - x0;
    const dz = z1 - z0;
    const len2 = dx * dx + dz * dz || 1;
    const t = Math.max(0, Math.min(1, ((top.x - x0) * dx + (top.z - z0) * dz) / len2));
    const px = x0 + dx * t;
    const pz = z0 + dz * t;
    const d = Math.hypot(px - top.x, pz - top.z);
    if (!best || d < best.d) best = { x: px, z: pz, d };
  }
  return { x: best.x, z: best.z, width: 1.8 };
}
