// Kury i mieszkańcy – modele z ruchomymi częściami (do animacji).
import * as THREE from 'three';
import { PALETTE } from '../palette.js';
import { matPlain as mat } from '../materials.js';
import { registerModel } from './registry.js';
import breedsData from '../../data/breeds.json' with { type: 'json' };

const hex = (c) => (typeof c === 'string' ? new THREE.Color(c).getHex() : c);

/** Wygląd rasy (kolory z breeds.json). */
function breedLook(breed, sex) {
  const b = breedsData.breeds[breed] ?? breedsData.breeds.white;
  const c = sex === 'rooster' ? b.rooster : b.hen;
  return { body: hex(c.body), wing: hex(c.wing), tail: hex(c.tail), neck: hex(c.neck ?? c.body), legs: hex(b.legs), crest: !!b.crest, glow: !!b.glow, spots: !!b.spots, rarity: b.rarity };
}

/** Delikatna poświata pod rzadką kurą (kolor rzadkości). */
function rarityRing(root, rarity, scale = 1) {
  const r = breedsData.rarities.find((x) => x.id === rarity);
  if (!r || r.rank === 0) return null;
  const ring = new THREE.Mesh(new THREE.RingGeometry(0.2 * scale, 0.3 * scale, 20), new THREE.MeshBasicMaterial({ color: r.color, transparent: true, opacity: 0.55, depthWrite: false, side: THREE.DoubleSide }));
  ring.rotation.x = -Math.PI / 2;
  ring.position.y = 0.02;
  ring.userData.keep = true;
  ring.userData.rarityRing = true;
  root.add(ring);
  return ring;
}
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
export function makeHen({ breed = 'white', ribbon = null } = {}) {
  const look = breedLook(breed, 'hen');
  const colors = look;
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
  if (look.crest) {
    // czubek na głowie (kokoszka ozdobna)
    for (let i = 0; i < 5; i++) {
      const f = part(new THREE.ConeGeometry(0.03, 0.12, 4), colors.body, body, Math.cos(i * 1.3) * 0.03, 0.28, 0.14 + Math.sin(i * 1.3) * 0.03);
      f.rotation.set(-0.3 + Math.sin(i) * 0.3, 0, Math.cos(i * 1.3) * 0.4);
    }
  }
  if (look.spots) {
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
  // wstążka w kolorze gospodarstwa
  if (ribbon) {
    const band = part(new THREE.TorusGeometry(0.075, 0.018, 4, 10), new THREE.Color(ribbon).getHex(), body, 0, 0.1, 0.13);
    band.rotation.x = Math.PI / 2 + 0.5;
    band.castShadow = false;
  }

  // nóżki (oś obrotu w biodrze)
  const legs = [-1, 1].map((s) => {
    const pivot = new THREE.Group();
    pivot.position.set(s * 0.06, legH + 0.02, 0);
    root.add(pivot);
    const leg = part(new THREE.CylinderGeometry(0.014, 0.014, legH, 4), look.legs, pivot, 0, -legH / 2, 0);
    leg.castShadow = false;
    part(new THREE.BoxGeometry(0.06, 0.015, 0.08), look.legs, pivot, 0, -legH, 0.02).castShadow = false;
    return pivot;
  });

  root.userData.parts = { body, head, tail, wingL: wings[0], wingR: wings[1], legL: legs[0], legR: legs[1], bodyY: body.position.y };
  compact(root);
  rarityRing(root, look.rarity);
  if (look.glow) addGlow(root);
  return root;
}

/** Mieszkaniec wsi (patrzy w +Z). userData.parts: legL, legR, armL, armR, body, head. */
export function makeVillager({ seed = 0, basket = false, woman = null, coatColor = null } = {}) {
  const pickC = (arr, k) => arr[(seed * 7 + k * 13) % arr.length];
  const root = new THREE.Group();
  const skin = pickC(PALETTE.skin, 1);
  const coat = coatColor ? new THREE.Color(coatColor).getHex() : pickC(PALETTE.clothes, 2);
  const pants = [0x4a5a7a, 0x6a5a4a, 0x5a5a5a][seed % 3];
  const isWoman = woman ?? seed % 2 === 0;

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
  if (basket) {
    // wiklinowy koszyk z jajkami w prawej ręce
    const b = new THREE.Group();
    part(new THREE.CylinderGeometry(0.17, 0.13, 0.16, 8), 0xc99a5a, b);
    const handle = part(new THREE.TorusGeometry(0.13, 0.015, 4, 10, Math.PI), 0xa8744c, b, 0, 0.08, 0);
    handle.rotation.y = Math.PI / 2;
    for (let i = 0; i < 4; i++) part(new THREE.IcosahedronGeometry(0.045, 0), 0xf5e2c4, b, -0.06 + (i % 2) * 0.1, 0.09, -0.04 + Math.floor(i / 2) * 0.08).scale.y = 1.25;
    b.position.set(0, -0.72, 0.05);
    arms[1].add(b);
  }
  root.userData.parts = { body, head, legL: legs[0], legR: legs[1], armL: arms[0], armR: arms[1] };
  return compact(root);
}

/** Kogut: większy, wyższy grzebień, długi, kolorowy ogon. */
export function makeRooster({ breed = 'brown', ribbon = null } = {}) {
  const look = breedLook(breed, 'rooster');
  const colors = look;
  const root = new THREE.Group();
  const legH = 0.24;
  const body = new THREE.Group();
  body.position.y = legH + 0.14;
  root.add(body);
  part(new THREE.IcosahedronGeometry(0.18, 1), colors.body, body).scale.set(0.95, 0.9, 1.25);
  part(new THREE.IcosahedronGeometry(0.12, 0), colors.neck, body, 0, 0.1, 0.13).scale.set(1, 1.3, 0.9);
  const tail = new THREE.Group();
  tail.position.set(0, 0.08, -0.17);
  body.add(tail);
  [[-0.6, 0.32, 0x24402f], [-0.95, 0.3, colors.tail], [-0.3, 0.28, 0x6a3a6a]].forEach(([rx, len, c], i) => {
    const f = part(new THREE.ConeGeometry(0.05, len, 4), c, tail, (i - 1) * 0.04, 0.12, -0.05);
    f.rotation.x = rx;
  });
  const wings = [-1, 1].map((s) => {
    const pivot = new THREE.Group();
    pivot.position.set(s * 0.15, 0.06, 0);
    body.add(pivot);
    part(new THREE.IcosahedronGeometry(0.11, 0), colors.wing, pivot, s * 0.01, -0.05, -0.02).scale.set(0.35, 0.75, 1.3);
    return pivot;
  });
  const head = new THREE.Group();
  head.position.set(0, 0.2, 0.17);
  body.add(head);
  part(new THREE.IcosahedronGeometry(0.085, 1), colors.neck, head, 0, 0.04, 0.02);
  part(new THREE.ConeGeometry(0.035, 0.09, 4), PALETTE.beak, head, 0, 0.03, 0.13).rotation.x = Math.PI / 2;
  for (let i = 0; i < 4; i++) part(new THREE.BoxGeometry(0.028, 0.08 + (i % 2) * 0.03, 0.04), PALETTE.comb, head, 0, 0.14, -0.04 + i * 0.04);
  part(new THREE.IcosahedronGeometry(0.035, 0), PALETTE.comb, head, 0, -0.04, 0.09).scale.set(0.8, 1.6, 0.8);
  for (const s of [-1, 1]) part(new THREE.IcosahedronGeometry(0.017, 0), PALETTE.eye, head, s * 0.065, 0.06, 0.07).castShadow = false;
  if (ribbon) {
    const band = part(new THREE.TorusGeometry(0.085, 0.02, 4, 10), new THREE.Color(ribbon).getHex(), body, 0, 0.14, 0.15);
    band.rotation.x = Math.PI / 2 + 0.6;
  }
  const legs = [-1, 1].map((s) => {
    const pivot = new THREE.Group();
    pivot.position.set(s * 0.07, legH + 0.02, 0);
    root.add(pivot);
    part(new THREE.CylinderGeometry(0.017, 0.017, legH, 4), look.legs, pivot, 0, -legH / 2, 0);
    part(new THREE.BoxGeometry(0.07, 0.015, 0.1), look.legs, pivot, 0, -legH, 0.02);
    return pivot;
  });
  root.userData.parts = { body, head, tail, wingL: wings[0], wingR: wings[1], legL: legs[0], legR: legs[1], bodyY: body.position.y };
  compact(root);
  rarityRing(root, look.rarity, 1.2);
  if (look.glow) addGlow(root);
  return root;
}

/** Złota poświata Złotopiórej (błyszczące iskierki wokół). */
function addGlow(root) {
  const g = new THREE.Group();
  const mat = new THREE.MeshBasicMaterial({ color: 0xfff2a8, transparent: true, opacity: 0.85 });
  for (let i = 0; i < 6; i++) {
    const s = new THREE.Mesh(new THREE.OctahedronGeometry(0.025, 0), mat);
    s.position.set(Math.cos(i) * 0.25, 0.25 + (i % 3) * 0.1, Math.sin(i) * 0.25);
    g.add(s);
  }
  g.userData.keep = true;
  g.userData.glow = true;
  root.add(g);
  root.userData.glow = g;
}

/** Pisklę – żółta kuleczka (rzadkie mają poświatę). */
export function makeChick({ breed = 'white' } = {}) {
  const root = new THREE.Group();
  const body = new THREE.Group();
  body.position.y = 0.07;
  root.add(body);
  part(new THREE.IcosahedronGeometry(0.06, 1), 0xf7d34a, body).scale.set(1, 0.95, 1.1);
  const head = new THREE.Group();
  head.position.set(0, 0.06, 0.04);
  body.add(head);
  part(new THREE.IcosahedronGeometry(0.04, 1), 0xf9dc5c, head);
  part(new THREE.ConeGeometry(0.012, 0.03, 4), PALETTE.beak, head, 0, 0, 0.045).rotation.x = Math.PI / 2;
  for (const s of [-1, 1]) part(new THREE.IcosahedronGeometry(0.008, 0), PALETTE.eye, head, s * 0.024, 0.012, 0.03);
  const wings = [-1, 1].map((s) => {
    const pivot = new THREE.Group();
    pivot.position.set(s * 0.055, 0.01, 0);
    body.add(pivot);
    part(new THREE.IcosahedronGeometry(0.025, 0), 0xf0c840, pivot).scale.set(0.4, 0.8, 1.2);
    return pivot;
  });
  const legs = [-1, 1].map((s) => {
    const pivot = new THREE.Group();
    pivot.position.set(s * 0.02, 0.03, 0);
    root.add(pivot);
    part(new THREE.CylinderGeometry(0.006, 0.006, 0.03, 3), PALETTE.legs, pivot, 0, -0.015, 0);
    return pivot;
  });
  const tail = new THREE.Group();
  body.add(tail);
  root.userData.parts = { body, head, tail, wingL: wings[0], wingR: wings[1], legL: legs[0], legR: legs[1], bodyY: body.position.y };
  compact(root);
  rarityRing(root, breedLook(breed, 'hen').rarity, 0.5);
  return root;
}

/** Lis – przemyka nocą (zdarzenie). */
export function makeFox() {
  const root = new THREE.Group();
  const body = new THREE.Group();
  body.position.y = 0.28;
  root.add(body);
  part(new THREE.IcosahedronGeometry(0.2, 1), 0xd8743a, body).scale.set(0.7, 0.65, 1.5);
  const head = new THREE.Group();
  head.position.set(0, 0.1, 0.32);
  body.add(head);
  part(new THREE.IcosahedronGeometry(0.11, 1), 0xd8743a, head);
  part(new THREE.ConeGeometry(0.06, 0.16, 4), 0xf3e3c3, head, 0, -0.02, 0.12).rotation.x = Math.PI / 2;
  for (const s of [-1, 1]) part(new THREE.ConeGeometry(0.04, 0.1, 4), 0x9a4a24, head, s * 0.06, 0.11, -0.01);
  const tail = new THREE.Group();
  tail.position.set(0, 0.02, -0.3);
  body.add(tail);
  const t = part(new THREE.ConeGeometry(0.08, 0.4, 5), 0xd8743a, tail, 0, 0, -0.18);
  t.rotation.x = -Math.PI / 2 - 0.3;
  part(new THREE.IcosahedronGeometry(0.05, 0), 0xf7f1e6, tail, 0, -0.1, -0.38);
  const legs = [[-1, 1], [1, 1], [-1, -1], [1, -1]].map(([sx, sz]) => {
    const pivot = new THREE.Group();
    pivot.position.set(sx * 0.07, 0.22, sz * 0.16);
    root.add(pivot);
    part(new THREE.BoxGeometry(0.05, 0.22, 0.05), 0x5a3020, pivot, 0, -0.11, 0);
    return pivot;
  });
  root.userData.parts = { body, head, tail, legs };
  return compact(root);
}

registerModel('hen', makeHen);
registerModel('rooster', makeRooster);
registerModel('chick', makeChick);
registerModel('fox', makeFox);
registerModel('villager', makeVillager);
