// Animacje modelu z pliku .glb: własny AnimationMixer na każdą sztukę i płynne przenikanie stanów.
// Stany: 'idle' (stoi), 'walk' (idzie), 'eat' (skubie trawę) – nazwy klipów w src/data/models.json.
// Czas animacji podaje widok z czasu GRY (pauza zatrzymuje, ×2/×4 przyspiesza).
import * as THREE from 'three';
import { fx } from '../rand.js';

export class ModelAnimator {
  /**
   * @param {THREE.Object3D} object – klon modelu (z SkeletonUtils.clone)
   * @param {Map<string, THREE.AnimationClip>} clips – klipy z pliku
   * @param {object} def – wpis z models.json (clips, walkSpeed, fade, maxWalkTimeScale)
   * @param {number} scale – skala tej sztuki (dopasowanie kroku do prędkości)
   */
  constructor(object, clips, def, scale = 1) {
    this.mixer = new THREE.AnimationMixer(object);
    this.def = def;
    this.scale = scale;
    this.actions = {};
    for (const [state, clipName] of Object.entries(def.clips ?? {})) {
      const clip = clips.get(clipName);
      if (!clip) continue;
      const action = this.mixer.clipAction(clip);
      action.setLoop(THREE.LoopRepeat, Infinity);
      this.actions[state] = action;
    }
    this.state = null;
    this.set('idle');
  }

  /** Przełącz stan (z przenikaniem). speed – prędkość w m/s czasu animacji (dla chodu). */
  set(state, speed = 0) {
    const next = this.actions[state] ?? this.actions.idle;
    if (!next) return;
    if (state === 'walk') {
      // krok dopasowany do prędkości: klip przy timeScale 1 idzie walkSpeed m/s (dla skali 1)
      const ts = speed / ((this.def.walkSpeed ?? 0.75) * this.scale);
      next.setEffectiveTimeScale(Math.min(this.def.maxWalkTimeScale ?? 6, Math.max(0.3, ts)));
    }
    if (this.state === state) return;
    const prev = this.state ? this.actions[this.state] : null;
    this.state = state;
    next.reset();
    // każda sztuka zaczyna klip w innym miejscu – stado nie rusza się identycznie
    next.time = fx() * next.getClip().duration;
    if (state !== 'walk') next.setEffectiveTimeScale(1);
    next.setEffectiveWeight(1);
    next.play();
    if (prev && prev !== next) prev.crossFadeTo(next, this.def.fade ?? 0.25, false);
  }

  update(dt) {
    if (dt > 0) this.mixer.update(dt);
  }
}
