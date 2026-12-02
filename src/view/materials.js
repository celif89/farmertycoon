// Wspólne materiały (cache po kolorze) – mniej obiektów, szybsze rysowanie.
// Domyślnie materiał „przyjmuje śnieg” zimą (dachy, płoty). Zwierzęta i ludzie – nie.
import * as THREE from 'three';
import { patchMaterial } from './wind.js';

const cache = new Map();

/** Matowy, „płaski” materiał low-poly w danym kolorze. */
export function mat(color, opts = {}, { snow = 0.85 } = {}) {
  const key = `${color}|${JSON.stringify(opts)}|${snow}`;
  if (!cache.has(key)) {
    const m = new THREE.MeshLambertMaterial({ color, flatShading: true, ...opts });
    if (snow > 0) patchMaterial(m, { snow });
    cache.set(key, m);
  }
  return cache.get(key);
}

/** Materiał bez śniegu (kury, ludziki, okna). */
export function matPlain(color, opts = {}) {
  return mat(color, opts, { snow: 0 });
}

/** Materiał okna – w nocy świeci. Kilka grup okien zapala się o różnych porach. */
export const windowMaterials = [0, 1, 2].map(
  (i) =>
    new THREE.MeshLambertMaterial({
      color: 0x9fc6d8,
      emissive: 0xffc25a,
      emissiveIntensity: 0,
      flatShading: true,
      name: `window${i}`,
    }),
);
