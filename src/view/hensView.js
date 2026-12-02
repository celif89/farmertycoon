// Kury na ekranie: chodzą po wybiegu, dziobią, trzepoczą skrzydłami, podchodzą do karmnika,
// wieczorem wracają do kurnika, a rano wychodzą. To tylko „aktorstwo” – o tym, czy kura
// zjadła i zniosła jajko, decyduje symulacja.
import * as THREE from 'three';
import { createModel } from './models/registry.js';
import { heightAt } from './terrain.js';
import { fx, damp, angleDamp } from './rand.js';
import { makeSadSprite } from './sprites.js';

const WALK_SPEED = 0.75;

class HenActor {
  constructor(hen, coop, scene) {
    this.id = hen.id;
    this.coop = coop;
    this.model = createModel('hen', { variant: hen.variant });
    this.model.userData.pick = { type: 'hen', id: hen.id };
    this.parts = this.model.userData.parts;
    this.pos = new THREE.Vector3();
    this.heading = fx() * Math.PI * 2;
    this.state = 'idle';
    this.timer = fx.range(0.5, 2);
    this.path = [];
    this.onArrive = null;
    this.phase = fx() * 10;
    this.peck = 0;
    this.flap = 0;
    this.hop = 0;
    this.lookYaw = 0;
    this.lookGoal = 0;
    this.spawnScale = 1;
    this.personalDelay = fx.range(0, 0.6); // godziny – kury nie chodzą spać wszystkie naraz
    this.sad = makeSadSprite();
    this.sad.position.y = 0.85;
    this.sad.visible = false;
    this.model.add(this.sad);
    scene.add(this.model);
  }

  get run() {
    return this.coop.run;
  }

  randomRunPoint() {
    const r = this.run;
    const m = 0.5;
    const x = fx.range(r.minX + m, r.maxX - m);
    const z = fx.range(r.minZ + m + 0.8, r.maxZ - m);
    return new THREE.Vector3(x, heightAt(x, z), z);
  }

  placeAt(p) {
    this.pos.copy(p);
    this.model.position.copy(p);
  }

  walkTo(points, onArrive, speed = WALK_SPEED) {
    this.path = points.map((p) => p.clone());
    this.onArrive = onArrive;
    this.speed = speed * fx.range(0.85, 1.15);
    this.state = 'walk';
  }

  hide() {
    this.state = 'inside';
    this.model.visible = false;
  }

  goToCoop() {
    const { rampBottom, rampTop } = this.coop;
    const top = rampTop.clone();
    top.userData = { ramp: true };
    this.walkTo([rampBottom, top], () => this.hide(), 0.95);
  }

  leaveCoop() {
    const { rampBottom, rampTop } = this.coop;
    this.model.visible = true;
    this.placeAt(rampTop);
    this.heading = 0;
    const bottom = rampBottom.clone();
    bottom.userData = { ramp: true };
    this.walkTo([bottom, this.randomRunPoint()], () => this.idle());
  }

  goToFeeder() {
    const f = this.coop.feederPos;
    const side = fx() < 0.5 ? -1 : 1;
    const p = new THREE.Vector3(f.x + fx.range(-0.7, 0.7), 0, f.z + side * 0.55);
    p.y = heightAt(p.x, p.z);
    this.walkTo([p], () => {
      this.state = 'eat';
      this.timer = fx.range(4, 8);
      this.heading = side > 0 ? Math.PI : 0;
    });
  }

  idle() {
    this.state = 'idle';
    this.timer = fx.range(0.8, 3.5);
    this.lookGoal = fx.range(-0.8, 0.8);
  }

  startFlap() {
    this.flap = 0.9;
  }

  /** Główna logika zachowania. */
  think(ctx) {
    const { daytime, hour, feederHasFeed, sleepHour } = ctx;
    const bedtime = !daytime || hour >= sleepHour - 0.5 + this.personalDelay * 0.5;
    if (this.state === 'inside') {
      if (daytime && !bedtime && hour >= ctx.wakeHour + this.personalDelay * 0.6) this.leaveCoop();
      return;
    }
    if (bedtime && this.state !== 'toCoop' && !(this.state === 'walk' && this.goingHome)) {
      this.goingHome = true;
      this.goToCoop();
      return;
    }
    if (this.state === 'walk') return;
    if (this.state === 'eat' || this.state === 'peck') {
      if (this.timer <= 0) this.idle();
      return;
    }
    if (this.state === 'idle' && this.timer <= 0) {
      const r = fx();
      if (feederHasFeed && r < 0.12) this.goToFeeder();
      else if (r < 0.55) this.walkTo([this.randomRunPoint()], () => this.idle());
      else if (r < 0.88) {
        this.state = 'peck';
        this.timer = fx.range(1.2, 3);
      } else if (r < 0.95) {
        this.startFlap();
        this.idle();
      } else {
        const w = this.coop.waterPos;
        this.walkTo([new THREE.Vector3(w.x - 0.5, w.y, w.z)], () => {
          this.state = 'peck';
          this.timer = 1.5;
        });
      }
    }
  }

  update(dt, ctx, others) {
    this.timer -= dt;
    this.think(ctx);
    if (this.state === 'inside') return;
    const p = this.parts;
    let moving = false;

    if (this.state === 'walk' && this.path.length) {
      const target = this.path[0];
      const dx = target.x - this.pos.x;
      const dz = target.z - this.pos.z;
      const dist = Math.hypot(dx, dz);
      const step = this.speed * dt;
      const ramp = target.userData?.ramp || this.path.rampLeg;
      if (dist <= step || dist < 0.02) {
        this.pos.x = target.x;
        this.pos.z = target.z;
        this.pos.y = target.y;
        this.path.shift();
        if (!this.path.length) {
          this.goingHome = false;
          const cb = this.onArrive;
          this.onArrive = null;
          this.state = 'idle';
          this.timer = fx.range(0.5, 2);
          cb?.();
        }
      } else {
        const k = step / dist;
        this.pos.x += dx * k;
        this.pos.z += dz * k;
        if (ramp) this.pos.y += (target.y - this.pos.y) * k;
        else this.pos.y = heightAt(this.pos.x, this.pos.z);
        this.heading = angleDamp(this.heading, Math.atan2(dx, dz), 10, dt);
        moving = true;
      }
    }

    // nie wchodzimy sobie na głowy
    if (this.state !== 'walk' || !this.path[0]?.userData?.ramp) {
      for (const o of others) {
        if (o === this || o.state === 'inside') continue;
        const dx = this.pos.x - o.pos.x;
        const dz = this.pos.z - o.pos.z;
        const d = Math.hypot(dx, dz);
        if (d > 0.001 && d < 0.38) {
          const push = (0.38 - d) * 0.5;
          this.pos.x += (dx / d) * push;
          this.pos.z += (dz / d) * push;
        }
      }
    }

    // animacje
    this.phase += dt * (moving ? 16 * (this.speed / WALK_SPEED) : 0);
    const swing = moving ? Math.sin(this.phase) * 0.7 : 0;
    p.legL.rotation.x = damp(p.legL.rotation.x, swing, 20, dt);
    p.legR.rotation.x = damp(p.legR.rotation.x, -swing, 20, dt);
    const bob = moving ? Math.abs(Math.sin(this.phase)) * 0.025 : Math.sin(performance.now() * 0.003 + this.phase) * 0.004;

    const pecking = this.state === 'peck' || this.state === 'eat';
    this.peck = pecking ? this.peck + dt : 0;
    const peckDip = pecking ? Math.max(0, Math.sin(this.peck * 9)) : 0;
    p.body.rotation.x = damp(p.body.rotation.x, pecking ? 0.45 : moving ? 0.08 : 0, 8, dt);
    p.head.rotation.x = pecking ? peckDip * 1.1 : 0;
    p.head.position.z = 0.15 + (moving ? Math.sin(this.phase * 2) * 0.03 : 0);
    if (!moving && !pecking && fx() < dt * 0.5) this.lookGoal = fx.range(-0.9, 0.9);
    this.lookYaw = damp(this.lookYaw, moving || pecking ? 0 : this.lookGoal, 6, dt);
    p.head.rotation.y = this.lookYaw;
    p.tail.rotation.x = Math.sin(performance.now() * 0.004 + this.phase) * 0.06;

    // trzepotanie skrzydłami + podskok
    if (this.flap > 0) {
      this.flap -= dt;
      const t = Math.max(0, this.flap);
      const w = Math.abs(Math.sin(t * 35)) * 1.1;
      p.wingL.rotation.z = -w;
      p.wingR.rotation.z = w;
      this.hop = Math.sin((1 - t / 0.9) * Math.PI) * 0.22;
    } else {
      p.wingL.rotation.z = damp(p.wingL.rotation.z, 0, 10, dt);
      p.wingR.rotation.z = damp(p.wingR.rotation.z, 0, 10, dt);
      this.hop = 0;
    }
    p.body.position.y = p.bodyY + bob;

    // „pop” przy pojawieniu się nowej kury
    if (this.spawnScale < 1) {
      this.spawnT = (this.spawnT ?? 0) + dt;
      const t = Math.min(1, this.spawnT / 0.6);
      this.spawnScale = t >= 1 ? 1 : 1 + Math.sin(t * Math.PI * 2.5) * (1 - t) * 0.5 - (1 - t) * (1 - t) * 0.9;
      this.model.scale.setScalar(Math.max(0.01, this.spawnScale));
    }

    this.model.position.set(this.pos.x, this.pos.y + this.hop, this.pos.z);
    this.model.rotation.y = this.heading;
  }
}

export class HensView {
  constructor(scene, coopRefs, effects) {
    this.scene = scene;
    this.coopRefs = coopRefs;
    this.effects = effects;
    this.actors = new Map();
    this.pickables = [];
  }

  /** Usuwa wszystkie kury (np. przy wczytaniu gry). */
  clear() {
    for (const a of this.actors.values()) this.scene.remove(a.model);
    this.actors.clear();
    this.pickables = [];
  }

  /** Dopasowuje kury na ekranie do kur w symulacji. */
  sync(state, ctx, { popIds = new Set() } = {}) {
    const ids = new Set(state.hens.map((h) => h.id));
    for (const [id, a] of this.actors) {
      if (!ids.has(id)) {
        this.scene.remove(a.model);
        this.actors.delete(id);
      }
    }
    for (const hen of state.hens) {
      if (this.actors.has(hen.id)) continue;
      const coop = this.coopRefs[hen.coopId];
      if (!coop) continue;
      const a = new HenActor(hen, coop, this.scene);
      if (popIds.has(hen.id)) {
        const p = a.randomRunPoint();
        a.placeAt(p);
        a.spawnScale = 0;
        a.model.scale.setScalar(0.01);
        a.startFlap();
        this.effects?.feathers(p.clone().setY(p.y + 0.3), 18);
        this.effects?.sparkle(p.clone().setY(p.y + 0.4));
        if (!ctx.daytime) a.goToCoop();
      } else if (ctx.daytime) {
        a.placeAt(a.randomRunPoint());
      } else {
        a.hide();
      }
      this.actors.set(hen.id, a);
    }
    this.pickables = [...this.actors.values()].map((a) => a.model);
  }

  onHenAte(henId) {
    const a = this.actors.get(henId);
    if (a && a.state !== 'inside' && !a.goingHome) a.goToFeeder();
  }

  /** Reakcja na kliknięcie kury: trzepot i „ko-ko”. */
  poke(henId) {
    const a = this.actors.get(henId);
    if (!a || a.state === 'inside') return null;
    a.startFlap();
    this.effects?.feathers(a.pos.clone().setY(a.pos.y + 0.3), 4);
    return a;
  }

  get(henId) {
    return this.actors.get(henId);
  }

  update(dt, state, ctx, isSad) {
    const list = [...this.actors.values()];
    for (const hen of state.hens) {
      const a = this.actors.get(hen.id);
      if (!a) continue;
      a.sad.visible = isSad(hen) && a.state !== 'inside';
      if (a.sad.visible) a.sad.position.y = 0.85 + Math.sin(performance.now() * 0.004) * 0.05;
      a.update(dt, { ...ctx, feederHasFeed: ctx.feederOf(hen.coopId) > 0 }, list);
    }
  }
}
