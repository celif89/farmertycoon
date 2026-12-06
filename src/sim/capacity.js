// Pojemność budynków – TWARDY LIMIT (etap 5.1).
//
// BŁĄD z etapu 5: w klatce na 6 miejsc żyło 26 królików. Przyczyna: narodziny (młode króliki, prosięta po odsadzeniu,
// cielęta) nie sprawdzały wolnych miejsc, a kurnik liczył tylko dorosłe kury – sklep sprzedawał kury, choć pisklęta
// za chwilę miały dorosnąć. Przepełnienie było „ściskiem” (więcej chorób), a gracz nie miał wyjścia.
//
// Zasady:
// - miejsca zajmuje KAŻDE zwierzę w budynku (także młode i ssące prosięta), w kurniku: dorosłe kury + pisklęta
//   (kogut ma własną grzędę – limit kogutów osobno, balance.hens.maxRoostersPerCoop);
// - ciąża rezerwuje miejsca na przyszłe młode (`reservedPlaces`) – zakup i krycie biorą je pod uwagę;
// - samica zachodzi w ciążę tylko wtedy, gdy jest miejsce na najmniejszy miot; poród daje tylu młodych, ilu się zmieści;
// - „ciasno” (≥ capacityRules.crowdShare miejsc) = więcej chorób i ostrzeżenie zawczasu;
// - siatka bezpieczeństwa: `enforceCapacity` (po wczytaniu zapisu i co północ) przenosi nadwyżkę do innego budynku
//   z miejscem albo do tymczasowego kojca `farm.holding` (u sąsiada) – zwierzęta nie przepadają.
import { coopLevelDef, findCoop } from './state.js';

export const isCoopPlace = (place) => Boolean(place && Array.isArray(place.nest));

function buildingCap(data, b) {
  return data.buildings[b.type]?.levels?.[b.level - 1]?.capacity ?? 0;
}

/** Pojemność miejsca: kurnik albo budynek ze zwierzętami. */
export function capacityOf(data, place) {
  return isCoopPlace(place) ? coopLevelDef(data, place).capacity : buildingCap(data, place);
}

/** Zwierzęta zajmujące miejsca w danym kurniku/budynku. */
export function occupantsOf(farm, place) {
  if (isCoopPlace(place)) return farm.animals.filter((a) => a.coopId === place.id && (a.stage === 'chick' || a.sex === 'hen'));
  return (farm.livestock ?? []).filter((a) => a.buildingId === place.id);
}

export function usedPlaces(farm, place) {
  return occupantsOf(farm, place).length;
}

/** Ile młodych przyjdzie na świat z ciąż w tym budynku (najmniejszy miot) – te miejsca są już zajęte „na zapas”. */
export function reservedPlaces(data, farm, place) {
  if (isCoopPlace(place)) return 0; // kurnik: wylęg sprawdza nurseryRoom (animals.js) i miejsce przy klucie
  let n = 0;
  for (const a of occupantsOf(farm, place)) {
    if (a.pregnantDays === null || a.pregnantDays === undefined) continue;
    n += youngPerBirth(data, a.species);
  }
  return n;
}

/** Najmniejsza liczba młodych z jednego porodu (rezerwacja miejsc i warunek krycia). */
export function youngPerBirth(data, species) {
  if (species === 'rabbit') return data.rabbits.litter[0];
  if (species === 'pig') return data.livestock.pig.litter[0];
  return 1;
}

/** Wolne miejsca (z rezerwacją na młode w drodze). */
export function freePlaces(data, farm, place) {
  return capacityOf(data, place) - usedPlaces(farm, place) - reservedPlaces(data, farm, place);
}

/** Wolne miejsca w chwili porodu/wylęgu (bez rezerwacji – rodzące się młode właśnie ją „odbierają”). */
export function roomNow(data, farm, place) {
  return Math.max(0, capacityOf(data, place) - usedPlaces(farm, place));
}

/** Zapełnienie 0..1+ (z rezerwacją). */
export function fillShare(data, farm, place) {
  const cap = capacityOf(data, place);
  return cap > 0 ? (usedPlaces(farm, place) + reservedPlaces(data, farm, place)) / cap : 0;
}

/** „Ciasno”: zapełnienie ≥ capacityRules.crowdShare – więcej chorób, ostrzeżenie dla gracza. */
export function isNearlyFull(data, farm, place) {
  return fillShare(data, farm, place) >= data.balance.capacityRules.crowdShare;
}

/** Czy można dziś kryć/zapładniać w tym budynku: rozród włączony i jest miejsce na najmniejszy miot. */
export function canBreedIn(data, farm, place, species) {
  return place.breeding !== false && freePlaces(data, farm, place) >= youngPerBirth(data, species);
}

/** Wszystkie miejsca ze zwierzętami: kurniki i budynki z gatunkiem. */
export function animalPlaces(data, farm) {
  return [...farm.coops, ...(farm.buildings ?? []).filter((b) => data.buildings[b.type]?.species)];
}

/** Gatunek miejsca: 'hen' dla kurnika, inaczej buildings.json → species. */
export function speciesOfPlace(data, place) {
  return isCoopPlace(place) ? 'hen' : data.buildings[place.type]?.species ?? null;
}

/**
 * Siatka bezpieczeństwa: nadwyżka ponad pojemność → inny budynek tego gatunku z miejscem albo tymczasowy kojec.
 * Najpierw przenosimy młode (pisklęta, króliczki, prosięta, cielęta), potem resztę; nigdy kwoki na jajach.
 * Zwraca liczbę zwierząt odesłanych do kojca (przeniesione między budynkami się nie liczą).
 */
export function enforceCapacity(state, data, farm, events = []) {
  farm.holding = farm.holding ?? [];
  let held = 0;
  const youngFirst = (a) => (a.stage === 'chick' || ['kit', 'piglet', 'calf'].includes(a.role) ? 0 : 1);
  for (const place of animalPlaces(data, farm)) {
    const cap = capacityOf(data, place);
    let over = usedPlaces(farm, place) - cap;
    if (over <= 0) continue;
    const coop = isCoopPlace(place);
    const movable = occupantsOf(farm, place)
      .filter((a) => !a.brood && a.activity !== 'roof' && !(a.trip))
      .sort((x, y) => youngFirst(x) - youngFirst(y));
    for (const a of movable) {
      if (over <= 0) break;
      // ssące prosię idzie razem z matką – zostawiamy, jeśli to możliwe (najpierw inne)
      const target = animalPlaces(data, farm).find((p) => p !== place && speciesOfPlace(data, p) === speciesOfPlace(data, place) && roomNow(data, farm, p) > 0);
      if (target) {
        if (coop) a.coopId = target.id;
        else a.buildingId = target.id;
      } else {
        if (coop) farm.animals = farm.animals.filter((x) => x !== a);
        else farm.livestock = farm.livestock.filter((x) => x !== a);
        farm.holding.push({ kind: coop ? 'hen' : 'beast', fromId: place.id, animal: a });
        held += 1;
      }
      over -= 1;
    }
  }
  if (held) events.push({ type: 'holdingPen', farmId: farm.id, count: held, total: farm.holding.length });
  return held;
}

/**
 * Ostrzeżenie „ciasno” zawczasu: raz, gdy budynek przekroczy capacityRules.crowdShare (flaga `crowdWarned`
 * zeruje się, gdy znów zrobi się luźno). Wołane co godzinę.
 */
export function crowdWarnings(data, farm, events = []) {
  for (const place of animalPlaces(data, farm)) {
    if (isCoopPlace(place)) continue; // kurnik: pełny = brak wylęgu i zakupu (osobne komunikaty), bez chorób ze ścisku
    const crowded = isNearlyFull(data, farm, place);
    if (crowded && !place.crowdWarned) {
      events.push({ type: 'placeCrowded', farmId: farm.id, placeId: place.id, species: speciesOfPlace(data, place),
        used: usedPlaces(farm, place), reserved: reservedPlaces(data, farm, place), capacity: capacityOf(data, place) });
    }
    if (crowded !== Boolean(place.crowdWarned)) place.crowdWarned = crowded;
  }
}

/** Miejsce o danym id (kurnik albo budynek). */
export function findPlace(farm, id) {
  return findCoop(farm, id) ?? (farm.buildings ?? []).find((b) => b.id === id) ?? null;
}
