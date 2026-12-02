// Mieszkańcy wsi spacerujący po drodze. W dzień chodzą, przystają, a wieczorem
// wracają do domów (znikają w drzwiach) i rano znów wychodzą.
import * as THREE from 'three';
import { createModel } from './models/registry.js';
import { getRoadPath, heightAt } from './terrain.js';
import { fx, damp, angleDamp } from './rand.js';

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

  nearestRoadIndex(p) {
    let best = 0;
    let bd = Infinity;
    this.road.forEach((r, i) => {
      const d = (r.x - p.x) ** 2 + (r.z - p.z) ** 2;
      if (d < bd) {
        bd = d;
        best = i;
      }
    });
    return best;
  }

  /** Trasa wzdłuż drogi z punktu `from` do indeksu `toIdx`. Idą prawą/lewą stroną drogi. */
  roadPath(from, toIdx) {
    const a = this.nearestRoadIndex(from);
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

  update(dt, hour) {
    const awake = hour >= this.leaveAt && hour < this.returnAt;
    if (this.state === 'home') {
      if (awake) {
        this.model.visible = true;
        this.pos.copy(this.home);
        this.wander();
      }
      return;
    }
    if (!awake && this.state !== 'goingHome') {
      this.state = 'goingHome';
      this.path = [...this.roadPath(this.pos, this.nearestRoadIndex(this.home)), this.home.clone()];
    }

    let moving = false;
    if ((this.state === 'walk' || this.state === 'goingHome') && this.path.length) {
      const t = this.path[0];
      const dx = t.x - this.pos.x;
      const dz = t.z - this.pos.z;
      const d = Math.hypot(dx, dz);
      const step = this.speed * dt;
      if (d <= step) {
        this.pos.copy(t);
        this.path.shift();
      } else {
        this.pos.x += (dx / d) * step;
        this.pos.z += (dz / d) * step;
        this.pos.y = heightAt(this.pos.x, this.pos.z);
        this.heading = angleDamp(this.heading, Math.atan2(dx, dz), 8, dt);
        moving = true;
      }
      if (!this.path.length) {
        if (this.state === 'goingHome') {
          this.state = 'home';
          this.model.visible = false;
          return;
        }
        this.state = 'pause';
        this.timer = fx.range(1.5, 6);
      }
    } else if (this.state === 'pause') {
      this.timer -= dt;
      if (this.timer <= 0) this.wander();
    }

    const p = this.parts;
    this.phase += dt * (moving ? 7.5 * this.speed : 0);
    const s = moving ? Math.sin(this.phase) * 0.5 : 0;
    p.legL.rotation.x = damp(p.legL.rotation.x, s, 15, dt);
    p.legR.rotation.x = damp(p.legR.rotation.x, -s, 15, dt);
    p.armL.rotation.x = damp(p.armL.rotation.x, -s * 0.8, 15, dt);
    p.armR.rotation.x = damp(p.armR.rotation.x, s * 0.8, 15, dt);
    // kołysanie przy chodzie i „oddech” przy postoju
    p.body.position.y = moving ? Math.abs(Math.cos(this.phase)) * 0.05 : 0;
    p.body.rotation.z = moving ? Math.sin(this.phase) * 0.05 : Math.sin(performance.now() * 0.0015 + this.phase) * 0.015;
    p.head.rotation.y = moving ? 0 : Math.sin(performance.now() * 0.0007 + this.phase) * 0.5;
    this.model.position.copy(this.pos);
    this.model.rotation.y = this.heading;
  }

  wander() {
    const target = Math.floor(fx.range(4, this.road.length - 4));
    this.path = this.roadPath(this.pos, target);
    this.state = 'walk';
  }
}

export class VillagersView {
  constructor(scene, houseDoors, count = 7) {
    const road = getRoadPath(0).filter((p) => Math.abs(p.x) < 52);
    this.villagers = [];
    for (let i = 0; i < count; i++) {
      const home = houseDoors[i % houseDoors.length].clone();
      home.y = heightAt(home.x, home.z);
      this.villagers.push(new Villager(i, home, road, scene));
    }
  }

  get pickables() {
    return this.villagers.filter((v) => v.model.visible).map((v) => v.model);
  }

  update(dt, hour) {
    for (const v of this.villagers) v.update(dt, hour);
  }
}
