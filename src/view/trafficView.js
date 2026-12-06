// Ruch pojazdów po drogach: ciągniki (dojazd na pole, praca „wężykiem”, powrót), wóz ze zlewni,
// busik kolekcjonera i busik hurtownika. Trasy liczy ten sam planista co symulacja (src/sim/nav):
// podwórko → brama → drogi (łuki na zakrętach) → brama → zagon. Widok tylko CZYTA stan.
// Pojazdy jadą prawą stroną drogi (mijają się), a gdy ktoś jedzie przed nimi w tę samą stronę –
// czekają („opóźnienie” lag) i potem nadrabiają. Przyczepa podąża za zaczepem ciągnika.
import * as THREE from 'three';
import { createModel } from './models/registry.js';
import { heightAt } from './terrain.js';
import { angleDamp, smoothstep } from './rand.js';
import { PALETTE } from './palette.js';
import { PLACES } from './layout.js';
import { measuredRoute } from '../sim/nav/routes.js';
import { measure, pointAt, smoothCorners, polyLength } from '../sim/nav/geom.js';
import { nearestRoad, roadPath, nodePoint } from '../sim/nav/roads.js';
import { parkSpot, workArea, serpentinePath, plotGate } from '../sim/nav/sites.js';
import { driveRoute, machineTool } from '../sim/farming/work.js';
import { minuteOfDay } from '../sim/time.js';
import { isRainy } from '../sim/farming/weather.js';
import { removeAndDispose } from './dispose.js';

const RIGHT = 0.75; // przesunięcie na prawą stronę drogi (m)
const HITCH = 1.9; // zaczep za osią ciągnika
const TRAILER = 2.4; // od zaczepu do osi przyczepy

/** Zakres drogi (w metrach od startu), na którym trzymamy się prawej strony. */
function roadSpan(route) {
  let s = 0;
  let a = null;
  let b = null;
  for (const leg of route.legs ?? []) {
    const len = polyLength(leg.smooth ?? leg.pts);
    if (leg.kind === 'road') {
      a = s;
      b = s + len;
    }
    s += len;
  }
  return a === null ? null : [a, b];
}

function withRoute(r) {
  return { ...r, span: roadSpan(r) };
}

/** Pozycja na trasie dla ułamka czasu f: z przesunięciem na prawą stronę na odcinku drogowym. */
function routePos(route, f, side = 1) {
  const p = pointAt(route.m, f);
  let off = 0;
  if (route.span) {
    const [a, b] = route.span;
    off = side * RIGHT * smoothstep(a, a + 4, p.s) * (1 - smoothstep(b - 4, b, p.s));
  }
  // prawa strona przy kierunku heading (x = sin, z = cos): wektor (-cos, sin)
  return { x: p.x - Math.cos(p.heading) * off, z: p.z + Math.sin(p.heading) * off, heading: p.heading, s: p.s };
}

class Vehicle {
  constructor(scene, model, facing = 0) {
    this.model = model;
    this.facing = facing; // obrót modelu względem +Z
    this.pos = new THREE.Vector3();
    this.heading = 0;
    this.moving = false;
    this.lag = 0; // minuty gry „spóźnienia” przez czekanie w korku
    this.onRoad = false;
    this.dustT = 0;
    scene.add(model);
  }

  place(x, z, heading, dt) {
    const dx = x - this.pos.x;
    const dz = z - this.pos.z;
    const moved = Math.hypot(dx, dz);
    this.moving = moved > 0.004;
    if (moved > 0.02) this.heading = angleDamp(this.heading, Math.atan2(dx, dz), 9, dt);
    else if (heading !== null && moved > 0.001) this.heading = angleDamp(this.heading, heading, 6, dt);
    this.pos.set(x, heightAt(x, z), z);
    this.model.position.copy(this.pos);
    this.model.rotation.y = this.heading + this.facing;
    this.moved = moved;
  }
}

export class TrafficView {
  constructor(scene, data, effects) {
    this.scene = scene;
    this.data = data;
    this.effects = effects;
    this.tractors = new Map(); // farmId → { v, trailer, ... }
    this.truck = new Vehicle(scene, createModel('dairyTruck'), -Math.PI / 2);
    this.truck.model.visible = false;
    this.van = new Vehicle(scene, createModel('van'), 0);
    this.van.model.visible = false;
    this.van.model.userData.pick = { type: 'collector' };
    this.vanT = 0;
    this.wholesale = new Vehicle(scene, createModel('van'), 0);
    this.wholesale.model.visible = false;
    this.wholesaleT = 0;
    this.routes = new Map();
  }

  get pickables() {
    const out = [];
    for (const t of this.tractors.values()) out.push(t.v.model);
    if (this.van.model.visible) out.push(this.van.model);
    return out;
  }

  clear() {
    for (const t of this.tractors.values()) {
      removeAndDispose(this.scene, t.v.model, t.trailer.model);
    }
    this.tractors.clear();
    this.routes.clear();
  }

  route(key, make) {
    let r = this.routes.get(key);
    if (!r) {
      r = make();
      if (r) r = withRoute(r);
      if (this.routes.size > 200) this.routes.clear();
      this.routes.set(key, r);
    }
    return r;
  }

  sync(state) {
    for (const farm of state.farms) {
      const tr = farm.machines?.tractor;
      const cur = this.tractors.get(farm.id);
      if (!tr) {
        if (cur) {
          removeAndDispose(this.scene, cur.v.model, cur.trailer.model);
          this.tractors.delete(farm.id);
        }
        continue;
      }
      if (cur && cur.modelName === tr.model) continue;
      if (cur) removeAndDispose(this.scene, cur.v.model, cur.trailer.model);
      const model = createModel('tractor', { model: tr.model });
      model.userData.pick = { type: 'tractor', farmId: farm.id };
      const v = new Vehicle(this.scene, model, 0);
      const park = parkSpot(state, this.data, farm);
      v.pos.set(park.x, heightAt(park.x, park.z), park.z);
      v.heading = Math.PI;
      const trailer = new Vehicle(this.scene, createModel('trailer'), 0);
      trailer.model.visible = false;
      trailer.pos.set(park.x, 0, park.z - 4);
      this.tractors.set(farm.id, { v, trailer, parts: model.userData.parts, modelName: tr.model });
    }
  }

  /** Czy przed pojazdem (w tę samą stronę) jedzie / stoi inny pojazd na drodze. */
  blocked(v, all) {
    if (!v.onRoad || v.lag > 8) return false;
    const fx0 = Math.sin(v.heading);
    const fz0 = Math.cos(v.heading);
    for (const o of all) {
      if (o === v || !o.model.visible || !o.onRoad) continue;
      const dx = o.pos.x - v.pos.x;
      const dz = o.pos.z - v.pos.z;
      const d = Math.hypot(dx, dz);
      if (d > 7 || d < 0.01) continue;
      const ahead = (dx * fx0 + dz * fz0) / d;
      const same = Math.sin(o.heading) * fx0 + Math.cos(o.heading) * fz0;
      if (ahead > 0.85 && same > 0.3) return true;
    }
    return false;
  }

  update(dt, state, data, { minute, speed, focus, cameraDistance, hour }) {
    const now = minute ?? state.time.minute;
    const frac = now - Math.floor(now);
    const gameDt = dt * speed * 6; // minuty gry w tej klatce (1 s = 6 min przy ×1)
    const farAway = (p) => p.distanceToSquared(focus) > (cameraDistance * 1.6 + 25) ** 2;
    const all = [...[...this.tractors.values()].map((t) => t.v), this.truck, this.van, this.wholesale];
    const weather = state.weather?.today?.type;
    const wet = isRainy(data, weather) || isRainy(data, state.weather?.yesterday?.type);
    const dusty = !wet && (weather === 'sun' || weather === 'drought');

    // ---------- ciągniki ----------
    for (const farm of state.farms) {
      const actor = this.tractors.get(farm.id);
      if (!actor) continue;
      const { v, trailer, parts } = actor;
      const tr = farm.machines.tractor;
      const task = farm.work?.queue.find((t) => t.status === 'running' && t.method === 'machine');
      const wait = this.blocked(v, all);
      v.lag = Math.max(0, v.lag + (wait ? gameDt : -gameDt * 0.5));
      let target = null;
      let working = false;
      v.onRoad = false;
      if (task && task.travel) {
        const owner = task.targetFarmId ? state.farms.find((f) => f.id === task.targetFarmId) : farm;
        if (task.travelLeft > 0) {
          const r = this.route(`drive|${farm.id}|${task.id}|${task.from?.x},${task.from?.z}`, () => driveRoute(state, data, farm, task));
          if (r) {
            const f = (task.travel - task.travelLeft + frac - v.lag) / task.travel;
            target = routePos(r, f);
            v.onRoad = Boolean(r.span) && target.s > r.span[0] && target.s < r.span[1];
          }
        } else {
          const area = workArea(data, owner, task);
          if (area) {
            const key = `serp|${area.plotId}|${area.rect.join(',')}`;
            let m = this.routes.get(key);
            if (!m) {
              m = measure(smoothCorners(serpentinePath(area), 0.7));
              this.routes.set(key, m);
            }
            const p = pointAt(m, 1 - task.left / Math.max(1, task.duration), false);
            target = { x: p.x, z: p.z, heading: p.heading };
            working = true;
            v.lag = 0;
          }
        }
      } else if (tr.trip) {
        const r = this.route(`trip|${farm.id}|${tr.trip.start}`, () => measuredRoute(state, data, tr.trip.from, tr.trip.to, { mode: 'vehicle' }));
        const f = (now - tr.trip.start - v.lag) / Math.max(1, tr.trip.end - tr.trip.start);
        target = routePos(r, f);
        v.onRoad = Boolean(r.span) && target.s > r.span[0] && target.s < r.span[1];
      } else {
        const at = tr.at ?? parkSpot(state, data, farm);
        target = { x: at.x, z: at.z, heading: tr.at ? null : Math.PI };
        v.lag = 0;
      }
      // gładko: pozycja dąży do celu (przy przeskoku trasy nie „teleportuje się”)
      const k = 1 - Math.exp(-dt * (working ? 10 : 14));
      const nx = v.pos.x + (target.x - v.pos.x) * (Math.hypot(target.x - v.pos.x, target.z - v.pos.z) > 25 ? 1 : k);
      const nz = v.pos.z + (target.z - v.pos.z) * (Math.hypot(target.x - v.pos.x, target.z - v.pos.z) > 25 ? 1 : k);
      v.place(nx, nz, target.heading, dt);
      v.model.rotation.set(tr.broken ? 0.06 : 0, v.heading, tr.broken ? 0.08 : 0);
      parts.driver.visible = v.moving || working;
      // narzędzie: przyczepa (nawożenie, zbiór warzyw) albo osprzęt z tyłu
      const tool = task ? machineTool(data, task.action, (task.targetFarmId ? state.farms.find((f) => f.id === task.targetFarmId) : farm)?.beds?.find((b) => b.id === task.bedId)) : null;
      const useTrailer = tool === 'trailer';
      parts.tool.visible = Boolean(task) && !useTrailer;
      trailer.model.visible = useTrailer;
      for (const w of parts.wheels) w.rotation.x += v.moved * 1.6;
      // przyczepa: oś ciągnie się za zaczepem (poprawnie „ścina” zakręty)
      const hx = v.pos.x - Math.sin(v.heading) * HITCH;
      const hz = v.pos.z - Math.cos(v.heading) * HITCH;
      let dx = hx - trailer.pos.x;
      let dz = hz - trailer.pos.z;
      let d = Math.hypot(dx, dz);
      if (!useTrailer || d > TRAILER * 3 || d < 1e-3) {
        dx = Math.sin(v.heading);
        dz = Math.cos(v.heading);
        d = 1;
      }
      const tx = hx - (dx / d) * TRAILER;
      const tz = hz - (dz / d) * TRAILER;
      const tmoved = Math.hypot(tx - trailer.pos.x, tz - trailer.pos.z);
      trailer.pos.set(tx, heightAt(tx, tz), tz);
      trailer.heading = Math.atan2(dx, dz);
      trailer.model.position.copy(trailer.pos);
      trailer.model.rotation.y = trailer.heading;
      trailer.model.userData.parts.wheels.forEach((w) => (w.rotation.x += tmoved * 2.2));
      trailer.model.userData.parts.load.visible = task?.action === 'harvest' ? 1 - task.left / Math.max(1, task.duration) > 0.3 : task?.action === 'fertilize';
      // kurz z polnej drogi latem, błoto po deszczu, pył przy pracy
      v.dustT -= dt;
      if (v.moving && v.dustT <= 0 && !farAway(v.pos)) {
        const road = v.onRoad ? nearestRoad(data, v.pos) : null;
        if (working) {
          v.dustT = 0.3;
          this.effects?.burst(v.pos.clone().add(new THREE.Vector3(0, 0.4, 0)), task.action === 'harvest' || task.action === 'mow' ? PALETTE.straw : PALETTE.soilLight, 4);
        } else if (road && road.kind !== 'main' && (dusty || wet)) {
          v.dustT = wet ? 0.45 : 0.25;
          const back = v.pos.clone().add(new THREE.Vector3(-Math.sin(v.heading) * 1.6, 0.3, -Math.cos(v.heading) * 1.6));
          this.effects?.burst(back, wet ? 0x6a4a30 : 0xd9c39a, wet ? 2 : 3);
        }
      }
      if (tr.broken) {
        v.dustT -= dt;
        if (v.dustT <= -0.6) {
          v.dustT = 0;
          this.effects?.puff(v.pos.clone().add(new THREE.Vector3(0, 1.6, 0.6)));
        }
      }
    }

    this.updateTruck(dt, state, data, now, gameDt, all);
    this.updateVans(dt, state, data, all, speed);
    void hour;
  }

  /**
   * Wóz ze zlewni: z miasteczka (wschód) jedzie drogami pod bramy gospodarstw z krowami,
   * staje na chwilę (bańki) i wraca. Pod bramą gracza jest dokładnie o godzinie odbioru mleka.
   */
  updateTruck(dt, state, data, now, gameDt, all) {
    const D = data.town.dairy;
    const farms = state.farms.filter((f) => (f.livestock ?? []).some((a) => a.species === 'cow'));
    const v = this.truck;
    if (!farms.length) {
      v.model.visible = false;
      return;
    }
    const g = data.map.roads;
    const stops = farms.map((f) => data.map.plots[f.plotId].gate.road);
    // kolejność postojów: najpierw gracz (o pełnej godzinie), potem pozostali, powrót do miasteczka
    const player = farms.find((f) => f.ownerType === 'player');
    const order = player ? [player.plotId, ...farms.filter((f) => f !== player).map((f) => f.plotId)] : farms.map((f) => f.plotId);
    const key = `truck|${order.join(',')}`;
    let plan = this.routes.get(key);
    if (!plan) {
      const nodes = [g.town, ...order.map((p) => data.map.plots[p].gate.road), g.town];
      const pts = [];
      const marks = [];
      for (let i = 0; i < nodes.length - 1; i++) {
        const ids = roadPath(data, nodes[i], nodes[i + 1]) ?? [];
        for (const id of ids) {
          const p = nodePoint(data, id);
          if (!pts.length || Math.hypot(pts.at(-1).x - p.x, pts.at(-1).z - p.z) > 0.05) pts.push(p);
        }
        marks.push(pts.length - 1);
      }
      const m = measure(smoothCorners(pts, data.map.roads.curveRadius ?? 3), { turnSlow: 0.8 });
      // postoje: odległość wzdłuż trasy najbliższa węzłom bram
      const stopS = marks.slice(0, -1).map((idx) => {
        const target = pts[idx];
        let best = 0;
        let bd = Infinity;
        for (let i = 0; i < m.pts.length; i++) {
          const dd = Math.hypot(m.pts[i].x - target.x, m.pts[i].z - target.z);
          if (dd < bd) {
            bd = dd;
            best = m.cost[i];
          }
        }
        return best;
      });
      plan = { m, stopS, span: [0, m.length] };
      this.routes.set(key, plan);
    }
    const speed = D.truckSpeed ?? 6;
    const stopMin = D.truckStopMin ?? 8;
    // oś czasu: [jazda do 1. postoju][postój][jazda][postój]...[powrót]
    const legs = [];
    let prev = 0;
    for (const s of plan.stopS) {
      legs.push({ drive: (s - prev) / speed, from: prev, to: s });
      prev = s;
    }
    legs.push({ drive: (plan.m.totalCost - prev) / speed, from: prev, to: plan.m.totalCost, last: true });
    const mod = minuteOfDay(now, data);
    const arriveFirst = D.truckHour * 60;
    let t = mod - (arriveFirst - legs[0].drive) - v.lag;
    let cost = null;
    for (const leg of legs) {
      if (t < 0) break;
      if (t <= leg.drive) {
        cost = leg.from + (leg.to - leg.from) * (t / Math.max(0.01, leg.drive));
        break;
      }
      t -= leg.drive;
      if (leg.last) break;
      if (t <= stopMin) {
        cost = leg.to;
        break;
      }
      t -= stopMin;
    }
    v.model.visible = cost !== null;
    if (cost === null) {
      v.lag = 0;
      return;
    }
    const p = routePos(plan, cost / plan.m.totalCost);
    v.onRoad = true;
    const wait = this.blocked(v, all);
    v.lag = Math.max(0, v.lag + (wait ? gameDt : -gameDt * 0.5));
    v.place(p.x, p.z, p.heading, dt);
  }

  /** Busik kolekcjonera (pod sklep) i hurtownika (pod bramę gospodarstwa) – przyjeżdżają z miasteczka drogą. */
  updateVans(dt, state, data, all, speed) {
    const g = data.map.roads;
    const collector = state.events.active.some((a) => a.defId === 'collector');
    const shopStop = { x: PLACES.shop.x + 6.5, z: PLACES.shop.z + 6.2 };
    const rc = this.route('van|collector', () => measuredRoute(state, data, { node: g.town }, shopStop, { mode: 'vehicle' }));
    this.vanT = this.driveVan(this.van, rc, this.vanT, collector, dt, all, speed);
    const deal = state.events.active.find((a) => a.defId === 'wholesaler');
    if (deal) this.wholesaleFarm = deal.farmId;
    const farm = state.farms.find((f) => f.id === this.wholesaleFarm);
    if (farm) {
      const gate = plotGate(data, farm.plotId);
      const stop = { x: gate.at.x - gate.inward.x * 2.2 + gate.inward.z * 3, z: gate.at.z - gate.inward.z * 2.2 + gate.inward.x * 3 };
      const rw = this.route(`van|wholesale|${farm.id}`, () => measuredRoute(state, data, { node: g.town }, stop, { mode: 'vehicle' }));
      this.wholesaleT = this.driveVan(this.wholesale, rw, this.wholesaleT, Boolean(deal), dt, all, speed);
    } else this.wholesale.model.visible = false;
  }

  /** Dojazd / odjazd busika: t 0..1 wzdłuż trasy (w realnych sekundach, szybciej przy przyspieszeniu gry). */
  driveVan(v, route, t, present, dt, all, speed) {
    if (!route) return 0;
    const len = route.m.length;
    const rate = (Math.min(4, Math.max(1, speed)) * 9) / Math.max(20, len); // ok. 9 m/s przy ×1
    v.onRoad = true;
    const wait = present && t < 1 && this.blocked(v, all);
    const next = Math.max(0, Math.min(1, t + (wait ? 0 : (present ? dt : -dt) * rate)));
    v.model.visible = next > 0;
    if (!v.model.visible) return next;
    // w drodze powrotnej jedzie tą samą trasą do tyłu
    const p = routePos(route, next, present ? 1 : -1);
    v.place(p.x, p.z, present ? p.heading : p.heading + Math.PI, dt);
    return next;
  }
}

