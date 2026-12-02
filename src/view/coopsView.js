// Kurniki wszystkich gospodarstw: model wg poziomu, wybieg, karmnik, poidło, jajka w gnieździe,
// plakietki (jajka, pusty karmnik, choroba, mróz) i podgląd budowy nowego kurnika.
import * as THREE from 'three';
import { createModel } from './models/registry.js';
import { makeFence, makeInsulation } from './models/buildings.js';
import { heightAt } from './terrain.js';
import { mergeStatic } from './merge.js';
import { mat, matPlain } from './materials.js';
import { PALETTE } from './palette.js';
import { PLOTS } from './layout.js';
import { makeBadgeSprite } from './sprites.js';
import { feederCapacity, isCoopSick } from '../sim/index.js';

function localToWorld(obj, v) {
  obj.updateMatrixWorld(true);
  return v.clone().applyMatrix4(obj.matrixWorld);
}

export class CoopsView {
  constructor(scene, data, effects) {
    this.scene = scene;
    this.data = data;
    this.effects = effects;
    this.coops = new Map(); // coopId → ref
    this.ghosts = [];
    this.eggGeo = new THREE.SphereGeometry(0.07, 8, 6);
    this.eggGeo.scale(1, 1.3, 1);
    this.time = 0;
  }

  get pickables() {
    const out = [];
    for (const r of this.coops.values()) out.push(r.object, r.feeder);
    return [...out, ...this.ghosts];
  }

  get(coopId) {
    return this.coops.get(coopId) ?? null;
  }

  clear() {
    for (const r of this.coops.values()) this.scene.remove(r.group, ...r.sprites);
    this.coops.clear();
  }

  /** Buduje lub przebudowuje kurniki tak, by pasowały do stanu gry. */
  sync(state, playerFarmId) {
    const seen = new Set();
    for (const farm of state.farms) {
      for (const coop of farm.coops) {
        seen.add(coop.id);
        const r = this.coops.get(coop.id);
        const key = `${coop.level}|${coop.insulated}|${coop.slotId}`;
        if (r && r.key === key) continue;
        if (r) this.scene.remove(r.group, ...r.sprites);
        const fresh = this.build(farm, coop, farm.id === playerFarmId);
        fresh.key = key;
        if (r) this.effects?.sparkle(fresh.object.position.clone().setY(fresh.object.position.y + 2.5), 24);
        this.coops.set(coop.id, fresh);
      }
    }
    for (const [id, r] of this.coops) {
      if (!seen.has(id)) {
        this.scene.remove(r.group, ...r.sprites);
        this.coops.delete(id);
      }
    }
  }

  build(farm, coop, isPlayer) {
    const levelDef = this.data.buildings.coop.levels[coop.level - 1];
    const slot = PLOTS[farm.plotId].slots.find((s) => s.id === coop.slotId) ?? PLOTS[farm.plotId].slots[0];
    const group = new THREE.Group();
    group.name = `coop-${coop.id}`;
    const object = createModel('coop', { level: coop.level, color: farm.color });
    object.position.set(slot.x, heightAt(slot.x, slot.z), slot.z);
    if (coop.insulated) object.add(makeInsulation(object.userData.size));
    mergeStatic(object);
    object.userData.pick = { type: 'coop', id: coop.id, farmId: farm.id };
    group.add(object);
    const [dx0, dz0, dx1, dz1] = levelDef.run;
    const run = { minX: slot.x + dx0, maxX: slot.x + dx1, minZ: slot.z + dz0, maxZ: slot.z + dz1 };
    const rampBottom = localToWorld(object, object.userData.rampBottom);
    const fence = makeFence([[run.minX, run.minZ], [run.maxX, run.minZ], [run.maxX, run.maxZ], [run.minX, run.maxZ]], heightAt, {
      closed: true, color: 0xd8d0c0, postColor: PALETTE.woodLight, height: 0.75, spacing: 1.25, gaps: [{ x: rampBottom.x, z: run.minZ, width: 1.6 }],
    });
    mergeStatic(fence);
    group.add(fence);
    const dirt = new THREE.Mesh(
      new THREE.PlaneGeometry(run.maxX - run.minX - 0.4, run.maxZ - run.minZ - 0.4, 6, 6),
      mat(0xc7a26e, { polygonOffset: true, polygonOffsetFactor: -1, polygonOffsetUnits: -1 }, { snow: 0.9 }),
    );
    dirt.rotation.x = -Math.PI / 2;
    dirt.position.set((run.minX + run.maxX) / 2, heightAt((run.minX + run.maxX) / 2, (run.minZ + run.maxZ) / 2) + 0.03, (run.minZ + run.maxZ) / 2);
    dirt.receiveShadow = true;
    group.add(dirt);
    const fx = run.minX + 2.2;
    const fz = run.maxZ - 2.6;
    const feeder = mergeStatic(createModel('feeder'));
    feeder.position.set(fx, heightAt(fx, fz), fz);
    feeder.userData.pick = { type: 'coop', id: coop.id, farmId: farm.id, part: 'feeder' };
    group.add(feeder);
    const water = new THREE.Group();
    const bowl = new THREE.Mesh(new THREE.CylinderGeometry(0.35, 0.3, 0.18, 8), mat(0x8a8f96));
    bowl.position.y = 0.09;
    const wtr = new THREE.Mesh(new THREE.CircleGeometry(0.3, 8), matPlain(PALETTE.water));
    wtr.rotation.x = -Math.PI / 2;
    wtr.position.y = 0.17;
    water.add(bowl, wtr);
    const wx = run.maxX - 1.4;
    const wz = run.maxZ - 1.6;
    water.position.set(wx, heightAt(wx, wz), wz);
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
    return {
      coopId: coop.id, farmId: farm.id, isPlayer, group, object, feeder, nest, eggs, run,
      eggBadge: mk('eggs'), feedBadge: mk('feed'), sickBadge: mk('sick'), frostBadge: mk('frost'), sprites,
      shownEggs: -1, badgeCount: -1,
      nestSeats: object.userData.nestSeats,
      rampBottom, rampTop: localToWorld(object, object.userData.rampTop),
      feederPos: feeder.position.clone(), waterPos: water.position.clone(),
      top: object.position.clone().setY(object.position.y + object.userData.size.h + 0.9),
    };
  }

  /** Miejsce w gnieździe (świat) dla n-tej siedzącej kury. */
  nestSeat(coopId, index) {
    const r = this.coops.get(coopId);
    if (!r) return null;
    const seat = r.nestSeats[index % r.nestSeats.length];
    return localToWorld(r.nest, seat);
  }

  /** Podgląd budowy: półprzezroczyste kurniki na wolnych miejscach działki. */
  showBuildGhosts(farm) {
    this.hideBuildGhosts();
    for (const slot of PLOTS[farm.plotId].slots) {
      if (farm.coops.some((c) => c.slotId === slot.id)) continue;
      const ghost = createModel('coop', { level: 1 });
      const ghostMat = new THREE.MeshBasicMaterial({ color: 0x9fe08a, transparent: true, opacity: 0.45, depthWrite: false });
      ghost.traverse((o) => {
        if (o.isMesh) {
          o.material = ghostMat;
          o.castShadow = false;
        }
      });
      ghost.position.set(slot.x, heightAt(slot.x, slot.z), slot.z);
      const L = this.data.buildings.coop.levels[0].run;
      const outline = new THREE.Mesh(new THREE.PlaneGeometry(L[2] - L[0], L[3] - L[1]), new THREE.MeshBasicMaterial({ color: 0x9fe08a, transparent: true, opacity: 0.3, depthWrite: false }));
      outline.rotation.x = -Math.PI / 2;
      outline.position.set((L[0] + L[2]) / 2, 0.1, (L[1] + L[3]) / 2);
      ghost.add(outline);
      ghost.userData.pick = { type: 'buildSlot', slotId: slot.id, farmId: farm.id };
      this.scene.add(ghost);
      this.ghosts.push(ghost);
    }
    return this.ghosts.length;
  }

  hideBuildGhosts() {
    for (const g of this.ghosts) this.scene.remove(g);
    this.ghosts = [];
  }

  highlightGhost(slotId) {
    for (const g of this.ghosts) {
      const on = g.userData.pick.slotId === slotId;
      g.traverse((o) => o.isMesh && (o.material.opacity = on ? 0.7 : 0.4));
      g.scale.setScalar(on ? 1.04 : 1);
    }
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
        const cap = feederCapacity(data, farm, coop);
        fill.visible = coop.feeder > 0;
        fill.scale.y = Math.max(0.08, Math.min(1, coop.feeder / cap));
        // plakietki: jajka i karmnik tylko u gracza; choroba i mróz u wszystkich
        const bob = Math.sin(this.time * 2.5) * 0.12;
        const badges = [];
        if (r.isPlayer && n > 0) {
          if (n !== r.badgeCount) {
            r.eggBadge.userData.draw('eggs', n);
            r.badgeCount = n;
          }
          badges.push(r.eggBadge);
        }
        if (isCoopSick(coop, now)) badges.push(r.sickBadge);
        if (coop.frostUntil > now) badges.push(r.frostBadge);
        for (const s of r.sprites) if (s !== r.feedBadge) s.visible = badges.includes(s);
        badges.forEach((s, i) => {
          s.scale.set(1.6 * k, 0.8 * k, 1);
          s.position.copy(r.top).add(new THREE.Vector3((i - (badges.length - 1) / 2) * 1.7 * k, bob, 0));
        });
        r.feedBadge.visible = r.isPlayer && coop.feeder < 0.5 && daytime && farm.animals.some((a) => a.coopId === coop.id);
        r.feedBadge.scale.set(1.2 * k, 0.6 * k, 1);
        r.feedBadge.position.copy(r.feederPos).add(new THREE.Vector3(0, 1.3 + bob, 0));
      }
    }
    if (this.ghosts.length) for (const g of this.ghosts) g.position.y = heightAt(g.position.x, g.position.z) + Math.sin(this.time * 3) * 0.05;
  }
}
