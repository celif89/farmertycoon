// Ekonomia: ceny i operacje na pieniądzach.
// WAŻNE: każda cena w grze przechodzi przez getPrice().
// W etapie 2 podmienimy wnętrze tej funkcji na dynamiczny rynek (popyt/podaż),
// a reszta gry nawet tego nie zauważy.

/** Zaokrąglenie kwot do groszy (unikamy błędów typu 0.1 + 0.2). */
export function roundMoney(value) {
  return Math.round(value * 100) / 100;
}

/**
 * Cena towaru w danej wsi (w zł za sztukę).
 * Dla towarów, które sklep skupuje (jajka) – tyle sklep płaci graczowi.
 * Dla towarów, które sklep sprzedaje (pasza, kury) – tyle gracz płaci.
 * @param {object} state  stan gry (w etapie 2 rynek będzie trzymał tu swoje dane)
 * @param {object} data   dane gry
 * @param {string} villageId  id wsi, np. 'kokoszkowo'
 * @param {string} item   id towaru, np. 'egg', 'feed', 'hen'
 */
export function getPrice(state, data, villageId, item) {
  if (!data.villages[villageId]) throw new Error(`Nieznana wieś: ${villageId}`);
  if (data.items[item]) return data.items[item].basePrice;
  if (data.animals[item]) return data.animals[item].price;
  throw new Error(`Nieznany towar: ${item}`);
}

export function canAfford(state, amount) {
  return state.player.cash + 1e-9 >= amount;
}

export function addCash(state, amount) {
  state.player.cash = roundMoney(state.player.cash + amount);
}
