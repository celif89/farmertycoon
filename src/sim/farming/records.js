// Karty krów i świń gracza (statystyki → Obora), jak karty kur. Tylko gospodarstwo gracza.
import { dayOf } from '../time.js';

const isPlayer = (farm) => farm?.ownerType === 'player';

export function registerBeast(state, data, farm, a) {
  if (!isPlayer(farm) || !state.playerStats) return;
  state.playerStats.herd = state.playerStats.herd ?? {};
  state.playerStats.herd[a.id] = {
    id: a.id, name: a.name, species: a.species, role: a.role, breed: a.breed, origin: a.origin, motherId: a.motherId,
    day: dayOf(state.time.minute, data), milk: 0, calves: 0, startWeight: a.weight, endDay: null, endReason: null, soldFor: 0, awards: [],
  };
  const mother = a.motherId ? state.playerStats.herd[a.motherId] : null;
  if (mother) mother.calves = (mother.calves ?? 0) + 1;
}

/** Aktualizacja karty (imię po dorośnięciu, waga). */
export function updateBeastCard(state, farm, a) {
  const card = isPlayer(farm) ? state.playerStats?.herd?.[a.id] : null;
  if (card) Object.assign(card, { name: a.name, role: a.role, weight: a.weight });
}

export function beastAward(state, data, farm, id, text) {
  const card = isPlayer(farm) ? state.playerStats?.herd?.[id] : null;
  if (card) card.awards.push({ day: dayOf(state.time.minute, data), text });
}

export function beastGone(state, data, farm, a, reason, price = 0) {
  const herd = isPlayer(farm) ? state.playerStats?.herd : null;
  const card = herd?.[a.id];
  if (!card) return;
  Object.assign(card, { endDay: dayOf(state.time.minute, data), endReason: reason, soldFor: price, name: a.name, weight: a.weight });
  const gone = Object.values(herd).filter((h) => h.endDay !== null).sort((x, y) => x.endDay - y.endDay);
  const max = data.stats.maxDepartedHens;
  for (const h of gone.slice(0, Math.max(0, gone.length - max))) delete herd[h.id];
}
