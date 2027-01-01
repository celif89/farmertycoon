class_name FarmCommands
extends RefCounted
## Polecenia etapu 4: pole, łąka, magazyny, obora, chlewik, maszyny, miasteczko, pomocnicy.
## Te same zasady co w src/sim/commands.js: handler(state, data, farm, cmd) → { ok, events } | { ok: false, error }.
## Odpowiednik src/sim/farming/commands.js (obiekt farmingHandlers → handlers()).

const BUILD_KINDS := ["cowshed", "pigsty", "barn", "granary", "cellar"]


static func _fail(error, extra: Dictionary = {}) -> Dictionary:
	return J.merged({"ok": false, "error": error}, extra)


## Number.isInteger(n) && n > 0
static func _is_positive_int(n) -> bool:
	if not J.is_number(n):
		return false
	var f := float(n)
	return not is_nan(f) and not is_inf(f) and floorf(f) == f and f > 0.0


## Gatunek zwierząt budynku (buildings.json → species): cow, pig, rabbit albo undefined.
static func _species_of(data: Dictionary, type) -> Variant:
	var def: Variant = data.buildings.get(type) if type != null else null
	return def.get("species") if def != null else null


static func _can_build_kind(data: Dictionary, kind) -> bool:
	if J.includes(BUILD_KINDS, kind):
		return true
	var def: Variant = data.buildings.get(kind) if kind != null else null
	return def != null and J.truthy(def.get("buildable"))


## Liczba z polecenia: brak pola → NaN (jak undefined w JS), null → 0.
static func _arg_num(cmd: Dictionary, key: String) -> float:
	return J.num(cmd.get(key, NAN))


## Ile grządek w ogródku (bez szklarni i zagonków startowych).
static func garden_bed_count(farm) -> Variant:
	var n := 0.0
	var beds: Variant = farm.get("beds")
	if beds != null:
		for b in beds:
			if J.truthy(b.get("garden")) and not J.truthy(b.get("cover")) and not J.truthy(b.get("patch")):
				n += 1.0
	return n


## Limit grządek: największy z odblokowanych progów (crops.json → garden.maxBeds).
static func garden_bed_limit(data: Dictionary, farm) -> Variant:
	var n := 0.0
	for e in J.entries(data.crops.garden.maxBeds):
		if e[0] != "potatoPatch" and Progression.is_unlocked(data, farm, e[0]):
			n = maxf(n, e[1])
	return J.round(Params.param(data, farm, "gardenBeds", n))


## Po postawieniu budynku: szklarnia dostaje grządki pod folią (etap 5).
static func _on_built(state: Dictionary, data: Dictionary, farm: Dictionary, b: Dictionary, events: Array) -> void:
	var lvl: Dictionary = data.buildings[b.type].levels[int(b.level - 1.0)]
	var beds: Variant = lvl.get("beds")
	if beds != null:
		for xz in beds:
			var pp: Array = Land.rotate_point(xz[0], xz[1], b.rot)
			farm.beds.append(Fields.create_bed(state, data, b.plotId, b.x + pp[0], b.z + pp[1], {"garden": true, "cover": b.id}))
	if beds != null:
		Progression.mark_first(data, farm, "greenhouse", events)


static func _learn(data: Dictionary, farm: Dictionary, cmd: Dictionary, area: String) -> void:
	if J.truthy(cmd.get("byHelper")) and J.truthy(cmd.get("helperName")):
		Helpers.helper_learn(data, farm, cmd.helperName, area)


## JS: export const farmingHandlers = { … }
static func handlers() -> Dictionary:
	return {
		"buildBed": cmd_build_bed,
		"layoutField": cmd_layout_field,
		"removeBed": cmd_remove_bed,
		"fieldWork": cmd_field_work,
		"cancelWork": cmd_cancel_work,
		"setMeadow": cmd_set_meadow,
		"mow": cmd_mow,
		"build": cmd_build,
		"upgradeBuilding": cmd_upgrade_building,
		"buyLivestock": cmd_buy_livestock,
		"sellLivestock": cmd_sell_livestock,
		"moveLivestock": cmd_move_livestock,
		"feedTrough": cmd_feed_trough,
		"waterBuilding": cmd_water_building,
		"cleanBuilding": cmd_clean_building,
		"milk": cmd_milk,
		"breedAnimal": cmd_breed_animal,
		"setDairyReserve": cmd_set_dairy_reserve,
		"vetLivestock": cmd_vet_livestock,
		"millFeed": cmd_mill_feed,
		"buyMachine": cmd_buy_machine,
		"repairTractor": cmd_repair_tractor,
		"rentCombine": cmd_rent_combine,
		"hireHelper": cmd_hire_helper,
		"fireHelper": cmd_fire_helper,
		"setHelperTasks": cmd_set_helper_tasks,
		"setHelperWage": cmd_set_helper_wage,
		"buyInsurance": cmd_buy_insurance,
	}


# ---------- pole ----------
## Nowy zagon na siatce (8×8 m) albo grządka w ogródku (garden: true, 2×2 m) na własnej działce.
static func cmd_build_bed(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var plot_id: Variant = cmd.get("plotId")
	var garden: Variant = cmd.get("garden", false)
	var is_garden := J.truthy(garden)
	if not Progression.is_unlocked(data, farm, "garden" if is_garden else "field"):
		return _fail("locked")
	if is_garden and garden_bed_count(farm) >= garden_bed_limit(data, farm):
		return _fail("gardenFull")
	var x := _arg_num(cmd, "x")
	var z := _arg_num(cmd, "z")
	var sx: float = J.round(x * 2.0) / 2.0 if is_garden else J.round(x)
	var sz: float = J.round(z * 2.0) / 2.0 if is_garden else J.round(z)
	var place: Dictionary = Land.can_place(state, data, farm, {"plotId": plot_id, "x": sx, "z": sz, "kind": "gardenBed" if is_garden else "bed"})
	if not J.truthy(place.get("ok")):
		return _fail(place.get("reason"))
	var price: float = data.crops.garden.markCost if is_garden else data.crops.bed.markCost
	if not Economy.can_spend(data, farm, price):
		return _fail("notEnoughCash", {"needed": price})
	Economy.spend(farm, price, "build")
	var bed: Dictionary = Fields.create_bed(state, data, plot_id, sx, sz, {"garden": garden})
	farm.beds.append(bed)
	var events: Array = [{"type": "bedBuilt", "farmId": farm.id, "bedId": bed.id, "plotId": plot_id, "garden": garden}]
	if is_garden:
		Progression.mark_first(data, farm, "gardenBed", events)
	return {"ok": true, "events": events}


## Cała działka pod pole: zagony wytyczone automatycznie na wolnym miejscu.
static func cmd_layout_field(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var plot_id: Variant = cmd.get("plotId")
	if not Progression.is_unlocked(data, farm, "field"):
		return _fail("locked")
	if not J.eq(Land.plot_owner(state, plot_id), farm.id):
		return _fail("notYourPlot")
	var spots: Array = Fields.bed_layout(state, data, farm, plot_id, func(o): return Land.can_place(state, data, farm, o))
	if spots.size() == 0:
		return _fail("noSpace")
	var price: float = data.crops.bed.markCost
	var n: float = minf(float(spots.size()), floorf(farm.cash / price))
	if n <= 0.0:
		return _fail("notEnoughCash", {"needed": price})
	var ids: Array = []
	for s in spots.slice(0, int(n)):
		Economy.spend(farm, price, "build")
		var bed: Dictionary = Fields.create_bed(state, data, plot_id, s.x, s.z)
		farm.beds.append(bed)
		ids.append(bed.id)
	return {"ok": true, "events": [{"type": "fieldLaidOut", "farmId": farm.id, "plotId": plot_id, "beds": ids}]}


static func cmd_remove_bed(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var bed_id: Variant = cmd.get("bedId")
	var bed: Variant = Fields.find_bed(farm, bed_id)
	if bed == null:
		return _fail("unknownBed")
	if J.truthy(Work.bed_task(farm, bed_id)):
		return _fail("bedBusy")
	farm.beds = farm.beds.filter(func(b): return not is_same(b, bed))
	return {"ok": true, "events": [{"type": "bedRemoved", "farmId": farm.id, "bedId": bed_id}]}


## Czy grządka/zagon jest odblokowany (lockOk z JS).
static func _lock_ok(data: Dictionary, farm: Dictionary, b) -> bool:
	if b == null:
		return true
	if J.truthy(b.get("garden")):
		return Progression.is_unlocked(data, farm, "garden") or (J.truthy(b.get("patch")) and Progression.is_unlocked(data, farm, "potatoPatch"))
	return Progression.is_unlocked(data, farm, "field")


## Prace na zagonach: { bedIds, action: plow|sow|fertilize|weed|harvest, crop?, fert?: manure|fertilizer, method: hand|machine }.
## Zadania trafiają do kolejki – wykonuje je gospodarz albo pomocnik w godzinach pracy.
static func cmd_field_work(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var action: Variant = cmd.get("action")
	var crop: Variant = cmd.get("crop", null)
	var fert: Variant = cmd.get("fert", "manure")
	var method: Variant = cmd.get("method", "hand")
	var bed_ids: Array = []
	if typeof(cmd.get("bedIds")) == TYPE_ARRAY:
		bed_ids = cmd.bedIds
	elif J.truthy(cmd.get("bedId")):
		bed_ids = [cmd.bedId]
	if bed_ids.size() == 0:
		return _fail("unknownBed")
	# grządki: ogródek albo zagonek startowy świnki; zagony na polu: „Zagony i łąka”
	var beds: Array = []
	for id in bed_ids:
		beds.append(Fields.find_bed(farm, id))
	for b in beds:
		if not _lock_ok(data, farm, b):
			return _fail("locked")
	var any_workable := false
	for b in beds:
		if b != null and J.truthy(Fields.can_work_bed(state, data, b)):
			any_workable = true
			break
	if not any_workable:
		return _fail("frozenGround")
	if not J.includes(["plow", "sow", "fertilize", "weed", "harvest", "water"], action):
		return _fail("badCommand")
	if not J.eq(method, "hand") and not J.eq(method, "machine"):
		return _fail("badCommand")
	if method == "machine":
		if not J.truthy(farm.machines.get("tractor")):
			return _fail("noTractor")
		var all_garden := true
		for b in beds:
			if b == null or not J.truthy(b.get("garden")):
				all_garden = false
				break
		if action == "water" or all_garden:
			return _fail("handOnly")
	var events: Array = []
	var queued := 0.0
	var last_error: Variant = null
	for id in bed_ids:
		var bed: Variant = Fields.find_bed(farm, id)
		var err: Variant = Work.check_bed_action(state, data, bed, action, {"crop": crop})
		if J.truthy(err):
			last_error = err
			continue
		if not J.truthy(Fields.can_work_bed(state, data, bed)):
			last_error = "frozenGround"
			continue
		if method == "machine" and J.truthy(bed.get("garden")):
			last_error = "handOnly"
			continue
		if J.truthy(Work.bed_task(farm, id)):
			last_error = "bedBusy"
			continue
		if method == "machine":
			var tool_v: Variant = Work.machine_tool(data, action, bed)
			if not J.truthy(Machines.has_tool(farm, tool_v)):
				last_error = "noCombine" if J.eq(tool_v, "combine") else "noTool"
				continue
		var paid := 0.0
		if action == "sow":
			paid = Fields.seed_cost_for(data, bed, crop)
			if not Economy.can_spend(data, farm, paid):
				last_error = "notEnoughCash"
				break
			Economy.spend(farm, paid, "seeds")
		if action == "fertilize":
			if not J.truthy(data.crops.fertilizers.get(fert) if fert != null else null):
				return _fail("badCommand")
			if J.nz(farm.inventory.get(fert), 0.0) < 1.0:
				last_error = "noManure" if J.eq(fert, "manure") else "noFertilizer"
				break
			farm.inventory[fert] = J.round((farm.inventory[fert] - 1.0) * 100.0) / 100.0
		if action == "weed" and method == "machine":
			var c: float = data.machines.work.weed.machineCost
			if not Economy.can_spend(data, farm, c):
				last_error = "notEnoughCash"
				break
			Economy.spend(farm, c, "fuel")
		var t: Dictionary = Work.enqueue_task(state, data, farm, {"action": action, "method": method, "bedId": id, "crop": crop, "fert": fert if action == "fertilize" else null, "bed": bed, "paid": paid})
		queued += 1.0
		events.append({"type": "workQueued", "farmId": farm.id, "taskId": t.id, "action": action, "bedId": id, "method": method})
	if queued == 0.0:
		return _fail(J.nz(last_error, "badCommand"))
	return {"ok": true, "events": events, "queued": queued, "skipped": float(bed_ids.size()) - queued}


static func cmd_cancel_work(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var task_id: Variant = cmd.get("taskId")
	var t: Variant = J.find(farm.work.queue, func(x): return J.eq(x.id, task_id))
	if t == null:
		return _fail("unknownTask")
	farm.work.queue = farm.work.queue.filter(func(x): return not is_same(x, t))
	if J.truthy(t.get("paid")):
		Economy.add_cash(farm, t.paid)
	if t.get("action") == "fertilize" and J.truthy(t.get("fert")):
		farm.inventory[t.fert] = J.nz(farm.inventory.get(t.fert), 0.0) + 1.0
	if J.truthy(t.get("fuelPaid")) and t.get("status") == "queued" and J.eq(t.get("left"), t.get("duration")):
		farm.inventory["fuel"] = J.round((J.nz(farm.inventory.get("fuel"), 0.0) + t.fuel) * 10.0) / 10.0
	return {"ok": true, "events": [{"type": "workCancelled", "farmId": farm.id, "taskId": task_id}]}


# ---------- łąka ----------
static func cmd_set_meadow(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var plot_id: Variant = cmd.get("plotId")
	var on: Variant = cmd.get("on", true)
	if not Progression.is_unlocked(data, farm, "meadow"):
		return _fail("locked")
	var plot: Variant = Land.plot_def(data, plot_id)
	if plot == null:
		return _fail("badSlot")
	if not J.eq(Land.plot_owner(state, plot_id), farm.id):
		return _fail("notYourPlot")
	if J.truthy(plot.get("home")):
		return _fail("homeNoMeadow")
	if farm.get("meadows") == null:
		farm["meadows"] = []
	if J.truthy(on):
		if Fields.find_meadow(farm, plot_id) != null:
			return _fail("alreadyMeadow")
		farm.meadows.append({"plotId": plot_id, "grass": data.crops.meadow.startGrass, "cuts": 0.0, "year": GameTime.calendar_of(state.time.minute, data).year})
	else:
		farm.meadows = farm.meadows.filter(func(m): return not J.eq(m.plotId, plot_id))
	return {"ok": true, "events": [{"type": "meadowSet", "farmId": farm.id, "plotId": plot_id, "on": on}]}


static func cmd_mow(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var plot_id: Variant = cmd.get("plotId")
	var method: Variant = cmd.get("method", "hand")
	var m: Variant = Fields.find_meadow(farm, plot_id)
	if m == null:
		return _fail("notMeadow")
	var ok: Dictionary = Fields.can_mow(state, data, farm, m)
	if not J.truthy(ok.get("ok")):
		return _fail(ok.get("reason"))
	for t in farm.work.queue:
		if J.eq(t.get("plotId"), plot_id):
			return _fail("bedBusy")
	if J.eq(method, "machine") and (not J.truthy(farm.machines.get("tractor")) or not J.truthy(Machines.has_tool(farm, "mower"))):
		return _fail("noTool" if J.truthy(farm.machines.get("tractor")) else "noTractor")
	var t: Dictionary = Work.enqueue_task(state, data, farm, {"action": "mow", "method": method, "plotId": plot_id, "area": Fields.meadow_area(state, data, farm, plot_id)})
	return {"ok": true, "events": [{"type": "workQueued", "farmId": farm.id, "taskId": t.id, "action": "mow", "plotId": plot_id, "method": method}]}


# ---------- budynki ----------
## Nowy budynek na siatce: obora, chlewik, stodoła, spichlerz, piwniczka.
static func cmd_build(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var kind: Variant = cmd.get("kind")
	var plot_id: Variant = cmd.get("plotId")
	if not _can_build_kind(data, kind):
		return _fail("badCommand")
	var def: Dictionary = data.buildings[kind]
	if not Progression.is_unlocked(data, farm, def.get("unlock")) or (J.truthy(def.get("workshop")) and not farm.get("workshop") is Dictionary):
		return _fail("locked")
	var grid: float = data.balance.land.grid
	var sx: float = J.round(_arg_num(cmd, "x") / grid) * grid
	var sz: float = J.round(_arg_num(cmd, "z") / grid) * grid
	var rot: float = J.num(cmd.get("rot", 0.0))
	var r: float = fmod(fmod(rot, 4.0) + 4.0, 4.0)
	var place: Dictionary = Land.can_place(state, data, farm, {"plotId": plot_id, "x": sx, "z": sz, "rot": r, "level": 1.0, "kind": kind})
	if not J.truthy(place.get("ok")):
		return _fail(place.get("reason"))
	var price: float = Economy.build_price(data, farm, def.levels[0].cost)
	if not Economy.can_spend(data, farm, price):
		return _fail("notEnoughCash", {"needed": price})
	Economy.spend(farm, price, "build")
	var b := {"id": String(kind) + J.str(state.nextId), "type": kind, "plotId": plot_id, "x": sx, "z": sz, "rot": r, "level": 1.0}
	state.nextId += 1.0
	if J.truthy(_species_of(data, kind)):
		J.assign(b, {"trough": 0.0, "troughQ": 1.0, "water": 1.0, "dirt": 0.0, "manure": 0.0})
	farm.buildings.append(b)
	var events: Array = [{"type": "buildingBuilt", "farmId": farm.id, "buildingId": b.id, "kind": kind, "price": price}]
	_on_built(state, data, farm, b, events)
	Progression.add_xp(data, farm, "buildingBuilt", 1.0, events)
	return {"ok": true, "events": events}


static func cmd_upgrade_building(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var b: Variant = Livestock.find_building(farm, cmd.get("buildingId"))
	if b == null:
		return _fail("unknownBuilding")
	var next: Variant = J.at(data.buildings[b.type].levels, int(b.level))
	if next == null:
		return _fail("maxLevel")
	if not Progression.is_unlocked(data, farm, next.get("unlock")):
		return _fail("locked")
	var place: Dictionary = Land.can_place(state, data, farm, {"plotId": b.plotId, "x": b.x, "z": b.z, "rot": b.rot, "level": b.level + 1.0, "kind": b.type, "ignoreId": b.id})
	if not J.truthy(place.get("ok")):
		return _fail("notYourPlot" if place.get("reason") == "notYourPlot" else "noSpace")
	var price: float = Economy.build_price(data, farm, next.cost)
	if not Economy.can_spend(data, farm, price):
		return _fail("notEnoughCash", {"needed": price})
	Economy.spend(farm, price, "build")
	b.level += 1.0
	var events: Array = [{"type": "buildingUpgraded", "farmId": farm.id, "buildingId": b.id, "level": b.level, "kind": b.type}]
	Progression.add_xp(data, farm, "buildingBuilt", 1.0, events)
	return {"ok": true, "events": events}


# ---------- zwierzęta gospodarskie ----------
## Zakup w miasteczku: krowa, byk, warchlak albo maciora.
static func cmd_buy_livestock(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var kind: Variant = cmd.get("kind")
	var breed: Variant = cmd.get("breed")
	var building_id: Variant = cmd.get("buildingId")
	var S: Dictionary = data.livestock.shop
	var species := "cow" if J.eq(kind, "cow") or J.eq(kind, "bull") else "pig"
	var unlocks := {"cow": "cowshed", "bull": "bull", "piglet": ["pigsty", "pigPen"], "sow": "sow"}
	var unlock: Variant = unlocks.get(kind) if typeof(kind) == TYPE_STRING else null
	if unlock == null:
		return _fail("badCommand")
	var unlock_list: Array = unlock if typeof(unlock) == TYPE_ARRAY else [unlock]
	var any_unlocked := false
	for u in unlock_list:
		if Progression.is_unlocked(data, farm, u):
			any_unlocked = true
			break
	if not any_unlocked:
		return _fail("locked")
	var table: Variant = null if kind == "bull" else S.get(kind)
	var b0: Variant = breed if breed != null else ("holstein" if species == "cow" else "whitePig")
	var price: Variant
	if kind == "bull":
		price = S.get("bull")
	else:
		price = table.get(b0) if table != null and b0 != null else null
	if not J.truthy(price):
		return _fail("unknownBreed")
	var b: Variant = Livestock.find_building(farm, building_id) if J.truthy(building_id) else Livestock.shed_for(data, farm, species)
	var any_shed := false
	for x in farm.buildings:
		if J.eq(_species_of(data, x.type), species):
			any_shed = true
			break
	if b == null and any_shed:
		return _fail("shedFull")
	if b == null or not J.eq(_species_of(data, b.type), species):
		return _fail("noCowshed" if species == "cow" else "noPigsty")
	if not J.truthy(Livestock.has_room(data, farm, b)):
		return _fail("shedFull")
	if kind == "bull":
		for x in Livestock.beasts_in(farm, b.id):
			if x.get("role") == "bull":
				return _fail("bullExists")
	if not Economy.can_spend(data, farm, price):
		return _fail("notEnoughCash", {"needed": price})
	Economy.spend(farm, price, "livestock")
	Stats.record_stat(state, data, farm, "livestockBought")
	var role: Variant = "fattener" if kind == "piglet" else kind
	var weight: Variant = null
	if species == "pig":
		weight = 150.0 if kind == "sow" else data.livestock.pig.pigletWeight
	var a: Dictionary = Livestock.create_beast(state, data, farm, b.id, {
		"species": species, "role": role, "breed": b0, "origin": "town",
		"ageDays": data.livestock.cow.boughtAgeDays if species == "cow" else 30.0,
		"weight": weight,
	})
	# kupiona krowa daje mleko od razu (dziś ten sam udój co jutro)
	if a.get("role") == "cow":
		a["yieldToday"] = J.round(Params.param(data, farm, "milkYield", data.livestock.cow.milkPerDay * a.lactation * Livestock.beast_breed(data, a.breed).milk) * 10.0) / 10.0
	var events: Array = [{"type": "livestockBought", "farmId": farm.id, "animalId": a.id, "kind": kind, "breed": b0, "price": price, "buildingId": b.id, "name": a.get("name")}]
	return {"ok": true, "events": events}


## Sprzedaż w skupie żywca w miasteczku (tucznik wg wagi, cielę, krowa).
static func cmd_sell_livestock(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var animal_id: Variant = cmd.get("animalId")
	var a: Variant = Livestock.find_beast(farm, animal_id)
	if a == null:
		return _fail("unknownAnimal")
	if a.get("species") == "rabbit":
		return _fail("useSellRabbits")
	# etap 5.1: skup żywca przyjmuje zwierzęta zawsze (siatka bezpieczeństwa)
	if a.get("role") == "piglet" and J.num(a.get("nurseDays")) > 0.0:
		return _fail("tooYoung")
	var price: float = Livestock.beast_sale_price(state, data, a)
	Livestock.remove_beast(state, data, farm, a, "sold", price)
	Economy.earn(farm, price, "livestock")
	farm.stats.animalsSold += 1.0
	var events: Array = [{"type": "livestockSold", "farmId": farm.id, "animalId": animal_id, "name": a.get("name"), "species": a.get("species"), "role": a.get("role"), "weight": a.get("weight"), "price": price}]
	if a.get("species") == "pig" and a.get("role") == "fattener":
		farm.stats["pigsSold"] = J.nz(farm.stats.get("pigsSold"), 0.0) + 1.0
		Stats.record_stat(state, data, farm, "pigsSold")
		Stats.record_stat(state, data, farm, "pigKg", a.weight)
		Stats.record_best(state, data, farm, "heaviestPig", a.weight, a.get("name"))
		Progression.add_xp(data, farm, "pigSold", 1.0, events)
		Progression.mark_first(data, farm, "pigSold", events)
	Stats.record_best(state, data, farm, "biggestSale", price, a.get("name"))
	return {"ok": true, "events": events}


static func cmd_move_livestock(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var animal_id: Variant = cmd.get("animalId")
	var building_id: Variant = cmd.get("buildingId")
	var a: Variant = Livestock.find_beast(farm, animal_id)
	var b: Variant = Livestock.find_building(farm, building_id)
	if a == null:
		return _fail("unknownAnimal")
	if b == null or not J.eq(_species_of(data, b.type), a.get("species")):
		return _fail("unknownBuilding")
	if J.eq(a.get("buildingId"), b.id):
		return _fail("sameCoop")
	if not J.truthy(Livestock.has_room(data, farm, b)):
		return _fail("shedFull")
	a.buildingId = b.id
	Herd.reset_place(a)
	for p in farm.livestock:
		if J.eq(p.get("motherId"), a.id) and p.get("role") == "piglet" and J.num(p.get("nurseDays")) > 0.0:
			p.buildingId = b.id
			Herd.reset_place(p)
	return {"ok": true, "events": [{"type": "livestockMoved", "farmId": farm.id, "animalId": animal_id, "buildingId": building_id}]}


## Pasza do koryta z zapasów (siano, kiszonka, zboże, ziemniaki, worki paszy).
static func cmd_feed_trough(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var building_id: Variant = cmd.get("buildingId")
	var item: Variant = cmd.get("item")
	var qty: Variant = cmd.get("qty")
	var b: Variant = Livestock.find_building(farm, building_id)
	if b == null or not J.truthy(_species_of(data, b.type)):
		return _fail("unknownBuilding")
	var sp: Variant = _species_of(data, b.type)
	var feeds: Variant = Livestock.feeds_of(data, sp)
	var f: Variant = feeds.get(item) if feeds != null and item != null else null
	if not J.truthy(f):
		return _fail("badFeed")
	if not _is_positive_int(qty):
		return _fail("badQty")
	if J.nz(farm.inventory.get(item), 0.0) < 1.0:
		return _fail("notEnoughItems")
	var room: float = Livestock.trough_capacity(data, b) - b.trough
	if room < f.value * 0.5:
		return _fail("troughFull")
	var n: float = minf(float(qty), minf(floorf(farm.inventory[item]), maxf(1.0, floorf(room / f.value))))
	Storage.take_item(farm, item, n)
	var added: float = Livestock.add_to_trough(data, b, sp, item, n)
	_learn(data, farm, cmd, "barn")
	farm.stats.careTasks += 1.0
	return {"ok": true, "events": [{"type": "troughFilled", "farmId": farm.id, "buildingId": building_id, "item": item, "qty": n, "added": J.round(added * 10.0) / 10.0}]}


static func cmd_water_building(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var b: Variant = Livestock.find_building(farm, cmd.get("buildingId"))
	if b == null or not J.truthy(_species_of(data, b.type)):
		return _fail("unknownBuilding")
	if b.water >= 0.999:
		return _fail("waterFull")
	b.water = 1.0
	_learn(data, farm, cmd, "barn")
	farm.stats.careTasks += 1.0
	var events: Array = [{"type": "buildingWatered", "farmId": farm.id, "buildingId": b.id}]
	Progression.add_xp(data, farm, "careTask", 1.0, events)
	return {"ok": true, "events": events}


## Sprzątanie obory/chlewika – obornik trafia na pryzmę (nawóz na pole).
static func cmd_clean_building(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var b: Variant = Livestock.find_building(farm, cmd.get("buildingId"))
	if b == null or not J.truthy(_species_of(data, b.type)):
		return _fail("unknownBuilding")
	if b.dirt < data.balance.coopCare.cleanThreshold and J.nz(b.get("manure"), 0.0) < 1.0:
		return _fail("alreadyClean")
	var straw: float = minf(J.nz(farm.inventory.get("straw"), 0.0), 1.0)
	farm.inventory["straw"] = J.round((J.nz(farm.inventory.get("straw"), 0.0) - straw) * 100.0) / 100.0
	b.dirt = 0.0
	var manure: float = J.round(J.nz(b.get("manure"), 0.0) * 100.0) / 100.0
	# królicze bobki to lepszy nawóz (crops.json → fertilizers.rabbitManure)
	var m_item := "rabbitManure" if J.eq(_species_of(data, b.type), "rabbit") else "manure"
	farm.inventory[m_item] = J.round((J.nz(farm.inventory.get(m_item), 0.0) + manure) * 100.0) / 100.0
	b["manure"] = 0.0
	if b.type == "cowshed":
		farm["fliesUntil"] = minf(J.nz(farm.get("fliesUntil"), 0.0), state.time.minute + 12.0 * 60.0)
	_learn(data, farm, cmd, "barn")
	farm.stats.careTasks += 1.0
	var events: Array = [{"type": "buildingCleaned", "farmId": farm.id, "buildingId": b.id, "manure": manure}]
	Progression.add_xp(data, farm, "careTask", 1.0, events)
	return {"ok": true, "events": events}


## Dojenie wszystkich krów w oborze (rano 5–10, wieczorem 16–21).
static func cmd_milk(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var b: Variant = Livestock.find_building(farm, cmd.get("buildingId"))
	if b == null or b.type != "cowshed":
		return _fail("unknownBuilding")
	var res: Dictionary = Livestock.milk_building(state, data, farm, b)
	if J.truthy(res.get("error")):
		return _fail(res.error)
	_learn(data, farm, cmd, "barn")
	farm.stats["milkLiters"] = J.round((J.nz(farm.stats.get("milkLiters"), 0.0) + res.liters) * 10.0) / 10.0
	Stats.record_stat(state, data, farm, "milkLiters", res.liters)
	var events: Array = [{"type": "milked", "farmId": farm.id, "buildingId": b.id, "liters": res.liters, "cows": res.cows, "window": res.get("window")}]
	Progression.add_xp(data, farm, "milked", res.cows, events)
	Progression.mark_first(data, farm, "milk", events)
	return {"ok": true, "events": events}


## Inseminacja krowy (usługa) albo krycie maciory knurem sąsiada.
static func cmd_breed_animal(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var animal_id: Variant = cmd.get("animalId")
	var a: Variant = Livestock.find_beast(farm, animal_id)
	if a == null:
		return _fail("unknownAnimal")
	if not ((a.get("species") == "cow" and a.get("role") == "cow") or (a.get("species") == "pig" and a.get("role") == "sow")):
		return _fail("cannotBreed")
	# JS: a.pregnantDays !== null – brak pola (undefined) też blokuje
	if not a.has("pregnantDays") or a.pregnantDays != null:
		return _fail("alreadyPregnant")
	# twardy limit: musi być miejsce na młode (u świń – na najmniejszy miot)
	var home: Variant = Livestock.find_building(farm, a.get("buildingId"))
	if home != null and Capacity.free_places(data, farm, home) < Capacity.young_per_birth(data, a.species):
		return _fail("noRoomForYoung")
	var L: Dictionary = data.livestock[a.species]
	var cost: float = L.inseminationCost if a.species == "cow" else L.boarServiceCost
	if not Economy.can_spend(data, farm, cost):
		return _fail("notEnoughCash", {"needed": cost})
	Economy.spend(farm, cost, "vet")
	var chance: float = Params.param(data, farm, "inseminationChance", L.inseminationChance if a.species == "cow" else L.serviceChance)
	# „losowanie” bez generatora: skrót z minuty i wieku (jak w JS)
	var ok: bool = fmod(absf(sin(state.time.minute * 12.9898 + a.ageDays * 78.233)), 1.0) < chance
	if ok:
		a.pregnantDays = L.pregnancyDays
		a["sireBreed"] = a.get("breed")
	return {"ok": true, "events": [{"type": "animalBred", "farmId": farm.id, "animalId": animal_id, "success": ok, "name": a.get("name"), "species": a.species, "days": L.pregnancyDays}]}


## Ile mleka zostawić na zamówienia (reszta jedzie do zlewni).
static func cmd_set_dairy_reserve(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var liters := _arg_num(cmd, "liters")
	if not (liters >= 0.0 and liters <= 500.0):
		return _fail("badQty")
	farm["dairyReserve"] = J.round(liters)
	return {"ok": true, "events": []}


static func cmd_vet_livestock(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var animal_id: Variant = cmd.get("animalId")
	var a: Variant = Livestock.find_beast(farm, animal_id)
	if a == null:
		return _fail("unknownAnimal")
	var sick: Variant = a.get("sickUntil")
	if not (J.is_number(sick) and sick > state.time.minute):
		return _fail("notSick")
	var price: float = data.rabbits.vetCost if a.get("species") == "rabbit" else data.livestock.cow.vetPrice
	if not Economy.can_spend(data, farm, price):
		return _fail("notEnoughCash", {"needed": price})
	Economy.spend(farm, price, "vet")
	a.sickUntil = state.time.minute + 6.0 * 60.0
	return {"ok": true, "events": [{"type": "beastTreated", "farmId": farm.id, "animalId": animal_id, "name": a.get("name")}]}


# ---------- magazyn i śrutownik ----------
static func cmd_mill_feed(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var bags: Variant = cmd.get("bags")
	if not J.truthy(Machines.has_tool(farm, "mill")):
		return _fail("noMill")
	if not _is_positive_int(bags):
		return _fail("badQty")
	var per: float = data.buildings.storage.millGrainPerBag
	var n: float = minf(float(bags), Storage.millable_bags(data, farm))
	if n <= 0.0:
		return _fail("noGrain")
	var need := n * per
	for g in ["barley", "wheat"]:
		var take: float = minf(need, J.nz(farm.inventory.get(g), 0.0))
		# brak pola w JS: undefined - x = NaN
		farm.inventory[g] = J.num(farm.inventory.get(g, NAN)) - take
		need -= take
	farm.inventory.feed += n
	farm.stats["feedMilled"] = J.nz(farm.stats.get("feedMilled"), 0.0) + n
	Stats.record_stat(state, data, farm, "feedMilled", n)
	var events: Array = [{"type": "feedMilled", "farmId": farm.id, "bags": n}]
	Progression.mark_first(data, farm, "mill", events)
	return {"ok": true, "events": events}


# ---------- maszyny ----------
static func cmd_buy_machine(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var item: Variant = cmd.get("item")
	var M: Dictionary = data.machines
	if not Town.is_town_open(state, data):
		return _fail("townClosed")
	if J.eq(item, "tractor") or J.eq(item, "newTractor"):
		var model := "old" if item == "tractor" else "new"
		var tdef: Dictionary = M.tractors[model]
		if not Progression.is_unlocked(data, farm, tdef.get("unlock")):
			return _fail("locked")
		var tractor: Variant = farm.machines.get("tractor")
		if tractor != null and J.eq(tractor.get("model"), model):
			return _fail("alreadyOwned")
		var price: float = tdef.price
		# stary ciągnik w rozliczeniu
		if J.truthy(tractor) and model == "new":
			price -= J.round(M.tractors.old.price * 0.4)
		if not Economy.can_spend(data, farm, price):
			return _fail("notEnoughCash", {"needed": price})
		Economy.spend(farm, price, "machines")
		farm.machines["tractor"] = {"model": model, "condition": tdef.startCondition, "brokenUntil": 0.0, "broken": false, "hours": 0.0}
		var events: Array = [{"type": "machineBought", "farmId": farm.id, "item": item, "price": price}]
		Progression.add_xp(data, farm, "machineBought", 1.0, events)
		Progression.mark_first(data, farm, "tractor", events)
		return {"ok": true, "events": events}
	var def: Variant = M.tools.get(item) if item != null else null
	if not J.truthy(def):
		return _fail("badCommand")
	if not Progression.is_unlocked(data, farm, def.get("unlock")):
		return _fail("locked")
	if J.truthy(Machines.has_tool(farm, item)):
		return _fail("alreadyOwned")
	if not Economy.can_spend(data, farm, def.price):
		return _fail("notEnoughCash", {"needed": def.price})
	Economy.spend(farm, def.price, "machines")
	farm.machines.tools[item] = true
	var events2: Array = [{"type": "machineBought", "farmId": farm.id, "item": item, "price": def.price}]
	Progression.add_xp(data, farm, "machineBought", 1.0, events2)
	return {"ok": true, "events": events2}


## Przegląd (stan ciągnika rośnie) albo naprawa po awarii (szybko i drogo / tanio i 2 dni).
static func cmd_repair_tractor(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var mode: Variant = cmd.get("mode", "service")
	var t: Variant = farm.machines.get("tractor")
	if not J.truthy(t):
		return _fail("noTractor")
	var M: Dictionary = data.machines
	if J.eq(mode, "service"):
		if J.truthy(t.get("broken")):
			return _fail("tractorBroken")
		if not Economy.can_spend(data, farm, M.service.price):
			return _fail("notEnoughCash", {"needed": M.service.price})
		Economy.spend(farm, M.service.price, "machines")
		t.condition = maxf(t.condition, M.service.condition)
		return {"ok": true, "events": [{"type": "tractorServiced", "farmId": farm.id}]}
	var r: Variant = M.repair.get(mode) if mode != null else null
	if not J.truthy(r):
		return _fail("badCommand")
	if not J.truthy(t.get("broken")):
		return _fail("notBroken")
	if not Economy.can_spend(data, farm, r.price):
		return _fail("notEnoughCash", {"needed": r.price})
	Economy.spend(farm, r.price, "machines")
	t.broken = false
	t.brokenUntil = state.time.minute + r.hours * 60.0
	t.condition = maxf(t.condition, 0.5)
	for task in farm.work.queue:
		if task.get("blocked") == "broken":
			task.blocked = null
	return {"ok": true, "events": [{"type": "tractorRepaired", "farmId": farm.id, "mode": mode, "readyAt": t.brokenUntil}]}


## Wynajem kombajnu od sąsiada: jutro rano skosi wszystkie gotowe zagony zboża.
static func cmd_rent_combine(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var ready: Array = []
	for b in farm.beds:
		if J.truthy(b.get("crop")) and J.num(b.get("growth")) >= 1.0 and J.truthy(Fields.crop_def(data, b.crop).get("grain")) and not J.truthy(Work.bed_task(farm, b.id)):
			ready.append(b)
	if ready.size() == 0:
		return _fail("nothingToHarvest")
	var R: Dictionary = data.machines.combineRental
	var price: float = float(ready.size()) * R.pricePerBed
	if not Economy.can_spend(data, farm, price):
		return _fail("notEnoughCash", {"needed": price})
	if J.truthy(farm.machines.get("combineRental")):
		return _fail("alreadyOrdered")
	Economy.spend(farm, price, "machines")
	var cal: Dictionary = GameTime.calendar_of(state.time.minute, data)
	var ids: Array = []
	for b in ready:
		ids.append(b.id)
	farm.machines["combineRental"] = {"day": cal.day + 1.0, "beds": ids}
	return {"ok": true, "events": [{"type": "combineRented", "farmId": farm.id, "beds": float(ready.size()), "price": price, "day": cal.day + 1.0}]}


# ---------- pomocnicy ----------
static func cmd_hire_helper(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var name: Variant = cmd.get("name")
	if not Progression.is_unlocked(data, farm, "helper"):
		return _fail("locked")
	if farm.get("helpers") == null:
		farm["helpers"] = []
	if float(farm.helpers.size()) >= Helpers.helper_slots(data, farm):
		return _fail("tooManyHelpers")
	var free_list: Array = Helpers.helper_candidates(state, data)
	var chosen: Variant = name if J.truthy(name) and J.includes(free_list, name) else J.at(free_list, 0)
	if not J.truthy(chosen):
		return _fail("noHelpers")
	var h: Dictionary = Helpers.create_helper(state, data, chosen, farm)
	farm.helpers.append(h)
	var events: Array = [{"type": "helperHired", "farmId": farm.id, "name": chosen}]
	Progression.mark_first(data, farm, "helper", events)
	return {"ok": true, "events": events}


static func cmd_fire_helper(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var name: Variant = cmd.get("name")
	var h: Variant = Helpers.find_helper(farm, name) if J.truthy(name) else J.at(farm.get("helpers"), 0)
	if h == null:
		return _fail("noHelper")
	farm.helpers = farm.helpers.filter(func(x): return not is_same(x, h))
	return {"ok": true, "events": [{"type": "helperFired", "farmId": farm.id, "name": h.name}]}


## Przydział pracy pomocnika (etap 5.1): { name, template?, tasks?, rewir?, hours?, buyFeed?, trade? }.
## template – gotowy szablon (zadania + rewir), tasks – lista zadań w kolejności ważności, rewir – id miejsc,
## hours – morning | afternoon | day (dniówka zmienia się proporcjonalnie). Stare { morning, afternoon } też działa.
## „undefined” z JS = brak klucza w poleceniu (has_*), null to zwykła wartość.
static func cmd_set_helper_tasks(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var name: Variant = cmd.get("name")
	var has_template := cmd.has("template")
	var template: Variant = cmd.get("template")
	var has_tasks := cmd.has("tasks")
	var tasks: Variant = cmd.get("tasks")
	var has_hours := cmd.has("hours")
	var hours: Variant = cmd.get("hours")
	var h: Variant = Helpers.find_helper(farm, name) if J.truthy(name) else J.at(farm.get("helpers"), 0)
	if h == null:
		return _fail("noHelper")
	var H: Dictionary = data.balance.helper
	Helpers.normalize_helper(data, farm, h)
	if cmd.has("morning") or cmd.has("afternoon"):
		# zgodność ze starym grafikiem: zajęcie → szablon, pory → godziny
		var m: Variant = J.nz(cmd.get("morning"), "none")
		var a: Variant = J.nz(cmd.get("afternoon"), "none")
		for d in [m, a]:
			if not (J.eq(d, "none") or J.truthy(H.dutyTemplate.get(d) if typeof(d) == TYPE_STRING else null)):
				return _fail("badCommand")
		if template == null:
			var duty_key: Variant = m if not J.eq(m, "none") else a
			has_template = H.dutyTemplate.has(duty_key)
			template = H.dutyTemplate.get(duty_key)
		if hours == null:
			has_hours = true
			hours = "day" if not J.eq(m, "none") and not J.eq(a, "none") else ("morning" if not J.eq(m, "none") else "afternoon")
		if not J.eq(m, "none") and not J.eq(a, "none") and not J.eq(m, a):
			has_template = true
			template = "zlota"
		if J.eq(m, "none") and J.eq(a, "none"):
			has_template = false
			template = null
			has_tasks = true
			tasks = []
			h["template"] = null
	if has_template:
		var plan: Variant = Helpers.template_plan(data, farm, template)
		if plan == null:
			return _fail("unknownTask")
		J.assign(h, plan)
		h["template"] = template
	if has_tasks:
		if typeof(tasks) != TYPE_ARRAY:
			return _fail("unknownTask")
		for t in tasks:
			if not J.truthy(H.taskDefs.get(t) if typeof(t) == TYPE_STRING else null):
				return _fail("unknownTask")
		var uniq: Array = []
		for t in tasks:
			if not J.includes(uniq, t):
				uniq.append(t)
		h["tasks"] = uniq
		if not has_template:
			h["template"] = null
	if cmd.has("rewir"):
		var rewir: Variant = cmd.get("rewir")
		var ids: Array = []
		for p in Automation.work_places(data, farm):
			ids.append(p.id)
		if typeof(rewir) != TYPE_ARRAY:
			return _fail("unknownPlace")
		for id in rewir:
			if not J.includes(ids, id):
				return _fail("unknownPlace")
		var uniq_r: Array = []
		for id in rewir:
			if not J.includes(uniq_r, id):
				uniq_r.append(id)
		h["rewir"] = uniq_r
		if not has_template:
			h["template"] = null
	if has_hours and not J.eq(hours, h.get("hours")):
		var hdef: Variant = H.hours.get(hours) if typeof(hours) == TYPE_STRING else null
		if not J.truthy(hdef):
			return _fail("badCommand")
		var cur: Variant = H.hours.get(h.get("hours")) if typeof(h.get("hours")) == TYPE_STRING else null
		var before: float = J.nz(cur.get("wageFactor") if cur != null else null, 1.0)
		h["hours"] = hours
		h.wage = Economy.round_money(maxf(1.0, h.wage * (hdef.wageFactor / before)))
	var known: Array = []
	for p in Automation.work_places(data, farm):
		known.append(p.id)
	h["known"] = known
	if typeof(cmd.get("buyFeed")) == TYPE_BOOL:
		h["buyFeed"] = cmd.buyFeed
	if typeof(cmd.get("trade")) == TYPE_BOOL:
		h["trade"] = cmd.trade
	return {"ok": true, "events": [{"type": "helperTasks", "farmId": farm.id, "name": h.name}]}


static func cmd_set_helper_wage(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var name: Variant = cmd.get("name")
	var h: Variant = Helpers.find_helper(farm, name)
	if h == null:
		return _fail("noHelper")
	var wage := _arg_num(cmd, "wage")
	if not (wage >= 1.0 and wage <= 50.0):
		return _fail("badPrice")
	var before: float = h.wage
	h.wage = Economy.round_money(wage)
	if h.wage > before:
		h.satisfaction = minf(1.0, h.satisfaction + 0.1)
	return {"ok": true, "events": [{"type": "helperWage", "farmId": farm.id, "name": name, "wage": h.wage, "expected": Helpers.expected_wage(data, h)}]}


# ---------- ubezpieczenie ----------
static func cmd_buy_insurance(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	if not Progression.is_unlocked(data, farm, "field"):
		return _fail("locked")
	var cal: Dictionary = GameTime.calendar_of(state.time.minute, data)
	var key := "%s-%s" % [J.str(cal.year), J.str(cal.seasonIndex)]
	if J.eq(farm.get("insurance"), key):
		return _fail("alreadyOwned")
	var price: float = data.weather.insurance.pricePerSeason
	if not Economy.can_spend(data, farm, price):
		return _fail("notEnoughCash", {"needed": price})
	Economy.spend(farm, price, "insurance")
	farm["insurance"] = key
	return {"ok": true, "events": [{"type": "insuranceBought", "farmId": farm.id, "price": price}]}


## Kategoria przychodu w statystykach (etap 5: ogródek, sad, pasieka osobno).
## Licznik sprzedanych słoików miodu (scenariusz „Pszczelarz z pasją”, statystyki).
static func note_sold(data: Dictionary, farm, item, qty) -> Variant:
	if income_category(data, item) == "honey" and String(item).begins_with("honey"):
		farm.stats["honeyJarsSold"] = J.nz(farm.stats.get("honeyJarsSold"), 0.0) + qty
	return null


static func income_category(data: Dictionary, item) -> Variant:
	if data.items.get(item) != null and J.truthy(data.items[item].get("made")):
		return "homemade" # etap 7.1: wyroby z warsztatów (tylko Godot)
	var bees: Variant = data.get("bees")
	if J.truthy(bees):
		var honey := J.eq(item, "wax") or J.eq(item, "pollen")
		if not honey:
			for t in J.values(bees.honeyTypes):
				if J.eq(t.get("item"), item):
					honey = true
					break
		# JS: najpierw some(...) po typach miodu, potem wax/pollen – wynik ten sam (bez efektów ubocznych)
		if honey:
			return "honey"
	var orchard: Variant = data.get("orchard")
	if J.truthy(orchard):
		for k in J.values(orchard.kinds):
			if J.eq(k.get("item"), item):
				return "fruit"
	var crop: Variant = data.crops.crops.get(item) if typeof(item) == TYPE_STRING else null
	if (crop != null and J.truthy(crop.get("garden"))) or J.includes(["radish", "carrot", "lettuce", "parsley", "strawberry"], item):
		return "garden"
	return "crops"


## Sprzedaż płodów rolnych: town (zboże, siano, kiszonka), market (warzywa), shop (warzywa tanio).
static func sell_produce(state: Dictionary, data: Dictionary, farm, opts: Dictionary) -> Variant:
	var place: Variant = opts.get("place")
	var item: Variant = opts.get("item")
	var qty: Variant = opts.get("qty")
	if not _is_positive_int(qty):
		return _fail("badQty")
	if J.nz(farm.inventory.get(item), 0.0) < qty:
		return _fail("notEnoughItems")
	# etap 5.1: miasteczko = skup (zawsze czynny, każdy towar), targ = stragan po cenie rynkowej (trade.js)
	if J.eq(place, "town") or J.eq(place, "skup"):
		return Trade.sell_to_skup(state, data, farm, item, qty)
	if J.eq(place, "market"):
		return Trade.cmd_market_list(state, data, farm, {"item": item, "qty": qty})
	if not J.eq(place, "shop"):
		return _fail("cannotSell")
	if not data.balance.shop.buys.has(item) or J.includes(["egg", "eggPremium", "eggGolden", "oldHen", "rooster", "chick"], item):
		return _fail("cannotSell")
	var total: float = Economy.round_money(qty * Economy.get_price(state, data, "shop", item, farm.id, "sell"))
	Storage.take_item(farm, item, qty)
	Economy.earn(farm, total, income_category(data, item))
	note_sold(data, farm, item, qty)
	Stats.record_stat(state, data, farm, "cropRevenue", total)
	var idef: Variant = data.items.get(item)
	var label: Variant = idef.get("name") if idef != null else null
	Stats.record_best(state, data, farm, "biggestSale", total, label if label != null else item)
	return {"ok": true, "events": [{"type": "sold", "farmId": farm.id, "place": place, "item": item, "qty": qty, "total": total}]}


## Zakup paliwa, nawozu, siana, słomy (miasteczko) albo paliwa i nawozu w sklepie.
static func buy_supplies(state: Dictionary, data: Dictionary, farm, opts: Dictionary) -> Variant:
	var item: Variant = opts.get("item")
	var qty: Variant = opts.get("qty")
	var place: Variant = opts.get("place", "shop")
	if not _is_positive_int(qty):
		return _fail("badQty")
	var unit: Variant
	if J.eq(place, "town"):
		if not Town.is_town_open(state, data):
			return _fail("townClosed")
		unit = data.town.sells.get(item) if item != null else null
	else:
		unit = data.balance.shop.sells.get(item) if item != null else null
	if not J.truthy(unit):
		return _fail("cannotBuy")
	var total: float = Economy.round_money(unit * qty)
	if not Economy.can_spend(data, farm, total):
		return _fail("notEnoughCash", {"needed": total})
	var category := "fuel" if J.eq(item, "fuel") else ("seeds" if J.eq(item, "fertilizer") else "feed")
	Economy.spend(farm, total, category)
	if J.eq(item, "feed"):
		farm.stats.feedBought += qty
	farm.inventory[item] = J.round((J.nz(farm.inventory.get(item), 0.0) + qty) * 100.0) / 100.0
	return {"ok": true, "events": [{"type": "bought", "farmId": farm.id, "item": item, "qty": qty, "total": total, "place": place}]}


## Mleko do zamówienia (najstarsze).
static func take_milk_for_order(farm, liters) -> Variant:
	return Livestock.take_milk(farm, liters)
