// Efekty „soczyste” i klimatyczne: piórka, iskierki, dym z kominów, świetliki,
// cienie przepływających chmur, motylki.
import * as THREE from 'three';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';
import { fx } from './rand.js';
import { heightAt } from './terrain.js';
import { POND, MAP } from './layout.js';

export class Effects {
  constructor(scene) {
    this.scene = scene;
    this.particles = [];
    this.featherGeo = new THREE.PlaneGeometry(0.09, 0.16);
    this.featherMat = new THREE.MeshLambertMaterial({ color: 0xfff8ee, side: THREE.DoubleSide, transparent: true });
    this.sparkGeo = new THREE.OctahedronGeometry(0.07, 0);
    this.sparkMat = new THREE.MeshBasicMaterial({ color: 0xffe27a, transparent: true });
    this.smokeGeo = new THREE.IcosahedronGeometry(0.35, 0);
    this.smokeMat = new THREE.MeshLambertMaterial({ color: 0xf0ece6, transparent: true, opacity: 0.7, flatShading: true, depthWrite: false });
    this.chimneys = [];
    this.smokeTimer = 0;
    this.time = 0;
    this.winter = 0;
    this.autumn = 0;
    this.initFireflies();
    this.initClouds();
    this.initButterflies();
  }

  /**
   * @param ownMaterial – cząsteczka ma własny materiał (kopię) do zwolnienia na końcu; model z createModel (lis) – nie:
   *   jego materiały są wspólne z innymi modelami, a sam model to grupa brył bez `material`
   */
  spawn(mesh, life, update, { ownMaterial = true } = {}) {
    this.scene.add(mesh);
    this.particles.push({ mesh, life, age: 0, update, ownMaterial });
  }

  /** Piórka rozsypujące się przy pojawieniu się kury. */
  feathers(pos, count = 12) {
    for (let i = 0; i < count; i++) {
      const m = new THREE.Mesh(this.featherGeo, this.featherMat.clone());
      m.position.copy(pos);
      const v = new THREE.Vector3(fx.range(-1.2, 1.2), fx.range(1.5, 3), fx.range(-1.2, 1.2));
      const spin = fx.range(-6, 6);
      const phase = fx() * 6;
      const ground = heightAt(pos.x, pos.z) + 0.02;
      this.spawn(m, fx.range(1.6, 2.6), (p, dt) => {
        v.y -= 3.2 * dt;
        if (v.y < -0.5) v.y = -0.5; // piórko opada powoli
        v.x *= 0.98;
        v.z *= 0.98;
        m.position.addScaledVector(v, dt);
        m.position.x += Math.sin(p.age * 5 + phase) * dt * 0.6;
        if (m.position.y < ground) m.position.y = ground;
        m.rotation.set(Math.sin(p.age * 4 + phase) * 1.2, p.age * spin, Math.cos(p.age * 3) * 0.8);
        m.material.opacity = Math.min(1, (p.life - p.age) * 2);
      });
    }
  }

  /** Iskierki (np. nowe jajko, nowa kura). */
  sparkle(pos, count = 10, color = 0xffe27a) {
    for (let i = 0; i < count; i++) {
      const mat = this.sparkMat.clone();
      mat.color.setHex(color);
      const m = new THREE.Mesh(this.sparkGeo, mat);
      m.position.copy(pos);
      const a = (i / count) * Math.PI * 2;
      const v = new THREE.Vector3(Math.cos(a) * 1.4, fx.range(1, 2.2), Math.sin(a) * 1.4);
      this.spawn(m, 0.8, (p, dt) => {
        v.y -= 4 * dt;
        m.position.addScaledVector(v, dt);
        m.rotation.y += dt * 8;
        const s = 1 - p.age / p.life;
        m.scale.setScalar(s);
        m.material.opacity = s;
      });
    }
  }

  /** Lis przemyka nocą od skraju działki do kurnika i ucieka. */
  foxRun(from, to, createModel) {
    if (![from.x, from.z, to.x, to.z].every(Number.isFinite)) return;
    const fox = createModel('fox');
    fox.position.copy(from);
    // ucieczka zawsze w obrębie mapy (dawniej lis potrafił „wybiec” poza mapę)
    const lim = MAP.half - 2;
    const away = from.clone().add(new THREE.Vector3(fx.range(-6, 6), 0, fx.range(4, 8)));
    away.x = THREE.MathUtils.clamp(away.x, -lim, lim);
    away.z = THREE.MathUtils.clamp(away.z, -lim, lim);
    const legs = fox.userData.parts.legs;
    let phase = 0;
    this.spawn(fox, 6, (p, dt) => {
      const t = p.age / p.life;
      const target = t < 0.45 ? to : away;
      const start = t < 0.45 ? from : to;
      const k = t < 0.45 ? t / 0.45 : (t - 0.55) / 0.45;
      if (t >= 0.45 && t < 0.55) {
        // chwila w kurniku – piórka!
        if (!p.feathered) {
          p.feathered = true;
          this.feathers(to.clone().setY(to.y + 0.5), 20);
        }
        return;
      }
      fox.position.lerpVectors(start, target, Math.min(1, Math.max(0, k)));
      if (!Number.isFinite(fox.position.x) || !Number.isFinite(fox.position.z)) {
        p.age = p.life; // usuwamy aktora, który „zgubił się”
        return;
      }
      fox.position.y = heightAt(fox.position.x, fox.position.z);
      fox.rotation.y = Math.atan2(target.x - start.x, target.z - start.z);
      phase += dt * 22;
      legs.forEach((l, i) => (l.rotation.x = Math.sin(phase + (i % 2 ? Math.PI : 0)) * 0.7));
    }, { ownMaterial: false });
  }

  /** Błysk przy wykluciu rzadkiej kury: słup światła i złote iskry. */
  rareFlash(pos, color = 0xfff2a8) {
    const beam = new THREE.Mesh(new THREE.CylinderGeometry(0.4, 0.9, 8, 10, 1, true), new THREE.MeshBasicMaterial({ color, transparent: true, opacity: 0.6, side: THREE.DoubleSide, depthWrite: false, blending: THREE.AdditiveBlending }));
    beam.position.copy(pos).add(new THREE.Vector3(0, 4, 0));
    this.spawn(beam, 3, (p) => {
      const t = p.age / p.life;
      beam.material.opacity = 0.6 * (1 - t);
      beam.scale.set(1 + t, 1, 1 + t);
      beam.rotation.y += 0.05;
    });
    for (let i = 0; i < 3; i++) setTimeout(() => this.sparkle(pos.clone().setY(pos.y + 0.5 + i * 0.5), 16, color), i * 250);
    this.feathers(pos.clone().setY(pos.y + 0.5), 24);
  }

  /** Słoma przy sprzątaniu, krople przy pojeniu. */
  burst(pos, color, count = 14) {
    this.sparkle(pos, count, color);
  }

  /** Bąbelki nad chorym kurnikiem / pudełkiem. */
  bubbles(pos, color = 0x9fdf7a) {
    const mat = new THREE.MeshBasicMaterial({ color, transparent: true, opacity: 0.7 });
    const m = new THREE.Mesh(this.sparkGeo, mat);
    m.position.copy(pos).add(new THREE.Vector3(fx.range(-0.8, 0.8), 0, fx.range(-0.6, 0.6)));
    this.spawn(m, 2, (p, dt) => {
      m.position.y += dt * 0.6;
      m.position.x += Math.sin(p.age * 4) * dt * 0.2;
      m.scale.setScalar(1 + p.age);
      m.material.opacity = 0.7 * (1 - p.age / p.life);
    });
  }

  setChimneys(list) {
    this.chimneys = list;
  }

  puff(pos) {
    const m = new THREE.Mesh(this.smokeGeo, this.smokeMat.clone());
    m.position.copy(pos);
    const drift = new THREE.Vector3(fx.range(0.2, 0.5), fx.range(0.5, 0.8), fx.range(-0.1, 0.2));
    const s0 = fx.range(0.4, 0.6);
    m.rotation.set(fx() * 3, fx() * 3, 0);
    this.spawn(m, fx.range(3, 4.5), (p, dt) => {
      m.position.addScaledVector(drift, dt);
      const t = p.age / p.life;
      m.scale.setScalar(s0 + t * 1.4);
      m.material.opacity = 0.55 * (1 - t) * Math.min(1, p.age * 3);
      m.rotation.y += dt * 0.3;
    });
  }

  initFireflies() {
    const n = 60;
    const geo = new THREE.BufferGeometry();
    this.ffBase = [];
    const pos = new Float32Array(n * 3);
    for (let i = 0; i < n; i++) {
      const a = fx() * Math.PI * 2;
      const r = POND.r + fx.range(-2, 6);
      const x = POND.x + Math.cos(a) * r;
      const z = POND.z + Math.sin(a) * r;
      this.ffBase.push([x, heightAt(x, z) + fx.range(0.4, 1.8), z, fx() * 10]);
    }
    geo.setAttribute('position', new THREE.BufferAttribute(pos, 3));
    this.fireflies = new THREE.Points(
      geo,
      new THREE.PointsMaterial({ color: 0xfff27a, size: 0.22, transparent: true, opacity: 0, depthWrite: false, blending: THREE.AdditiveBlending }),
    );
    this.fireflies.frustumCulled = false;
    this.scene.add(this.fireflies);
  }

  /** Niewidzialne chmury, które rzucają wędrujące cienie na wieś. */
  initClouds() {
    this.clouds = [];
    const mat = new THREE.MeshBasicMaterial({ colorWrite: false, depthWrite: false });
    for (let i = 0; i < 5; i++) {
      const parts = [];
      const n = 4 + Math.floor(fx() * 4);
      for (let k = 0; k < n; k++) {
        const geo = new THREE.IcosahedronGeometry(fx.range(2.5, 5), 0);
        geo.scale(1, 0.5, 1);
        geo.translate(fx.range(-6, 6), fx.range(-1, 1), fx.range(-3, 3));
        parts.push(geo);
      }
      const g = new THREE.Mesh(mergeGeometries(parts), mat);
      g.castShadow = true;
      g.position.set(fx.range(-80, 80), 35 + fx() * 6, fx.range(-60, 60));
      g.userData.speed = fx.range(1.2, 2.2);
      this.clouds.push(g);
      this.scene.add(g);
    }
  }

  initButterflies() {
    this.butterflies = [];
    const wingGeo = new THREE.CircleGeometry(0.1, 5);
    wingGeo.translate(0.09, 0, 0);
    const colors = [0xf7d24a, 0xffffff, 0xf28fb0, 0x8fc9f5, 0xf2a05a];
    const centers = [[18, 30], [-30, 22], [-12, 14], [6, 10], [30, 8], [-40, -6], [-18, -22], [20, -20]];
    centers.forEach(([cx, cz], i) => {
      const g = new THREE.Group();
      const mat = new THREE.MeshLambertMaterial({ color: colors[i % colors.length], side: THREE.DoubleSide });
      const l = new THREE.Mesh(wingGeo, mat);
      const r = new THREE.Mesh(wingGeo, mat);
      r.scale.x = -1;
      l.rotation.x = r.rotation.x = -Math.PI / 2;
      const lp = new THREE.Group();
      const rp = new THREE.Group();
      lp.add(l);
      rp.add(r);
      g.add(lp, rp);
      g.userData = { cx, cz, lp, rp, phase: fx() * 10, r: fx.range(2, 5) };
      this.butterflies.push(g);
      this.scene.add(g);
    });
  }

  /**
   * @param dt      czas klatki (s)
   * @param night   0 = dzień, 1 = noc
   * @param timeScale prędkość gry (dym i chmury przyspieszają razem z czasem)
   */
  update(dt, night, timeScale = 1) {
    this.time += dt;
    // cząsteczki
    for (let i = this.particles.length - 1; i >= 0; i--) {
      const p = this.particles[i];
      p.age += dt;
      if (p.age >= p.life) {
        // BŁĄD Z TABLETU (od etapu 1, widoczny po etapie 5): lis to grupa brył bez `material` – sprzątanie po nim
        // rzucało wyjątek co klatkę (lis nigdy nie znikał z listy), a cały świat przestawał się rysować (samo niebo)
        this.particles.splice(i, 1);
        this.scene.remove(p.mesh);
        if (p.ownMaterial) p.mesh.material?.dispose?.();
        continue;
      }
      try {
        p.update(p, dt);
      } catch (err) {
        // zepsuta cząsteczka znika, zamiast psuć każdą następną klatkę
        this.particles.splice(i, 1);
        this.scene.remove(p.mesh);
        throw err;
      }
    }
    // dym z kominów (gęściej wieczorem i zimą)
    this.smokeTimer -= dt;
    if (this.smokeTimer <= 0 && this.chimneys.length) {
      this.smokeTimer = 0.35 / (1 + this.winter * 1.5);
      const c = this.chimneys[Math.floor(fx() * this.chimneys.length)];
      if (fx() < 0.4 + night * 0.4 + this.winter * 0.3) this.puff(c);
    }
    // świetliki
    const ffMat = this.fireflies.material;
    ffMat.opacity = night * (1 - this.winter) * (0.7 + Math.sin(this.time * 3) * 0.1);
    this.fireflies.visible = night > 0.02;
    if (this.fireflies.visible) {
      const pos = this.fireflies.geometry.attributes.position;
      this.ffBase.forEach(([x, y, z, ph], i) => {
        pos.setXYZ(i, x + Math.sin(this.time * 0.5 + ph) * 1.2, y + Math.sin(this.time * 1.3 + ph * 2) * 0.3, z + Math.cos(this.time * 0.4 + ph) * 1.2);
      });
      pos.needsUpdate = true;
    }
    // chmury
    const scale = Math.min(timeScale, 4);
    for (const c of this.clouds) {
      c.position.x += c.userData.speed * dt * (0.5 + scale * 0.5);
      if (!(c.position.x <= MAP.half + 40)) c.position.x = -MAP.half - 40;
    }
    // motyle (tylko w dzień, wiosną i latem)
    for (const b of this.butterflies) {
      const u = b.userData;
      b.visible = night < 0.5 && this.winter < 0.1 && this.autumn < 0.5;
      if (!b.visible) continue;
      const t = this.time * 0.35 + u.phase;
      const x = u.cx + Math.sin(t) * u.r + Math.sin(t * 2.3) * 0.8;
      const z = u.cz + Math.cos(t * 0.8) * u.r;
      const y = heightAt(x, z) + 0.9 + Math.sin(t * 3) * 0.3;
      b.lookAt(x + Math.cos(t) * u.r, y, z - Math.sin(t * 0.8) * u.r * 0.8);
      b.position.set(x, y, z);
      const flap = Math.sin(this.time * 22 + u.phase) * 0.9;
      u.lp.rotation.z = flap;
      u.rp.rotation.z = -flap;
    }
  }
}
