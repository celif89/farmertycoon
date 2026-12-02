// Widok gry: łączy scenę Three.js z symulacją. Tylko CZYTA stan symulacji
// i pokazuje go (plus reaguje na zdarzenia, np. „kura zjadła” → podchodzi do karmnika).
import * as THREE from 'three';
import { createWorld } from './world.js';
import { CameraController } from './cameraController.js';
import { DayNight } from './dayNight.js';
import { Effects } from './effects.js';
import { HensView } from './hensView.js';
import { VillagersView } from './villagersView.js';
import { windUniforms } from './wind.js';
import { makeBadgeSprite, makeShopMarker } from './sprites.js';
import { mat } from './materials.js';
import { PALETTE } from './palette.js';
import { COOPS, SHOP } from './layout.js';
import { hourOf, isDaytimeForHens, isHenSad } from '../sim/index.js';

export class GameView {
  constructor(container, { onClick, onHover } = {}) {
    this.container = container;
    this.onClick = onClick;
    this.onHover = onHover;

    const renderer = new THREE.WebGLRenderer({ antialias: true, powerPreference: 'high-performance' });
    renderer.setPixelRatio(Math.min(window.devicePixelRatio, 2));
    renderer.setSize(container.clientWidth, container.clientHeight);
    renderer.shadowMap.enabled = true;
    renderer.shadowMap.type = THREE.PCFShadowMap;
    renderer.outputColorSpace = THREE.SRGBColorSpace;
    container.appendChild(renderer.domElement);
    this.renderer = renderer;

    this.scene = new THREE.Scene();
    this.camera = new THREE.PerspectiveCamera(30, container.clientWidth / container.clientHeight, 0.5, 600);
    const coop = COOPS.coop1;
    this.cameraCtl = new CameraController(this.camera, renderer.domElement, { target: new THREE.Vector3(coop.x - 6, 0, coop.z + 2), distance: 46 });

    this.world = createWorld(this.scene);
    this.dayNight = new DayNight(this.scene, renderer);
    for (const l of this.world.lanterns) this.dayNight.addLantern(l.lamp, l.pos);
    this.effects = new Effects(this.scene);
    this.effects.setChimneys(this.world.chimneys);
    this.hens = new HensView(this.scene, this.world.coops, this.effects);
    this.villagers = new VillagersView(this.scene, this.world.houseDoors);

    // jajka w gniazdach, plakietki nad kurnikami
    this.eggGeo = new THREE.SphereGeometry(0.07, 8, 6);
    this.eggGeo.scale(1, 1.3, 1);
    this.coopVisuals = {};
    for (const [id, ref] of Object.entries(this.world.coops)) {
      const eggs = ref.eggSlots.map((slot, i) => {
        const egg = new THREE.Mesh(this.eggGeo, mat(i % 3 === 1 ? PALETTE.eggWhite : PALETTE.egg));
        egg.position.copy(slot);
        egg.rotation.set(0.3 * (i % 2), i, 0.2);
        egg.castShadow = true;
        egg.visible = false;
        egg.userData.pop = 1;
        ref.nest.add(egg);
        return egg;
      });
      const badge = makeBadgeSprite();
      badge.position.copy(ref.object.position).add(new THREE.Vector3(1.3, 3.9, 0));
      badge.visible = false;
      this.scene.add(badge);
      const feedBadge = makeBadgeSprite();
      feedBadge.userData.draw('feed');
      feedBadge.scale.set(1.2, 0.6, 1);
      feedBadge.position.copy(ref.feederPos).add(new THREE.Vector3(0, 1.2, 0));
      feedBadge.visible = false;
      this.scene.add(feedBadge);
      this.coopVisuals[id] = { eggs, badge, feedBadge, shownEggs: -1, badgeCount: -1, feedCapacity: 1 };
    }
    this.shopMarker = makeShopMarker();
    this.shopMarker.position.set(SHOP.x, 9, SHOP.z);
    this.scene.add(this.shopMarker);

    this.raycaster = new THREE.Raycaster();
    this.pointer = new THREE.Vector2();
    this.pointerPx = { x: 0, y: 0 };
    this.hoverDirty = false;
    this.hovered = null;
    this.time = 0;

    const dom = renderer.domElement;
    dom.addEventListener('pointermove', (e) => {
      this.setPointer(e);
      this.hoverDirty = true;
      this.pointerInside = true;
    });
    dom.addEventListener('pointerleave', () => {
      this.pointerInside = false;
      this.hovered = null;
      this.onHover?.(null);
    });
    dom.addEventListener('click', (e) => {
      if (this.cameraCtl.consumeDrag()) return;
      this.setPointer(e);
      const hit = this.pick();
      if (hit) this.onClick?.(hit.pick, { x: e.clientX, y: e.clientY }, hit.object);
    });
    window.addEventListener('resize', () => this.resize());
  }

  setPointer(e) {
    const rect = this.renderer.domElement.getBoundingClientRect();
    this.pointer.set(((e.clientX - rect.left) / rect.width) * 2 - 1, -((e.clientY - rect.top) / rect.height) * 2 + 1);
    this.pointerPx = { x: e.clientX, y: e.clientY };
  }

  /** Co jest pod kursorem? Zwraca { pick, object } albo null. */
  pick() {
    this.raycaster.setFromCamera(this.pointer, this.camera);
    const targets = [...this.hens.pickables, ...this.world.pickables, ...this.villagers.pickables];
    const hits = this.raycaster.intersectObjects(targets, true);
    for (const h of hits) {
      for (let o = h.object; o; o = o.parent) {
        if (o.userData.pick && o.visible !== false) return { pick: o.userData.pick, object: o };
      }
    }
    return null;
  }

  resize() {
    const w = this.container.clientWidth;
    const h = this.container.clientHeight;
    this.camera.aspect = w / h;
    this.camera.updateProjectionMatrix();
    this.renderer.setSize(w, h);
  }

  /** Pozycja obiektu na ekranie (piksele) – do efektów w HTML i samouczka. */
  screenPos(what) {
    let p;
    if (what === 'shop') p = new THREE.Vector3(SHOP.x, 2.8, SHOP.z + 1);
    else if (what?.startsWith?.('coop')) {
      const ref = this.world.coops[what];
      p = ref.object.position.clone().add(new THREE.Vector3(1, 1.5, 0));
    } else if (what?.startsWith?.('nest:')) {
      const ref = this.world.coops[what.slice(5)];
      p = ref.nest.getWorldPosition(new THREE.Vector3()).add(new THREE.Vector3(0, 0.4, 0));
    } else if (what?.startsWith?.('hen')) {
      const a = this.hens.get(what);
      if (!a) return null;
      p = a.pos.clone().add(new THREE.Vector3(0, 0.6, 0));
    } else if (what instanceof THREE.Vector3) p = what.clone();
    if (!p) return null;
    p.project(this.camera);
    const rect = this.renderer.domElement.getBoundingClientRect();
    return {
      x: rect.left + ((p.x + 1) / 2) * rect.width,
      y: rect.top + ((1 - p.y) / 2) * rect.height,
      visible: p.z < 1 && Math.abs(p.x) < 1.05 && Math.abs(p.y) < 1.05,
    };
  }

  focusOn(what, distance = 32) {
    if (what === 'shop') this.cameraCtl.flyTo(new THREE.Vector3(SHOP.x, 0, SHOP.z + 2), distance);
    else if (this.world.coops[what]) this.cameraCtl.flyTo(this.world.coops[what].object.position.clone().add(new THREE.Vector3(0, 0, 4)), distance);
  }

  /** Nowy stan gry (nowa gra / wczytanie) – odtwarzamy kury od zera. */
  reset(state, data) {
    this.hens.clear();
    for (const v of Object.values(this.coopVisuals)) {
      v.shownEggs = -1;
      v.badgeCount = -1;
    }
    this.syncHens(state, data);
  }

  syncHens(state, data, popIds) {
    const minute = state.time.minute;
    this.hens.sync(state, { daytime: isDaytimeForHens(minute, data) }, { popIds });
  }

  /** Zdarzenia z symulacji → efekty na ekranie. */
  handleEvent(e, state, data) {
    switch (e.type) {
      case 'henAte':
        this.hens.onHenAte(e.henId);
        break;
      case 'henBought':
        this.syncHens(state, data, new Set([e.henId]));
        break;
      case 'eggLaid': {
        const ref = this.world.coops[e.coopId];
        if (ref) this.effects.sparkle(ref.nest.getWorldPosition(new THREE.Vector3()).add(new THREE.Vector3(0, 0.4, 0)), 8, 0xfff2c0);
        break;
      }
      default:
    }
  }

  updateCoops(state, data, hour, daytime) {
    for (const coop of state.coops) {
      const v = this.coopVisuals[coop.id];
      const ref = this.world.coops[coop.id];
      if (!v || !ref) continue;
      const n = coop.nest.length;
      if (n !== v.shownEggs) {
        v.eggs.forEach((egg, i) => {
          const show = i < n;
          if (show && !egg.visible && v.shownEggs >= 0) egg.userData.pop = 0;
          egg.visible = show;
        });
        v.shownEggs = n;
      }
      for (const egg of v.eggs) {
        if (egg.userData.pop < 1) {
          egg.userData.pop = Math.min(1, egg.userData.pop + 1 / 30);
          const t = egg.userData.pop;
          egg.scale.setScalar(1 + Math.sin(t * Math.PI) * 0.6 - (1 - t) * 0.5);
        } else egg.scale.setScalar(1);
      }
      if (n !== v.badgeCount) {
        if (n > 0) v.badge.userData.draw('eggs', n);
        v.badgeCount = n;
      }
      v.badge.visible = n > 0;
      // plakietki mają podobną wielkość na ekranie niezależnie od przybliżenia
      const k = Math.min(1.6, Math.max(0.35, this.cameraCtl.distance * 0.035));
      v.badge.scale.set(1.6 * k, 0.8 * k, 1);
      v.feedBadge.scale.set(1.2 * k, 0.6 * k, 1);
      v.badge.position.y = ref.object.position.y + 3.9 + Math.sin(this.time * 2.5) * 0.12;
      // karmnik
      const cap = data.buildings[coop.type].feederCapacityPortions;
      const fill = ref.feeder.userData.fill;
      fill.visible = coop.feeder > 0;
      fill.scale.y = Math.max(0.08, coop.feeder / cap);
      v.feedBadge.visible = coop.feeder <= 0 && daytime && state.hens.some((h) => h.coopId === coop.id);
      v.feedBadge.position.y = ref.feederPos.y + 1.3 + Math.sin(this.time * 3) * 0.1;
    }
  }

  /**
   * Jedna klatka.
   * @param dt     czas od poprzedniej klatki (s)
   * @param frame  { state, data, minute (z ułamkiem), speed }
   */
  update(dt, { state, data, minute, speed }) {
    this.time += dt;
    windUniforms.uTime.value = this.time;
    const hour = hourOf(minute, data);
    const daytime = isDaytimeForHens(minute, data);

    this.cameraCtl.update(dt);
    const viewSize = this.cameraCtl.distance * 0.75;
    this.dayNight.update(hour, this.cameraCtl.target, viewSize);
    this.world.terrain.update(dt);
    this.effects.update(dt, this.dayNight.nightFactor, speed);
    for (const c of this.world.cloths) c.rotation.x = Math.sin(this.time * 2 + c.position.x) * 0.15;

    const feederOf = (coopId) => state.coops.find((c) => c.id === coopId)?.feeder ?? 0;
    this.hens.update(dt, state, { daytime, hour, wakeHour: data.balance.hens.wakeHour, sleepHour: data.balance.hens.sleepHour, feederOf }, (h) => isHenSad(h, data));
    this.villagers.update(dt, hour);
    this.updateCoops(state, data, hour, daytime);
    this.shopMarker.position.y = 9.3 + Math.sin(this.time * 2) * 0.25;
    this.shopMarker.visible = this.cameraCtl.distance > 12;

    // co jakiś czas sprawdzamy ponownie, co jest pod kursorem (kamera i kury się ruszają)
    this.hoverTimer = (this.hoverTimer ?? 0) - dt;
    if (this.hoverTimer <= 0 && this.hovered !== undefined) {
      this.hoverTimer = 0.15;
      this.hoverDirty = this.pointerInside;
    }
    if (this.hoverDirty && !this.cameraCtl.drag?.moved) {
      this.hoverDirty = false;
      const hit = this.pick();
      const pick = hit?.pick ?? null;
      this.hovered = pick;
      this.renderer.domElement.style.cursor = pick && ['coop', 'shop', 'hen'].includes(pick.type) ? 'pointer' : '';
      this.onHover?.(pick, this.pointerPx);
    }

    this.renderer.render(this.scene, this.camera);
  }
}
