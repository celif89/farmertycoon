class_name GameTime
extends RefCounted
## Czas i kalendarz – odpowiednik src/sim/time.js.
## Stan trzyma tylko state.time.minute – liczbę minut od północy dnia 1.
## Dzień 1 to poniedziałek, 1. dzień wiosny, rok 1. Rok = 4 pory × daysPerSeason dni (balance.json).

const MINUTES_PER_HOUR := 60.0


static func minutes_per_day(data: Dictionary) -> float:
	return data.balance.time.minutesPerDay


## Numer dnia (od 1).
static func day_of(minute: float, data: Dictionary) -> float:
	return floorf(minute / minutes_per_day(data)) + 1.0


## Minuta w obrębie doby (0..1439).
static func minute_of_day(minute: float, data: Dictionary) -> float:
	var m := minutes_per_day(data)
	return fmod(fmod(minute, m) + m, m)


## Godzina z ułamkiem, np. 7.5 = 7:30.
static func hour_of(minute: float, data: Dictionary) -> float:
	return minute_of_day(minute, data) / MINUTES_PER_HOUR


static func format_clock(minute: float, data: Dictionary) -> String:
	var mod := floorf(minute_of_day(minute, data))
	var h := floorf(mod / 60.0)
	var m := fmod(mod, 60.0)
	return "%s:%s" % [J.pad_start(J.str(h), 2, "0"), J.pad_start(J.str(m), 2, "0")]


## Pełny kalendarz dla danej minuty gry.
static func calendar_of(minute: float, data: Dictionary) -> Dictionary:
	var t: Dictionary = data.balance.time
	var day := day_of(minute, data)
	var per_season: float = t.daysPerSeason
	var per_year: float = per_season * t.seasons.size()
	var day_of_year := fmod(day - 1.0, per_year)
	var season_index := floorf(day_of_year / per_season)
	var day_in_season := fmod(day_of_year, per_season) + 1.0
	var weekday := fmod(day - 1.0, 7.0) # 0 = poniedziałek
	var holiday: Variant = null
	for h in t.holidays:
		if h.season == season_index and J.includes(h.days, day_in_season):
			holiday = h
			break
	return {
		"day": day,
		"year": floorf((day - 1.0) / per_year) + 1.0,
		"dayOfYear": day_of_year,
		"seasonIndex": season_index,
		"season": t.seasons[int(season_index)],
		"dayInSeason": day_in_season,
		"weekday": weekday,
		"weekdayName": t.weekdays[int(weekday)],
		"holiday": holiday,
		"hour": hour_of(minute, data),
	}


static func season_of(minute: float, data: Dictionary) -> Dictionary:
	return calendar_of(minute, data).season


## Ile dni trwa rok gry.
static func days_per_year(data: Dictionary) -> float:
	return data.balance.time.daysPerSeason * data.balance.time.seasons.size()


## Czy kury o tej godzinie są na dworze (a nie śpią w kurniku). Zależy od pory roku.
static func is_daytime_for_hens(minute: float, data: Dictionary) -> bool:
	var h := hour_of(minute, data)
	var s := season_of(minute, data)
	return h >= s.henWake and h < s.henSleep


## Pierwsza minuta danego dnia.
static func day_start_minute(day: float, data: Dictionary) -> float:
	return (day - 1.0) * minutes_per_day(data)
