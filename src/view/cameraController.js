// Kamera „dioramy”: patrzy z góry pod kątem ok. 40°, wąski kąt widzenia (FOV 30°).
// Sterowanie: przeciąganie lewym przyciskiem / WASD / strzałki – przesuwanie,
// kółko myszy – płynny zoom (w stronę kursora), Q/E – obrót o 90°.
import * as THREE from 'three';
import { damp, angleDamp, smoothstep, lerp } from './rand.js';
import { MAP } from './layout.js';

const MIN_DIST = 4.5;
const MAX_DIST = 300;
const DRAG_THRESHOLD = 6; // px – mniejszy ruch to kliknięcie, nie przeciąganie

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
    this.keys = new Set();
    this.plane = new THREE.Plane(new THREE.Vector3(0, 1, 0), 0);
    this.raycaster = new THREE.Raycaster();
    this.drag = null;
    this.wasDrag = false;
    this.enabled = true;
    this.follow = null; // obiekt, za którym kamera może podążać

    dom.addEventListener('pointerdown', (e) => this.onPointerDown(e));
    window.addEventListener('pointermove', (e) => this.onPointerMove(e));
    window.addEventListener('pointerup', (e) => this.onPointerUp(e));
    dom.addEventListener('wheel', (e) => this.onWheel(e), { passive: false });
    window.addEventListener('keydown', (e) => this.onKey(e, true));
    window.addEventListener('keyup', (e) => this.onKey(e, false));
    window.addEventListener('blur', () => this.keys.clear());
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

  onPointerDown(e) {
    if (!this.enabled || e.button !== 0) return;
    const p = this.groundPoint(e.clientX, e.clientY);
    this.drag = { x: e.clientX, y: e.clientY, ground: p ? p.clone() : null, moved: false };
    this.wasDrag = false;
  }

  onPointerMove(e) {
    if (!this.drag) return;
    if (!this.drag.moved && Math.hypot(e.clientX - this.drag.x, e.clientY - this.drag.y) > DRAG_THRESHOLD) {
      this.drag.moved = true;
      this.follow = null;
      this.dom.classList.add('dragging');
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

  onPointerUp() {
    if (this.drag) this.wasDrag = this.drag.moved;
    this.drag = null;
    this.dom.classList.remove('dragging');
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
      if (k === 'q') this.yawGoal -= Math.PI / 2;
      if (k === 'e') this.yawGoal += Math.PI / 2;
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
    this.apply();
  }
}
