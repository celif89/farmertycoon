// Ludzie we wsi: mieszkańcy spacerujący po drodze (w dni targowe – na targ),
// gospodarze Heniek i Grażyna z koszykami na targ oraz pani Krysia przed sklepem.
import * as THREE from 'three';
import { createModel } from './models/registry.js';
import { getRoadPath, heightAt } from './terrain.js';
import { fx, damp, angleDamp } from './rand.js';
import { PLOTS, MARKET, ROAD_BRANCHES } from './layout.js';
import { removeAndDispose } from './dispose.js';
import { makeIconSprite } from './sprites.js';

function nearestIndex(path, p) {
  let best = 0;
  let bd = Infinity;
  path.forEach((r, i) => {
    const d = (r.x - p.x) ** 2 + (r.z - p.z) ** 2;
    if (d < bd) {
      bd = d;
      best = i;
    }
  });
  return best;
}

/** Wspólna animacja chodu ludzika. */
function animateWalker(w, dt, moveDt, moving) {
  const p = w.parts;
  w.phase += moveDt * (moving ? 7.5 * w.speed : 0);
  const s = moving ? Math.sin(w.phase) * 0.5 : 0;
  p.legL.rotation.x = damp(p.legL.rotation.x, s, 15, dt);
  p.legR.rotation.x = damp(p.legR.rotation.x, -s, 15, dt);
  p.armL.rotation.x = damp(p.armL.rotation.x, -s * 0.8, 15, dt);
  p.armR.rotation.x = damp(p.armR.rotation.x, w.basket ? 0.15 : s * 0.8, 15, dt);
  p.body.position.y = moving ? Math.abs(Math.cos(w.phase)) * 0.05 : 0;
  const now = performance.now();
  p.body.rotation.z = moving ? Math.sin(w.phase) * 0.05 : Math.sin(now * 0.0015 + w.phase) * 0.015;
  p.head.rotation.y = moving ? 0 : Math.sin(now * 0.0007 + w.phase) * 0.5;
}

/** Ruch po liście punktów. Zwraca true, gdy się porusza. */
function stepAlong(w, moveDt, dt) {
  if (!w.path.length || moveDt <= 0) return false;
  const t = w.path[0];
  const dx = t.x - w.pos.x;
  const dz = t.z - w.pos.z;
  const d = Math.hypot(dx, dz);
  const step = w.speed * moveDt;
  if (d <= step) {
    w.pos.copy(t);
    w.path.shift();
    return w.path.length > 0;
  }
  w.pos.x += (dx / d) * step;
  w.pos.z += (dz / d) * step;
  w.pos.y = heightAt(w.pos.x, w.pos.z);
  w.heading = angleDamp(w.heading, Math.atan2(dx, dz), 8, dt);
  return true;
}

class Villager {
  constructor(seed, home, road, scene) {
    this.model = createModel('villager', { seed });
    this.model.userData.pick = { type: 'villager', seed };
    this.parts = this.model.userData.parts;
    this.home = home;
    this.road = road;
    this.pos = home.clone();
    this.heading = 0;
    this.path = [];
    this.state = 'home';
    this.timer = 0;
    this.phase = fx() * 10;
    this.speed = fx.range(1.0, 1.4);
    this.leaveAt = fx.range(6.2, 8.5);
    this.returnAt = fx.range(19.5, 21.5);
    this.model.visible = false;
    scene.add(this.model);
  }

  roadPath(from, toIdx) {
    const a = nearestIndex(this.road, from);
    const pts = [];
    const dir = toIdx > a ? 1 : -1;
    const side = (this.sideOffset ??= fx.range(0.5, 1.1) * (fx() < 0.5 ? -1 : 1));
    for (let i = a; i !== toIdx; i += dir * 3) {
      if ((dir > 0 && i > toIdx) || (dir < 0 && i < toIdx)) break;
      const p = this.road[i];
      const n = this.road[Math.min(this.road.length - 1, i + 1)];
      const m = this.road[Math.max(0, i - 1)];
      const tx = n.x - m.x;
      const tz = n.z - m.z;
      const len = Math.hypot(tx, tz) || 1;
      const x = p.x + (-tz / len) * side;
      const z = p.z + (tx / len) * side;
      pts.push(new THREE.Vector3(x, heightAt(x, z), z));
    }
    pts.push(this.road[toIdx].clone());
    return pts;
  }

  update(dt, moveDt, ctx) {
    const { hour } = ctx;
    const awake = hour >= this.leaveAt && hour < this.returnAt;
    if (this.state === 'home') {
      if (awake) {
        this.model.visible = true;
        this.pos.copy(this.home);
        this.wander(ctx);
      }
      return;
    }
    if (!awake && this.state !== 'goingHome') {
      this.state = 'goingHome';
      this.path = [...this.roadPath(this.pos, nearestIndex(this.road, this.home)), this.home.clone()];
    }
    let moving = false;
    if (this.state === 'walk' || this.state === 'goingHome' || this.state === 'toMarket') {
      moving = stepAlong(this, moveDt, dt);
      if (!this.path.length) {
        if (this.state === 'goingHome') {
          this.state = 'home';
          this.model.visible = false;
          return;
        }
        this.state = 'pause';
        this.timer = this.atMarket ? fx.range(8, 20) : fx.range(1.5, 6);
        if (this.atMarket) this.heading = Math.PI; // twarzą do straganów
      }
    } else if (this.state === 'pause') {
      this.timer -= moveDt;
      if (this.timer <= 0) this.wander(ctx);
    }
    animateWalker(this, dt, moveDt, moving);
    this.model.position.copy(this.pos);
    this.model.rotation.y = this.heading;
  }

  wander(ctx) {
    this.atMarket = false;
    if (ctx.marketOpen && fx() < 0.6) {
      // dzień targowy: idziemy pooglądać stragany
      const idx = nearestIndex(this.road, ctx.marketEntry);
      const spot = ctx.marketTarget();
      this.path = [...this.roadPath(this.pos, idx), ctx.marketEntry.clone(), spot];
      this.state = 'toMarket';
      this.atMarket = true;
      return;
    }
    const target = Math.floor(fx.range(4, this.road.length - 4));
    this.path = this.roadPath(this.pos, target);
    this.state = 'walk';
  }
}

/** Gospodarz komputerowy: w dzień targowy niesie koszyk jajek na swój stragan. */
class Farmer {
  constructor(farm, door, route, stallSpot, scene) {
    this.farmId = farm.id;
    this.basket = true;
    this.model = createModel('villager', { seed: farm.plotId === 'plot2' ? 1 : 2, woman: farm.plotId === 'plot3', basket: true, coatColor: farm.color });
    this.model.userData.pick = { type: 'farmer', farmId: farm.id };
    this.parts = this.model.userData.parts;
    this.door = door;
    this.route = route; // drzwi → ... → plac targowy
    this.stall = stallSpot;
    this.pos = door.clone();
    this.heading = 0;
    this.path = [];
    this.state = 'home';
    this.phase = fx() * 10;
    this.speed = 1.25;
    this.model.visible = false;
    scene.add(this.model);
  }

  update(dt, moveDt, { marketOpen, stallHasEggs, hour }) {
    const wantMarket = marketOpen && stallHasEggs(this.farmId);
    if (this.state === 'home') {
      if (wantMarket) {
        this.model.visible = true;
        this.pos.copy(this.door);
        this.path = [...this.route.map((p) => p.clone()), this.stall.clone()];
        this.state = 'toMarket';
      } else if (hour > 7 && hour < 18 && !this.model.visible && fx() < dt * 0.02) {
        // krótki spacer po podwórku
        this.model.visible = true;
        this.pos.copy(this.door);
        const a = this.route[1] ?? this.door;
        this.path = [a.clone().lerp(this.door, 0.5), this.door.clone()];
        this.state = 'stroll';
      }
    }
    if (this.state === 'atMarket' && !wantMarket) {
      this.path = [...this.route.map((p) => p.clone())].reverse();
      this.state = 'goingHome';
    }
    const moving = stepAlong(this, moveDt, dt);
    if (!this.path.length) {
      if (this.state === 'toMarket') {
        this.state = 'atMarket';
        this.heading = 0;
      } else if (this.state === 'goingHome' || this.state === 'stroll') {
        this.state = 'home';
        this.model.visible = false;
      }
    }
    animateWalker(this, dt, moveDt, moving);
    this.model.position.copy(this.pos);
    this.model.rotation.y = this.heading;
  }
}

/**
 * Pomocnik ze wsi (etap 5.1): w godzinach pracy chodzi po swoim rewirze – do miejsc, gdzie przed chwilą coś zrobił
 * (symulacja zapisuje to w h.doing) – a nad głową ma ikonkę zadania. Bez zadań albo bez rewiru zostaje w domu.
 */
const HELPER_COATS = ['#6a9a4a', '#5b88b5', '#d9a441', '#8a6bb0'];

class HelperActor {
  constructor(scene, name = '', index = 0) {
    this.model = createModel('villager', { seed: 3 + index * 5, woman: /a$/.test(name), coatColor: HELPER_COATS[index % HELPER_COATS.length] });
    this.model.userData.pick = { type: 'helper', name };
    this.parts = this.model.userData.parts;
    this.icon = makeIconSprite();
    this.icon.position.set(0, 2.5, 0);
    this.icon.visible = false;
    this.model.add(this.icon);
    this.pos = new THREE.Vector3();
    this.heading = 0;
    this.path = [];
    this.phase = 0;
    this.speed = 1.2;
    this.timer = 0;
    this.spotsKey = '';
    this.model.visible = false;
    scene.add(this.model);
  }

  update(dt, moveDt, { helper, door, spots }) {
    const working = helper && !helper.absentToday && helper.working && door;
    if (!working) {
      this.model.visible = false;
      return;
    }
    if (!this.model.visible) {
      this.model.visible = true;
      this.pos.copy(door);
      this.path = [];
    }
    this.icon.userData.set(helper.icon);
    // nowe miejsce pracy → idzie od razu, nie czeka na koniec krzątania
    const key = spots.map((p) => `${p.x.toFixed(1)},${p.z.toFixed(1)}`).join('|');
    if (key !== this.spotsKey) {
      this.spotsKey = key;
      this.timer = 0;
      this.path = [];
    }
    this.timer -= moveDt;
    if (!this.path.length && this.timer <= 0 && spots.length) {
      const t = spots[Math.floor(fx() * spots.length)];
      this.path = [t.clone().add(new THREE.Vector3(fx.range(-1, 1), 0, fx.range(0.5, 1.5)))];
      this.timer = fx.range(3, 8);
    }
    const moving = stepAlong(this, moveDt, dt);
    animateWalker(this, dt, moveDt, moving);
    if (!moving && this.path.length === 0) this.parts.armR.rotation.x = Math.sin(performance.now() * 0.008) * 0.6; // praca widłami
    this.model.position.copy(this.pos);
    this.model.rotation.y = this.heading;
  }
}

export class VillagersView {
  constructor(scene, world, farms, count = 7) {
    const road = getRoadPath(0).filter((p) => Math.abs(p.x) < 52);
    this.road = road;
    this.villagers = [];
    for (let i = 0; i < count; i++) {
      const home = world.houseDoors[i % world.houseDoors.length].clone();
      home.y = heightAt(home.x, home.z);
      this.villagers.push(new Villager(i, home, road, scene));
    }
    const [mx0, mz0, mx1, mz1] = MARKET.rect;
    this.marketEntry = new THREE.Vector3((mx0 + mx1) / 2, 0, mz1 + 0.5);
    this.marketEntry.y = heightAt(this.marketEntry.x, this.marketEntry.z);
    this.marketRect = MARKET.rect;
    // gospodarze z koszykami (tylko boty – gracz „jest” kamerą)
    this.farmers = [];
    farms.forEach((farm) => {
      if (farm.ownerType !== 'ai') return;
      const plot = PLOTS[farm.plotId];
      const door = world.farmDoors[farm.id].clone();
      const gate = new THREE.Vector3(plot.gate.x, heightAt(plot.gate.x, plot.gate.z), plot.gate.z);
      const branchIdx = farm.plotId === 'plot2' ? 1 : 2;
      const branch = [...ROAD_BRANCHES[branchIdx]].reverse().map(([x, z]) => new THREE.Vector3(x, heightAt(x, z), z));
      const joint = branch.at(-1);
      const a = nearestIndex(road, joint);
      const b = nearestIndex(road, this.marketEntry);
      const along = [];
      for (let k = a; k !== b; k += a < b ? 1 : -1) if (k % 3 === 0) along.push(road[k].clone());
      const route = [door, gate, ...branch, ...along, this.marketEntry.clone()];
      const stall = world.stalls[farm.id].standAt.clone();
      stall.z -= 0.2;
      this.farmers.push(new Farmer(farm, door, route, stall, scene));
    });
    // pani Krysia przed sklepem
    this.krysia = createModel('villager', { seed: 4, woman: true, coatColor: '#c9573f' });
    this.krysia.userData.pick = { type: 'krysia' };
    const d = world.shopDoor;
    this.krysia.position.set(d.x + 1.3, heightAt(d.x + 1.3, d.z), d.z + 0.2);
    scene.add(this.krysia);
    this.scene = scene;
    this.helpers = new Map(); // imię → HelperActor (etap 4: kilku pomocników)
    this.time = 0;
  }

  /** Wieś przychodzi popatrzeć (np. na rzadką kurę). */
  gatherAt(point, seconds = 40) {
    const target = point.clone();
    for (const v of this.villagers) {
      if (v.state === 'home') continue;
      const idx = nearestIndex(this.road, target);
      const spot = target.clone().add(new THREE.Vector3(fx.range(-3, 3), 0, fx.range(-2, 0)));
      spot.y = heightAt(spot.x, spot.z);
      v.path = [...v.roadPath(v.pos, idx), spot];
      v.state = 'toMarket';
      v.atMarket = true;
      v.gatherUntil = performance.now() + seconds * 1000;
    }
  }

  get pickables() {
    return [...this.villagers.filter((v) => v.model.visible).map((v) => v.model), ...this.farmers.filter((f) => f.model.visible).map((f) => f.model), this.krysia, ...[...this.helpers.values()].filter((h) => h.model.visible).map((h) => h.model)];
  }

  krysiaHead() {
    return this.krysia.position.clone().add(new THREE.Vector3(0, 2.1, 0));
  }

  marketSpot() {
    const [mx0, mz0, mx1, mz1] = this.marketRect;
    const x = fx.range(mx0 + 1, mx1 - 1);
    const z = fx.range(mz0 + 4.5, mz1 - 1);
    return new THREE.Vector3(x, heightAt(x, z), z);
  }

  /**
   * @param helpers [{ name, absentToday, working, icon, spots }] – pomocnicy gracza (gameView.helperDuties)
   */
  update(dt, { hour, speed, marketOpen, stallHasEggs, helpers = [], helperDoor }) {
    this.time += dt;
    const moveDt = dt * Math.min(8, speed);
    const ctx = { hour, marketOpen, marketEntry: this.marketEntry, marketTarget: () => this.marketSpot(), stallHasEggs };
    for (const v of this.villagers) v.update(dt, moveDt, ctx);
    for (const f of this.farmers) f.update(dt, moveDt, ctx);
    const names = new Set(helpers.map((h) => h.name));
    for (const [name, actor] of this.helpers) {
      if (!names.has(name)) {
        removeAndDispose(this.scene, actor.model);
        this.helpers.delete(name);
      }
    }
    helpers.forEach((h, i) => {
      if (!this.helpers.has(h.name)) this.helpers.set(h.name, new HelperActor(this.scene, h.name, i));
      this.helpers.get(h.name).update(dt, moveDt, { helper: h, door: helperDoor, spots: h.spots ?? [] });
    });
    // Krysia kiwa się i czasem macha
    const p = this.krysia.userData.parts;
    p.body.rotation.z = Math.sin(this.time * 1.2) * 0.03;
    p.head.rotation.y = Math.sin(this.time * 0.6) * 0.5;
    const wave = Math.max(0, Math.sin(this.time * 0.5)) ** 8;
    p.armR.rotation.z = -wave * 2.4;
    p.armR.rotation.x = -wave * 0.3;
    this.krysia.visible = hour > 5.5 && hour < 21;
  }
}
