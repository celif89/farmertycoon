// Wspólne materiały (cache po kolorze) – mniej obiektów, szybsze rysowanie.
import * as THREE from 'three';

const cache = new Map();

/** Matowy, „płaski” materiał low-poly w danym kolorze. */
export function mat(color, opts = {}) {
  const key = `${color}|${JSON.stringify(opts)}`;
  if (!cache.has(key)) {
    cache.set(key, new THREE.MeshLambertMaterial({ color, flatShading: true, ...opts }));
  }
  return cache.get(key);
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
