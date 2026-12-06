// Kamera „dioramy”: patrzy z góry pod kątem ok. 40°, wąski kąt widzenia (FOV 30°).
// Sterowanie: przeciąganie lewym przyciskiem / WASD / strzałki – przesuwanie,
// kółko myszy – płynny zoom (w stronę kursora), Q/E – obrót o 90°.
// Tablet: jeden palec – przesuwanie, dwa palce – szczypanie (zoom), przesuwanie i obrót (skręt palców).
import * as THREE from 'three';
import { damp, angleDamp, smoothstep, lerp } from './rand.js';
import { MAP } from './layout.js';

const MIN_DIST = 4.5;
const MAX_DIST = 300;
const DRAG_THRESHOLD = 6; // px – mniejszy ruch to kliknięcie, nie przeciąganie
const LONG_PRESS_MS = 550; // przytrzymanie palca dłużej = podpowiedź (zamiast najechania myszą)

export class CameraController {
  constructor(camera, dom, { target = new THREE.Vector3(18, 0, 18), distance = 48 } = {}) {
    this.camera = camera;
    this.dom = dom;
    this.target = target.clone();
    this.targetGoal = target.clone();
    this.distance = distance;
    this.distanceGoal = distance;
    this.yaw = Math.PI / 4;
    this.yawGoal = this.yaw;
    this.home = { target: target.clone(), distance }; // widok startowy – powrót, gdy kamera „zgubi się” (NaN)
    this.keys = new Set();
    this.plane = new THREE.Plane(new THREE.Vector3(0, 1, 0), 0);
    this.raycaster = new THREE.Raycaster();
    this.drag = null;
    this.wasDrag = false;
    this.enabled = true;
    this.follow = null; // obiekt, za którym kamera może podążać
    this.touches = new Map(); // pointerId → { x, y } – palce na ekranie
    this.pinch = null;
    this.onLongPress = null; // (x, y) → podpowiedź po przytrzymaniu palca (ustawia gra)
    this.dragHook = null; // { start(x, y) → bool, move(x, y), end() } – np. przeciąganie podglądu budowy palcem
    this.longPress = null;
    // czym gracz ostatnio dotknął ekranu (mysz / palec / rysik) – także przycisków interfejsu
    this.lastPointerType = typeof matchMedia === 'function' && matchMedia('(pointer: coarse)').matches ? 'touch' : 'mouse';
    window.addEventListener('pointerdown', (e) => (this.lastPointerType = e.pointerType || 'mouse'), true);

    dom.addEventListener('pointerdown', (e) => this.onPointerDown(e));
    window.addEventListener('pointermove', (e) => this.onPointerMove(e));
    window.addEventListener('pointerup', (e) => this.onPointerUp(e));
    window.addEventListener('pointercancel', (e) => this.onPointerUp(e));
    dom.addEventListener('wheel', (e) => this.onWheel(e), { passive: false });
    window.addEventListener('keydown', (e) => this.onKey(e, true));
    window.addEventListener('keyup', (e) => this.onKey(e, false));
    window.addEventListener('blur', () => {
      this.keys.clear();
      this.resetGestures();
    });
    // karta w tle / gest systemowy (pasek Docka, przełączanie aplikacji): przeglądarka potrafi nie wysłać
    // pointerup ani pointercancel – zapominamy wtedy wszystkie palce, żeby żaden „nie wisiał”
    document.addEventListener('visibilitychange', () => document.hidden && this.resetGestures());
    window.addEventListener('pagehide', () => this.resetGestures());
    this.apply();
  }

  /** Kąt nachylenia: ok. 40° z daleka, trochę niżej przy zbliżeniu (ładniej widać kury). */
  pitchFor(distance) {
    return THREE.MathUtils.degToRad(lerp(24, 41, smoothstep(5, 55, distance)));
  }

  apply() {
    const pitch = this.pitchFor(this.distance);
    const c = this.camera;
    c.position.set(
      this.target.x + Math.cos(pitch) * Math.sin(this.yaw) * this.distance,
      this.target.y + Math.sin(pitch) * this.distance,
      this.target.z + Math.cos(pitch) * Math.cos(this.yaw) * this.distance,
    );
    c.lookAt(this.target);
    c.updateMatrixWorld();
  }

  groundPoint(clientX, clientY, out = new THREE.Vector3()) {
    const rect = this.dom.getBoundingClientRect();
    const ndc = new THREE.Vector2(((clientX - rect.left) / rect.width) * 2 - 1, -((clientY - rect.top) / rect.height) * 2 + 1);
    this.raycaster.setFromCamera(ndc, this.camera);
    return this.raycaster.ray.intersectPlane(this.plane, out);
  }

  clampTarget(v) {
    const L = MAP.cameraLimit;
    v.x = THREE.MathUtils.clamp(v.x, -L, L);
    v.z = THREE.MathUtils.clamp(v.z, -L, L);
    return v;
  }

  /**
   * Zapomina wszystkie palce i przerwane gesty. BŁĄD Z TABLETU (etap 4.2): gdy przeglądarka nie wysłała
   * pointerup/pointercancel dla jednego palca, zostawał on na liście `touches` na zawsze – każde następne
   * stuknięcie było liczone jako gest DWOMA palcami (szczypanie), więc nie dało się kliknąć niczego na mapie.
   */
  resetGestures() {
    this.touches.clear();
    this.pinch = null;
    if (this.drag?.hook) this.dragHook?.end?.();
    this.drag = null;
    this.cancelLongPress();
    this.dom.classList.remove('dragging');
  }

  cancelLongPress() {
    if (this.longPress) clearTimeout(this.longPress.timer);
    this.longPress = null;
  }

  onPointerDown(e) {
    if (!this.enabled || e.button !== 0) return;
    if (e.pointerType === 'touch') {
      // pierwszy palec nowego dotyku (isPrimary) – na ekranie nie ma innych palców, więc stare wpisy to „duchy”
      if (e.isPrimary && this.touches.size) this.resetGestures();
      this.touches.set(e.pointerId, { x: e.clientX, y: e.clientY });
      if (this.touches.size >= 2) {
        // drugi palec: koniec zwykłego przeciągania, zaczyna się gest dwoma palcami (to nie jest „kliknięcie”)
        if (this.drag?.hook) this.dragHook?.end?.();
        this.drag = null;
        this.wasDrag = true;
        this.cancelLongPress();
        this.startPinch();
        return;
      }
      // przytrzymanie palca bez ruchu = podpowiedź; puszczenie potem nie jest kliknięciem
      this.cancelLongPress();
      const lp = { x: e.clientX, y: e.clientY, fired: false };
      lp.timer = setTimeout(() => {
        if (this.longPress !== lp || this.touches.size !== 1) return;
        lp.fired = true;
        this.onLongPress?.(lp.x, lp.y);
      }, LONG_PRESS_MS);
      this.longPress = lp;
    }
    const p = this.groundPoint(e.clientX, e.clientY);
    // palcem po podglądzie budowy: przesuwamy budynek, a nie mapę
    const hook = e.pointerType === 'touch' && this.dragHook?.start(e.clientX, e.clientY);
    this.drag = { x: e.clientX, y: e.clientY, ground: p ? p.clone() : null, moved: false, hook: !!hook };
    this.wasDrag = false;
  }

  /** Stan gestu dwoma palcami: odległość, kąt i środek między palcami. */
  pinchInfo() {
    const [a, b] = [...this.touches.values()];
    const mx = (a.x + b.x) / 2;
    const my = (a.y + b.y) / 2;
    return { dist: Math.max(10, Math.hypot(b.x - a.x, b.y - a.y)), angle: Math.atan2(b.y - a.y, b.x - a.x), mx, my };
  }

  startPinch() {
    const i = this.pinchInfo();
    this.pinch = { ...i, distance: this.distance, yaw: this.yaw, ground: this.groundPoint(i.mx, i.my)?.clone() ?? null };
    this.follow = null;
    this.dom.classList.add('dragging');
  }

  movePinch() {
    const p = this.pinch;
    const i = this.pinchInfo();
    // szczypanie: rozsunięcie palców przybliża
    this.distance = this.distanceGoal = THREE.MathUtils.clamp(p.distance * (p.dist / i.dist), MIN_DIST, MAX_DIST);
    // skręt palców obraca kamerę
    let da = i.angle - p.angle;
    da = Math.atan2(Math.sin(da), Math.cos(da));
    this.yaw = this.yawGoal = p.yaw - da;
    this.apply();
    // przesunięcie: punkt ziemi pod środkiem palców zostaje pod palcami
    if (p.ground) {
      const now = this.groundPoint(i.mx, i.my);
      if (now) {
        const delta = p.ground.clone().sub(now);
        delta.y = 0;
        this.target.add(delta);
        this.clampTarget(this.target);
        this.targetGoal.copy(this.target);
        this.apply();
      }
    }
  }

  onPointerMove(e) {
    if (e.pointerType === 'touch' && this.touches.has(e.pointerId)) {
      this.touches.set(e.pointerId, { x: e.clientX, y: e.clientY });
      if (this.pinch && this.touches.size >= 2) {
        this.movePinch();
        return;
      }
    }
    if (!this.drag) return;
    const threshold = e.pointerType === 'touch' ? DRAG_THRESHOLD * 2 : DRAG_THRESHOLD;
    if (!this.drag.moved && Math.hypot(e.clientX - this.drag.x, e.clientY - this.drag.y) > threshold) {
      this.drag.moved = true;
      this.cancelLongPress();
      if (!this.drag.hook) this.follow = null;
      this.dom.classList.add('dragging');
    }
    if (this.drag.hook) {
      if (this.drag.moved) this.dragHook?.move(e.clientX, e.clientY);
      return;
    }
    if (!this.drag.moved || !this.drag.ground) return;
    const p = this.groundPoint(e.clientX, e.clientY);
    if (!p) return;
    const delta = this.drag.ground.clone().sub(p);
    delta.y = 0;
    this.target.add(delta);
    this.clampTarget(this.target);
    this.targetGoal.copy(this.target);
    this.apply();
  }

  onPointerUp(e) {
    if (e?.pointerType === 'touch') {
      if (this.longPress?.fired) this.wasDrag = true; // po podpowiedzi puszczenie palca nie klika
      this.cancelLongPress();
      this.touches.delete(e.pointerId);
      if (this.pinch) {
        if (this.touches.size < 2) {
          this.pinch = null;
          this.wasDrag = true;
          // został jeden palec – przesuwamy dalej od miejsca, w którym jest
          const rest = [...this.touches.values()][0];
          if (rest) {
            const p = this.groundPoint(rest.x, rest.y);
            this.drag = { x: rest.x, y: rest.y, ground: p ? p.clone() : null, moved: true };
            return;
          }
          this.dom.classList.remove('dragging');
        } else this.startPinch();
        return;
      }
    }
    if (this.drag) this.wasDrag = this.wasDrag || this.drag.moved;
    if (this.drag?.hook) this.dragHook?.end?.();
    this.drag = null;
    this.dom.classList.remove('dragging');
  }

  /** Obrót kamery o ćwierć obrotu (przyciski na tablecie, Q/E na klawiaturze). */
  rotateBy(quarters) {
    this.yawGoal = Math.round(this.yawGoal / (Math.PI / 2)) * (Math.PI / 2) + (quarters * Math.PI) / 2;
  }

  /** Czy ostatnie puszczenie przycisku kończyło przeciąganie (wtedy to nie kliknięcie). */
  consumeDrag() {
    const d = this.wasDrag;
    this.wasDrag = false;
    return d;
  }

  onWheel(e) {
    e.preventDefault();
    if (!this.enabled) return;
    const old = this.distanceGoal;
    const delta = e.deltaMode === 1 ? e.deltaY * 30 : e.deltaY;
    this.distanceGoal = THREE.MathUtils.clamp(old * Math.exp(delta * 0.0013), MIN_DIST, MAX_DIST);
    // przybliżamy w stronę kursora
    const p = this.groundPoint(e.clientX, e.clientY);
    if (p) {
      const k = 1 - this.distanceGoal / old;
      this.targetGoal.add(p.sub(this.targetGoal).multiplyScalar(k));
      this.clampTarget(this.targetGoal);
    }
  }

  onKey(e, down) {
    if (e.target && ['INPUT', 'TEXTAREA'].includes(e.target.tagName)) return;
    const k = e.key.toLowerCase();
    if (down && this.enabled) {
      if (k === 'q') this.rotateBy(-1);
      if (k === 'e') this.rotateBy(1);
    }
    const moveKeys = ['w', 'a', 's', 'd', 'arrowup', 'arrowdown', 'arrowleft', 'arrowright'];
    if (moveKeys.includes(k)) {
      if (down) this.keys.add(k);
      else this.keys.delete(k);
      if (down) e.preventDefault();
    }
  }

  /** Płynny przelot kamery do punktu. */
  flyTo(point, distance) {
    this.targetGoal.set(point.x, Math.max(0, point.y ?? 0), point.z);
    this.clampTarget(this.targetGoal);
    if (distance) this.distanceGoal = distance;
  }

  zoomBy(factor) {
    this.distanceGoal = THREE.MathUtils.clamp(this.distanceGoal * factor, MIN_DIST, MAX_DIST);
  }

  update(dt) {
    if (this.enabled && this.keys.size) {
      const speed = this.distance * 0.9 * dt;
      let fx = 0;
      let fz = 0;
      if (this.keys.has('w') || this.keys.has('arrowup')) fz -= 1;
      if (this.keys.has('s') || this.keys.has('arrowdown')) fz += 1;
      if (this.keys.has('a') || this.keys.has('arrowleft')) fx -= 1;
      if (this.keys.has('d') || this.keys.has('arrowright')) fx += 1;
      // kierunki względem obrotu kamery
      const sin = Math.sin(this.yaw);
      const cos = Math.cos(this.yaw);
      this.targetGoal.y = 0;
      this.targetGoal.x += (fx * cos + fz * sin) * speed;
      this.targetGoal.z += (-fx * sin + fz * cos) * speed;
      this.clampTarget(this.targetGoal);
      this.follow = null;
    }
    if (this.follow) {
      this.targetGoal.set(this.follow.position.x, 0, this.follow.position.z);
    }
    this.distance = damp(this.distance, this.distanceGoal, 8, dt);
    this.yaw = angleDamp(this.yaw, this.yawGoal, 7, dt);
    this.target.x = damp(this.target.x, this.targetGoal.x, 8, dt);
    this.target.z = damp(this.target.z, this.targetGoal.z, 8, dt);
    this.target.y = damp(this.target.y, this.targetGoal.y, 6, dt);
    // bezpiecznik: zła liczba (NaN – np. obiekt śledzony z błędną pozycją) → cały świat znika z kadru;
    // wracamy wtedy do widoku startowego zamiast pokazywać samo niebo
    if (![this.target.x, this.target.y, this.target.z, this.targetGoal.x, this.targetGoal.z, this.distance, this.distanceGoal, this.yaw, this.yawGoal].every(Number.isFinite)) {
      this.follow = null;
      this.target.copy(this.home.target);
      this.targetGoal.copy(this.home.target);
      this.distance = this.distanceGoal = this.home.distance;
      this.yaw = this.yawGoal = Math.PI / 4;
      this.onLost?.();
    }
    this.apply();
  }
}
