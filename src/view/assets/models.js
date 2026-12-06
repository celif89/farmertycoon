// Wspólny loader modeli 3D z plików .glb (glTF 2.0).
// Każdy plik z src/data/models.json wczytujemy RAZ przed startem gry (cache), a potem tylko klonujemy.
// Model ze szkieletem (krowa) klonujemy przez SkeletonUtils.clone – zwykły .clone() psuje animację.
// Geometria i materiały są współdzielone między wszystkimi klonami (klonuje się tylko szkielet i węzły).
// Brak pliku albo błąd = ostrzeżenie w konsoli i gra używa modelu zastępczego z brył (nie wywraca się).
import * as THREE from 'three';
import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';
import { clone as cloneSkinned } from 'three/addons/utils/SkeletonUtils.js';
import modelsData from '../../data/models.json' with { type: 'json' };

const cache = new Map(); // nazwa → { scene, animations, clips } | null (nie udało się)

/** Adres pliku – działa lokalnie (/) i na GitHub Pages (/farmertycoon/). */
export function modelUrl(file) {
  return `${import.meta.env.BASE_URL}${file}`;
}

/** Lista modeli z pliku danych (bez pól z opisem). */
export function modelEntries() {
  return Object.entries(modelsData).filter(([k, v]) => !k.startsWith('_') && v && typeof v === 'object' && v.file);
}

export function modelDef(name) {
  return modelsData[name] ?? null;
}

/**
 * Materiały z pliku → Lambert (jak reszta sceny: tańsze, tak samo ciemnieją w nocy).
 * Kolor i dwustronność zostają; materiał bez koloru (np. „błysk” w oku) dostaje biały.
 */
function toSceneMaterial(m) {
  if (!m || m.isMeshLambertMaterial) return m;
  const out = new THREE.MeshLambertMaterial({
    name: m.name,
    color: m.color ? m.color.clone() : new THREE.Color(0xffffff),
    side: m.side,
    transparent: m.transparent,
    opacity: m.opacity,
  });
  if (m.emissive) out.emissive.copy(m.emissive);
  m.dispose();
  return out;
}

function prepare(gltf) {
  const swapped = new Map();
  gltf.scene.traverse((o) => {
    if (!o.isMesh) return;
    // bryła z pliku jest wspólna dla wszystkich klonów (krowy) – sprzątanie po jednej krowie jej nie zwalnia (view/dispose.js)
    o.geometry.userData.shared = true;
    o.castShadow = true;
    o.receiveShadow = false; // własny cień na skinowanym modelu daje „schodki”
    const swap = (m) => {
      if (!swapped.has(m)) swapped.set(m, toSceneMaterial(m));
      return swapped.get(m);
    };
    o.material = Array.isArray(o.material) ? o.material.map(swap) : swap(o.material);
  });
  const clips = new Map(gltf.animations.map((c) => [c.name, c]));
  return { scene: gltf.scene, animations: gltf.animations, clips };
}

/**
 * Wczytuje wszystkie modele z models.json (raz). onProgress(0..1) – do paska „Ładowanie…”.
 * Zawsze kończy się sukcesem: modele, których nie da się wczytać, zostają jako null.
 */
export async function preloadModels(onProgress = () => {}) {
  const entries = modelEntries().filter(([name]) => !cache.has(name));
  if (!entries.length) {
    onProgress(1);
    return;
  }
  const loader = new GLTFLoader();
  const progress = new Map(entries.map(([name]) => [name, 0]));
  const report = () => onProgress([...progress.values()].reduce((a, b) => a + b, 0) / entries.length);
  await Promise.all(entries.map(async ([name, def]) => {
    const url = modelUrl(def.file);
    try {
      const gltf = await loader.loadAsync(url, (e) => {
        if (e.lengthComputable && e.total) progress.set(name, e.loaded / e.total);
        report();
      });
      const model = prepare(gltf);
      for (const clip of Object.values(def.clips ?? {})) {
        if (!model.clips.has(clip)) console.warn(`[modele] ${def.file}: brak klipu animacji „${clip}” – ta czynność będzie bez animacji.`);
      }
      cache.set(name, model);
    } catch (err) {
      console.warn(`[modele] Nie udało się wczytać ${url} – używam modelu zastępczego z brył.`, err?.message ?? err);
      cache.set(name, null);
    }
    progress.set(name, 1);
    report();
  }));
}

/** Czy model z pliku jest gotowy (wczytany bez błędu). */
export function hasLoadedModel(name) {
  return Boolean(cache.get(name));
}

/**
 * Nowa instancja modelu: klon sceny (ze szkieletem) + klipy animacji.
 * Zwraca null, gdy pliku nie wczytano – wtedy wołający używa modelu z brył.
 */
export function instantiateModel(name) {
  const model = cache.get(name);
  if (!model) return null;
  return { object: cloneSkinned(model.scene), clips: model.clips };
}
