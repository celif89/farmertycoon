class_name DebugTools
extends RefCounted
## Narzędzia testowe (F9) – odpowiedniki debug* z src/main.js. Zmieniają stan gry poza zasadami,
## więc tylko do testów i zrzutów ekranu (panel F9 w trybie deweloperskim).
## Wszystkie funkcje biorą autoload Game (g) – po zmianie stanu emitują zdarzenia przez g.sim.emit.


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


## Gospodarstwo z każdą gałęzią etapu 5 (ogródek, króliki, pasieka, sad, stoisko) – do zrzutów widoku gałęzi.
static func all_branches(g: Node) -> void:
	var st: Dictionary = g.sim.state
	var data: Dictionary = g.data
	var p: Dictionary = g.sim.player()
	unlock_tree(g)
	p["cash"] = float(p.cash) + 20000.0
	for kind in ["hutch", "hive", "hive", "pigPen", "greenhouse", "roadStand"]:
		var spot: Variant = Land.find_free_spot(st, data, p, 1.0, kind)
		if spot != null:
			var cmd: Dictionary = {"type": "build", "farmId": p.id, "kind": kind}
			cmd.merge(spot)
			g.sim.dispatch(cmd)


static func _building(p: Dictionary, kind: String) -> Dictionary:
	for b in p.get("buildings", []):
		if b.type == kind:
			return b
	return {}
