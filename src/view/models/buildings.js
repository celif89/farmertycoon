// Budynki low-poly: domy, kościółek, sklep, kurnik, studnia, kapliczka, płoty...
import * as THREE from 'three';
import { PALETTE } from '../palette.js';
import { mat, windowMaterials } from '../materials.js';
import { box, cyl, gableGeometry, gableRoof, textTexture, stripeTexture } from './parts.js';
import { registerModel } from './registry.js';

/** Okno z ramą (i opcjonalnie okiennicami). Okno patrzy w +Z. */
function windowPart(parent, x, y, z, rotY, { w = 0.62, h = 0.72, light = 0, shutters = null } = {}) {
  const g = new THREE.Group();
  box(g, w + 0.16, h + 0.16, 0.08, PALETTE.white);
  box(g, w, h, 0.1, 0, 0, 0, 0.02, windowMaterials[light % windowMaterials.length]);
  box(g, w + 0.05, 0.05, 0.12, PALETTE.white, 0, 0, 0.03);
  box(g, 0.05, h + 0.05, 0.12, PALETTE.white, 0, 0, 0.03);
  box(g, w + 0.3, 0.08, 0.16, PALETTE.white, 0, -h / 2 - 0.1, 0.04);
  if (shutters !== null) {
    box(g, w * 0.48, h + 0.1, 0.06, shutters, -w * 0.75 - 0.06, 0, 0.02);
    box(g, w * 0.48, h + 0.1, 0.06, shutters, w * 0.75 + 0.06, 0, 0.02);
  }
  g.position.set(x, y, z);
  g.rotation.y = rotY;
  parent.add(g);
  return g;
}

function door(parent, x, y, z, rotY, color = PALETTE.door, w = 0.9, h = 1.7) {
  const g = new THREE.Group();
  box(g, w + 0.18, h + 0.12, 0.08, PALETTE.white, 0, 0.04, 0);
  box(g, w, h, 0.12, color, 0, 0, 0.02);
  box(g, w * 0.8, 0.06, 0.14, PALETTE.woodDark, 0, h * 0.2, 0.03);
  const knob = new THREE.Mesh(new THREE.SphereGeometry(0.05, 6, 4), mat(0xe8c060));
  knob.position.set(w * 0.32, 0, 0.1);
  g.add(knob);
  g.position.set(x, y + h / 2, z);
  g.rotation.y = rotY;
  parent.add(g);
  return g;
}

/**
 * Dom wiejski. Front (drzwi) w stronę +Z, grzbiet dachu wzdłuż X.
 * Zwraca grupę; userData.chimney – lokalna pozycja komina (dla dymu), userData.door – pozycja drzwi.
 */
export function makeHouse({ w = 5.6, d = 4.4, h = 2.6, wall = PALETTE.walls[0], roof = PALETTE.roofs[0], shutters = null, light = 0, chimney = true, porch = false } = {}) {
  const g = new THREE.Group();
  const base = 0.35;
  box(g, w + 0.3, base, d + 0.3, PALETTE.stone, 0, base / 2, 0);
  box(g, w, h, d, wall, 0, base + h / 2, 0);
  const rh = d * 0.42;
  const gable = new THREE.Mesh(gableGeometry(w, d, rh), mat(wall));
  gable.position.y = base + h;
  gable.castShadow = true;
  g.add(gable);
  const r = gableRoof(w, d, rh, roof, { ridgeColor: roof });
  r.position.y = base + h;
  g.add(r);
  // belka pod dachem
  box(g, w + 0.1, 0.14, d + 0.1, PALETTE.woodDark, 0, base + h, 0);

  const wy = base + h * 0.55;
  door(g, -w * 0.12, base, d / 2 + 0.01, 0);
  windowPart(g, -w * 0.36, wy, d / 2 + 0.02, 0, { light, shutters });
  windowPart(g, w * 0.25, wy, d / 2 + 0.02, 0, { light: light + 1, shutters });
  windowPart(g, -w * 0.25, wy, -d / 2 - 0.02, Math.PI, { light: light + 2 });
  windowPart(g, w * 0.25, wy, -d / 2 - 0.02, Math.PI, { light });
  windowPart(g, w / 2 + 0.02, wy, 0, Math.PI / 2, { light: light + 1, w: 0.5 });
  windowPart(g, -w / 2 - 0.02, wy, 0, -Math.PI / 2, { light: light + 2, w: 0.5 });
  // małe okienko na strychu
  windowPart(g, w / 2 + 0.02, base + h + rh * 0.35, 0, Math.PI / 2, { w: 0.35, h: 0.4, light: light + 2 });
  // schodek przed drzwiami
  box(g, 1.3, 0.2, 0.6, PALETTE.stone, -w * 0.12, 0.1, d / 2 + 0.35);

  if (chimney) {
    const cx = w * 0.28;
    const cz = -d * 0.18;
    const ch = rh * 0.9 + 0.9;
    box(g, 0.55, ch, 0.55, 0xc07a5a, cx, base + h + ch / 2 + 0.1, cz);
    box(g, 0.7, 0.15, 0.7, 0xa86a50, cx, base + h + ch + 0.15, cz);
    g.userData.chimney = new THREE.Vector3(cx, base + h + ch + 0.3, cz);
  }
  if (porch) {
    // ławeczka przy domu
    const bench = makeBench();
    bench.position.set(w * 0.05, 0, d / 2 + 0.7);
    bench.scale.setScalar(0.8);
    g.add(bench);
  }
  // doniczki z kwiatami pod oknami
  for (const x of [-w * 0.36, w * 0.25]) {
    box(g, 0.7, 0.18, 0.22, 0xc0704a, x, wy - 0.55, d / 2 + 0.16);
    for (let i = -1; i <= 1; i++) {
      const f = new THREE.Mesh(new THREE.IcosahedronGeometry(0.1, 0), mat(PALETTE.flower[(i + 3 + light) % PALETTE.flower.length]));
      f.position.set(x + i * 0.22, wy - 0.4, d / 2 + 0.16);
      g.add(f);
    }
  }
  g.userData.door = new THREE.Vector3(-w * 0.12, 0, d / 2 + 0.9);
  return g;
}

export function makeBench() {
  const g = new THREE.Group();
  box(g, 1.6, 0.08, 0.45, PALETTE.woodLight, 0, 0.45, 0);
  box(g, 1.6, 0.35, 0.07, PALETTE.woodLight, 0, 0.7, -0.22);
  for (const x of [-0.65, 0.65]) box(g, 0.1, 0.45, 0.4, PALETTE.woodDark, x, 0.22, 0);
  return g;
}

export function makeChurch() {
  const g = new THREE.Group();
  // nawa: dom obrócony tak, by szczyt patrzył w +Z
  const naveLen = 9;
  const naveW = 5.4;
  const nave = new THREE.Group();
  const base = 0.4;
  const h = 4;
  box(nave, naveLen + 0.3, base, naveW + 0.3, PALETTE.stone, 0, base / 2, 0);
  box(nave, naveLen, h, naveW, PALETTE.white, 0, base + h / 2, 0);
  const rh = naveW * 0.55;
  const gable = new THREE.Mesh(gableGeometry(naveLen, naveW, rh), mat(PALETTE.white));
  gable.position.y = base + h;
  nave.add(gable);
  const roof = gableRoof(naveLen, naveW, rh, 0x6a5a4e, { overhang: 0.4 });
  roof.position.y = base + h;
  nave.add(roof);
  for (const s of [1, -1]) {
    for (const x of [-2.6, 0, 2.6]) {
      windowPart(nave, x, base + h * 0.55, s * (naveW / 2 + 0.02), s > 0 ? 0 : Math.PI, { w: 0.6, h: 1.4, light: 1 });
    }
  }
  nave.rotation.y = -Math.PI / 2;
  nave.position.z = -1;
  g.add(nave);
  // prezbiterium z tyłu
  box(g, 3.6, 3.2, 3, PALETTE.white, 0, base + 1.6, -1 - naveLen / 2 - 1.3);
  const apseRoof = new THREE.Mesh(new THREE.ConeGeometry(2.6, 1.6, 4), mat(0x6a5a4e));
  apseRoof.rotation.y = Math.PI / 4;
  apseRoof.position.set(0, base + 3.2 + 0.8, -1 - naveLen / 2 - 1.3);
  apseRoof.castShadow = true;
  g.add(apseRoof);
  // wieża
  const tz = -1 + naveLen / 2 + 1.4;
  box(g, 3.2, 0.4, 3.2, PALETTE.stone, 0, 0.2, tz);
  box(g, 3, 7.5, 3, PALETTE.cream, 0, 0.4 + 3.75, tz);
  box(g, 3.2, 2.2, 3.2, 0x8a6a52, 0, 0.4 + 7.5 + 1.1, tz);
  for (let i = 0; i < 4; i++) {
    const a = (i * Math.PI) / 2;
    const op = box(g, 0.7, 1.2, 0.1, 0x4a3a30, Math.sin(a) * 1.62, 0.4 + 7.5 + 1.1, tz + Math.cos(a) * 1.62);
    op.rotation.y = a;
  }
  const spire = new THREE.Mesh(new THREE.ConeGeometry(2.5, 4.6, 4), mat(0x5f7f6f));
  spire.rotation.y = Math.PI / 4;
  spire.position.set(0, 0.4 + 9.7 + 2.3, tz);
  spire.castShadow = true;
  g.add(spire);
  const gold = 0xe8c060;
  box(g, 0.12, 1.1, 0.12, gold, 0, 0.4 + 9.7 + 4.6 + 0.5, tz);
  box(g, 0.6, 0.12, 0.12, gold, 0, 0.4 + 9.7 + 4.6 + 0.7, tz);
  // zegar na wieży
  const clock = new THREE.Mesh(new THREE.CylinderGeometry(0.5, 0.5, 0.1, 12), mat(PALETTE.white));
  clock.rotation.x = Math.PI / 2;
  clock.position.set(0, 6.4, tz + 1.55);
  g.add(clock);
  box(g, 0.06, 0.4, 0.06, 0x4a3a30, 0, 6.5, tz + 1.62);
  // okrągłe okienko i drzwi
  door(g, 0, 0.4, tz + 1.51, 0, 0x7a4a30, 1.2, 2.3);
  windowPart(g, 0, 4.2, tz + 1.52, 0, { w: 0.6, h: 0.9, light: 2 });
  // schody
  box(g, 2.2, 0.2, 1, PALETTE.stone, 0, 0.1, tz + 2);
  g.userData.door = new THREE.Vector3(0, 0, tz + 2.6);
  return g;
}

export function makeShop() {
  const g = makeHouse({ w: 7, d: 5, h: 3, wall: 0xf5e6a8, roof: 0xb5543d, light: 1, chimney: true });
  // szeroka witryna
  box(g, 2.4, 1.3, 0.12, 0, 1.6, 0.35 + 1.4, 2.52, windowMaterials[0]);
  box(g, 2.6, 0.12, 0.2, PALETTE.white, 1.6, 0.35 + 0.7, 2.56);
  box(g, 2.6, 0.12, 0.2, PALETTE.white, 1.6, 0.35 + 2.1, 2.56);
  // szyld
  const sign = new THREE.Mesh(
    new THREE.BoxGeometry(3.6, 0.85, 0.12),
    [mat(PALETTE.woodDark), mat(PALETTE.woodDark), mat(PALETTE.woodDark), mat(PALETTE.woodDark),
      new THREE.MeshLambertMaterial({ map: textTexture('SKLEP', { fg: '#a0402e' }) }), mat(PALETTE.woodDark)],
  );
  sign.position.set(0, 0.35 + 3 + 0.25, 2.62);
  sign.castShadow = true;
  g.add(sign);
  // markiza w paski
  const awningMat = new THREE.MeshLambertMaterial({ map: stripeTexture(), side: THREE.DoubleSide });
  const awning = new THREE.Mesh(new THREE.PlaneGeometry(3.2, 1.2), awningMat);
  awning.position.set(1.6, 0.35 + 2.25, 3.0);
  awning.rotation.x = -Math.PI / 2 + 0.55;
  awning.castShadow = true;
  g.add(awning);
  // skrzynki z warzywami
  const crateColors = [0xe0603a, 0x8cc265, 0xf0c040];
  crateColors.forEach((c, i) => {
    const x = 1 + i * 0.85;
    box(g, 0.75, 0.45, 0.55, PALETTE.woodLight, x, 0.23, 3.25);
    for (let k = 0; k < 4; k++) {
      const v = new THREE.Mesh(new THREE.IcosahedronGeometry(0.12, 0), mat(c));
      v.position.set(x - 0.2 + (k % 2) * 0.4, 0.5, 3.12 + Math.floor(k / 2) * 0.25);
      g.add(v);
    }
  });
  const bench = makeBench();
  bench.position.set(-2.6, 0, 3.1);
  g.add(bench);
  return g;
}

/**
 * Kurnik na nóżkach z rampą (wejście w +Z) i skrzynką lęgową z boku (+X).
 * Poziom 1 – mały, 2 – średni z okienkiem, 3 – duży z dwoma skrzynkami i wywietrznikiem.
 */
export function makeCoop({ level = 1, color = null } = {}) {
  const g = new THREE.Group();
  const dims = [
    { w: 2.6, d: 2.2, h: 1.5, legs: 0.55, wall: 0xd88a5a, roof: 0xb5543d },
    { w: 3.6, d: 2.8, h: 1.8, legs: 0.6, wall: 0xd99a62, roof: 0xa8473a },
    { w: 5.0, d: 3.4, h: 2.1, legs: 0.65, wall: 0xc98a5a, roof: 0x8f5a46 },
  ][level - 1];
  const { w, d, h, legs } = dims;
  const hx = w / 2 - 0.2;
  const hz = d / 2 - 0.2;
  for (const [x, z] of [[-hx, -hz], [hx, -hz], [-hx, hz], [hx, hz], ...(level === 3 ? [[0, -hz], [0, hz]] : [])]) box(g, 0.16, legs, 0.16, PALETTE.woodDark, x, legs / 2, z);
  box(g, w + 0.15, 0.12, d + 0.15, PALETTE.woodDark, 0, legs, 0);
  box(g, w, h, d, dims.wall, 0, legs + h / 2, 0);
  const boards = Math.round(h / 0.32);
  for (let i = 0; i < boards; i++) box(g, w + 0.02, 0.05, d + 0.02, 0xc07648, 0, legs + 0.3 + i * 0.32, 0);
  for (const [x, z] of [[-w / 2, -d / 2], [w / 2, -d / 2], [-w / 2, d / 2], [w / 2, d / 2]]) box(g, 0.14, h, 0.14, PALETTE.white, x, legs + h / 2, z);
  const rh = d * 0.42;
  const gable = new THREE.Mesh(gableGeometry(w, d, rh), mat(dims.wall));
  gable.position.y = legs + h;
  g.add(gable);
  const roof = gableRoof(w, d, rh, dims.roof, { overhang: 0.25, thickness: 0.15 });
  roof.position.y = legs + h;
  g.add(roof);
  // szron na dachu (pokazywany przez widok, gdy kurnik ma mróz) – biała warstwa i sople na okapie
  const frost = gableRoof(w + 0.04, d, rh, 0xeef5fb, { overhang: 0.27, thickness: 0.2 });
  frost.position.y = legs + h + 0.01;
  const icicleMat = mat(0xd6ebf7);
  const eave = d / 2 + 0.22;
  for (const s of [1, -1]) {
    for (let i = 0; i < Math.round(w * 2.2); i++) {
      const ic = new THREE.Mesh(new THREE.ConeGeometry(0.05, 0.18 + ((i * 7) % 5) * 0.05, 4), icicleMat);
      ic.rotation.x = Math.PI;
      ic.position.set(-w / 2 + 0.1 + (i + 0.5) * (w - 0.2) / Math.round(w * 2.2), -0.12, s * eave);
      frost.add(ic);
    }
  }
  frost.visible = false;
  frost.userData.keep = true;
  g.add(frost);
  g.userData.frost = frost;
  if (level === 3) {
    // wywietrznik na dachu
    box(g, 0.6, 0.5, 0.6, PALETTE.white, 0, legs + h + rh + 0.2, 0);
    const cap = new THREE.Mesh(new THREE.ConeGeometry(0.55, 0.4, 4), mat(dims.roof));
    cap.rotation.y = Math.PI / 4;
    cap.position.y = legs + h + rh + 0.6;
    g.add(cap);
  }
  // otwór wejściowy i rampa
  const doorX = -w / 2 + 0.8;
  box(g, 0.55, 0.65, 0.06, 0x4a3426, doorX, legs + 0.38, d / 2 + 0.01);
  const rampLen = legs / 0.38;
  const ramp = new THREE.Group();
  box(ramp, 0.5, 0.06, rampLen, PALETTE.plank, 0, 0, 0);
  const slats = Math.floor(rampLen / 0.28);
  for (let i = 0; i < slats; i++) box(ramp, 0.5, 0.05, 0.05, PALETTE.woodDark, 0, 0.05, -rampLen / 2 + 0.15 + i * 0.28);
  const rampAngle = Math.asin((legs + 0.05) / rampLen);
  ramp.rotation.x = rampAngle;
  ramp.position.set(doorX, (legs + 0.05) / 2, d / 2 + (Math.cos(rampAngle) * rampLen) / 2);
  g.add(ramp);
  // okienka
  windowPart(g, w / 2 - 0.7, legs + h * 0.6, d / 2 + 0.02, 0, { w: 0.45, h: 0.4, light: 0 });
  if (level >= 2) windowPart(g, 0.2, legs + h * 0.6, d / 2 + 0.02, 0, { w: 0.45, h: 0.4, light: 1 });
  // tabliczka w kolorze gospodarstwa
  if (color) box(g, 0.5, 0.3, 0.05, new THREE.Color(color).getHex(), doorX, legs + 0.95, d / 2 + 0.05);
  // skrzynka lęgowa – otwarta od góry, z sianem; tu pojawiają się jajka i siada kura
  const nest = new THREE.Group();
  const nw = 0.9;
  const nd = Math.min(d - 0.4, 1.4 + (level - 1) * 0.6);
  box(nest, nw, 0.08, nd, PALETTE.woodDark, 0, 0, 0);
  box(nest, nw, 0.45, 0.08, 0xc07648, 0, 0.22, nd / 2);
  box(nest, nw, 0.45, 0.08, 0xc07648, 0, 0.22, -nd / 2);
  box(nest, 0.08, 0.35, nd, 0xc07648, nw / 2, 0.17, 0);
  const straw = new THREE.Mesh(new THREE.BoxGeometry(nw - 0.1, 0.16, nd - 0.1), mat(PALETTE.straw));
  straw.position.y = 0.1;
  straw.receiveShadow = true;
  nest.add(straw);
  const lid = box(nest, nw + 0.1, 0.07, nd + 0.1, dims.roof, 0, 0, 0);
  lid.position.set(-0.15, 0.62, 0);
  lid.rotation.z = 1.0;
  nest.position.set(w / 2 + nw / 2, legs + 0.25, 0);
  g.add(nest);
  const rows = Math.max(3, Math.floor((nd - 0.2) / 0.25));
  const eggSlots = [];
  for (let r = 0; r < rows; r++) {
    for (let c = 0; c < 3; c++) eggSlots.push(new THREE.Vector3(-0.25 + c * 0.25, 0.25, -nd / 2 + 0.2 + r * 0.25 + (c % 2) * 0.05));
  }
  // miejsca, w których siadają kury w gnieździe (lokalnie w skrzynce)
  const seats = [];
  for (let r = 0; r < Math.max(2, Math.floor(nd / 0.45)); r++) seats.push(new THREE.Vector3(0, 0.18, -nd / 2 + 0.25 + r * 0.45));
  nest.userData.keep = true;
  g.userData.nest = nest;
  g.userData.eggSlots = eggSlots;
  g.userData.nestSeats = seats;
  g.userData.rampBottom = new THREE.Vector3(doorX, 0, d / 2 + Math.cos(rampAngle) * rampLen + 0.25);
  g.userData.rampTop = new THREE.Vector3(doorX, legs + 0.08, d / 2 + 0.05);
  g.userData.size = { w, d, h: legs + h + rh };
  return g;
}

/** Ocieplenie kurnika: snopki słomy pod ścianami. */
export function makeInsulation(size) {
  const g = new THREE.Group();
  const n = Math.round(size.w / 0.8);
  for (let i = 0; i < n; i++) {
    for (const s of [-1, 1]) box(g, 0.7, 0.45, 0.45, PALETTE.straw, -size.w / 2 + 0.4 + i * 0.8, 0.22, s * (size.d / 2 + 0.35));
  }
  return g;
}

/** Karmnik (koryto). userData.fill – bryła paszy, którą skalujemy wg zapasu. */
export function makeFeeder() {
  const g = new THREE.Group();
  const w = 1.8;
  const d = 0.5;
  box(g, w, 0.08, d, PALETTE.woodDark, 0, 0.18, 0);
  box(g, w, 0.28, 0.07, PALETTE.wood, 0, 0.3, d / 2);
  box(g, w, 0.28, 0.07, PALETTE.wood, 0, 0.3, -d / 2);
  box(g, 0.07, 0.28, d, PALETTE.wood, w / 2, 0.3, 0);
  box(g, 0.07, 0.28, d, PALETTE.wood, -w / 2, 0.3, 0);
  for (const x of [-0.75, 0.75]) box(g, 0.12, 0.2, 0.6, PALETTE.woodDark, x, 0.08, 0);
  const fill = new THREE.Mesh(new THREE.BoxGeometry(w - 0.14, 0.22, d - 0.1), mat(PALETTE.feed));
  fill.geometry.translate(0, 0.11, 0);
  fill.position.y = 0.21;
  fill.receiveShadow = true;
  g.add(fill);
  // ziarenka na wierzchu
  const grains = new THREE.Group();
  for (let i = 0; i < 14; i++) {
    const s = new THREE.Mesh(new THREE.IcosahedronGeometry(0.035, 0), mat(i % 3 ? 0xe8c86a : 0xc9963a));
    s.position.set(-0.75 + (i / 14) * 1.5, 0.22, (i % 3 - 1) * 0.1);
    grains.add(s);
  }
  fill.add(grains);
  fill.userData.keep = true;
  g.userData.fill = fill;
  return g;
}

export function makeWell() {
  const g = new THREE.Group();
  const ring = new THREE.Mesh(new THREE.CylinderGeometry(0.9, 1, 0.9, 10, 1, true), mat(PALETTE.stone, { side: THREE.DoubleSide }));
  ring.position.y = 0.45;
  ring.castShadow = true;
  g.add(ring);
  const rim = new THREE.Mesh(new THREE.TorusGeometry(0.92, 0.12, 4, 10), mat(PALETTE.stoneDark));
  rim.rotation.x = Math.PI / 2;
  rim.position.y = 0.9;
  g.add(rim);
  const water = new THREE.Mesh(new THREE.CircleGeometry(0.85, 10), mat(PALETTE.waterDeep));
  water.rotation.x = -Math.PI / 2;
  water.position.y = 0.4;
  g.add(water);
  for (const x of [-0.85, 0.85]) box(g, 0.14, 2, 0.14, PALETTE.woodDark, x, 1, 0);
  box(g, 1.9, 0.1, 0.1, PALETTE.woodDark, 0, 1.6, 0);
  const roof = gableRoof(2, 1.4, 0.6, 0xb5543d, { overhang: 0.15, thickness: 0.1 });
  roof.position.y = 2;
  g.add(roof);
  const bucket = cyl(g, 0.18, 0.14, 0.26, 0x8a8f96, 0.0, 1.2, 0, 8);
  bucket.userData.isBucket = true;
  return g;
}

/** Przydrożna kapliczka – bardzo polski akcent. */
export function makeShrine() {
  const g = new THREE.Group();
  box(g, 0.9, 0.3, 0.9, PALETTE.stone, 0, 0.15, 0);
  box(g, 0.6, 1.6, 0.6, PALETTE.white, 0, 1.1, 0);
  box(g, 0.8, 0.8, 0.8, PALETTE.white, 0, 2.3, 0);
  box(g, 0.45, 0.55, 0.1, 0x5b88b5, 0, 2.3, 0.38);
  const roof = new THREE.Mesh(new THREE.ConeGeometry(0.75, 0.8, 4), mat(0x5f7f6f));
  roof.rotation.y = Math.PI / 4;
  roof.position.y = 3.1;
  roof.castShadow = true;
  g.add(roof);
  box(g, 0.06, 0.4, 0.06, 0xe8c060, 0, 3.65, 0);
  box(g, 0.25, 0.06, 0.06, 0xe8c060, 0, 3.7, 0);
  for (let i = 0; i < 5; i++) {
    const f = new THREE.Mesh(new THREE.IcosahedronGeometry(0.12, 0), mat(PALETTE.flower[i % PALETTE.flower.length]));
    f.position.set(-0.4 + i * 0.2, 0.36, 0.5);
    g.add(f);
  }
  return g;
}

/** Latarnia (świeci nocą – materiał lampy jest w userData.lamp). */
export function makeLantern() {
  const g = new THREE.Group();
  cyl(g, 0.06, 0.08, 2.6, 0x5a5048, 0, 1.3, 0, 6);
  box(g, 0.6, 0.06, 0.06, 0x5a5048, 0.25, 2.55, 0);
  const lampMat = new THREE.MeshLambertMaterial({ color: 0xfff0c0, emissive: 0xffc25a, emissiveIntensity: 0 });
  const lamp = new THREE.Mesh(new THREE.BoxGeometry(0.26, 0.34, 0.26), lampMat);
  lamp.position.set(0.5, 2.35, 0);
  g.add(lamp);
  const cap = new THREE.Mesh(new THREE.ConeGeometry(0.24, 0.18, 4), mat(0x5a5048));
  cap.rotation.y = Math.PI / 4;
  cap.position.set(0.5, 2.6, 0);
  g.add(cap);
  lamp.userData.keep = true;
  g.userData.lamp = lamp;
  g.userData.lampPos = new THREE.Vector3(0.5, 2.3, 0);
  return g;
}

/** Płot wzdłuż listy punktów [x, z]. heightAt – funkcja wysokości terenu. */
export function makeFence(points, heightAt, { color = PALETTE.woodLight, postColor = PALETTE.wood, spacing = 1.6, height = 0.95, closed = false, gaps = [] } = {}) {
  const g = new THREE.Group();
  const pts = closed ? [...points, points[0]] : points;
  const postGeo = new THREE.BoxGeometry(0.14, height + 0.15, 0.14);
  postGeo.translate(0, (height + 0.15) / 2, 0);
  const inGap = (x, z) => gaps.some((gp) => Math.hypot(gp.x - x, gp.z - z) < gp.width / 2);
  for (let i = 0; i < pts.length - 1; i++) {
    const [x0, z0] = pts[i];
    const [x1, z1] = pts[i + 1];
    const len = Math.hypot(x1 - x0, z1 - z0);
    const n = Math.max(1, Math.round(len / spacing));
    for (let k = 0; k < n; k++) {
      const t0 = k / n;
      const t1 = (k + 1) / n;
      const ax = x0 + (x1 - x0) * t0;
      const az = z0 + (z1 - z0) * t0;
      const bx = x0 + (x1 - x0) * t1;
      const bz = z0 + (z1 - z0) * t1;
      if (inGap(ax, az) || inGap((ax + bx) / 2, (az + bz) / 2)) continue;
      const post = new THREE.Mesh(postGeo, mat(postColor));
      post.position.set(ax, heightAt(ax, az) - 0.05, az);
      post.castShadow = true;
      g.add(post);
      const segLen = Math.hypot(bx - ax, bz - az);
      const ang = Math.atan2(bz - az, bx - ax);
      const hy = (heightAt(ax, az) + heightAt(bx, bz)) / 2;
      for (const ry of [height * 0.4, height * 0.82]) {
        const rail = new THREE.Mesh(new THREE.BoxGeometry(segLen, 0.09, 0.06), mat(color));
        rail.position.set((ax + bx) / 2, hy + ry, (az + bz) / 2);
        rail.rotation.y = -ang;
        rail.castShadow = true;
        g.add(rail);
      }
      if (k === n - 1 && !inGap(bx, bz)) {
        const last = new THREE.Mesh(postGeo, mat(postColor));
        last.position.set(bx, heightAt(bx, bz) - 0.05, bz);
        g.add(last);
      }
    }
  }
  return g;
}

/** Sznur z praniem – drobny, ale bardzo „wiejski” detal. */
export function makeLaundry() {
  const g = new THREE.Group();
  for (const x of [-2, 2]) box(g, 0.1, 1.8, 0.1, PALETTE.woodDark, x, 0.9, 0);
  box(g, 4, 0.02, 0.02, 0xe0e0e0, 0, 1.7, 0);
  const colors = [0xf7f1e6, 0x8fc9f5, 0xf28fb0, 0xf7d24a, 0xf7f1e6];
  colors.forEach((c, i) => {
    const cloth = new THREE.Mesh(new THREE.BoxGeometry(0.5, 0.6 + (i % 2) * 0.15, 0.03), mat(c));
    cloth.geometry.translate(0, -0.3, 0);
    cloth.position.set(-1.5 + i * 0.75, 1.7, 0);
    cloth.castShadow = true;
    cloth.userData.cloth = true;
    cloth.userData.keep = true;
    g.add(cloth);
  });
  return g;
}

/** Stragan na targu: blat, daszek w kolorze gospodarstwa, skrzynki. userData.eggs – grupa jajek. */
export function makeStall({ color = '#c9573f' } = {}) {
  const g = new THREE.Group();
  const c = new THREE.Color(color).getHex();
  box(g, 2.4, 0.1, 1.1, PALETTE.woodLight, 0, 0.9, 0);
  box(g, 2.4, 0.85, 0.08, PALETTE.wood, 0, 0.45, 0.5);
  for (const [x, z] of [[-1.1, -0.5], [1.1, -0.5], [-1.1, 0.5], [1.1, 0.5]]) box(g, 0.1, z < 0 ? 2.2 : 1.8, 0.1, PALETTE.woodDark, x, z < 0 ? 1.1 : 0.9, z);
  const awning = box(g, 2.7, 0.08, 1.5, c, 0, 2.05, 0.05);
  awning.rotation.x = 0.25;
  for (let i = 0; i < 6; i++) {
    const flap = box(g, 0.42, 0.22, 0.04, i % 2 ? PALETTE.white : c, -1.12 + i * 0.45, 1.78, 0.8);
    flap.rotation.x = 0.25;
  }
  const eggs = new THREE.Group();
  eggs.position.set(0, 0.95, 0.05);
  eggs.userData.keep = true;
  g.add(eggs);
  const crate = box(g, 0.9, 0.12, 0.6, PALETTE.woodLight, -0.6, 1.0, 0.05);
  crate.userData.keep = false;
  g.userData.eggs = eggs;
  g.userData.color = c;
  return g;
}

/** Tablica ogłoszeń przy sklepie (ranking gospodarstw). */
export function makeNoticeBoard() {
  const g = new THREE.Group();
  for (const x of [-0.9, 0.9]) box(g, 0.14, 2.2, 0.14, PALETTE.woodDark, x, 1.1, 0);
  box(g, 2.1, 1.2, 0.1, PALETTE.wood, 0, 1.5, 0);
  const notes = [0xfbf3e2, 0xf7d24a, 0x9fd0f0, 0xf2b0c0];
  notes.forEach((n, i) => {
    const note = box(g, 0.42, 0.5, 0.03, n, -0.7 + i * 0.47, 1.5 + (i % 2 ? 0.12 : -0.1), 0.07);
    note.rotation.z = (i - 1.5) * 0.06;
  });
  const roof = gableRoof(2.4, 0.6, 0.3, 0xb5543d, { overhang: 0.1, thickness: 0.08 });
  roof.position.y = 2.2;
  g.add(roof);
  return g;
}

/** Tabliczka z nazwą gospodarstwa przy bramie. */
export function makeFarmSign({ text = 'Gospodarstwo', color = '#4f8fc0' } = {}) {
  const g = new THREE.Group();
  box(g, 0.12, 1.5, 0.12, PALETTE.woodDark, 0, 0.75, 0);
  const sign = new THREE.Mesh(
    new THREE.BoxGeometry(1.9, 0.5, 0.08),
    [mat(PALETTE.woodDark), mat(PALETTE.woodDark), mat(PALETTE.woodDark), mat(PALETTE.woodDark),
      new THREE.MeshLambertMaterial({ map: textTexture(text, { width: 512, height: 128, bg: '#fbf3e2', fg: color, border: color, font: 'bold 54px Nunito, "Trebuchet MS", sans-serif' }) }),
      mat(PALETTE.woodDark)],
  );
  sign.position.set(0, 1.45, 0.08);
  sign.castShadow = true;
  g.add(sign);
  return g;
}

/** Busik kolekcjonera z miasta. */
export function makeVan() {
  const g = new THREE.Group();
  box(g, 1.9, 1.5, 3.8, 0x6f8fa8, 0, 1.05, 0);
  box(g, 1.92, 0.5, 3.82, PALETTE.white, 0, 1.55, 0);
  box(g, 1.7, 0.6, 0.06, 0x9fc6d8, 0, 1.45, 1.92);
  box(g, 0.06, 0.5, 1.2, 0x9fc6d8, 0.97, 1.5, 0.9);
  box(g, 0.06, 0.5, 1.2, 0x9fc6d8, -0.97, 1.5, 0.9);
  box(g, 2.0, 0.25, 0.15, 0x5a5048, 0, 0.45, 1.95);
  for (const [x, z] of [[-0.95, 1.2], [0.95, 1.2], [-0.95, -1.2], [0.95, -1.2]]) {
    const w = cyl(g, 0.38, 0.38, 0.25, 0x3d3944, x, 0.38, z, 10);
    w.rotation.z = Math.PI / 2;
  }
  const sign = new THREE.Mesh(new THREE.PlaneGeometry(2.6, 0.7), new THREE.MeshLambertMaterial({ map: textTexture('KOLEKCJONER', { width: 512, height: 128, bg: '#fbf3e2', fg: '#4a5a8a', border: '#4a5a8a', font: 'bold 56px Nunito, "Trebuchet MS", sans-serif' }), side: THREE.DoubleSide }));
  sign.position.set(0.97, 1.1, -0.5);
  sign.rotation.y = Math.PI / 2;
  g.add(sign);
  return g;
}

/** Tabliczka na działce na sprzedaż / licytację. */
export function makePlotSign({ text = 'NA SPRZEDAŻ', sub = '', color = '#a0402e' } = {}) {
  const g = new THREE.Group();
  box(g, 0.12, 1.6, 0.12, PALETTE.woodDark, -0.7, 0.8, 0);
  box(g, 0.12, 1.6, 0.12, PALETTE.woodDark, 0.7, 0.8, 0);
  const canvas = document.createElement('canvas');
  canvas.width = 512;
  canvas.height = 256;
  const ctx = canvas.getContext('2d');
  ctx.fillStyle = '#fbf3e2';
  ctx.fillRect(0, 0, 512, 256);
  ctx.strokeStyle = color;
  ctx.lineWidth = 14;
  ctx.strokeRect(7, 7, 498, 242);
  ctx.fillStyle = color;
  ctx.textAlign = 'center';
  ctx.font = 'bold 64px Nunito, "Trebuchet MS", sans-serif';
  ctx.fillText(text, 256, 110);
  ctx.font = 'bold 52px Nunito, "Trebuchet MS", sans-serif';
  ctx.fillStyle = '#4a3426';
  ctx.fillText(sub, 256, 190);
  const tex = new THREE.CanvasTexture(canvas);
  tex.colorSpace = THREE.SRGBColorSpace;
  const board = new THREE.Mesh(new THREE.BoxGeometry(1.8, 0.9, 0.08), [mat(PALETTE.woodDark), mat(PALETTE.woodDark), mat(PALETTE.woodDark), mat(PALETTE.woodDark), new THREE.MeshLambertMaterial({ map: tex }), mat(PALETTE.woodDark)]);
  board.position.y = 1.4;
  board.castShadow = true;
  g.add(board);
  return g;
}

registerModel('van', makeVan);
registerModel('plotSign', makePlotSign);
registerModel('stall', makeStall);
registerModel('noticeBoard', makeNoticeBoard);
registerModel('farmSign', makeFarmSign);
registerModel('house', makeHouse);
registerModel('church', makeChurch);
registerModel('shop', makeShop);
registerModel('coop', makeCoop);
registerModel('feeder', makeFeeder);
registerModel('well', makeWell);
registerModel('shrine', makeShrine);
registerModel('lantern', makeLantern);
registerModel('bench', makeBench);
registerModel('laundry', makeLaundry);
