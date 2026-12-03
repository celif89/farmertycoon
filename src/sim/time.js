// Czas i kalendarz. Stan trzyma tylko state.time.minute – liczbę minut od północy dnia 1.
// Dzień 1 to poniedziałek, 1. dzień wiosny, rok 1. Rok = 4 pory × daysPerSeason dni (balance.json).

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

/** Godzina z ułamkiem, np. 7.5 = 7:30. */
export function hourOf(minute, data) {
  return minuteOfDay(minute, data) / MINUTES_PER_HOUR;
}

export function formatClock(minute, data) {
  const mod = Math.floor(minuteOfDay(minute, data));
  const h = Math.floor(mod / 60);
  const m = mod % 60;
  return `${String(h).padStart(2, '0')}:${String(m).padStart(2, '0')}`;
}

/** Pełny kalendarz dla danej minuty gry. */
export function calendarOf(minute, data) {
  const t = data.balance.time;
  const day = dayOf(minute, data);
  const perSeason = t.daysPerSeason;
  const perYear = perSeason * t.seasons.length;
  const dayOfYear = (day - 1) % perYear;
  const seasonIndex = Math.floor(dayOfYear / perSeason);
  const dayInSeason = (dayOfYear % perSeason) + 1;
  const weekday = (day - 1) % 7; // 0 = poniedziałek
  const holiday = t.holidays.find((h) => h.season === seasonIndex && h.days.includes(dayInSeason)) ?? null;
  return {
    day,
    year: Math.floor((day - 1) / perYear) + 1,
    dayOfYear,
    seasonIndex,
    season: t.seasons[seasonIndex],
    dayInSeason,
    weekday,
    weekdayName: t.weekdays[weekday],
    holiday,
    hour: hourOf(minute, data),
  };
}

export function seasonOf(minute, data) {
  return calendarOf(minute, data).season;
}

/** Ile dni trwa rok gry. */
export function daysPerYear(data) {
  return data.balance.time.daysPerSeason * data.balance.time.seasons.length;
}

/** Czy kury o tej godzinie są na dworze (a nie śpią w kurniku). Zależy od pory roku. */
export function isDaytimeForHens(minute, data) {
  const h = hourOf(minute, data);
  const s = seasonOf(minute, data);
  return h >= s.henWake && h < s.henSleep;
}

/** Pierwsza minuta danego dnia. */
export function dayStartMinute(day, data) {
  return (day - 1) * minutesPerDay(data);
}
