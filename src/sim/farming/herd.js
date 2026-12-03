// Gdzie są krowy i świnie: w budynku (inside), na wybiegu (pen) albo na łące (meadow) – i jak przechodzą.
// Symulacja decyduje, dokąd zwierzę chce iść (pora dnia, pora roku, pogoda, choroba, wypas),
// i układa przejścia GĘSIEGO: przez drzwi / bramę przechodzi jedno zwierzę co passGapMin minut.
// Każde przejście ma start i koniec liczone z długości trasy (ta sama trasa, którą rysuje widok),
// więc nikt nie utyka w drzwiach, a o północy wszyscy są w środku.
// Stan zwierzęcia: a.place, a.trip = { from, to, start, end, meadow, slot } | null.
import { calendarOf, minuteOfDay } from '../time.js';
import { animalRoute, slotOf } from '../nav/animals.js';
import { routeMinutes } from '../nav/routes.js';
import { todayWeather } from './weather.js';

function isSick(state, a) {
  return a.sickUntil > state.time.minute;
}

/** Łąka, na którą idzie stado (najwięcej trawy). */
export function herdMeadow(farm) {
  let best = null;
  for (const m of farm.meadows ?? []) if (!best || m.grass > best.grass + 1e-9) best = m;
  return best && best.grass > 0.05 ? best.plotId : null;
}

/** Godziny wyjścia i powrotu (zależą od wschodu i zachodu słońca w tej porze roku). */
export function herdHours(state, data, minute = state.time.minute) {
  const M = data.livestock.movement;
  const season = calendarOf(minute, data).season;
  return { out: season.sunrise + M.outAfterSunrise, in: season.sunset - M.inBeforeSunset, season };
}

/** Dokąd zwierzę chce teraz iść. tripHours – ile godzin zajmuje droga z łąki (wcześniejszy powrót). */
export function wantedPlace(state, data, farm, a, { tripHours = 0, motherPlace = null } = {}) {
  const M = data.livestock.movement;
  if (a.role === 'piglet' && a.nurseDays > 0 && motherPlace) return motherPlace === 'meadow' ? 'pen' : motherPlace;
  if (isSick(state, a)) return 'inside';
  const h = minuteOfDay(state.time.minute, data) / 60;
  const hours = herdHours(state, data);
  const weather = todayWeather(state)?.type;
  if (M.stayInWeather.includes(weather)) return 'inside';
  const places = M.places[a.species] ?? [];
  if (!places.includes('pen')) return 'inside';
  if (M.winterSeasons.includes(hours.season.id)) return h >= M.winterPen[0] && h < M.winterPen[1] ? 'pen' : 'inside';
  if (h < hours.out || h >= hours.in) return 'inside';
  const graze = places.includes('meadow') && a.activity === 'pasture' && a.role !== 'bull' && herdMeadow(farm);
  if (graze && h < hours.in - tripHours) return 'meadow';
  return 'pen';
}

/** Czas przejścia (minuty) dla zwierzęcia między miejscami. */
export function tripMinutes(state, data, farm, a, from, to, meadow, slot) {
  const r = animalRoute(state, data, farm, a, from, to, meadow, slot);
  if (!r) return 0;
  return Math.max(1, Math.ceil(routeMinutes(r.m, data.livestock.movement.speed[a.species] ?? 1)));
}

/** Nowe zwierzę / przeniesione do innego budynku: zaczyna w środku, bez przejścia. */
export function resetPlace(a) {
  a.place = 'inside';
  a.trip = null;
}

/** Co minutę: koniec przejść i (co checkEveryMin) nowe przejścia. */
export function herdMinute(state, data, farm, events) {
  if (!farm.livestock?.length) return;
  const now = state.time.minute;
  const M = data.livestock.movement;
  // koniec przejść
  if (farm.herdNext !== undefined && now < farm.herdNext && now % M.checkEveryMin !== 0) return;
  let next = Infinity;
  for (const a of farm.livestock) {
    if (a.place === undefined) resetPlace(a);
    if (a.trip && now >= a.trip.end) {
      a.place = a.trip.to;
      a.trip = null;
    }
    if (a.trip) next = Math.min(next, a.trip.end);
  }
  if (now % M.checkEveryMin === 0) planTrips(state, data, farm, events);
  for (const a of farm.livestock) if (a.trip) next = Math.min(next, a.trip.end);
  farm.herdNext = next === Infinity ? null : next;
}

// czas drogi z łąki dla budynku – liczony raz na dzień (trasa zmienia się rzadko)
const tripCache = new Map();
function returnHours(state, data, farm, b, herd, meadow) {
  const day = Math.floor(state.time.minute / data.balance.time.minutesPerDay);
  const key = `${farm.id}|${b.id}|${b.level}|${b.x},${b.z},${b.rot}|${meadow}|${herd.length}|${day}`;
  if (tripCache.has(key)) return tripCache.get(key);
  const M = data.livestock.movement;
  let worst = 0;
  for (const a of herd) {
    if (a.species !== 'cow') continue;
    worst = Math.max(worst, tripMinutes(state, data, farm, a, 'meadow', 'inside', meadow, slotOf(farm, a)));
  }
  const hours = (worst + herd.length * M.passGapMin) / 60;
  if (tripCache.size > 2000) tripCache.clear();
  tripCache.set(key, hours);
  return hours;
}

function planTrips(state, data, farm, events) {
  const now = state.time.minute;
  const M = data.livestock.movement;
  const meadow = herdMeadow(farm);
  const byBuilding = new Map();
  for (const a of farm.livestock) {
    if (!byBuilding.has(a.buildingId)) byBuilding.set(a.buildingId, []);
    byBuilding.get(a.buildingId).push(a);
  }
  for (const [buildingId, herd] of byBuilding) {
    const b = (farm.buildings ?? []).find((x) => x.id === buildingId);
    if (!b) continue;
    // czas drogi z łąki (najdłuższa trasa w stadzie + kolejka) – stado wraca tak, by zdążyć przed zmrokiem
    const tripHours = meadow && herd.some((a) => a.species === 'cow') ? returnHours(state, data, farm, b, herd, meadow) : 0;
    const mothers = new Map(herd.map((a) => [a.id, a]));
    let free = Math.max(now, b.passFree ?? 0);
    for (const a of herd) {
      if (a.trip) continue;
      const mother = a.motherId ? mothers.get(a.motherId) : null;
      const want = wantedPlace(state, data, farm, a, { tripHours, motherPlace: mother ? (mother.trip?.to ?? mother.place) : null });
      if (want === a.place) continue;
      const slot = slotOf(farm, a);
      const target = want === 'meadow' ? meadow : a.place === 'meadow' ? a.meadow : null;
      const minutes = tripMinutes(state, data, farm, a, a.place, want, target, slot);
      a.trip = { from: a.place, to: want, start: free, end: free + minutes, meadow: target, slot };
      if (want === 'meadow') a.meadow = meadow;
      free += M.passGapMin;
    }
    b.passFree = free;
    // kto pierwszy wyszedł z budynku – zdarzenie dla widoku (otwarcie bramy, dymek)
    void events;
  }
}

/** Ile zwierząt jest teraz w środku / na wybiegu / na łące (do podpowiedzi). */
export function herdCounts(farm, buildingId) {
  const out = { inside: 0, pen: 0, meadow: 0, moving: 0 };
  for (const a of farm.livestock ?? []) {
    if (a.buildingId !== buildingId) continue;
    if (a.trip) out.moving += 1;
    else out[a.place ?? 'inside'] += 1;
  }
  return out;
}
