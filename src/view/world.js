// Składanie świata: teren, wieś, działki trzech gospodarstw, targ, przyroda.
// Kurniki są dynamiczne (rozbudowa, drugi kurnik) – tworzy je coopsView.js.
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
import { HOUSES, SHOP, CHURCH, WELL, SHRINE, POND, ROAD_WIDTH, KEEP_CLEAR_RECTS, PLOTS, MARKET, PLACES, MAP } from './layout.js';

function placeOnGround(obj, x, z, rot = 0, sink = 0.05) {
  obj.position.set(x, heightAt(x, z) - sink, z);
  obj.rotation.y = rot;
  return obj;
}

function localToWorld(obj, v) {
  obj.updateMatrixWorld(true);
  return v.clone().applyMatrix4(obj.matrixWorld);
}

/**
 * @param farms lista { id, name, color, plotId, ownerType } (z danych – świat powstaje przed wczytaniem gry)
 */
export function createWorld(scene, farms) {
  const terrain = createTerrain();
  scene.add(terrain.group);

  const village = new THREE.Group();
  village.name = 'village-static';
  scene.add(village);

  const refs = { terrain, chimneys: [], lanterns: [], houseDoors: [], pickables: [], cloths: [], farmDoors: {}, stalls: {}, festival: null, gardens: {} };

  // --- domy sąsiadów ---
  HOUSES.forEach((h, i) => {
    const house = createModel('house', {
      w: h.w, d: h.d,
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
  });

  // --- kościółek, studnia, kapliczka, ławki, latarnie, pranie ---
  const church = placeOnGround(createModel('church'), CHURCH.x, CHURCH.z, CHURCH.rot);
  village.add(church);
  refs.houseDoors.push(localToWorld(church, church.userData.door));
  village.add(placeOnGround(createModel('well'), WELL.x, WELL.z, 0.3));
  village.add(placeOnGround(createModel('shrine'), SHRINE.x, SHRINE.z, Math.PI * 0.95));
  village.add(placeOnGround(createModel('bench'), WELL.x + 2.4, WELL.z + 0.4, -0.4));
  for (const [x, z, r] of [[SHOP.x - 4.6, SHOP.z + 3.6, 0], [CHURCH.x - 2.6, CHURCH.z + 9.5, Math.PI], [-30, 5.5, 0], [MARKET.rect[2] + 0.6, MARKET.rect[3] - 0.5, 0]]) {
    const lantern = placeOnGround(createModel('lantern'), x, z, r);
    village.add(lantern);
    refs.lanterns.push({ lamp: lantern.userData.lamp, pos: localToWorld(lantern, lantern.userData.lampPos) });
  }
  const laundry = placeOnGround(createModel('laundry'), -36, 21, 0.2);
  village.add(laundry);
  laundry.traverse((o) => o.userData.cloth && refs.cloths.push(o));
  for (const i of [0, 2, 4, 5]) {
    const h = HOUSES[i];
    const s = h.rot === 0 ? 1 : -1;
    const fz = h.z + s * (h.d / 2 + 2.2);
    village.add(makeFence([[h.x - h.w / 2 - 1.5, fz], [h.x + h.w / 2 + 1.5, fz]], heightAt, { gaps: [{ x: h.x - h.w * 0.12, z: fz, width: 1.6 }], color: PALETTE.white, postColor: PALETTE.white, height: 0.7 }));
  }
  village.add(makeFence([[CHURCH.x - 6, CHURCH.z - 10], [CHURCH.x + 6, CHURCH.z - 10], [CHURCH.x + 6, CHURCH.z + 9], [CHURCH.x - 6, CHURCH.z + 9]], heightAt, {
    closed: true, gaps: [{ x: CHURCH.x, z: CHURCH.z + 9, width: 2.6 }, { x: CHURCH.x + 6, z: CHURCH.z + 3, width: 2.4 }], color: PALETTE.stone, postColor: PALETTE.stoneDark, height: 0.6, spacing: 1.2,
  }));

  // --- działki gospodarstw ---
  for (const farm of farms) {
    const plot = PLOTS[farm.plotId];
    const [x0, z0, x1, z1] = plot.rect;
    village.add(makeFence([[x0, z0], [x1, z0], [x1, z1], [x0, z1]], heightAt, { closed: true, gaps: [{ x: plot.gate.x, z: plot.gate.z, width: plot.gate.width }] }));
    const house = createModel('house', { w: 5, d: 4.2, wall: farm.ownerType === 'player' ? PALETTE.white : farm.plotId === 'plot2' ? 0xe0c8a0 : 0xf0dce8, roof: farm.ownerType === 'player' ? 0x8f5a46 : farm.plotId === 'plot2' ? 0x7d6a50 : 0x8a6bb0, shutters: PALETTE.shutters[farm.plotId === 'plot3' ? 3 : 0], light: 2, porch: true });
    placeOnGround(house, plot.house.x, plot.house.z, plot.house.rot);
    village.add(house);
    refs.chimneys.push(localToWorld(house, house.userData.chimney));
    refs.farmDoors[farm.id] = localToWorld(house, house.userData.door);
    const sign = placeOnGround(createModel('farmSign', { text: farm.ownerType === 'player' ? 'U Ciebie' : farm.ownerShort === 'Heniek' ? 'U Heńka' : 'U Grażyny', color: farm.color }), plot.gate.x + plot.gate.width / 2 + 0.6, plot.gate.z - 0.6, 0);
    village.add(sign);
    if (plot.garden) {
      // ozdobny warzywnik przy domu – osobna bryła (keep), bo widok chowa go, gdy w tym miejscu są prawdziwe grządki (etap 5)
      const deco = new THREE.Group();
      deco.name = `garden-deco-${farm.id}`;
      for (let r = 0; r < 4; r++) {
        const bed = new THREE.Mesh(new THREE.BoxGeometry(5, 0.18, 0.7), mat(PALETTE.soil));
        placeOnGround(bed, plot.garden.x, plot.garden.z + r * 1.3, 0, -0.05);
        bed.receiveShadow = true;
        deco.add(bed);
        for (let k = 0; k < 7; k++) {
          const plant = new THREE.Mesh(new THREE.IcosahedronGeometry(0.2, 0), mat(r % 2 ? 0x7fb556 : 0x9ccc6c));
          plant.position.set(plot.garden.x - 2.1 + k * 0.7, bed.position.y + 0.2, bed.position.z);
          plant.scale.y = 0.7;
          plant.castShadow = true;
          deco.add(plant);
        }
      }
      mergeStatic(deco);
      deco.userData.keep = true;
      village.add(deco);
      refs.gardens[farm.id] = deco;
    }
    const hb = new THREE.Mesh(new THREE.BoxGeometry(5, 5, 4.2), new THREE.MeshBasicMaterial({ visible: false }));
    hb.position.set(plot.house.x, heightAt(plot.house.x, plot.house.z) + 2.5, plot.house.z);
    hb.userData.pick = { type: farm.ownerType === 'player' ? 'playerHouse' : 'farmHouse', farmId: farm.id };
    scene.add(hb);
    refs.pickables.push(hb);
  }

  // --- targ: plac, stragany po jednym na gospodarstwo ---
  const [mx0, mz0, mx1, mz1] = MARKET.rect;
  const square = new THREE.Mesh(new THREE.PlaneGeometry(mx1 - mx0, mz1 - mz0, 8, 6), new THREE.MeshLambertMaterial({ color: 0xd9c9a8, flatShading: true, polygonOffset: true, polygonOffsetFactor: -3, polygonOffsetUnits: -3 }));
  square.rotation.x = -Math.PI / 2;
  square.position.set((mx0 + mx1) / 2, heightAt((mx0 + mx1) / 2, (mz0 + mz1) / 2) + 0.04, (mz0 + mz1) / 2);
  square.receiveShadow = true;
  scene.add(square);
  farms.forEach((farm, i) => {
    const x = mx0 + 2.2 + i * 4.6;
    const stall = placeOnGround(createModel('stall', { color: farm.color }), x, mz0 + 3, 0);
    stall.userData.pick = { type: 'market' };
    scene.add(stall);
    refs.pickables.push(stall);
    refs.stalls[farm.id] = { object: stall, eggs: stall.userData.eggs, standAt: new THREE.Vector3(x, heightAt(x, mz0 + 2), mz0 + 2) };
  });
  // girlandy festynowe (widoczne tylko w dzień festynu)
  const festival = new THREE.Group();
  const flagColors = [0xe8574a, 0xf7d24a, 0x5b88b5, 0x6aa36a, 0xf2a0c0];
  for (let i = 0; i < 24; i++) {
    const t = i / 23;
    const x = mx0 + t * (mx1 - mx0);
    const flag = new THREE.Mesh(new THREE.ConeGeometry(0.18, 0.4, 3), mat(flagColors[i % flagColors.length], {}, { snow: 0 }));
    flag.rotation.x = Math.PI;
    flag.position.set(x, 3.6 - Math.sin(t * Math.PI) * 0.6, mz1 - 0.5);
    festival.add(flag);
  }
  for (const x of [mx0, mx1]) {
    const pole = new THREE.Mesh(new THREE.CylinderGeometry(0.06, 0.08, 4, 5), mat(PALETTE.woodDark));
    pole.position.set(x, 2, mz1 - 0.5);
    festival.add(pole);
  }
  for (let i = 0; i < 5; i++) {
    const balloon = new THREE.Mesh(new THREE.IcosahedronGeometry(0.3, 1), mat(flagColors[i], {}, { snow: 0 }));
    balloon.position.set(mx0 + 1 + i * 2.8, 4.5 + (i % 2) * 0.5, mz1 - 1);
    balloon.userData.balloon = i;
    festival.add(balloon);
  }
  festival.visible = false;
  scene.add(festival);
  refs.festival = festival;
  refs.marketCenter = new THREE.Vector3((mx0 + mx1) / 2, heightAt((mx0 + mx1) / 2, (mz0 + mz1) / 2), (mz0 + mz1) / 2);
  refs.marketRect = MARKET.rect;

  // --- sklep i tablica ogłoszeń (klikalne) ---
  const shop = mergeStatic(placeOnGround(createModel('shop'), SHOP.x, SHOP.z, 0));
  shop.userData.pick = { type: 'shop' };
  scene.add(shop);
  refs.pickables.push(shop);
  refs.shop = shop;
  refs.shopDoor = localToWorld(shop, shop.userData.door);
  refs.houseDoors.push(refs.shopDoor);
  refs.chimneys.push(localToWorld(shop, shop.userData.chimney));
  const board = mergeStatic(placeOnGround(createModel('noticeBoard'), PLACES.noticeBoard.x, PLACES.noticeBoard.z, -0.3));
  board.userData.pick = { type: 'board' };
  scene.add(board);
  refs.pickables.push(board);
  refs.board = board;

  // --- przyroda ---
  const houseSpots = HOUSES.map((h) => [h.x, h.z, Math.max(h.w, h.d) / 2 + 3]);
  houseSpots.push([SHOP.x, SHOP.z, 7], [SHRINE.x, SHRINE.z, 2.5], [-36, 21, 3], [PLACES.noticeBoard.x, PLACES.noticeBoard.z, 2]);
  const isFree = (x, z, margin = 1, grassOnly = false) => {
    if (Math.abs(x) > MAP.half - 1 || Math.abs(z) > MAP.half - 1) return false;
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
  refs.nature = nature;
  refs.treePositions = nature.userData.treePositions;

  mergeStatic(village);

  // niewidzialne „pudełka trafień” dla podpowiedzi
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
  addHitBox(CHURCH.x, CHURCH.z - 1, 6, 8, 12, CHURCH.rot, { type: 'church' });
  addHitBox(CHURCH.x, CHURCH.z + 4.9, 3.2, 16, 3.2, CHURCH.rot, { type: 'church' });
  addHitBox(WELL.x, WELL.z, 2, 2.4, 2, 0, { type: 'well' });
  addHitBox(SHRINE.x, SHRINE.z, 1, 3.6, 1, 0, { type: 'shrine' });
  addHitBox(POND.x, POND.z, POND.r * 2, 0.6, POND.r * 2, 0, { type: 'pond' });
  addHitBox((mx0 + mx1) / 2, (mz0 + mz1) / 2, mx1 - mx0, 0.4, mz1 - mz0, 0, { type: 'market' });

  refs.churchRoof = new THREE.Vector3(PLACES.churchRoof.x, PLACES.churchRoof.y, PLACES.churchRoof.z);
  return refs;
}
