extends TestCase
## Etap 7.1: warsztaty – dane, porcje, odbiór, powtarzanie, budzik, obchód, rozbiórka, zapis, handel.

const P := TestUtil.P
const Processing := preload("res://sim/processing.gd")
const Region := preload("res://sim/region.gd")
const Relocate := preload("res://sim/relocate.gd")


func _sim(kind: String = "kitchen", level: float = 1.0) -> Simulation:
	var sim := TestUtil.new_sim({"seed": 7.0})
	sim.enable_region(false)
	var farm := TestUtil.player(sim)
	TestUtil.set_level(farm, 12.0)
	farm.cash = 5000.0
	if kind != "":
		farm.buildings.append({"id": "w1", "type": kind, "plotId": farm.plotId, "x": 30.0, "z": 30.0, "rot": 0.0, "level": level})
	return sim


func _do(sim: Simulation, cmd: Dictionary) -> Dictionary:
	return sim.dispatch(J.merged(cmd, {"farmId": P}))


func _start(sim: Simulation, recipe: String, more: Dictionary = {}) -> Dictionary:
	return _do(sim, J.merged({"type": "startBatch", "buildingId": "w1", "recipe": recipe}, more))


## Przesuwa zegar bez symulowania całej wsi.
func _later(sim: Simulation, hours: float) -> Array:
	sim.state.time.minute += hours * 60.0
	var ev: Array = []
	Processing.processing_minute(sim.state, sim.data, ev)
	return ev


func test_shared_data_untouched() -> void:
	var base := SimData.game_data()
	check(not base.items.has("bread") and not base.buildings.has("kitchen"), "dane wspólne bez wyrobów")
	check_eq(base.balance.trade.categories.size() + 1, SimData.full_data().balance.trade.categories.size())
	var sim := TestUtil.new_sim({"seed": 7.0})
	check(not sim.data.items.has("bread"))
	check_eq(_do(sim, {"type": "build", "kind": "kitchen", "plotId": "plot1", "x": 0.0, "z": 0.0, "rot": 0.0}).error, "badCommand")
	var sc := Simulation.new_game({"seed": 3.0, "mode": "scenario", "scenario": base.scenarios.order[0]}, SimData.full_data())
	sc.enable_region()
	check(is_same(sc.data, base), "scenariusz gra na danych wspólnych")


func test_catalogue() -> void:
	var d := SimData.full_data()
	var R: Dictionary = d.processing.recipes
	var made := {}
	for id in R:
		var r: Dictionary = R[id]
		check(d.buildings.has(r.workshop), id)
		check(float(r.level) <= d.buildings[r.workshop].levels.size(), id)
		check_eq(r.out.size(), 1, id)
		for item in r["in"]:
			check(d.items.has(item), "%s: %s" % [id, item])
		made[r.out.keys()[0]] = true
	for item in d.processing.items:
		check(made.has(item), "nikt nie robi: " + item)
		check(d.items[item].trade.skup > 0.0, item)
	for kind in d.processing.buildings:
		for l in d.buildings[kind].levels:
			var hint := Progression.unlock_hint(d, l.unlock)
			check(hint != "", "%s: bez odblokowania" % l.name)
			check(d.progression.unlockNames.has(l.unlock), l.unlock)


## Wyrób zawsze wart więcej niż składniki, ale bez przesady; skup nie daje darmowych pieniędzy za kupione składniki.
func test_recipes_pay_off() -> void:
	var sim := _sim()
	for id in sim.data.processing.recipes:
		var w := Processing.worth(sim.state, sim.data, sim.player(), id)
		var ratio: float = w.value / w.cost
		check(ratio > 1.15 and ratio < 2.9, "%s: składniki %s, wyrób %s (×%.2f)" % [id, w.cost, w.value, ratio])


func test_flour_from_village_is_no_money_machine() -> void:
	var sim := _sim()
	for v in sim.data.region.order:
		if v != "mlynary":
			check(Region.fresh_price(sim.state, sim.data, sim.player(), v, "flour") < Region.buy_price(sim.data, sim.player(), "mlynary", "flour"), v)


func test_batch_and_collect() -> void:
	var sim := _sim()
	var farm := sim.player()
	farm.inventory.egg = 20.0
	farm.inventory["jar"] = 9.0
	check(_start(sim, "mayo", {"n": 2.0}).ok)
	check_eq(farm.inventory.egg, 4.0)
	check_eq(farm.inventory.jar, 1.0)
	check_eq(_start(sim, "mayo").error, "slotBusy")
	check_eq(_do(sim, {"type": "collectBatch", "buildingId": "w1"}).error, "nothingReady")
	check_eq(_later(sim, 3.5).size(), 0)
	var ev := _later(sim, 1.0)
	check_eq(ev.size(), 1)
	check_eq(ev[0].type, "batchReady")
	check_eq(_later(sim, 1.0).size(), 0, "dzwoni raz")
	check_eq(Automation.attention_list(sim.state, sim.data, farm).filter(func(a): return a.reason == "ready").size(), 1)
	var xp: float = farm.xp
	check(_do(sim, {"type": "collectBatch", "buildingId": "w1"}).ok)
	check_eq(farm.inventory.mayo, 8.0)
	check_eq(farm.workshop.made.mayo, 8.0)
	check(farm.xp > xp)
	check_eq(Processing.made_total(farm), 8.0)
	check_eq(Processing.made_total(farm, ["bread"]), 0.0)


func test_errors() -> void:
	var sim := _sim()
	var farm := sim.player()
	farm.inventory.egg = 100.0
	farm.inventory["jar"] = 0.0
	check_eq(_start(sim, "mayo").error, "noIngredients")
	check_eq(_start(sim, "bread").error, "unknownRecipe")
	check_eq(_start(sim, "nic").error, "unknownRecipe")
	check_eq(_start(sim, "candle").error, "recipeLocked")
	farm.inventory.jar = 100.0
	for n in [0.0, -1.0, 1.5, 3.0, NAN, INF, "2"]:
		check_eq(_start(sim, "mayo", {"n": n}).error, "badQty", str(n))
	for s in [1.0, -1.0, 0.5, NAN, "x"]:
		check_eq(_start(sim, "mayo", {"slot": s}).error, "badCommand", str(s))
	check_eq(_do(sim, {"type": "startBatch", "buildingId": "nie", "recipe": "mayo"}).error, "unknownBuilding")
	check_eq(_do(sim, {"type": "setBatchPlan", "buildingId": "w1", "keep": -3.0}).error, "badQty")
	check_eq(_do(sim, {"type": "cancelBatch", "buildingId": "w1", "slot": 0.0}).error, "nothingToDo")


func test_cancel_returns_ingredients_and_milk_age() -> void:
	var sim := _sim("dairyHouse")
	var farm := sim.player()
	var now: float = sim.state.time.minute
	farm.milk = [{"l": 25.0, "q": 1.0, "at": now}]
	farm.inventory["milk"] = 25.0
	check(_start(sim, "twarog", {"n": 2.0}).ok)
	check_eq(farm.inventory.milk, 5.0)
	_later(sim, 2.0)
	check(_do(sim, {"type": "cancelBatch", "buildingId": "w1", "slot": 0.0}).ok)
	check_eq(farm.inventory.milk, 25.0)
	check_eq(farm.milk.back().at, now, "mleko się nie odświeża")


func test_repeat_keep_and_timer() -> void:
	var sim := _sim("kitchen", 2.0)
	var farm := sim.player()
	farm.inventory.egg = 40.0
	farm.inventory["jar"] = 50.0
	check(_start(sim, "mayo", {"n": 2.0, "repeat": true}).ok)
	check(_do(sim, {"type": "setBatchPlan", "buildingId": "w1", "keep": 16.0}).ok)
	_later(sim, 5.0)
	check(_do(sim, {"type": "collectBatch", "buildingId": "w1"}).ok)
	check_eq(farm.inventory.egg, 16.0, "powtórka zużyła tylko jedną porcję ponad zapas")
	var b: Dictionary = Livestock.find_building(farm, "w1")
	check_eq(b.slots[0].job.n, 1.0)
	# budzik: bez dzwonienia gracza, sam odbiera i nastawia
	check(_do(sim, {"type": "buyDevice", "placeId": "w1", "device": "workshopTimer"}).ok)
	farm.inventory.egg = 60.0
	check_eq(_later(sim, 5.0).size(), 0, "budzik nie woła gracza")
	sim.state.time.minute = floorf(sim.state.time.minute / 60.0) * 60.0 + 24.0
	sim.step()
	check_eq(farm.inventory.mayo, 12.0)
	check_eq(b.slots[0].job.n, 2.0)
	check_eq(Automation.attention_list(sim.state, sim.data, farm).filter(func(a): return a.reason == "ready").size(), 0)
	check(_do(sim, {"type": "setBatchPlan", "buildingId": "w1", "slot": 0.0, "repeat": false}).ok)
	check_eq(b.slots[0].plan, null)


func test_round_collects() -> void:
	var sim := _sim()
	var farm := sim.player()
	farm.inventory.egg = 50.0
	farm.inventory["jar"] = 50.0
	_start(sim, "mayo", {"repeat": true})
	_later(sim, 5.0)
	check(_do(sim, {"type": "farmRound"}).ok)
	check_eq(farm.inventory.mayo, 4.0)
	check(Livestock.find_building(farm, "w1").slots[0].job != null, "obchód nastawia powtarzany przepis")
	for p in Automation.work_places(sim.data, farm):
		check(p.kind != "workshop", "warsztat nie trafia do rewiru pomocnika")


func test_remove_gives_everything_back() -> void:
	var sim := _sim("bakery", 2.0)
	var farm := sim.player()
	farm.inventory["wheat"] = 30.0
	farm.inventory["flour"] = 8.0
	_start(sim, "flour", {"n": 1.0})
	_start(sim, "bread")
	_later(sim, 3.0)
	check_eq(Relocate.removal_info(sim.state, sim.data, farm, "w1").jobs, 2)
	check(_do(sim, {"type": "removeObject", "id": "w1"}).ok)
	check_eq(farm.inventory.flour, 20.0, "gotowa mąka i mąka z niedokończonego chleba")
	check_eq(farm.inventory.wheat, 15.0)


func test_build_upgrade_save() -> void:
	var sim := _sim("")
	var farm := sim.player()
	TestUtil.set_level(farm, 4.0)
	var spot: Dictionary = {}
	for x in range(-30, 60, 2):
		for z in range(4, 60, 2):
			if spot.is_empty() and J.truthy(Land.can_place(sim.state, sim.data, farm, {"plotId": farm.plotId, "x": float(x), "z": float(z), "rot": 0.0, "level": 3.0, "kind": "kitchen"}).get("ok")):
				spot = {"plotId": farm.plotId, "x": float(x), "z": float(z), "rot": 0.0}
	check(not spot.is_empty(), "jest miejsce")
	var cmd := J.merged(spot, {"type": "build", "kind": "kitchen"})
	check_eq(_do(sim, cmd).error, "locked")
	TestUtil.set_level(farm, 7.0)
	check(_do(sim, cmd).ok)
	var b: Dictionary = farm.buildings.back()
	check_eq(Processing.slots_of(sim.data, b).size(), 1)
	check(_do(sim, {"type": "upgradeBuilding", "buildingId": b.id}).ok)
	check_eq(Processing.slots_of(sim.data, b).size(), 2)
	farm.inventory.egg = 30.0
	farm.inventory["jar"] = 30.0
	check(_do(sim, {"type": "startBatch", "buildingId": b.id, "recipe": "mayo"}).ok)
	var r := Simulation.from_save(sim.to_save(), SimData.full_data())
	check(r.has("sim"), str(r.get("error")))
	r.sim.enable_region(false)
	check_eq(r.sim.player().buildings.back().slots[0].job.recipe, "mayo")
	r.sim.advance(300)
	check(r.sim.dispatch({"type": "collectBatch", "farmId": P, "buildingId": b.id}).ok)


func test_old_save_gets_workshops() -> void:
	var old := TestUtil.new_sim({"seed": 9.0})
	check(not old.state.market.items.has("bread"))
	var r := Simulation.from_save(old.to_save(), SimData.full_data())
	r.sim.enable_region()
	check(r.sim.state.market.items.has("bread"))
	check(r.sim.player().workshop is Dictionary)
	r.sim.advance(1500)


## Wyrób idzie każdą drogą sprzedaży: skup, targ, stoisko, wieś; przychód ma własną kategorię.
func test_sold_everywhere() -> void:
	var sim := _sim("")
	var farm := sim.player()
	for item in sim.data.processing.items:
		farm.inventory[item] = 10.0
		check(Region.goods(sim.data).has(item), item)
		check_eq(Trade.trade_income_category(sim.data, item), "homemade", item)
		check(_do(sim, {"type": "skupSell", "item": item, "qty": 2.0}).ok, item)
		check(Trade.list_on_stall(sim.state, sim.data, farm, item, 2.0).ok, item)
		check(_do(sim, {"type": "marketWithdraw", "item": item}).ok, item)
	farm.buildings.append({"id": "s1", "type": "roadStand", "plotId": farm.plotId, "x": 30.0, "z": 30.0, "rot": 0.0, "level": 1.0})
	check(_do(sim, {"type": "stockStand", "item": "bread", "qty": 2.0}).ok)
	var before := Region.price(sim.state, sim.data, farm, "zdroj", "cheese")
	var egg := Region.price(sim.state, sim.data, farm, "zdroj", "egg")
	farm["mods"] = [{"param": "homemadePrice", "op": "mul", "value": 1.1}]
	check_near(Region.price(sim.state, sim.data, farm, "zdroj", "cheese"), before * 1.1, 0.02)
	check_eq(Region.price(sim.state, sim.data, farm, "zdroj", "egg"), egg)
	check(Ranking.farm_wealth(sim.data, farm, sim.state) > farm.cash)
