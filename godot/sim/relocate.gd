extends RefCounted
## Przestawianie i usuwanie wszystkiego, co gracz postawił (tylko wersja Godot – życzenie gracza: „źle postawiona klatka
## nie może zostać tam na zawsze”). Jedna droga dla wszystkich rodzajów: kurnik, budynek, grządka/zagon, drzewo.
##
## Polecenia:
##   { type: 'moveObject', farmId, id, plotId, x, z, rot } – za darmo, na dowolną własną działkę (reguły jak przy budowie);
##   { type: 'removeObject', farmId, id } – rozbiórka: zwrot części wartości (buildings.json → rebuild.refundShare),
##     jajka, pasza i towar ze stoiska wracają do magazynu, zwierzęta przechodzą do innego budynku albo do kojca (farm.holding).
## Okno pyta najpierw o skutki: removal_info() → { error } albo { refund, moved, held, colonies, colonyPay, … }.
##
## Boty tych poleceń nie używają, więc wynik gry (test zgodności z JS) się nie zmienia.

const Processing := preload("res://sim/processing.gd") # etap 7.1: warsztaty


static func handlers() -> Dictionary:
	return {"moveObject": cmd_move, "removeObject": cmd_remove}


static func _fail(error: Variant, extra: Dictionary = {}) -> Dictionary:
	return J.merged({"ok": false, "error": error}, extra)


## Obiekt gospodarstwa po id: { group: 'coop' | 'building' | 'bed' | 'tree', kind (do Land.can_place), obj } albo null.
static func find_object(farm: Dictionary, id: Variant) -> Variant:
	for c in farm.get("coops", []):
		if J.eq(c.id, id):
			return {"group": "coop", "kind": "coop", "obj": c}
	for b in J.nz(farm.get("buildings"), []):
		if J.eq(b.id, id):
			return {"group": "building", "kind": b.type, "obj": b}
	for b in J.nz(farm.get("beds"), []):
		if J.eq(b.id, id):
			return {"group": "bed", "kind": "gardenBed" if J.truthy(b.get("garden")) else "bed", "obj": b}
	for t in J.nz(farm.get("trees"), []):
		if J.eq(t.id, id):
			return {"group": "tree", "kind": "tree", "obj": t}
	return null


## Krok siatki, na której staje obiekt (jak w poleceniach budowy).
static func grid_of(data: Dictionary, kind: String) -> float:
	match kind:
		"gardenBed", "tree":
			return 0.5
		"bed":
			return 1.0
	return data.balance.land.grid


## Grządki należące do budynku (szklarnia) – jeżdżą i znikają razem z nim.
static func _covered_beds(farm: Dictionary, id: Variant) -> Array:
	return J.nz(farm.get("beds"), []).filter(func(b: Dictionary) -> bool: return J.eq(b.get("cover"), id))


static func _busy(farm: Dictionary, beds: Array) -> bool:
	return beds.any(func(b: Dictionary) -> bool: return Work.bed_task(farm, b.id) != null)


static func _species(data: Dictionary, found: Dictionary) -> Variant:
	if found.group != "building":
		return null
	return data.buildings[found.kind].get("species")


# ---------- przestawianie ----------

static func cmd_move(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var found: Variant = find_object(farm, cmd.get("id"))
	if found == null:
		return _fail("unknownObject")
	var o: Dictionary = found.obj
	if J.truthy(o.get("cover")):
		return _fail("bedInGreenhouse")
	if not (J.is_number(cmd.get("x")) and J.is_number(cmd.get("z")) and J.is_number(cmd.get("rot", 0.0))):
		return _fail("badSlot")
	var grid := grid_of(data, found.kind)
	var x := J.round(float(cmd.x) / grid) * grid
	var z := J.round(float(cmd.z) / grid) * grid
	var turns: bool = found.group == "coop" or found.group == "building"
	var rot := fmod(fmod(float(cmd.get("rot", 0.0)), 4.0) + 4.0, 4.0) if turns else 0.0
	var beds: Array = [o] if found.group == "bed" else _covered_beds(farm, o.id)
	if _busy(farm, beds):
		return _fail("bedBusy")
	var place: Dictionary = Land.can_place(state, data, farm, {"plotId": cmd.get("plotId"), "x": x, "z": z, "rot": rot,
		"level": o.get("level", 1.0) if turns else 1.0, "kind": found.kind, "ignoreId": o.id})
	if not J.truthy(place.get("ok")):
		return _fail(place.get("reason"))
	o["plotId"] = cmd.plotId
	o["x"] = x
	o["z"] = z
	if turns:
		o["rot"] = rot
	if found.group == "building":
		# szklarnia zabiera ze sobą grządki (ta sama kolejność co przy budowie), zwierzęta czekają w środku
		var spots: Variant = data.buildings[found.kind].levels[int(o.level) - 1].get("beds")
		for i in beds.size():
			if spots != null and i < spots.size():
				var p: Array = Land.rotate_point(spots[i][0], spots[i][1], rot)
				beds[i]["plotId"] = o.plotId
				beds[i]["x"] = x + p[0]
				beds[i]["z"] = z + p[1]
		if _species(data, found) != null:
			for a in Livestock.beasts_in(farm, o.id):
				Herd.reset_place(a)
	return {"ok": true, "events": [{"type": "objectMoved", "farmId": farm.id, "id": o.id, "kind": found.kind, "plotId": o.plotId}]}


# ---------- usuwanie ----------

## Zwrot pieniędzy: część wartości budynku (nie więcej, niż kosztował) i zamontowanego sprzętu.
static func refund_of(data: Dictionary, found: Dictionary) -> float:
	if found.group != "coop" and found.group != "building":
		return 0.0
	var o: Dictionary = found.obj
	var def: Dictionary = data.buildings[found.kind]
	var paid := float(def.get("buildCost", 0.0))
	for i in int(o.level):
		paid += float(def.levels[i].get("cost", 0.0))
	var worth := minf(paid, float(def.levels[int(o.level) - 1].get("value", paid)))
	for id in J.nz(o.get("auto"), {}):
		if J.truthy(o.auto[id]):
			var dev: Variant = data.automation.devices.get(id)
			worth += float(dev.get("cost", 0.0)) if dev != null else 0.0
	return Economy.round_money(worth * float(data.buildings.rebuild.refundShare))


## Gdzie trafią zwierzęta: [[zwierzę, budynek albo null = kojec]]. Prosię ssące idzie za matką.
static func _plan_animals(data: Dictionary, farm: Dictionary, found: Dictionary) -> Array:
	var o: Dictionary = found.obj
	var coop: bool = found.group == "coop"
	var species: Variant = "hen" if coop else _species(data, found)
	if species == null:
		return []
	var places: Array = Capacity.animal_places(data, farm).filter(func(p: Dictionary) -> bool:
		return not is_same(p, o) and J.eq(Capacity.species_of_place(data, p), species))
	var room := {}
	var roosters := {}
	for p in places:
		room[p.id] = Capacity.free_places(data, farm, p)
		if coop:
			roosters[p.id] = float(data.balance.hens.maxRoostersPerCoop) - float(SimState.roosters_in(farm, p.id).size())
	var herd: Array = SimState.coop_animals(farm, o.id) if coop else Livestock.beasts_in(farm, o.id)
	var out: Array = []
	var goes := {}
	# najpierw dorosłe – młode ssące trafią tam, gdzie matka
	var order: Array = herd.filter(func(a: Dictionary) -> bool: return not _suckling(a))
	order.append_array(herd.filter(func(a: Dictionary) -> bool: return _suckling(a)))
	for a in order:
		var target: Variant = null
		if _suckling(a) and goes.has(a.get("motherId")):
			target = goes[a.motherId]
			if target != null and room[target.id] < 1.0:
				target = null
		else:
			var need := 1.0 + (Capacity.young_per_birth(data, a.get("species")) if a.get("pregnantDays") != null else 0.0)
			var is_rooster: bool = coop and a.get("sex") == "rooster" and a.get("stage") == "adult"
			for p in places:
				if (roosters[p.id] if is_rooster else room[p.id]) >= (1.0 if is_rooster else need):
					target = p
					break
			if target != null and is_rooster:
				roosters[target.id] -= 1.0
				goes[a.id] = target
				out.append([a, target])
				continue
			if target != null:
				room[target.id] -= need - 1.0
		if target != null:
			room[target.id] -= 1.0
		goes[a.id] = target
		out.append([a, target])
	return out


static func _suckling(a: Dictionary) -> bool:
	return a.get("role") == "piglet" and J.num(J.nz(a.get("nurseDays"), 0.0)) > 0.0


## Rodziny pszczół z usuwanego ula: wolne miejsca w innych ulach, reszta – do odkupienia przez pszczelarza.
static func _plan_hives(data: Dictionary, farm: Dictionary, building_id: Variant) -> Array:
	var mine: Array = J.nz(farm.get("hives"), []).filter(func(h: Dictionary) -> bool: return J.eq(h.get("buildingId"), building_id))
	if mine.is_empty():
		return []
	var used := {}
	for h in farm.hives:
		used["%s:%s" % [h.get("buildingId"), h.get("slot")]] = true
	var free: Array = Apiary.hive_slots(data, farm).filter(func(s: Dictionary) -> bool:
		return not J.eq(s.buildingId, building_id) and not used.has("%s:%s" % [s.buildingId, s.slot]))
	var out: Array = []
	for i in mine.size():
		out.append([mine[i], free[i] if i < free.size() else null])
	return out


static func _colony_pay(data: Dictionary, h: Dictionary) -> float:
	return Economy.round_money(float(data.bees.prices.colony) * float(data.buildings.rebuild.refundShare) * float(h.strength))


## Co się stanie po usunięciu (dla okna z pytaniem) – albo { error }, gdy teraz nie można.
static func removal_info(_state: Dictionary, data: Dictionary, farm: Dictionary, id: Variant) -> Dictionary:
	var found: Variant = find_object(farm, id)
	if found == null:
		return {"error": "unknownObject"}
	var o: Dictionary = found.obj
	var info := {"found": found, "refund": refund_of(data, found), "moved": 0, "held": 0, "colonies": 0, "colonyPay": 0.0, "honey": 0.0,
		"growing": false, "jobs": 0}
	var beds: Array = [o] if found.group == "bed" else _covered_beds(farm, o.id)
	if found.group == "bed" and J.truthy(o.get("cover")):
		return {"error": "bedInGreenhouse"}
	if _busy(farm, beds):
		return {"error": "bedBusy"}
	info.growing = beds.any(func(b: Dictionary) -> bool: return b.get("crop") != null)
	if found.group == "coop":
		for a in SimState.coop_animals(farm, o.id):
			if J.truthy(a.get("brood")):
				return {"error": "broodInside"}
			if a.get("activity") == "roof":
				return {"error": "animalBusy"}
		if farm.coops.size() == 1 and farm.incubator.eggs.size() > 0:
			return {"error": "incubatorRunning"}
	elif found.group == "building" and data.buildings[found.kind].get("store") != null:
		var cap := Storage.store_capacity(data, farm, found.kind) - float(data.buildings[found.kind].levels[int(o.level) - 1].capacity)
		if Storage.store_used(data, farm, found.kind) > cap:
			return {"error": "storeInUse"}
	if found.group == "building" and Processing.is_workshop(data, o):
		info.jobs = Processing.slots_of(data, o).filter(func(s: Dictionary) -> bool: return s.job != null).size()
	for m in _plan_animals(data, farm, found):
		info["moved" if m[1] != null else "held"] += 1
	for m in _plan_hives(data, farm, o.id):
		if m[1] == null:
			info.colonies += 1
			info.colonyPay += _colony_pay(data, m[0])
			info.honey += Apiary.hive_honey(m[0])
	return info


static func cmd_remove(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var info := removal_info(state, data, farm, cmd.get("id"))
	if info.has("error"):
		return _fail(info.error)
	var found: Dictionary = info.found
	var o: Dictionary = found.obj
	var events: Array = []
	# zwierzęta i pszczoły: najpierw plan (liczy miejsca), potem przeprowadzka
	for m in _plan_animals(data, farm, found):
		_rehome(farm, found, m[0], m[1])
	for m in _plan_hives(data, farm, o.id):
		if m[1] != null:
			m[0]["buildingId"] = m[1].buildingId
			m[0]["slot"] = m[1].slot
		else:
			farm.hives = farm.hives.filter(func(h: Dictionary) -> bool: return not is_same(h, m[0]))
	match found.group:
		"coop":
			if o.nest.size() > 0:
				events.append_array(Commands.cmd_collect_eggs(state, data, farm, {"coopId": o.id}).get("events", []))
			farm.inventory.feed += floorf(float(o.feeder) / float(data.balance.feed.portionsPerBag))
			farm.coops = farm.coops.filter(func(c: Dictionary) -> bool: return not is_same(c, o))
		"building":
			if Processing.is_workshop(data, o):
				Processing.empty_out(state, data, farm, o, events)
			farm.buildings = farm.buildings.filter(func(b: Dictionary) -> bool: return not is_same(b, o))
			farm.beds = farm.beds.filter(func(b: Dictionary) -> bool: return not J.eq(b.get("cover"), o.id))
			if found.kind == "roadStand" and farm.get("stand") != null and not Storage.has_building(farm, "roadStand"):
				for item in farm.stand.get("items", {}):
					farm.inventory[item] = J.nz(farm.inventory.get(item), 0.0) + float(farm.stand.items[item])
				farm["stand"] = null
		"bed":
			farm.beds = farm.beds.filter(func(b: Dictionary) -> bool: return not is_same(b, o))
		"tree":
			farm.trees = farm.trees.filter(func(t: Dictionary) -> bool: return not is_same(t, o))
	var total := Economy.round_money(float(info.refund) + float(info.colonyPay))
	if total > 0.0:
		Economy.earn(farm, total, "build")
	events.append({"type": "objectRemoved", "farmId": farm.id, "id": o.id, "kind": found.kind, "refund": total, "held": float(info.held)})
	return {"ok": true, "events": events}


static func _rehome(farm: Dictionary, found: Dictionary, a: Dictionary, target: Variant) -> void:
	var coop: bool = found.group == "coop"
	if coop:
		a["motherId"] = null
	else:
		Herd.reset_place(a)
	if target != null:
		a["coopId" if coop else "buildingId"] = target.id
		return
	var key := "animals" if coop else "livestock"
	farm[key] = farm[key].filter(func(x: Dictionary) -> bool: return not is_same(x, a))
	if farm.get("holding") == null:
		farm["holding"] = []
	farm.holding.append({"kind": "hen" if coop else "beast", "fromId": found.obj.id, "animal": a})
