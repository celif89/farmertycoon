// Łączenie wielu małych, nieruchomych brył w kilka dużych.
// Zwykłe, matowe materiały „wypiekamy” w kolory wierzchołków – wtedy cały budynek
// (albo cała wieś) rysuje się jednym wywołaniem zamiast dziesiątkami.
// Materiały specjalne (okna świecące nocą, szyldy z teksturą, przezroczyste) zostają osobno.
import * as THREE from 'three';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';
import { patchMaterial } from './wind.js';

const bakedCache = new Map();

/** Czy materiał można zamienić na kolor wierzchołków. */
function isPlain(m) {
  return m.isMeshLambertMaterial && !m.map && !m.transparent && !m.vertexColors && m.emissive.getHex() === 0 && m.visible !== false;
}

function bakedMaterial(src) {
  const patch = src.userData.patch ?? {};
  const key = `${JSON.stringify(patch)}|${src.side}|${src.polygonOffset}|${src.polygonOffsetFactor}`;
  if (!bakedCache.has(key)) {
    const m = new THREE.MeshLambertMaterial({ vertexColors: true, flatShading: true, side: src.side, polygonOffset: src.polygonOffset, polygonOffsetFactor: src.polygonOffsetFactor, polygonOffsetUnits: src.polygonOffsetUnits });
    if (Object.keys(patch).length) patchMaterial(m, patch);
    bakedCache.set(key, m);
  }
  return bakedCache.get(key);
}

const color = new THREE.Color();

/**
 * @param shallow true – scalamy tylko bezpośrednie dzieci (gdy wewnątrz są ruchome części, np. głowa kury)
 */
export function mergeStatic(root, { castShadow = true, receiveShadow = true, shallow = false } = {}) {
  root.updateMatrixWorld(true);
  const inverse = new THREE.Matrix4().copy(root.matrixWorld).invert();
  const groups = new Map(); // klucz → { material, geos }
  const toRemove = [];
  const visit = shallow ? (fn) => root.children.forEach(fn) : (fn) => root.traverse(fn);
  visit((obj) => {
    if (!obj.isMesh || obj.userData.keep || obj.isInstancedMesh || Array.isArray(obj.material)) return;
    for (let p = obj.parent; p && p !== root; p = p.parent) if (p.userData.keep) return;
    let geo = obj.geometry.index ? obj.geometry.toNonIndexed() : obj.geometry.clone();
    for (const name of Object.keys(geo.attributes)) if (!['position', 'normal', 'uv'].includes(name)) geo.deleteAttribute(name);
    if (!geo.attributes.uv) geo.setAttribute('uv', new THREE.Float32BufferAttribute(new Float32Array(geo.attributes.position.count * 2), 2));
    if (!geo.attributes.normal) geo.computeVertexNormals();
    geo.applyMatrix4(new THREE.Matrix4().multiplyMatrices(inverse, obj.matrixWorld));
    let material = obj.material;
    let key = material.uuid;
    if (isPlain(material)) {
      color.copy(material.color);
      const n = geo.attributes.position.count;
      const arr = new Float32Array(n * 3);
      for (let i = 0; i < n; i++) color.toArray(arr, i * 3);
      geo.setAttribute('color', new THREE.BufferAttribute(arr, 3));
      material = bakedMaterial(material);
      key = material.uuid;
    }
    if (!groups.has(key)) groups.set(key, { material, geos: [] });
    groups.get(key).geos.push(geo);
    toRemove.push(obj);
  });
  for (const obj of toRemove) obj.parent.remove(obj);
  const merged = new THREE.Group();
  merged.name = 'merged';
  for (const { material, geos } of groups.values()) {
    // wszystkie geometrie w grupie muszą mieć te same atrybuty
    const withColor = geos.some((g) => g.attributes.color);
    if (withColor) for (const g of geos) if (!g.attributes.color) g.setAttribute('color', new THREE.BufferAttribute(new Float32Array(g.attributes.position.count * 3).fill(1), 3));
    const mesh = new THREE.Mesh(mergeGeometries(geos, false), material);
    mesh.castShadow = castShadow;
    mesh.receiveShadow = receiveShadow;
    merged.add(mesh);
  }
  root.add(merged);
  return root;
}
