// Łączenie wielu małych, nieruchomych brył w kilka dużych (po jednej na materiał).
// Dzięki temu karta graficzna rysuje wieś kilkoma wywołaniami zamiast setkami.
import * as THREE from 'three';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';

// shallow: true – scalamy tylko bezpośrednie dzieci (gdy wewnątrz są ruchome części, np. głowa kury).
export function mergeStatic(root, { castShadow = true, receiveShadow = true, shallow = false } = {}) {
  root.updateMatrixWorld(true);
  const inverse = new THREE.Matrix4().copy(root.matrixWorld).invert();
  const byMaterial = new Map();
  const toRemove = [];
  const visit = shallow ? (fn) => root.children.forEach(fn) : (fn) => root.traverse(fn);
  visit((obj) => {
    if (!obj.isMesh || obj.userData.keep || obj.isInstancedMesh || Array.isArray(obj.material)) return;
    let skip = false;
    for (let p = obj.parent; p && p !== root; p = p.parent) if (p.userData.keep) skip = true;
    if (skip) return;
    const geo = obj.geometry.index ? obj.geometry.toNonIndexed() : obj.geometry.clone();
    for (const name of Object.keys(geo.attributes)) if (!['position', 'normal', 'uv'].includes(name)) geo.deleteAttribute(name);
    if (!geo.attributes.uv) geo.setAttribute('uv', new THREE.Float32BufferAttribute(new Float32Array(geo.attributes.position.count * 2), 2));
    if (!geo.attributes.normal) geo.computeVertexNormals();
    geo.applyMatrix4(new THREE.Matrix4().multiplyMatrices(inverse, obj.matrixWorld));
    const key = obj.material.uuid;
    if (!byMaterial.has(key)) byMaterial.set(key, { material: obj.material, geos: [] });
    byMaterial.get(key).geos.push(geo);
    toRemove.push(obj);
  });
  for (const obj of toRemove) obj.parent.remove(obj);
  const merged = new THREE.Group();
  merged.name = 'merged';
  for (const { material, geos } of byMaterial.values()) {
    const mesh = new THREE.Mesh(mergeGeometries(geos, false), material);
    mesh.castShadow = castShadow;
    mesh.receiveShadow = receiveShadow;
    merged.add(mesh);
  }
  root.add(merged);
  return root;
}
