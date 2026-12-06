// Modele etapu 5 (proceduralne, low-poly): króliki i króliczarnie, ule, pawilon pszczeli,
// miodarka, przydrożny stragan, drzewa owocowe, szklarnia foliowa, grządka, konewka,
// stara stodoła do odbudowy, staw, wiadro z resztkami i słoik miodu.
// Wszystko przez registerModel(nazwa, fabryka) – podmiana na .glb w jednym miejscu.
// Bez Math.random(): drobne różnice (drzewa, staw, ruina) liczone z opcji `seed`.
import * as THREE from 'three';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';
import { PALETTE } from '../palette.js';
import { mat, matPlain } from '../materials.js';
import { patchMaterial } from '../wind.js';
import { mergeStatic } from '../merge.js';
import { makeRandom } from '../rand.js';
import { box, cyl, gableGeometry, gableRoof, textTexture } from './parts.js';
import { registerModel } from './registry.js';
import buildingsData from '../../data/buildings.json' with { type: 'json' };

const hex = (c) => (typeof c === 'string' ? new THREE.Color(c).getHex() : c);

/** Kolor rozjaśniony w stronę kremowej bieli (bez czystej bieli). */
function lighten(c, t) {
  return new THREE.Color(hex(c)).lerp(new THREE.Color(PALETTE.white), t).getHex();
}

/** Kolor przyciemniony (bez czystej czerni – mieszamy z ciepłym brązem). */
function darken(c, t) {
  return new THREE.Color(hex(c)).lerp(new THREE.Color(0x3a2a22), t).getHex();
}

/** Generator z ziarnem (ta sama opcja seed → ten sam model). */
function seeded(seed = 1, salt = 0) {
  return makeRandom(Math.imul((seed | 0) + 0x9e37 + salt * 7919, 2654435761) >>> 0);
}

/** Siatka z cieniem w danym rodzicu. */
function mesh(parent, geo, material, x = 0, y = 0, z = 0) {
  const m = new THREE.Mesh(geo, material);
  m.position.set(x, y, z);
  m.castShadow = true;
  m.receiveShadow = true;
  parent.add(m);
  return m;
}

/** Geometria tylko z pozycją i normalną, bez indeksu (do łączenia w jedną bryłę). */
function clean(geo) {
  const g = geo.index ? geo.toNonIndexed() : geo;
  for (const name of Object.keys(g.attributes)) if (name !== 'position' && name !== 'normal') g.deleteAttribute(name);
  return g;
}

/** Bryła w danym miejscu (do łączenia): ico/octa/cyl z przesunięciem, obrotem i skalą. */
function placed(geo, { x = 0, y = 0, z = 0, sx = 1, sy = 1, sz = 1, rx = 0, ry = 0, rz = 0 } = {}) {
  const m = new THREE.Matrix4().compose(
    new THREE.Vector3(x, y, z),
    new THREE.Quaternion().setFromEuler(new THREE.Euler(rx, ry, rz)),
    new THREE.Vector3(sx, sy, sz),
  );
  return clean(geo).applyMatrix4(m);
}

// Materiały specjalne (przezroczyste) – jedna kopia na całą grę.
const special = new Map();
function specialMat(key, make) {
  if (!special.has(key)) special.set(key, make());
  return special.get(key);
}
const wireMat = () =>
  specialMat('wire', () => new THREE.MeshLambertMaterial({ color: 0xb8bec4, transparent: true, opacity: 0.32, depthWrite: false, side: THREE.DoubleSide }));
const foilMat = () =>
  specialMat('foil', () => new THREE.MeshLambertMaterial({ color: 0xf4f6f0, transparent: true, opacity: 0.45, depthWrite: false, side: THREE.DoubleSide }));
const waterMat = () =>
  specialMat('pondWater', () => new THREE.MeshLambertMaterial({ color: PALETTE.water, transparent: true, opacity: 0.78, flatShading: true }));

/** Materiał kołyszący się na wietrze (korony drzew, owoce, kwiaty, trzcina). */
function swayMat(color, amount, maxHeight, season = {}) {
  const key = `sway|${color}|${amount}|${maxHeight}|${JSON.stringify(season)}`;
  return specialMat(key, () =>
    patchMaterial(new THREE.MeshLambertMaterial({ color, flatShading: true }), { wind: { amount, maxHeight }, snow: 0, ...season }),
  );
}

// ---------------------------------------------------------------------------
// KRÓLIK
// ---------------------------------------------------------------------------

/** Scala drobne bryły w każdej ruchomej części (mniej wywołań rysowania). */
function compact(groups) {
  for (const g of groups) mergeStatic(g, { shallow: true, receiveShadow: false });
}

/**
 * Królik (patrzy w +Z). userData.parts: pivot, body, head, earL, earR, tail.
 * pivot leży przy tylnych łapach: pivot.rotation.x = -0.6 → królik „słupkuje” (siada na tylnych łapach).
 * Uszy obracamy wokół X (strzyżenie uszami), całą grupę podnosimy przy skoku.
 */
export function makeRabbit({ body: bodyColor = '#9a8f86', belly, lop = false, giant = false, kit = false } = {}) {
  const fur = hex(bodyColor);
  const light = belly !== undefined ? hex(belly) : lighten(fur, 0.45);
  const root = new THREE.Group();
  const m = (c) => matPlain(c);

  // tylne łapy i uda zostają na ziemi (nie obracają się z tułowiem)
  for (const s of [-1, 1]) {
    mesh(root, new THREE.IcosahedronGeometry(0.075, 0), m(fur), s * 0.075, 0.08, -0.09).scale.set(0.6, 0.95, 1.25);
    mesh(root, new THREE.BoxGeometry(0.045, 0.025, 0.13), m(light), s * 0.07, 0.0125, -0.04);
  }

  const pivot = new THREE.Group();
  pivot.position.set(0, 0.09, -0.11);
  root.add(pivot);

  // tułów (z przednimi łapkami)
  const body = new THREE.Group();
  body.position.set(0, 0.04, 0.1);
  pivot.add(body);
  mesh(body, new THREE.IcosahedronGeometry(0.12, 1), m(fur)).scale.set(0.9, 0.85, 1.3);
  mesh(body, new THREE.IcosahedronGeometry(0.09, 0), m(light), 0, -0.045, 0.04).scale.set(0.85, 0.6, 1.25);
  for (const s of [-1, 1]) mesh(body, new THREE.BoxGeometry(0.035, 0.08, 0.045), m(light), s * 0.05, -0.09, 0.11);

  // ogonek – biały pompon
  const tail = new THREE.Group();
  tail.position.set(0, 0.08, -0.075);
  pivot.add(tail);
  mesh(tail, new THREE.IcosahedronGeometry(0.035, 0), m(lighten(light, 0.5)));

  // głowa
  const head = new THREE.Group();
  head.position.set(0, 0.12, 0.27);
  pivot.add(head);
  mesh(head, new THREE.IcosahedronGeometry(0.072, 1), m(fur)).scale.set(0.95, 0.9, 1.12);
  mesh(head, new THREE.IcosahedronGeometry(0.04, 0), m(light), 0, -0.025, 0.06).scale.set(1.1, 0.8, 0.9);
  mesh(head, new THREE.IcosahedronGeometry(0.012, 0), m(0xe8a0a0), 0, -0.005, 0.098);
  for (const s of [-1, 1]) mesh(head, new THREE.IcosahedronGeometry(0.014, 0), m(PALETTE.eye), s * 0.05, 0.018, 0.045);

  // uszy: earL/earR to oś obrotu (u nasady), w środku „orient” ustawia ucho stojące albo opadające (baran francuski)
  const orients = [];
  const ears = [1, -1].map((s) => {
    const ear = new THREE.Group();
    ear.position.set(s * (lop ? 0.05 : 0.028), lop ? 0.045 : 0.05, -0.015);
    head.add(ear);
    const orient = new THREE.Group();
    if (lop) orient.rotation.set(0.15, 0, -s * 2.55);
    else orient.rotation.set(-0.18, 0, -s * 0.16);
    ear.add(orient);
    const len = lop ? 0.075 : 0.065;
    mesh(orient, new THREE.IcosahedronGeometry(0.03, 0), m(fur), 0, len, 0).scale.set(0.75, len / 0.03, 0.38);
    mesh(orient, new THREE.IcosahedronGeometry(0.022, 0), m(0xe8b4a8), 0, len * 0.95, 0.008).scale.set(0.6, (len * 0.85) / 0.022, 0.3);
    orients.push(orient);
    return ear;
  });

  root.scale.setScalar((giant ? 1.6 : 1) * (kit ? 0.5 : 1));
  compact([root, body, head, tail, ...orients]);
  root.userData.parts = { pivot, body, head, earL: ears[0], earR: ears[1], tail };
  return root;
}

const RABBIT_PARTS = ['pivot', 'body', 'head', 'earL', 'earR', 'tail'];
const rabbitTemplates = new Map();

/**
 * Królik do sceny: kopia wspólnego wzoru danej odmiany (kolor, baran, olbrzym, młode).
 * Dawniej każdy królik miał własne scalone bryły – przy dużym stadzie i ciągłym ruchu (młode, sprzedaż)
 * pamięć karty graficznej rosła, aż Safari odbierało grze grafikę. Kopia dzieli bryły i materiały ze wzorem
 * (bryły oznaczone jako wspólne – view/dispose.js ich nie zwalnia).
 */
export function makeRabbitShared(opts = {}) {
  const key = JSON.stringify([opts.body ?? null, opts.belly ?? null, Boolean(opts.lop), Boolean(opts.giant), Boolean(opts.kit)]);
  let tpl = rabbitTemplates.get(key);
  if (!tpl) {
    tpl = makeRabbit(opts);
    const parts = tpl.userData.parts;
    for (const name of RABBIT_PARTS) parts[name].name = name;
    delete tpl.userData.parts; // clone() kopiuje userData przez JSON – bez odnośników do części
    tpl.traverse((o) => { if (o.geometry) o.geometry.userData.shared = true; });
    rabbitTemplates.set(key, tpl);
  }
  const rabbit = tpl.clone();
  rabbit.userData.parts = Object.fromEntries(RABBIT_PARTS.map((name) => [name, rabbit.getObjectByName(name)]));
  return rabbit;
}

// ---------------------------------------------------------------------------
// KRÓLICZARNIA (klatki / zagroda z wybiegiem / duża króliczarnia)
// ---------------------------------------------------------------------------

/** Siatka druciana: przezroczysta płaszczyzna + kilka prętów. Płaszczyzna w XY, patrzy w +Z. */
function wirePanel(parent, w, h, x, y, z, rotY = 0, bars = true) {
  const g = new THREE.Group();
  const plane = new THREE.Mesh(new THREE.PlaneGeometry(w, h), wireMat());
  plane.userData.keep = true;
  g.add(plane);
  if (bars) {
    const n = Math.max(2, Math.round(w / 0.16));
    for (let i = 1; i < n; i++) box(g, 0.012, h, 0.012, 0xa9b0b6, -w / 2 + (i * w) / n, 0, 0);
  }
  g.position.set(x, y, z);
  g.rotation.y = rotY;
  parent.add(g);
  return g;
}

/** Drewniany domek dla królików: deski, dach dwuspadowy, otwór z rampką od frontu (+Z). */
function rabbitHouse(g, { w, d, h, zc, wall, roof, color, windows = 1 }) {
  const base = 0.18;
  for (const [x, z] of [[-1, -1], [1, -1], [-1, 1], [1, 1]]) box(g, 0.3, base, 0.3, PALETTE.stoneDark, x * (w / 2 - 0.2), base / 2, zc + z * (d / 2 - 0.2));
  box(g, w, h, d, wall, 0, base + h / 2, zc);
  const boards = Math.round(h / 0.3);
  for (let i = 0; i < boards; i++) box(g, w + 0.02, 0.04, d + 0.02, darken(wall, 0.18), 0, base + 0.25 + i * 0.3, zc);
  for (const [x, z] of [[-w / 2, -d / 2], [w / 2, -d / 2], [-w / 2, d / 2], [w / 2, d / 2]]) box(g, 0.12, h, 0.12, PALETTE.white, x, base + h / 2, zc + z);
  const rh = d * 0.4;
  const gable = new THREE.Mesh(gableGeometry(w, d, rh), mat(wall));
  gable.position.set(0, base + h, zc);
  gable.castShadow = true;
  g.add(gable);
  const r = gableRoof(w, d, rh, roof, { overhang: 0.22, thickness: 0.12 });
  r.position.set(0, base + h, zc);
  g.add(r);
  // otwór (wyjście na wybieg) z rampką
  const front = zc + d / 2;
  box(g, 0.42, 0.36, 0.04, 0x4a3426, 0, base + 0.2, front + 0.01);
  const ramp = box(g, 0.42, 0.04, 0.55, PALETTE.plank, 0, base / 2 + 0.03, front + 0.25);
  ramp.rotation.x = 0.32;
  // drzwiczki dla gospodarza i okienka
  box(g, 0.8, h * 0.75, 0.06, PALETTE.woodDark, -w / 2 + 0.7, base + h * 0.4, front + 0.03);
  for (let i = 0; i < windows; i++) {
    const wx = w / 2 - 0.6 - i * 1.1;
    box(g, 0.5, 0.36, 0.05, PALETTE.white, wx, base + h * 0.65, front + 0.02);
    box(g, 0.4, 0.28, 0.06, PALETTE.windowDay, wx, base + h * 0.65, front + 0.03);
  }
  if (color !== undefined && color !== null) box(g, 0.4, 0.24, 0.05, hex(color), 0, base + h * 0.7, front + 0.03);
  return { front, top: base + h + rh };
}

/** Niski płot z siatką wokół wybiegu (bok od domku jest zamknięty ścianą domku). */
function runFence(g, { x0, x1, z0, z1, houseW, height = 0.7 }) {
  const post = (x, z) => box(g, 0.1, height + 0.1, 0.1, PALETTE.woodDark, x, (height + 0.1) / 2, z);
  const side = (ax, az, bx, bz, gateAt = null) => {
    const len = Math.hypot(bx - ax, bz - az);
    const n = Math.max(1, Math.round(len / 1.2));
    const ang = Math.atan2(bz - az, bx - ax);
    for (let k = 0; k <= n; k++) post(ax + ((bx - ax) * k) / n, az + ((bz - az) * k) / n);
    const mx = (ax + bx) / 2;
    const mz = (az + bz) / 2;
    for (const ry of [0.08, height - 0.04]) {
      const rail = box(g, len, 0.06, 0.05, PALETTE.woodLight, mx, ry, mz);
      rail.rotation.y = -ang;
    }
    wirePanel(g, len, height - 0.1, mx, height / 2, mz, -ang, false);
    if (gateAt !== null) {
      // furtka – rama z deskami na ukos
      const gx = ax + (bx - ax) * gateAt;
      const gz = az + (bz - az) * gateAt;
      const gate = new THREE.Group();
      box(gate, 0.9, 0.07, 0.06, PALETTE.wood, 0, 0.12, 0);
      box(gate, 0.9, 0.07, 0.06, PALETTE.wood, 0, height - 0.06, 0);
      for (const s of [-0.42, 0.42]) box(gate, 0.07, height - 0.1, 0.06, PALETTE.wood, s, height / 2, 0);
      const diag = box(gate, 0.06, Math.hypot(0.84, height - 0.2), 0.05, PALETTE.wood, 0, height / 2, 0.01);
      diag.rotation.z = Math.atan2(0.84, height - 0.2);
      gate.position.set(gx, 0, gz + 0.04);
      gate.rotation.y = -ang;
      g.add(gate);
    }
  };
  side(x0, z1, x1, z1, 0.5); // front z furtką
  side(x0, z0, x0, z1);
  side(x1, z0, x1, z1);
  // tył wybiegu poza szerokością domku
  if (houseW < x1 - x0 - 0.2) {
    side(x0, z0, -houseW / 2, z0);
    side(houseW / 2, z0, x1, z0);
  }
}

/** Kryjówka na wybiegu: skrzynka z okrągłym wejściem i płaskim daszkiem. */
function hideBox(g, x, z, rotY = 0, s = 1) {
  const b = new THREE.Group();
  box(b, 0.7 * s, 0.38 * s, 0.45 * s, PALETTE.woodLight, 0, 0.19 * s, 0);
  box(b, 0.8 * s, 0.05 * s, 0.55 * s, PALETTE.woodDark, 0, 0.41 * s, 0);
  const hole = new THREE.Mesh(new THREE.CircleGeometry(0.11 * s, 8), matPlain(0x4a3426));
  hole.position.set(0, 0.15 * s, 0.226 * s);
  b.add(hole);
  b.position.set(x, 0, z);
  b.rotation.y = rotY;
  g.add(b);
}

/** Miska z wodą i paśnik z sianem. */
function bowlAndHay(g, x, z) {
  cyl(g, 0.16, 0.13, 0.08, 0x8a8f96, x, 0.04, z, 8);
  cyl(g, 0.13, 0.13, 0.01, PALETTE.water, x, 0.075, z, 8);
  box(g, 0.6, 0.25, 0.3, PALETTE.woodLight, x + 0.6, 0.18, z);
  box(g, 0.52, 0.12, 0.24, PALETTE.straw, x + 0.6, 0.32, z);
}

/**
 * Króliczarnia. Poziom 1 – klatki na nóżkach, 2 – domek z wybiegiem, 3 – duża króliczarnia.
 * userData.run = { x, z, w, d, minX, maxX, minZ, maxZ, y } – wnętrze wybiegu (x, z = ŚRODEK prostokąta), y – wysokość podłogi;
 * userData.door = { x, z } – miejsce, z którego króliki wychodzą; userData.size = { w, d, h }.
 */
export function makeHutch({ level = 1, color = null, w, d, h } = {}) {
  const g = new THREE.Group();
  if (level <= 1) {
    // --- klatki na nóżkach: 2 przegródki, siatka z przodu, daszek pulpitowy ---
    const cw = w ?? 2.4;
    const cd = d ?? 1.2;
    const ch = h ?? 1.3;
    const legs = 0.5;
    const cageH = ch - legs - 0.22;
    const floorY = legs + 0.05;
    for (const x of [-cw / 2 + 0.08, 0, cw / 2 - 0.08]) for (const z of [-cd / 2 + 0.08, cd / 2 - 0.08]) box(g, 0.1, legs, 0.1, PALETTE.woodDark, x, legs / 2, z);
    box(g, cw, 0.08, cd, PALETTE.woodDark, 0, legs + 0.01, 0);
    box(g, cw, cageH, 0.06, PALETTE.wood, 0, floorY + cageH / 2, -cd / 2 + 0.03);
    for (const x of [-cw / 2 + 0.03, 0, cw / 2 - 0.03]) box(g, 0.06, cageH, cd, PALETTE.wood, x, floorY + cageH / 2, 0);
    // ściółka
    box(g, cw - 0.1, 0.04, cd - 0.1, PALETTE.straw, 0, floorY + 0.02, 0);
    // fronty z siatką i ramą (dwie przegródki)
    for (const s of [-1, 1]) {
      const fx = (s * cw) / 4;
      wirePanel(g, cw / 2 - 0.16, cageH - 0.12, fx, floorY + cageH / 2, cd / 2 - 0.02);
      box(g, cw / 2 - 0.06, 0.06, 0.06, PALETTE.woodLight, fx, floorY + 0.03, cd / 2);
      box(g, cw / 2 - 0.06, 0.06, 0.06, PALETTE.woodLight, fx, floorY + cageH - 0.03, cd / 2);
      for (const e of [-1, 1]) box(g, 0.06, cageH, 0.06, PALETTE.woodLight, fx + (e * (cw / 2 - 0.12)) / 2, floorY + cageH / 2, cd / 2);
      box(g, 0.04, 0.08, 0.03, 0xe8c060, fx + cw / 4 - 0.12, floorY + cageH / 2, cd / 2 + 0.04);
      // miska w każdej przegródce
      cyl(g, 0.09, 0.07, 0.05, 0x8a8f96, fx - 0.25, floorY + 0.06, -0.15, 8);
    }
    // daszek pulpitowy (wyżej z tyłu), z okapem
    const roof = box(g, cw + 0.3, 0.07, cd + 0.35, hex(color ?? 0x8f5a46), 0, floorY + cageH + 0.12, 0.05);
    roof.rotation.x = 0.16;
    box(g, cw, 0.12, 0.06, PALETTE.wood, 0, floorY + cageH + 0.06, -cd / 2 + 0.03);
    // kostka siana obok
    box(g, 0.5, 0.35, 0.45, PALETTE.straw, cw / 2 + 0.35, 0.18, 0.1);
    box(g, 0.52, 0.37, 0.03, 0xc9a24a, cw / 2 + 0.35, 0.18, 0.2);
    g.userData.run = { x: 0, z: 0, w: cw - 0.2, d: cd - 0.2, minX: -cw / 2 + 0.1, maxX: cw / 2 - 0.1, minZ: -cd / 2 + 0.1, maxZ: cd / 2 - 0.1, y: floorY + 0.04 };
    g.userData.compartments = [-1, 1].map((s) => ({ x: (s * cw) / 4, z: 0, w: cw / 2 - 0.15, d: cd - 0.2, y: floorY + 0.04 }));
    g.userData.door = { x: 0, z: cd / 2 + 0.45 };
    g.userData.size = { w: cw + 0.9, d: cd, h: floorY + cageH + 0.25 };
    return g;
  }

  // --- poziom 2 i 3: domek z tyłu, wybieg z przodu (+Z) ---
  const big = level >= 3;
  const hw = w ?? (big ? 4.5 : 3);
  const hd = d ?? (big ? 2.2 : 1.6);
  const hh = h ?? (big ? 1.9 : 1.5);
  const runW = big ? 8 : 6;
  const runD = big ? 5.5 : 4;
  const total = hd + runD;
  const back = -total / 2;
  const zc = back + hd / 2;
  const { front, top } = rabbitHouse(g, {
    w: hw,
    d: hd,
    h: hh,
    zc,
    wall: big ? 0xc99a6a : 0xd4a676,
    roof: big ? 0xa8473a : 0xb5543d,
    color,
    windows: big ? 2 : 1,
  });
  const x0 = -runW / 2;
  const x1 = runW / 2;
  const z1 = front + runD;
  runFence(g, { x0, x1, z0: front, z1, houseW: hw });
  hideBox(g, x1 - 0.8, z1 - 0.7, -0.4);
  bowlAndHay(g, x0 + 0.6, front + 0.7);
  if (big) {
    hideBox(g, x0 + 1, z1 - 0.9, 0.5, 1.2);
    // tunel do zabawy (pół rury)
    const tube = new THREE.Mesh(new THREE.CylinderGeometry(0.22, 0.22, 1.2, 8, 1, true, 0, Math.PI), mat(0xd9a441, { side: THREE.DoubleSide }));
    tube.rotation.z = Math.PI / 2;
    tube.rotation.y = 0.3;
    tube.position.set(0.8, 0, front + 2.6);
    tube.castShadow = true;
    g.add(tube);
  }
  // trawa na wybiegu (płaska łata) – żeby wybieg odróżniał się od podwórka
  const patch = new THREE.Mesh(new THREE.PlaneGeometry(runW - 0.15, runD - 0.15), mat(0x86bd5e, {}, { snow: 1 }));
  patch.rotation.x = -Math.PI / 2;
  patch.position.set(0, 0.015, front + runD / 2);
  patch.receiveShadow = true;
  g.add(patch);
  const m = 0.12;
  g.userData.run = { x: 0, z: front + runD / 2, w: runW - 2 * m, d: runD - 2 * m, minX: x0 + m, maxX: x1 - m, minZ: front + m, maxZ: z1 - m, y: 0 };
  g.userData.door = { x: 0, z: front + 0.6 };
  g.userData.size = { w: runW, d: total, h: top };
  return g;
}

// ---------------------------------------------------------------------------
// ULE I PASIEKA
// ---------------------------------------------------------------------------

/** Kolory malowanych uli (niebieski, żółty, zielony, biały, czerwony, jasny fiolet). */
export const HIVE_COLORS = ['#5b8fc9', '#e8c34a', '#6aa36a', '#f3efe6', '#c9573f', '#b59cd6'];

/**
 * Malowany ul (na nóżkach), wylotek z daszkiem i półką od frontu (+Z).
 * @param roof 'gable' (domyślnie) | 'flat' | kolor daszku (np. '#a8473a')
 * @param level 1..3 – liczba korpusów (nadstawek)
 * userData.entrance – lokalna pozycja wylotka (stąd wylatują pszczoły).
 */
export function makeHive({ color = '#5b8fc9', roof, level = 1, roofColor } = {}) {
  const g = new THREE.Group();
  const c = hex(color);
  const trim = lighten(c, 0.55);
  const flat = roof === 'flat';
  const rc = hex(roofColor ?? (roof !== undefined && roof !== 'flat' && roof !== 'gable' ? roof : flat ? 0xa9b0b6 : 0xa8473a));
  const W = 0.52;
  const D = 0.5;
  const legs = 0.2;
  for (const [x, z] of [[-1, -1], [1, -1], [-1, 1], [1, 1]]) box(g, 0.05, legs, 0.05, PALETTE.woodDark, x * 0.24, legs / 2, z * 0.22);
  box(g, 0.6, 0.04, 0.58, PALETTE.wood, 0, legs + 0.02, 0.02);
  let y = legs + 0.04;
  // dennica z wylotkiem
  box(g, W, 0.05, D, darken(c, 0.15), 0, y + 0.025, 0);
  y += 0.05;
  const entranceY = y + 0.02;
  // korpusy: najniższy wyższy (gniazdo), wyżej niższe nadstawki
  for (let i = 0; i < Math.max(1, Math.min(3, level)); i++) {
    const bh = i === 0 ? 0.38 : 0.2;
    box(g, W, bh, D, c, 0, y + bh / 2, 0);
    box(g, W + 0.02, 0.025, D + 0.02, trim, 0, y + bh - 0.012, 0);
    // uchwyty po bokach
    for (const s of [-1, 1]) box(g, 0.03, 0.04, 0.16, darken(c, 0.25), s * (W / 2 + 0.012), y + bh * 0.62, 0);
    if (i === 0) {
      // ludowy motyw na froncie: romb i dwie kropki
      const diamond = box(g, 0.1, 0.1, 0.012, trim, 0, y + bh * 0.62, D / 2 + 0.006);
      diamond.rotation.z = Math.PI / 4;
      for (const s of [-1, 1]) box(g, 0.035, 0.035, 0.012, trim, s * 0.12, y + bh * 0.62, D / 2 + 0.006);
    }
    y += bh;
  }
  // wylotek (ciemna szczelina) + półka do lądowania
  box(g, 0.26, 0.025, 0.02, 0x4a3426, 0, entranceY, D / 2 + 0.002);
  const board = box(g, 0.32, 0.018, 0.12, lighten(PALETTE.wood, 0.2), 0, entranceY - 0.02, D / 2 + 0.05);
  board.rotation.x = 0.18;
  // daszek
  if (flat) {
    box(g, W + 0.1, 0.06, D + 0.1, rc, 0, y + 0.03, 0);
    y += 0.06;
  } else {
    box(g, W + 0.04, 0.04, D + 0.04, trim, 0, y + 0.02, 0);
    const r = gableRoof(W, D, 0.13, rc, { overhang: 0.05, thickness: 0.035 });
    r.position.y = y + 0.03;
    g.add(r);
    const gb = new THREE.Mesh(gableGeometry(W, D, 0.13), mat(c));
    gb.position.y = y + 0.03;
    gb.castShadow = true;
    g.add(gb);
    y += 0.2;
  }
  g.userData.entrance = new THREE.Vector3(0, entranceY, D / 2 + 0.06);
  g.userData.size = { w: 0.6, d: 0.6, h: y };
  return g;
}

/**
 * Pawilon pszczeli na kołach: drewniana budka z rzędem kolorowych wylotków po długim boku (+Z).
 * userData.entrances – lokalne pozycje wylotków.
 */
export function makeBeePavilion({ color = 0xc4925e, roof = 0x6e8f5a, hives = 8 } = {}) {
  const g = new THREE.Group();
  const wall = hex(color);
  const W = 4.4;
  const D = 2.0;
  const floor = 0.62;
  const H = 1.2;
  // podwozie i koła
  box(g, W - 0.3, 0.12, D - 0.3, PALETTE.woodDark, 0, floor - 0.08, 0);
  for (const x of [-W / 2 + 0.8, W / 2 - 0.8]) {
    box(g, 0.08, 0.08, D - 0.1, 0x5a5048, x, 0.34, 0);
    for (const s of [-1, 1]) {
      const wh = new THREE.Mesh(new THREE.CylinderGeometry(0.34, 0.34, 0.12, 10), mat(0x8a5a3c));
      wh.rotation.x = Math.PI / 2;
      wh.position.set(x, 0.34, s * (D / 2 - 0.02));
      wh.castShadow = true;
      g.add(wh);
      cyl(g, 0.08, 0.08, 0.14, 0x5a5048, x, 0.34, s * (D / 2 - 0.02), 6).rotation.x = Math.PI / 2;
    }
  }
  // dyszel
  const bar = box(g, 1.1, 0.07, 0.07, PALETTE.woodDark, -W / 2 - 0.45, 0.42, 0);
  bar.rotation.z = -0.25;
  // ściany z deskami
  box(g, W, H, D, wall, 0, floor + H / 2, 0);
  for (let i = 0; i < Math.round(H / 0.25); i++) box(g, W + 0.02, 0.035, D + 0.02, darken(wall, 0.15), 0, floor + 0.12 + i * 0.25, 0);
  for (const [x, z] of [[-W / 2, -D / 2], [W / 2, -D / 2], [-W / 2, D / 2], [W / 2, D / 2]]) box(g, 0.1, H, 0.1, PALETTE.white, x, floor + H / 2, z);
  const rh = 0.55;
  const gb = new THREE.Mesh(gableGeometry(W, D, rh), mat(wall));
  gb.position.y = floor + H;
  gb.castShadow = true;
  g.add(gb);
  const r = gableRoof(W, D, rh, hex(roof), { overhang: 0.2, thickness: 0.1 });
  r.position.y = floor + H;
  g.add(r);
  // drzwi na końcu (+X) ze schodkiem i okienko (-X)
  box(g, 0.06, 1.05, 0.7, PALETTE.woodDark, W / 2 + 0.03, floor + 0.55, 0);
  box(g, 0.3, 0.1, 0.6, PALETTE.woodLight, W / 2 + 0.25, floor - 0.25, 0);
  box(g, 0.05, 0.4, 0.5, PALETTE.white, -W / 2 - 0.02, floor + 0.75, 0);
  box(g, 0.06, 0.32, 0.42, PALETTE.windowDay, -W / 2 - 0.03, floor + 0.75, 0);
  // rząd kolorowych „drzwiczek” uli z wylotkami
  const entrances = [];
  const step = (W - 0.5) / hives;
  for (let i = 0; i < hives; i++) {
    const x = -W / 2 + 0.25 + step * (i + 0.5);
    const c = hex(HIVE_COLORS[i % HIVE_COLORS.length]);
    box(g, step - 0.08, 0.5, 0.04, c, x, floor + 0.42, D / 2 + 0.02);
    const dmd = box(g, 0.08, 0.08, 0.01, lighten(c, 0.55), x, floor + 0.52, D / 2 + 0.045);
    dmd.rotation.z = Math.PI / 4;
    const ey = floor + 0.24;
    box(g, 0.2, 0.025, 0.02, 0x4a3426, x, ey, D / 2 + 0.045);
    const lb = box(g, 0.24, 0.018, 0.1, lighten(PALETTE.wood, 0.2), x, ey - 0.02, D / 2 + 0.09);
    lb.rotation.x = 0.18;
    entrances.push(new THREE.Vector3(x, ey, D / 2 + 0.12));
  }
  g.userData.entrances = entrances;
  g.userData.door = new THREE.Vector3(W / 2 + 0.6, 0, 0);
  g.userData.size = { w: W + 0.5, d: D + 0.4, h: floor + H + rh + 0.15 };
  return g;
}

/** Miodarka: stalowa beczka na nóżkach, korba na górze, kranik z przodu. userData.spinner – obracać wokół Y. */
export function makeHoneyExtractor() {
  const g = new THREE.Group();
  const steel = 0xc9cdd2;
  const legs = 0.2;
  for (let i = 0; i < 3; i++) {
    const a = (i / 3) * Math.PI * 2 + Math.PI / 6;
    cyl(g, 0.02, 0.025, legs + 0.05, 0x8a8f96, Math.sin(a) * 0.24, (legs + 0.05) / 2, Math.cos(a) * 0.24, 5, matPlain(0x8a8f96));
  }
  cyl(g, 0.3, 0.22, 0.1, steel, 0, legs + 0.05, 0, 12, matPlain(steel));
  cyl(g, 0.3, 0.3, 0.58, steel, 0, legs + 0.39, 0, 12, matPlain(steel));
  const rim = new THREE.Mesh(new THREE.TorusGeometry(0.3, 0.018, 4, 12), matPlain(0xdde1e5));
  rim.rotation.x = Math.PI / 2;
  rim.position.y = legs + 0.68;
  g.add(rim);
  // obręcze
  for (const y of [legs + 0.22, legs + 0.5]) {
    const hoop = new THREE.Mesh(new THREE.TorusGeometry(0.302, 0.012, 3, 12), matPlain(0xa9b0b6));
    hoop.rotation.x = Math.PI / 2;
    hoop.position.y = y;
    g.add(hoop);
  }
  // pokrywa i belka z przekładnią
  cyl(g, 0.29, 0.29, 0.02, 0xdde1e5, 0, legs + 0.69, 0, 12, matPlain(0xdde1e5));
  box(g, 0.66, 0.04, 0.08, 0x8a8f96, 0, legs + 0.72, 0, matPlain(0x8a8f96));
  cyl(g, 0.06, 0.07, 0.08, 0x5f7f8f, 0, legs + 0.78, 0, 8, matPlain(0x5f7f8f));
  // kranik z przodu (+Z) przy dnie
  const tap = cyl(g, 0.025, 0.025, 0.12, steel, 0, legs + 0.14, 0.34, 6, matPlain(0xa9b0b6));
  tap.rotation.x = Math.PI / 2;
  cyl(g, 0.02, 0.025, 0.05, 0xa9b0b6, 0, legs + 0.11, 0.39, 6, matPlain(0xa9b0b6));
  box(g, 0.08, 0.015, 0.02, 0xc9573f, 0, legs + 0.18, 0.37, matPlain(0xc9573f));
  // korba (obraca się)
  const spinner = new THREE.Group();
  spinner.position.set(0, legs + 0.82, 0);
  cyl(spinner, 0.015, 0.015, 0.06, 0x8a8f96, 0, 0.01, 0, 5, matPlain(0x8a8f96));
  box(spinner, 0.2, 0.025, 0.03, 0x8a8f96, 0.1, 0.04, 0, matPlain(0x8a8f96));
  cyl(spinner, 0.02, 0.02, 0.1, 0x8a5a3c, 0.19, 0.1, 0, 6, matPlain(0x8a5a3c));
  spinner.userData.keep = true;
  g.add(spinner);
  g.userData.spinner = spinner;
  g.userData.size = { w: 0.66, d: 0.7, h: legs + 0.97 };
  return g;
}

/** Słoik miodu (≈ 12 cm): bursztynowy miód, zakrętka w kratkę (czerwona). */
export function makeJar({ honey = 0xe0a030, lid = 0xc9573f } = {}) {
  const g = new THREE.Group();
  cyl(g, 0.045, 0.045, 0.085, hex(honey), 0, 0.0425, 0, 8, matPlain(hex(honey)));
  cyl(g, 0.038, 0.045, 0.012, lighten(hex(honey), 0.3), 0, 0.091, 0, 8, matPlain(lighten(hex(honey), 0.3)));
  cyl(g, 0.048, 0.048, 0.022, hex(lid), 0, 0.108, 0, 8, matPlain(hex(lid)));
  box(g, 0.07, 0.03, 0.002, PALETTE.cream, 0, 0.045, 0.045, matPlain(PALETTE.cream));
  g.userData.size = { w: 0.096, d: 0.096, h: 0.12 };
  return g;
}

// ---------------------------------------------------------------------------
// PRZYDROŻNY STRAGAN
// ---------------------------------------------------------------------------

let standSignTexture = null;
function standSignMaterial() {
  // szyld z napisem tylko w przeglądarce (canvas); w Node/testach zwykła deska
  if (typeof document === 'undefined') return mat(PALETTE.cream);
  if (!standSignTexture) standSignTexture = textTexture('MIÓD · JABŁKA', { width: 512, height: 128, font: 'bold 66px Nunito, "Trebuchet MS", sans-serif' });
  return specialMat('standSign', () => new THREE.MeshLambertMaterial({ map: standSignTexture }));
}

/** Drewniany stragan przy drodze: daszek, stół ze słoikami miodu i skrzynką jabłek, szyld (≈ 2 × 1.2 × 2 m). */
export function makeRoadStand({ roof = 0xb5543d, seed = 1 } = {}) {
  const g = new THREE.Group();
  const rnd = seeded(seed, 3);
  const W = 2;
  const D = 1.1;
  // słupki (tylne wyższe – daszek pulpitowy)
  for (const [x, z, hh] of [[-W / 2 + 0.06, -D / 2 + 0.06, 2.0], [W / 2 - 0.06, -D / 2 + 0.06, 2.0], [-W / 2 + 0.06, D / 2 - 0.06, 1.75], [W / 2 - 0.06, D / 2 - 0.06, 1.75]]) {
    box(g, 0.09, hh, 0.09, PALETTE.woodDark, x, hh / 2, z);
  }
  const rf = box(g, W + 0.3, 0.06, D + 0.35, hex(roof), 0, 1.92, 0.05);
  rf.rotation.x = 0.22;
  // falbanka pod daszkiem
  for (let i = 0; i < 6; i++) {
    const flap = box(g, 0.34, 0.14, 0.03, i % 2 ? PALETTE.white : hex(roof), -W / 2 + 0.17 + i * 0.37, 1.7, D / 2 + 0.17);
    flap.rotation.x = 0.1;
  }
  // stół i deski z przodu
  box(g, W, 0.06, D, PALETTE.woodLight, 0, 0.85, 0);
  box(g, W, 0.75, 0.05, PALETTE.plank, 0, 0.45, D / 2 - 0.02);
  for (let i = 0; i < 4; i++) box(g, 0.035, 0.75, 0.06, PALETTE.wood, -W / 2 + 0.25 + i * 0.5, 0.45, D / 2);
  // szyld nad stołem (od frontu)
  const sign = new THREE.Mesh(new THREE.BoxGeometry(1.5, 0.36, 0.04), standSignMaterial());
  sign.position.set(0, 1.42, D / 2 - 0.02);
  sign.castShadow = true;
  g.add(sign);
  // towary w osobnych grupach (userData.goods) – widok pokazuje tylko to, co leży na stoisku
  const goods = {};
  const group = (name) => {
    const gg = new THREE.Group();
    gg.name = `goods-${name}`;
    g.add(gg);
    goods[name] = gg;
    return gg;
  };
  // słoiki miodu
  const honey = group('honey');
  for (let i = 0; i < 7; i++) {
    const jar = makeJar({ lid: i % 3 === 0 ? 0x6aa36a : 0xc9573f });
    jar.position.set(-0.85 + (i % 4) * 0.15, 0.88, 0.25 - Math.floor(i / 4) * 0.16);
    honey.add(jar);
  }
  // skrzynka z jabłkami (też śliwki i wiśnie – owoce z sadu)
  const fruit = group('fruit');
  box(fruit, 0.5, 0.14, 0.36, PALETTE.woodLight, 0.45, 0.95, 0.12);
  for (let i = 0; i < 8; i++) {
    const red = rnd() < 0.7;
    const a = new THREE.Mesh(new THREE.IcosahedronGeometry(0.045, 0), matPlain(red ? 0xd8473a : 0xb9c94e));
    a.position.set(0.3 + (i % 4) * 0.1, 1.05 + (rnd() - 0.5) * 0.02, 0.04 + Math.floor(i / 4) * 0.14);
    a.castShadow = true;
    fruit.add(a);
  }
  // koszyk z gruszkami
  const pears = group('pear');
  cyl(pears, 0.16, 0.12, 0.12, 0xc99a6a, 0.0, 0.94, -0.25, 8);
  for (let i = 0; i < 4; i++) {
    const p = new THREE.Mesh(new THREE.IcosahedronGeometry(0.04, 0), matPlain(0xc9cf5a));
    p.scale.set(1, 1.3, 1);
    p.position.set(-0.05 + (i % 2) * 0.1, 1.02, -0.3 + Math.floor(i / 2) * 0.1);
    pears.add(p);
  }
  // skrzynka z warzywami (marchew, rzodkiewka, sałata) i jajkami
  const veg = group('veg');
  box(veg, 0.42, 0.12, 0.3, PALETTE.woodLight, -0.55, 0.94, -0.28);
  for (let i = 0; i < 6; i++) {
    const c = [0xe8913a, 0xd8476a, 0x9ccc6c][i % 3];
    const v = new THREE.Mesh(new THREE.IcosahedronGeometry(0.05, 0), matPlain(c));
    v.scale.set(1, i % 3 === 0 ? 0.6 : 1, i % 3 === 0 ? 2 : 1);
    v.position.set(-0.68 + (i % 3) * 0.13, 1.02, -0.34 + Math.floor(i / 3) * 0.12);
    veg.add(v);
  }
  const price = box(g, 0.2, 0.14, 0.02, PALETTE.cream, 0.8, 0.97, 0.38);
  price.rotation.x = -0.3;
  // każda grupa scalona osobno i nietykana przez mergeStatic całego modelu (keep) – da się ją chować
  for (const gg of Object.values(goods)) {
    mergeStatic(gg, { receiveShadow: false });
    gg.userData.keep = true;
  }
  g.userData.goods = goods;
  g.userData.size = { w: W + 0.3, d: D + 0.35, h: 2.05 };
  return g;
}

// ---------------------------------------------------------------------------
// DRZEWA OWOCOWE
// ---------------------------------------------------------------------------

const TREE_KINDS = {
  //       wys. pnia, promień korony, spłaszczenie (y), liście, kwiaty, owoce, promień owocu
  apple: { trunk: 1.2, crown: 1.45, sy: 0.85, leaf: 0x6fae4f, blossom: 0xf7dfe4, fruit: [0xd8473a, 0xd8473a, 0xb9c94e], fr: 0.1, fsy: 1 },
  pear: { trunk: 1.3, crown: 1.15, sy: 1.35, leaf: 0x79b04a, blossom: 0xfaf4ea, fruit: [0xc9cf5a], fr: 0.09, fsy: 1.35 },
  plum: { trunk: 1.2, crown: 1.25, sy: 0.9, leaf: 0x5d9e48, blossom: 0xf7f1e6, fruit: [0x5e3f78], fr: 0.075, fsy: 1.15 },
  cherry: { trunk: 1.25, crown: 1.4, sy: 0.8, leaf: 0x83bd58, blossom: 0xfbe6ea, fruit: [0xc8333a], fr: 0.065, fsy: 1 },
  lime: { trunk: 1.8, crown: 2.0, sy: 1.15, leaf: 0x6aa84e, blossom: null, fruit: [0xeee6a0], fr: 0.15, fsy: 0.7 },
  // akacja (robinia): ażurowa, jasna korona, białe grona kwiatów wiosną, bez owoców do zbioru
  acacia: { trunk: 1.6, crown: 1.6, sy: 0.95, leaf: 0x9cc95e, blossom: 0xf7f1e6, fruit: [0x9a7a4a], fr: 0.07, fsy: 2.2 },
};
const UNRIPE = 0x9cbf4a;

/**
 * Drzewo owocowe (jabłoń, grusza, śliwa, wiśnia) albo lipa.
 * @param age 0..1 – młode (0.4 wielkości) → dojrzałe
 * @param unripe true – owoce jeszcze zielone (widok przebudowuje drzewo, gdy dojrzeją)
 * userData: trunk, leaves (korona), blossom (kwiaty – wiosna), fruit (owoce; u lipy – kwiaty lipy), bare (gałązki bez liści, ukryte).
 */
export function makeFruitTree({ kind = 'apple', age = 1, seed = 1, leafColor, unripe = false } = {}) {
  const k = TREE_KINDS[kind] ?? TREE_KINDS.apple;
  const rnd = seeded(seed, kind.length);
  const g = new THREE.Group();
  const R = k.crown;
  const cy = k.trunk + R * k.sy * 0.75;
  const top = cy + R * k.sy;
  const maxH = top + (kind === 'lime' ? 0.6 : 0.2);
  const wind = 0.03;

  // pień z trzema konarami
  const trunkGeos = [placed(new THREE.CylinderGeometry(0.1 * (R / 1.4), 0.17 * (R / 1.4), k.trunk + 0.4, 5, 1, true), { y: (k.trunk + 0.4) / 2 })];
  for (let i = 0; i < 3; i++) {
    const a = (i / 3) * Math.PI * 2 + rnd() * 0.8;
    const len = R * 0.7;
    trunkGeos.push(
      placed(new THREE.CylinderGeometry(0.035 * (R / 1.4), 0.07 * (R / 1.4), len, 4, 1, true), {
        x: Math.cos(a) * len * 0.3,
        y: k.trunk + 0.2 + len * 0.4,
        z: Math.sin(a) * len * 0.3,
        rx: Math.sin(a) * 0.7,
        rz: -Math.cos(a) * 0.7,
      }),
    );
  }
  const trunk = mesh(g, mergeGeometries(trunkGeos), swayMat(PALETTE.trunk, 0.01, maxH));
  trunk.name = 'trunk';

  // korona: duża bryła + 3 mniejsze wokół (ziarno przesuwa je trochę)
  const blobs = [{ x: 0, y: cy, z: 0, r: R, sy: k.sy }];
  for (let i = 0; i < 3; i++) {
    const a = (i / 3) * Math.PI * 2 + rnd() * 1.2;
    const r = R * (0.55 + rnd() * 0.15);
    blobs.push({ x: Math.cos(a) * R * 0.6, y: cy + (rnd() - 0.6) * R * 0.5, z: Math.sin(a) * R * 0.6, r, sy: k.sy * 0.9 });
  }
  if (kind === 'lime') blobs.push({ x: 0, y: cy + R * k.sy * 0.55, z: 0, r: R * 0.6, sy: 1 });
  const leafGeo = mergeGeometries(
    blobs.map((b) => placed(new THREE.IcosahedronGeometry(b.r, 0), { x: b.x, y: b.y, z: b.z, sy: b.sy, ry: rnd() * Math.PI })),
  );
  const leaves = mesh(g, leafGeo, swayMat(hex(leafColor ?? k.leaf), wind, maxH, { foliage: 1, snow: 0.9 }));
  leaves.name = 'leaves';
  leaves.userData.keep = true;

  // punkt na powierzchni korony (lekko na zewnątrz), raczej z boku i z góry
  const surface = (out = 1) => {
    const b = rnd() < 0.55 ? blobs[0] : blobs[1 + Math.floor(rnd() * 3)];
    const a = rnd() * Math.PI * 2;
    const v = -0.45 + rnd() * 1.2;
    const h = Math.sqrt(Math.max(0, 1 - Math.min(1, v * v)));
    return { x: b.x + Math.cos(a) * h * b.r * out, y: b.y + v * b.r * b.sy * out, z: b.z + Math.sin(a) * h * b.r * out };
  };

  // kwiaty (wiosna) – białe/różowe kępki
  let blossom;
  if (k.blossom !== null) {
    const geos = [];
    // gęste kępki kwiatów (zabawkowo: korona „obsypana” kwiatami)
    for (let i = 0; i < 64; i++) {
      const p = surface(0.99);
      geos.push(placed(new THREE.OctahedronGeometry(R * (0.065 + rnd() * 0.045), 0), { ...p, sy: 0.75, ry: rnd() * Math.PI, rx: rnd() * 0.6 }));
    }
    blossom = mesh(g, mergeGeometries(geos), swayMat(k.blossom, wind, maxH));
    blossom.castShadow = false;
  } else {
    blossom = new THREE.Group();
    g.add(blossom);
  }
  blossom.name = 'blossom';
  blossom.userData.keep = true;

  // owoce (u lipy – jasnożółte kwiaty)
  const ripeColor = k.fruit[Math.floor(rnd() * k.fruit.length)];
  const fruitColor = unripe && kind !== 'lime' ? new THREE.Color(UNRIPE).lerp(new THREE.Color(ripeColor), 0.25).getHex() : ripeColor;
  const fruitGeos = [];
  const count = kind === 'lime' ? 12 : kind === 'cherry' ? 10 : 14;
  for (let i = 0; i < count; i++) {
    const p = surface(0.97);
    fruitGeos.push(placed(new THREE.OctahedronGeometry(k.fr, 0), { ...p, sy: k.fsy, ry: rnd() * Math.PI, rx: (rnd() - 0.5) * 0.4 }));
    if (kind === 'cherry' && i % 2 === 0) fruitGeos.push(placed(new THREE.OctahedronGeometry(k.fr, 0), { x: p.x + 0.08, y: p.y - 0.04, z: p.z + 0.03 }));
  }
  const fruit = mesh(g, mergeGeometries(fruitGeos), swayMat(fruitColor, wind, maxH));
  fruit.name = 'fruit';
  fruit.castShadow = false;
  fruit.userData.keep = true;

  // gałązki bez liści (zima) – widok może je pokazać, gdy chowa koronę
  const twigGeos = [];
  for (let i = 0; i < 5; i++) {
    const a = (i / 5) * Math.PI * 2 + rnd() * 0.6;
    const len = R * (0.8 + rnd() * 0.3);
    twigGeos.push(
      placed(new THREE.CylinderGeometry(0.015, 0.04, len, 3, 1, true), {
        x: Math.cos(a) * len * 0.35,
        y: cy - R * 0.1 + len * 0.3,
        z: Math.sin(a) * len * 0.35,
        rx: Math.sin(a) * 0.8,
        rz: -Math.cos(a) * 0.8,
      }),
    );
  }
  const bare = mesh(g, mergeGeometries(twigGeos), swayMat(PALETTE.trunk, wind, maxH));
  bare.name = 'bare';
  bare.visible = false;
  bare.userData.keep = true;

  const s = 0.4 + 0.6 * Math.min(1, Math.max(0, age));
  g.scale.setScalar(s);
  g.userData.trunk = trunk;
  g.userData.leaves = leaves;
  g.userData.blossom = blossom;
  g.userData.fruit = fruit;
  g.userData.bare = bare;
  g.userData.kind = kind;
  // środek i promień korony (już w skali drzewa) – np. żeby powiesić rój pod konarem
  g.userData.crown = { y: cy * s, r: R * s, ry: R * k.sy * s };
  g.userData.size = { w: 2 * R * 1.6 * s, d: 2 * R * 1.6 * s, h: maxH * s };
  return g;
}

// ---------------------------------------------------------------------------
// OGRÓD: SZKLARNIA FOLIOWA, GRZĄDKA, KONEWKA
// ---------------------------------------------------------------------------

/** Tunel foliowy: łuki wzdłuż długości (Z), mleczna folia, drzwi od frontu (+Z). Środek pusty. */
export function makePolytunnel({ w = 4.4, d = 8.4, h = 2.4 } = {}) {
  const g = new THREE.Group();
  const r = w / 2;
  const sy = h / r;
  // folia: połowa walca (oś wzdłuż Z), rozciągnięta do wysokości h
  const foilGeo = new THREE.CylinderGeometry(r, r, d, 14, 1, true, Math.PI / 2, Math.PI);
  foilGeo.rotateX(Math.PI / 2);
  foilGeo.scale(1, sy, 1);
  const foil = new THREE.Mesh(foilGeo, foilMat());
  foil.userData.keep = true;
  foil.renderOrder = 2;
  g.add(foil);
  // ściany szczytowe (półkola)
  const endGeo = new THREE.CircleGeometry(r, 14, 0, Math.PI);
  endGeo.scale(1, sy, 1);
  for (const s of [-1, 1]) {
    const end = new THREE.Mesh(endGeo, foilMat());
    end.position.z = (s * d) / 2;
    end.userData.keep = true;
    end.renderOrder = 2;
    g.add(end);
  }
  // łuki (rurki) co ok. 1.4 m
  const n = Math.max(2, Math.round(d / 1.4));
  const hoopGeo = new THREE.TorusGeometry(r, 0.035, 3, 12, Math.PI);
  hoopGeo.scale(1, sy, 1);
  for (let i = 0; i <= n; i++) {
    const hoop = new THREE.Mesh(hoopGeo, mat(0xdde1e5));
    hoop.position.z = -d / 2 + (i * d) / n;
    hoop.castShadow = true;
    g.add(hoop);
  }
  // rurka w kalenicy i deski u dołu
  box(g, 0.05, 0.05, d, 0xdde1e5, 0, h, 0);
  for (const s of [-1, 1]) box(g, 0.06, 0.18, d + 0.06, PALETTE.wood, s * (r - 0.02), 0.09, 0);
  // drzwi od frontu: drewniana rama
  const dz = d / 2 + 0.02;
  const dh = Math.min(1.95, h - 0.25);
  for (const s of [-1, 1]) box(g, 0.08, dh, 0.08, PALETTE.woodLight, s * 0.5, dh / 2, dz);
  box(g, 1.08, 0.08, 0.08, PALETTE.woodLight, 0, dh, dz);
  box(g, 1.0, 0.06, 0.05, PALETTE.woodLight, 0, dh * 0.5, dz + 0.02);
  const diag = box(g, 0.05, Math.hypot(0.92, dh * 0.5), 0.04, PALETTE.woodLight, 0, dh * 0.25, dz + 0.03);
  diag.rotation.z = Math.atan2(0.92, dh * 0.5);
  g.userData.door = new THREE.Vector3(0, 0, d / 2 + 0.5);
  g.userData.inside = { x: 0, z: 0, w: w - 0.4, d: d - 0.4 };
  g.userData.size = { w, d, h };
  return g;
}

/** Podniesiona grządka: rama z desek wokół kwadratu size × size (bez ziemi – ziemię rysuje widok). */
export function makeGardenBed({ size = 2, color = PALETTE.plank, height = 0.15 } = {}) {
  const g = new THREE.Group();
  const t = 0.06;
  const half = size / 2 + t / 2;
  const c = hex(color);
  box(g, size + 2 * t, height, t, c, 0, height / 2, half);
  box(g, size + 2 * t, height, t, c, 0, height / 2, -half);
  box(g, t, height, size, c, half, height / 2, 0);
  box(g, t, height, size, c, -half, height / 2, 0);
  for (const [x, z] of [[-1, -1], [1, -1], [-1, 1], [1, 1]]) box(g, t + 0.02, height + 0.05, t + 0.02, PALETTE.woodDark, x * half, (height + 0.05) / 2, z * half);
  g.userData.size = { w: size + 2 * t, d: size + 2 * t, h: height };
  g.userData.inner = { x: 0, z: 0, w: size, d: size };
  return g;
}

/** Konewka (≈ 0.35 m): zielona albo ocynkowana (color: '#b8bec4'). Dzióbek w stronę +Z. */
export function makeWateringCan({ color = '#6aa36a' } = {}) {
  const root = new THREE.Group();
  const g = new THREE.Group();
  g.scale.setScalar(0.75);
  root.add(g);
  const c = hex(color);
  const m = matPlain(c);
  const dark = matPlain(darken(c, 0.2));
  cyl(g, 0.09, 0.1, 0.2, c, 0, 0.1, 0, 10, m);
  cyl(g, 0.06, 0.09, 0.04, c, 0, 0.22, -0.01, 10, m);
  cyl(g, 0.045, 0.045, 0.02, c, 0, 0.245, -0.02, 8, dark);
  // dzióbek
  const spout = cyl(g, 0.012, 0.022, 0.26, c, 0, 0.16, 0.17, 6, m);
  spout.rotation.x = 0.95;
  const rose = cyl(g, 0.035, 0.015, 0.04, c, 0, 0.245, 0.285, 8, dark);
  rose.rotation.x = 0.95;
  // pałąk u góry i uchwyt z tyłu
  const handle = new THREE.Mesh(new THREE.TorusGeometry(0.08, 0.01, 3, 8, Math.PI), m);
  handle.rotation.y = Math.PI / 2;
  handle.position.set(0, 0.23, -0.02);
  handle.castShadow = true;
  g.add(handle);
  const back = new THREE.Mesh(new THREE.TorusGeometry(0.05, 0.01, 3, 6, Math.PI), m);
  back.rotation.set(0, Math.PI / 2, -Math.PI / 2);
  back.position.set(0, 0.12, -0.1);
  g.add(back);
  root.userData.size = { w: 0.15, d: 0.36, h: 0.24 };
  return root;
}

// ---------------------------------------------------------------------------
// STARA STODOŁA (RUINA)
// ---------------------------------------------------------------------------

/** Zrujnowana stodoła (≈ 7 × 5 × 4 m): brakujące deski, zapadnięty dach z dziurami, szare drewno, deska na ziemi. */
export function makeRuinedBarn({ seed = 7, w = 7, d = 5 } = {}) {
  const g = new THREE.Group();
  const rnd = seeded(seed, 11);
  const greys = [0x9a948a, 0x8a847a, 0xa39d92, 0x7f786e];
  const grey = () => greys[Math.floor(rnd() * greys.length)];
  const H = 2.5;
  const base = 0.25;
  const rh = 1.25;
  // podmurówka z kamieni (miejscami wykruszona)
  for (const s of [-1, 1]) {
    box(g, w + 0.2, base, 0.3, PALETTE.stoneDark, 0, base / 2, s * d / 2);
    box(g, 0.3, base, d, PALETTE.stoneDark, s * w / 2, base / 2, 0);
  }
  // klepisko w środku
  const floor = new THREE.Mesh(new THREE.PlaneGeometry(w - 0.2, d - 0.2), mat(0x8a7a62));
  floor.rotation.x = -Math.PI / 2;
  floor.position.y = 0.02;
  floor.receiveShadow = true;
  g.add(floor);
  // narożne słupy i belka oczepowa (jedna lekko przekrzywiona)
  for (const [x, z] of [[-1, -1], [1, -1], [-1, 1], [1, 1]]) box(g, 0.2, H, 0.2, 0x6f6a64, (x * w) / 2, base + H / 2, (z * d) / 2);
  for (const s of [-1, 1]) {
    const beam = box(g, w, 0.16, 0.16, 0x6f6a64, 0, base + H, (s * d) / 2);
    if (s < 0) beam.rotation.z = 0.02;
  }
  // deski pionowe – co któraś brakuje albo jest ułamana
  const plankW = 0.32;
  const wallPlanks = (len, fixed, alongX, sideSign, doorHalf = 0) => {
    const n = Math.floor(len / plankW);
    for (let i = 0; i < n; i++) {
      const t = -len / 2 + plankW * (i + 0.5);
      if (Math.abs(t) < doorHalf) continue;
      const r = rnd();
      if (r < 0.16) continue; // brak deski
      const hh = r < 0.3 ? H * (0.35 + rnd() * 0.4) : H;
      const x = alongX ? t : fixed;
      const z = alongX ? fixed : t;
      const p = box(g, alongX ? plankW - 0.03 : 0.05, hh, alongX ? 0.05 : plankW - 0.03, grey(), x, base + hh / 2, z);
      if (r > 0.92) p.rotation[alongX ? 'z' : 'x'] = (rnd() - 0.5) * 0.12;
      p.position[alongX ? 'z' : 'x'] += sideSign * 0.02;
    }
  };
  wallPlanks(w, -d / 2, true, -1);
  wallPlanks(w, d / 2, true, 1, 1.4); // od frontu otwór po wrotach
  wallPlanks(d, -w / 2, false, -1);
  wallPlanks(d, w / 2, false, 1);
  // szczyty – cienkie trójkąty (jeden z dziurą)
  for (const s of [-1, 1]) {
    const gb = new THREE.Mesh(gableGeometry(0.06, d, rh), mat(grey()));
    gb.position.set((s * w) / 2, base + H, 0);
    gb.castShadow = true;
    g.add(gb);
  }
  box(g, 0.08, 0.4, 0.6, 0x4a3f36, w / 2 + 0.01, base + H + 0.45, 0.3);
  // dach: deski wzdłuż spadku, w środku zapadnięty, część brakuje
  const half = d / 2;
  const theta = Math.atan2(rh, half);
  const slope = Math.hypot(half, rh);
  const over = 0.3;
  const stripW = 0.5;
  const nStrips = Math.round((w + 0.4) / stripW);
  const roofGreys = [0x6f6a64, 0x7a746c, 0x666a5a, 0x7f8a6a];
  for (const s of [1, -1]) {
    for (let i = 0; i < nStrips; i++) {
      const x = -(w + 0.4) / 2 + stripW * (i + 0.5);
      const u = x / (w / 2);
      const r = rnd();
      // dziury: na froncie większa w środku, z tyłu pojedyncze
      if ((s > 0 && Math.abs(u + 0.15) < 0.22 && r < 0.85) || r < 0.1) continue;
      const sag = 0.16 * Math.max(0, 1 - u * u);
      const th = theta + sag;
      const len = (r < 0.25 ? 0.55 + rnd() * 0.3 : 1) * (slope + over);
      const strip = new THREE.Mesh(new THREE.BoxGeometry(stripW - 0.04, 0.08, len), mat(roofGreys[Math.floor(rnd() * roofGreys.length)]));
      // górny koniec deski przy kalenicy; deska opada w stronę okapu
      const ridgeY = base + H + rh - sag * 1.2;
      strip.position.set(x, ridgeY - Math.sin(th) * (len / 2) + 0.06, s * Math.cos(th) * (len / 2));
      strip.rotation.x = s * th;
      strip.castShadow = true;
      strip.receiveShadow = true;
      g.add(strip);
    }
    // krokwie (widać je przez dziury)
    for (let i = 0; i < 6; i++) {
      const x = -w / 2 + 0.3 + (i * (w - 0.6)) / 5;
      const u = x / (w / 2);
      const sag = 0.16 * Math.max(0, 1 - u * u);
      const th = theta + sag;
      const rf = box(g, 0.1, 0.12, slope, 0x5f5a54, x, base + H + rh - sag * 1.2 - Math.sin(th) * (slope / 2) - 0.02, s * Math.cos(th) * (slope / 2));
      rf.rotation.x = s * th;
    }
  }
  // kalenica (przegięta w środku)
  for (const sd of [-1, 1]) {
    const rg = box(g, w / 2, 0.14, 0.18, 0x5f5a54, (sd * w) / 4, base + H + rh - 0.1, 0);
    rg.rotation.z = sd * 0.06;
  }
  // jedno skrzydło wrót wisi krzywo, drugie leży na ziemi
  const wing = new THREE.Group();
  box(wing, 1.3, 2.2, 0.08, grey(), 0.65, 1.1, 0);
  wing.position.set(-1.4, base, d / 2 + 0.06);
  wing.rotation.set(0, 0.7, -0.06);
  g.add(wing);
  const fallen = box(g, 1.3, 0.08, 2.0, grey(), 1.7, 0.05, d / 2 + 0.75);
  fallen.rotation.y = 0.35;
  // deska oparta o ścianę i kilka na ziemi
  const lean = box(g, 0.28, 2.4, 0.05, grey(), -w / 2 - 0.35, 1.1, -0.8);
  lean.rotation.z = -0.3;
  for (let i = 0; i < 3; i++) {
    const p = box(g, 1.4 + rnd() * 0.6, 0.05, 0.25, grey(), -1 + i * 1.3 + rnd() * 0.3, 0.03 + i * 0.02, -d / 2 - 0.35 - rnd() * 0.2);
    p.rotation.y = (rnd() - 0.5) * 0.8;
  }
  // pokrzywy i chwasty pod ścianami
  for (let i = 0; i < 7; i++) {
    const a = rnd() * Math.PI * 2;
    const weed = new THREE.Mesh(new THREE.IcosahedronGeometry(0.25 + rnd() * 0.2, 0), mat(rnd() < 0.5 ? 0x6a9a4a : 0x7fa856, {}, { snow: 1 }));
    weed.scale.set(1, 0.8, 1);
    const onX = rnd() < 0.5;
    weed.position.set(onX ? (w / 2 + 0.3) * Math.sign(Math.cos(a)) : Math.cos(a) * w * 0.45, 0.15, onX ? Math.sin(a) * d * 0.45 : (d / 2 + 0.3) * Math.sign(Math.sin(a)));
    weed.castShadow = true;
    g.add(weed);
  }
  g.userData.door = new THREE.Vector3(0, 0, d / 2 + 0.8);
  g.userData.size = { w, d, h: base + H + rh };
  return g;
}

// ---------------------------------------------------------------------------
// STAW
// ---------------------------------------------------------------------------

/** Mały, nieregularny staw (płaski): woda na y≈0.02, błotnisty brzeg, kamienie, trzcina i pałki. userData.water – tafla. */
export function makePond({ w = 7, d = 5, seed = 3 } = {}) {
  const g = new THREE.Group();
  const rnd = seeded(seed, 5);
  const N = 16;
  const rad = [];
  for (let i = 0; i < N; i++) rad.push(0.86 + rnd() * 0.14);
  const outline = (k) => {
    const shape = new THREE.Shape();
    for (let i = 0; i < N; i++) {
      const a = (i / N) * Math.PI * 2;
      const r = rad[i] * k;
      const x = Math.cos(a) * (w / 2) * r;
      const y = Math.sin(a) * (d / 2) * r;
      if (i === 0) shape.moveTo(x, y);
      else shape.lineTo(x, y);
    }
    shape.closePath();
    const geo = new THREE.ShapeGeometry(shape);
    geo.rotateX(-Math.PI / 2);
    return geo;
  };
  const mud = new THREE.Mesh(outline(1), mat(0x8a6a4a, {}, { snow: 1 }));
  mud.position.y = 0.008;
  mud.receiveShadow = true;
  g.add(mud);
  const deep = new THREE.Mesh(outline(0.55), mat(PALETTE.waterDeep, {}, { snow: 0 }));
  deep.position.y = 0.012;
  g.add(deep);
  const water = new THREE.Mesh(outline(0.86), waterMat());
  water.position.y = 0.02;
  water.receiveShadow = true;
  water.userData.keep = true;
  g.add(water);
  // kamienie na brzegu
  for (let i = 0; i < 11; i++) {
    const t = rnd();
    const a = t * Math.PI * 2;
    const idx = Math.floor(t * N) % N;
    const r = rad[idx] * (0.9 + rnd() * 0.08);
    const s = 0.18 + rnd() * 0.18;
    const st = new THREE.Mesh(new THREE.IcosahedronGeometry(s, 0), mat(rnd() < 0.5 ? PALETTE.stone : PALETTE.stoneDark, {}, { snow: 1 }));
    st.scale.set(1.2, 0.45, 1);
    st.rotation.y = rnd() * Math.PI;
    st.position.set(Math.cos(a) * (w / 2) * r, s * 0.15, Math.sin(a) * (d / 2) * r);
    st.castShadow = true;
    g.add(st);
  }
  // trzcina i pałki – dwie kępy na brzegu (kołyszą się)
  const reedGeos = [];
  const catGeos = [];
  for (const ca of [0.6 + rnd() * 0.5, 3.4 + rnd() * 0.6]) {
    const idx = Math.floor((ca / (Math.PI * 2)) * N) % N;
    const cx = Math.cos(ca) * (w / 2) * rad[idx] * 0.88;
    const cz = Math.sin(ca) * (d / 2) * rad[idx] * 0.88;
    for (let i = 0; i < 7; i++) {
      const x = cx + (rnd() - 0.5) * 0.8;
      const z = cz + (rnd() - 0.5) * 0.6;
      const h = 0.9 + rnd() * 0.6;
      reedGeos.push(placed(new THREE.ConeGeometry(0.03, h, 3), { x, y: h / 2, z, rx: (rnd() - 0.5) * 0.25, rz: (rnd() - 0.5) * 0.25 }));
      if (i % 2 === 0) catGeos.push(placed(new THREE.CylinderGeometry(0.035, 0.035, 0.18, 5), { x, y: h * 0.82, z }));
    }
  }
  const maxH = 1.6;
  mesh(g, mergeGeometries(reedGeos), swayMat(0x6f9a4a, 0.08, maxH, { foliage: 0.8, snow: 0.5 }));
  mesh(g, mergeGeometries(catGeos), swayMat(0x7d5236, 0.08, maxH));
  // liście grzybieni
  for (let i = 0; i < 3; i++) {
    const a = rnd() * Math.PI * 2;
    const pad = new THREE.Mesh(new THREE.CylinderGeometry(0.22, 0.22, 0.01, 7, 1, false, 0.3, Math.PI * 1.8), matPlain(0x5d9e48));
    pad.position.set(Math.cos(a) * w * 0.22, 0.026, Math.sin(a) * d * 0.22);
    pad.rotation.y = rnd() * Math.PI;
    g.add(pad);
  }
  g.userData.water = water;
  g.userData.size = { w, d, h: maxH };
  return g;
}

// ---------------------------------------------------------------------------
// WIADRO Z RESZTKAMI
// ---------------------------------------------------------------------------

/** Wiadro z resztkami z kuchni (obierki, liście kapusty, ogryzki) – „resztki dla świnki”. */
export function makeScrapsBucket({ color = 0xb8bec4 } = {}) {
  const g = new THREE.Group();
  const c = hex(color);
  cyl(g, 0.14, 0.11, 0.26, c, 0, 0.13, 0, 10, matPlain(c));
  const rim = new THREE.Mesh(new THREE.TorusGeometry(0.14, 0.012, 3, 10), matPlain(lighten(c, 0.2)));
  rim.rotation.x = Math.PI / 2;
  rim.position.y = 0.26;
  g.add(rim);
  cyl(g, 0.13, 0.13, 0.02, 0x9a7a52, 0, 0.25, 0, 10, matPlain(0x9a7a52));
  // obierki i resztki
  const bits = [
    [0xe8913a, 0.05, 0.28, 0.02, 0.6],
    [0xe8913a, -0.04, 0.29, -0.05, -0.4],
    [0xe0c27a, -0.06, 0.28, 0.05, 1.2],
    [0xe0c27a, 0.02, 0.3, -0.02, 0.2],
    [0x8cc265, 0.0, 0.3, 0.06, 0.9],
    [0x9ccc6c, -0.07, 0.29, -0.01, 2.1],
    [0xd8473a, 0.06, 0.3, -0.05, 0],
    [0xc99a6a, 0.04, 0.31, 0.03, 1.7],
  ];
  bits.forEach(([col, x, y, z, rot], i) => {
    const geo = i < 4 ? new THREE.BoxGeometry(0.09, 0.015, 0.025) : i < 6 ? new THREE.OctahedronGeometry(0.05, 0) : new THREE.IcosahedronGeometry(0.03, 0);
    const b = new THREE.Mesh(geo, matPlain(col));
    b.position.set(x, y, z);
    b.rotation.set(rot * 0.3, rot, rot * 0.2);
    if (i >= 4 && i < 6) b.scale.set(1, 0.35, 1);
    g.add(b);
  });
  // pałąk
  const handle = new THREE.Mesh(new THREE.TorusGeometry(0.14, 0.008, 3, 10, Math.PI), matPlain(0x8a8f96));
  handle.position.y = 0.26;
  handle.rotation.y = 0.4;
  g.add(handle);
  g.userData.size = { w: 0.28, d: 0.28, h: 0.4 };
  return g;
}

// ---------------------------------------------------------------------------
// ZAGRODA DLA ŚWINKI
// ---------------------------------------------------------------------------

/**
 * Zagroda dla świnki: mała budka z desek (wymiary z buildings.json → pigPen.body) z dachem pulpitowym krytym słomą,
 * wejście od frontu (+Z). Z opcją pen (domyślnie) – także niski płot z żerdzi, błotko i korytko na wybiegu
 * (podgląd budowy). W gospodarstwie płot z bramą, koryto i poidło rysuje farmView (pen: false), jak przy chlewiku –
 * w tych samych punktach, po których chodzi świnka w symulacji (src/sim/nav/sites.js).
 */
export function makePigPen({ level = 1, pen = true } = {}) {
  const levels = buildingsData.pigPen.levels;
  const def = levels[Math.min(Math.max(1, level), levels.length) - 1];
  const { w, d, h } = def.body;
  const g = new THREE.Group();
  const wall = 0xc99a6a;
  const base = 0.12;
  box(g, w + 0.12, base, d + 0.12, PALETTE.stoneDark, 0, base / 2, 0);
  box(g, w, h, d, wall, 0, base + h / 2, 0);
  // pionowe deski (listwy) na froncie i bokach
  for (let x = -w / 2 + 0.2; x < w / 2; x += 0.32) box(g, 0.05, h, d + 0.03, darken(wall, 0.2), x, base + h / 2, 0);
  for (let z = -d / 2 + 0.2; z < d / 2; z += 0.32) box(g, w + 0.03, h, 0.05, darken(wall, 0.2), 0, base + h / 2, z);
  for (const [x, z] of [[-w / 2, -d / 2], [w / 2, -d / 2], [-w / 2, d / 2], [w / 2, d / 2]]) box(g, 0.12, h + 0.05, 0.12, PALETTE.woodDark, x, base + h / 2, z);
  // tył wyżej: deska pod dachem i trójkąty po bokach (dach pulpitowy opada do przodu)
  const tilt = 0.24;
  const rise = Math.tan(tilt) * d;
  box(g, w, rise, 0.08, wall, 0, base + h + rise / 2, -d / 2 + 0.04);
  const tri = new THREE.Shape();
  tri.moveTo(-d / 2, 0);
  tri.lineTo(d / 2, 0);
  tri.lineTo(d / 2, rise); // po obrocie wysoki róg ląduje z tyłu (−Z)
  tri.closePath();
  const triGeo = new THREE.ExtrudeGeometry(tri, { depth: 0.06, bevelEnabled: false });
  triGeo.rotateY(Math.PI / 2);
  for (const s of [-1, 1]) mesh(g, triGeo, mat(wall), (s * w) / 2 - (s > 0 ? 0.06 : 0), base + h, 0);
  // strzecha: gruba słomiana płyta + ciemniejszy brzeg
  const roofY = base + h + rise / 2 + 0.1;
  const roof = box(g, w + 0.5, 0.16, d / Math.cos(tilt) + 0.5, PALETTE.straw, 0, roofY, 0.05);
  roof.rotation.x = tilt;
  const eave = box(g, w + 0.52, 0.08, 0.14, 0xc9a24a, 0, roofY - Math.sin(tilt) * (d / 2 + 0.3) - 0.05, d / 2 + 0.33);
  eave.rotation.x = tilt;
  // wejście dla świnki + wysypana słoma
  box(g, 0.85, 0.75, 0.04, 0x4a3426, -w * 0.18, base + 0.38, d / 2 + 0.01);
  box(g, 0.95, 0.06, 0.08, PALETTE.woodDark, -w * 0.18, base + 0.78, d / 2 + 0.03);
  box(g, 0.9, 0.04, 0.45, PALETTE.straw, -w * 0.18, 0.04, d / 2 + 0.25);
  // tabliczka z serduszkiem (zabawkowo)
  box(g, 0.42, 0.26, 0.04, PALETTE.cream, w * 0.25, base + h * 0.62, d / 2 + 0.03);
  const heart = box(g, 0.1, 0.1, 0.02, 0xe07a8a, w * 0.25, base + h * 0.62, d / 2 + 0.06);
  heart.rotation.z = Math.PI / 4;
  if (pen) {
    // wybieg jak w symulacji: od frontu budki do końca footprintu
    const fp = def.footprint;
    const x0 = fp[0] + 0.4;
    const x1 = fp[2] - 0.4;
    const z0 = d / 2 + 0.3;
    const z1 = fp[3] - 0.4;
    const post = (x, z) => box(g, 0.1, 0.85, 0.1, PALETTE.woodDark, x, 0.42, z);
    const rails = (ax, az, bx, bz) => {
      const len = Math.hypot(bx - ax, bz - az);
      const n = Math.max(1, Math.round(len / 1.1));
      for (let k = 0; k <= n; k++) post(ax + ((bx - ax) * k) / n, az + ((bz - az) * k) / n);
      for (const y of [0.3, 0.68]) {
        const r = box(g, len, 0.07, 0.06, PALETTE.woodLight, (ax + bx) / 2, y, (az + bz) / 2);
        r.rotation.y = -Math.atan2(bz - az, bx - ax);
      }
    };
    rails(x0, z0, x0, z1);
    rails(x1, z0, x1, z1);
    rails(x0, z1, -0.9, z1);
    rails(0.9, z1, x1, z1);
    rails(x0, z0, -w / 2, z0);
    rails(w / 2, z0, x1, z0);
    // błotko
    const mud = new THREE.Mesh(new THREE.CircleGeometry(1, 12), mat(0x7a5238, {}, { snow: 0.6 }));
    mud.rotation.x = -Math.PI / 2;
    mud.scale.set(1.1, 0.75, 1);
    mud.position.set(0.7, 0.03, (z0 + z1) / 2 + 0.3);
    mud.receiveShadow = true;
    g.add(mud);
    // korytko z paszą
    box(g, 1.0, 0.22, 0.42, PALETTE.woodDark, x0 + 0.8, 0.11, z0 + 0.5);
    box(g, 0.9, 0.06, 0.3, PALETTE.feed, x0 + 0.8, 0.2, z0 + 0.5);
  }
  g.userData.size = { w, d, h: base + h + rise + 0.2 };
  g.userData.door = new THREE.Vector3(0, 0, d / 2 + 0.6);
  return g;
}

// ---------------------------------------------------------------------------
// RÓJ NA GAŁĘZI
// ---------------------------------------------------------------------------

/**
 * Rój: „winogrono” pszczół zwisające z gałęzi (początek układu = miejsce zaczepienia, rój wisi w dół ok. 0,6 m).
 * post: true – z suchą tyczką i bocznym konarem (gdy w pobliżu nie ma drzewa); wtedy początek = ziemia.
 * branch – długość konara w stronę −X (do pnia drzewa), lekko wznoszącego się.
 * userData.cluster – grupa roju (widok lekko nią kołysze), userData.top – lokalny punkt zaczepienia.
 */
export function makeSwarm({ post = false, seed = 5, branch = 0 } = {}) {
  const g = new THREE.Group();
  const rnd = seeded(seed, 13);
  const cluster = new THREE.Group();
  const dark = [];
  const amber = [];
  for (let i = 0; i < 46; i++) {
    const v = rnd();
    const y = -0.05 - v * 0.6;
    // kształt kropli: najszerszy w 1/3 wysokości
    const r = 0.26 * Math.sin(Math.PI * Math.min(1, v * 1.15 + 0.08)) * (0.75 + rnd() * 0.3);
    const a = rnd() * Math.PI * 2;
    const s = 0.05 + rnd() * 0.035;
    (i % 3 === 0 ? amber : dark).push(placed(new THREE.IcosahedronGeometry(s, 0), { x: Math.cos(a) * r, y, z: Math.sin(a) * r, sy: 0.8, ry: rnd() * 3 }));
  }
  mesh(cluster, mergeGeometries(dark), matPlain(0x6a4a24));
  mesh(cluster, mergeGeometries(amber), matPlain(0xd9a030));
  const top = new THREE.Vector3(0, 0, 0);
  if (post) {
    // sucha tyczka z bocznym konarem; rój wisi na końcu konara
    const pole = cyl(g, 0.05, 0.08, 2.4, PALETTE.trunk, 0, 1.2, 0, 5);
    pole.rotation.z = 0.04;
    const arm = cyl(g, 0.03, 0.05, 0.9, PALETTE.trunk, 0.4, 2.05, 0, 5);
    arm.rotation.z = Math.PI / 2 - 0.25;
    const twig = cyl(g, 0.015, 0.025, 0.35, PALETTE.trunk, 0.7, 2.25, 0.05, 4);
    twig.rotation.z = -0.5;
    top.set(0.78, 1.98, 0);
  }
  // kawałek gałązki, na której wisi rój
  cyl(cluster, 0.02, 0.03, 0.5, PALETTE.trunk, 0, 0.02, 0, 4).rotation.z = Math.PI / 2;
  if (branch > 0) {
    // konar od pnia: opada lekko ku końcowi, na którym wisi rój
    const len = Math.hypot(branch, branch * 0.25);
    const limb = cyl(g, 0.035, 0.07, len, PALETTE.trunk, -branch / 2, branch * 0.125 + 0.02, 0, 5);
    limb.rotation.z = Math.PI / 2 - Math.atan2(branch * 0.25, branch);
  }
  cluster.position.copy(top);
  cluster.userData.keep = true;
  g.add(cluster);
  g.userData.cluster = cluster;
  g.userData.top = top;
  g.userData.size = { w: 0.6, d: 0.6, h: post ? 2.4 : 0.7 };
  return g;
}

registerModel('rabbit', makeRabbitShared);
registerModel('hutch', makeHutch);
// ul: kolor z HIVE_COLORS wg ziarna (id budynku), trochę większy niż w naturze – żeby było go widać z daleka
registerModel('hive', (o = {}) => {
  const color = o.color ?? HIVE_COLORS[Math.abs(o.seed ?? 0) % HIVE_COLORS.length];
  const g = makeHive({ ...o, color });
  const s = o.scale ?? 1.2;
  const wrap = new THREE.Group();
  g.scale.setScalar(s);
  wrap.add(g);
  wrap.userData.entrance = g.userData.entrance.clone().multiplyScalar(s);
  wrap.userData.size = { w: g.userData.size.w * s, d: g.userData.size.d * s, h: g.userData.size.h * s };
  return wrap;
});
registerModel('greenhouse', (o = {}) => {
  const lv = buildingsData.greenhouse.levels;
  const body = lv[Math.min(Math.max(1, o.level ?? 1), lv.length) - 1].body;
  return makePolytunnel({ w: body.w, d: body.d, h: body.h });
});
registerModel('pigPen', makePigPen);
registerModel('swarm', makeSwarm);
registerModel('beePavilion', makeBeePavilion);
registerModel('honeyExtractor', makeHoneyExtractor);
registerModel('roadStand', makeRoadStand);
registerModel('fruitTree', makeFruitTree);
registerModel('polytunnel', makePolytunnel);
registerModel('gardenBed', makeGardenBed);
registerModel('wateringCan', makeWateringCan);
registerModel('ruinedBarn', makeRuinedBarn);
registerModel('pond', makePond);
registerModel('scrapsBucket', makeScrapsBucket);
registerModel('jar', makeJar);
