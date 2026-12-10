class_name Weather
extends RefCounted
## Pogoda: słońce, chmury, deszcz, burza (czasem z gradem), susza, przymrozek, śnieg.
## Losujemy ją z wyprzedzeniem (state.weather.ahead), żeby była prawdziwa prognoza na 3 dni.
## Prognoza, którą widzi gospodarstwo, jest „zaszumiona” – trafność zależy od umiejętności
## (param 'forecastAccuracy'). Szum liczymy funkcją skrótu z ziarna – nie zużywa generatora losowego,
## więc oglądanie prognozy nie zmienia przebiegu gry.
## Odpowiednik src/sim/farming/weather.js.


## JS: createWeatherState()
static func create_weather_state() -> Dictionary:
	return {"today": null, "ahead": [], "droughtLeft": 0.0, "history": []}


static func _season_of_day(data: Dictionary, day: float) -> Dictionary:
	return GameTime.calendar_of(GameTime.day_start_minute(day, data), data)


static func _weighted(state: Dictionary, weights: Dictionary) -> String:
	var entries := J.entries(weights)
	var total := 0.0
	for e in entries:
		total = total + e[1]
	var r := SimRng.random(state) * total
	for e in entries:
		r -= e[1]
		if r <= 0.0:
			return e[0]
	return entries[0][0]


## Losuje pogodę na dany dzień (na podstawie dnia poprzedniego).
static func _roll_day(state: Dictionary, data: Dictionary, day: float, prev: Variant) -> Dictionary:
	var W: Dictionary = data.weather
	var cal := _season_of_day(data, day)
	var sid: String = cal.season.id
	var type: String
	# susza trwa kilka dni z rzędu
	if state.weather.droughtLeft > 0.0:
		state.weather.droughtLeft -= 1.0
		type = "drought"
	elif J.includes(W.drought.seasons, sid) and SimRng.random(state) < W.drought.startChance * Worldgen.year_factor(data, state.get("world"), "drought"):
		state.weather.droughtLeft = SimRng.random_int(state, W.drought.days[0], W.drought.days[1]) - 1.0
		type = "drought"
	elif J.includes(W.frost.seasons, sid) and cal.dayInSeason <= W.frost.maxDayInSeason and SimRng.random(state) < W.frost.chance * Worldgen.year_factor(data, state.get("world"), "frost"):
		type = "frost"
	else:
		# charakter roku (świat z kodu wsi) przesuwa wagi pogody
		var weights: Dictionary
		if J.truthy(state.get("world")):
			weights = {}
			for e in J.entries(W.seasons[sid].weights):
				weights[e[0]] = e[1] * Worldgen.year_weather_factor(data, state.world, e[0])
		else:
			weights = W.seasons[sid].weights
		if J.truthy(prev) and weights.has(prev.type) and SimRng.random(state) < W.repeat:
			type = prev.type
		else:
			type = _weighted(state, weights)
	var hail: bool = type == "storm" and SimRng.random(state) < W.hailChance
	return {"day": day, "type": type, "hail": hail, "season": sid}


## Uzupełnia pogodę na dziś i na kolejne dni prognozy.
static func ensure_weather(state: Dictionary, data: Dictionary) -> Variant:
	var w: Dictionary = state.weather
	var today := GameTime.day_of(state.time.minute, data)
	while w.ahead.size() > 0 and w.ahead[0].day < today:
		w.ahead.pop_front()
	if not J.truthy(w.get("today")) or not J.eq(w.today.get("day"), today):
		var first: Variant = J.at(w.ahead, 0)
		if first != null and J.eq(first.day, today):
			w["today"] = w.ahead.pop_front()
		else:
			w["today"] = _roll_day(state, data, today, w.get("today"))
	var last: Variant = J.nz(J.at(w.ahead, -1), w.today)
	while w.ahead.size() < data.weather.forecast.days:
		last = _roll_day(state, data, last.day + 1.0, last)
		w.ahead.append(last)
	return w.today


## O północy: zapisujemy wczorajszą pogodę do historii i przechodzimy do nowego dnia.
static func weather_midnight(state: Dictionary, data: Dictionary, events) -> Variant:
	var w: Dictionary = state.weather
	if J.truthy(w.get("today")):
		w.history.append({"day": w.today.get("day"), "type": w.today.get("type"), "hail": w.today.get("hail")})
		while w.history.size() > 14:
			w.history.pop_front()
	var today: Dictionary = ensure_weather(state, data)
	events.append({"type": "weatherChanged", "day": today.day, "weather": today.type, "hail": today.hail})
	return today


## Dzisiejsza pogoda (tylko odczyt – nie losuje, żeby widok nie wpływał na grę).
static func today_weather(state: Dictionary) -> Dictionary:
	var w: Variant = state.get("weather")
	var t: Variant = w.get("today") if w != null else null
	return t if t != null else {"day": 0.0, "type": "cloudy", "hail": false, "season": "spring"}


## JS: weatherDef(data, type)
static func weather_def(data: Dictionary, type) -> Variant:
	return data.weather.types.get(type)


# prosta funkcja skrótu (0..1) – deterministyczna, bez stanu
# (JS liczy na 32 bitach ze znakiem; tu na 32 bitach bez znaku – XOR, imul i >>> dają te same bity)
static func _hash01(nums: Array) -> float:
	var h := 2166136261
	for n in nums:
		h = (h ^ J.to_uint32(J.num(n))) & 0xFFFFFFFF
		h = J.imul(h, 16777619)
		h = h ^ (h >> 13)
	return float(h % 100000) / 100000.0


## Trafność prognozy dla gospodarstwa na k dni naprzód (k = 1..3).
static func forecast_accuracy(data: Dictionary, farm, k) -> float:
	var F: Dictionary = data.weather.forecast
	return maxf(0.2, minf(0.98, Params.param(data, farm, "forecastAccuracy", F.accuracy) - F.dropPerDay * (k - 1.0)))


## Prognoza widziana przez gospodarstwo: [{ day, type, hail?, sure }].
## Gdy prognoza „nie trafi”, pokazuje inny typ pogody typowy dla tej pory roku.
static func forecast_for(state: Dictionary, data: Dictionary, farm) -> Array:
	var idx := float(J.index_of(state.farms, farm) + 1)
	var out: Array = []
	var w: Variant = state.get("weather")
	var ahead: Array = J.nz(w.get("ahead") if w != null else null, [])
	for i in ahead.size():
		var d: Dictionary = ahead[i]
		var acc := forecast_accuracy(data, farm, float(i + 1))
		var ok := _hash01([state.seed, d.day, idx, 7.0]) < acc
		if ok:
			out.append({"day": d.day, "type": d.type, "hail": d.hail, "accuracy": acc})
			continue
		var options: Array = J.keys(data.weather.seasons[d.season].weights).filter(func(t): return not J.eq(t, d.type))
		var type: Variant = J.nz(J.at(options, int(floorf(_hash01([state.seed, d.day, idx, 11.0]) * float(options.size())))), d.type)
		out.append({"day": d.day, "type": type, "hail": false, "accuracy": acc})
	return out


## JS: isRainy(data, type)
static func is_rainy(data: Dictionary, type) -> bool:
	var t: Variant = data.weather.types.get(type)
	return t != null and J.truthy(t.get("rainy"))
