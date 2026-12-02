// Składanie świata: teren, wieś, gospodarstwo gracza, przyroda.
// Zwraca referencje do obiektów, które później ożywiamy (kurnik, karmnik, okna, kominy...).
import * as THREE from 'three';
import './models/buildings.js';
import './models/nature.js';
import './models/creatures.js';
import { createModel } from './models/registry.js';
import { createNature } from './models/nature.js';
import { makeFence } from './models/buildings.js';
import { createTerrain, heightAt, distToRoad } from './terrain.js';
import { mergeStatic } from './merge.js';
import { PALETTE } from './palette.js';
import { mat } from './materials.js';
import { HOUSES, SHOP, CHURCH, WELL, SHRINE, FARM, COOPS, POND, ROAD_WIDTH, KEEP_CLEAR_RECTS } from './layout.js';

function placeOnGround(obj, x, z, rot = 0, sink = 0.05) {
  obj.position.set(x, heightAt(x, z) - sink, z);
  obj.rotation.y = rot;
  return obj;
}

/** Punkt lokalny obiektu → świat (bez aktualizacji całej sceny). */
function localToWorld(obj, v) {
  obj.updateMatrixWorld(true);
  return v.clone().applyMatrix4(obj.matrixWorld);
}

export function createWorld(scene) {
  const terrain = createTerrain();
  scene.add(terrain.group);

  const village = new THREE.Group();
  village.name = 'village-static';
  scene.add(village);

  const refs = {
    terrain,
    chimneys: [],
    lanterns: [],
    houseDoors: [],
    pickables: [],
    coops: {},
    cloths: [],
  };

  // --- domy ---
  HOUSES.forEach((h, i) => {
    const house = createModel('house', {
      w: h.w,
      d: h.d,
      wall: PALETTE.walls[h.style % PALETTE.walls.length],
      roof: PALETTE.roofs[(h.style * 3 + 1) % PALETTE.roofs.length],
      shutters: i % 3 === 0 ? null : PALETTE.shutters[i % PALETTE.shutters.length],
      light: i,
      porch: i % 3 === 1,
    });
    placeOnGround(house, h.x, h.z, h.rot);
    village.add(house);
    if (house.userData.chimney) refs.chimneys.push(localToWorld(house, house.userData.chimney));
    refs.houseDoors.push(localToWorld(house, house.userData.door));
    house.userData.pick = { type: 'house', index: i };
  });

  // --- kościółek ---
  const church = placeOnGround(createModel('church'), CHURCH.x, CHURCH.z, CHURCH.rot);
  village.add(church);
  refs.houseDoors.push(localToWorld(church, church.userData.door));

  // --- studnia, kapliczka, ławki, latarnie, pranie ---
  village.add(placeOnGround(createModel('well'), WELL.x, WELL.z, 0.3));
  village.add(placeOnGround(createModel('shrine'), SHRINE.x, SHRINE.z, Math.PI * 0.95));
  village.add(placeOnGround(createModel('bench'), WELL.x + 2.4, WELL.z - 0.6, -0.4));
  village.add(placeOnGround(createModel('bench'), CHURCH.x + 3.2, CHURCH.z + 8.2, 0));
  for (const [x, z, r] of [[SHOP.x - 4.6, SHOP.z + 3.6, 0], [CHURCH.x - 2.6, CHURCH.z + 9.5, Math.PI], [-30, 5.5, 0]]) {
    const lantern = placeOnGround(createModel('lantern'), x, z, r);
    village.add(lantern);
    refs.lanterns.push({ lamp: lantern.userData.lamp, pos: localToWorld(lantern, lantern.userData.lampPos) });
  }
  const laundry = placeOnGround(createModel('laundry'), -36, 21, 0.2);
  village.add(laundry);
  laundry.traverse((o) => o.userData.cloth && refs.cloths.push(o));

  // płotki przy kilku domach
  for (const i of [0, 2, 4, 6]) {
    const h = HOUSES[i];
    const s = h.rot === 0 ? 1 : -1;
    const fz = h.z + s * (h.d / 2 + 2.2);
    village.add(makeFence([[h.x - h.w / 2 - 1.5, fz], [h.x + h.w / 2 + 1.5, fz]], heightAt, { gaps: [{ x: h.x - h.w * 0.12, z: fz, width: 1.6 }], color: PALETTE.white, postColor: PALETTE.white, height: 0.7 }));
  }
  // ogrodzenie cmentarza przykościelnego
  village.add(makeFence([[CHURCH.x - 6, CHURCH.z - 10], [CHURCH.x + 6, CHURCH.z - 10], [CHURCH.x + 6, CHURCH.z + 9], [CHURCH.x - 6, CHURCH.z + 9]], heightAt, {
    closed: true, gaps: [{ x: CHURCH.x, z: CHURCH.z + 9, width: 2.6 }], color: PALETTE.stone, postColor: PALETTE.stoneDark, height: 0.6, spacing: 1.2,
  }));

  // --- gospodarstwo gracza ---
  const farmFence = makeFence([[FARM.minX, FARM.minZ], [FARM.maxX, FARM.minZ], [FARM.maxX, FARM.maxZ], [FARM.minX, FARM.maxZ]], heightAt, {
    closed: true, gaps: [{ x: FARM.gate.x, z: FARM.gate.z, width: FARM.gate.width }],
  });
  village.add(farmFence);
  const playerHouse = createModel('house', { w: 5, d: 4.2, wall: PALETTE.white, roof: 0x8f5a46, shutters: PALETTE.shutters[0], light: 2, porch: true });
  placeOnGround(playerHouse, FARM.house.x, FARM.house.z, FARM.house.rot);
  playerHouse.userData.pick = { type: 'playerHouse' };
  village.add(playerHouse);
  refs.chimneys.push(localToWorld(playerHouse, playerHouse.userData.chimney));
  refs.playerHouseDoor = localToWorld(playerHouse, playerHouse.userData.door);
  // ogródek warzywny gracza (ozdoba)
  for (let r = 0; r < 4; r++) {
    const bed = new THREE.Mesh(new THREE.BoxGeometry(5, 0.18, 0.7), mat(PALETTE.soil));
    placeOnGround(bed, 15, 26 + r * 1.3, 0, -0.05);
    bed.receiveShadow = true;
    village.add(bed);
    for (let k = 0; k < 7; k++) {
      const plant = new THREE.Mesh(new THREE.IcosahedronGeometry(0.2, 0), mat(r % 2 ? 0x7fb556 : 0x9ccc6c));
      plant.position.set(12.9 + k * 0.7, bed.position.y + 0.2, bed.position.z);
      plant.scale.y = 0.7;
      plant.castShadow = true;
      village.add(plant);
    }
  }

  // kurnik(i) z wybiegiem i karmnikiem
  for (const [coopId, c] of Object.entries(COOPS)) {
    const coop = mergeStatic(placeOnGround(createModel('coop'), c.x, c.z, c.rot, 0));
    coop.userData.pick = { type: 'coop', id: coopId };
    scene.add(coop);
    refs.pickables.push(coop);
    const r = c.run;
    village.add(makeFence([[r.minX, r.minZ], [r.maxX, r.minZ], [r.maxX, r.maxZ], [r.minX, r.maxZ]], heightAt, {
      closed: true, color: 0xd8d0c0, postColor: PALETTE.woodLight, height: 0.75, spacing: 1.25,
      gaps: [{ x: coop.position.x - 0.5, z: r.minZ, width: 1.6 }],
    }));
    // ziemia wydeptana przez kury
    const dirt = new THREE.Mesh(new THREE.PlaneGeometry(r.maxX - r.minX - 0.4, r.maxZ - r.minZ - 0.4, 6, 6), new THREE.MeshLambertMaterial({ color: 0xc7a26e, flatShading: true, polygonOffset: true, polygonOffsetFactor: -1, polygonOffsetUnits: -1 }));
    dirt.rotation.x = -Math.PI / 2;
    dirt.position.set((r.minX + r.maxX) / 2, heightAt((r.minX + r.maxX) / 2, (r.minZ + r.maxZ) / 2) + 0.03, (r.minZ + r.maxZ) / 2);
    dirt.receiveShadow = true;
    scene.add(dirt);
    const feeder = mergeStatic(placeOnGround(createModel('feeder'), c.feeder.x, c.feeder.z, 0, 0));
    feeder.userData.pick = { type: 'coop', id: coopId, part: 'feeder' };
    scene.add(feeder);
    refs.pickables.push(feeder);
    // poidło
    const water = new THREE.Group();
    const bowl = new THREE.Mesh(new THREE.CylinderGeometry(0.35, 0.3, 0.18, 8), mat(0x8a8f96));
    bowl.position.y = 0.09;
    const wtr = new THREE.Mesh(new THREE.CircleGeometry(0.3, 8), mat(PALETTE.water));
    wtr.rotation.x = -Math.PI / 2;
    wtr.position.y = 0.17;
    water.add(bowl, wtr);
    scene.add(placeOnGround(water, c.feeder.x + 4.5, c.feeder.z + 1.5, 0, 0));

    refs.coops[coopId] = {
      object: coop,
      feeder,
      run: r,
      nest: coop.userData.nest,
      eggSlots: coop.userData.eggSlots,
      rampBottom: localToWorld(coop, coop.userData.rampBottom),
      rampTop: localToWorld(coop, coop.userData.rampTop),
      feederPos: feeder.position.clone(),
      waterPos: water.position.clone(),
    };
  }

  // --- sklep (osobno – klikalny) ---
  const shop = mergeStatic(placeOnGround(createModel('shop'), SHOP.x, SHOP.z, SHOP.rot));
  shop.userData.pick = { type: 'shop', villageId: 'kokoszkowo' };
  scene.add(shop);
  refs.pickables.push(shop);
  refs.shop = shop;
  refs.houseDoors.push(localToWorld(shop, shop.userData.door));
  refs.chimneys.push(localToWorld(shop, shop.userData.chimney));

  // kościół, dom gracza i studnia mają podpowiedzi
  church.userData.pick = { type: 'church' };

  // --- przyroda ---
  const houseSpots = HOUSES.map((h) => [h.x, h.z, Math.max(h.w, h.d) / 2 + 3]);
  houseSpots.push([SHOP.x, SHOP.z, 7], [SHRINE.x, SHRINE.z, 2.5], [-36, 21, 3]);
  const isFree = (x, z, margin = 1, grassOnly = false) => {
    if (Math.abs(x) > 59 || Math.abs(z) > 59) return false;
    const roadMargin = grassOnly ? ROAD_WIDTH / 2 + 0.1 : ROAD_WIDTH / 2 + margin + 0.6;
    if (distToRoad(x, z) < roadMargin) return false;
    if (Math.hypot(x - POND.x, z - POND.z) < POND.r + (grassOnly ? 0.6 : margin + 1)) return false;
    for (const [hx, hz, r] of houseSpots) if (Math.hypot(x - hx, z - hz) < r + (grassOnly ? -1 : margin)) return false;
    for (const [a, b, c2, d] of KEEP_CLEAR_RECTS) {
      const pad = grassOnly ? -1.2 : margin;
      if (x > a - pad && x < c2 + pad && z > b - pad && z < d + pad) return false;
    }
    return true;
  };
  const nature = createNature(heightAt, isFree);
  scene.add(nature);

  // Ozdobne drzewa owocowe w obejściu gracza (poza wybiegiem).
  for (const [x, z, c] of [[11.8, 32, 0x83bd58], [33, 15.5, 0x6fae4f]]) {
    const t = placeOnGround(createModel('tree', { type: 'oak', color: c }), x, z, x, 0.05);
    t.scale.setScalar(0.65);
    scene.add(t);
  }

  // Łączymy statyczne bryły wsi w kilka dużych siatek (wydajność).
  mergeStatic(village);
  // domy klikalne do podpowiedzi: po scaleniu zostawiamy niewidzialne „pudełka” trafień
  const hitMat = new THREE.MeshBasicMaterial({ visible: false });
  const addHitBox = (x, z, w, h, d, rot, pick) => {
    const hb = new THREE.Mesh(new THREE.BoxGeometry(w, h, d), hitMat);
    hb.position.set(x, heightAt(x, z) + h / 2, z);
    hb.rotation.y = rot;
    hb.userData.pick = pick;
    scene.add(hb);
    refs.pickables.push(hb);
  };
  HOUSES.forEach((h, i) => addHitBox(h.x, h.z, h.w, 5, h.d, h.rot, { type: 'house', index: i }));
  addHitBox(FARM.house.x, FARM.house.z, 5, 5, 4.2, FARM.house.rot, { type: 'playerHouse' });
  addHitBox(CHURCH.x, CHURCH.z - 1, 6, 8, 12, CHURCH.rot, { type: 'church' });
  addHitBox(CHURCH.x, CHURCH.z + 4.9, 3.2, 16, 3.2, CHURCH.rot, { type: 'church' });
  addHitBox(WELL.x, WELL.z, 2, 2.4, 2, 0, { type: 'well' });
  addHitBox(SHRINE.x, SHRINE.z, 1, 3.6, 1, 0, { type: 'shrine' });
  addHitBox(POND.x, POND.z, POND.r * 2, 0.6, POND.r * 2, 0, { type: 'pond' });

  return refs;
}
