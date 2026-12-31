extends TestCase
## Zapis gry i migracje starych wersji – odpowiednik tests/save.test.js (+ migracje z tests/stage4.test.js i tests/trade.test.js).
## Wersja GDScript nie rzuca wyjątków: uszkodzony zapis daje {"error": "…"}.

const P := TestUtil.P

## Prawdziwy kształt zapisu z etapu 1 (wersja 1).
const V1_SAVE := """{
	"version": 1, "savedAt": "2026-12-02T16:00:00.000Z", "ui": {"tutorialStep": 4},
	"state": {
		"version": 1, "seed": 20240601, "rng": 123456789, "time": {"minute": 3000}, "nextId": 6, "villageId": "kokoszkowo",
		"player": {"cash": 37.5, "inventory": {"egg": 7, "feed": 2}},
		"coops": [{"id": "coop1", "type": "coopSmall", "nest": [2900, 2950], "feeder": 12}],
		"hens": [
			{"id": "hen2", "name": "Zosia", "coopId": "coop1", "variant": "white", "fedToday": true, "hungryDays": 0, "layAt": null},
			{"id": "hen3", "name": "Kazia", "coopId": "coop1", "variant": "brown", "fedToday": false, "hungryDays": 1, "layAt": 700},
			{"id": "hen5", "name": "Halinka", "coopId": "coop1", "variant": "ginger", "fedToday": true, "hungryDays": 0, "layAt": null}
		],
		"goals": {"completed": []},
		"stats": {"eggsLaid": 20, "eggsCollected": 18, "eggsSpoiled": 1, "eggsSold": 15, "feedBought": 2, "feedUsedPortions": 30, "hensBought": 1, "moneyEarned": 15, "moneySpent": 36}
	}
}"""


func _load(text: String, data: Dictionary) -> Variant:
	var res := Simulation.from_save(text, data)
	if not check(not res.has("error"), "wczytanie: %s" % [res.get("error")]):
		return null
	return res


func test_round_trip_same_game() -> void:
	var a := TestUtil.new_sim({"seed": 11.0, "events": true})
	# JS: 3 dni + 123 min, potem 5 dni; tutaj 2 + 3 (bot, losowość i zdarzenia i tak pracują)
	a.advance(2 * TestUtil.day() + 123)
	var res: Variant = _load(a.to_save({"ui": {"tutorialStep": 2.0}}), a.data)
	if res == null:
		return
	var b: Simulation = res.sim
	check_eq(res.save.ui.tutorialStep, 2.0, "ui.tutorialStep")
	a.advance(3 * TestUtil.day())
	b.advance(3 * TestUtil.day())
	check(J.stringify(b.state) == J.stringify(a.state), "stan po wczytaniu rozjechał się")


func test_v1_save_becomes_player_farm() -> void:
	var data := SimData.game_data()
	var res: Variant = _load(V1_SAVE, data)
	if res == null:
		return
	var sim: Simulation = res.sim
	var save: Dictionary = res.save
	check_eq(save.version, SimState.SAVE_VERSION, "wersja")
	check_eq(save.migratedFrom, 1.0, "migratedFrom")
	check_eq(save.ui.tutorialStep, 4.0, "ui")
	var farm: Dictionary = sim.farm(P)
	check_eq(farm.ownerType, "player", "ownerType")
	check_eq(farm.cash, 37.5, "gotówka")
	check_eq(farm.inventory.egg, 7.0, "jajka")
	check_eq(farm.inventory.feed, 2.0, "pasza")
	check_eq(farm.animals.map(func(a): return a.name), ["Zosia", "Kazia", "Halinka"], "kury")
	check_eq(farm.coops[0].nest.size(), 2, "gniazdo")
	check_eq(farm.coops[0].nest[0].laidAt, 2900.0, "laidAt")
	check_eq(farm.coops[0].nest[0].fertile, false, "fertile")
	check_eq(sim.state.time.minute, 3000.0, "minuta")
	check_eq(sim.state.farms.size(), 3, "dochodzą Heniek i Grażyna")
	# gra po migracji działa dalej
	sim.advance(2 * TestUtil.day())
	check(sim.dispatch({"type": "buy", "farmId": P, "item": "feed", "qty": 1.0}).ok, "zakup po migracji")


func test_broken_save_gives_readable_error() -> void:
	var r1 := Simulation.from_save("nie json")
	check(r1.has("error") and String(r1.error).contains("uszkodzony"), "błąd: %s" % [r1.get("error")])
	var r2 := Simulation.from_save("{\"a\":1}")
	check(r2.has("error"), "brak błędu dla obcego JSON")
	var r3 := Simulation.from_save("{\"version\": 99, \"state\": {\"a\": 1}}")
	check(r3.has("error"), "brak błędu dla nowszej wersji")


func test_bots_use_same_dispatch() -> void:
	var sim := TestUtil.new_sim()
	var by_farm := {}
	sim.on_dispatch = func(cmd, _r) -> void:
		var id := J.str(cmd.get("farmId"))
		by_farm[id] = by_farm.get(id, 0) + 1
	sim.advance(2 * TestUtil.day())
	check(by_farm.get("farm2", 0) > 0, "Heniek nie wysłał poleceń")
	check(by_farm.get("farm3", 0) > 0, "Grażyna nie wysłała poleceń")
	check_eq(sim.dispatch({"type": "buyHen"}).get("error"), "unknownFarm", "bez farmId nic się nie da")


func test_v3_save_gets_stage4_fields() -> void:
	var sim := TestUtil.new_sim()
	var save: Dictionary = J.parse_json(SaveGame.serialize_save(sim.state))
	# „cofamy” zapis do wersji 3
	save["version"] = 3.0
	save.state.erase("weather")
	save.state.erase("town")
	for f in save.state.farms:
		for k in ["helpers", "beds", "meadows", "buildings", "livestock", "machines", "work", "milk", "pumpkins", "spoilAcc", "dairyReserve", "insurance", "grazeShare", "fliesUntil"]:
			f.erase(k)
		for k in ["wheat", "barley", "potato", "cabbage", "pumpkin", "silage", "hay", "straw", "milk", "manure", "fertilizer", "fuel"]:
			f.inventory.erase(k)
		f["helper"] = null
	save.state.farms[0]["helper"] = {"name": "Zbyszek", "skill": 0.6, "tasks": {"collectEggs": true, "water": true, "clean": true, "feed": true, "buyFeed": false}, "hiredDay": 3.0, "absentToday": false, "absentReason": "", "daysWorked": 5.0}
	var loaded: Variant = SaveGame.deserialize_save(J.stringify(save), sim.data)
	if not check(loaded is Dictionary and not loaded.has("error"), "wczytanie: %s" % [loaded]):
		return
	check_eq(loaded.version, SimState.SAVE_VERSION, "wersja")
	var farm: Dictionary = loaded.state.farms[0]
	check(not farm.has("helper"), "stary pomocnik usunięty")
	check_eq(farm.helpers.size(), 1, "lista pomocników")
	check_eq(farm.helpers[0].name, "Zbyszek", "imię")
	check(farm.helpers[0].skills.poultry >= 0.6, "umiejętność drobiu")
	check_eq(farm.beds, [], "zagony")
	check_eq(farm.inventory.hay, 0.0, "siano")
	check(J.truthy(loaded.state.weather.get("today")), "pogoda")
	check(J.truthy(loaded.state.town.grain.get("wheat")), "miasteczko")
	# gra po wczytaniu działa dalej
	var sim2 := Simulation.new(loaded.state, sim.data)
	sim2.advance(2 * TestUtil.day())
	check(sim2.day() > 2.0, "dzień po wczytaniu")


func test_v4_save_animals_get_place() -> void:
	var a := TestUtil.new_sim({"seed": 5.0})
	var farm: Dictionary = a.farm(P)
	TestUtil.set_level(farm, 14.0)
	farm["cash"] = 9000.0
	a.state.land.owners["p_n2"] = P
	check(a.dispatch({"type": "build", "farmId": P, "kind": "cowshed", "plotId": "p_n2", "x": 34.0, "z": -66.0, "rot": 0.0}).ok, "budowa obory")
	var shed: Dictionary = farm.buildings.back()
	check(a.dispatch({"type": "buyLivestock", "farmId": P, "kind": "cow", "breed": "polishRed", "buildingId": shed.id}).ok, "kupno krowy")
	farm.machines["tractor"] = {"model": "old", "condition": 1.0}
	# „cofamy” zapis do wersji 4
	var save: Dictionary = J.parse_json(a.to_save())
	save["version"] = 4.0
	save.state["version"] = 4.0
	for f in save.state.farms:
		for b in J.nz(f.get("livestock"), []):
			b.erase("place")
			b.erase("trip")
		if f.get("machines") != null and f.machines.get("tractor") != null:
			f.machines.tractor.erase("at")
			f.machines.tractor.erase("trip")
		f.erase("herdNext")
	var res: Variant = _load(J.stringify(save), a.data)
	if res == null:
		return
	var b: Simulation = res.sim
	check_eq(b.state.version, SimState.SAVE_VERSION, "wersja stanu")
	var cow: Dictionary = b.farm(P).livestock[0]
	check_eq(cow.place, "inside", "krowa w oborze")
	check(cow.has("trip") and cow.trip == null, "trip = null")
	check(b.farm(P).machines.tractor.has("at") and b.farm(P).machines.tractor.at == null, "ciągnik bez pozycji")
	# do południa następnego dnia (pogoda bez burzy) – krowa jest na dworze albo w drodze
	b.state.weather["today"] = {"type": "sun"}
	var d := float(TestUtil.day())
	var target := (floorf(b.state.time.minute / d) + 1.0) * d + 12.0 * 60.0
	while b.state.time.minute < target:
		b.step()
	var c: Dictionary = b.farm(P).livestock[0]
	if not ["storm", "snow"].has(b.state.weather.today.type) and not J.truthy(c.get("sickUntil")):
		var where: Variant = c.trip.get("to") if c.get("trip") != null else c.place
		check(where != "inside", "krowa nie wyszła")


func test_v5_save_becomes_kurnik_start() -> void:
	var a := TestUtil.new_sim({"seed": 7.0})
	a.farm(P)["level"] = 9.0
	var save: Dictionary = J.parse_json(a.to_save())
	save["version"] = 5.0
	save.state["version"] = 5.0
	for f in save.state.farms:
		f.erase("development")
		f.erase("mods")
	var res: Variant = _load(J.stringify(save), a.data)
	if res == null:
		return
	var b: Simulation = res.sim
	check_eq(b.state.version, SimState.SAVE_VERSION, "wersja")
	var p: Dictionary = b.farm(P)
	check_eq(p.development.start, "kurnik", "start")
	check_eq(p.development.points, 0.0, "punkty")
	var data := SimData.game_data()
	# na poziomie 9 stara drabina dawała: inkubator (6), pole (7), ciągnik (8), oborę (9)
	for f in ["coop", "incubator", "field", "tractor", "cowshed"]:
		check(Progression.is_unlocked(data, p, f), "odblokowane: " + f)
	# a jeszcze nie: chlewika (10), kombajnu (12), nowych gałęzi
	for f in ["pigsty", "combine", "rabbits", "bees"]:
		check(not Progression.is_unlocked(data, p, f), "zablokowane: " + f)
	# boty na poziomie 1 mają tylko kurnik
	check_eq(b.farm("farm2").development.owned, ["poultry1"], "szczeble bota")


func test_v7_stall_becomes_goods_shape() -> void:
	var sim := TestUtil.new_sim()
	var save: Dictionary = J.parse_json(SaveGame.serialize_save(sim.state))
	save["version"] = 7.0
	for f in save.state.farms:
		f["stall"] = {"egg": 4.0, "price": 2.1}
		f.erase("autoSell")
	save.state.market.items.erase("rabbit")
	var res: Variant = _load(J.stringify(save), sim.data)
	if res == null:
		return
	var loaded: Simulation = res.sim
	var f := TestUtil.player(loaded)
	check_eq(f.stall.goods.egg, 4.0, "stall.goods.egg")
	check_eq(f.stall.prices.egg, 2.1, "stall.prices.egg")
	check_eq(f.autoSell, {}, "autoSell")
	check(J.truthy(loaded.state.market.items.get("rabbit")), "rynek królików")
	loaded.advance(TestUtil.day())


## Autozapis po kawałku (game/save_job.gd) daje dokładnie ten sam tekst co zwykły zapis.
func test_sliced_save_is_identical() -> void:
	var sim := TestUtil.new_sim({"seed": 4.0})
	sim.advance(1440)
	var data := SaveGame.save_data(sim.state, {"savedAt": "2026-01-01T00:00:00Z", "ui": {"speed": 1.0, "opis": "a \"b\" ż\n", "puste": {}, "lista": []}})
	var job: RefCounted = load("res://game/save_job.gd").new(data.duplicate(true))
	var steps := 1
	while not job.step(200):
		steps += 1
	check(steps > 1, "praca podzielona na kawałki")
	check(job.text() == J.stringify(data), "tekst identyczny")
