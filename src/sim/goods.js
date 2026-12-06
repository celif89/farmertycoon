// Katalog towarów (etap 5.1): jedno miejsce, z którego handel wie, co można sprzedać, gdzie i za ile.
// Dane: items.json → trade { cat, skup, market, skupPrice, skupRef, animal } (opis w balance.json → trade._opis).
// Moduł bez zależności – korzystają z niego rynek (market.js), handel (trade.js), boty i interfejs.

/** Definicja handlowa towaru albo null. */
export function tradeDef(data, item) {
  return data.items[item]?.trade ?? null;
}

/** Parametry ceny na targu (basePrice, demand, dropPerUnit, …) albo null – towar spoza targu. */
export function marketDef(data, item) {
  return data.items[item]?.trade?.market ?? null;
}

const cache = new WeakMap();
function lists(data) {
  let c = cache.get(data.items);
  if (!c) {
    const all = Object.keys(data.items).filter((id) => data.items[id].trade);
    c = { all, market: all.filter((id) => data.items[id].trade.market) };
    cache.set(data.items, c);
  }
  return c;
}

/** Wszystkie towary, które da się sprzedać (skup bierze każdy z nich). */
export function tradeGoods(data) {
  return lists(data).all;
}

/** Towary z targu (dynamiczna cena, stragan, historia 14 dni). */
export function marketGoods(data) {
  return lists(data).market;
}

/** Zwierzę jako towar: 'rabbit' | 'chick' | 'hen' | 'rooster' | 'piglet' | 'pig' | 'cow' | 'calf' albo null. */
export function animalGood(data, item) {
  return data.items[item]?.trade?.animal ?? null;
}

/** Pusty stragan (etap 5.1: każdy towar ma swoją ilość i swoją cenę; zwierzęta – lista id). */
export function emptyStall() {
  return { goods: {}, prices: {}, animals: {} };
}

/** Ile sztuk towaru leży na straganie gospodarstwa. */
export function stallQty(farm, item) {
  const s = farm.stall;
  if (!s) return 0;
  return (s.animals?.[item]?.length ?? 0) + (s.goods?.[item] ?? 0);
}

/** Łącznie na straganie (wszystkie towary). */
export function stallTotal(farm) {
  const s = farm.stall;
  if (!s) return 0;
  let n = 0;
  for (const v of Object.values(s.goods ?? {})) n += v;
  for (const v of Object.values(s.animals ?? {})) n += v.length;
  return n;
}

/** Cena ustawiona przez gracza (null = rynkowa). */
export function stallPriceOf(farm, item) {
  return farm.stall?.prices?.[item] ?? null;
}
