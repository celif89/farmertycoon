// Tymczasowy kojec i kontrola rozrodu (etap 5.1).
//
// Kojec (`farm.holding`): zwierzęta, które nie zmieściły się w budynkach (np. stary zapis z przepełnioną klatką).
// Trzyma je sąsiad – nie jedzą z naszych zapasów i nie starzeją się; gracz sprzedaje je do skupu albo przenosi,
// gdy zrobi miejsce. Wpis: { kind: 'hen' | 'beast', fromId, animal }.
// Rozród: `b.breeding === false` = samiec oddzielony (króliki, byk w oborze) – żadnych nowych ciąż.
import { earn, roundMoney, getPrice } from './economy.js';
import { capacityOf, usedPlaces, findPlace, speciesOfPlace, isCoopPlace } from './capacity.js';
import { beastSalePrice } from './farming/livestock.js';
import { rabbitSalePrice } from './branches/rabbits.js';
import { beastGone } from './farming/records.js';

const fail = (error, extra = {}) => ({ ok: false, error, ...extra });

/** Gatunek zwierzęcia z kojca: 'hen' (kury, koguty, pisklęta) albo species (cow | pig | rabbit). */
export function holdingSpecies(entry) {
  return entry.kind === 'hen' ? 'hen' : entry.animal.species;
}

/** Cena w skupie za zwierzę z kojca (kury – jak w sklepie „na rosół”, reszta – skup w miasteczku). */
export function holdingPrice(state, data, farm, entry) {
  const a = entry.animal;
  if (entry.kind === 'hen') {
    const item = a.stage === 'chick' ? 'chick' : a.sex === 'rooster' ? 'rooster' : 'oldHen';
    return getPrice(state, data, 'shop', item, farm.id, 'sell');
  }
  if (a.species === 'rabbit') return rabbitSalePrice(state, data, farm, a, 'town');
  // ssące prosię bez matki – skup płaci jak za warchlaka o połowę taniej
  return beastSalePrice(state, data, a) || roundMoney(data.livestock.shop.pigletSell * 0.5);
}

export const holdingHandlers = {
  /** Sprzedaż zwierząt z kojca do skupu: jedno (animalId) albo wszystkie (all: true). */
  holdingSell(state, data, farm, { animalId, all = false }) {
    const list = farm.holding ?? [];
    const sold = all ? [...list] : list.filter((e) => e.animal.id === animalId);
    if (!sold.length) return fail(list.length ? 'unknownAnimal' : 'holdingEmpty');
    let total = 0;
    for (const e of sold) {
      const price = holdingPrice(state, data, farm, e);
      total += price;
      if (e.kind === 'beast') beastGone(state, data, farm, e.animal, 'sold', price);
    }
    total = roundMoney(total);
    farm.holding = list.filter((e) => !sold.includes(e));
    earn(farm, total, 'animals');
    farm.stats.animalsSold = (farm.stats.animalsSold ?? 0) + sold.length;
    return { ok: true, events: [{ type: 'holdingSold', farmId: farm.id, count: sold.length, total }] };
  },

  /** Przeniesienie zwierzęcia z kojca do kurnika/budynku z wolnym miejscem. */
  holdingPlace(state, data, farm, { animalId, placeId }) {
    const entry = (farm.holding ?? []).find((e) => e.animal.id === animalId);
    if (!entry) return fail('unknownAnimal');
    const place = findPlace(farm, placeId);
    if (!place || speciesOfPlace(data, place) !== holdingSpecies(entry)) return fail('unknownBuilding');
    // kogut nie zajmuje miejsca kur (własna grzęda) – limit kogutów pilnuje moveAnimal; tu prosto: kury i pisklęta
    const takesPlace = !(entry.kind === 'hen' && entry.animal.sex === 'rooster' && entry.animal.stage === 'adult');
    if (takesPlace && usedPlaces(farm, place) >= capacityOf(data, place)) return fail(isCoopPlace(place) ? 'coopFull' : 'shedFull');
    const a = entry.animal;
    if (entry.kind === 'hen') {
      a.coopId = place.id;
      a.motherId = null;
      farm.animals.push(a);
    } else {
      a.buildingId = place.id;
      a.place = 'inside';
      a.trip = null;
      farm.livestock.push(a);
    }
    farm.holding = farm.holding.filter((e) => e !== entry);
    return { ok: true, events: [{ type: 'holdingPlaced', farmId: farm.id, animalId, placeId }] };
  },

  /** „Oddziel samca” (on: false) / „Połącz parę” (on: true) – kontrola rozrodu w klatce albo oborze. */
  setBreeding(state, data, farm, { buildingId, on }) {
    const b = (farm.buildings ?? []).find((x) => x.id === buildingId);
    if (!b || !['rabbit', 'cow'].includes(data.buildings[b.type]?.species)) return fail('unknownBuilding');
    b.breeding = Boolean(on);
    if (!b.breeding) b.breedPaused = false;
    return { ok: true, events: [{ type: 'breedingSet', farmId: farm.id, buildingId, on: b.breeding }] };
  },
};
