// Czas gry. Stan trzyma tylko jedną liczbę: state.time.minute –
// liczbę minut od północy pierwszego dnia. Reszta jest wyliczana.

export const MINUTES_PER_HOUR = 60;

export function minutesPerDay(data) {
  return data.balance.time.minutesPerDay;
}

/** Numer dnia (od 1). */
export function dayOf(minute, data) {
  return Math.floor(minute / minutesPerDay(data)) + 1;
}

/** Minuta w obrębie doby (0..1439). */
export function minuteOfDay(minute, data) {
  const m = minutesPerDay(data);
  return ((minute % m) + m) % m;
}

/** Godzina jako liczba z ułamkiem, np. 7.5 = 7:30. */
export function hourOf(minute, data) {
  return minuteOfDay(minute, data) / MINUTES_PER_HOUR;
}

/** Tekst „07:30”. */
export function formatClock(minute, data) {
  const mod = Math.floor(minuteOfDay(minute, data));
  const h = Math.floor(mod / 60);
  const m = mod % 60;
  return `${String(h).padStart(2, '0')}:${String(m).padStart(2, '0')}`;
}

/** Czy kury o tej godzinie są na dworze (a nie śpią w kurniku). */
export function isDaytimeForHens(minute, data) {
  const h = hourOf(minute, data);
  const { wakeHour, sleepHour } = data.balance.hens;
  return h >= wakeHour && h < sleepHour;
}
