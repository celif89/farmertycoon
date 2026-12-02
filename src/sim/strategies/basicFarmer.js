// Prosta automatyczna strategia „gospodarza”: zbieraj, karm, sprzedawaj, kupuj kury.
// Używana przez `npm run sim`; w etapie 2 będzie bazą dla konkurentów AI.
// Zwraca listę poleceń – nie zmienia stanu sama (robi to dispatch).
import { getPrice } from '../economy.js';
import { coopHens } from '../state.js';

export function basicFarmerStrategy(state, data, { feedReserveDays = 4 } = {}) {
  const commands = [];
  const village = state.villageId;
  const perBag = data.balance.feed.portionsPerBag;
  const perDay = data.animals.hen.feedPortionsPerDay;

  for (const coop of state.coops) {
    if (coop.nest.length > 0) commands.push({ type: 'collectEggs', coopId: coop.id });
  }

  // Sprzedajemy wszystkie jajka (zbierane w tej samej turze też).
  const eggs = state.player.inventory.egg + state.coops.reduce((s, c) => s + c.nest.length, 0);
  if (eggs > 0) commands.push({ type: 'sell', item: 'egg', qty: eggs });

  // Pasza: trzymamy zapas na kilka dni.
  const hens = state.hens.length;
  const portionsOwned = state.player.inventory.feed * perBag + state.coops.reduce((s, c) => s + c.feeder, 0);
  const daysOfFeed = hens > 0 ? portionsOwned / (hens * perDay) : Infinity;
  let cash = state.player.cash + eggs * getPrice(state, data, village, 'egg');
  let bags = state.player.inventory.feed;
  if (daysOfFeed < feedReserveDays) {
    const feedPrice = getPrice(state, data, village, 'feed');
    if (cash >= feedPrice) {
      commands.push({ type: 'buy', item: 'feed', qty: 1 });
      cash -= feedPrice;
      bags += 1;
    }
  }

  for (const coop of state.coops) {
    const cap = data.buildings[coop.type].feederCapacityPortions;
    const fit = Math.floor((cap - coop.feeder) / perBag);
    if (fit > 0 && bags > 0) {
      commands.push({ type: 'fillFeeder', coopId: coop.id });
      bags -= Math.min(fit, bags);
    }
  }

  // Kura, gdy stać nas na nią i na worek paszy w zapasie.
  const henPrice = getPrice(state, data, village, 'hen');
  const feedPrice = getPrice(state, data, village, 'feed');
  const hasRoom = state.coops.some((c) => coopHens(state, c.id).length < data.buildings[c.type].capacity);
  if (hasRoom && cash >= henPrice + feedPrice) commands.push({ type: 'buyHen' });

  return commands;
}
