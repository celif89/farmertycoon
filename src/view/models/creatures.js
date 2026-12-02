// Kury i mieszkańcy – modele z ruchomymi częściami (do animacji).
import * as THREE from 'three';
import { PALETTE } from '../palette.js';
import { mat } from '../materials.js';
import { registerModel } from './registry.js';
import { mergeStatic } from '../merge.js';

/** Scala drobne bryły wewnątrz każdej ruchomej części (mniej wywołań rysowania). */
function compact(root) {
  for (const g of [root, ...Object.values(root.userData.parts).filter((p) => p?.isObject3D)]) mergeStatic(g, { shallow: true, receiveShadow: false });
  return root;
}

function part(geo, color, parent, x = 0, y = 0, z = 0) {
  const m = new THREE.Mesh(geo, mat(color));
  m.position.set(x, y, z);
  m.castShadow = true;
  parent.add(m);
  return m;
}

/**
 * Kura (patrzy w +Z). Zwraca grupę z userData.parts: body, head, wingL, wingR, legL, legR, tail.
 * @param variant 'white' | 'brown' | 'speckled' | 'ginger' | 'black'
 */
export function makeHen({ variant = 'white' } = {}) {
  const colors = PALETTE.hen[variant] ?? PALETTE.hen.white;
  const root = new THREE.Group();
  const legH = 0.17;

  const body = new THREE.Group();
  body.position.y = legH + 0.12;
  root.add(body);
  const torso = part(new THREE.IcosahedronGeometry(0.16, 1), colors.body, body);
  torso.scale.set(0.95, 0.85, 1.25);
  // pierś wysunięta do przodu
  part(new THREE.IcosahedronGeometry(0.11, 0), colors.body, body, 0, 0.03, 0.12).scale.set(1, 1, 0.9);
  // ogon z dwóch stożków
  const tail = new THREE.Group();
  tail.position.set(0, 0.06, -0.16);
  body.add(tail);
  const t1 = part(new THREE.ConeGeometry(0.075, 0.24, 5), colors.tail, tail, 0, 0.09, -0.02);
  t1.rotation.x = -0.55;
  const t2 = part(new THREE.ConeGeometry(0.055, 0.2, 5), colors.tail, tail, 0, 0.05, -0.07);
  t2.rotation.x = -1.0;
  // skrzydła (oś obrotu u góry)
  const wings = [-1, 1].map((s) => {
    const pivot = new THREE.Group();
    pivot.position.set(s * 0.135, 0.06, 0);
    body.add(pivot);
    const w = part(new THREE.IcosahedronGeometry(0.1, 0), colors.wing, pivot, s * 0.01, -0.05, -0.02);
    w.scale.set(0.35, 0.75, 1.25);
    return pivot;
  });
  if (variant === 'speckled') {
    for (let i = 0; i < 9; i++) {
      const a = i * 2.4;
      const sp = part(new THREE.IcosahedronGeometry(0.028, 0), 0x5a5650, body, Math.cos(a) * 0.14, Math.sin(i * 1.3) * 0.08, Math.sin(a) * 0.17);
      sp.castShadow = false;
    }
  }
  // głowa
  const head = new THREE.Group();
  head.position.set(0, 0.13, 0.15);
  body.add(head);
  part(new THREE.IcosahedronGeometry(0.08, 1), colors.body, head, 0, 0.04, 0.02);
  const beak = part(new THREE.ConeGeometry(0.032, 0.08, 4), PALETTE.beak, head, 0, 0.03, 0.12);
  beak.rotation.x = Math.PI / 2;
  for (let i = 0; i < 3; i++) part(new THREE.BoxGeometry(0.022, 0.05 + (i === 1 ? 0.02 : 0), 0.04), PALETTE.comb, head, 0, 0.12 + (i === 1 ? 0.01 : 0), -0.02 + i * 0.04);
  part(new THREE.IcosahedronGeometry(0.025, 0), PALETTE.comb, head, 0, -0.03, 0.09).scale.set(0.8, 1.4, 0.8);
  for (const s of [-1, 1]) part(new THREE.IcosahedronGeometry(0.016, 0), PALETTE.eye, head, s * 0.062, 0.06, 0.07).castShadow = false;

  // nóżki (oś obrotu w biodrze)
  const legs = [-1, 1].map((s) => {
    const pivot = new THREE.Group();
    pivot.position.set(s * 0.06, legH + 0.02, 0);
    root.add(pivot);
    const leg = part(new THREE.CylinderGeometry(0.014, 0.014, legH, 4), PALETTE.legs, pivot, 0, -legH / 2, 0);
    leg.castShadow = false;
    part(new THREE.BoxGeometry(0.06, 0.015, 0.08), PALETTE.legs, pivot, 0, -legH, 0.02).castShadow = false;
    return pivot;
  });

  root.userData.parts = { body, head, tail, wingL: wings[0], wingR: wings[1], legL: legs[0], legR: legs[1], bodyY: body.position.y };
  return compact(root);
}

/** Mieszkaniec wsi (patrzy w +Z). userData.parts: legL, legR, armL, armR, body, head. */
export function makeVillager({ seed = 0 } = {}) {
  const pickC = (arr, k) => arr[(seed * 7 + k * 13) % arr.length];
  const root = new THREE.Group();
  const skin = pickC(PALETTE.skin, 1);
  const coat = pickC(PALETTE.clothes, 2);
  const pants = [0x4a5a7a, 0x6a5a4a, 0x5a5a5a][seed % 3];
  const isWoman = seed % 2 === 0;

  const body = new THREE.Group();
  root.add(body);
  const legs = [-1, 1].map((s) => {
    const pivot = new THREE.Group();
    pivot.position.set(s * 0.1, 0.72, 0);
    body.add(pivot);
    part(new THREE.BoxGeometry(0.13, 0.7, 0.15), isWoman ? skin : pants, pivot, 0, -0.35, 0);
    part(new THREE.BoxGeometry(0.15, 0.1, 0.24), 0x5a4030, pivot, 0, -0.68, 0.04);
    return pivot;
  });
  if (isWoman) {
    // spódnica
    part(new THREE.CylinderGeometry(0.2, 0.34, 0.6, 7), coat, body, 0, 0.75, 0);
    part(new THREE.CylinderGeometry(0.17, 0.2, 0.45, 7), pickC(PALETTE.clothes, 5), body, 0, 1.2, 0);
    // fartuszek
    part(new THREE.BoxGeometry(0.3, 0.45, 0.04), PALETTE.white, body, 0, 0.8, 0.27).rotation.x = -0.18;
  } else {
    part(new THREE.CylinderGeometry(0.2, 0.22, 0.7, 7), coat, body, 0, 1.08, 0);
  }
  const arms = [-1, 1].map((s) => {
    const pivot = new THREE.Group();
    pivot.position.set(s * 0.25, 1.36, 0);
    body.add(pivot);
    part(new THREE.BoxGeometry(0.1, 0.55, 0.12), isWoman ? pickC(PALETTE.clothes, 5) : coat, pivot, 0, -0.27, 0);
    part(new THREE.IcosahedronGeometry(0.06, 0), skin, pivot, 0, -0.57, 0);
    return pivot;
  });
  const head = new THREE.Group();
  head.position.y = 1.58;
  body.add(head);
  part(new THREE.IcosahedronGeometry(0.17, 1), skin, head);
  part(new THREE.IcosahedronGeometry(0.03, 0), 0xe8a080, head, 0, -0.01, 0.17);
  for (const s of [-1, 1]) part(new THREE.IcosahedronGeometry(0.022, 0), PALETTE.eye, head, s * 0.06, 0.03, 0.15).castShadow = false;
  if (isWoman) {
    // chustka na głowie
    const scarf = part(new THREE.SphereGeometry(0.19, 8, 5, 0, Math.PI * 2, 0, Math.PI / 1.8), pickC(PALETTE.flower, 3), head, 0, 0.02, -0.01);
    scarf.rotation.x = -0.35;
    part(new THREE.IcosahedronGeometry(0.05, 0), pickC(PALETTE.flower, 3), head, 0, -0.14, -0.1);
  } else if (seed % 4 === 1) {
    // kaszkiet
    part(new THREE.CylinderGeometry(0.18, 0.18, 0.08, 8), 0x6a6a5a, head, 0, 0.13, 0);
    part(new THREE.BoxGeometry(0.22, 0.03, 0.14), 0x5a5a4a, head, 0, 0.1, 0.16);
  } else {
    // słomkowy kapelusz
    part(new THREE.CylinderGeometry(0.3, 0.3, 0.03, 10), PALETTE.straw, head, 0, 0.11, 0);
    part(new THREE.CylinderGeometry(0.15, 0.17, 0.14, 8), PALETTE.straw, head, 0, 0.18, 0);
    part(new THREE.CylinderGeometry(0.172, 0.172, 0.04, 8), 0xb5543d, head, 0, 0.14, 0);
  }
  root.userData.parts = { body, head, legL: legs[0], legR: legs[1], armL: arms[0], armR: arms[1] };
  return compact(root);
}

registerModel('hen', makeHen);
registerModel('villager', makeVillager);
