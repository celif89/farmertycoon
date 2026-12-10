class_name Apiary
extends RefCounted
## Pasieka (etap 5) – odpowiednik src/sim/branches/apiary.js.
## Pasieka (etap 5): ule i pawilon na siatce, rodziny pszczele w farm.hives[].
## Rodzina: siła (strength), matka (rasa, wiek), zapasy na zimę (stores), nastrój (mood), miód w nadstawkach
## (honey: { rodzaj: kg }). Rodzaj miodu zależy od tego, co kwitnie w okolicy: uprawy (rzepak, gryka, truskawki),
## drzewa (lipa, akacja, sad), cechy działki (kwietna łąka, skraj lasu → spadź) i wsi (state.world.forage).
## Rytm roku: wiosną rozwój i rójki, latem miodobranie, jesienią dokarmianie, zimą straty.
## Liczby: src/data/bees.json, rasy matek: breeds.json → queens.


static func _r3(v: float) -> float:
	return J.round(v * 1000.0) / 1000.0


static func _clamp(v: float, a: float, b: float) -> float:
	return maxf(a, minf(b, v))


static func queen_def(data: Dictionary, breed) -> Dictionary:
	return J.nz(data.breeds.queens.get(breed), data.breeds.queens.carnica)


static func honey_item(data: Dictionary, type) -> Variant:
	var t: Variant = data.bees.honeyTypes.get(type)
	return t.get("item") if t != null else null


## JS: export const HONEY_ITEMS = (data) => …
static func honey_items(data: Dictionary) -> Array:
	var out: Array = []
	for t in J.values(data.bees.honeyTypes):
		out.append(t.get("item"))
	return out


## Ile rodzin może mieć gospodarstwo (szczeble: Ul → Pasieka → Pawilon).
static func max_colonies(data: Dictionary, farm) -> float:
	var n := 0.0
	for e in J.entries(data.bees.maxColonies):
		if J.truthy(Progression.is_unlocked(data, farm, e[0])):
			n = maxf(n, e[1])
	return n


## Miejsca na rodziny w budynkach: ul = 1, pawilon = 8.
static func hive_slots(data: Dictionary, farm) -> Array:
	var out: Array = []
	for b in J.nz(farm.get("buildings"), []):
		var def: Variant = data.buildings.get(b.type)
		var n: float = J.nz(def.get("colonies") if def != null else null, 0.0)
		var i := 0.0
		while i < n:
			out.append({"buildingId": b.id, "slot": i})
			i += 1.0
	return out


static func free_hive_slot(data: Dictionary, farm) -> Variant:
	var used := {}
	for h in J.nz(farm.get("hives"), []):
		used[J.str(h.get("buildingId")) + ":" + J.str(h.get("slot"))] = true
	for s in hive_slots(data, farm):
		if not used.has(J.str(s.buildingId) + ":" + J.str(s.slot)):
			return s
	return null


static func find_hive(farm, id) -> Variant:
	for h in J.nz(farm.get("hives"), []):
		if J.eq(h.get("id"), id):
			return h
	return null


## Nowa rodzina w wolnym ulu.
static func create_colony(state: Dictionary, data: Dictionary, farm, slot, opts: Dictionary = {}) -> Dictionary:
	var strength: Variant = opts.get("strength", data.bees.colony.startStrength)
	var queen: Variant = opts.get("queen", "carnica")
	var stores: Variant = opts.get("stores", 6.0)
	var origin: Variant = opts.get("origin", "bought")
	var h := {
		"id": SimState.next_id(state, "hive"), "buildingId": slot.buildingId, "slot": slot.slot,
		"strength": _r3(J.num(strength)), "stores": stores, "mood": 0.8, "honey": {}, "honeyTotal": 0.0,
		"queen": {"breed": queen, "ageDays": 0.0}, "sickUntil": 0.0, "entranceReduced": false, "swarmAt": null, "origin": origin,
		"bornDay": GameTime.day_of(state.time.minute, data),
	}
	if farm.get("hives") == null:
		farm["hives"] = []
	farm.hives.append(h)
	record_queen_in_book(state, data, farm, queen)
	return h


static func record_queen_in_book(state: Dictionary, data: Dictionary, farm, breed) -> bool:
	if farm.get("book") == null:
		farm["book"] = {}
	var key := "queen:" + J.str(breed)
	var is_new := not J.truthy(farm.book.get(key))
	if farm.book.get(key) == null:
		farm.book[key] = {"firstDay": GameTime.day_of(state.time.minute, data), "count": 0.0}
	farm.book[key].count += 1.0
	return is_new


## Miód gotowy do miodobrania (kg).
static func hive_honey(h) -> float:
	var s := 0.0
	for v in J.values(J.nz(h.get("honey"), {})):
		s += v
	return s


## Dominujący rodzaj miodu w ulu (≥ dominantShare), inaczej wielokwiatowy.
static func dominant_honey(data: Dictionary, h) -> Variant:
	var total := hive_honey(h)
	if total <= 0.0:
		return null
	var best := "multiflower"
	var best_kg := 0.0
	for e in J.entries(h.honey):
		if e[1] > best_kg:
			best = e[0]
			best_kg = e[1]
	return best if best_kg / total >= data.bees.dominantShare else "multiflower"


## Pożytek w okolicy gospodarstwa w danej porze roku: { rodzaj: siła }. Suma ograniczona do forage.max.
## Źródła: dzikie kwiaty, kwitnące zagony i grządki, drzewa w sadzie, cechy działki (farm.features), wieś (state.world.forage).
## Wartość pożytku: liczba albo [siła, od dnia, do dnia] (okno kwitnienia w porze roku).
static func bloom_value(v, day_in_season) -> float:
	if not (v is Array):
		return J.nz(v, 0.0)
	return v[0] if day_in_season == null or (day_in_season >= v[1] and day_in_season <= v[2]) else 0.0


static func _add(out: Dictionary, type, v) -> void:
	if v > 0.0:
		out[type] = J.nz(out.get(type), 0.0) + v


static func forage_sources(state: Dictionary, data: Dictionary, farm, season = null, day_in_season = null) -> Dictionary:
	if season == null:
		season = GameTime.calendar_of(state.time.minute, data).season.id
	if day_in_season == null:
		day_in_season = GameTime.calendar_of(state.time.minute - 1.0, data).dayInSeason
	var F: Dictionary = data.bees.forage
	var out := {"multiflower": J.nz(F.wild.get(season), 0.0)}
	for bed in J.nz(farm.get("beds"), []):
		var t: Variant = Fields.bed_blooming(data, bed)
		if J.truthy(t):
			_add(out, t, F.perBed * maxf(0.15, Fields.bed_area_factor(data, bed)) * (2.0 if J.truthy(bed.get("garden")) else 1.0))
	for tree in J.nz(farm.get("trees"), []):
		var kind_def: Variant = data.orchard.kinds.get(tree.kind)
		var mature: float = J.nz(kind_def.get("matureDays") if kind_def != null else null, 0.0)
		if not J.eq(F.treeBloom.get(tree.kind), season) or tree.age < mature * 0.6:
			continue
		_add(out, F.treeHoney.get(tree.kind), J.nz(F.perTree.get(tree.kind), 0.0))
	for f in J.nz(farm.get("features"), []):
		for e in J.entries(J.nz(F.features.get(f.type), {})):
			_add(out, e[0], bloom_value(e[1].get(season), day_in_season))
	var world: Variant = state.get("world")
	var wf: Variant = world.get("forage") if world != null else null
	for e in J.entries(J.nz(wf, {})):
		_add(out, e[0], bloom_value(e[1].get(season), day_in_season))
	var total := 0.0
	for v in J.values(out):
		total += v
	if total > F.max:
		for k in J.keys(out):
			out[k] = _r3((out[k] * F.max) / total)
	return out


## Siła zapylania w gospodarstwie (0..1) – mnożnik plonu sadu, truskawek, rzepaku, gryki.
static func pollination_of(data: Dictionary, farm) -> float:
	var s := 0.0
	for h in J.nz(farm.get("hives"), []):
		s += h.strength
	return _r3(_clamp(s / 1.5, 0.0, 1.0))


static func _pavilion(data: Dictionary, b) -> float:
	var def: Variant = data.buildings.get(b.type) if b != null else null
	var levels: Variant = def.get("levels") if def != null else null
	var l0: Variant = J.at(levels, 0) if levels != null else null
	return J.nz(l0.get("winterLoss") if l0 != null else null, 1.0)


# ---------- doba ----------
static func apiary_midnight(state: Dictionary, data: Dictionary, farm, events, yesterday = null) -> void:
	var hives0: Variant = farm.get("hives")
	if hives0 == null or hives0.size() == 0:
		farm["pollination"] = 0.0
		return
	var B: Dictionary = data.bees
	var C: Dictionary = B.colony
	var prev: Dictionary = GameTime.calendar_of(state.time.minute - 1.0, data)
	var season: String = prev.season.id
	var now: float = state.time.minute
	var weather: Variant = yesterday.get("type") if yesterday != null else null
	if weather == null:
		var tw: Variant = Weather.today_weather(state)
		weather = tw.get("type") if tw != null else null
	var fly: float = C.rainFly if J.includes(["rain", "storm", "snow"], weather) else 1.0
	var sources: Dictionary = forage_sources(state, data, farm, season)
	var total_forage := 0.0
	for v in J.values(sources):
		total_forage += v
	var need: float = maxf(B.forage.minNeed, B.forage.perColonyNeed * float(farm.hives.size()))
	var share: float = minf(1.0, total_forage / need)
	# poidło: w ciepłe pory pszczoły piją; puste = mniej miodu i nerwowe rodziny
	var Wt: Variant = B.get("water")
	var dry := false
	if J.truthy(Wt) and J.includes(Wt.seasons, season):
		farm["beeWater"] = maxf(0.0, _r3(J.nz(farm.get("beeWater"), 1.0) - Params.param(data, farm, "waterUse", Wt.perDay)))
		dry = farm.beeWater <= 0.0
		if dry:
			events.append({"type": "beeWaterEmpty", "farmId": farm.id})
	for h in farm.hives.duplicate():
		var q: Dictionary = queen_def(data, h.queen.breed)
		if dry:
			h["mood"] = _clamp(_r3(J.nz(h.get("mood"), 0.8) - Wt.dryMood), 0.0, 1.0)
		h.queen.ageDays += 1.0
		var old: float = B.queen.weakFactor if h.queen.ageDays > B.queen.weakAfterDays else 1.0
		# rozwój albo słabnięcie rodziny
		var g: float = J.nz(C.growth.get(season), 0.0)
		if g > 0.0:
			g *= old * (0.5 + 0.5 * share) * (0.3 if h.sickUntil > now else 1.0)
		h.strength = _clamp(_r3(h.strength + g), 0.0, 1.0)
		# zbiór nektaru → miód w nadstawkach (część idzie na zapasy, gdy są małe)
		if total_forage > 0.0:
			var kg: float = C.honeyPerDay * h.strength * share * fly * q.honey * old * J.nz(h.get("mood"), 1.0) * (Wt.dryHoney if dry else 1.0) * Params.param(data, farm, "honeyYield", 1.0)
			if kg > 0.0 and total_forage > 0.0:
				var to_stores: float = minf(kg * 0.3, maxf(0.0, C.maxStores - h.stores))
				h.stores = _r3(h.stores + to_stores)
				var left: float = kg - to_stores
				# pszczoły wolą masowe kwitnienie (rzepak, akacja, lipa…) – dzikie kwiaty liczą się słabiej w składzie miodu
				var w_sum := 0.0
				for t in J.keys(sources):
					w_sum += _honey_weight(B, sources, t)
				for t in J.keys(sources):
					h.honey[t] = _r3(J.nz(h.honey.get(t), 0.0) + (left * _honey_weight(B, sources, t)) / w_sum)
		# jedzenie zapasów
		h.stores = _r3(h.stores - J.nz(C.eatPerDay.get(season), 0.0) * (0.3 + h.strength))
		if h.stores < 0.0:
			h.stores = 0.0
			h.strength = _r3(h.strength * (1.0 - B.winter.starveLoss * 0.5))
			if not J.truthy(h.get("hungryWarned")):
				events.append({"type": "beesHungry", "farmId": farm.id, "hiveId": h.id})
			h["hungryWarned"] = true
		else:
			h["hungryWarned"] = false
		# zima: straty (pawilon i rasa matki zmniejszają)
		if season == "winter":
			var hb: Variant = J.find(farm.buildings, func(b): return J.eq(b.id, h.buildingId))
			var loss: float = Params.param(data, farm, "beeWinterLoss", B.winter.lossBase / 10.0) * _pavilion(data, hb) / q.winter
			h.strength = _r3(h.strength * (1.0 - loss))
		h["mood"] = _clamp(_r3(J.nz(h.get("mood"), 0.8) + C.moodRecover), 0.0, 1.0)
		# pyłek
		if J.includes(B.pollen.seasons, season) and h.strength > 0.6:
			h["pollen"] = _r3(J.nz(h.get("pollen"), 0.0) + B.pollen.perDayStrong * h.strength * fly)
		# choroba
		if h.sickUntil > now:
			h.strength = _r3(h.strength * (1.0 - B.threats.diseaseLoss))
		elif SimRng.random(state) < B.threats.diseaseChance * (1.5 if h.strength > 0.8 else 1.0):
			h.sickUntil = now + 30.0 * data.balance.time.minutesPerDay # do leczenia
			events.append({"type": "beesSick", "farmId": farm.id, "hiveId": h.id})
		# myszy zimą w ulu bez zwężonego wylotka
		if J.includes(B.threats.miceSeasons, season) and not J.truthy(h.get("entranceReduced")) and SimRng.random(state) < B.threats.miceChance:
			h.stores = _r3(maxf(0.0, h.stores - B.threats.miceStores))
			events.append({"type": "beesMice", "farmId": farm.id, "hiveId": h.id})
		# rójka: silna rodzina wiosną/latem
		if J.includes(B.swarm.seasons, season) and h.strength >= B.swarm.minStrength and not J.truthy(h.get("swarmAt")):
			var calm := 1.0
			if J.nz(h.get("calmUntil"), 0.0) > now:
				var insp: Variant = B.get("inspect")
				calm = J.nz(insp.get("swarmFactor") if insp != null else null, 1.0) # świeży przegląd ula
			var auto: Variant = farm.get("auto")
			var chance: float = Params.param(data, farm, "swarmChance", B.swarm.chance) * q.swarm * calm * Automation.auto_factor(data, auto.get("apiary") if auto != null else null, "swarmFactor")
			if SimRng.random(state) < chance:
				start_swarm(state, data, farm, h, events)
		# rodzina wymarła
		if h.strength < B.winter.deadBelow:
			farm.hives = farm.hives.filter(func(x): return not is_same(x, h))
			Stats.record_stat(state, data, farm, "coloniesLost")
			SimState.count_loss(farm, "winter" if season == "winter" else "weak")
			events.append({"type": "colonyDied", "farmId": farm.id, "hiveId": h.id, "reason": "winter" if season == "winter" else "weak"})
	# pierwsza wiosna po zimie z żywymi rodzinami = przezimowana pasieka
	if prev.season.id == "winter" and GameTime.calendar_of(state.time.minute, data).season.id == "spring" and farm.hives.size() > 0:
		farm.stats["wintersSurvived"] = J.nz(farm.stats.get("wintersSurvived"), 0.0) + 1.0
		events.append({"type": "beesWintered", "farmId": farm.id, "hives": float(farm.hives.size())})
	farm["pollination"] = pollination_of(data, farm)


## Waga rodzaju miodu w składzie: dzikie kwiaty (multiflower) × wildPreference.
static func _honey_weight(B: Dictionary, sources: Dictionary, type) -> float:
	return sources[type] * (J.nz(B.forage.get("wildPreference"), 1.0) if J.eq(type, "multiflower") else 1.0)


## Rójka: połowa pszczół wylatuje z ulu i siada na drzewie – można ją złapać przez kilka godzin.
static func start_swarm(state: Dictionary, data: Dictionary, farm, h, events) -> void:
	var S: Dictionary = data.bees.swarm
	var hour: float = 9.0 + floorf(SimRng.random(state) * 5.0)
	var day: float = floorf(state.time.minute / data.balance.time.minutesPerDay)
	var at: float = day * data.balance.time.minutesPerDay + hour * 60.0
	h["swarmAt"] = at
	farm["swarm"] = {"hiveId": h.id, "at": at, "until": at + S.catchHours * 60.0, "strength": _r3(h.strength * S.leave), "queen": h.queen.breed}
	h.strength = _r3(h.strength * (1.0 - S.leave))
	h["queen"] = {"breed": h.queen.breed, "ageDays": 0.0} # w ulu zostaje młoda matka
	Stats.record_stat(state, data, farm, "swarms")
	events.append({"type": "swarm", "farmId": farm.id, "hiveId": h.id, "until": farm.swarm.until})


## Panel testowy F9: rójka od razu – najsilniejsza rodzina wypuszcza rój, który siada na drzewie teraz
## (do złapania przez catchHours godzin). Zwraca zdarzenia (pusta lista, gdy nie ma uli albo rój już siedzi).
static func debug_swarm(state: Dictionary, data: Dictionary, farm) -> Array:
	var hives: Array = J.nz(farm.get("hives"), [])
	if hives.size() == 0 or J.truthy(farm.get("swarm")):
		return []
	var h: Dictionary = hives[0]
	for i in range(1, hives.size()):
		if hives[i].strength > h.strength:
			h = hives[i]
	h.strength = maxf(h.strength, data.bees.swarm.minStrength)
	var events: Array = []
	start_swarm(state, data, farm, h, events)
	var now: float = state.time.minute
	h["swarmAt"] = now
	farm.swarm.at = now
	farm.swarm.until = now + data.bees.swarm.catchHours * 60.0
	events[events.size() - 1]["until"] = farm.swarm.until
	return events


## Co minutę: rój ucieka, gdy nikt go nie złapał.
static func apiary_minute(state: Dictionary, data: Dictionary, farm, events) -> void:
	var s: Variant = farm.get("swarm")
	if not J.truthy(s):
		return
	if state.time.minute >= s.until:
		farm["swarm"] = null
		for h in J.nz(farm.get("hives"), []):
			h["swarmAt"] = null
		events.append({"type": "swarmLost", "farmId": farm.id})


## Miodobranie z jednego ula: { jars: { item: n }, wax, kg } albo { error }.
static func harvest_hive(state: Dictionary, data: Dictionary, farm, h, opts: Dictionary) -> Dictionary:
	var extractor: Variant = opts.get("extractor")
	var H: Dictionary = data.bees.harvest
	var season: String = GameTime.calendar_of(state.time.minute, data).season.id
	if not J.includes(H.seasons, season):
		return {"error": "notHoneySeason"}
	var total := hive_honey(h)
	if total < H.minKg:
		return {"error": "noHoney"}
	var factor: float = H.extractorFactor if J.truthy(extractor) else H.handFactor
	var type: Variant = dominant_honey(data, h)
	var kg: float = maxf(0.0, total - H.leaveKg) * factor
	var jars_wanted: float = J.round(kg / H.jarKg) # ostatni słoik może być niepełny
	var jars: float = minf(jars_wanted, floorf(J.nz(farm.inventory.get("jar"), 0.0)))
	if jars <= 0.0:
		return {"error": "noJars" if jars_wanted > 0.0 else "noHoney"}
	var item: Variant = honey_item(data, type)
	farm.inventory["jar"] = J.round((farm.inventory.jar - jars) * 100.0) / 100.0
	farm.inventory[item] = J.nz(farm.inventory.get(item), 0.0) + jars
	var wax := _r3(kg * H.waxPerKg)
	farm.inventory["wax"] = _r3(J.nz(farm.inventory.get("wax"), 0.0) + wax)
	# pyłek zebrany przez silną rodzinę wiosną i latem – przy miodobraniu trafia do magazynu
	var pollen := _r3(J.nz(h.get("pollen"), 0.0))
	if pollen > 0.0:
		farm.inventory["pollen"] = _r3(J.nz(farm.inventory.get("pollen"), 0.0) + pollen)
		h["pollen"] = 0.0
	# co nie poszło do słoików, zostaje w ulu (proporcjonalnie)
	var keep: float = maxf(0.0, total - (jars * H.jarKg) / factor)
	for t in J.keys(h.honey):
		h.honey[t] = _r3((h.honey[t] / total) * keep)
	h["honeyTotal"] = _r3(J.nz(h.get("honeyTotal"), 0.0) + jars * H.jarKg)
	var upgrades: Variant = farm.get("upgrades")
	var smoker := upgrades != null and J.truthy(upgrades.get("smoker"))
	h["mood"] = _clamp(_r3(J.nz(h.get("mood"), 0.8) - (0.15 if smoker else 0.3) / queen_def(data, h.queen.breed).temper), 0.0, 1.0)
	if farm.get("honeyTypes") == null:
		farm["honeyTypes"] = {}
	var is_new := not J.truthy(farm.honeyTypes.get(type))
	farm.honeyTypes[type] = J.nz(farm.honeyTypes.get(type), 0.0) + jars
	farm.stats["honeyJars"] = J.nz(farm.stats.get("honeyJars"), 0.0) + jars
	Stats.record_stat(state, data, farm, "honeyJars", jars)
	Stats.record_best(state, data, farm, "bestHive", h.honeyTotal, "ul " + J.str(h.id))
	# rekord: najwięcej słoików w jednej porze roku
	var cal: Dictionary = GameTime.calendar_of(state.time.minute, data)
	var key := J.str(cal.year) + ":" + J.str(cal.season.id)
	if not J.eq(farm.stats.get("honeySeasonKey"), key):
		farm.stats["honeySeasonKey"] = key
		farm.stats["honeySeasonJars"] = 0.0
	farm.stats.honeySeasonJars += jars
	Stats.record_best(state, data, farm, "honeySeason", farm.stats.honeySeasonJars, J.str(J.nz(cal.season.get("name"), cal.season.id)) + ", rok " + J.str(cal.year))
	return {"jars": jars, "item": item, "type": type, "wax": wax, "isNew": is_new, "pollen": pollen}
