// Ranking gospodarstw na tablicy ogłoszeń: wartość majątku = gotówka + zwierzęta + budynki + zapasy.
import { coopLevelDef } from './state.js';

export function animalValue(data, animal) {
  const shop = data.balance.shop;
  if (animal.stage === 'chick') return shop.buys.chick * 2;
  if (animal.sex === 'rooster') return shop.sells.rooster * 0.6;
  const b = data.balance.hens;
  const age = animal.ageDays;
  const k = age <= b.layDeclineStartDays ? 1 : Math.max(0.3, 1 - (age - b.layDeclineStartDays) / (b.layStopDays - b.layDeclineStartDays));
  return shop.sells.hen * k;
}

export function farmWealth(data, farm) {
  const shop = data.balance.shop;
  let v = farm.cash;
  for (const a of farm.animals) v += animalValue(data, a);
  for (const c of farm.coops) {
    v += coopLevelDef(data, c).value;
    if (c.insulated) v += shop.sells.insulation * 0.5;
  }
  for (const [k, owned] of Object.entries(farm.upgrades)) if (owned) v += (shop.sells[k] ?? 0) * 0.5;
  v += (farm.inventory.egg + farm.stall.egg) * data.balance.market.items.egg.basePrice * 0.7;
  v += farm.inventory.feed * shop.sells.feed * 0.8;
  return Math.round(v * 100) / 100;
}

/** Ranking: posortowana lista { farm, wealth, hens, marketShare, position }. */
export function ranking(state, data) {
  const totalWeek = state.farms.reduce((s, f) => s + f.stats.weekMarketSold, 0);
  const rows = state.farms.map((farm) => ({
    farm,
    wealth: farmWealth(data, farm),
    hens: farm.animals.filter((a) => a.stage === 'adult' && a.sex === 'hen').length,
    marketShare: totalWeek > 0 ? farm.stats.weekMarketSold / totalWeek : 0,
  }));
  rows.sort((a, b) => b.wealth - a.wealth);
  rows.forEach((r, i) => (r.position = i + 1));
  return rows;
}

export function rankOf(state, data, farmId) {
  return ranking(state, data).find((r) => r.farm.id === farmId)?.position ?? null;
}
