class_name BranchCommands
extends RefCounted
## Polecenia etapu 5 – odpowiednik src/sim/branches/commands.js: króliki, resztki dla świnki, pasieka, sad,
## stoisko przy drodze, ślimaki.
## Zasady jak w commands.gd: handler(state, data, farm, cmd) → { ok, events } | { ok: false, error }.


static func _fail(error: Variant, extra: Dictionary = {}) -> Dictionary:
	var out := {"ok": false, "error": error}
	J.assign(out, extra)
	return out


## Number.isInteger(n) && n > 0
static func _is_positive_int(n: Variant) -> bool:
	return J.is_number(n) and is_finite(float(n)) and floorf(float(n)) == float(n) and float(n) > 0.0


## Number(v) z JS (undefined → NaN).
static func _numv(v: Variant) -> float:
	return NAN if v == null else J.num(v)


## h.sickUntil > minute (brak pola → fałsz, jak undefined > n w JS).
static func _sick(h: Dictionary, minute: float) -> bool:
	var su: Variant = h.get("sickUntil")
	return su != null and su > minute


static func handlers() -> Dictionary:
	return {
		"buyRabbit": cmd_buy_rabbit,
		"sellRabbits": cmd_sell_rabbits,
		"catchRabbit": cmd_catch_rabbit,
		"collectScraps": cmd_collect_scraps,
		"buyColony": cmd_buy_colony,
		"harvestHoney": cmd_harvest_honey,
		"feedBees": cmd_feed_bees,
		"treatBees": cmd_treat_bees,
		"setEntrance": cmd_set_entrance,
		"inspectHive": cmd_inspect_hive,
		"waterBees": cmd_water_bees,
		"catchSwarm": cmd_catch_swarm,
		"replaceQueen": cmd_replace_queen,
		"helperRefuse": cmd_helper_refuse,
		"repairRuin": cmd_repair_ruin,
		"plantTree": cmd_plant_tree,
		"pruneTrees": cmd_prune_trees,
		"pickFruit": cmd_pick_fruit,
		"stockStand": cmd_stock_stand,
		"unstockStand": cmd_unstock_stand,
		"useSlugPellets": cmd_use_slug_pellets,
	}


# ---------- króliki ----------
## Zakup królika: pospolite w sklepie, rasowe u hodowcy (szczebel Króliki: Rasy).
static func cmd_buy_rabbit(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var breed: Variant = cmd.get("breed", "rabbitGrey")
	var sex: Variant = cmd.get("sex", "f")
	var building_id: Variant = cmd.get("buildingId", null)
	if not J.truthy(Progression.is_unlocked(data, farm, "rabbits")):
		return _fail("locked")
	var br: Variant = Rabbits.rabbit_breed(data, breed)
	if not J.truthy(br):
		return _fail("unknownBreed")
	var S: Dictionary = data.rabbits.shop
	var price: Variant = S.buy.get(breed) if breed != null else null
	if not J.truthy(price):
		if not J.truthy(Progression.is_unlocked(data, farm, "rabbitBreeds")) or J.eq(br.get("rarity"), "legendary"):
			return _fail("locked")
		price = Economy.round_money(br.value * S.breederBuyFactor)
	var b: Variant = Livestock.find_building(farm, building_id) if J.truthy(building_id) else Rabbits.hutch_for(data, farm)
	if not J.truthy(b) or not J.truthy(Rabbits.is_rabbit_hutch(data, b)):
		var err := "unknownBuilding"
		if not J.truthy(building_id):
			err = "noHutch"
			for x in J.nz(farm.get("buildings"), []):
				if J.truthy(Rabbits.is_rabbit_hutch(data, x)):
					err = "shedFull"
					break
		return _fail(err)
	if Capacity.free_places(data, farm, b) < 1.0:
		return _fail("shedFull") # twardy limit (młode w drodze też zajmują miejsca)
	if not Economy.can_spend(data, farm, price):
		return _fail("notEnoughCash", {"needed": price})
	Economy.spend(farm, price, "animals")
	var a: Dictionary = Rabbits.create_rabbit(state, data, farm, b.id, {"breed": breed, "role": "buck" if J.eq(sex, "m") else "doe", "origin": "shop"})
	Stats.record_stat(state, data, farm, "rabbitsBought")
	var events: Array = [{"type": "rabbitBought", "farmId": farm.id, "animalId": a.id, "breed": breed, "price": price, "buildingId": b.id, "name": a.name}]
	Progression.mark_first(data, farm, "rabbit", events)
	return {"ok": true, "events": events}


## Sprzedaż królików: place town (skup mięsa, w godzinach miasteczka), breeder (hodowca – tylko rasowe),
## market (żywe na targu, gdy targ otwarty). animalIds – lista; młode do kitSellAgeDays nie idą.
static func cmd_sell_rabbits(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var animal_ids: Variant = cmd.get("animalIds")
	var place: Variant = cmd.get("place", "town")
	var ids: Array = []
	if typeof(animal_ids) == TYPE_ARRAY:
		ids = animal_ids
	elif J.truthy(animal_ids):
		ids = [animal_ids]
	if ids.size() == 0:
		return _fail("unknownAnimal")
	# etap 5.1: skup (town) czynny zawsze; na targ króliki idą na stragan (marketList, item: 'rabbit')
	if J.eq(place, "market") and not J.truthy(Market.is_market_open(state)):
		return _fail("marketClosed")
	if not J.includes(["town", "breeder", "market"], place):
		return _fail("cannotSell")
	var total := 0.0
	var n := 0.0
	var last_error: Variant = null
	for id in ids:
		var a: Variant = Livestock.find_beast(farm, id)
		if a == null or not J.eq(a.get("species"), "rabbit"):
			last_error = "unknownAnimal"
			continue
		if J.eq(a.get("role"), "kit") and a.ageDays < data.rabbits.shop.kitSellAgeDays:
			last_error = "tooYoung"
			continue
		var price: float = Rabbits.rabbit_sale_price(state, data, farm, a, place)
		if price <= 0.0:
			last_error = "breederNotInterested"
			continue
		Rabbits.remove_rabbit(state, data, farm, a, "sold", price)
		total += price
		n += 1.0
	if n == 0.0:
		return _fail(J.nz(last_error, "unknownAnimal"))
	total = Economy.round_money(total)
	Economy.earn(farm, total, "rabbits")
	farm.stats.animalsSold += n
	farm.stats["rabbitsSold"] = J.nz(farm.stats.get("rabbitsSold"), 0.0) + n
	Stats.record_stat(state, data, farm, "rabbitsSold", n)
	Stats.record_best(state, data, farm, "biggestSale", total, "króliki ×" + J.str(n))
	var events: Array = [{"type": "rabbitsSold", "farmId": farm.id, "qty": n, "total": total, "place": place}]
	Progression.add_xp(data, farm, "rabbitsSold", 1.0, events)
	Progression.mark_first(data, farm, "rabbitSold", events)
	return {"ok": true, "events": events, "qty": n, "total": total}


## Złap uciekiniera (zdarzenie „królik w kapuście sąsiada”).
static func cmd_catch_rabbit(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var animal_id: Variant = cmd.get("animalId")
	var a: Variant = Livestock.find_beast(farm, animal_id)
	if a == null or not J.eq(a.get("species"), "rabbit") or not J.truthy(a.get("escaped")):
		return _fail("unknownAnimal")
	var events: Array = []
	var act: Variant = null
	for e in state.events.active:
		if J.eq(e.defId, "rabbitEscape") and J.eq(e.get("animalId"), animal_id):
			act = e
			break
	if act != null:
		var r: Dictionary = Events.resolve_event(state, data, farm, act.id, "catch", events)
		return {"ok": true, "events": events} if J.truthy(r.get("ok")) else r
	a.escaped = null
	events.append({"type": "rabbitCaught", "farmId": farm.id, "animalId": animal_id, "name": a.name})
	Progression.add_xp(data, farm, "careTask", 2.0, events)
	return {"ok": true, "events": events}


# ---------- świnka: resztki od sąsiadów ----------
static func cmd_collect_scraps(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var s: Variant = farm.get("scraps")
	if s == null or not J.truthy(s.get("buckets")):
		return _fail("noScraps")
	var b: Variant = null
	if J.truthy(cmd.get("buildingId")):
		b = Livestock.find_building(farm, cmd.buildingId)
	else:
		for x in J.nz(farm.get("buildings"), []):
			var bd: Variant = data.buildings.get(x.type)
			if bd != null and J.eq(bd.get("species"), "pig"):
				b = x
				break
	if b == null:
		return _fail("noPigsty")
	var bdef: Variant = data.buildings.get(b.type)
	if bdef == null or not J.eq(bdef.get("species"), "pig"):
		return _fail("noPigsty")
	# houseId: wiadra spod jednego domu (stuknięcie w dymek nad domem); bez – wszystkie naraz
	var house_id: Variant = cmd.get("houseId")
	var houses: Array = J.nz(s.get("houses"), [])
	var here: float = s.buckets
	if J.truthy(house_id):
		here = 0.0
		for h in houses:
			if J.eq(h, house_id):
				here += 1.0
	if J.truthy(house_id) and here == 0.0:
		return _fail("noScraps")
	var room: float = Livestock.trough_capacity(data, b) - b.trough
	var per: float = data.livestock.pig.feeds.scraps.value
	var n := maxf(0.0, minf(here, floorf(room / per)))
	if n <= 0.0:
		return _fail("troughFull")
	Livestock.add_to_trough(data, b, "pig", "scraps", n)
	s.buckets -= n
	var i := 0.0
	while i < n:
		var k := J.index_of(houses, house_id) if J.truthy(house_id) else 0
		if k >= 0:
			J.splice(houses, k, 1)
		i += 1.0
	var S: Dictionary = data.livestock.scraps
	var rep := minf(S.maxRepPerDay - J.nz(s.get("rep"), 0.0), S.rep * n)
	if rep > 0.0:
		farm.reputation = minf(100.0, J.round((farm.reputation + rep) * 100.0) / 100.0)
		s["rep"] = J.nz(s.get("rep"), 0.0) + rep
	farm.stats["scrapsCollected"] = J.nz(farm.stats.get("scrapsCollected"), 0.0) + n
	Stats.record_stat(state, data, farm, "scraps", n)
	var events: Array = [{"type": "scrapsCollected", "farmId": farm.id, "buckets": n, "buildingId": b.id, "rep": rep, "houseId": house_id}]
	Progression.add_xp(data, farm, "careTask", 1.0, events)
	Progression.mark_first(data, farm, "scraps", events)
	return {"ok": true, "events": events}


# ---------- pasieka ----------
## Pakiet pszczeli (rodzina z matką kraińską) do wolnego ula.
static func cmd_buy_colony(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var queen: Variant = cmd.get("queen", "carnica")
	if not J.truthy(Progression.is_unlocked(data, farm, "bees")):
		return _fail("locked")
	if float(J.nz(farm.get("hives"), []).size()) >= Apiary.max_colonies(data, farm):
		return _fail("tooManyHives")
	var slot: Variant = Apiary.free_hive_slot(data, farm)
	if not J.truthy(slot):
		return _fail("noEmptyHive")
	var q: Variant = Apiary.queen_def(data, queen)
	if not J.truthy(q.get("shop")) and not J.truthy(Progression.is_unlocked(data, farm, "queens")):
		return _fail("locked")
	var price := Economy.round_money(data.bees.prices.colony + (0.0 if J.eq(queen, "carnica") else q.price))
	if not Economy.can_spend(data, farm, price):
		return _fail("notEnoughCash", {"needed": price})
	Economy.spend(farm, price, "animals")
	var h: Dictionary = Apiary.create_colony(state, data, farm, slot, {"queen": queen})
	var events: Array = [{"type": "colonyBought", "farmId": farm.id, "hiveId": h.id, "buildingId": slot.get("buildingId"), "price": price}]
	Progression.mark_first(data, farm, "colony", events)
	return {"ok": true, "events": events}


## Miodobranie: jeden ul albo wszystkie (hiveId: null). Z miodarką więcej miodu.
static func cmd_harvest_honey(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var upg: Variant = farm.get("upgrades")
	var bees: Variant = farm.get("bees")
	var suit: bool = upg != null and J.truthy(upg.get("beeSuit"))
	var no_suit_ok: bool = bees != null and typeof(bees) == TYPE_DICTIONARY and J.truthy(bees.get("noSuitOk"))
	if not suit and not no_suit_ok:
		return _fail("noBeeSuit")
	var hives: Array = []
	if J.truthy(cmd.get("hiveId")):
		var one: Variant = Apiary.find_hive(farm, cmd.hiveId)
		if J.truthy(one):
			hives = [one]
	else:
		hives = J.nz(farm.get("hives"), [])
	if hives.size() == 0:
		return _fail("noHives")
	var extractor: Variant = Progression.is_unlocked(data, farm, "extractor")
	var events: Array = []
	var jars := 0.0
	var last_error: Variant = null
	for h in hives:
		var r: Dictionary = Apiary.harvest_hive(state, data, farm, h, {"extractor": extractor})
		if J.truthy(r.get("error")):
			last_error = r.error
			continue
		jars += r.jars
		events.append({"type": "honeyHarvested", "farmId": farm.id, "hiveId": h.id, "jars": r.jars, "item": r.get("item"), "honeyType": r.get("type"), "wax": r.get("wax"), "isNew": r.get("isNew")})
	if jars == 0.0:
		return _fail(J.nz(last_error, "noHoney"))
	Progression.add_xp(data, farm, "honeyHarvested", 1.0, events)
	Progression.mark_first(data, farm, "honey", events)
	return {"ok": true, "events": events, "jars": jars}


## Dokarmianie syropem (jesień, zima): porcje z magazynu albo kupione od ręki.
static func cmd_feed_bees(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var hive_id: Variant = cmd.get("hiveId", null)
	var portions: Variant = cmd.get("portions", 1.0)
	var F: Dictionary = data.bees.feeding
	if not J.includes(F.seasons, GameTime.calendar_of(state.time.minute, data).season.id):
		return _fail("notFeedingSeason")
	var hives: Array = []
	if J.truthy(hive_id):
		var one: Variant = Apiary.find_hive(farm, hive_id)
		if J.truthy(one):
			hives = [one]
	else:
		for h in J.nz(farm.get("hives"), []):
			if h.stores < F.winterNeed:
				hives.append(h)
	if hives.size() == 0:
		return _fail("unknownHive" if J.truthy(hive_id) else "storesFull")
	if not _is_positive_int(portions):
		return _fail("badQty")
	var used := 0.0
	for h in hives:
		var i := 0.0
		while i < portions:
			if h.stores >= data.bees.colony.maxStores:
				break
			if J.nz(farm.inventory.get("syrup"), 0.0) >= 1.0:
				farm.inventory.syrup -= 1.0
			elif Economy.can_spend(data, farm, F.syrupCost):
				Economy.spend(farm, F.syrupCost, "feed")
			else:
				if used != 0.0:
					return {"ok": true, "events": [{"type": "beesFed", "farmId": farm.id, "portions": used}]}
				return _fail("notEnoughCash", {"needed": F.syrupCost})
			h.stores = J.round((h.stores + F.storesPerPortion) * 100.0) / 100.0
			used += 1.0
			i += 1.0
	if used == 0.0:
		return _fail("storesFull")
	farm.stats.careTasks += 1.0
	var events: Array = [{"type": "beesFed", "farmId": farm.id, "portions": used}]
	Progression.add_xp(data, farm, "careTask", 1.0, events)
	return {"ok": true, "events": events}


## Leczenie rodziny (jedno kliknięcie).
static func cmd_treat_bees(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var hive_id: Variant = cmd.get("hiveId", null)
	var sick: Array = []
	for h in J.nz(farm.get("hives"), []):
		if _sick(h, state.time.minute) and (not J.truthy(hive_id) or J.eq(h.id, hive_id)):
			sick.append(h)
	if sick.size() == 0:
		return _fail("notSick")
	var price := Economy.round_money(data.bees.threats.treatCost * float(sick.size()))
	if not Economy.can_spend(data, farm, price):
		return _fail("notEnoughCash", {"needed": price})
	Economy.spend(farm, price, "vet")
	for h in sick:
		h.sickUntil = 0.0
	return {"ok": true, "events": [{"type": "beesTreated", "farmId": farm.id, "count": float(sick.size()), "price": price}]}


## Zwężenie wylotka: chroni przed szerszeniami i myszami (latem trochę mniej miodu).
static func cmd_set_entrance(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var hive_id: Variant = cmd.get("hiveId", null)
	var reduced: bool = J.truthy(cmd.get("reduced", true))
	var hives: Array = []
	if J.truthy(hive_id):
		var one: Variant = Apiary.find_hive(farm, hive_id)
		if J.truthy(one):
			hives = [one]
	else:
		hives = J.nz(farm.get("hives"), [])
	if hives.size() == 0:
		return _fail("noHives")
	for h in hives:
		h["entranceReduced"] = reduced
	return {"ok": true, "events": [{"type": "entranceSet", "farmId": farm.id, "reduced": reduced, "count": float(hives.size())}]}


## Przegląd ula: raz dziennie na ul; na kilka dni mniej rójek, widać miód, siłę i choroby.
static func cmd_inspect_hive(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var I: Dictionary = data.bees.inspect
	var upg: Variant = farm.get("upgrades")
	if upg == null or not J.truthy(upg.get("beeSuit")):
		return _fail("noBeeSuit")
	var h: Variant = Apiary.find_hive(farm, cmd.get("hiveId"))
	if not J.truthy(h):
		return _fail("unknownHive")
	if not J.includes(I.seasons, GameTime.calendar_of(state.time.minute, data).season.id):
		return _fail("notInspectSeason")
	var today := GameTime.day_of(state.time.minute, data)
	if J.eq(h.get("inspectedDay"), today):
		return _fail("alreadyInspected")
	h["inspectedDay"] = today
	h["calmUntil"] = state.time.minute + I.days * data.balance.time.minutesPerDay
	var smoker: float = 0.5 if J.truthy(upg.get("smoker")) else 1.0
	h["mood"] = maxf(0.0, J.round((J.nz(h.get("mood"), 0.8) - I.moodDrop * smoker) * 1000.0) / 1000.0)
	farm.stats.careTasks += 1.0
	var events: Array = [{
		"type": "hiveInspected", "farmId": farm.id, "hiveId": h.id, "honeyKg": J.round(Apiary.hive_honey(h) * 10.0) / 10.0,
		"strength": h.strength, "stores": h.stores, "sick": _sick(h, state.time.minute), "swarmRisk": h.strength >= data.bees.swarm.minStrength,
	}]
	Progression.add_xp(data, farm, "hiveInspected", 1.0, events)
	Progression.mark_first(data, farm, "inspect", events)
	return {"ok": true, "events": events}


## Poidło dla pszczół – dolewanie wody.
static func cmd_water_bees(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	if J.nz(farm.get("hives"), []).size() == 0:
		return _fail("noHives")
	if J.nz(farm.get("beeWater"), 1.0) >= 0.95:
		return _fail("beeWaterFull")
	farm["beeWater"] = 1.0
	farm.stats.careTasks += 1.0
	var events: Array = [{"type": "beesWatered", "farmId": farm.id}]
	Progression.add_xp(data, farm, "careTask", 1.0, events)
	Progression.mark_first(data, farm, "beeWater", events)
	return {"ok": true, "events": events}


## Łapanie roju: do wolnego ula (albo rój ucieka).
static func cmd_catch_swarm(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var s: Variant = farm.get("swarm")
	if not J.truthy(s) or state.time.minute < s.at:
		return _fail("noSwarm")
	var slot: Variant = Apiary.free_hive_slot(data, farm)
	if not J.truthy(slot) or float(J.nz(farm.get("hives"), []).size()) >= Apiary.max_colonies(data, farm):
		return _fail("noEmptyHive")
	# pola, których rój nie ma (undefined w JS), zostają domyślne w create_colony
	var copts := {}
	if s.has("strength"):
		copts["strength"] = s.strength
	if s.has("queen"):
		copts["queen"] = s.queen
	copts["stores"] = 2.0
	copts["origin"] = "swarm"
	var h: Dictionary = Apiary.create_colony(state, data, farm, slot, copts)
	farm["swarm"] = null
	for x in farm.hives:
		x["swarmAt"] = null
	Stats.record_stat(state, data, farm, "swarmsCaught")
	var events: Array = [{"type": "swarmCaught", "farmId": farm.id, "hiveId": h.id}]
	Progression.add_xp(data, farm, "swarmCaught", 1.0, events)
	Progression.mark_first(data, farm, "swarm", events)
	return {"ok": true, "events": events}


## Nowa matka w ulu (rasy od hodowcy – szczebel Pasieka: Rasy matek).
static func cmd_replace_queen(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var hive_id: Variant = cmd.get("hiveId")
	var breed: Variant = cmd.get("breed")
	var h: Variant = Apiary.find_hive(farm, hive_id)
	if not J.truthy(h):
		return _fail("unknownHive")
	var q: Variant = data.breeds.queens.get(breed) if breed != null else null
	if not J.truthy(q) or J.eq(q.get("rarity"), "legendary"):
		return _fail("unknownBreed")
	if not J.truthy(q.get("shop")) and not J.truthy(Progression.is_unlocked(data, farm, "queens")):
		return _fail("locked")
	if not Economy.can_spend(data, farm, q.price):
		return _fail("notEnoughCash", {"needed": q.price})
	Economy.spend(farm, q.price, "animals")
	h.queen = {"breed": breed, "ageDays": 0.0}
	var is_new: Variant = Apiary.record_queen_in_book(state, data, farm, breed)
	return {"ok": true, "events": [{"type": "queenReplaced", "farmId": farm.id, "hiveId": hive_id, "breed": breed, "isNew": is_new}]}


## Pomocnik odmawia pracy (np. przy ulach bez stroju) – raz dziennie dymek z wyjaśnieniem.
static func cmd_helper_refuse(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var helper_name: Variant = cmd.get("helperName")
	var h: Variant = null
	for x in J.nz(farm.get("helpers"), []):
		if J.eq(x.get("name"), helper_name):
			h = x
			break
	if h == null:
		return _fail("noHelper")
	var day := floorf(state.time.minute / data.balance.time.minutesPerDay)
	if J.eq(h.get("refusedDay"), day):
		return {"ok": true, "events": []}
	h["refusedDay"] = day
	return {"ok": true, "events": [{"type": "helperRefused", "farmId": farm.id, "name": h.name, "reason": cmd.get("reason")}]}


## Remont zrujnowanej stodoły (cecha działki ze świata): stodoła za ułamek ceny, bez szczebla drzewka.
static func cmd_repair_ruin(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var feature_id: Variant = cmd.get("featureId")
	var f: Variant = null
	for x in J.nz(farm.get("features"), []):
		if J.eq(x.id, feature_id) and J.eq(x.type, "ruinedBarn"):
			f = x
			break
	if f == null:
		return _fail("unknownBuilding")
	var price: Variant = Starts.ruin_repair_price(data, f)
	if not Economy.can_spend(data, farm, price):
		return _fail("notEnoughCash", {"needed": price})
	Economy.spend(farm, price, "build")
	var kept: Array = []
	for x in farm.features:
		if not is_same(x, f):
			kept.append(x)
	farm.features = kept
	var kind: Variant = data.worldgen.features.defs.ruinedBarn.building
	var b: Variant = Starts.place_start_building(state, data, farm, kind, {"plotId": f.plotId, "x": f.get("x"), "z": f.get("z"), "rot": 0.0})
	var events: Array = [{"type": "buildingBuilt", "farmId": farm.id, "buildingId": b.id, "kind": kind, "price": price, "repaired": true}]
	Progression.add_xp(data, farm, "buildingBuilt", 1.0, events)
	return {"ok": true, "events": events}


# ---------- sad ----------
static func cmd_plant_tree(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var kind: Variant = cmd.get("kind")
	var plot_id: Variant = cmd.get("plotId")
	var K: Variant = Orchard.tree_kind(data, kind)
	if not J.truthy(K):
		return _fail("badCommand")
	if not J.truthy(Progression.is_unlocked(data, farm, K.get("unlock"))):
		return _fail("locked")
	if not J.includes(["spring", "autumn"], GameTime.calendar_of(state.time.minute, data).season.id):
		return _fail("notPlantingSeason")
	var sx := J.round(_numv(cmd.get("x")) * 2.0) / 2.0
	var sz := J.round(_numv(cmd.get("z")) * 2.0) / 2.0
	var place: Variant = Land.can_place(state, data, farm, {"plotId": plot_id, "x": sx, "z": sz, "kind": "tree"})
	if not J.truthy(place.get("ok")):
		return _fail(place.get("reason"))
	if not Economy.can_spend(data, farm, K.sapling):
		return _fail("notEnoughCash", {"needed": K.sapling})
	Economy.spend(farm, K.sapling, "build")
	var t: Dictionary = Orchard.create_tree(state, data, farm, {"kind": kind, "plotId": plot_id, "x": sx, "z": sz})
	var events: Array = [{"type": "treePlanted", "farmId": farm.id, "treeId": t.id, "kind": kind}]
	Progression.add_xp(data, farm, "treePlanted", 1.0, events)
	Progression.mark_first(data, farm, "tree", events)
	return {"ok": true, "events": events}


## Drzewa z listy id (null → brak drzewa) albo wszystkie drzewa gospodarstwa.
static func _trees_for(farm: Dictionary, tree_ids: Variant) -> Array:
	if J.truthy(tree_ids):
		var out: Array = []
		for id in tree_ids:
			out.append(Orchard.find_tree(farm, id))
		return out
	return J.nz(farm.get("trees"), [])


## Przycinanie (zima/wiosna): w tym roku większy plon.
static func cmd_prune_trees(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var tree_ids: Variant = cmd.get("treeIds", null)
	if not J.truthy(Progression.is_unlocked(data, farm, "orchard")):
		return _fail("locked")
	var cal: Dictionary = GameTime.calendar_of(state.time.minute, data)
	if not J.includes(data.orchard.pruneSeasons, cal.season.id):
		return _fail("notPruneSeason")
	var trees: Array = []
	for t in _trees_for(farm, tree_ids):
		if t == null:
			continue
		var K: Variant = Orchard.tree_kind(data, t.kind)
		if K != null and J.truthy(K.get("yieldKg")) and not J.eq(t.get("pruned"), cal.year):
			trees.append(t)
	if trees.size() == 0:
		return _fail("nothingToPrune")
	for t in trees:
		t["pruned"] = cal.year
	farm.stats.careTasks += 1.0
	var events: Array = [{"type": "treesPruned", "farmId": farm.id, "count": float(trees.size())}]
	Progression.add_xp(data, farm, "careTask", 1.0, events)
	return {"ok": true, "events": events}


static func cmd_pick_fruit(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var tree_ids: Variant = cmd.get("treeIds", null)
	if not J.truthy(Progression.is_unlocked(data, farm, "orchard")):
		return _fail("locked")
	var trees: Array = []
	for t in _trees_for(farm, tree_ids):
		if t != null and J.truthy(Orchard.is_ripe(t)):
			trees.append(t)
	if trees.size() == 0:
		return _fail("notReady")
	var out: Variant = Orchard.pick_fruit(state, data, farm, trees)
	var events: Array = [{"type": "fruitPicked", "farmId": farm.id, "items": out, "trees": float(trees.size())}]
	Progression.add_xp(data, farm, "bedHarvested", 1.0, events)
	Progression.mark_first(data, farm, "fruit", events)
	return {"ok": true, "events": events}


# ---------- stoisko przy drodze ----------
static func cmd_stock_stand(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var item: Variant = cmd.get("item")
	var qty: Variant = cmd.get("qty")
	var stand: Variant = null
	for b in J.nz(farm.get("buildings"), []):
		if J.eq(b.type, "roadStand"):
			stand = b
			break
	if stand == null:
		return _fail("noStand")
	if not _is_positive_int(qty):
		return _fail("badQty")
	if not J.truthy(Goods.market_def(data, item)) or J.truthy(Goods.animal_good(data, item)):
		return _fail("cannotSell")
	if J.nz(farm.inventory.get(item), 0.0) < qty:
		return _fail("notEnoughItems")
	if farm.get("stand") == null:
		farm["stand"] = {"items": {}, "earned": 0.0}
	var kinds := 0.0
	for e in J.entries(farm.stand.items):
		if e[1] > 0.0 and not J.eq(e[0], item):
			kinds += 1.0
	if kinds >= data.buildings.roadStand.levels[0].slots:
		return _fail("standFull")
	var n := minf(qty, data.balance.stand.maxPerSlot - J.nz(farm.stand.items.get(item), 0.0))
	if n <= 0.0:
		return _fail("standFull")
	farm.inventory[item] -= n
	farm.stand.items[item] = J.nz(farm.stand.items.get(item), 0.0) + n
	return {"ok": true, "events": [{"type": "standStocked", "farmId": farm.id, "item": item, "qty": n}]}


static func cmd_unstock_stand(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var item: Variant = cmd.get("item")
	var stand: Variant = farm.get("stand")
	var items: Variant = stand.get("items") if stand != null else null
	var q: float = J.nz(items.get(item), 0.0) if items != null and item != null else 0.0
	if q <= 0.0:
		return _fail("notEnoughItems")
	farm.stand.items[item] = 0.0
	farm.inventory[item] = J.nz(farm.inventory.get(item), 0.0) + q
	return {"ok": true, "events": [{"type": "standEmptied", "farmId": farm.id, "item": item, "qty": q}]}


# ---------- ogródek ----------
static func cmd_use_slug_pellets(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var r: Dictionary = Village.use_slug_pellets(state, data, farm)
	if J.truthy(r.get("error")):
		return _fail(r.error)
	return {"ok": true, "events": [{"type": "slugPelletsUsed", "farmId": farm.id, "until": r.until}]}
