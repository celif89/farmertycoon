class_name Starts
extends RefCounted
## Starty nowej gry (etap 5) – odpowiednik src/sim/starts.js: Kurnik, Ogródek i króliki, Świnka, Pasieka. Dane: src/data/starts.json.
## apply_start() wyposaża gospodarstwo (gracza albo bota – te same zasady), apply_world_to_farm() kładzie
## na działce gracza cechy wylosowane przez generator świata (src/sim/worldgen.js).


static func start_def(data: Dictionary, id) -> Variant:
	var d: Variant = data.starts.starts.get(id) if id != null else null
	return d if d != null else data.starts.starts.get(data.starts.default)


## Budynek postawiony „od ręki” (wyposażenie startu – bez kosztu i bez PD).
static func place_start_building(state: Dictionary, data: Dictionary, farm, kind, spot = null) -> Variant:
	var s: Variant = spot if spot != null else Land.find_free_spot(state, data, farm, 1.0, kind)
	if not J.truthy(s):
		return null
	var bid: String = J.str(kind) + J.str(state.nextId)
	state.nextId += 1.0
	var b := {"id": bid, "type": kind, "plotId": s.plotId, "x": s.x, "z": s.z, "rot": J.nz(s.get("rot"), 0.0), "level": 1.0}
	if J.truthy(Livestock.species_of(data, kind)):
		J.assign(b, {"trough": 0.0, "troughQ": 1.0, "water": 1.0, "dirt": 0.0, "manure": 0.0})
	farm.buildings.append(b)
	return b


static func _starting_coop(state: Dictionary, data: Dictionary, farm: Dictionary, hens: float, eggs_in_nest: float) -> Dictionary:
	var slots: Variant = data.map.plots[farm.plotId].get("slots")
	var slot: Variant = J.at(slots, 0) if slots != null else null
	if slot == null:
		slot = Land.find_free_spot(state, data, farm, 1.0, "coop")
	var coop: Dictionary = SimState.create_coop(state, farm.plotId, slot.x, slot.z, 0.0)
	coop.feeder = data.balance.start.feederPortions
	farm.coops.append(coop)
	var i := 0.0
	while i < hens:
		var age: float = data.balance.hens.boughtAgeDays + SimRng.random_int(state, 0.0, 10.0)
		var hen: Dictionary = SimState.create_animal(state, data, farm, coop.id, {"ageDays": age, "origin": "start"})
		hen.fedToday = data.balance.start.hensAlreadyFed
		if SimRng.random(state) < data.balance.hens.eggChancePerDay:
			SimState.schedule_lay_time(state, data, hen, data.balance.time.seasons[0])
			if hen.layAt - data.balance.hens.nestWalkMinutes <= fmod(state.time.minute, data.balance.time.minutesPerDay):
				hen.layAt = null
		i += 1.0
	var mother: Variant = null
	for a in farm.animals:
		if J.eq(a.get("coopId"), coop.id):
			mother = a
			break
	var j := 0.0
	while j < eggs_in_nest:
		var breed: Variant = mother.get("breed") if mother != null else null
		coop.nest.append({"laidAt": state.time.minute - 60.0, "fertile": false, "candled": false, "breed": J.nz(breed, "white"), "sire": null})
		j += 1.0
	return coop


static func _sown_bed(state: Dictionary, data: Dictionary, farm: Dictionary, spot: Variant, b: Dictionary, extra: Dictionary) -> Dictionary:
	var bed: Dictionary = Fields.create_bed(state, data, spot.plotId, spot.x, spot.z, extra)
	J.assign(bed, {"soil": "sown", "crop": b.get("crop"), "growth": b.get("growth"), "moisture": 0.7, "sownDay": GameTime.day_of(state.time.minute, data), "weeds": 0.05})
	farm.beds.append(bed)
	return bed


## Wyposażenie startu. opts.hens / opts.eggsInNest nadpisują dane (boty mają własne liczby kur z ai.json).
## Zwraca listę rzeczy postawionych na działce (dla testów).
static func apply_start(state: Dictionary, data: Dictionary, farm = null, start_id = null, opts = {}) -> Variant:
	var o: Dictionary = opts if opts != null else {}
	var def: Dictionary = start_def(data, start_id)
	var S: Dictionary = def.setup
	var id: Variant = start_id if start_id != null and J.truthy(data.starts.starts.get(start_id)) else data.starts.default
	farm.development = {"start": id, "points": 0.0, "owned": def.freeRungs.duplicate()}
	farm.cash += J.nz(def.get("cashBonus"), 0.0)
	for e in J.entries(J.nz(S.get("inventory"), {})):
		farm.inventory[e[0]] = J.nz(farm.inventory.get(e[0]), 0.0) + e[1]
	J.assign(farm.upgrades, J.nz(S.get("upgrades"), {}))
	var built: Array = []
	if J.truthy(S.get("coop")):
		var hens: Variant = J.nz(o.get("hens"), J.nz(S.get("hens"), 2.0))
		var eggs: Variant = J.nz(o.get("eggsInNest"), J.nz(S.get("eggsInNest"), 0.0))
		built.append(_starting_coop(state, data, farm, hens, eggs))
	for b in J.nz(S.get("gardenBeds"), []):
		var spot: Variant = Land.find_garden_spot(state, data, farm)
		if J.truthy(spot):
			built.append(_sown_bed(state, data, farm, spot, b, {"garden": true}))
	if J.truthy(S.get("hutch")):
		var h: Variant = place_start_building(state, data, farm, "hutch")
		if h != null:
			built.append(h)
			for r in J.nz(S.get("rabbits"), []):
				Rabbits.create_rabbit(state, data, farm, h.id, {"breed": J.nz(r.get("breed"), "rabbitGrey"), "role": "buck" if J.eq(r.get("sex"), "m") else "doe", "origin": "start"})
			h.trough = 1.0
	if J.truthy(S.get("pigPen")):
		var pen: Variant = place_start_building(state, data, farm, "pigPen")
		if pen != null:
			built.append(pen)
			var i := 0.0
			while i < J.nz(S.get("piglets"), 1.0):
				Livestock.create_beast(state, data, farm, pen.id, {"species": "pig", "role": "fattener", "breed": "whitePig", "origin": "start", "ageDays": 30.0, "weight": J.nz(S.get("pigletWeight"), data.livestock.pig.pigletWeight)})
				i += 1.0
			pen.trough = 1.0
	for b in J.nz(S.get("potatoPatch"), []):
		var spot: Variant = Land.find_garden_spot(state, data, farm)
		if J.truthy(spot):
			built.append(_sown_bed(state, data, farm, spot, b, {"garden": true, "patch": true}))
	var k := 0.0
	while k < J.nz(S.get("hives"), 0.0):
		var hive: Variant = place_start_building(state, data, farm, "hive")
		if hive == null:
			break
		built.append(hive)
		var slot: Variant = Apiary.free_hive_slot(data, farm)
		if J.truthy(slot):
			var copts := {"queen": "carnica", "origin": "start"}
			# JS: strength: S.colonyStrength – undefined = wartość domyślna w createColony
			if S.get("colonyStrength") != null:
				copts["strength"] = S.colonyStrength
			Apiary.create_colony(state, data, farm, slot, copts)
		k += 1.0
	return built


# ---------- cechy działki ze świata ----------
static func _overlap(a: Array, b: Array) -> bool:
	return a[0] < b[2] and a[2] > b[0] and a[1] < b[3] and a[3] > b[1]


## Wolny prostokąt w×d na działce (szukamy od strony przeciwnej do domu).
static func _find_area(state: Dictionary, data: Dictionary, farm: Dictionary, w: float, d: float, extra_blocked: Array = []) -> Variant:
	var plot: Dictionary = Land.plot_def(data, farm.plotId)
	var x0: float = plot.rect[0]
	var z0: float = plot.rect[1]
	var x1: float = plot.rect[2]
	var z1: float = plot.rect[3]
	var blocked: Array = []
	blocked.append_array(J.nz(plot.get("reserved"), []))
	for o in Land.occupied_rects(state, data, farm.plotId):
		blocked.append(o.rect)
	blocked.append_array(extra_blocked)
	# zostawiamy pas przy bramie na drogę
	var gate: Variant = plot.get("gate")
	if J.truthy(gate):
		blocked.append([gate.x - 3.0, z0, gate.x + 3.0, z0 + 6.0])
	var x := x1 - 1.0 - w / 2.0
	while x >= x0 + 1.0 + w / 2.0:
		var z := z1 - 1.0 - d / 2.0
		while z >= z0 + 1.0 + d / 2.0:
			var r := [x - w / 2.0, z - d / 2.0, x + w / 2.0, z + d / 2.0]
			var hit := false
			for b in blocked:
				if _overlap(r, [b[0] - 1.0, b[1] - 1.0, b[2] + 1.0, b[3] + 1.0]):
					hit = true
					break
			if not hit:
				return {"x": x, "z": z, "rect": r}
			z -= 1.0
		x -= 1.0
	return null


## Kładzie cechy działki gracza (stary sad, staw, łąka kwietna, ruina stodoły, skraj lasu) i modyfikatory świata.
## Wołane po apply_start, więc nie zasłania wyposażenia startu.
static func apply_world_to_farm(state: Dictionary, data: Dictionary, farm = null, world = null) -> Variant:
	var G: Dictionary = data.worldgen
	var mods: Array = []
	for m in J.nz(farm.get("mods"), []):
		if not J.eq(m.get("source"), "world"):
			mods.append(m)
	mods.append_array(Worldgen.world_mods(data, world))
	farm.mods = mods
	farm.features = []
	var rs := {"rng": float(J.to_uint32(world.featureSeed))}
	for ftype in world.features:
		var def: Dictionary = G.features.defs[ftype]
		var f := {"id": "feat" + J.str(state.nextId), "type": ftype, "plotId": farm.plotId}
		state.nextId += 1.0
		if J.truthy(def.get("edge")):
			f["edge"] = "back" # las za tylnym płotem – widok sadzi tam drzewa
			farm.features.append(f)
			continue
		var w: float = def.area[0]
		var d: float = def.area[1]
		var spot: Variant = _find_area(state, data, farm, w, d)
		if spot == null:
			continue
		J.assign(f, {"x": spot.x, "z": spot.z, "w": w, "d": d})
		if J.truthy(def.get("trees")):
			# stary sad: drzewa stoją w obszarze, sam obszar nie blokuje (drzewa mają własne miejsca)
			var n := SimRng.random_int(rs, def.trees.count[0], def.trees.count[1])
			var cols := ceilf(n / 2.0)
			var i := 0.0
			while i < n:
				var tx: float = spot.x - w / 2.0 + 2.0 + fmod(i, cols) * ((w - 4.0) / maxf(1.0, cols - 1.0))
				var tz: float = spot.z - d / 2.0 + 2.0 + floorf(i / cols) * (d - 4.0)
				var kinds: Array = def.trees.kinds
				var kind: Variant = kinds[int(floorf(SimRng.random(rs) * float(kinds.size())))]
				var age := SimRng.random_int(rs, def.trees.age[0], def.trees.age[1])
				Orchard.create_tree(state, data, farm, {"kind": kind, "plotId": farm.plotId, "x": J.round(tx * 2.0) / 2.0, "z": J.round(tz * 2.0) / 2.0, "age": age, "old": true})
				i += 1.0
		else:
			f["rect"] = spot.rect
		farm.features.append(f)
	return null


## Remont zrujnowanej stodoły: stodoła (barn) w miejscu ruiny za ułamek ceny.
static func ruin_repair_price(data: Dictionary, feature) -> Variant:
	var def: Dictionary = data.worldgen.features.defs[feature.type]
	var b: Dictionary = data.buildings[def.building]
	return J.round(b.levels[0].cost * def.repairFactor)


## Dodatki scenariusza do startu: gotówka, szczeble, kury, króliki, ule, zapasy (scenarios.json → setup).
static func apply_scenario_setup(state: Dictionary, data: Dictionary, farm, def) -> Variant:
	var S: Dictionary = J.nz(def.get("setup"), {})
	if def.has("cash"):
		farm.cash = def.cash
	for id in J.nz(S.get("extraRungs"), []):
		if not J.includes(farm.development.owned, id):
			farm.development.owned.append(id)
	for e in J.entries(J.nz(S.get("inventory"), {})):
		farm.inventory[e[0]] = J.nz(farm.inventory.get(e[0]), 0.0) + e[1]
	J.assign(farm.upgrades, J.nz(S.get("upgrades"), {}))
	# modyfikatory scenariusza (np. bardzo bogata okolica dla pszczół)
	if S.get("mods") != null:
		var mods: Array = []
		for m in J.nz(farm.get("mods"), []):
			if not J.eq(m.get("source"), "scenario"):
				mods.append(m)
		for m in S.mods:
			mods.append(J.merged(m, {"source": "scenario"}))
		farm.mods = mods
	var coop: Variant = J.at(farm.coops, 0)
	if coop != null and J.truthy(S.get("hens")):
		while _adult_hen_count(farm) < S.hens:
			var age: float = data.balance.hens.boughtAgeDays + SimRng.random_int(state, 0.0, 10.0)
			SimState.create_animal(state, data, farm, coop.id, {"ageDays": age, "origin": "start"})
	if J.truthy(S.get("hutch")):
		var h: Variant = place_start_building(state, data, farm, "hutch")
		if h != null:
			for r in J.nz(S.get("rabbits"), []):
				Rabbits.create_rabbit(state, data, farm, h.id, {"breed": J.nz(r.get("breed"), "rabbitGrey"), "role": "buck" if J.eq(r.get("sex"), "m") else "doe", "origin": "start"})
			h.trough = 1.0
	# ule startu (np. Pasieka) dostają siłę ze scenariusza, a brakujące ule dostawiamy
	for h in farm.hives:
		if J.truthy(S.get("colonyStrength")):
			h.strength = S.colonyStrength
	while float(farm.hives.size()) < J.nz(S.get("hives"), 0.0):
		var hive: Variant = place_start_building(state, data, farm, "hive")
		if hive == null:
			break
		var slot: Variant = Apiary.free_hive_slot(data, farm)
		if J.truthy(slot):
			Apiary.create_colony(state, data, farm, slot, {"queen": "carnica", "strength": J.nz(S.get("colonyStrength"), data.bees.colony.startStrength), "origin": "start"})
	return null


static func _adult_hen_count(farm: Dictionary) -> float:
	var n := 0.0
	for a in farm.animals:
		if J.eq(a.get("stage"), "adult") and J.eq(a.get("sex"), "hen"):
			n += 1.0
	return n
