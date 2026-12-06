// Ranking gospodarstw na tablicy ogłoszeń: wartość majątku = gotówka + zwierzęta + budynki + zapasy.
import { marketDef } from './goods.js';
import { coopLevelDef } from './state.js';
import { breedDef } from './breeds.js';
import { farmPlots, plotPrice } from './land.js';
import { beastValue } from './farming/livestock.js';
import { machinesValue } from './farming/machines.js';
import { quickSalePrice, STORE_ITEMS } from './farming/storage.js';
import { rabbitValue } from './branches/rabbits.js';
import { rungDef } from './progression.js';

export function animalValue(data, animal) {
  const shop = data.balance.shop;
  const value = breedDef(data, animal.breed).value;
  if (animal.stage === 'chick') return Math.max(shop.buys.chick, value * 0.3);
  if (animal.sex === 'rooster') return Math.max(shop.buys.rooster, value * 0.8);
  const b = data.balance.hens;
  const age = animal.ageDays;
  const k = age <= b.layDeclineStartDays ? 1 : Math.max(0.3, 1 - (age - b.layDeclineStartDays) / (b.layStopDays - b.layDeclineStartDays));
  return value * k;
}

export function farmWealth(data, farm, state = null) {
  const shop = data.balance.shop;
  let v = farm.cash;
  if (state) for (const p of farmPlots(state, farm)) if (!data.map.plots[p].home) v += plotPrice(data, p) * 0.8;
  v += (farm.inventory.eggPremium ?? 0) * shop.buys.eggPremium + (farm.inventory.eggGolden ?? 0) * shop.buys.eggGolden;
  for (const a of farm.animals) v += animalValue(data, a);
  for (const c of farm.coops) {
    v += coopLevelDef(data, c).value;
    if (c.insulated) v += shop.sells.insulation * 0.5;
  }
  for (const [k, owned] of Object.entries(farm.upgrades)) if (owned) v += (shop.sells[k] ?? 0) * 0.5;
  // etap 5.1: sprzęt automatyzujący – połowa ceny (jak narzędzia)
  const devices = (auto) => Object.entries(auto ?? {}).reduce((s, [id, on]) => s + (on ? (data.automation.devices[id]?.cost ?? 0) * 0.5 : 0), 0);
  for (const c of farm.coops) v += devices(c.auto);
  for (const b of farm.buildings ?? []) v += devices(b.auto);
  for (const auto of Object.values(farm.auto ?? {})) v += devices(auto);
  v += ((farm.inventory.egg ?? 0) + (farm.stall?.goods?.egg ?? 0)) * marketDef(data, 'egg').basePrice * 0.7;
  v += (farm.inventory.feed ?? 0) * shop.sells.feed * 0.8;
  // etap 4: krowy i świnie, budynki gospodarskie, maszyny, zapasy w magazynach, zagony
  for (const a of farm.livestock ?? []) v += a.species === 'rabbit' ? rabbitValue(data, a) : beastValue(data, a, state);
  for (const b of farm.buildings ?? []) {
    const levels = data.buildings[b.type].levels;
    for (let i = 0; i < b.level; i++) v += (levels[i].cost ?? 0) * 0.6;
  }
  v += machinesValue(data, farm);
  if (state?.town) for (const item of STORE_ITEMS) v += (farm.inventory[item] ?? 0) * quickSalePrice(state, data, item);
  v += (farm.beds ?? []).length * data.crops.bed.markCost;
  // etap 5: rozwój gospodarstwa – szczeble drzewka (narzędzia i wiedza) liczą się za połowę ceny
  for (const id of farm.development?.owned ?? []) v += (rungDef(data, id)?.cash ?? 0) * 0.5;
  // etap 5: rodziny pszczele, drzewa w sadzie i płody na sprzedaż (miód, warzywa, owoce) po cenie skupu sklepu
  v += (farm.hives ?? []).reduce((s, h) => s + data.bees.prices.colony * 0.6 * Math.min(1, h.strength / data.bees.colony.startStrength), 0);
  v += (farm.trees ?? []).reduce((s, t) => s + (data.orchard.kinds[t.kind]?.sapling ?? 0) * (t.old ? 1 : 1 + Math.min(2, t.age / 40)), 0);
  for (const [item, q] of Object.entries(farm.inventory)) {
    if (q > 0 && !['egg', 'eggPremium', 'eggGolden', 'feed', 'oldHen', 'rooster', 'chick'].includes(item) && !STORE_ITEMS.includes(item) && shop.buys[item]) v += q * shop.buys[item] * 0.7;
  }
  return Math.round(v * 100) / 100;
}

/** Ranking: posortowana lista { farm, wealth, hens, marketShare, position }. */
export function ranking(state, data) {
  const totalWeek = state.farms.reduce((s, f) => s + f.stats.weekMarketSold, 0);
  const rows = state.farms.map((farm) => ({
    farm,
    wealth: farmWealth(data, farm, state),
    hens: farm.animals.filter((a) => a.stage === 'adult' && a.sex === 'hen').length,
    breeds: Object.keys(farm.book ?? {}).length,
    marketShare: totalWeek > 0 ? farm.stats.weekMarketSold / totalWeek : 0,
  }));
  rows.sort((a, b) => b.wealth - a.wealth);
  rows.forEach((r, i) => (r.position = i + 1));
  return rows;
}

export function rankOf(state, data, farmId) {
  return ranking(state, data).find((r) => r.farm.id === farmId)?.position ?? null;
}
