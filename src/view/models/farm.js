// Modele etapu 4 (proceduralne, low-poly): obora, chlewik, stodoła, spichlerz, piwniczka,
// krowa, świnia, ciągnik, bańki na mleko, wóz ze zlewni, drogowskaz do miasteczka, beczka z wodą.
// Podmiana na .glb: registerModel('cow', fabryka) w jednym miejscu – reszta kodu bez zmian.
import * as THREE from 'three';
import { PALETTE } from '../palette.js';
import { mat, matPlain } from '../materials.js';
import { box, cyl, gableGeometry, gableRoof, textTexture } from './parts.js';
import buildingsData from '../../data/buildings.json' with { type: 'json' };
import { registerModel } from './registry.js';
import { makeGlbCow } from './glbAnimals.js';
import { mergeStatic } from '../merge.js';
import livestockData from '../../data/livestock.json' with { type: 'json' };
import './stage5.js'; // modele etapu 5 (króliki, ule, szklarnia, zagroda dla świnki…) rejestrują się razem z budynkami

const hex = (c) => (typeof c === 'string' ? new THREE.Color(c).getHex() : c);

/** Wymiary bryły budynku (szer. × głęb. × wys. ścian) na poziom; wybieg jest od frontu (+Z). */
// Wymiary brył budynków (szer., głęb., wys.) – z danych, bo z nich liczone są też drzwi i wybiegi w symulacji.
// Etap 5: wszystkie budynki z `body` w danych (ul, pawilon, szklarnia, klatki, zagroda dla świnki, stoisko).
export const BUILDING_BODY = Object.fromEntries(
  Object.entries(buildingsData)
    .filter(([, v]) => v?.levels?.some((l) => l.body))
    .map(([k, v]) => [k, v.levels.map((l) => l.body ?? { w: 3, d: 3, h: 2 })]),
);

/** Bryła budynku dla poziomu (bezpiecznie – nieznany typ/poziom dostaje rozsądne wymiary zamiast błędu). */
export function bodyOf(type, level = 1) {
  const list = BUILDING_BODY[type];
  if (!list?.length) return { w: 3, d: 3, h: 2 };
  return list[Math.min(Math.max(1, level), list.length) - 1];
}

function barnDoor(g, w, h, z, color = 0x8a4a32) {
  box(g, w, h, 0.12, color, 0, h / 2, z);
  // ukośne listwy „Z” na wrotach
  const s = new THREE.Mesh(new THREE.BoxGeometry(0.12, Math.hypot(w / 2, h) * 0.95, 0.06), mat(PALETTE.white));
  for (const side of [-1, 1]) {
    const m = s.clone();
    m.position.set(side * w / 4, h / 2, z + 0.08);
    m.rotation.z = side * Math.atan2(w / 2, h);
    g.add(m);
  }
  box(g, w + 0.2, 0.12, 0.16, PALETTE.white, 0, h, z);
}

/** Obora: murowana, biała z czerwonym dachem, wrota od frontu, małe okienka. */
function makeCowshed({ level = 1 } = {}) {
  const g = new THREE.Group();
  const { w, d, h } = BUILDING_BODY.cowshed[level - 1];
  box(g, w + 0.3, 0.3, d + 0.3, PALETTE.stone, 0, 0.15, 0);
  box(g, w, h, d, level === 1 ? 0xe8dcc6 : 0xf3e6d0, 0, 0.3 + h / 2, 0);
  // ceglane narożniki
  for (const [x, z] of [[-w / 2, -d / 2], [w / 2, -d / 2], [-w / 2, d / 2], [w / 2, d / 2]]) box(g, 0.3, h, 0.3, 0xb5584a, x, 0.3 + h / 2, z);
  const rh = d * 0.38;
  const gable = new THREE.Mesh(gableGeometry(w, d, rh), mat(0xe8dcc6));
  gable.position.y = 0.3 + h;
  g.add(gable);
  const roof = gableRoof(w, d, rh, level === 3 ? 0x8f5a46 : 0xb5543d, { overhang: 0.35, thickness: 0.18 });
  roof.position.y = 0.3 + h;
  g.add(roof);
  barnDoor(g, 2.2, 2.1, d / 2 + 0.05);
  // okienka po bokach frontu
  for (let i = 0; i < level + 1; i++) {
    for (const side of [-1, 1]) box(g, 0.7, 0.5, 0.1, 0x9fc6d8, side * (1.8 + i * 1.5), 0.3 + h * 0.65, d / 2 + 0.04);
  }
  if (level >= 2) {
    // wywietrzniki na kalenicy
    for (let i = -1; i <= 1; i += 2) {
      box(g, 0.6, 0.5, 0.6, PALETTE.white, i * w * 0.25, 0.3 + h + rh + 0.15, 0);
      const cap = new THREE.Mesh(new THREE.ConeGeometry(0.5, 0.35, 4), mat(0x8f5a46));
      cap.rotation.y = Math.PI / 4;
      cap.position.set(i * w * 0.25, 0.3 + h + rh + 0.55, 0);
      g.add(cap);
    }
  }
  if (level === 3) {
    // silos z boku
    cyl(g, 0.85, 0.85, 5, 0xd8d0c0, -w / 2 - 0.35, 2.5, -d / 4, 10);
    const dome = new THREE.Mesh(new THREE.SphereGeometry(0.85, 10, 6, 0, Math.PI * 2, 0, Math.PI / 2), mat(0x8a9aa8));
    dome.position.set(-w / 2 - 0.35, 5, -d / 4);
    g.add(dome);
  }
  g.userData.size = { w, d, h: h + rh + 0.3 };
  g.userData.door = new THREE.Vector3(0, 0, d / 2 + 0.6);
  return g;
}

/** Chlewik: niski, z drewnianym dachem i okienkami; przy nim błotko na wybiegu. */
function makePigsty({ level = 1 } = {}) {
  const g = new THREE.Group();
  const { w, d, h } = BUILDING_BODY.pigsty[level - 1];
  box(g, w + 0.2, 0.25, d + 0.2, PALETTE.stoneDark, 0, 0.12, 0);
  box(g, w, h, d, level === 1 ? 0xd9b48a : 0xe8cfae, 0, 0.25 + h / 2, 0);
  for (let i = 0; i < Math.round(h / 0.35); i++) box(g, w + 0.02, 0.05, d + 0.02, 0xc09870, 0, 0.45 + i * 0.35, 0);
  const rh = d * 0.32;
  const gable = new THREE.Mesh(gableGeometry(w, d, rh), mat(0xd9b48a));
  gable.position.y = 0.25 + h;
  g.add(gable);
  const roof = gableRoof(w, d, rh, level === 1 ? 0x8a7a68 : 0xa8473a, { overhang: 0.3, thickness: 0.14 });
  roof.position.y = 0.25 + h;
  g.add(roof);
  box(g, 1.2, 1.3, 0.12, 0x7d5236, 0, 0.25 + 0.65, d / 2 + 0.04);
  for (const side of [-1, 1]) box(g, 0.5, 0.35, 0.1, 0x9fc6d8, side * (w / 2 - 1), 0.25 + h * 0.7, d / 2 + 0.04);
  g.userData.size = { w, d, h: h + rh + 0.25 };
  g.userData.door = new THREE.Vector3(0, 0, d / 2 + 0.6);
  return g;
}

/** Stodoła: duża, drewniana (poziom 2 – murowana podmurówka), z wrotami i sianem w środku. */
function makeBarn({ level = 1 } = {}) {
  const g = new THREE.Group();
  const { w, d, h } = BUILDING_BODY.barn[level - 1];
  if (level === 2) box(g, w + 0.2, 0.8, d + 0.2, PALETTE.stone, 0, 0.4, 0);
  const base = level === 2 ? 0.8 : 0.1;
  box(g, w, h, d, 0xa8644a, 0, base + h / 2, 0);
  for (let i = -w / 2 + 0.5; i < w / 2; i += 0.7) box(g, 0.08, h, d + 0.04, 0x8f5238, i, base + h / 2, 0);
  const rh = d * 0.55;
  const gable = new THREE.Mesh(gableGeometry(w, d, rh), mat(0xa8644a));
  gable.position.y = base + h;
  g.add(gable);
  const roof = gableRoof(w, d, rh, level === 1 ? 0x8a6a4a : 0x5f7f8f, { overhang: 0.4, thickness: 0.18 });
  roof.position.y = base + h;
  g.add(roof);
  // wrota uchylone – widać siano
  box(g, 2.6, 2.6, 0.1, 0xe8c86a, 0, base + 1.3, d / 2 - 0.05);
  for (const side of [-1, 1]) {
    const door = new THREE.Group();
    box(door, 1.5, 2.8, 0.12, 0x8a4a32, side * 0.75, 1.4, 0);
    door.position.set(side * 1.3, base, d / 2 + 0.05);
    door.rotation.y = side * 0.55;
    g.add(door);
  }
  g.userData.size = { w, d, h: base + h + rh };
  g.userData.door = new THREE.Vector3(0, 0, d / 2 + 0.8);
  return g;
}

/** Spichlerz: na kamiennych słupkach (żeby myszy nie weszły), z podcieniem. */
function makeGranary({ level = 1 } = {}) {
  const g = new THREE.Group();
  const { w, d, h } = BUILDING_BODY.granary[level - 1];
  const legs = 0.6;
  for (const [x, z] of [[-1, -1], [1, -1], [-1, 1], [1, 1]]) {
    cyl(g, 0.22, 0.28, legs, PALETTE.stone, x * (w / 2 - 0.3), legs / 2, z * (d / 2 - 0.3), 6);
    cyl(g, 0.35, 0.3, 0.1, PALETTE.stoneDark, x * (w / 2 - 0.3), legs, z * (d / 2 - 0.3), 6);
  }
  box(g, w, h, d, 0xc99a6a, 0, legs + 0.05 + h / 2, 0);
  for (let i = 0; i < Math.round(h / 0.3); i++) box(g, w + 0.02, 0.04, d + 0.02, 0xa8744c, 0, legs + 0.2 + i * 0.3, 0);
  const rh = d * 0.5;
  const roof = gableRoof(w, d, rh, level === 1 ? 0x8a6a4a : 0xb5543d, { overhang: 0.6, thickness: 0.16 });
  roof.position.y = legs + h;
  g.add(roof);
  const gable = new THREE.Mesh(gableGeometry(w, d, rh), mat(0xc99a6a));
  gable.position.y = legs + h;
  g.add(gable);
  box(g, 0.9, 1.4, 0.1, 0x7d5236, 0, legs + 0.75, d / 2 + 0.03);
  // schodki
  for (let i = 0; i < 3; i++) box(g, 1, 0.12, 0.35, PALETTE.woodLight, 0, 0.12 + i * 0.2, d / 2 + 0.9 - i * 0.3);
  g.userData.size = { w, d, h: legs + h + rh };
  g.userData.door = new THREE.Vector3(0, 0, d / 2 + 1.2);
  return g;
}

/** Piwniczka (ziemianka): zielony kopczyk z kamiennym portalem i drzwiami. */
function makeCellar({ level = 1 } = {}) {
  const g = new THREE.Group();
  const { w, d, h } = BUILDING_BODY.cellar[level - 1];
  const mound = new THREE.Mesh(new THREE.SphereGeometry(1, 10, 6, 0, Math.PI * 2, 0, Math.PI / 2), mat(0x7db85a, {}, { snow: 1 }));
  mound.scale.set(w / 2, h * 1.3, d / 2);
  g.add(mound);
  box(g, 1.8, 1.6, 0.5, PALETTE.stone, 0, 0.8, d / 2 - 0.2);
  box(g, 1, 1.3, 0.1, 0x7d5236, 0, 0.65, d / 2 + 0.08);
  box(g, 2, 0.2, 0.6, PALETTE.stoneDark, 0, 1.65, d / 2 - 0.2);
  if (level === 2) cyl(g, 0.12, 0.12, 0.8, PALETTE.stoneDark, w * 0.2, h * 1.3, -d * 0.1, 6);
  g.userData.size = { w, d, h: h * 1.3 };
  g.userData.door = new THREE.Vector3(0, 0, d / 2 + 0.7);
  return g;
}

/** Ruchome części zwierzęcia scalamy osobno (każda część = 1 wywołanie rysowania zamiast kilkunastu). */
function mergeParts(groups) {
  for (const g of groups) mergeStatic(g);
}

function part(geo, color, parent, x = 0, y = 0, z = 0) {
  const m = new THREE.Mesh(geo, matPlain(color));
  m.position.set(x, y, z);
  m.castShadow = true;
  parent.add(m);
  return m;
}

/** Krowa (patrzy w +Z). parts: body, head, tail, legs[4], bell. */
function makeCow({ breed = 'holstein', calf = false, bull = false } = {}) {
  const look = livestockData.breeds[breed]?.colors ?? livestockData.breeds.holstein.colors;
  const body = hex(look.body);
  const root = new THREE.Group();
  const s = calf ? 0.6 : bull ? 1.12 : 1;
  const legH = 0.62;
  const torsoG = new THREE.Group();
  torsoG.position.y = legH + 0.32;
  root.add(torsoG);
  part(new THREE.BoxGeometry(0.75, 0.68, 1.45), body, torsoG);
  if (look.spots) {
    part(new THREE.BoxGeometry(0.77, 0.4, 0.45), hex(look.spots), torsoG, 0, 0.1, 0.25);
    part(new THREE.BoxGeometry(0.5, 0.3, 0.4), hex(look.spots), torsoG, 0.14, 0.2, -0.4);
  }
  if (look.back) part(new THREE.BoxGeometry(0.4, 0.06, 1.4), hex(look.back), torsoG, 0, 0.35, 0);
  // wymię
  if (!bull && !calf) part(new THREE.BoxGeometry(0.34, 0.16, 0.34), 0xf0b8b0, torsoG, 0, -0.38, -0.35);
  const head = new THREE.Group();
  head.position.set(0, legH + 0.55, 0.78);
  root.add(head);
  part(new THREE.BoxGeometry(0.42, 0.42, 0.5), body, head, 0, 0, 0.12);
  part(new THREE.BoxGeometry(0.36, 0.24, 0.16), hex(look.nose), head, 0, -0.1, 0.42);
  for (const side of [-1, 1]) {
    part(new THREE.BoxGeometry(0.2, 0.08, 0.1), body, head, side * 0.3, 0.12, 0.02);
    part(new THREE.SphereGeometry(0.035, 5, 4), PALETTE.eye, head, side * 0.16, 0.08, 0.36);
    if (!calf) part(new THREE.ConeGeometry(0.04, bull ? 0.22 : 0.14, 5), 0xf3e3c3, head, side * 0.16, 0.26, 0.02).rotation.z = side * -0.5;
  }
  // dzwonek
  const bell = new THREE.Group();
  bell.position.set(0, -0.32, 0.18);
  head.add(bell);
  if (!calf) {
    part(new THREE.TorusGeometry(0.16, 0.02, 4, 10, Math.PI), 0x7d5236, bell, 0, 0.12, 0).rotation.z = Math.PI;
    part(new THREE.CylinderGeometry(0.05, 0.08, 0.12, 6), 0xe0b040, bell, 0, -0.04, 0);
  }
  const legs = [];
  for (const [x, z] of [[-0.24, 0.5], [0.24, 0.5], [-0.24, -0.5], [0.24, -0.5]]) {
    const leg = new THREE.Group();
    leg.position.set(x, legH, z);
    root.add(leg);
    part(new THREE.BoxGeometry(0.15, legH, 0.15), body, leg, 0, -legH / 2, 0);
    part(new THREE.BoxGeometry(0.16, 0.1, 0.17), 0x5a4a40, leg, 0, -legH + 0.05, 0);
    legs.push(leg);
  }
  const tail = new THREE.Group();
  tail.position.set(0, legH + 0.55, -0.73);
  root.add(tail);
  part(new THREE.BoxGeometry(0.05, 0.6, 0.05), body, tail, 0, -0.3, 0);
  part(new THREE.BoxGeometry(0.1, 0.14, 0.1), look.spots ? hex(look.spots) : 0x4a3a30, tail, 0, -0.62, 0);
  root.scale.setScalar(s);
  mergeParts([torsoG, head, tail, ...legs]);
  root.userData.parts = { body: torsoG, head, tail, legs, bell };
  return root;
}

/** Świnia (patrzy w +Z). parts: body, head, tail, legs[4]. */
function makePig({ breed = 'whitePig', piglet = false } = {}) {
  const look = livestockData.breeds[breed]?.colors ?? livestockData.breeds.whitePig.colors;
  const body = hex(look.body);
  const root = new THREE.Group();
  const legH = 0.24;
  const torsoG = new THREE.Group();
  torsoG.position.y = legH + 0.25;
  root.add(torsoG);
  const torso = part(new THREE.IcosahedronGeometry(0.4, 1), body, torsoG);
  torso.scale.set(0.95, 0.85, 1.4);
  if (look.spots) {
    part(new THREE.SphereGeometry(0.2, 6, 5), hex(look.spots), torsoG, 0.2, 0.15, -0.2).scale.set(1, 0.7, 1.2);
    part(new THREE.SphereGeometry(0.16, 6, 5), hex(look.spots), torsoG, -0.22, 0.12, 0.25);
  }
  const head = new THREE.Group();
  head.position.set(0, legH + 0.3, 0.55);
  root.add(head);
  part(new THREE.IcosahedronGeometry(0.24, 1), body, head);
  part(new THREE.CylinderGeometry(0.11, 0.12, 0.12, 8), 0xe89a98, head, 0, -0.03, 0.24).rotation.x = Math.PI / 2;
  for (const side of [-1, 1]) {
    part(new THREE.ConeGeometry(0.08, 0.16, 4), body, head, side * 0.14, 0.2, 0.02).rotation.z = side * -0.5;
    part(new THREE.SphereGeometry(0.025, 5, 4), PALETTE.eye, head, side * 0.09, 0.07, 0.2);
  }
  const legs = [];
  for (const [x, z] of [[-0.18, 0.3], [0.18, 0.3], [-0.18, -0.3], [0.18, -0.3]]) {
    const leg = new THREE.Group();
    leg.position.set(x, legH, z);
    root.add(leg);
    part(new THREE.BoxGeometry(0.1, legH, 0.1), body, leg, 0, -legH / 2, 0);
    legs.push(leg);
  }
  const tail = new THREE.Group();
  tail.position.set(0, legH + 0.32, -0.55);
  root.add(tail);
  part(new THREE.TorusGeometry(0.05, 0.015, 4, 8), body, tail);
  root.scale.setScalar(piglet ? 0.5 : 1);
  mergeParts([torsoG, head, tail, ...legs]);
  root.userData.parts = { body: torsoG, head, tail, legs };
  return root;
}

/** Ciągnik (patrzy w +Z): stary – czerwony „Ursus”-podobny bez kabiny, nowy – zielony z kabiną. */
function makeTractor({ model = 'old' } = {}) {
  const g = new THREE.Group();
  const color = model === 'old' ? 0xc9573f : 0x5f9a4a;
  const body = new THREE.Group();
  g.add(body);
  box(body, 0.9, 0.7, 1.6, color, 0, 0.95, 0.35);
  box(body, 0.92, 0.12, 1.62, 0x4a4550, 0, 0.62, 0.35);
  cyl(body, 0.08, 0.08, 0.7, 0x4a4550, 0.25, 1.6, 0.8, 6);
  box(body, 0.7, 0.12, 0.6, 0x4a4550, 0, 0.95, -0.55);
  box(body, 0.4, 0.5, 0.12, 0x4a4550, 0, 1.25, -0.8);
  if (model === 'new') {
    box(body, 1.1, 1.1, 1, 0x9fc6d8, 0, 1.75, -0.45);
    box(body, 1.2, 0.1, 1.1, color, 0, 2.35, -0.45);
  }
  const wheels = [];
  for (const [x, z, r] of [[-0.6, -0.55, 0.62], [0.6, -0.55, 0.62], [-0.5, 0.85, 0.35], [0.5, 0.85, 0.35]]) {
    const wh = new THREE.Group();
    wh.position.set(x, r, z);
    const tyre = new THREE.Mesh(new THREE.CylinderGeometry(r, r, 0.3, 12), matPlain(0x3f3a40));
    tyre.rotation.z = Math.PI / 2;
    wh.add(tyre);
    const hub = new THREE.Mesh(new THREE.CylinderGeometry(r * 0.5, r * 0.5, 0.32, 8), matPlain(0xe8c060));
    hub.rotation.z = Math.PI / 2;
    wh.add(hub);
    g.add(wh);
    wheels.push(wh);
  }
  // kierowca
  const driver = new THREE.Group();
  driver.position.set(0, 1.25, -0.45);
  box(driver, 0.34, 0.45, 0.26, 0x5b88b5, 0, 0.22, 0);
  const headM = new THREE.Mesh(new THREE.SphereGeometry(0.14, 8, 6), matPlain(0xf2c9a0));
  headM.position.y = 0.58;
  driver.add(headM);
  box(driver, 0.32, 0.08, 0.32, 0x6a4a32, 0, 0.7, 0);
  driver.visible = false;
  g.add(driver);
  // narzędzie z tyłu (pług / siewnik / kosiarka) – widoczne przy pracy
  const tool = new THREE.Group();
  tool.position.set(0, 0.3, -1.4);
  box(tool, 1.6, 0.18, 0.4, 0x8a8f96, 0, 0, 0);
  for (let i = -1; i <= 1; i++) box(tool, 0.1, 0.4, 0.3, 0x6a6f76, i * 0.5, -0.15, 0.1);
  tool.visible = false;
  g.add(tool);
  mergeStatic(body, { shallow: true });
  g.userData.parts = { wheels, driver, tool, body };
  return g;
}

/** Bańki na mleko na drewnianym podeście przy drodze. */
function makeMilkCans() {
  const g = new THREE.Group();
  box(g, 1.6, 0.6, 0.9, PALETTE.woodLight, 0, 0.3, 0);
  const cans = [];
  for (let i = 0; i < 3; i++) {
    const can = new THREE.Group();
    cyl(can, 0.18, 0.22, 0.55, 0xd8dde2, 0, 0.28, 0, 10);
    cyl(can, 0.1, 0.18, 0.12, 0xd8dde2, 0, 0.62, 0, 10);
    cyl(can, 0.12, 0.12, 0.06, 0x8a8f96, 0, 0.7, 0, 10);
    can.position.set(-0.5 + i * 0.5, 0.6, 0);
    g.add(can);
    cans.push(can);
  }
  g.userData.cans = cans;
  return g;
}

/** Wóz ze zlewni (mała ciężarówka z cysterną), patrzy w +X. */
/** Przyczepa za ciągnikiem (przodem do +Z, zaczep na z = +1.9 od osi). Ładunek: nawóz albo plony. */
function makeTrailer() {
  const g = new THREE.Group();
  box(g, 1.6, 0.12, 2.4, 0x8a4a32, 0, 0.62, 0);
  for (const x of [-0.78, 0.78]) box(g, 0.08, 0.42, 2.4, 0xa05a3c, x, 0.88, 0);
  for (const z of [-1.18, 1.18]) box(g, 1.6, 0.42, 0.08, 0xa05a3c, 0, 0.88, z);
  box(g, 0.1, 0.08, 1.3, 0x4a4550, 0, 0.5, 1.75);
  const load = new THREE.Group();
  box(load, 1.4, 0.36, 2.2, 0xd8b463, 0, 0.86, 0);
  load.visible = false;
  g.add(load);
  const wheels = [];
  for (const x of [-0.92, 0.92]) {
    const wh = new THREE.Mesh(new THREE.CylinderGeometry(0.36, 0.36, 0.22, 10), mat(0x3e3a40));
    wh.rotation.z = Math.PI / 2;
    const hub = new THREE.Group();
    hub.position.set(x, 0.36, 0);
    hub.add(wh);
    g.add(hub);
    wheels.push(hub);
  }
  g.userData.parts = { wheels, load };
  g.traverse((o) => {
    if (o.isMesh) o.castShadow = true;
  });
  return g;
}

function makeDairyTruck() {
  const g = new THREE.Group();
  box(g, 1.4, 1.2, 1.5, 0x5b88b5, 1.6, 1.05, 0);
  box(g, 0.1, 0.5, 1.2, 0x9fc6d8, 2.31, 1.3, 0);
  box(g, 3.4, 0.25, 1.4, 0x4a4550, -0.3, 0.5, 0);
  const tank = new THREE.Mesh(new THREE.CylinderGeometry(0.65, 0.65, 2.8, 12), mat(0xe8ecef));
  tank.rotation.z = Math.PI / 2;
  tank.position.set(-0.5, 1.3, 0);
  g.add(tank);
  const label = new THREE.Mesh(new THREE.PlaneGeometry(1.8, 0.45), new THREE.MeshBasicMaterial({ map: textTexture('MLEKO', { bg: '#e8ecef', fg: '#5b88b5', border: '#5b88b5' }) }));
  label.position.set(-0.5, 1.3, 0.66);
  g.add(label);
  for (const x of [-1.4, 0.2, 1.7]) for (const z of [-0.72, 0.72]) {
    const w = new THREE.Mesh(new THREE.CylinderGeometry(0.32, 0.32, 0.22, 10), matPlain(0x3f3a40));
    w.rotation.x = Math.PI / 2;
    w.position.set(x, 0.32, z);
    g.add(w);
  }
  return g;
}

/** Drogowskaz „Do miasteczka” z kilkoma dachami w tle (miasteczko „za horyzontem”). */
function makeTownSign() {
  const g = new THREE.Group();
  cyl(g, 0.1, 0.12, 2.6, PALETTE.wood, 0, 1.3, 0, 6);
  const plate = new THREE.Mesh(new THREE.BoxGeometry(2.6, 0.6, 0.08), new THREE.MeshLambertMaterial({ map: textTexture('Miasteczko →', { bg: '#f7ecd6', fg: '#7d4a2a' }) }));
  plate.position.set(0.9, 2.2, 0);
  g.add(plate);
  const roofs = [[3, 4, 0xc9573f], [6, 2, 0x8f5a46], [8.5, 5, 0xb5543d], [5, 7, 0x5f7f8f]];
  for (const [x, z, c] of roofs) {
    box(g, 2.4, 2, 2, 0xf3dcb0, x, 1, z);
    const r = gableRoof(2.4, 2, 0.9, c, { overhang: 0.2, thickness: 0.12 });
    r.position.set(x, 2, z);
    g.add(r);
  }
  // wieża ratusza
  box(g, 1.4, 4.5, 1.4, 0xe9cfa6, 9, 2.25, 1);
  const spire = new THREE.Mesh(new THREE.ConeGeometry(1.1, 1.8, 4), mat(0x6e8f5a));
  spire.rotation.y = Math.PI / 4;
  spire.position.set(9, 5.4, 1);
  g.add(spire);
  return g;
}

/** Kostka siana. */
function makeHayBale() {
  const g = new THREE.Group();
  box(g, 0.9, 0.45, 0.5, PALETTE.straw, 0, 0.22, 0);
  box(g, 0.92, 0.47, 0.04, 0xc9a24a, 0, 0.22, 0.1);
  box(g, 0.92, 0.47, 0.04, 0xc9a24a, 0, 0.22, -0.1);
  return g;
}

registerModel('cowshed', makeCowshed);
registerModel('pigsty', makePigsty);
registerModel('barn', makeBarn);
registerModel('granary', makeGranary);
registerModel('cellar', makeCellar);
// krowa: z pliku public/models/krowa.glb (ze szkieletem i animacjami), a gdy go brak – z brył
registerModel('cow', (opts) => makeGlbCow(opts) ?? makeCow(opts));
registerModel('pig', makePig);
registerModel('tractor', makeTractor);
registerModel('milkCans', makeMilkCans);
registerModel('dairyTruck', makeDairyTruck);
registerModel('trailer', makeTrailer);
registerModel('townSign', makeTownSign);
registerModel('hayBale', makeHayBale);
