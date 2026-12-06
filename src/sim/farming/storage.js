// Magazyny: stodoła (siano, słoma, kiszonka), spichlerz (zboże), piwniczka (ziemniaki, kapusta, dynie).
// Pojemność grupy = spiżarnia domowa + budynki danego typu. Co się nie zmieści – sprzedajemy od razu taniej.
// Warzywa powoli się psują (w piwniczce wolniej), siano gnije w zawilgoconej stodole w deszczowe dni.
import { tradeDef } from '../goods.js';
import { roundMoney, earn } from '../economy.js';

export const STORE_ITEMS = ['wheat', 'barley', 'potato', 'cabbage', 'pumpkin', 'silage', 'hay', 'straw'];

/** Typ budynku-magazynu, do którego należy towar (barn / granary / cellar) albo null. */
export function storeGroupOf(data, item) {
  for (const type of ['barn', 'granary', 'cellar']) if (data.buildings[type].store.includes(item)) return type;
  return null;
}

/** Ile miejsca zajmuje jednostka towaru (dynia = kilka kg). */
export function unitSize(data, item) {
  return item === 'pumpkin' ? data.buildings.storage.pumpkinKg : 1;
}

export function storeCapacity(data, farm, group) {
  const def = data.buildings[group];
  let cap = def.store.reduce((s, it) => s + (data.buildings.storage.home[it] ?? 0) * unitSize(data, it), 0);
  for (const b of farm.buildings ?? []) if (b.type === group) cap += def.levels[b.level - 1].capacity;
  return cap;
}

export function storeUsed(data, farm, group) {
  return data.buildings[group].store.reduce((s, it) => s + (farm.inventory[it] ?? 0) * unitSize(data, it), 0);
}

/** Ile jednostek towaru jeszcze się zmieści. */
export function storeRoom(data, farm, item) {
  const group = storeGroupOf(data, item);
  if (!group) return Infinity;
  return Math.max(0, Math.floor((storeCapacity(data, farm, group) - storeUsed(data, farm, group)) / unitSize(data, item)));
}

export function hasBuilding(farm, type) {
  return (farm.buildings ?? []).some((b) => b.type === type);
}

function bestLevel(farm, type) {
  return Math.max(0, ...(farm.buildings ?? []).filter((b) => b.type === type).map((b) => b.level));
}

/**
 * Cena „od ręki” (gdy brak miejsca w magazynie) i do wyceny majątku: część stałej ceny skupu
 * (etap 5.1: z katalogu towarów – items.json → trade; zboże – cena skupu zboża w miasteczku).
 */
export function quickSalePrice(state, data, item) {
  const T = data.town;
  const def = tradeDef(data, item);
  let base = def?.market ? def.skup * def.market.basePrice : def?.skupPrice ?? 0;
  if (T.grain[item]) base = T.grain[item].base * (state.town?.grain[item]?.factor ?? 1);
  return roundMoney(base * T.quickSaleFactor);
}

// ---------- dynie (każda ma swoją wagę – liczy się na konkursie) ----------
export function addPumpkins(farm, weights) {
  farm.pumpkins = [...(farm.pumpkins ?? []), ...weights].sort((a, b) => b - a);
  farm.inventory.pumpkin = farm.pumpkins.length;
}

/** Zabiera n dyń – najpierw najmniejsze (największe zostają na konkurs). */
export function takePumpkins(farm, n) {
  const list = farm.pumpkins ?? [];
  const taken = list.splice(Math.max(0, list.length - n), n);
  farm.inventory.pumpkin = list.length;
  return taken;
}

export function takeItem(farm, item, qty) {
  if (item === 'pumpkin') return takePumpkins(farm, qty).length;
  const n = Math.min(qty, farm.inventory[item] ?? 0);
  farm.inventory[item] = Math.round(((farm.inventory[item] ?? 0) - n) * 100) / 100;
  return n;
}

/**
 * Plon trafia do magazynu; nadwyżka sprzedana od razu po cenie „od ręki”.
 * Zwraca { stored, sold, total }.
 */
export function storeHarvest(state, data, farm, item, qty, extra = {}) {
  const room = storeRoom(data, farm, item);
  const stored = Math.min(qty, room);
  const sold = qty - stored;
  if (item === 'pumpkin') {
    const weights = [...(extra.weights ?? [])].sort((a, b) => b - a);
    addPumpkins(farm, weights.slice(0, stored));
  } else {
    farm.inventory[item] = Math.round(((farm.inventory[item] ?? 0) + stored) * 100) / 100;
  }
  let total = 0;
  if (sold > 0) {
    total = roundMoney(sold * quickSalePrice(state, data, item));
    if (total > 0) earn(farm, total, 'crops');
  }
  return { stored, sold, total };
}

/** Raz dziennie: psucie się warzyw i kiszonki, gnicie siana w deszczowy dzień. */
export function storageMidnight(state, data, farm, { rainy }) {
  const S = data.buildings.storage;
  const lost = {};
  farm.spoilAcc = farm.spoilAcc ?? {};
  for (const item of STORE_ITEMS) {
    const qty = farm.inventory[item] ?? 0;
    if (qty <= 0) continue;
    let rate = S.spoilPerDay[item] ?? 0;
    const group = storeGroupOf(data, item);
    if (group === 'cellar') {
      const lvl = bestLevel(farm, 'cellar');
      rate *= lvl ? data.buildings.cellar.levels[lvl - 1].spoilFactor : S.outsideFactor;
    } else if (rate > 0 && !hasBuilding(farm, group)) rate *= S.outsideFactor;
    if (rainy && group === 'barn' && (item === 'hay' || item === 'straw')) {
      const lvl = bestLevel(farm, 'barn');
      rate += lvl ? data.buildings.barn.levels[lvl - 1].dampRot : data.buildings.barn.levels[0].dampRot * S.outsideFactor;
    }
    if (rate <= 0) continue;
    const acc = (farm.spoilAcc[item] ?? 0) + qty * rate;
    const n = Math.min(qty, Math.floor(acc));
    farm.spoilAcc[item] = acc - n;
    if (n > 0) {
      takeItem(farm, item, n);
      lost[item] = n;
    }
  }
  return lost;
}

/** Ile worków paszy można zrobić ze zboża (śrutownik). */
export function millableBags(data, farm) {
  const per = data.buildings.storage.millGrainPerBag;
  return Math.floor(((farm.inventory.wheat ?? 0) + (farm.inventory.barley ?? 0)) / per);
}
