// Kury, koguty i pisklęta na ekranie – wszystkich gospodarstw.
// Widok tylko „gra” to, co postanowiła symulacja (animal.activity):
//   out       – chodzi po wybiegu, dziobie, trzepocze, podchodzi do karmnika
//   toNest    – idzie do kurnika, wchodzi po rampie
//   nesting   – siedzi w skrzynce lęgowej (tu pojawia się jajko), potem wraca na wybieg
//   brooding  – kwoka siedzi w gnieździe na jajkach
//   sleeping  – noc w kurniku
//   roof      – kura na dachu kościoła (zdarzenie)
// Ruch przyspiesza razem z czasem gry (×2, ×4), a w pauzie zwierzęta tylko oddychają i się rozglądają.
import * as THREE from 'three';
import { createModel } from './models/registry.js';
import { heightAt } from './terrain.js';
import { fx, damp, angleDamp } from './rand.js';
import { makeSadSprite } from './sprites.js';
import { queuePoint, StuckWatch, ARRIVE_RADIUS, clampToMap } from './henNav.js';
import { MAP } from './layout.js';
import { removeAndDispose } from './dispose.js';

const WALK_SPEED = 0.75;

function kindOf(animal) {
  return animal.stage === 'chick' ? 'chick' : animal.sex === 'rooster' ? 'rooster' : 'hen';
}

class AnimalActor {
  constructor(animal, farm, coopRef, scene) {
    this.id = animal.id;
    this.farmId = farm.id;
    this.kind = kindOf(animal);
    this.breed = animal.breed;
    this.coopId = animal.coopId;
    this.coop = coopRef;
    this.model = createModel(this.kind, { breed: animal.breed, ribbon: farm.ownerType === 'player' ? null : farm.color });
    this.watch = new StuckWatch();
    this.headingIn = false;
    this.model.userData.pick = { type: 'hen', id: animal.id, farmId: farm.id };
    this.parts = this.model.userData.parts;
    this.pos = new THREE.Vector3();
    this.heading = fx() * Math.PI * 2;
    this.mode = 'idle'; // idle | walk | peck | eat | inside | nest | roof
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
    this.personalDelay = fx.range(0, 0.6);
    this.speed = WALK_SPEED;
    this.sad = makeSadSprite();
    this.sad.position.y = this.kind === 'chick' ? 0.35 : 0.85;
    this.sad.visible = false;
    this.model.add(this.sad);
    scene.add(this.model);
  }

  get run() {
    return this.coop.run;
  }

  randomRunPoint(near = null, radius = 0) {
    const r = this.run;
    const m = 0.5;
    let x;
    let z;
    if (near) {
      x = THREE.MathUtils.clamp(near.x + fx.range(-radius, radius), r.minX + m, r.maxX - m);
      z = THREE.MathUtils.clamp(near.z + fx.range(-radius, radius), r.minZ + m + 0.8, r.maxZ - m);
    } else {
      x = fx.range(r.minX + m, r.maxX - m);
      z = fx.range(r.minZ + m + 0.8, r.maxZ - m);
    }
    return new THREE.Vector3(x, heightAt(x, z), z);
  }

  placeAt(p) {
    this.pos.copy(p);
    this.model.position.copy(p);
  }

  walkTo(points, onArrive, speed = WALK_SPEED) {
    this.watch?.reset();
    this.path = points.map((p) => p.clone());
    points.forEach((p, i) => (this.path[i].userData = p.userData));
    this.onArrive = onArrive;
    this.speed = speed * fx.range(0.85, 1.15) * (this.kind === 'chick' ? 0.8 : 1);
    this.mode = 'walk';
  }

  hide() {
    this.mode = 'inside';
    this.model.visible = false;
    this.path = [];
    this.headingIn = false;
  }

  show() {
    this.model.visible = true;
  }

  rampPath(up, queueIndex = 0) {
    const { rampBottom, rampTop, queueDir } = this.coop;
    const top = rampTop.clone();
    top.userData = { ramp: true };
    const bottom = rampBottom.clone();
    bottom.userData = { ramp: true };
    if (!up) return [bottom];
    // kolejka przed rampą: każda kura ma swój punkt, potem dół rampy, potem wejście
    const pts = [];
    if (queueIndex > 0 && queueDir) {
      const q = queuePoint(rampBottom, queueDir, queueIndex);
      pts.push(new THREE.Vector3(q.x, heightAt(q.x, q.z), q.z));
    }
    pts.push(rampBottom.clone(), top);
    return pts;
  }

  goInside(onDone, speed = 0.95, queueIndex = 0) {
    this.headingIn = true;
    this.watch.reset();
    this.walkTo(this.rampPath(true, queueIndex), () => {
      this.headingIn = false;
      this.hide();
      onDone?.();
    }, speed);
  }

  comeOut() {
    this.show();
    this.placeAt(this.coop.rampTop);
    this.heading = 0;
    this.walkTo([...this.rampPath(false), this.randomRunPoint()], () => this.idle());
  }

  goToFeeder() {
    const f = this.coop.feederPos;
    const side = fx() < 0.5 ? -1 : 1;
    const p = new THREE.Vector3(f.x + fx.range(-0.7, 0.7), 0, f.z + side * 0.55);
    p.y = heightAt(p.x, p.z);
    this.walkTo([p], () => {
      this.mode = 'eat';
      this.timer = fx.range(4, 8);
      this.heading = side > 0 ? Math.PI : 0;
    });
  }

  idle() {
    this.mode = 'idle';
    this.timer = fx.range(0.8, 3.5);
    this.lookGoal = fx.range(-0.8, 0.8);
  }

  startFlap(t = 0.9) {
    this.flap = t;
  }

  /** Dopasowanie do tego, co mówi symulacja. */
  follow(animal, ctx) {
    const act = animal.activity;
    const wantNest = !!animal.brood || act === 'nesting';
    // na dachu kościoła
    if (act === 'roof') {
      if (this.mode !== 'roof') {
        this.mode = 'roof';
        this.show();
        this.placeAt(ctx.roofPos);
        this.path = [];
        this.model.userData.pick = { type: 'roofHen', id: this.id, farmId: this.farmId };
      }
      return true;
    }
    if (this.mode === 'roof') {
      this.model.userData.pick = { type: 'hen', id: this.id, farmId: this.farmId };
      this.comeOut();
      return true;
    }
    // w gnieździe (znoszenie albo wysiadywanie)
    if (wantNest) {
      if (this.mode === 'nest') return true;
      const close = this.mode === 'inside' || (this.mode === 'walk' && this.path.length && this.path.at(-1).userData?.ramp && this.pos.distanceTo(this.coop.rampTop) < 0.5);
      if (close || ctx.hurry || this.mode !== 'walk' || !this.goingNest) {
        this.enterNest(ctx);
        return true;
      }
      return false;
    }
    if (this.mode === 'nest') {
      // wychodzi z gniazda przez kurnik na wybieg (albo zostaje w środku na noc)
      this.hide();
      if (act === 'out') this.comeOut();
      return true;
    }
    if (act === 'toNest') {
      if (this.mode === 'inside' || this.goingNest) return true;
      this.goingNest = true;
      this.show();
      this.goInside(() => (this.goingNest = false), 1.5, ctx.queueIndex());
      return true;
    }
    this.goingNest = false;
    if (act === 'sleeping') {
      if (this.mode === 'inside') return true;
      if (this.goingHome) return false;
      if (ctx.lateNight) {
        this.hide();
        return true;
      }
      this.goingHome = true;
      this.goInside(() => (this.goingHome = false), 0.95, ctx.queueIndex());
      return true;
    }
    // act === 'out'
    this.goingHome = false;
    if (this.mode === 'inside') {
      if (this.leaveTimer === undefined) this.leaveTimer = this.personalDelay * 6;
      if (this.leaveTimer <= 0) {
        this.leaveTimer = undefined;
        this.comeOut();
      }
      return true;
    }
    return false;
  }

  enterNest(ctx) {
    const seat = ctx.nestSeat();
    this.mode = 'nest';
    this.path = [];
    this.show();
    if (seat) this.placeAt(seat);
    this.heading = -Math.PI / 2;
  }

  /** Zwykłe zachowanie na wybiegu. */
  think(ctx) {
    if (this.mode === 'walk' || this.mode === 'inside' || this.mode === 'nest' || this.mode === 'roof') return;
    if (this.mode === 'eat' || this.mode === 'peck') {
      if (this.timer <= 0) this.idle();
      return;
    }
    if (this.mode !== 'idle' || this.timer > 0) return;
    if (this.kind === 'chick' && ctx.mother && ctx.mother.model.visible && ctx.mother.mode !== 'nest' && ctx.mother.mode !== 'inside') {
      const m = ctx.mother.pos;
      const a = fx() * Math.PI * 2;
      const target = new THREE.Vector3(m.x + Math.cos(a) * 0.5, 0, m.z + Math.sin(a) * 0.5);
      target.x = THREE.MathUtils.clamp(target.x, this.run.minX + 0.4, this.run.maxX - 0.4);
      target.z = THREE.MathUtils.clamp(target.z, this.run.minZ + 0.6, this.run.maxZ - 0.4);
      target.y = heightAt(target.x, target.z);
      if (target.distanceTo(this.pos) > 0.3) this.walkTo([target], () => this.idle(), 1.2);
      else this.idle();
      return;
    }
    const r = fx();
    if (ctx.feederHasFeed && r < 0.12) this.goToFeeder();
    else if (r < 0.55) this.walkTo([this.randomRunPoint(this.kind === 'chick' ? this.coop.rampBottom : null, 2.5)], () => this.idle());
    else if (r < 0.88) {
      this.mode = 'peck';
      this.timer = fx.range(1.2, 3);
    } else if (r < 0.95) {
      this.startFlap();
      this.idle();
    } else {
      const w = this.coop.waterPos;
      this.walkTo([new THREE.Vector3(w.x - 0.5, w.y, w.z)], () => {
        this.mode = 'peck';
        this.timer = 1.5;
      });
    }
  }

  update(dt, moveDt, animal, ctx, others) {
    this.timer -= moveDt;
    if (this.leaveTimer !== undefined) this.leaveTimer -= moveDt;
    this.follow(animal, ctx);
    if (moveDt > 0) this.think(ctx);
    const p = this.parts;
    let moving = false;

    if (this.mode === 'walk' && this.path.length && moveDt > 0) {
      const target = this.path[0];
      const dx = target.x - this.pos.x;
      const dz = target.z - this.pos.z;
      const dist = Math.hypot(dx, dz);
      const step = this.speed * moveDt;
      const ramp = target.userData?.ramp;
      // utknięcie: przez dłuższą chwilę nie zbliża się do celu
      if (this.watch.update(dist, moveDt)) {
        this.watch.reset();
        if (this.headingIn) {
          this.effects?.feathers(this.pos.clone().setY(this.pos.y + 0.3), 3);
          const cb = this.onArrive;
          this.onArrive = null;
          this.path = [];
          cb?.();
          return;
        }
        this.path = [];
        this.idle();
      }
      if (dist <= Math.max(step, ramp ? 0.02 : ARRIVE_RADIUS)) {
        this.watch.reset();
        this.pos.copy(target);
        this.path.shift();
        if (!this.path.length) {
          const cb = this.onArrive;
          this.onArrive = null;
          this.mode = 'idle';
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

    // rozpychanie się – ale kury idące do kurnika nie są rozpychane i nikogo nie blokują
    if (!this.headingIn && (this.mode === 'idle' || this.mode === 'peck' || this.mode === 'eat' || (this.mode === 'walk' && !this.path[0]?.userData?.ramp)) && moveDt > 0) {
      for (const o of others) {
        if (o === this || o.headingIn || o.mode === 'inside' || o.mode === 'nest' || o.mode === 'roof' || o.coopId !== this.coopId) continue;
        const dx = this.pos.x - o.pos.x;
        const dz = this.pos.z - o.pos.z;
        const d = Math.hypot(dx, dz);
        const min = this.kind === 'chick' || o.kind === 'chick' ? 0.18 : 0.38;
        if (d > 0.001 && d < min) {
          const push = (min - d) * 0.5;
          this.pos.x += (dx / d) * push;
          this.pos.z += (dz / d) * push;
        }
      }
    }

    // animacje
    const speedRatio = this.speed / WALK_SPEED;
    this.phase += moveDt * (moving ? (this.kind === 'chick' ? 22 : 16) * speedRatio : 0);
    const swing = moving ? Math.sin(this.phase) * 0.7 : 0;
    p.legL.rotation.x = damp(p.legL.rotation.x, swing, 20, dt);
    p.legR.rotation.x = damp(p.legR.rotation.x, -swing, 20, dt);
    const now = performance.now();
    const sitting = this.mode === 'nest';
    p.legL.visible = p.legR.visible = !sitting;
    const bob = moving ? Math.abs(Math.sin(this.phase)) * (this.kind === 'chick' ? 0.02 : 0.025) : Math.sin(now * 0.003 + this.phase) * 0.004;
    const pecking = this.mode === 'peck' || this.mode === 'eat';
    this.peck = pecking ? this.peck + dt : 0;
    const peckDip = pecking ? Math.max(0, Math.sin(this.peck * 9)) : 0;
    p.body.rotation.x = damp(p.body.rotation.x, pecking ? 0.45 : moving ? 0.08 : 0, 8, dt);
    p.head.rotation.x = pecking ? peckDip * 1.1 : this.crowT > 0 ? -0.8 : 0;
    if (!moving && !pecking && fx() < dt * 0.5) this.lookGoal = fx.range(-0.9, 0.9);
    this.lookYaw = damp(this.lookYaw, moving || pecking ? 0 : this.lookGoal, 6, dt);
    p.head.rotation.y = this.lookYaw;
    if (p.tail) p.tail.rotation.x = Math.sin(now * 0.004 + this.phase) * 0.06;
    if (this.crowT > 0) this.crowT -= dt;

    if (this.mode === 'roof' && fx() < dt * 0.3) this.startFlap(0.6);
    if (this.flap > 0) {
      this.flap -= dt;
      const t = Math.max(0, this.flap);
      const w = Math.abs(Math.sin(t * 35)) * 1.1;
      p.wingL.rotation.z = -w;
      p.wingR.rotation.z = w;
      this.hop = sitting ? 0 : Math.sin((1 - t / 0.9) * Math.PI) * 0.22;
    } else {
      p.wingL.rotation.z = damp(p.wingL.rotation.z, 0, 10, dt);
      p.wingR.rotation.z = damp(p.wingR.rotation.z, 0, 10, dt);
      this.hop = 0;
    }
    // w gnieździe: przysiad i „puszenie się”
    const sitDrop = sitting ? -p.bodyY + 0.08 : 0;
    p.body.position.y = p.bodyY + bob + sitDrop;
    if (sitting) p.body.scale.setScalar(1.05 + Math.sin(now * 0.002 + this.phase) * 0.03);
    else p.body.scale.setScalar(1);

    if (this.spawnScale < 1) {
      this.spawnT = (this.spawnT ?? 0) + dt;
      const t = Math.min(1, this.spawnT / 0.6);
      this.spawnScale = t >= 1 ? 1 : 1 + Math.sin(t * Math.PI * 2.5) * (1 - t) * 0.5 - (1 - t) * (1 - t) * 0.9;
      this.model.scale.setScalar(Math.max(0.01, this.spawnScale));
    }
    // zabezpieczenie: pozycja zawsze skończona i na mapie
    if (!clampToMap(this.pos, MAP.half, this.coop.rampBottom)) this.pos.y = heightAt(this.pos.x, this.pos.z);
    if (!Number.isFinite(this.pos.y)) this.pos.y = 0;
    if (this.model.userData.glow) this.model.userData.glow.rotation.y += dt * 1.5;
    this.model.position.set(this.pos.x, this.pos.y + this.hop, this.pos.z);
    this.model.rotation.y = this.heading;
  }
}

export class HensView {
  constructor(scene, coopsView, effects) {
    this.scene = scene;
    this.coops = coopsView;
    this.effects = effects;
    this.actors = new Map();
    this.pickables = [];
  }

  clear() {
    for (const a of this.actors.values()) removeAndDispose(this.scene, a.model);
    this.actors.clear();
    this.pickables = [];
  }

  /** Dopasowuje zwierzęta na ekranie do symulacji. popIds – nowe (z efektem „pop”). */
  sync(state, ctx, { popIds = new Set() } = {}) {
    const alive = new Map();
    for (const farm of state.farms) for (const a of farm.animals) alive.set(a.id, { a, farm });
    for (const [id, actor] of this.actors) {
      const rec = alive.get(id);
      const changed = rec && (kindOf(rec.a) !== actor.kind || rec.a.coopId !== actor.coopId || rec.a.breed !== actor.breed || !this.coops.get(actor.coopId) || actor.coop !== this.coops.get(actor.coopId));
      if (!rec || changed) {
        removeAndDispose(this.scene, actor.model);
        this.actors.delete(id);
        if (!rec && actor.model.visible) this.effects?.feathers(actor.pos.clone().setY(actor.pos.y + 0.3), 10);
        if (changed) {
          const fresh = this.create(rec.a, rec.farm, ctx);
          if (fresh) {
            fresh.placeAt(actor.pos);
            fresh.mode = actor.mode === 'walk' ? 'idle' : actor.mode;
            fresh.model.visible = actor.model.visible;
            if (kindOf(rec.a) !== actor.kind) {
              fresh.spawnScale = 0;
              this.effects?.sparkle(actor.pos.clone().setY(actor.pos.y + 0.3), 10);
            }
          }
        }
      }
    }
    for (const [id, { a, farm }] of alive) {
      if (this.actors.has(id)) continue;
      const actor = this.create(a, farm, ctx);
      if (!actor) continue;
      if (popIds.has(id)) {
        const p = actor.randomRunPoint();
        actor.placeAt(p);
        actor.spawnScale = 0;
        actor.model.scale.setScalar(0.01);
        actor.startFlap();
        this.effects?.feathers(p.clone().setY(p.y + 0.3), 18);
        this.effects?.sparkle(p.clone().setY(p.y + 0.4));
      } else if (a.activity === 'out') {
        actor.placeAt(a.motherId ? actor.randomRunPoint(actor.coop.rampBottom, 0.6) : actor.randomRunPoint());
        if (a.motherId) actor.spawnScale = 0;
      } else actor.hide();
    }
    this.pickables = [...this.actors.values()].map((x) => x.model);
  }

  create(a, farm, ctx) {
    const coop = this.coops.get(a.coopId);
    if (!coop) return null;
    const actor = new AnimalActor(a, farm, coop, this.scene);
    actor.effects = this.effects;
    this.actors.set(a.id, actor);
    return actor;
  }

  onHenAte(henId) {
    const a = this.actors.get(henId);
    if (a && a.mode !== 'inside' && a.mode !== 'nest' && a.mode !== 'roof' && !a.goingHome && !a.goingNest) a.goToFeeder();
  }

  /** Kogut pieje: głowa w górę, trzepot. Zwraca aktora (pozycja dla dymka). */
  crow(farm, coopId) {
    for (const a of this.actors.values()) {
      if (a.kind === 'rooster' && a.coopId === coopId && a.model.visible) {
        a.crowT = 1.2;
        a.startFlap(1.2);
        return a;
      }
    }
    return null;
  }

  poke(henId) {
    const a = this.actors.get(henId);
    if (!a || a.mode === 'inside') return null;
    a.startFlap();
    this.effects?.feathers(a.pos.clone().setY(a.pos.y + 0.3), 4);
    return a;
  }

  get(id) {
    return this.actors.get(id);
  }

  /**
   * @param speed prędkość gry (0 = pauza): ruch zwierząt jest przez nią mnożony
   */
  update(dt, state, data, ctx, isSad) {
    const moveDt = dt * Math.min(8, ctx.speed);
    const list = [...this.actors.values()];
    for (const farm of state.farms) {
      for (const animal of farm.animals) {
        const actor = this.actors.get(animal.id);
        if (!actor) continue;
        actor.sad.visible = isSad(animal) && actor.mode !== 'inside';
        if (actor.sad.visible) actor.sad.position.y = (actor.kind === 'chick' ? 0.35 : 0.85) + Math.sin(performance.now() * 0.004) * 0.05;
        const coop = farm.coops.find((c) => c.id === animal.coopId);
        actor.update(dt, moveDt, animal, {
          ...ctx,
          feederHasFeed: (coop?.feeder ?? 0) > 0.5,
          mother: animal.motherId ? this.actors.get(animal.motherId) : null,
          nestSeat: () => this.coops.nestSeat(animal.coopId, list.filter((x) => x.mode === 'nest' && x.coopId === animal.coopId).length),
          queueIndex: () => list.filter((x) => x.headingIn && x.coopId === animal.coopId).length,
        }, list);
      }
    }
  }
}
