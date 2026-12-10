class_name Animals
extends RefCounted
## Kury, koguty i pisklęta – odpowiednik src/sim/animals.js: jedzenie, woda, czystość, znoszenie jajek
## (z wizytą w gnieździe), wysiadywanie, wylęg z dziedziczeniem rasy, dorastanie i starzenie.


static func _mpd(data: Dictionary) -> float:
	return data.balance.time.minutesPerDay


static func is_hen_sad(animal, data: Dictionary) -> bool:
	return animal.hungryDays >= data.balance.hens.sadAfterHungryDays


static func is_coop_sick(coop, minute) -> bool:
	return J.nz(coop.get("sickUntil"), 0.0) > minute


static func has_rooster(farm, coop_id) -> bool:
	return SimState.roosters_in(farm, coop_id).size() > 0


## Ile porcji paszy zjada zwierzę dziennie (pora roku, rasa, pisklę, własny chów, umiejętność „Oszczędny”).
static func daily_feed_need(data: Dictionary, farm, animal, season) -> float:
	var b: Dictionary = data.balance.hens
	var base: float = b.feedPortionsPerDay * season.feedFactor * Breeds.breed_def(data, animal.get("breed")).feed
	if animal.get("stage") == "chick":
		base *= b.chickFeedShare
	elif J.truthy(animal.get("homegrown")):
		base *= b.homegrownFeedFactor
	return J.round(Params.param(data, farm, "feedUse", base) * 100.0) / 100.0


static func feeder_capacity(data: Dictionary, farm, coop) -> float:
	return J.round(Params.param(data, farm, "feederCapacity", SimState.coop_level_def(data, coop).feederCapacityPortions) * Automation.auto_factor(data, coop.get("auto"), "capacityFactor"))


static func age_lay_factor(data: Dictionary, animal) -> float:
	var b: Dictionary = data.balance.hens
	if animal.ageDays <= b.layDeclineStartDays:
		return 1.0
	if animal.ageDays >= b.layStopDays:
		return 0.0
	return 1.0 - (animal.ageDays - b.layDeclineStartDays) / (b.layStopDays - b.layDeclineStartDays)


static func is_old(data: Dictionary, animal) -> bool:
	return animal.get("stage") == "adult" and animal.ageDays >= data.balance.hens.oldAgeDays


static func is_coop_dirty(data: Dictionary, coop) -> bool:
	return coop.dirt >= data.balance.coopCare.dirtyThreshold


static func is_coop_clean(data: Dictionary, coop) -> bool:
	return coop.dirt < data.balance.coopCare.cleanThreshold


## Szansa na jajko danego dnia (wszystkie mnożniki w jednym miejscu).
static func lay_chance(state: Dictionary, data: Dictionary, farm, hen, season) -> float:
	var coop: Variant = SimState.find_coop(farm, hen.get("coopId"))
	if coop == null:
		return 0.0
	var care: Dictionary = data.balance.coopCare
	var chance: float = data.balance.hens.eggChancePerDay * season.layFactor * age_lay_factor(data, hen) * Breeds.breed_def(data, hen.get("breed")).layRate
	chance = Params.param(data, farm, "layRate", chance)
	if J.nz(coop.get("frostUntil"), 0.0) > state.time.minute:
		chance *= data.events.defs.frost.params.layFactor
	if SimState.coop_occupancy(farm, coop.id) > SimState.coop_level_def(data, coop).capacity:
		chance *= data.balance.hens.overcrowdLayFactor
	if coop.water <= 0.0:
		chance *= care.noWaterLayFactor
	if is_coop_clean(data, coop):
		chance *= care.cleanLayBonus
	return minf(1.0, chance)


# ---------------- co minutę ----------------
static func farm_minute(state: Dictionary, data: Dictionary, farm, ctx, events) -> void:
	var b: Dictionary = data.balance.hens
	var minute: float = ctx.minute
	var mod: float = ctx.mod
	var season: Dictionary = ctx.season
	var daytime: bool = ctx.daytime
	# JS: for (const a of farm.animals) – wylęg dopisuje pisklęta do tej samej tablicy w trakcie pętli,
	# a for…of w JS je też odwiedza; dlatego pętla po indeksie z bieżącą długością.
	var list: Array = farm.animals
	var i := 0
	while i < list.size():
		var a: Dictionary = list[i]
		i += 1
		var coop: Variant = SimState.find_coop(farm, a.get("coopId"))
		if coop == null or a.get("activity") == "roof":
			continue
		if not J.truthy(a.get("brood")):
			if not daytime and a.get("activity") != "sleeping" and a.get("activity") != "nesting":
				a["activity"] = "sleeping"
				a["layAt"] = null
			elif daytime and a.get("activity") == "sleeping":
				a["activity"] = "out"
		if (daytime or J.truthy(a.get("brood"))) and not J.truthy(a.get("fedToday")):
			var need := daily_feed_need(data, farm, a, season)
			if coop.feeder + 1e-9 >= need:
				coop.feeder = J.round((coop.feeder - need) * 100.0) / 100.0
				a["fedToday"] = true
				a["hungryDays"] = 0.0
				farm.stats.feedUsedPortions += need
				events.append({"type": "henAte", "farmId": farm.id, "henId": a.id, "coopId": coop.id})
		if a.get("layAt") != null and a.get("sex") == "hen" and a.get("stage") == "adult" and not J.truthy(a.get("brood")):
			var go_at: float = a.layAt - b.nestWalkMinutes
			var sit_at: float = a.layAt - J.round(b.nestSitMinutes / 2.0)
			if mod == go_at:
				if a.get("activity") != "out" or not J.truthy(a.get("fedToday")) or is_coop_sick(coop, minute):
					a["layAt"] = null
				else:
					a["activity"] = "toNest"
					events.append({"type": "henToNest", "farmId": farm.id, "henId": a.id, "coopId": coop.id})
			elif mod == sit_at and a.get("activity") == "toNest":
				a["activity"] = "nesting"
				events.append({"type": "henNesting", "farmId": farm.id, "henId": a.id, "coopId": coop.id})
			elif mod == a.layAt:
				a["layAt"] = null
				if a.get("activity") == "nesting":
					_lay_egg(state, data, farm, coop, a, events)
					a["leaveAt"] = minute + J.round(b.nestSitMinutes / 2.0)
				elif a.get("activity") == "toNest":
					a["activity"] = "out"
		if a.get("activity") == "nesting" and a.has("leaveAt") and minute >= J.num(a.leaveAt):
			a["activity"] = "out" if daytime else "sleeping"
			a.erase("leaveAt")
			events.append({"type": "henLeftNest", "farmId": farm.id, "henId": a.id, "coopId": coop.id})
		var brood: Variant = a.get("brood")
		if J.truthy(brood) and J.truthy(brood.get("hatchAt")) and minute >= brood.hatchAt:
			var born := hatch_eggs(state, data, farm, brood.eggs, data.balance.hatching.broodyRate, coop.id, a.id, events, "broody")
			events.append({"type": "broodHatched", "farmId": farm.id, "henId": a.id, "coopId": coop.id, "chicks": float(born.size()), "eggs": float(brood.eggs.size())})
			a["brood"] = null
			a["activity"] = "out" if daytime else "sleeping"

	var inc: Dictionary = farm.incubator
	if inc.eggs.size() > 0 and J.truthy(inc.get("hatchAt")) and minute >= inc.hatchAt:
		var coop: Variant = farm.coops[0]
		for c in farm.coops:
			if SimState.coop_occupancy(farm, c.id) < SimState.coop_occupancy(farm, coop.id):
				coop = c
		var born := hatch_eggs(state, data, farm, inc.eggs, data.balance.hatching.incubatorRate, coop.id, null, events, "incubator")
		events.append({"type": "incubatorHatched", "farmId": farm.id, "chicks": float(born.size()), "eggs": float(inc.eggs.size()), "coopId": coop.id})
		inc["eggs"] = []
		inc["hatchAt"] = 0.0

	# co godzinę: woda się kończy, kurnik się brudzi
	if fmod(mod, 60.0) == 0.0:
		var care: Dictionary = data.balance.coopCare
		for coop in farm.coops:
			var fill := minf(1.5, SimState.coop_occupancy(farm, coop.id) / SimState.coop_level_def(data, coop).capacity)
			var before: float = coop.water
			coop.water = maxf(0.0, coop.water - Params.param(data, farm, "waterUse", (care.waterUseBase + care.waterUsePerFullCoop * fill) / 24.0))
			coop.dirt = minf(1.0, coop.dirt + (care.dirtBase + care.dirtPerFullCoop * fill) / 24.0 * Automation.auto_factor(data, coop.get("auto"), "dirtFactor"))
			if before > 0.0 and coop.water <= 0.0:
				events.append({"type": "waterEmpty", "farmId": farm.id, "coopId": coop.id})

	var spoil_after: float = data.balance.eggs.spoilAfterDays * _mpd(data)
	for coop in farm.coops:
		if coop.nest.size() == 0:
			continue
		var before: int = coop.nest.size()
		coop.nest = coop.nest.filter(func(e): return minute - e.laidAt < spoil_after)
		var spoiled := float(before - coop.nest.size())
		if spoiled > 0.0:
			farm.stats.eggsSpoiled += spoiled
			Stats.record_stat(state, data, farm, "eggsSpoiled", spoiled)
			events.append({"type": "eggsSpoiled", "farmId": farm.id, "coopId": coop.id, "count": spoiled, "reason": "old"})


static func _lay_egg(state: Dictionary, data: Dictionary, farm, coop, hen, events) -> void:
	var cap: float = SimState.coop_level_def(data, coop).nestCapacity
	if coop.nest.size() >= cap:
		farm.stats.eggsSpoiled += 1.0
		events.append({"type": "eggsSpoiled", "farmId": farm.id, "coopId": coop.id, "count": 1.0, "reason": "nestFull"})
		return
	var roosters: Array = SimState.roosters_in(farm, coop.id)
	var father: Variant = roosters[int(floorf(SimRng.random(state) * roosters.size()))] if roosters.size() > 0 else null
	var fertile: bool = father != null and SimRng.random(state) < data.balance.eggs.fertileChance
	coop.nest.append({"laidAt": state.time.minute, "fertile": fertile, "candled": false, "breed": hen.get("breed"), "sire": father.get("breed") if fertile else null, "motherId": hen.id, "fatherId": father.id if fertile else null})
	farm.stats.eggsLaid += 1.0
	Stats.record_stat(state, data, farm, "eggsLaid")
	Stats.animal_laid_egg(state, data, farm, hen)
	events.append({"type": "eggLaid", "farmId": farm.id, "henId": hen.id, "coopId": coop.id, "breed": hen.get("breed"), "fertile": fertile})


## Wykluwa pisklęta. eggs: [{ fertile, breed, sire, motherId, fatherId }].
static func hatch_eggs(state: Dictionary, data: Dictionary, farm, eggs, base_rate, coop_id, follow_mother_id, events, source = "broody") -> Array:
	var rate := minf(1.0, Params.param(data, farm, "hatchRate", base_rate))
	var born: Array = []
	# twardy limit (etap 5.1): pisklęta zajmują miejsca – wykluwa się tyle, ile mieści kurnik
	var coop: Variant = SimState.find_coop(farm, coop_id)
	var room: float = SimState.coop_level_def(data, coop).capacity - SimState.coop_occupancy(farm, coop.id) if coop != null else 0.0
	var no_room := 0.0
	for egg in eggs:
		if not J.truthy(egg.get("fertile")) or SimRng.random(state) >= rate:
			continue
		if room <= 0.0:
			no_room += 1.0
			continue
		room -= 1.0
		var inh: Dictionary = Breeds.inherit_breed(state, data, farm, J.nz(egg.get("breed"), "white"), egg.get("sire"))
		var breed: Variant = inh.get("breed")
		var upgraded: Variant = inh.get("upgraded")
		var chick: Dictionary = SimState.create_animal(state, data, farm, coop_id, {"stage": "chick", "ageDays": 0.0, "motherId": follow_mother_id, "breed": breed, "origin": "hatch"})
		var ps: Variant = state.get("playerStats")
		var card: Variant = ps.hens.get(chick.id) if ps != null else null
		if J.truthy(card):
			card["motherId"] = egg.get("motherId")
			card["fatherId"] = egg.get("fatherId")
		if J.truthy(egg.get("motherId")):
			Stats.animal_offspring(state, farm, egg.motherId)
		if J.truthy(egg.get("fatherId")):
			Stats.animal_offspring(state, farm, egg.fatherId)
		born.append(chick)
		var rank: float = Breeds.rarity_rank(data, breed)
		if rank >= 1.0:
			farm.stats.rareHatched += 1.0
			Stats.record_stat(state, data, farm, "rareHatched")
			Progression.add_xp(data, farm, "legendaryHatched" if rank >= 3.0 else "rareHatched", 1.0, events)
			events.append({"type": "rareHatched", "farmId": farm.id, "chickId": chick.id, "breed": breed, "rarity": Breeds.rarity_of(data, breed), "upgraded": upgraded, "coopId": coop_id})
	if no_room != 0.0:
		events.append({"type": "youngNoRoom", "farmId": farm.id, "species": "hen", "lost": no_room, "coopId": coop_id})
	Stats.record_stat(state, data, farm, "hatches")
	Stats.record_stat(state, data, farm, "hatchEggs", float(eggs.size()))
	Stats.record_stat(state, data, farm, "incubatorEggs" if source == "incubator" else "broodyEggs", float(eggs.size()))
	if born.size() > 0:
		farm.stats.chicksHatched += float(born.size())
		Stats.record_stat(state, data, farm, "chicksHatched", float(born.size()))
		Stats.record_stat(state, data, farm, "incubatorChicks" if source == "incubator" else "broodyChicks", float(born.size()))
		Progression.add_xp(data, farm, "chickHatched", float(born.size()), events)
		Progression.mark_first(data, farm, "hatch", events)
	return born


## Ile miejsc w kurniku zostało na przyszłe kury (pisklęta się liczą – kiedyś dorosną).
static func nursery_room(data: Dictionary, farm, coop) -> float:
	var hens := 0.0
	var chicks := 0.0
	var eggs := 0.0
	for a in farm.animals:
		if not J.eq(a.get("coopId"), coop.id):
			continue
		if a.get("sex") == "hen" and a.get("stage") == "adult":
			hens += 1.0
		if a.get("stage") == "chick":
			chicks += 1.0
		if J.truthy(a.get("brood")):
			eggs += float(a.brood.eggs.size())
	return SimState.coop_level_def(data, coop).capacity - hens - chicks - eggs * 0.5


## Jajka do wylęgu z gniazda (najpierw prześwietlone zapłodnione, potem dowolne).
static func take_eggs_for_brooding(coop, max_v, opts: Dictionary = {}) -> Array:
	var only_fertile_if_candled: Variant = opts.get("onlyFertileIfCandled", true)
	if only_fertile_if_candled == null:
		only_fertile_if_candled = true
	var candled: Array = coop.nest.filter(func(e): return J.truthy(e.get("candled")))
	var pool: Array
	if J.truthy(only_fertile_if_candled) and candled.size() > 0:
		pool = coop.nest.filter(func(e): return J.truthy(e.get("candled")) and J.truthy(e.get("fertile")))
	else:
		pool = coop.nest.filter(func(e): return not (J.truthy(e.get("candled")) and not J.truthy(e.get("fertile"))))
	# najpierw jajka najrzadszych ras
	J.sort(pool, func(x, y): return (1.0 if J.truthy(y.get("sire")) else 0.0) - (1.0 if J.truthy(x.get("sire")) else 0.0))
	var taken: Array = pool.slice(0, int(max_v))
	coop.nest = coop.nest.filter(func(e): return not J.includes(taken, e))
	var out: Array = []
	for e in taken:
		out.append({"fertile": e.get("fertile"), "breed": e.get("breed"), "sire": e.get("sire"), "motherId": e.get("motherId"), "fatherId": e.get("fatherId")})
	return out


static func max_brood_eggs(data: Dictionary, farm) -> float:
	return J.round(Params.param(data, farm, "broodEggs", data.balance.hens.maxBroodEggs))


static func start_brood(state: Dictionary, data: Dictionary, hen, eggs) -> void:
	var minute: float = state.time.minute
	hen["brood"] = {
		"eggs": eggs,
		"since": minute,
		"hatchAt": minute + data.balance.hatching.days * _mpd(data) if eggs.size() > 0 else 0.0,
		"giveUpAt": minute + data.balance.hens.broodGiveUpDays * _mpd(data),
	}
	hen["activity"] = "brooding"
	hen["layAt"] = null


# ---------------- o północy ----------------
static func farm_midnight(state: Dictionary, data: Dictionary, farm, ctx, events) -> void:
	var b: Dictionary = data.balance.hens
	var season: Dictionary = ctx.season
	var minute: float = ctx.minute
	for a in farm.animals.duplicate():
		a.ageDays += 1.0
		if not J.truthy(a.get("fedToday")):
			a.hungryDays += 1.0
			if a.hungryDays == b.sadAfterHungryDays:
				events.append({"type": "henSad", "farmId": farm.id, "henId": a.id})
		a["fedToday"] = false
		if a.get("stage") == "chick" and a.ageDays >= Params.param(data, farm, "chickGrowDays", b.chickGrowDays):
			var grown: Dictionary = SimState.grow_up_chick(state, data, farm, a)
			var is_new: Variant = grown.get("isNew")
			a["motherId"] = null
			# młoda kura w przepełnionym kurniku przenosi się tam, gdzie jest miejsce
			var home: Variant = SimState.find_coop(farm, a.get("coopId"))
			if a.get("sex") == "hen" and home != null and SimState.coop_occupancy(farm, home.id) > SimState.coop_level_def(data, home).capacity:
				var free: Variant = J.find(farm.coops, func(c): return SimState.coop_occupancy(farm, c.id) < SimState.coop_level_def(data, c).capacity)
				if free != null:
					a["coopId"] = free.id
			Stats.update_animal_card(state, farm, a)
			Progression.add_xp(data, farm, "chickGrown", 1.0, events)
			events.append({"type": "chickGrown", "farmId": farm.id, "animalId": a.id, "sex": a.get("sex"), "name": a.get("name"), "breed": a.get("breed"), "newInBook": is_new})
		var brood: Variant = a.get("brood")
		if J.truthy(brood) and brood.eggs.size() == 0 and minute >= brood.giveUpAt:
			a["brood"] = null
			a["activity"] = "sleeping"
		if a.get("stage") == "adult" and a.get("sex") == "hen" and not J.truthy(a.get("brood")) and a.get("activity") != "roof":
			var nest_coop: Variant = SimState.find_coop(farm, a.get("coopId"))
			if season.broodyChance > 0.0 and nest_coop.nest.size() >= b.broodyMinNestEggs and nursery_room(data, farm, nest_coop) >= 2.0 and SimRng.random(state) < season.broodyChance:
				var eggs := take_eggs_for_brooding(nest_coop, max_brood_eggs(data, farm), {"onlyFertileIfCandled": false})
				start_brood(state, data, a, eggs)
				events.append({"type": "henBroody", "farmId": farm.id, "henId": a.id, "eggs": float(eggs.size())})
				continue
			if SimRng.random(state) < lay_chance(state, data, farm, a, season):
				SimState.schedule_lay_time(state, data, a, season)
			else:
				a["layAt"] = null
		else:
			a["layAt"] = null
	# czysty kurnik = trochę reputacji
	var care: Dictionary = data.balance.coopCare
	if farm.coops.size() > 0 and farm.coops.all(func(c): return is_coop_clean(data, c)):
		farm.reputation = minf(100.0, farm.reputation + care.cleanRepPerDay)
	if farm.incubator.eggs.size() > 0:
		var cost: float = data.balance.hatching.incubatorPowerPerDay
		farm.cash = J.round((farm.cash - cost) * 100.0) / 100.0
		farm.stats.moneySpent = J.round((farm.stats.moneySpent + cost) * 100.0) / 100.0
		if farm.stats.get("expense") == null:
			farm.stats["expense"] = {}
		farm.stats.expense["power"] = J.round((J.nz(farm.stats.expense.get("power"), 0.0) + cost) * 100.0) / 100.0
