class_name Rabbits
extends RefCounted
## Króliki (etap 5) – odpowiednik src/sim/branches/rabbits.js.
## Króliki (etap 5): klatki → zagroda z wybiegiem → króliczarnia (budynek 'hutch', species: rabbit).
## Króliki żyją w farm.livestock (species 'rabbit', role: doe | buck | kit), więc karmienie, woda, sprzątanie,
## pomocnicy i karty zwierząt działają jak w oborze. Tu: doba królików – jedzenie, ścisk i choroby,
## szybkie rozmnażanie, dorastanie; zakup i sprzedaż (sklep, hodowca, skup, targ).
## Liczby: src/data/rabbits.json, rasy: src/data/breeds.json → rabbits.


static func _r3(v: float) -> float:
	return J.round(v * 1000.0) / 1000.0


static func _clamp(v: float, a: float, b: float) -> float:
	return maxf(a, minf(b, v))


static func rabbit_breed(data: Dictionary, breed) -> Variant:
	return data.breeds.rabbits.get(breed)


static func _rarity_rank(data: Dictionary, breed) -> float:
	var rb: Variant = rabbit_breed(data, breed)
	var rarity: Variant = rb.get("rarity") if rb != null else null
	for r in data.breeds.rarities:
		if J.eq(r.get("id"), rarity):
			return J.nz(r.get("rank"), 0.0)
	return 0.0


static func is_rabbit_hutch(data: Dictionary, b) -> bool:
	var def: Variant = data.buildings.get(b.type)
	return def != null and J.eq(def.get("species"), "rabbit")


static func rabbits_in(farm, building_id) -> Array:
	var out: Array = []
	for a in J.nz(farm.get("livestock"), []):
		if a.species == "rabbit" and J.eq(a.get("buildingId"), building_id):
			out.append(a)
	return out


static func all_rabbits(farm) -> Array:
	var out: Array = []
	for a in J.nz(farm.get("livestock"), []):
		if a.species == "rabbit":
			out.append(a)
	return out


## Dzienne zapotrzebowanie klatki w jednostkach paszy.
static func rabbit_daily_need(data: Dictionary, farm, b) -> float:
	var R: Dictionary = data.rabbits
	var s := 0.0
	for a in rabbits_in(farm, b.id):
		s += Params.param(data, farm, "livestockFeed", R.feedPerDay * (R.kitFeedFactor if a.role == "kit" else 1.0))
	return s


static func _rabbit_name(state: Dictionary, data: Dictionary, farm, sex) -> Variant:
	var list: Array = data.rabbits.names["buck" if J.eq(sex, "m") else "doe"]
	var used := {}
	for a in J.nz(farm.get("livestock"), []):
		used[a.get("name")] = true
	var free: Array = []
	for n in list:
		if not used.has(n):
			free.append(n)
	if free.size() > 0:
		return SimRng.pick(state, free)
	return J.str(SimRng.pick(state, list)) + " " + J.str(state.nextId)


## Nowy królik w klatce. role: doe | buck | kit.
static func create_rabbit(state: Dictionary, data: Dictionary, farm, building_id, opts: Dictionary) -> Dictionary:
	var R: Dictionary = data.rabbits
	var breed: Variant = opts.get("breed")
	var role: Variant = opts.get("role", "doe")
	var sex: Variant = opts.get("sex")
	var age_days: Variant = opts.get("ageDays")
	var origin: Variant = opts.get("origin", "shop")
	var mother_id: Variant = opts.get("motherId")
	var s: Variant = sex
	if s == null:
		if J.eq(role, "buck"):
			s = "m"
		elif J.eq(role, "doe"):
			s = "f"
		else:
			s = "f" if SimRng.random(state) < 0.5 else "m"
	var id: Variant = SimState.next_id(state, "rabbit")
	var age: Variant = age_days
	if age == null:
		age = 0.0 if J.eq(role, "kit") else R.adultDays + 2.0
	var name: Variant = "Króliczek" if J.eq(role, "kit") else _rabbit_name(state, data, farm, s)
	var a := {
		"id": id,
		"species": "rabbit", "role": role, "sex": s, "breed": breed, "buildingId": building_id, "origin": origin, "motherId": mother_id,
		"ageDays": age,
		"name": name,
		"pregnantDays": null, "sireBreed": null, "restDays": 0.0,
		"sickUntil": 0.0, "hungry": 0.0, "fedQ": 1.0, "activity": "barn", "place": "inside", "trip": null,
		"milked": {"am": false, "pm": false}, "yieldToday": 0.0, "nurseDays": 0.0, "weight": null, "lactation": 0.0,
	}
	farm.livestock.append(a)
	if not J.eq(role, "kit"):
		record_rabbit_in_book(state, data, farm, breed)
		Records.register_beast(state, data, farm, a) # karty tylko dla kupionych/dorosłych – młodych bywa dużo
	return a


## Księga zwierząt: pierwszy królik danej rasy. Zwraca true, gdy rasa jest nowa.
static func record_rabbit_in_book(state: Dictionary, data: Dictionary, farm, breed) -> bool:
	if farm.get("book") == null:
		farm["book"] = {}
	var key := J.str(breed)
	var is_new := not J.truthy(farm.book.get(key))
	if farm.book.get(key) == null:
		farm.book[key] = {"firstDay": GameTime.day_of(state.time.minute, data), "count": 0.0}
	farm.book[key].count += 1.0
	return is_new


static func remove_rabbit(state: Dictionary, data: Dictionary, farm, a, reason, price = 0.0) -> void:
	SimState.count_loss(farm, reason)
	farm.livestock = farm.livestock.filter(func(x): return not is_same(x, a))
	Records.beast_gone(state, data, farm, a, reason, price)


## Rasa młodego: po matce albo ojcu, czasem „awans” rzadkości (rabbits.json → inheritanceUpgrade).
static func _inherit_rabbit_breed(state: Dictionary, data: Dictionary, farm, mother_breed, sire_breed) -> Variant:
	var breed: Variant = mother_breed
	if J.truthy(sire_breed) and SimRng.random(state) < 0.5:
		breed = sire_breed
	var rank := _rarity_rank(data, breed)
	var chance: Variant = Params.param(data, farm, "rabbitRareChance", J.nz(J.at(data.rabbits.inheritanceUpgrade, int(rank)), 0.0))
	if J.truthy(chance) and SimRng.random(state) < chance:
		var next_rank: Variant = null
		for r in data.breeds.rarities:
			if J.eq(r.get("rank"), rank + 1.0):
				next_rank = r.get("id")
				break
		var options: Array = []
		for e in J.entries(data.breeds.rabbits):
			if J.eq(e[1].get("rarity"), next_rank):
				options.append(e[0])
		if options.size() > 0:
			breed = SimRng.pick(state, options)
	return breed


## Czy w klatce jest „ciasno” (≥ capacityRules.crowdShare miejsc, licząc młode w drodze) – więcej chorób.
static func is_crowded(data: Dictionary, farm, b) -> bool:
	return J.truthy(Capacity.is_nearly_full(data, farm, b))


## Wartość królika (żywego, u hodowcy).
static func rabbit_value(data: Dictionary, a) -> float:
	var br: Dictionary = rabbit_breed(data, a.breed)
	return J.round(br.value * (0.4 if a.role == "kit" else 1.0) * 100.0) / 100.0


## Waga królika (kg) – dorastanie liniowe do wagi rasy.
static func rabbit_kg(data: Dictionary, a) -> float:
	var br: Dictionary = rabbit_breed(data, a.breed)
	return _r3(br.kg * _clamp(0.15 + (0.85 * a.ageDays) / data.rabbits.adultDays, 0.15, 1.0))


## Cena sprzedaży: town – skup mięsa (waga), breeder – hodowca (rasowe), market – żywy na targu.
static func rabbit_sale_price(state: Dictionary, data: Dictionary, farm, a, place) -> float:
	var S: Dictionary = data.rabbits.shop
	var k: float = Params.param(data, farm, "rabbitPrice", 1.0)
	if J.eq(place, "town"):
		return J.round(rabbit_kg(data, a) * S.meatPerKg * k * 100.0) / 100.0
	if J.eq(place, "breeder"):
		return J.round(rabbit_value(data, a) * S.breederSellFactor * k * 100.0) / 100.0 if _rarity_rank(data, a.breed) >= 1.0 else 0.0
	if J.eq(place, "market"):
		return J.round(rabbit_value(data, a) * S.marketLiveFactor * k * 100.0) / 100.0
	return 0.0


# ---------- doba ----------
static func rabbits_midnight(state: Dictionary, data: Dictionary, farm, events) -> void:
	var hutches: Array = []
	for b in J.nz(farm.get("buildings"), []):
		if is_rabbit_hutch(data, b):
			hutches.append(b)
	if hutches.size() == 0:
		return
	Stats.record_best(state, data, farm, "rabbitFamily", float(all_rabbits(farm).size()), "wszystkie króliki naraz")
	var R: Dictionary = data.rabbits
	var now: float = state.time.minute
	var MPD: float = data.balance.time.minutesPerDay
	var prev: Dictionary = GameTime.calendar_of(now - 1.0, data)
	for b in hutches:
		var lvl: Dictionary = data.buildings[b.type].levels[int(b.level) - 1]
		var herd: Array = rabbits_in(farm, b.id)
		var count := float(herd.size())
		var crowded := is_crowded(data, farm, b)
		if J.truthy(b.get("breedPaused")) and J.truthy(Capacity.can_breed_in(data, farm, b, "rabbit")):
			b["breedPaused"] = false # znów jest miejsce
		b.water = _clamp(_r3(b.water - Params.param(data, farm, "waterUse", R.waterUsePerDay * count)), 0.0, 1.0)
		b.dirt = _clamp(_r3(b.dirt + R.dirtPerDay * count * (4.0 / maxf(4.0, lvl.capacity)) * (R.crowdDirt if crowded else 1.0) * Automation.auto_factor(data, b.get("auto"), "dirtFactor")), 0.0, 1.0)
		b["manure"] = _r3(J.nz(b.get("manure"), 0.0) + R.manurePerDay * count)
		# wybieg w zagrodzie: część jedzenia to trawa
		var graze: float = R.runGraze if J.truthy(lvl.get("run")) and J.includes(R.runGrazeSeasons, prev.season.id) else 0.0
		var need: float = rabbit_daily_need(data, farm, b) * (1.0 - graze)
		var eaten: float = minf(need, b.trough)
		b.trough = _r3(b.trough - eaten)
		var fed_share: float = graze + (1.0 - graze) * (eaten / need if need > 0.0 else 1.0)
		var quality: float = graze + (1.0 - graze) * J.nz(b.get("troughQ"), 1.0)
		var dirty: bool = b.dirt >= data.balance.coopCare.dirtyThreshold
		var no_water: bool = b.water <= 0.0
		var sick_now := 0.0
		for a in herd:
			if a.sickUntil > now:
				sick_now += 1.0
		for a in herd.duplicate():
			a.ageDays += 1.0
			a.hungry = J.nz(a.get("hungry"), 0.0) + 1.0 if fed_share < 0.6 or no_water else 0.0
			a.fedQ = _r3(quality * (0.4 + 0.6 * fed_share))
			# za długo głodny albo bardzo stary – odchodzi
			if a.hungry >= R.hungryLossDays or a.ageDays > R.maxAgeDays:
				remove_rabbit(state, data, farm, a, "hunger" if J.truthy(a.hungry) else "age")
				events.append({"type": "rabbitDied", "farmId": farm.id, "animalId": a.id, "name": a.name, "reason": "hunger" if J.truthy(a.hungry) else "age"})
				continue
			# choroba: brud, ścisk, głód, zarażenie od chorych
			if a.sickUntil <= now:
				if a.sickUntil > 0.0 and a.sickUntil > now - MPD and SimRng.random(state) < R.sickDeathChance:
					remove_rabbit(state, data, farm, a, "disease")
					events.append({"type": "rabbitDied", "farmId": farm.id, "animalId": a.id, "name": a.name, "reason": "disease"})
					continue
				var chance: float = R.sickChance * (R.sickDirtyFactor if dirty else 1.0) * (R.crowdSick if crowded else 1.0) * (2.0 if J.truthy(a.hungry) else 1.0)
				chance += sick_now * R.sickSpread / maxf(1.0, count)
				var rb: Variant = rabbit_breed(data, a.breed)
				var health: Variant = rb.get("health") if rb != null else null
				chance = Params.param(data, farm, "rabbitDisease", chance) / J.nz(health, 1.0)
				if SimRng.random(state) < chance:
					a.sickUntil = now + R.sickDays * MPD
					events.append({"type": "beastSick", "farmId": farm.id, "animalId": a.id, "name": a.name, "species": "rabbit"})
			# dorastanie
			if a.role == "kit" and a.ageDays >= R.adultDays:
				a.role = "buck" if J.eq(a.sex, "m") else "doe"
				a.name = _rabbit_name(state, data, farm, a.sex)
				record_rabbit_in_book(state, data, farm, a.breed)
			if a.restDays > 0.0:
				a.restDays -= 1.0
			# ciąża i poród
			if a.get("pregnantDays") != null:
				a.pregnantDays -= 1.0
				if a.pregnantDays <= 0.0:
					_give_birth(state, data, farm, b, a, events)
		# krycie: samiec w tej samej klatce, rozród włączony (samiec nie oddzielony) i miejsce na cały najmniejszy miot
		var buck: Variant = null
		for a in herd:
			if a.role == "buck" and a.sickUntil <= now and J.includes(farm.livestock, a):
				buck = a
				break
		if buck != null and not no_water and not J.eq(b.get("breeding"), false):
			for a in herd:
				if a.role != "doe" or a.get("pregnantDays") != null or a.restDays > 0.0 or a.sickUntil > now or not J.includes(farm.livestock, a):
					continue
				if not J.truthy(Capacity.can_breed_in(data, farm, b, "rabbit")):
					# stres z ciasnoty: samica nie zachodzi w ciążę – gracz dostaje znać („Zagroda pełna – rozród wstrzymany”)
					Livestock.breeding_paused(farm, b, events)
					break
				if SimRng.random(state) < R.mateChance * fed_share:
					a.pregnantDays = R.pregnancyDays
					a.sireBreed = buck.breed


static func _give_birth(state: Dictionary, data: Dictionary, farm, b, mother, events) -> void:
	var R: Dictionary = data.rabbits
	mother.pregnantDays = null
	mother.restDays = R.restDays
	var mb: Variant = rabbit_breed(data, mother.breed)
	var base: float = SimRng.random_int(state, R.litter[0], R.litter[1]) + J.nz(mb.get("litter") if mb != null else null, 0.0)
	var wanted: float = maxf(1.0, J.round(Params.param(data, farm, "rabbitLitter", base)))
	# twardy limit: młodych tyle, ile wolnych miejsc (krycie zarezerwowało miejsca na najmniejszy miot)
	var n: float = minf(wanted, Capacity.room_now(data, farm, b))
	if n < wanted:
		events.append({"type": "youngNoRoom", "farmId": farm.id, "motherId": mother.id, "motherName": mother.name, "species": "rabbit", "lost": wanted - n, "buildingId": b.id})
	if not J.truthy(n):
		return
	var ids: Array = []
	var rare: Variant = null
	var i := 0.0
	while i < n:
		var breed: Variant = _inherit_rabbit_breed(state, data, farm, mother.breed, mother.sireBreed)
		var kit: Dictionary = create_rabbit(state, data, farm, b.id, {"breed": breed, "role": "kit", "ageDays": 0.0, "origin": "born", "motherId": mother.id})
		ids.append(kit.id)
		if _rarity_rank(data, breed) > _rarity_rank(data, mother.breed):
			rare = breed
		i += 1.0
	farm.stats["kitsBorn"] = J.nz(farm.stats.get("kitsBorn"), 0.0) + n
	Stats.record_stat(state, data, farm, "kits", n)
	Stats.record_best(state, data, farm, "biggestLitter", n, mother.name)
	Progression.add_xp(data, farm, "kitsBorn", 1.0, events)
	Progression.mark_first(data, farm, "kits", events)
	var is_new := false
	if J.truthy(rare):
		var book: Variant = farm.get("book")
		is_new = not J.truthy(book.get(J.str(rare)) if book != null else null)
		record_rabbit_in_book(state, data, farm, rare)
	events.append({"type": "kitsBorn", "farmId": farm.id, "motherId": mother.id, "motherName": mother.name, "count": n, "ids": ids, "buildingId": b.id, "rare": rare, "isNew": is_new})


## Panel testowy F9: dorosła samica w klatce rodzi młode od razu. Zwraca zdarzenia (pusta lista – brak samicy).
static func debug_kits(state: Dictionary, data: Dictionary, farm) -> Array:
	var hutches: Array = []
	for b in J.nz(farm.get("buildings"), []):
		if is_rabbit_hutch(data, b):
			hutches.append(b)
	for b in hutches:
		var doe: Variant = J.find(rabbits_in(farm, b.id), func(a): return a.role == "doe")
		if doe == null or Capacity.room_now(data, farm, b) < 1.0:
			continue
		var events: Array = []
		if not J.truthy(doe.get("sireBreed")):
			var buck: Variant = J.find(rabbits_in(farm, b.id), func(a): return a.role == "buck")
			doe.sireBreed = J.nz(buck.get("breed") if buck != null else null, doe.breed)
		_give_birth(state, data, farm, b, doe, events)
		return events
	return []


## Klatka z wolnym miejscem (licząc młode w drodze) albo null.
static func hutch_for(data: Dictionary, farm) -> Variant:
	for b in J.nz(farm.get("buildings"), []):
		if is_rabbit_hutch(data, b) and Capacity.free_places(data, farm, b) > 0.0:
			return b
	return null
