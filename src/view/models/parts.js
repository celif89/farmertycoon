// Proste klocki do budowania modeli low-poly.
import * as THREE from 'three';
import { mat } from '../materials.js';

/** Prostopadłościan z cieniem. Pozycja (x, y, z) to środek. */
export function box(parent, w, h, d, color, x = 0, y = 0, z = 0, material) {
  const m = new THREE.Mesh(new THREE.BoxGeometry(w, h, d), material ?? mat(color));
  m.position.set(x, y, z);
  m.castShadow = true;
  m.receiveShadow = true;
  parent.add(m);
  return m;
}

export function cyl(parent, rTop, rBottom, h, color, x = 0, y = 0, z = 0, seg = 6, material) {
  const m = new THREE.Mesh(new THREE.CylinderGeometry(rTop, rBottom, h, seg), material ?? mat(color));
  m.position.set(x, y, z);
  m.castShadow = true;
  m.receiveShadow = true;
  parent.add(m);
  return m;
}

/** Trójkątny szczyt (ściana pod dachem). Grzbiet wzdłuż osi X, szerokość w (X), głębokość d (Z). */
export function gableGeometry(w, d, rh) {
  const shape = new THREE.Shape();
  shape.moveTo(-d / 2, 0);
  shape.lineTo(d / 2, 0);
  shape.lineTo(0, rh);
  shape.closePath();
  const geo = new THREE.ExtrudeGeometry(shape, { depth: w, bevelEnabled: false });
  geo.rotateY(Math.PI / 2);
  geo.translate(-w / 2, 0, 0);
  return geo;
}

/**
 * Dwuspadowy dach z dwóch grubych płyt (wygląda jak zabawka).
 * Grzbiet wzdłuż X. Zwraca grupę; y=0 to wysokość okapu.
 */
export function gableRoof(w, d, rh, color, { overhang = 0.35, thickness = 0.22, ridgeColor } = {}) {
  const g = new THREE.Group();
  const half = d / 2;
  const slope = Math.hypot(half, rh);
  const theta = Math.atan2(rh, half);
  const len = slope + overhang;
  for (const s of [1, -1]) {
    const slab = new THREE.Mesh(new THREE.BoxGeometry(w + overhang * 2, thickness, len), mat(color));
    // środek płyty: połowa zbocza przesunięta w dół o połowę okapu i na zewnątrz o połowę grubości
    const dz = Math.cos(theta);
    const dy = -Math.sin(theta);
    const midZ = half / 2 + (dz * overhang) / 2;
    const midY = rh / 2 + (dy * overhang) / 2;
    slab.position.set(0, midY + Math.cos(theta) * thickness * 0.5, s * (midZ + Math.sin(theta) * thickness * 0.5));
    slab.rotation.x = s * theta;
    slab.castShadow = true;
    slab.receiveShadow = true;
    g.add(slab);
  }
  const ridge = new THREE.Mesh(new THREE.BoxGeometry(w + overhang * 2 + 0.05, 0.18, 0.3), mat(ridgeColor ?? color));
  ridge.position.y = rh + thickness * 0.9;
  ridge.castShadow = true;
  g.add(ridge);
  return g;
}

/** Tekstura z napisem (szyldy). */
export function textTexture(text, { width = 512, height = 128, bg = '#f7ecd6', fg = '#7d4a2a', font = 'bold 84px Nunito, "Trebuchet MS", sans-serif', border = '#8a5a3c' } = {}) {
  const canvas = document.createElement('canvas');
  canvas.width = width;
  canvas.height = height;
  const ctx = canvas.getContext('2d');
  ctx.fillStyle = bg;
  ctx.fillRect(0, 0, width, height);
  ctx.strokeStyle = border;
  ctx.lineWidth = 12;
  ctx.strokeRect(6, 6, width - 12, height - 12);
  ctx.fillStyle = fg;
  ctx.font = font;
  ctx.textAlign = 'center';
  ctx.textBaseline = 'middle';
  ctx.fillText(text, width / 2, height / 2 + 4);
  const tex = new THREE.CanvasTexture(canvas);
  tex.colorSpace = THREE.SRGBColorSpace;
  tex.anisotropy = 4;
  return tex;
}

/** Tekstura w paski (markiza sklepu). */
export function stripeTexture(c1 = '#e8574a', c2 = '#fbf3e4', stripes = 8) {
  const canvas = document.createElement('canvas');
  canvas.width = 256;
  canvas.height = 16;
  const ctx = canvas.getContext('2d');
  for (let i = 0; i < stripes; i++) {
    ctx.fillStyle = i % 2 ? c2 : c1;
    ctx.fillRect((i * 256) / stripes, 0, 256 / stripes + 1, 16);
  }
  const tex = new THREE.CanvasTexture(canvas);
  tex.colorSpace = THREE.SRGBColorSpace;
  return tex;
}
