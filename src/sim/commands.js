// Polecenia gracza. Każda akcja to obiekt, np. { type: 'sell', item: 'egg', qty: 10 }.
// Ta sama ścieżka posłuży później botom (konkurentom AI) i graczom sieciowym.
// Handler zwraca { ok: true, events: [...] } albo { ok: false, error: 'kodBłędu' }.
// Kody błędów tłumaczy na polski warstwa UI (src/ui/texts.js).
import { getPrice, canAfford, addCash, roundMoney } from './economy.js';
import { findCoop, coopHens, createHen } from './state.js';

const fail = (error, extra = {}) => ({ ok: false, error, ...extra });

function isPositiveInt(n) {
  return Number.isInteger(n) && n > 0;
}

export const commandHandlers = {
  /** Zebranie wszystkich jajek z gniazda kurnika do magazynu gracza. */
  collectEggs(state, data, { coopId }) {
    const coop = findCoop(state, coopId);
    if (!coop) return fail('unknownCoop');
    const count = coop.nest.length;
    if (count === 0) return fail('nestEmpty');
    coop.nest = [];
    state.player.inventory.egg += count;
    state.stats.eggsCollected += count;
    return { ok: true, events: [{ type: 'eggsCollected', coopId, count }] };
  },

  /** Wsypanie worków paszy do karmnika. Bez `bags` – tyle, ile się zmieści. */
  fillFeeder(state, data, { coopId, bags }) {
    const coop = findCoop(state, coopId);
    if (!coop) return fail('unknownCoop');
    if (bags !== undefined && !isPositiveInt(bags)) return fail('badQty');
    const perBag = data.balance.feed.portionsPerBag;
    const capacity = data.buildings[coop.type].feederCapacityPortions;
    const fit = Math.floor((capacity - coop.feeder) / perBag);
    if (fit <= 0) return fail('feederFull');
    const have = state.player.inventory.feed;
    if (have <= 0) return fail('noFeed');
    const used = Math.min(bags ?? fit, fit, have);
    state.player.inventory.feed -= used;
    coop.feeder += used * perBag;
    return { ok: true, events: [{ type: 'feederFilled', coopId, bags: used, portions: coop.feeder }] };
  },

  /** Sprzedaż towaru w sklepie wsi. */
  sell(state, data, { item, qty, villageId = state.villageId }) {
    const def = data.items[item];
    if (!def || !def.shopBuys) return fail('cannotSell');
    if (!isPositiveInt(qty)) return fail('badQty');
    if ((state.player.inventory[item] ?? 0) < qty) return fail('notEnoughItems');
    const total = roundMoney(getPrice(state, data, villageId, item) * qty);
    state.player.inventory[item] -= qty;
    addCash(state, total);
    state.stats.moneyEarned = roundMoney(state.stats.moneyEarned + total);
    if (item === 'egg') state.stats.eggsSold += qty;
    return { ok: true, events: [{ type: 'sold', item, qty, total, villageId }] };
  },

  /** Zakup towaru w sklepie wsi. */
  buy(state, data, { item, qty, villageId = state.villageId }) {
    const def = data.items[item];
    if (!def || !def.shopSells) return fail('cannotBuy');
    if (!isPositiveInt(qty)) return fail('badQty');
    const total = roundMoney(getPrice(state, data, villageId, item) * qty);
    if (!canAfford(state, total)) return fail('notEnoughCash', { needed: total });
    addCash(state, -total);
    state.player.inventory[item] = (state.player.inventory[item] ?? 0) + qty;
    state.stats.moneySpent = roundMoney(state.stats.moneySpent + total);
    if (item === 'feed') state.stats.feedBought += qty;
    return { ok: true, events: [{ type: 'bought', item, qty, total, villageId }] };
  },

  /** Zakup nowej kury do kurnika (o ile jest miejsce). */
  buyHen(state, data, { coopId, villageId = state.villageId } = {}) {
    const coop = coopId ? findCoop(state, coopId) : state.coops.find((c) =>
      coopHens(state, c.id).length < data.buildings[c.type].capacity);
    if (!coop) return fail(coopId ? 'unknownCoop' : 'coopFull');
    if (coopHens(state, coop.id).length >= data.buildings[coop.type].capacity) return fail('coopFull');
    const price = getPrice(state, data, villageId, 'hen');
    if (!canAfford(state, price)) return fail('notEnoughCash', { needed: price });
    addCash(state, -price);
    state.stats.moneySpent = roundMoney(state.stats.moneySpent + price);
    state.stats.hensBought += 1;
    const hen = createHen(state, data, coop.id);
    // Nowa kura je dopiero od jutra i jutro losuje swoje jajko.
    hen.fedToday = false;
    return { ok: true, events: [{ type: 'henBought', henId: hen.id, coopId: coop.id, price }] };
  },
};

/** Wykonuje polecenie na stanie. Nie rzuca wyjątków dla błędów gracza. */
export function applyCommand(state, data, command) {
  if (!command || typeof command.type !== 'string') return fail('badCommand');
  const handler = commandHandlers[command.type];
  if (!handler) return fail('unknownCommand');
  return handler(state, data, command);
}
