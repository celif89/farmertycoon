class_name Herd
extends RefCounted
## Gdzie są krowy i świnie – odpowiednik src/sim/farming/herd.js.
## W budynku (inside), na wybiegu (pen) albo na łące (meadow) – i jak przechodzą.
## Symulacja decyduje, dokąd zwierzę chce iść (pora dnia, pora roku, pogoda, choroba, wypas),
## i układa przejścia GĘSIEGO: przez drzwi / bramę przechodzi jedno zwierzę co passGapMin minut.
## Każde przejście ma start i koniec liczone z długości trasy (ta sama trasa, którą rysuje widok),
## więc nikt nie utyka w drzwiach, a o północy wszyscy są w środku.
## Stan zwierzęcia: a.place, a.trip = { from, to, start, end, meadow, slot } | null.

# czas drogi z łąki dla budynku – liczony raz na dzień (trasa zmienia się rzadko)
static var _trip_cache := {}


static func _is_sick(state: Dictionary, a) -> bool:
	var s: Variant = a.get("sickUntil")
	return s != null and s > state.time.minute


## Łąka, na którą idzie stado (najwięcej trawy).
static func herd_meadow(farm) -> Variant:
	var best: Variant = null
	var meadows: Variant = farm.get("meadows")
	for m in (meadows if meadows != null else []):
		if best == null or m.grass > best.grass + 1e-9:
			best = m
	return best.plotId if best != null and best.grass > 0.05 else null


## Godziny wyjścia i powrotu (zależą od wschodu i zachodu słońca w tej porze roku).
static func herd_hours(state: Dictionary, data: Dictionary, minute = null) -> Dictionary:
	if minute == null:
		minute = state.time.minute
	var M: Dictionary = data.livestock.movement
	var season: Dictionary = GameTime.calendar_of(minute, data).season
	return {"out": season.sunrise + M.outAfterSunrise, "in": season.sunset - M.inBeforeSunset, "season": season}


## Dokąd zwierzę chce teraz iść. tripHours – ile godzin zajmuje droga z łąki (wcześniejszy powrót).
static func wanted_place(state: Dictionary, data: Dictionary, farm, a, opts: Dictionary = {}) -> String:
	var trip_hours: float = J.nz(opts.get("tripHours"), 0.0)
	var mother_place: Variant = opts.get("motherPlace")
	var M: Dictionary = data.livestock.movement
	var nurse: Variant = a.get("nurseDays")
	if a.role == "piglet" and nurse != null and nurse > 0.0 and J.truthy(mother_place):
		return "pen" if mother_place == "meadow" else mother_place
	if _is_sick(state, a):
		return "inside"
	var h: float = GameTime.minute_of_day(state.time.minute, data) / 60.0
	var hours := herd_hours(state, data)
	var tw: Variant = Weather.today_weather(state)
	var weather: Variant = tw.get("type") if tw != null else null
	if J.includes(M.stayInWeather, weather):
		return "inside"
	var places: Array = J.nz(M.places.get(a.species), [])
	if not J.includes(places, "pen"):
		return "inside"
	if J.includes(M.winterSeasons, hours.season.id):
		return "pen" if h >= M.winterPen[0] and h < M.winterPen[1] else "inside"
	if h < hours.out or h >= hours["in"]:
		return "inside"
	var graze: bool = J.includes(places, "meadow") and J.eq(a.get("activity"), "pasture") and a.role != "bull" and J.truthy(herd_meadow(farm))
	if graze and h < hours["in"] - trip_hours:
		return "meadow"
	return "pen"


## Czas przejścia (minuty) dla zwierzęcia między miejscami.
static func trip_minutes(state: Dictionary, data: Dictionary, farm, a, from, to, meadow, slot) -> float:
	var r: Variant = NavAnimals.animal_route(state, data, farm, a, from, to, meadow, slot)
	if not J.truthy(r):
		return 0.0
	return maxf(1.0, ceilf(NavRoutes.route_minutes(r.m, J.nz(data.livestock.movement.speed.get(a.species), 1.0))))


## Nowe zwierzę / przeniesione do innego budynku: zaczyna w środku, bez przejścia.
static func reset_place(a) -> void:
	a.place = "inside"
	a.trip = null


## Co minutę: koniec przejść i (co checkEveryMin) nowe przejścia.
static func herd_minute(state: Dictionary, data: Dictionary, farm, events) -> void:
	if farm.get("livestock") == null or farm.livestock.size() == 0:
		return
	var now: float = state.time.minute
	var M: Dictionary = data.livestock.movement
	# koniec przejść
	var herd_next: Variant = farm.get("herdNext")
	if herd_next != null and now < herd_next and fmod(now, M.checkEveryMin) != 0.0:
		return
	var next := INF
	for a in farm.livestock:
		if not a.has("place"):
			reset_place(a)
		if J.truthy(a.get("trip")) and now >= a.trip.end:
			a.place = a.trip.to
			a.trip = null
		if J.truthy(a.get("trip")):
			next = minf(next, a.trip.end)
	if fmod(now, M.checkEveryMin) == 0.0:
		_plan_trips(state, data, farm, events)
	for a in farm.livestock:
		if J.truthy(a.get("trip")):
			next = minf(next, a.trip.end)
	farm.herdNext = null if next == INF else next


static func _return_hours(state: Dictionary, data: Dictionary, farm, b, herd: Array, meadow) -> float:
	var day := floorf(state.time.minute / data.balance.time.minutesPerDay)
	var key := "%s|%s|%s|%s,%s,%s|%s|%s|%s" % [J.str(farm.id), J.str(b.id), J.str(b.level), J.str(b.x), J.str(b.z), J.str(b.rot), J.str(meadow), J.str(float(herd.size())), J.str(day)]
	if _trip_cache.has(key):
		return _trip_cache[key]
	var M: Dictionary = data.livestock.movement
	var worst := 0.0
	for a in herd:
		if a.species != "cow":
			continue
		worst = maxf(worst, trip_minutes(state, data, farm, a, "meadow", "inside", meadow, NavAnimals.slot_of(farm, a)))
	var hours: float = (worst + float(herd.size()) * M.passGapMin) / 60.0
	if _trip_cache.size() > 2000:
		_trip_cache.clear()
	_trip_cache[key] = hours
	return hours


static func _plan_trips(state: Dictionary, data: Dictionary, farm, events) -> void:
	var now: float = state.time.minute
	var M: Dictionary = data.livestock.movement
	var meadow: Variant = herd_meadow(farm)
	# Map w JS: kolejność wstawiania (bez sortowania kluczy-liczb) – dlatego .keys(), a nie J.keys
	var by_building := {}
	for a in farm.livestock:
		var bid: Variant = a.get("buildingId")
		if not by_building.has(bid):
			by_building[bid] = []
		by_building[bid].append(a)
	var buildings: Variant = farm.get("buildings")
	for building_id in by_building.keys():
		var herd: Array = by_building[building_id]
		var b: Variant = null
		for x in (buildings if buildings != null else []):
			if J.eq(x.id, building_id):
				b = x
				break
		if b == null:
			continue
		# czas drogi z łąki (najdłuższa trasa w stadzie + kolejka) – stado wraca tak, by zdążyć przed zmrokiem
		var trip_hours := 0.0
		if J.truthy(meadow):
			var has_cow := false
			for a in herd:
				if a.species == "cow":
					has_cow = true
					break
			if has_cow:
				trip_hours = _return_hours(state, data, farm, b, herd, meadow)
		var mothers := {}
		for a in herd:
			mothers[a.id] = a
		var free_at: float = maxf(now, J.nz(b.get("passFree"), 0.0))
		for a in herd:
			if J.truthy(a.get("trip")):
				continue
			var mother: Variant = mothers.get(a.motherId) if J.truthy(a.get("motherId")) else null
			var mother_place: Variant = null
			if mother != null:
				var mt: Variant = mother.get("trip")
				var to: Variant = mt.get("to") if J.truthy(mt) else null
				mother_place = to if to != null else mother.get("place")
			var want := wanted_place(state, data, farm, a, {"tripHours": trip_hours, "motherPlace": mother_place})
			if J.eq(want, a.get("place")):
				continue
			var slot: Variant = NavAnimals.slot_of(farm, a)
			var target: Variant = null
			if want == "meadow":
				target = meadow
			elif J.eq(a.get("place"), "meadow"):
				target = a.get("meadow")
			var minutes := trip_minutes(state, data, farm, a, a.get("place"), want, target, slot)
			a.trip = {"from": a.get("place"), "to": want, "start": free_at, "end": free_at + minutes, "meadow": target, "slot": slot}
			if want == "meadow":
				a.meadow = meadow
			free_at += M.passGapMin
		b.passFree = free_at
		# kto pierwszy wyszedł z budynku – zdarzenie dla widoku (otwarcie bramy, dymek)


## Ile zwierząt jest teraz w środku / na wybiegu / na łące (do podpowiedzi).
static func herd_counts(farm, building_id) -> Dictionary:
	var out := {"inside": 0.0, "pen": 0.0, "meadow": 0.0, "moving": 0.0}
	var livestock: Variant = farm.get("livestock")
	for a in (livestock if livestock != null else []):
		if not J.eq(a.get("buildingId"), building_id):
			continue
		if J.truthy(a.get("trip")):
			out.moving += 1.0
		else:
			var p: Variant = J.nz(a.get("place"), "inside")
			out[p] = out.get(p, NAN) + 1.0
	return out
