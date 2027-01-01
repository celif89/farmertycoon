class_name DebugTools
extends RefCounted
## Narzędzia testowe (F9) – odpowiedniki debug* z src/main.js. Zmieniają stan gry poza zasadami,
## więc tylko do testów i zrzutów ekranu (panel F9 w trybie deweloperskim).
## Wszystkie funkcje biorą autoload Game (g) – po zmianie stanu emitują zdarzenia przez g.sim.emit.

const Agromax := preload("res://sim/agromax.gd")


## Przewija czas o `minutes` minut gry (krok po kroku, jak w grze).
static func skip_time(g: Node, minutes: int) -> void:
	for i in minutes:
		g.sim.step()


## Podnosi poziom gracza do co najmniej `level` (z odpowiadającymi mu szczeblami drzewka).
static func level(g: Node, lvl: int) -> void:
	var p: Dictionary = g.sim.player()
	var events := []
	while float(p.level) < lvl:
		Progression.add_xp_raw(g.data, p, 200.0, "debug", events)
	Progression.set_legacy_level(g.data, p, p.level)
	g.sim.emit(events)


## Całe drzewko rozwoju od razu.
static func unlock_tree(g: Node) -> void:
	var p: Dictionary = g.sim.player()
	var owned := []
	for b in g.data.development.branches:
		for r in b.rungs:
			owned.append(r.id)
	p.development["owned"] = owned


## Przewija do dnia `day_in_season` pory roku `season_idx` (0 wiosna … 3 zima), godz. `hour`.
static func skip_to_season_day(g: Node, season_idx: int, day_in_season: int = 1, hour: float = 7.0) -> void:
	var t: Dictionary = g.data.balance.time
	var mpd := int(t.minutesPerDay)
	var per := int(t.daysPerSeason)
	var per_year: int = per * (t.seasons as Array).size()
	var cal: Dictionary = g.sim.calendar()
	var now_idx: int = int(cal.seasonIndex) * per + (int(cal.dayInSeason) - 1)
	var days: int = season_idx * per + (day_in_season - 1) - now_idx
	if days <= 0:
		days += per_year
	var minute := int(g.sim.state.time.minute)
	skip_time(g, days * mpd - (minute % mpd) + int(hour * 60.0))


## Ciągnik z narzędziami i paliwem.
static func give_tractor(g: Node) -> void:
	level(g, 8)
	var p: Dictionary = g.sim.player()
	var m: Dictionary = p.machines
	m["tractor"] = {"model": "old", "condition": 0.9, "brokenUntil": 0.0, "broken": false, "hours": 0.0}
	for t in ["plow", "seeder", "trailer", "mower", "sprayer"]:
		m.tools[t] = true
	p.inventory["fuel"] = float(p.inventory.get("fuel", 0.0)) + 60.0


## Gotowe zagony: wytycza pole (jeśli go nie ma) i obsiewa puste zagony kolejnymi uprawami.
static func ensure_beds(g: Node) -> void:
	var p: Dictionary = g.sim.player()
	if (p.beds as Array).is_empty():
		level(g, 7)
		p["cash"] = float(p.cash) + 200.0
		g.sim.dispatch({"type": "layoutField", "farmId": p.id, "plotId": p.plotId})
	var crops: Array = (g.data.crops.crops as Dictionary).keys()
	var i := 0
	for b in p.beds:
		if b.get("crop") == null:
			b["soil"] = "sown"
			b["crop"] = crops[i % crops.size()]
			b["growth"] = 0.1
			b["sownDay"] = g.sim.calendar().day
		i += 1


## Uprawy rosną o `amount` (1 = wszystko dojrzałe).
static func grow(g: Node, amount: float) -> void:
	ensure_beds(g)
	for b in g.sim.player().beds:
		if b.get("crop") != null:
			b["growth"] = minf(1.0, float(b.growth) + amount)


## Pogoda na dziś: "storm" | "drought" | "hail" | "rain" | "sunny" …
static func weather(g: Node, kind: String) -> void:
	var st: Dictionary = g.sim.state
	var today: Dictionary = st.weather.get("today") if st.weather.get("today") != null else {"day": g.sim.calendar().day}
	today = today.duplicate()
	today["type"] = "storm" if kind == "hail" else kind
	today["hail"] = kind == "hail"
	st.weather["today"] = today
	g.sim.emit([{"type": "weatherChanged", "day": today.day, "weather": today.type, "hail": today.hail}])


## „Rozbudowane gospodarstwo”: 40 kur, 10 krów, 10 świń, 30 zagonów – test wydajności i wyglądu.
static func big_farm(g: Node) -> void:
	var st: Dictionary = g.sim.state
	var data: Dictionary = g.data
	var p: Dictionary = g.sim.player()
	level(g, 14)
	p["cash"] = float(p.cash) + 20000.0
	var go := func(cmd: Dictionary) -> bool:
		cmd["farmId"] = p.id
		return bool(g.sim.dispatch(cmd).get("ok", false))
	var coop_levels: Array = data.buildings.coop.levels
	var coop_cap := func() -> float:
		var s := 0.0
		for c in p.coops:
			s += float(coop_levels[int(c.level) - 1].capacity)
		return s
	for c in p.coops:
		while int(c.level) < coop_levels.size() and go.call({"type": "upgradeCoop", "coopId": c.id}):
			pass
	for n in 6:
		if coop_cap.call() >= 42.0:
			break
		var spot: Variant = Land.find_free_spot(st, data, p, float(coop_levels.size()), "coop")
		if spot == null:
			spot = Land.find_free_spot(st, data, p, 1.0, "coop")
		if spot == null or not go.call({"type": "buildCoop", "plotId": spot.plotId, "x": spot.x, "z": spot.z, "rot": spot.rot}):
			break
		var c: Dictionary = p.coops[-1]
		while int(c.level) < coop_levels.size() and go.call({"type": "upgradeCoop", "coopId": c.id}):
			pass
	var adults := func() -> int:
		var k := 0
		for a in p.animals:
			if a.stage == "adult" and a.sex == "hen":
				k += 1
		return k
	for i in 80:
		if adults.call() >= 40 or not go.call({"type": "buyHen"}):
			break
	var for_sale := []
	var auction: Variant = st.land.get("auction")
	for id in Land.plots_for_sale(st, data):
		if auction == null or auction.get("plotId") != id:
			for_sale.append(id)
	var barn_plot: Variant = for_sale.pop_front() if not for_sale.is_empty() else null
	if barn_plot != null:
		go.call({"type": "buyPlot", "plotId": barn_plot})
	for kind in ["cowshed", "pigsty"]:
		if _building(p, kind).is_empty():
			var spot: Variant = Land.find_free_spot(st, data, p, 3.0, kind, {"plots": [barn_plot] if barn_plot != null else null})
			if spot == null and not for_sale.is_empty():
				var extra: String = for_sale.pop_front()
				if go.call({"type": "buyPlot", "plotId": extra}):
					spot = Land.find_free_spot(st, data, p, 3.0, kind, {"plots": [extra]})
			if spot == null:
				spot = Land.find_free_spot(st, data, p, 3.0, kind)
			if spot == null:
				spot = Land.find_free_spot(st, data, p, 1.0, kind)
			if spot != null:
				var cmd: Dictionary = {"type": "build", "kind": kind}
				cmd.merge(spot)
				go.call(cmd)
		var b := _building(p, kind)
		if not b.is_empty():
			while go.call({"type": "upgradeBuilding", "buildingId": b.id}):
				pass
	for plot_id in for_sale:
		if (p.beds as Array).size() >= 30:
			break
		go.call({"type": "buyPlot", "plotId": plot_id})
		go.call({"type": "layoutField", "plotId": plot_id})
	if (p.beds as Array).size() < 30:
		go.call({"type": "layoutField", "plotId": p.plotId})
	var cs := _building(p, "cowshed")
	var ps := _building(p, "pigsty")
	for i in 10:
		if not cs.is_empty():
			go.call({"type": "buyLivestock", "kind": "cow", "breed": "holstein" if i % 3 != 0 else "polishRed", "buildingId": cs.id})
		if not ps.is_empty():
			go.call({"type": "buyLivestock", "kind": "sow" if i < 2 else "piglet", "breed": ["whitePig", "pulawska", "zlotnicka"][i % 3], "buildingId": ps.id})
	give_tractor(g)
	ensure_beds(g)
	for b in p.beds:
		if b.get("crop") != null:
			b["growth"] = 0.2 + float(absi(int(J.round(float(b.x) * 3.0 + float(b.z)))) % 9) / 10.0
	p.inventory["hay"] = float(p.inventory.get("hay", 0.0)) + 40.0
	p.inventory["feed"] = float(p.inventory.get("feed", 0.0)) + 40.0
	p.inventory["barley"] = float(p.inventory.get("barley", 0.0)) + 60.0


## Etap 7.1: po jednym warsztacie każdego rodzaju i składniki na wszystkie przepisy.
static func workshops(g: Node) -> void:
	var p: Dictionary = g.sim.player()
	p.level = maxf(p.level, 11.0)
	unlock_tree(g)
	p["cash"] = float(p.cash) + 5000.0
	for kind in g.data.processing.buildings:
		if p.buildings.any(func(b: Dictionary) -> bool: return b.type == kind):
			continue
		var spot: Variant = Land.find_free_spot(g.sim.state, g.data, p, 1.0, kind, {})
		if spot != null:
			g.sim.dispatch(J.merged({"type": "build", "farmId": p.id, "kind": kind}, spot))
	for r in g.data.processing.recipes:
		var inp: Dictionary = g.data.processing.recipes[r]["in"]
		for item in inp:
			if item == "milk":
				p.milk.append({"l": 30.0, "q": 1.0, "at": g.sim.state.time.minute})
			p.inventory[item] = float(J.nz(p.inventory.get(item), 0.0)) + 30.0


## Etap 7.2: AGROMAX działa (z promocją od dziś i autobusem w drodze), a w spiżarni są wyroby na degustacje.
static func agromax(g: Node) -> void:
	var farm: Dictionary = g.sim.player()
	if not farm.get("region") is Dictionary:
		return
	var events := []
	Agromax.open_store(g.sim.state, g.data, farm, events)
	var A: Dictionary = farm.region.agro
	if A.promo == null:
		Agromax.start_promo(g.sim.state, g.data, farm, events)
		A.promo.from -= 1.0
	if A.bus == null:
		Agromax.start_bus(g.sim.state, g.data, farm, events)
	for item in ["jamStrawberry", "bread", "mayo"]:
		farm.inventory[item] = float(J.nz(farm.inventory.get(item), 0.0)) + 20.0
	g.sim.emit(events)


## Etap 7.3: plebiscyt, zarządca i drogi do potęgi otwarte (bez fabuły).
static func potega(g: Node) -> void:
	var farm: Dictionary = g.sim.player()
	if not farm.get("region") is Dictionary:
		return
	var events := []
	preload("res://sim/manager.gd").open(g.data, farm, events)
	preload("res://sim/glory.gd").open(g.sim.state, g.data, farm, events)
	g.sim.emit(events)
	g.dispatch({"type": "joinLeague"})
	if farm.manager.person == null:
		g.dispatch({"type": "hireManager", "person": "zenon"})


## Gospodarstwo z każdą gałęzią etapu 5 – do zrzutów widoku gałęzi: ogródek (grządki z warzywami), króliczarnia z wybiegiem
## i królikami (dorosłe różnych ras i młode), ule z rodzinami, zagroda dla świnki, tunel foliowy, stragan, a na dokupionej
## działce obok: stary sad, młode drzewa (jabłoń, grusza, śliwa, wiśnia, lipa, akacja), staw, łąka kwietna, ruina stodoły
## i skraj lasu. Zmienia stan poza zasadami (debug) – drzewa i cechy działki wstawia wprost.
static func all_branches(g: Node) -> void:
	var st: Dictionary = g.sim.state
	var data: Dictionary = g.data
	var p: Dictionary = g.sim.player()
	unlock_tree(g)
	p["cash"] = float(p.cash) + 50000.0
	var go := func(cmd: Dictionary) -> bool:
		cmd["farmId"] = p.id
		return bool(g.sim.dispatch(cmd).get("ok", false))
	var count := func(kind: String) -> int:
		var n := 0
		for b in p.get("buildings", []):
			if b.type == kind:
				n += 1
		return n
	# budynki gałęzi na działce domowej (tyle, ile brakuje)
	for want in [["hutch", 1], ["hive", 3], ["pigPen", 1], ["roadStand", 1], ["greenhouse", 1]]:
		var kind: String = want[0]
		while count.call(kind) < int(want[1]):
			var spot: Variant = Land.find_free_spot(st, data, p, 2.0 if kind == "hutch" else 1.0, kind, {"plots": [p.plotId]})
			if spot == null:
				break
			var cmd: Dictionary = {"type": "build", "kind": kind}
			cmd.merge(spot)
			if not go.call(cmd):
				break
	# króliczarnia z wybiegiem (poziom 2) i króliki różnych ras, także młode
	var hutch := _building(p, "hutch")
	if not hutch.is_empty():
		while int(hutch.level) < 2 and go.call({"type": "upgradeBuilding", "buildingId": hutch.id}):
			pass
		for r in [["rabbitGrey", "doe"], ["rabbitWhite", "buck"], ["rabbitLop", "doe"], ["rabbitGrey", "kit"], ["rabbitWhite", "kit"], ["rabbitGrey", "kit"]]:
			if Capacity.free_places(data, p, hutch) < 1.0:
				break
			Rabbits.create_rabbit(st, data, p, hutch.id, {"breed": r[0], "role": r[1], "origin": "start", "ageDays": 14.0 if r[1] == "kit" else null})
	# rodziny pszczele w ulach (silne – dużo pszczół w powietrzu)
	for i in 4:
		if not go.call({"type": "buyColony"}):
			break
	for h in p.get("hives", []):
		h["strength"] = 0.9
	# grządki w ogródku z warzywami
	var garden_crops: Array = []
	for id in data.crops.crops:
		if data.crops.crops[id].get("garden", false):
			garden_crops.append(id)
	for i in 6:
		var spot: Variant = Land.find_garden_spot(st, data, p)
		if spot == null or not go.call({"type": "buildBed", "garden": true, "plotId": spot.plotId, "x": spot.x, "z": spot.z}):
			break
	var k := 0
	for b in p.beds:
		if b.get("garden", false) and b.get("crop") == null and not garden_crops.is_empty():
			b["soil"] = "sown"
			b["crop"] = garden_crops[k % garden_crops.size()]
			b["growth"] = 0.45 + 0.1 * float(k % 5)
			b["sownDay"] = g.sim.calendar().day
			k += 1
	# druga działka (najbliższa wolna): sad, staw, łąka kwietna, ruina stodoły i skraj lasu
	var home: Array = Land.plot_def(data, p.plotId).rect
	var hc := Vector2((home[0] + home[2]) / 2.0, (home[1] + home[3]) / 2.0)
	var best: Variant = null
	var best_d := INF
	var auction: Variant = st.land.get("auction")
	for id in Land.plots_for_sale(st, data):
		if auction != null and auction.get("plotId") == id:
			continue
		var r: Array = Land.plot_def(data, id).rect
		var d := hc.distance_to(Vector2((r[0] + r[2]) / 2.0, (r[1] + r[3]) / 2.0))
		if d < best_d and r[2] - r[0] >= 28.0 and r[3] - r[1] >= 22.0:
			best = id
			best_d = d
	if best == null or not go.call({"type": "buyPlot", "plotId": best}):
		return
	var pr: Array = Land.plot_def(data, best).rect
	var x0: float = pr[0]
	var z0: float = pr[1]
	var add_feature := func(type: String, x: float, z: float, w: float, d: float, with_rect: bool) -> void:
		var f := {"id": "feat%d" % int(st.nextId), "type": type, "plotId": best, "x": x, "z": z, "w": w, "d": d}
		st["nextId"] = float(st.nextId) + 1.0
		if with_rect:
			f["rect"] = [x - w / 2.0, z - d / 2.0, x + w / 2.0, z + d / 2.0]
		p.features.append(f)
	add_feature.call("ruinedBarn", x0 + 6.5, z0 + 5.5, 9.0, 7.0, true)
	add_feature.call("pond", x0 + 16.5, z0 + 5.0, 7.0, 5.0, true)
	add_feature.call("flowerMeadow", x0 + 25.5, z0 + 5.0, 9.0, 6.0, true)
	add_feature.call("oldOrchard", x0 + 8.0, z0 + 15.5, 10.0, 8.0, false)
	var edge := {"id": "feat%d" % int(st.nextId), "type": "forestEdge", "plotId": best, "edge": "back"}
	st["nextId"] = float(st.nextId) + 1.0
	p.features.append(edge)
	var kinds: Dictionary = data.orchard.kinds
	# stary sad: cztery stare jabłonie i śliwa
	var old := [["apple", 5.0, 13.5], ["apple", 11.0, 13.5], ["plum", 5.0, 18.0], ["apple", 11.0, 18.0]]
	for t in old:
		Orchard.create_tree(st, data, p, {"kind": t[0], "plotId": best, "x": x0 + t[1], "z": z0 + t[2], "age": 320.0, "old": true})
	# młode drzewa różnych gatunków (dorosłe – kwitną i owocują)
	var young := ["apple", "pear", "plum", "cherry", "lime", "acacia"]
	for i in young.size():
		var kd: String = young[i]
		if not kinds.has(kd):
			continue
		var tx: float = x0 + 17.0 + (i % 3) * 4.5
		var tz: float = z0 + 13.0 + floorf(i / 3.0) * 5.0
		Orchard.create_tree(st, data, p, {"kind": kd, "plotId": best, "x": tx, "z": tz, "age": float(kinds[kd].fullDays)})


static func _building(p: Dictionary, kind: String) -> Dictionary:
	for b in p.get("buildings", []):
		if b.type == kind:
			return b
	return {}
