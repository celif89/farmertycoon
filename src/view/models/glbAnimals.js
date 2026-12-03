// Zwierzęta z plików .glb (na razie krowa). Gdy pliku nie wczytano, fabryka zwraca null
// i rejestr modeli używa starego modelu z brył (makeCow w farm.js).
import * as THREE from 'three';
import { instantiateModel, modelDef } from '../assets/models.js';
import { ModelAnimator } from '../assets/animator.js';
import livestockData from '../../data/livestock.json' with { type: 'json' };

// materiały w kolorach rasy – tworzone raz na rasę i współdzielone przez wszystkie krowy tej rasy
const breedMaterials = new Map(); // `${model}|${breed}` → Map(materiał z pliku → materiał rasy)

function breedColors(breed) {
  const look = livestockData.breeds[breed]?.colors;
  if (!look) return null;
  const body = new THREE.Color(look.body);
  let spots = look.spots ? new THREE.Color(look.spots) : null;
  // łaty jasne (albo brak łat) – ciemne elementy dostają przyciemniony kolor ciała (oczy zostają ciemne)
  if (!spots || spots.getHSL({}).l > 0.4) spots = body.clone().multiplyScalar(0.3);
  return { body, spots };
}

function applyBreed(object, name, def, breed) {
  if (!breed || (def.keepColorsFor ?? []).includes(breed)) return;
  const colors = breedColors(breed);
  if (!colors) return;
  const key = `${name}|${breed}`;
  if (!breedMaterials.has(key)) breedMaterials.set(key, new Map());
  const cache = breedMaterials.get(key);
  const roles = { [def.materials?.body]: colors.body, [def.materials?.spots]: colors.spots };
  const swap = (m) => {
    const color = roles[m.name];
    if (!color) return m;
    if (!cache.has(m)) {
      const t = m.clone();
      t.color.copy(color);
      cache.set(m, t);
    }
    return cache.get(m);
  };
  object.traverse((o) => {
    if (o.isMesh) o.material = Array.isArray(o.material) ? o.material.map(swap) : swap(o.material);
  });
}

/** Krowa z pliku krowa.glb (cielę – mniejsza, byk – większy). null = brak pliku. */
export function makeGlbCow({ breed = 'holstein', calf = false, bull = false } = {}) {
  const inst = instantiateModel('cow');
  if (!inst) return null;
  const def = modelDef('cow');
  const scale = def.scale * (calf ? def.calfScale : bull ? def.bullScale : 1);
  inst.object.scale.setScalar(scale);
  applyBreed(inst.object, 'cow', def, breed);
  // opakowanie: widok ustawia pozycję i obrót opakowania, a animacje ruszają kośćmi w środku
  const root = new THREE.Group();
  root.add(inst.object);
  root.userData.anim = new ModelAnimator(inst.object, inst.clips, def, scale);
  root.userData.glb = true;
  return root;
}
