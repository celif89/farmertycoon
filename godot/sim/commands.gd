class_name Commands
extends RefCounted
## Polecenia – odpowiednik src/sim/commands.js. Każda akcja to słownik z `type` i `farmId`, np.
##   { "type": "sell", "farmId": "farm1", "place": "shop", "item": "egg", "qty": 10 }
## Gracz, boty i pomocnik używają DOKŁADNIE tych samych poleceń i reguł.
## Handler zwraca { ok: true, events } albo { ok: false, error: 'kod' } (tłumaczenia: src/ui/texts.js).

const EGG_ITEMS := ["egg", "eggPremium", "eggGolden"]
const ALLOWED_WHEN_BANKRUPT := ["setDifficulty"]

## Przestawianie i usuwanie budynków (tylko Godot; boty tego nie używają).
const Relocate := preload("res://sim/relocate.gd")
## Etap 6.1 (tylko Godot): region i fabuła – działają dopiero po Simulation.enable_region().
const Region := preload("res://sim/region.gd")
const Story := preload("res://sim/story.gd")
const Contracts := preload("res://sim/contracts.gd")
const Bank := preload("res://sim/bank.gd")
const Processing := preload("res://sim/processing.gd")
const Agromax := preload("res://sim/agromax.gd")
const League := preload("res://sim/league.gd")
const Manager := preload("res://sim/manager.gd")

## Wszystkie handlery (commandHandlers po Object.assign z modułami etapów 4–5.1) – budowane raz.
static var _all: Dictionary = {}


static func _fail(error: Variant, extra: Dictionary = {}) -> Dictionary:
	var out := {"ok": false, "error": error}
	J.assign(out, extra)
	return out


## Number.isInteger(n) && n > 0
static func _is_positive_int(n: Variant) -> bool:
	return J.is_number(n) and is_finite(float(n)) and floorf(float(n)) == float(n) and float(n) > 0.0


static func _mpd(data: Dictionary) -> float:
	return data.balance.time.minutesPerDay


static func _any_sick(farm: Dictionary, minute: float) -> bool:
	for c in farm.coops:
		if J.truthy(Animals.is_coop_sick(c, minute)):
			return true
	return false


static func _coop_for(farm: Dictionary, data: Dictionary, coop_id: Variant) -> Variant:
	if J.truthy(coop_id):
		return SimState.find_coop(farm, coop_id)
	for c in farm.coops:
		if J.truthy(SimState.coop_has_room(farm, c, data)):
			return c
	return null


## Pierwszy kurnik, w którym jest mniej kogutów niż `limit` (JS: farm.coops.find(...)).
static func _coop_with_roosters_below(farm: Dictionary, limit: float) -> Variant:
	for c in farm.coops:
		if float(SimState.roosters_in(farm, c.id).size()) < limit:
			return c
	return null


## Zwierzę opuszcza gospodarstwo za pieniądze (sklep, kolekcjoner, zamówienie).
static func _sell_away(state: Dictionary, data: Dictionary, farm: Dictionary, a: Dictionary, total: float, reason: String, category: String = "animals") -> void:
	SimState.remove_animal(state, data, farm, a, reason, total)
	Economy.earn(farm, total, category)
	farm.stats.animalsSold += 1.0
	Stats.record_best(state, data, farm, "priciestAnimalSold", total, a.name)
	Stats.record_best(state, data, farm, "biggestSale", total, a.name)


static func cmd_collect_eggs(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var coop_id: Variant = cmd.get("coopId")
	var coop: Variant = SimState.find_coop(farm, coop_id)
	if coop == null:
		return _fail("unknownCoop")
	var count := float(coop.nest.size())
	if count == 0.0:
		return _fail("nestEmpty")
	var by_class := {}
	for e in coop.nest:
		var cls: String = Breeds.egg_class_of(data, J.nz(e.get("breed"), "white"))
		by_class[cls] = J.nz(by_class.get(cls), 0.0) + 1.0
		farm.inventory[cls] = J.nz(farm.inventory.get(cls), 0.0) + 1.0
	coop.nest = []
	farm.stats.eggsCollected += count
	Stats.record_stat(state, data, farm, "eggsCollected", count)
	var events: Array = [{"type": "eggsCollected", "farmId": farm.id, "coopId": coop_id, "count": count, "byClass": by_class}]
	Progression.add_xp(data, farm, "eggCollected", count, events)
	Progression.mark_first(data, farm, "collectEggs", events)
	return {"ok": true, "events": events}


static func cmd_fill_feeder(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var coop_id: Variant = cmd.get("coopId")
	var bags: Variant = cmd.get("bags")
	var coop: Variant = SimState.find_coop(farm, coop_id)
	if coop == null:
		return _fail("unknownCoop")
	if bags != null and not _is_positive_int(bags):
		return _fail("badQty")
	var per_bag: float = data.balance.feed.portionsPerBag
	var fit := floorf((Animals.feeder_capacity(data, farm, coop) - coop.feeder) / per_bag + 1e-9)
	if fit <= 0.0:
		return _fail("feederFull")
	if farm.inventory.feed <= 0.0:
		return _fail("noFeed")
	var used := minf(minf(J.nz(bags, fit), fit), farm.inventory.feed)
	farm.inventory.feed -= used
	coop.feeder = J.round((coop.feeder + used * per_bag) * 100.0) / 100.0
	var events: Array = [{"type": "feederFilled", "farmId": farm.id, "coopId": coop_id, "bags": used, "portions": coop.feeder}]
	Progression.mark_first(data, farm, "fillFeeder", events)
	return {"ok": true, "events": events}


## Napełnienie poidła (woda ze studni – za darmo).
static func cmd_refill_water(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var coop_id: Variant = cmd.get("coopId")
	var coop: Variant = SimState.find_coop(farm, coop_id)
	if coop == null:
		return _fail("unknownCoop")
	if coop.water >= 0.95:
		return _fail("waterFull")
	coop.water = 1.0
	farm.stats.careTasks += 1.0
	var events: Array = [{"type": "waterRefilled", "farmId": farm.id, "coopId": coop_id}]
	Progression.add_xp(data, farm, "careTask", 1.0, events)
	return {"ok": true, "events": events}


## Sprzątanie kurnika: świeża słoma (drobny koszt).
static func cmd_clean_coop(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var coop_id: Variant = cmd.get("coopId")
	var coop: Variant = SimState.find_coop(farm, coop_id)
	if coop == null:
		return _fail("unknownCoop")
	if coop.dirt < 0.15:
		return _fail("alreadyClean")
	var cost: float = data.balance.coopCare.cleanStrawCost
	if not Economy.can_spend(data, farm, cost, {"credit": true}):
		return _fail("notEnoughCash")
	Economy.spend(farm, cost, "care")
	coop.dirt = 0.0
	farm.stats.careTasks += 1.0
	var events: Array = [{"type": "coopCleaned", "farmId": farm.id, "coopId": coop_id}]
	Progression.add_xp(data, farm, "careTask", 1.0, events)
	Progression.mark_first(data, farm, "clean", events)
	return {"ok": true, "events": events}


## Sprzedaż jajek w sklepie (zwykłe – z limitem, rasowe – osobny limit, złote – bez limitu).
static func cmd_sell(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var place: Variant = cmd.get("place", "shop") # JS: { place = 'shop' } – domyślna tylko przy braku pola
	var item: Variant = cmd.get("item")
	var qty: Variant = cmd.get("qty")
	if not J.includes(EGG_ITEMS, item):
		return FarmCommands.sell_produce(state, data, farm, {"place": place, "item": item, "qty": qty})
	if not J.eq(place, "shop"):
		return _fail("cannotSell")
	if not _is_positive_int(qty):
		return _fail("badQty")
	if J.nz(farm.inventory.get(item), 0.0) < qty:
		return _fail("notEnoughItems")
	var n: float = qty
	if item == "egg":
		var room: float = Market.shop_egg_room(state, data, farm)
		if room <= 0.0:
			return _fail("shopLimit")
		n = minf(qty, room)
		Market.record_shop_eggs(state, farm, n)
	elif item == "eggPremium":
		var by_farm: Variant = state.market.shop.get("premiumByFarm")
		var sold: float = J.nz(by_farm.get(farm.id) if by_farm != null else null, 0.0)
		var room: float = data.balance.shop.premiumEggDailyLimit - sold
		if room <= 0.0:
			return _fail("shopLimit")
		n = minf(qty, room)
		state.market.shop["premiumByFarm"] = J.merged(J.nz(by_farm, {}), {farm.id: sold + n})
	var total := Economy.round_money(Economy.get_price(state, data, "shop", item, farm.id, "sell") * n)
	farm.inventory[item] -= n
	Economy.earn(farm, total, "eggs")
	farm.stats.eggsSoldShop += n
	Stats.record_stat(state, data, farm, "soldShop", n)
	Stats.record_stat(state, data, farm, "eggRevenue", total)
	Stats.record_best(state, data, farm, "biggestSale", total, "jajka u Krysi")
	if _any_sick(farm, state.time.minute):
		farm.reputation = maxf(0.0, farm.reputation + data.balance.reputation.sickSalePerEgg * n)
	var events: Array = [{"type": "sold", "farmId": farm.id, "place": "shop", "item": item, "qty": n, "total": total, "limited": n < qty}]
	Progression.add_xp(data, farm, "eggSoldShop", n, events)
	Progression.mark_first(data, farm, "sellShop", events)
	return {"ok": true, "events": events}


static func cmd_buy(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var item: Variant = cmd.get("item")
	var qty: Variant = cmd.get("qty")
	# wyposażenie (kombinezon, konewka, podkurzacz…) to nie towar do magazynu
	var item_def: Variant = data.items.get(item)
	if item_def != null and J.eq(item_def.get("kind"), "farmUpgrade"):
		return _handlers_all()["buyUpgrade"].call(state, data, farm, cmd)
	if not J.eq(item, "feed") or J.eq(cmd.get("place"), "town"):
		return FarmCommands.buy_supplies(state, data, farm, cmd)
	if not J.eq(item, "feed"):
		return _fail("cannotBuy")
	if not _is_positive_int(qty):
		return _fail("badQty")
	var total := Economy.round_money(Economy.get_price(state, data, "shop", item, farm.id, "buy") * qty)
	if not Economy.can_spend(data, farm, total, {"credit": true}):
		return _fail("notEnoughCash", {"needed": total})
	Economy.spend(farm, total, "feed")
	farm.inventory.feed += qty
	farm.stats.feedBought += qty
	return {"ok": true, "events": [{"type": "bought", "farmId": farm.id, "item": item, "qty": qty, "total": total, "credit": farm.cash < 0.0}]}


static func cmd_buy_hen(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var coop_id: Variant = cmd.get("coopId")
	var coop: Variant = _coop_for(farm, data, coop_id)
	if coop == null:
		return _fail("unknownCoop" if J.truthy(coop_id) else "coopFull")
	if not J.truthy(SimState.coop_has_room(farm, coop, data)):
		return _fail("coopFull")
	var price: float = Economy.get_price(state, data, "shop", "hen", farm.id, "buy")
	if not Economy.can_spend(data, farm, price):
		return _fail("notEnoughCash", {"needed": price})
	Economy.spend(farm, price, "animals")
	farm.stats.hensBought += 1.0
	var hen: Dictionary = SimState.create_animal(state, data, farm, coop.id, {"origin": "shop"})
	var events: Array = [{"type": "henBought", "farmId": farm.id, "henId": hen.id, "coopId": coop.id, "price": price}]
	Progression.add_xp(data, farm, "henBought", 1.0, events)
	Progression.mark_first(data, farm, "buyHen", events)
	return {"ok": true, "events": events}


## Kogut: nie zajmuje miejsca (własna grzęda), maks. 2 na kurnik.
static func cmd_buy_rooster(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var coop_id: Variant = cmd.get("coopId")
	if not J.truthy(Progression.is_unlocked(data, farm, "rooster")):
		return _fail("locked")
	var max_v: float = data.balance.hens.maxRoostersPerCoop
	var coop: Variant = null
	if J.truthy(coop_id):
		coop = SimState.find_coop(farm, coop_id)
	else:
		coop = _coop_with_roosters_below(farm, 1.0) # JS: roostersIn(...).length === 0
		if coop == null:
			coop = _coop_with_roosters_below(farm, max_v)
	if coop == null:
		return _fail("unknownCoop" if J.truthy(coop_id) else "roosterExists")
	if float(SimState.roosters_in(farm, coop.id).size()) >= max_v:
		return _fail("roosterExists")
	var price: float = Economy.get_price(state, data, "shop", "rooster", farm.id, "buy")
	if not Economy.can_spend(data, farm, price):
		return _fail("notEnoughCash", {"needed": price})
	Economy.spend(farm, price, "animals")
	var r: Dictionary = SimState.create_animal(state, data, farm, coop.id, {"sex": "rooster", "origin": "shop"})
	var events: Array = [{"type": "henBought", "farmId": farm.id, "henId": r.id, "coopId": coop.id, "price": price, "rooster": true}]
	Progression.mark_first(data, farm, "buyRooster", events)
	return {"ok": true, "events": events}


## Sprzedaż zwierzęcia w sklepie (stara kura na rosół, kogut, pisklę).
static func cmd_sell_animal(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var a: Variant = SimState.find_animal(farm, cmd.get("animalId"))
	if a == null:
		return _fail("unknownAnimal")
	if J.eq(a.get("activity"), "roof") or J.truthy(a.get("brood")):
		return _fail("animalBusy")
	var item := "chick" if J.eq(a.stage, "chick") else ("rooster" if J.eq(a.sex, "rooster") else "oldHen")
	var total: float = Economy.get_price(state, data, "shop", item, farm.id, "sell")
	_sell_away(state, data, farm, a, total, "sold")
	return {"ok": true, "events": [{"type": "animalSold", "farmId": farm.id, "animalId": a.id, "name": a.name, "item": item, "total": total, "old": Animals.is_old(data, a)}]}


## Przeniesienie zwierzęcia do innego kurnika.
static func cmd_move_animal(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var animal_id: Variant = cmd.get("animalId")
	var coop_id: Variant = cmd.get("coopId")
	var a: Variant = SimState.find_animal(farm, animal_id)
	var coop: Variant = SimState.find_coop(farm, coop_id)
	if a == null or coop == null:
		return _fail("unknownAnimal" if a == null else "unknownCoop")
	if J.truthy(a.get("brood")) or J.eq(a.get("activity"), "roof"):
		return _fail("animalBusy")
	if J.eq(a.sex, "hen") and J.eq(a.stage, "adult") and not J.truthy(SimState.coop_has_room(farm, coop, data)):
		return _fail("coopFull")
	if J.eq(a.sex, "rooster") and float(SimState.roosters_in(farm, coop.id).size()) >= data.balance.hens.maxRoostersPerCoop:
		return _fail("roosterExists")
	a["coopId"] = coop.id
	a["motherId"] = null
	return {"ok": true, "events": [{"type": "animalMoved", "farmId": farm.id, "animalId": animal_id, "coopId": coop_id}]}


static func cmd_buy_upgrade(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var item: Variant = cmd.get("item")
	var coop_id: Variant = cmd.get("coopId")
	var def: Variant = data.items.get(item)
	if def == null or not J.truthy(def.get("kind")):
		return _fail("cannotBuy")
	if not J.truthy(Progression.is_unlocked(data, farm, def.get("unlock"))):
		return _fail("locked")
	var price: float = Economy.get_price(state, data, "shop", item, farm.id, "buy")
	if def.kind == "farmUpgrade" and J.truthy(farm.upgrades.get(item)):
		return _fail("alreadyOwned")
	var coop: Variant = null
	if def.kind == "coopUpgrade":
		coop = SimState.find_coop(farm, coop_id)
		if coop == null:
			return _fail("unknownCoop")
		if J.truthy(coop.get("insulated")):
			return _fail("alreadyOwned")
	if def.kind == "timed" and farm.vaccinatedUntil > state.time.minute + _mpd(data):
		return _fail("alreadyOwned")
	if not Economy.can_spend(data, farm, price):
		return _fail("notEnoughCash", {"needed": price})
	Economy.spend(farm, price, "upgrades")
	if def.kind == "farmUpgrade":
		farm.upgrades[item] = true
	if def.kind == "coopUpgrade":
		coop["insulated"] = true
	if J.eq(item, "vaccination"):
		farm["vaccinatedUntil"] = state.time.minute + data.balance.time.daysPerSeason * 4.0 * _mpd(data)
		for c in farm.coops:
			if c.sickUntil > state.time.minute:
				c["sickUntil"] = state.time.minute + _mpd(data)
	var events: Array = [{"type": "upgradeBought", "farmId": farm.id, "item": item, "coopId": coop.id if coop != null else null, "price": price}]
	Progression.add_xp(data, farm, "upgradeBought", 1.0, events)
	return {"ok": true, "events": events}


static func cmd_candle_eggs(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var coop_id: Variant = cmd.get("coopId")
	if not J.truthy(farm.upgrades.get("candler")):
		return _fail("noCandler")
	var coop: Variant = SimState.find_coop(farm, coop_id)
	if coop == null:
		return _fail("unknownCoop")
	if coop.nest.size() == 0:
		return _fail("nestEmpty")
	for e in coop.nest:
		e["candled"] = true
	var fertile: Array = coop.nest.filter(func(e): return J.truthy(e.get("fertile")))
	Stats.record_stat(state, data, farm, "eggsCandled", float(coop.nest.size()))
	Stats.record_stat(state, data, farm, "eggsFertileFound", float(fertile.size()))
	# „Oko hodowcy”: ile zapłodnionych jajek ma rasowych rodziców
	var pedigree: Variant = null
	if Params.param(data, farm, "candleBreedInfo", 0.0) >= 1.0:
		pedigree = float(fertile.filter(func(e): return Breeds.rarity_rank(data, e.get("breed")) >= 1.0 or Breeds.rarity_rank(data, J.nz(e.get("sire"), "white")) >= 1.0).size())
	var events: Array = [{"type": "eggsCandled", "farmId": farm.id, "coopId": coop_id, "total": float(coop.nest.size()), "fertile": float(fertile.size()), "pedigree": pedigree}]
	Progression.mark_first(data, farm, "candle", events)
	return {"ok": true, "events": events}


static func cmd_set_for_hatching(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var coop_id: Variant = cmd.get("coopId")
	var target: Variant = cmd.get("target")
	var hen_id: Variant = cmd.get("henId")
	var coop: Variant = SimState.find_coop(farm, coop_id)
	if coop == null:
		return _fail("unknownCoop")
	if coop.nest.size() == 0:
		return _fail("nestEmpty")
	# pisklęta kiedyś dorosną – musi być dla nich miejsce
	if Animals.nursery_room(data, farm, coop) < 1.0:
		return _fail("noRoomForChicks")
	var h: Dictionary = data.balance.hatching
	if J.eq(target, "incubator"):
		if not J.truthy(farm.upgrades.get("incubator")):
			return _fail("noIncubator")
		var inc: Dictionary = farm.incubator
		var room: float = h.incubatorCapacity - float(inc.eggs.size())
		if room <= 0.0:
			return _fail("incubatorFull")
		var eggs: Array = Animals.take_eggs_for_brooding(coop, minf(room, maxf(1.0, floorf(Animals.nursery_room(data, farm, coop) * 2.0))))
		if eggs.size() == 0:
			return _fail("noFertileEggs")
		if inc.eggs.size() == 0:
			inc["hatchAt"] = state.time.minute + h.days * _mpd(data)
		inc.eggs.append_array(eggs)
		return {"ok": true, "events": [{"type": "eggsToHatch", "farmId": farm.id, "coopId": coop_id, "target": target, "count": float(eggs.size())}]}
	if J.eq(target, "broody"):
		var hen: Variant = null
		if J.truthy(hen_id):
			hen = SimState.find_animal(farm, hen_id)
		else:
			hen = J.find(farm.animals, func(a): return J.eq(a.coopId, coop_id) and J.truthy(a.get("brood")) and a.brood.eggs.size() == 0)
			if hen == null:
				hen = J.find(farm.animals, func(a): return J.eq(a.coopId, coop_id) and J.eq(a.stage, "adult") and J.eq(a.sex, "hen") and not J.truthy(a.get("brood")) and not J.eq(a.get("activity"), "roof"))
		if hen == null or not J.eq(hen.sex, "hen") or not J.eq(hen.stage, "adult"):
			return _fail("noBroodyHen")
		if J.truthy(hen.get("brood")) and hen.brood.eggs.size() > 0:
			return _fail("henBusy")
		var eggs: Array = Animals.take_eggs_for_brooding(coop, minf(Animals.max_brood_eggs(data, farm), maxf(1.0, floorf(Animals.nursery_room(data, farm, coop) * 2.0))))
		if eggs.size() == 0:
			return _fail("noFertileEggs")
		Animals.start_brood(state, data, hen, eggs)
		return {"ok": true, "events": [{"type": "eggsToHatch", "farmId": farm.id, "coopId": coop_id, "target": target, "henId": hen.id, "count": float(eggs.size())}]}
	return _fail("badCommand")


static func cmd_upgrade_coop(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var coop_id: Variant = cmd.get("coopId")
	var coop: Variant = SimState.find_coop(farm, coop_id)
	if coop == null:
		return _fail("unknownCoop")
	var next: Variant = J.at(data.buildings.coop.levels, int(coop.level))
	if next == null:
		return _fail("maxLevel")
	if not J.truthy(Progression.is_unlocked(data, farm, next.get("unlock"))):
		return _fail("locked")
	var place: Dictionary = Land.can_place(state, data, farm, {"plotId": coop.plotId, "x": coop.x, "z": coop.z, "rot": coop.rot, "level": coop.level + 1.0, "ignoreCoopId": coop.id})
	if not J.truthy(place.get("ok")):
		return _fail("notYourPlot" if J.eq(place.get("reason"), "notYourPlot") else "noSpace")
	var price := Economy.build_price(data, farm, next.cost)
	if not Economy.can_spend(data, farm, price):
		return _fail("notEnoughCash", {"needed": price})
	Economy.spend(farm, price, "build")
	coop.level += 1.0
	var events: Array = [{"type": "coopUpgraded", "farmId": farm.id, "coopId": coop_id, "level": coop.level, "price": price}]
	Progression.add_xp(data, farm, "coopUpgraded", 1.0, events)
	Progression.mark_first(data, farm, "upgradeCoop", events)
	return {"ok": true, "events": events}


## Nowy kurnik na siatce: działka, środek (x, z), obrót rot (0–3).
static func cmd_build_coop(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var plot_id: Variant = cmd.get("plotId")
	var x: Variant = cmd.get("x")
	var z: Variant = cmd.get("z")
	var rot: Variant = cmd.get("rot", 0.0) # JS: rot = 0 – domyślna tylko przy braku pola
	var b: Dictionary = data.buildings.coop
	# pierwszy kurnik daje szczebel „Drób: Kurnik”, kolejne – „Drób: Wylęg” (etap 5)
	if not J.truthy(Progression.is_unlocked(data, farm, b.unlock if farm.coops.size() > 0 else "coop")):
		return _fail("locked")
	var grid: float = data.balance.land.grid
	var sx := J.round(x / grid) * grid
	var sz := J.round(z / grid) * grid
	var place: Dictionary = Land.can_place(state, data, farm, {"plotId": plot_id, "x": sx, "z": sz, "rot": rot, "level": 1.0})
	if not J.truthy(place.get("ok")):
		return _fail(place.reason)
	var price := Economy.build_price(data, farm, b.buildCost)
	if not Economy.can_spend(data, farm, price):
		return _fail("notEnoughCash", {"needed": price})
	Economy.spend(farm, price, "build")
	var coop: Dictionary = SimState.create_coop(state, plot_id, sx, sz, fmod(fmod(rot, 4.0) + 4.0, 4.0))
	farm.coops.append(coop)
	var events: Array = [{"type": "coopBuilt", "farmId": farm.id, "coopId": coop.id, "plotId": plot_id, "price": price}]
	Progression.add_xp(data, farm, "coopBuilt", 1.0, events)
	Progression.mark_first(data, farm, "buildCoop", events)
	return {"ok": true, "events": events}


## Zakup wolnej działki po cenie z cennika (gdy nie jest na licytacji).
static func cmd_buy_plot(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var plot_id: Variant = cmd.get("plotId")
	if not J.truthy(Progression.is_unlocked(data, farm, "land")):
		return _fail("locked")
	var plot: Variant = Land.plot_def(data, plot_id)
	if plot == null or J.truthy(plot.get("home")):
		return _fail("badSlot")
	if J.truthy(Land.plot_owner(state, plot_id)):
		return _fail("plotTaken")
	var auction: Variant = state.land.get("auction")
	if auction != null and J.eq(auction.get("plotId"), plot_id):
		return _fail("plotInAuction")
	var price: float = Land.plot_price(data, plot_id)
	if not Economy.can_spend(data, farm, price):
		return _fail("notEnoughCash", {"needed": price})
	Economy.spend(farm, price, "land")
	state.land.owners[plot_id] = farm.id
	var events: Array = [{"type": "plotBought", "farmId": farm.id, "plotId": plot_id, "price": price, "name": plot.get("name")}]
	Progression.add_xp(data, farm, "plotBought", 1.0, events)
	Progression.mark_first(data, farm, "plot", events)
	return {"ok": true, "events": events}


## Oferta na licytacji działki (jawna, rosnąca).
static func cmd_place_bid(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var plot_id: Variant = cmd.get("plotId")
	var amount: Variant = cmd.get("amount")
	if not J.truthy(Progression.is_unlocked(data, farm, "land")):
		return _fail("locked")
	var a: Variant = state.land.get("auction")
	if a == null or not J.eq(a.get("plotId"), plot_id):
		return _fail("noAuction")
	# JS: !(amount >= min) – brak kwoty (undefined) też odpada
	if not (J.is_number(amount) and amount >= Land.auction_min_bid(state, data)):
		return _fail("bidTooLow", {"needed": Land.auction_min_bid(state, data)})
	if farm.cash < amount:
		return _fail("notEnoughCash", {"needed": amount})
	a.bids[farm.id] = J.round(amount)
	return {"ok": true, "events": [{"type": "bidPlaced", "farmId": farm.id, "plotId": plot_id, "amount": a.bids[farm.id]}]}


static func _find_order(state: Dictionary, order_id: Variant) -> Variant:
	for x in state.orders.active:
		if J.eq(x.id, order_id):
			return x
	return null


static func cmd_accept_order(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var order_id: Variant = cmd.get("orderId")
	var o: Variant = _find_order(state, order_id)
	if o == null:
		return _fail("unknownOrder")
	if J.eq(o.get("notFor"), farm.id):
		return _fail("orderNotForYou")
	if J.truthy(o.get("takenBy")):
		return _fail("orderTaken")
	var taken := 0.0
	for x in state.orders.active:
		if J.eq(x.get("takenBy"), farm.id):
			taken += 1.0
	if taken >= data.balance.orders.maxTakenPerFarm:
		return _fail("tooManyOrders")
	if J.truthy(o.get("service")):
		# usługa: zadania trafiają do naszej kolejki prac, ale dotyczą zagonów zleceniodawcy
		if not J.truthy(Orders.can_fulfill(data, farm, o)):
			return _fail("noTool")
		var owner: Variant = SimState.find_farm(state, o.serviceFor)
		for bed_id in o.bedIds:
			Work.enqueue_task(state, data, farm, {"action": o.service, "method": "machine", "bedId": bed_id, "targetFarmId": o.serviceFor, "service": o.id, "bed": Fields.find_bed(owner, bed_id)})
	o["takenBy"] = farm.id
	return {"ok": true, "events": [{"type": "orderAccepted", "farmId": farm.id, "orderId": order_id, "client": o.get("client")}]}


## Realizacja zamówienia: oddajemy jajka/zwierzęta, dostajemy zapłatę, PD i reputację.
static func cmd_fulfill_order(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var order_id: Variant = cmd.get("orderId")
	var o: Variant = _find_order(state, order_id)
	if o == null:
		return _fail("unknownOrder")
	if J.eq(o.get("notFor"), farm.id):
		return _fail("orderNotForYou")
	if J.truthy(o.get("takenBy")) and not J.eq(o.takenBy, farm.id):
		return _fail("orderTaken")
	if J.truthy(o.get("subscription")) or J.truthy(o.get("service")):
		return _fail("orderInProgress")
	if not J.truthy(Orders.can_fulfill(data, farm, o)):
		return _fail("notEnoughItems")
	if J.includes(Orders.PRODUCE_ITEMS, o.item):
		Orders.take_produce(farm, o.item, o.qty)
		Economy.earn(farm, o.total, "orders")
		FarmCommands.note_sold(data, farm, o.item, o.qty)
		if o.item == "milk":
			Stats.record_stat(state, data, farm, "milkSold", o.qty)
			farm.stats["milkSold"] = J.round((J.nz(farm.stats.get("milkSold"), 0.0) + o.qty) * 10.0) / 10.0
		var done_events: Array = []
		Orders.complete_order(state, data, farm, o, done_events)
		return {"ok": true, "events": done_events}
	if J.includes(EGG_ITEMS, o.item):
		farm.inventory[o.item] -= o.qty
		Stats.record_stat(state, data, farm, "soldOrders", o.qty)
		Stats.record_stat(state, data, farm, "eggRevenue", o.total)
		Economy.earn(farm, o.total, "orders")
	elif J.includes(Orders.LIVESTOCK_ORDER_ITEMS, o.item):
		# króliki i tuczniki z farm.livestock (etap 5)
		for a in Orders.animals_for_order(data, farm, o).slice(0, int(o.qty)):
			if J.eq(a.get("species"), "rabbit"):
				Rabbits.remove_rabbit(state, data, farm, a, "sold", o.unitPrice)
			else:
				Livestock.remove_beast(state, data, farm, a, "sold", o.unitPrice)
		Economy.earn(farm, o.total, "orders")
		farm.stats.animalsSold += o.qty
		if o.item == "rabbit":
			farm.stats["rabbitsSold"] = J.nz(farm.stats.get("rabbitsSold"), 0.0) + o.qty
		if o.item == "fattener":
			farm.stats["pigsSold"] = J.nz(farm.stats.get("pigsSold"), 0.0) + o.qty
	else:
		var list: Array = Orders.animals_for_order(data, farm, o).slice(0, int(o.qty))
		for a in list:
			_sell_away(state, data, farm, a, o.unitPrice, "order", "orders")
	state.orders.active = state.orders.active.filter(func(x): return not is_same(x, o))
	farm.reputation = minf(100.0, farm.reputation + o.rep + data.balance.reputation.orderDone)
	farm.stats.ordersDone += 1.0
	Stats.record_stat(state, data, farm, "ordersDone")
	Stats.record_stat(state, data, farm, "villageActivity")
	Stats.record_best(state, data, farm, "biggestSale", o.total, o.client)
	var events: Array = [{"type": "orderDone", "farmId": farm.id, "orderId": order_id, "client": o.client, "total": o.total, "item": o.item, "qty": o.qty}]
	Progression.add_xp(data, farm, "orderDone", 1.0, events)
	Progression.mark_first(data, farm, "order", events)
	return {"ok": true, "events": events}


## Handel z kolekcjonerem (tylko w dniu jego wizyty).
static func cmd_collector_trade(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var event_id: Variant = cmd.get("eventId")
	var action: Variant = cmd.get("action")
	var coop_id: Variant = cmd.get("coopId")
	var act: Variant = J.find(state.events.active, func(a): return J.eq(a.id, event_id) and J.eq(a.defId, "collector"))
	if act == null:
		return _fail("noCollector")
	var cfg: Dictionary = data.balance.collector
	var events: Array = []
	if J.eq(action, "buy"):
		var offer_id: Variant = cmd.get("offerId")
		var offer: Variant = J.find(act.offers, func(o): return J.eq(o.id, offer_id) and not J.truthy(o.get("sold")))
		if offer == null:
			return _fail("offerGone")
		var coop: Variant = null
		if J.eq(offer.sex, "hen"):
			coop = _coop_for(farm, data, coop_id)
		elif J.truthy(coop_id):
			coop = SimState.find_coop(farm, coop_id)
		else:
			coop = _coop_with_roosters_below(farm, data.balance.hens.maxRoostersPerCoop)
		if coop == null:
			return _fail("coopFull" if J.eq(offer.sex, "hen") else "roosterExists")
		if not Economy.can_spend(data, farm, offer.price):
			return _fail("notEnoughCash", {"needed": offer.price})
		Economy.spend(farm, offer.price, "animals")
		offer["sold"] = true
		var a: Dictionary = SimState.create_animal(state, data, farm, coop.id, {"sex": offer.sex, "breed": offer.breed, "origin": "collector"})
		events.append({"type": "collectorBought", "farmId": farm.id, "animalId": a.id, "breed": a.breed, "price": offer.price, "coopId": coop.id})
	elif J.eq(action, "sellAnimal"):
		var a: Variant = SimState.find_animal(farm, cmd.get("animalId"))
		if a == null or not J.eq(a.stage, "adult"):
			return _fail("unknownAnimal")
		if J.truthy(a.get("brood")) or J.eq(a.get("activity"), "roof"):
			return _fail("animalBusy")
		var by_sex: Variant = cfg.buys.get(a.sex)
		var price: Variant = by_sex.get(Breeds.rarity_of(data, a.breed)) if by_sex is Dictionary else null
		price = J.nz(price, 0.0)
		if not J.truthy(price):
			return _fail("collectorNotInterested")
		_sell_away(state, data, farm, a, price, "collector")
		events.append({"type": "collectorSold", "farmId": farm.id, "name": a.name, "breed": a.breed, "total": price})
	elif J.eq(action, "sellEggs"):
		var item: Variant = cmd.get("item")
		var qty: Variant = cmd.get("qty")
		var price: Variant = cfg.buys.get(item)
		# (towar bez liczbowej ceny – np. „hen” – w JS dałby NaN; tu odpada jak badQty)
		if not J.truthy(price) or not J.is_number(price) or not _is_positive_int(qty):
			return _fail("badQty")
		if J.nz(farm.inventory.get(item), 0.0) < qty:
			return _fail("notEnoughItems")
		var total := Economy.round_money(price * qty)
		farm.inventory[item] -= qty
		Economy.earn(farm, total, "eggs")
		Stats.record_stat(state, data, farm, "soldCollector", qty)
		Stats.record_stat(state, data, farm, "eggRevenue", total)
		Stats.record_best(state, data, farm, "biggestSale", total, "jajka dla kolekcjonera")
		events.append({"type": "sold", "farmId": farm.id, "place": "collector", "item": item, "qty": qty, "total": total})
	else:
		return _fail("badCommand")
	Progression.add_xp(data, farm, "collectorTrade", 1.0, events)
	return {"ok": true, "events": events}


static func cmd_learn_skill(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var skill_id: Variant = cmd.get("skillId")
	var check: Dictionary = Progression.can_learn_skill(data, farm, skill_id)
	if not J.truthy(check.get("ok")):
		return _fail(check.reason)
	var node: Dictionary = Progression.skill_node(data, skill_id)
	farm.skillPoints -= node.cost
	farm.skills.append(skill_id)
	return {"ok": true, "events": [{"type": "skillLearned", "farmId": farm.id, "skillId": skill_id, "name": node.name}]}


## Etap 5: kupno szczebla drzewka rozwoju (punkty rozwoju + złotówki).
static func cmd_buy_rung(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var rung_id: Variant = cmd.get("rungId")
	var check: Dictionary = Progression.can_buy_rung(data, farm, rung_id)
	if not J.truthy(check.get("ok")):
		return _fail(check.reason)
	var r: Dictionary = Progression.rung_def(data, rung_id)
	if J.truthy(Scenarios.scenario_forbids_branch(state, data, r.branch.id)):
		return _fail("scenarioRule")
	if J.truthy(r.get("cash")):
		Economy.spend(farm, r.cash, "build")
	farm.development.points -= J.nz(r.get("points"), 1.0)
	farm.development.owned.append(rung_id)
	var unlocks: Array = J.nz(r.get("unlocks"), []).duplicate()
	return {"ok": true, "events": [{"type": "rungBought", "farmId": farm.id, "rungId": rung_id, "branch": r.branch.id, "name": r.get("name"), "unlocks": unlocks}]}


## Spłata długu w scenariuszu (wcześniej niż rata).
static func cmd_pay_debt(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var r: Dictionary = Scenarios.pay_debt(state, data, farm, cmd.get("amount"))
	if J.truthy(r.get("error")):
		return _fail(r.error)
	return {"ok": true, "events": [{"type": "debtPaid", "farmId": farm.id, "amount": r.get("paid"), "left": r.get("left")}]}


static func cmd_event_choice(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var events: Array = []
	var r: Dictionary = Events.resolve_event(state, data, farm, cmd.get("eventId"), cmd.get("choice"), events)
	return {"ok": true, "events": events} if J.truthy(r.get("ok")) else r


static func cmd_set_difficulty(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var level: Variant = cmd.get("level")
	if not J.eq(farm.ownerType, "player"):
		return _fail("notAllowed")
	var next: Dictionary = Params.resolve_difficulty(data, level)
	if not J.eq(next.level, level):
		return _fail("badCommand")
	if next.rank >= state.settings.difficulty.rank:
		return _fail("onlyEasier")
	state.settings["difficulty"] = next
	if J.truthy(farm.get("bankrupt")) and not J.truthy(next.params.get("bankruptcyDays")):
		farm["bankrupt"] = false
		farm["negativeDays"] = 0.0
	return {"ok": true, "events": [{"type": "difficultyChanged", "level": level}]}


## etap 5.1: obchód gospodarza – proste czynności jednym kliknięciem (każda przez apply_command, z byRound)
static func _cmd_farm_round(state: Dictionary, data: Dictionary, farm: Dictionary, _cmd: Dictionary) -> Variant:
	return Automation.run_farm_round(state, data, farm, func(c): return apply_command(state, data, c), Helpers.feed_plan)


## JS: export const commandHandlers = { collectEggs, fillFeeder, refillWater, cleanCoop, sell, buy, buyHen, buyRooster, sellAnimal, moveAnimal, buyUpgrade, candleEggs, setForHatching, upgradeCoop, buildCoop, buyPlot, placeBid, acceptOrder, fulfillOrder, collectorTrade, learnSkill, buyRung, payDebt, eventChoice, setDifficulty }
## Jak w JS (Object.assign po definicji) zwraca też handlery z modułów etapów 4–5.1 i farmRound.
static func handlers() -> Dictionary:
	return _handlers_all()


static func _handlers_all() -> Dictionary:
	if not _all.is_empty():
		return _all
	var h := {
		"collectEggs": cmd_collect_eggs,
		"fillFeeder": cmd_fill_feeder,
		"refillWater": cmd_refill_water,
		"cleanCoop": cmd_clean_coop,
		"sell": cmd_sell,
		"buy": cmd_buy,
		"buyHen": cmd_buy_hen,
		"buyRooster": cmd_buy_rooster,
		"sellAnimal": cmd_sell_animal,
		"moveAnimal": cmd_move_animal,
		"buyUpgrade": cmd_buy_upgrade,
		"candleEggs": cmd_candle_eggs,
		"setForHatching": cmd_set_for_hatching,
		"upgradeCoop": cmd_upgrade_coop,
		"buildCoop": cmd_build_coop,
		"buyPlot": cmd_buy_plot,
		"placeBid": cmd_place_bid,
		"acceptOrder": cmd_accept_order,
		"fulfillOrder": cmd_fulfill_order,
		"collectorTrade": cmd_collector_trade,
		"learnSkill": cmd_learn_skill,
		"buyRung": cmd_buy_rung,
		"payDebt": cmd_pay_debt,
		"eventChoice": cmd_event_choice,
		"setDifficulty": cmd_set_difficulty,
	}
	# etap 5.1: handel (skup, stragan każdego towaru, automatyczna sprzedaż) – trade.js
	# (JS: Object.assign(commandHandlers, farmingHandlers, branchHandlers, holdingHandlers, tradeHandlers, automationHandlers))
	for mod in [FarmCommands.handlers(), BranchCommands.handlers(), Holding.handlers(), Trade.handlers(), Automation.handlers(), Relocate.handlers(), Region.handlers(), Story.handlers(), Contracts.handlers(), Bank.handlers(), Processing.handlers(), Agromax.handlers(), League.handlers(), Manager.handlers()]:
		J.assign(h, mod)
	h["farmRound"] = _cmd_farm_round
	_all = h
	return _all


## JS: applyCommand(state, data, command)
static func apply_command(state: Dictionary, data: Dictionary, command) -> Variant:
	if command == null or typeof(command) != TYPE_DICTIONARY or typeof(command.get("type")) != TYPE_STRING:
		return _fail("badCommand")
	var handler: Variant = _handlers_all().get(command.type)
	if handler == null:
		return _fail("unknownCommand")
	var farm: Variant = SimState.find_farm(state, command.get("farmId"))
	if farm == null:
		return _fail("unknownFarm")
	if J.truthy(farm.get("bankrupt")) and not ALLOWED_WHEN_BANKRUPT.has(command.type):
		return _fail("bankrupt")
	var result: Dictionary = handler.call(state, data, farm, command)
	var ok := J.truthy(result.get("ok"))
	if ok and J.truthy(command.get("byHelper")):
		for e in result.events:
			e["byHelper"] = true
	if ok and J.truthy(command.get("byManager")):
		for e in result.events:
			e["byManager"] = true # etap 7.3: o pracy zarządcy mówi jego raport, nie osobne dymki
	if ok:
		Automation.count_action(state, data, farm, command) # pomiar: rutyna vs decyzje (automation.js)
		var helpers: Variant = farm.get("helpers")
		if helpers != null and helpers.size() > 0 and not J.truthy(command.get("byHelper")) and not J.truthy(command.get("byMachine")) and not J.truthy(command.get("byRound")):
			Helpers.sync_helper_places(data, farm)
	return result
