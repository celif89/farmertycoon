class_name Livestock
extends RefCounted
## Obora i chlewik – odpowiednik src/sim/farming/livestock.js.
## Krowy (pastwisko, siano, kiszonka, woda, czystość, dojenie 2× dziennie, cielęta)
## i świnie (tucz zależny od jakości paszy, maciora i prosięta). Sprzątanie daje obornik na pole.
## Zwierzęta gospodarskie są w farm.livestock (kury zostają w farm.animals – inne zasady).


static func _r3(v: float) -> float:
	return J.round(v * 1000.0) / 1000.0


static func _clamp(v: float, a: float, b: float) -> float:
	return maxf(a, minf(b, v))


static func _arr(v: Variant) -> Array:
	return v if v != null else []


## Prosię jeszcze ssie (nie je z koryta, nie liczy się do obsady).
static func _nursing(a) -> bool:
	var n: Variant = a.get("nurseDays")
	return a.role == "piglet" and n != null and n > 0.0


static func beast_breed(data: Dictionary, breed) -> Variant:
	# etap 5: króliki mają rasy w breeds.json → rabbits (ten sam kształt: name, rarity, health, value)
	var b: Variant = data.livestock.breeds.get(breed) if breed != null else null
	if b != null:
		return b
	var rabbits: Variant = data.breeds.get("rabbits")
	if rabbits == null or breed == null:
		return null
	return rabbits.get(breed)


static func rarity_rank_of(data: Dictionary, breed) -> float:
	var bb: Variant = beast_breed(data, breed)
	var rarity: Variant = bb.get("rarity") if bb != null else null
	for x in data.breeds.rarities:
		if J.eq(x.id, rarity):
			return J.nz(x.get("rank"), 0.0)
	return 0.0


static func building_def(data: Dictionary, b) -> Variant:
	return data.buildings[b.type].levels[int(b.level) - 1]


static func find_building(farm, id) -> Variant:
	if farm == null or farm.get("buildings") == null:
		return null
	for b in farm.buildings:
		if J.eq(b.id, id):
			return b
	return null


static func find_beast(farm, id) -> Variant:
	if farm == null or farm.get("livestock") == null:
		return null
	for a in farm.livestock:
		if J.eq(a.id, id):
			return a
	return null


static func beasts_in(farm, building_id) -> Array:
	return _arr(farm.get("livestock")).filter(func(a): return J.eq(a.get("buildingId"), building_id))


## Zajęte miejsca: wszystkie zwierzęta w budynku, także młode (etap 5.1 – pojemność to twardy limit, capacity.js).
static func occupancy(farm, building_id) -> float:
	return float(beasts_in(farm, building_id).size())


## Jest wolne miejsce – licząc też młode w drodze (ciąże rezerwują miejsca).
static func has_room(data: Dictionary, farm, b) -> bool:
	return Capacity.free_places(data, farm, b) > 0.0


## Gatunek zwierząt budynku (buildings.json → species): obora – cow, chlewik i zagroda świnki – pig, klatki – rabbit.
static func species_of(data: Dictionary, type) -> Variant:
	var def: Variant = data.buildings.get(type) if type != null else null
	return def.get("species") if def != null else null


## Pasze gatunku: krowy i świnie – livestock.json, króliki – rabbits.json.
static func feeds_of(data: Dictionary, species) -> Variant:
	return data.rabbits.feeds if J.eq(species, "rabbit") else data.livestock[species].feeds


static func shed_for(data: Dictionary, farm, species) -> Variant:
	for b in _arr(farm.get("buildings")):
		if J.eq(species_of(data, b.type), species) and has_room(data, farm, b):
			return b
	return null


static func is_lactating(a) -> bool:
	return a.species == "cow" and a.role == "cow" and a.lactation > 0.0


static func is_beast_sick(state: Dictionary, a) -> bool:
	var s: Variant = a.get("sickUntil")
	return s != null and s > state.time.minute


static func _beast_name(state: Dictionary, data: Dictionary, farm, kind: String) -> String:
	var list: Array = data.livestock.names[kind]
	var used := {}
	for a in _arr(farm.get("livestock")):
		used[a.get("name")] = true
	var free_names: Array = list.filter(func(n): return not used.has(n))
	if free_names.size() > 0:
		return SimRng.pick(state, free_names)
	return "%s %s" % [SimRng.pick(state, list), J.str(state.nextId)]


## Nowe zwierzę gospodarskie.
## role: cow | bull | calf (krowy), sow | fattener | piglet (świnie)
static func create_beast(state: Dictionary, data: Dictionary, farm, building_id, opts: Dictionary) -> Dictionary:
	var species: Variant = opts.get("species")
	var role: Variant = opts.get("role")
	var breed: Variant = opts.get("breed")
	var age_days: Variant = J.nz(opts.get("ageDays"), 0.0)
	var weight: Variant = opts.get("weight")
	var origin: Variant = J.nz(opts.get("origin"), "town")
	var mother_id: Variant = opts.get("motherId")
	var L: Dictionary = data.livestock
	var s: Variant = opts.get("sex")
	if s == null:
		if role == "bull":
			s = "m"
		elif role == "sow" or role == "cow":
			s = "f"
		else:
			s = "f" if SimRng.random(state) < 0.5 else "m"
	var name_kind := ("bull" if s == "m" and role == "bull" else "cow") if species == "cow" else "pig"
	# kolejność jak w literale obiektu JS: id, imię (losowanie), potem laktacja (losowanie)
	var id: Variant = SimState.next_id(state, "cow" if species == "cow" else "pig")
	var name: Variant
	if role == "piglet":
		name = "Prosiaczek"
	elif role == "calf":
		name = "Cielaczek"
	else:
		name = _beast_name(state, data, farm, name_kind)
	var w: Variant = null
	if species == "pig":
		w = weight if weight != null else L.pig.pigletWeight
	var lactation := 0.0
	if species == "cow" and role == "cow":
		lactation = 0.6 + SimRng.random(state) * 0.4
	var a := {
		"id": id,
		"species": species, "role": role, "sex": s, "breed": breed, "ageDays": age_days, "buildingId": building_id, "origin": origin, "motherId": mother_id,
		"name": name,
		"weight": w,
		"lactation": lactation,
		"pregnantDays": null, "sireBreed": null,
		"milked": {"am": false, "pm": false}, "yieldToday": 0.0,
		"nurseDays": L.pig.weanDays if role == "piglet" else 0.0,
		"sickUntil": 0.0, "hungry": 0.0, "activity": "barn", "fedQ": 1.0,
		"place": "inside", "trip": null, # gdzie jest (inside | pen | meadow) i przejście – farming/herd.js
	}
	farm.livestock.append(a)
	if farm.get("book") == null:
		farm.book = {}
	if role != "piglet" and role != "calf":
		record_beast_in_book(state, data, farm, breed)
	Records.register_beast(state, data, farm, a)
	return a


static func record_beast_in_book(state: Dictionary, data: Dictionary, farm, breed) -> bool:
	var day := GameTime.day_of(state.time.minute, data)
	var is_new := not J.truthy(farm.book.get(breed))
	if farm.book.get(breed) == null:
		farm.book[breed] = {"firstDay": day, "count": 0.0}
	farm.book[breed].count += 1.0
	return is_new


static func remove_beast(state: Dictionary, data: Dictionary, farm, a, reason, price = 0.0) -> void:
	SimState.count_loss(farm, reason)
	farm.livestock = farm.livestock.filter(func(x): return not is_same(x, a))
	Records.beast_gone(state, data, farm, a, reason, price)


## Rasa młodego: po matce albo ojcu (50/50), czasem „awans” rzadkości.
static func _inherit_beast_breed(state: Dictionary, data: Dictionary, mother_breed, sire_breed) -> Variant:
	var breed: Variant = mother_breed
	if J.truthy(sire_breed) and SimRng.random(state) < 0.5:
		breed = sire_breed
	var species: Variant = beast_breed(data, breed).species
	var rank := rarity_rank_of(data, breed)
	var chance: Variant = J.at(data.livestock.inheritanceUpgrade, int(rank))
	if J.truthy(chance) and SimRng.random(state) < chance:
		var next_rank: Variant = null
		for r in data.breeds.rarities:
			if J.eq(r.rank, rank + 1.0):
				next_rank = r.id
				break
		var options: Array = []
		for e in J.entries(data.livestock.breeds):
			if J.eq(e[1].get("species"), species) and J.eq(e[1].get("rarity"), next_rank):
				options.append(e[0])
		if options.size() > 0:
			breed = SimRng.pick(state, options)
	return breed


# ---------- karmienie ----------
## Wrzucenie paszy do koryta: zwraca ile JP dodano. Jakość koryta = średnia ważona.
static func add_to_trough(data: Dictionary, b, species, item, qty) -> float:
	var f: Dictionary = feeds_of(data, species)[item]
	var add: float = qty * f.value
	var total: float = b.trough + add
	b.troughQ = _r3((b.trough * J.nz(b.get("troughQ"), 1.0) + add * f.quality) / total) if total > 0.0 else 1.0
	b.trough = _r3(total)
	return add


static func trough_capacity(data: Dictionary, b) -> float:
	return J.round(building_def(data, b).troughCapacity * Automation.auto_factor(data, b.get("auto"), "capacityFactor"))


## Dzienne zapotrzebowanie budynku w JP.
static func daily_need(data: Dictionary, farm, b) -> float:
	var sp: Variant = species_of(data, b.type)
	if J.eq(sp, "rabbit"):
		return Rabbits.rabbit_daily_need(data, farm, b)
	var L: Dictionary = data.livestock[sp]
	var s := 0.0
	for a in beasts_in(farm, b.id):
		s = s + _beast_need(data, farm, a, L)
	return s


static func _beast_need(data: Dictionary, farm, a, L: Dictionary) -> float:
	if _nursing(a):
		return 0.0
	var k := 0.5 if a.role == "calf" else (0.6 if a.role == "piglet" else 1.0)
	return Params.param(data, farm, "livestockFeed", L.feedPerDay * k)


static func _is_barn(data: Dictionary, b) -> bool:
	var sp: Variant = species_of(data, b.type)
	return J.eq(sp, "cow") or J.eq(sp, "pig")


# ---------- doba ----------
static func livestock_midnight(state: Dictionary, data: Dictionary, farm, events) -> void:
	var livestock: Variant = farm.get("livestock")
	if livestock == null or livestock.size() == 0:
		var any_barn := false
		for b in _arr(farm.get("buildings")):
			if _is_barn(data, b):
				any_barn = true
				break
		if not any_barn:
			return
	var prev := GameTime.calendar_of(state.time.minute - 1.0, data)
	var now: float = state.time.minute
	var MPD: float = data.balance.time.minutesPerDay
	var L: Dictionary = data.livestock
	# wypas krów: wiosna–jesień, gdy gospodarstwo ma łąkę
	var cows: Array = farm.livestock.filter(func(a): return a.species == "cow")
	var graze_share := 0.0
	if J.includes(data.crops.meadow.grazeSeasons, prev.season.id) and cows.size() > 0:
		var units := 0.0
		for a in cows:
			units = units + (0.5 if a.role == "calf" else 1.0)
		graze_share = Fields.graze_meadows(state, data, farm, units)
	farm.grazeShare = graze_share
	for b in _arr(farm.get("buildings")):
		if not _is_barn(data, b):
			continue
		var sp: String = species_of(data, b.type)
		var C: Dictionary = L[sp]
		var herd := beasts_in(farm, b.id)
		var cap: float = building_def(data, b).capacity
		var count := 0.0
		for a in herd:
			if not _nursing(a):
				count += 1.0
		# woda i brud
		b.water = _clamp(_r3(b.water - Params.param(data, farm, "waterUse", C["waterUsePerCowDay" if sp == "cow" else "waterUsePerPigDay"] * count)), 0.0, 1.0)
		b.dirt = _clamp(_r3(b.dirt + C["dirtPerCowDay" if sp == "cow" else "dirtPerPigDay"] * count * (3.0 / maxf(3.0, cap)) * (1.5 if count > cap else 1.0) * Automation.auto_factor(data, b.get("auto"), "dirtFactor")), 0.0, 1.0)
		var manure_sum := 0.0
		for a in herd:
			manure_sum = manure_sum + (0.0 if _nursing(a) else C.manurePerDay * (0.5 if a.role == "calf" or a.role == "piglet" else 1.0))
		b.manure = _r3(J.nz(b.get("manure"), 0.0) + manure_sum)
		# jedzenie z koryta
		var share: float = graze_share if sp == "cow" else 0.0
		var need_sum := 0.0
		for a in herd:
			need_sum = need_sum + _beast_need(data, farm, a, C)
		var need: float = need_sum * (1.0 - share)
		var eaten: float = minf(need, b.trough)
		b.trough = _r3(b.trough - eaten)
		var fed_share: float = eaten / need if need > 0.0 else 1.0
		var quality: float = share * (C.pastureQuality if sp == "cow" else 1.0) + (1.0 - share) * J.nz(b.get("troughQ"), 1.0)
		var full_share: float = share + (1.0 - share) * fed_share
		var no_water: bool = b.water <= 0.0
		var dirty: bool = b.dirt >= data.balance.coopCare.dirtyThreshold
		var machines: Variant = farm.get("machines")
		var tools: Variant = machines.get("tools") if machines != null else null
		var ventilation: bool = tools != null and J.truthy(tools.get("ventilation"))
		var flies: bool = J.nz(farm.get("fliesUntil"), 0.0) > now and sp == "cow" and not ventilation
		var crowded: bool = J.truthy(Capacity.is_nearly_full(data, farm, b))
		if J.truthy(b.get("breedPaused")) and J.truthy(Capacity.can_breed_in(data, farm, b, sp)):
			b.breedPaused = false # znów jest miejsce
		for a in herd:
			a.ageDays += 1.0
			a.activity = "pasture" if sp == "cow" and share > 0.3 and a.role != "bull" else "barn"
			a.hungry = J.nz(a.get("hungry"), 0.0) + 1.0 if full_share < 0.6 else 0.0
			a.fedQ = _r3(quality * (0.4 + 0.6 * full_share))
			# choroba
			if not is_beast_sick(state, a):
				var crowd_k: float = J.nz(C.get("crowdSick"), 1.0) if crowded else 1.0
				var chance: float = Params.param(data, farm, "livestockDisease", C.sickChance * (C.sickDirtyFactor if dirty else 1.0) * (2.0 if J.truthy(a.hungry) else 1.0) * crowd_k) / beast_breed(data, a.breed).health
				if SimRng.random(state) < chance:
					a.sickUntil = now + C.sickDays * MPD
					events.append({"type": "beastSick", "farmId": farm.id, "animalId": a.id, "name": a.name, "species": sp})
			if sp == "cow":
				_cow_day(state, data, farm, b, a, {"fullShare": full_share, "noWater": no_water, "dirty": dirty, "flies": flies}, events)
			else:
				_pig_day(state, data, farm, b, a, {"fullShare": full_share, "noWater": no_water, "dirty": dirty}, events)
		# byk kryje krowy w swojej oborze – tylko gdy rozród włączony (byk nie oddzielony) i jest miejsce na cielę
		if sp == "cow":
			var bull: Variant = null
			for a in herd:
				if a.role == "bull":
					bull = a
					break
			if bull != null:
				for a in herd:
					# JS: a.pregnantDays !== null (brak pola też się liczy jako „nie null”)
					if a.role != "cow" or not (a.has("pregnantDays") and a.pregnantDays == null):
						continue
					if not J.truthy(Capacity.can_breed_in(data, farm, b, "cow")):
						breeding_paused(farm, b, events)
						break
					if SimRng.random(state) < L.cow.bullDailyChance:
						a.pregnantDays = L.cow.pregnancyDays
						a.sireBreed = bull.breed


static func _cow_day(state: Dictionary, data: Dictionary, farm, b, a, f: Dictionary, events) -> void:
	var L: Dictionary = data.livestock.cow
	var breed: Variant = beast_breed(data, a.breed)
	if a.role == "calf" and a.ageDays >= L.calfAdultDays:
		a.role = "bull" if a.sex == "m" else "cow"
		a.lactation = 0.0
		a.name = _beast_name(state, data, farm, "bull" if a.role == "bull" else "cow")
		record_beast_in_book(state, data, farm, a.breed)
		events.append({"type": "calfGrown", "farmId": farm.id, "animalId": a.id, "name": a.name, "role": a.role})
	if a.role == "cow":
		# niewydojone wczoraj = mniej mleka
		var missed := 0.0
		for mk in ["am", "pm"]:
			if not J.truthy(a.milked.get(mk)):
				missed += 1.0
		if a.lactation > 0.0:
			a.lactation = _r3(maxf(L.minLactation, a.lactation - L.lactationDecline - missed * L.missedMilkingDrop))
		a.milked = {"am": false, "pm": false}
		if a.get("pregnantDays") != null:
			a.pregnantDays -= 1.0
			if a.pregnantDays <= 0.0:
				a.pregnantDays = null
				a.lactation = 1.0
				# twardy limit: cielę rodzi się tylko na wolne miejsce (rezerwacja z krycia zwykle je zapewnia)
				if Capacity.room_now(data, farm, b) < 1.0:
					events.append({"type": "youngNoRoom", "farmId": farm.id, "motherId": a.id, "motherName": a.name, "species": "cow", "lost": 1.0, "buildingId": b.id})
					return
				var calf_breed: Variant = _inherit_beast_breed(state, data, a.breed, a.get("sireBreed"))
				var calf := create_beast(state, data, farm, b.id, {"species": "cow", "role": "calf", "breed": calf_breed, "origin": "born", "motherId": a.id})
				farm.stats.calvesBorn = J.nz(farm.stats.get("calvesBorn"), 0.0) + 1.0
				Stats.record_stat(state, data, farm, "calves")
				Progression.add_xp(data, farm, "calfBorn", 1.0, events)
				Progression.mark_first(data, farm, "calf", events)
				var is_new := record_beast_in_book(state, data, farm, calf_breed)
				events.append({"type": "calfBorn", "farmId": farm.id, "animalId": calf.id, "motherId": a.id, "motherName": a.name, "breed": calf_breed, "rare": rarity_rank_of(data, calf_breed) >= 2.0, "isNew": is_new})
		var k: float = a.lactation * breed.milk * a.fedQ
		if f.fullShare < 0.6:
			k *= L.hungryMilkFactor
		if f.noWater:
			k *= L.noWaterMilkFactor
		if f.dirty:
			k *= L.dirtyMilkFactor
		if f.flies:
			k *= data.events.defs.flies.params.milkFactor
		if is_beast_sick(state, a):
			k *= L.sickMilkFactor
		a.yieldToday = J.round(Params.param(data, farm, "milkYield", L.milkPerDay * k) * 10.0) / 10.0
	else:
		a.yieldToday = 0.0


static func _pig_day(state: Dictionary, data: Dictionary, farm, b, a, f: Dictionary, events) -> void:
	var L: Dictionary = data.livestock.pig
	var breed: Variant = beast_breed(data, a.breed)
	if _nursing(a):
		a.nurseDays -= 1.0
		a.weight = _r3(a.weight + (L.weanWeight - L.newbornWeight) / L.weanDays)
		if a.nurseDays <= 0.0:
			a.role = "fattener"
			a.name = _beast_name(state, data, farm, "pig")
			events.append({"type": "pigletsWeaned", "farmId": farm.id, "animalId": a.id})
		return
	if a.role == "fattener" or a.role == "piglet":
		var gain: float = L.gainPerDay * breed.gain * a.fedQ
		if f.noWater:
			gain *= L.noWaterGainFactor
		if f.dirty:
			gain *= L.dirtyGainFactor
		if is_beast_sick(state, a):
			gain *= L.sickGainFactor
		if f.fullShare < 0.6:
			gain = -L.hungryLossPerDay
		gain = Params.param(data, farm, "pigGain", gain) if gain > 0.0 else gain
		# powyżej wagi docelowej tuczniki rosną wolniej
		if a.weight > L.targetWeight:
			gain *= 0.5
		a.weight = _r3(maxf(10.0, a.weight + gain))
		a.gainToday = _r3(gain)
	if a.role == "sow" and a.get("pregnantDays") != null:
		a.pregnantDays -= 1.0
		if a.pregnantDays <= 0.0:
			a.pregnantDays = null
			var born: float = J.round(Params.param(data, farm, "litterSize", SimRng.random_int(state, L.litter[0], L.litter[1])))
			# twardy limit: prosiąt tyle, ile wolnych miejsc w chlewiku
			var n: float = minf(born, Capacity.room_now(data, farm, b))
			if n < born:
				events.append({"type": "youngNoRoom", "farmId": farm.id, "motherId": a.id, "motherName": a.name, "species": "pig", "lost": born - n, "buildingId": b.id})
			var ids: Array = []
			var i := 0.0
			while i < n:
				var breed_id: Variant = _inherit_beast_breed(state, data, a.breed, a.get("sireBreed"))
				var p := create_beast(state, data, farm, b.id, {"species": "pig", "role": "piglet", "breed": breed_id, "weight": L.newbornWeight, "origin": "born", "motherId": a.id})
				ids.append(p.id)
				i += 1.0
			if not J.truthy(n):
				return
			farm.stats.pigletsBorn = J.nz(farm.stats.get("pigletsBorn"), 0.0) + n
			Stats.record_stat(state, data, farm, "piglets", n)
			events.append({"type": "pigletsBorn", "farmId": farm.id, "motherId": a.id, "motherName": a.name, "count": n, "ids": ids})


# ---------- dojenie i mleko ----------
static func milking_window(state: Dictionary, data: Dictionary, minute = null) -> Variant:
	if minute == null:
		minute = state.time.minute
	var h: float = GameTime.minute_of_day(minute, data) / 60.0
	for m in data.livestock.cow.milkings:
		if h >= m.from and h < m.to:
			return m
	return null


## Doi krowy w budynku (w bieżącym oknie). Zwraca { liters, cows }.
static func milk_building(state: Dictionary, data: Dictionary, farm, b) -> Dictionary:
	var win: Variant = milking_window(state, data)
	if win == null:
		return {"error": "notMilkingTime"}
	var liters := 0.0
	var cows := 0.0
	for a in beasts_in(farm, b.id):
		if not is_lactating(a) or J.truthy(a.milked.get(win.id)):
			continue
		a.milked[win.id] = true
		var l: float = J.round(a.yieldToday * win.share * 10.0) / 10.0
		if l <= 0.0:
			continue
		liters += l
		cows += 1.0
		add_milk(state, farm, l, beast_breed(data, a.breed).milkPrice)
		a.milkTotal = J.round((J.nz(a.get("milkTotal"), 0.0) + l) * 10.0) / 10.0
		_beast_milked(state, farm, a, l)
		Stats.record_best(state, data, farm, "bestCowMilk", a.milkTotal, a.name)
	if not J.truthy(cows):
		return {"error": "nothingToMilk"}
	return {"liters": J.round(liters * 10.0) / 10.0, "cows": cows, "window": win.id}


static func _beast_milked(state: Dictionary, farm, a, l: float) -> void:
	var card: Variant = null
	if farm.get("ownerType") == "player":
		var ps: Variant = state.get("playerStats")
		var herd: Variant = ps.get("herd") if ps != null else null
		card = herd.get(a.id) if herd != null else null
	if J.truthy(card):
		card.milk = J.round((J.nz(card.get("milk"), 0.0) + l) * 10.0) / 10.0


static func _milk_sum(milk: Array) -> float:
	var s := 0.0
	for x in milk:
		s = s + x.l
	return s


static func add_milk(state: Dictionary, farm, liters, q = 1.0) -> void:
	if farm.get("milk") == null:
		farm.milk = []
	farm.milk.append({"l": liters, "q": q, "at": state.time.minute})
	farm.inventory.milk = J.round(_milk_sum(farm.milk) * 10.0) / 10.0


## Zabiera mleko (najstarsze najpierw). Zwraca { liters, value } – value = suma l × mnożnik rasy.
static func take_milk(farm, liters) -> Dictionary:
	var left: float = liters
	var value := 0.0
	var taken := 0.0
	for batch in _arr(farm.get("milk")):
		if left <= 0.0:
			break
		var n: float = minf(batch.l, left)
		batch.l = J.round((batch.l - n) * 10.0) / 10.0
		left -= n
		taken += n
		value += n * batch.q
	farm.milk = _arr(farm.get("milk")).filter(func(b): return b.l > 0.05)
	farm.inventory.milk = J.round(_milk_sum(farm.milk) * 10.0) / 10.0
	return {"liters": J.round(taken * 10.0) / 10.0, "value": value}


## Mleko psuje się po dobie. Zwraca ile litrów przepadło.
static func spoil_milk(state: Dictionary, data: Dictionary, farm) -> float:
	var limit: float = data.livestock.cow.milkSpoilHours * 60.0
	var now: float = state.time.minute
	var old: Array = _arr(farm.get("milk")).filter(func(b): return now - b.at >= limit)
	if old.size() == 0:
		return 0.0
	var lost := _milk_sum(old)
	farm.milk = farm.milk.filter(func(b): return not J.includes(old, b))
	farm.inventory.milk = J.round(_milk_sum(farm.milk) * 10.0) / 10.0
	return J.round(lost * 10.0) / 10.0


# ---------- wartości ----------
static func beast_value(data: Dictionary, a, state = null) -> float:
	var breed: Variant = beast_breed(data, a.breed)
	if a.species == "cow":
		if a.role == "calf":
			return breed.value * 0.35
		if a.role == "bull":
			return breed.value * 1.4
		return breed.value
	var town: Variant = state.get("town") if state != null else null
	var pig_price: Variant = town.get("pigPrice") if town != null else null
	var kg: float = pig_price if pig_price != null else data.town.pigPricePerKg
	if a.role == "sow":
		return breed.value * 4.0
	if _nursing(a):
		return data.livestock.shop.pigletSell * 0.6
	return maxf(breed.value * 0.6, a.weight * kg * breed.price * 0.85)


## Cena sprzedaży w skupie żywca w miasteczku.
static func beast_sale_price(state: Dictionary, data: Dictionary, a) -> float:
	var breed: Variant = beast_breed(data, a.breed)
	var S: Dictionary = data.livestock.shop
	if a.species == "cow":
		if a.role == "calf":
			return J.round(S.calfSell * (0.7 + 0.3 * breed.value / 220.0) * 100.0) / 100.0
		return J.round(beast_value(data, a) * S.cowSellFactor * 100.0) / 100.0
	if _nursing(a):
		return 0.0
	if a.role == "piglet" or (a.role == "fattener" and a.weight < data.livestock.pig.weanWeight + 6.0):
		return S.pigletSell
	var L: Dictionary = data.livestock.pig
	var over: float = L.overweightPriceFactor if a.weight > L.overweight else 1.0
	if a.role == "sow":
		var v: float = J.round(a.weight * state.town.pigPrice * 0.7 * 100.0) / 100.0
		return v if J.truthy(v) else breed.value * 2.0
	return J.round(a.weight * state.town.pigPrice * breed.price * over * 100.0) / 100.0


## Rozród wstrzymany z braku miejsca – zdarzenie raz, aż znów zrobi się miejsce (b.breedPaused).
## Wołane z dobowego tyknięcia obory i klatek królików.
static func breeding_paused(farm, b, events) -> void:
	if J.eq(b.get("breeding"), false) or J.truthy(b.get("breedPaused")):
		return
	b.breedPaused = true
	events.append({"type": "breedingPaused", "farmId": farm.id, "buildingId": b.id, "kind": b.type})
