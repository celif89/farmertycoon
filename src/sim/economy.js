// Ekonomia: ceny i pieniądze.
// WAŻNE: każda cena w grze przechodzi przez getPrice().
import { marketDef } from './goods.js';
import { marketPrice } from './market.js';
import { param } from './params.js';
import { findFarm } from './state.js';

/** Zaokrąglenie kwot do groszy (unikamy błędów typu 0.1 + 0.2). */
export function roundMoney(value) {
  return Math.round(value * 100) / 100;
}

/**
 * Cena towaru w danym miejscu.
 * @param placeId 'shop' (sklep „U Krysi”) albo 'market' (targ)
 * @param item    np. 'egg', 'feed', 'hen', 'rooster', 'oldHen', 'candler'...
 * @param farmId  gospodarstwo, dla którego liczymy cenę (umiejętności, np. „Targowy spryt”)
 * @param side    'sell' – gospodarstwo sprzedaje, 'buy' – kupuje. Domyślnie zgadujemy po towarze.
 */
export function getPrice(state, data, placeId, item, farmId = null, side = null) {
  const farm = farmId ? findFarm(state, farmId) : null;
  if (placeId === 'shop') {
    const shop = data.balance.shop;
    const s = side ?? (item in shop.buys && !(item in shop.sells) ? 'sell' : 'buy');
    const table = s === 'sell' ? shop.buys : shop.sells;
    if (!(item in table)) throw new Error(`Sklep nie ${s === 'sell' ? 'skupuje' : 'sprzedaje'}: ${item}`);
    return table[item];
  }
  if (placeId === 'market') {
    if (!marketDef(data, item)) throw new Error(`Na targu nie ma: ${item}`);
    return roundMoney(param(data, farm, 'marketPrice', marketPrice(state, data, item)));
  }
  throw new Error(`Nieznane miejsce: ${placeId}`);
}

/** Cena budowy / rozbudowy z uwzględnieniem umiejętności „Złota rączka”. */
export function buildPrice(data, farm, baseCost) {
  return roundMoney(param(data, farm, 'buildCost', baseCost));
}

export function addCash(farm, amount) {
  farm.cash = roundMoney(farm.cash + amount);
}

/** Czy gospodarstwo może wydać kwotę. credit = zakup „na zeszyt” (np. pasza u Krysi). */
export function canSpend(data, farm, amount, { credit = false } = {}) {
  const floor = credit ? data.balance.shop.creditLimit : 0;
  return farm.cash - amount + 1e-9 >= floor;
}

function book(farm, kind, category, amount) {
  const t = (farm.stats[kind] ??= {});
  t[category] = roundMoney((t[category] ?? 0) + amount);
}

/**
 * Wydatek z księgowaniem w statystykach.
 * @param category feed | animals | build | upgrades | vet | helper | land | power | care | other (stats.json)
 */
export function spend(farm, amount, category = 'other') {
  addCash(farm, -amount);
  farm.stats.moneySpent = roundMoney(farm.stats.moneySpent + amount);
  book(farm, 'expense', category, amount);
}

/**
 * Przychód z księgowaniem w statystykach.
 * @param category eggs | animals | orders | prizes | other
 */
export function earn(farm, amount, category = 'other') {
  addCash(farm, amount);
  farm.stats.moneyEarned = roundMoney(farm.stats.moneyEarned + amount);
  book(farm, 'income', category, amount);
}
