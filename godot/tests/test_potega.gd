extends TestCase
## Etap 7.3: plebiscyt „Gospodarz Roku”, zarządca i drogi do potęgi (warunki zwycięstwa).

const P := TestUtil.P
const League := preload("res://sim/league.gd")
const Manager := preload("res://sim/manager.gd")
const Glory := preload("res://sim/glory.gd")
const Agromax := preload("res://sim/agromax.gd")
const Deals := preload("res://sim/deals.gd")
const Region := preload("res://sim/region.gd")


func _sim(opened: bool = true, story: bool = false) -> Simulation:
	var sim := TestUtil.new_sim({"seed": 7.0})
	sim.enable_region(story)
	var farm := TestUtil.player(sim)
	TestUtil.set_level(farm, 9.0 if opened else 7.0)
	farm.cash = 5000.0
	farm.region.vehicles = ["bike", "cart"]
	if opened:
		Manager.open(sim.data, farm, [])
		Glory.open(sim.state, sim.data, farm, [])
	return sim


func _do(sim: Simulation, cmd: Dictionary) -> Dictionary:
	return sim.dispatch(J.merged(cmd, {"farmId": P}))


func _hire(sim: Simulation, duties: Array, who: String = "zenon") -> Dictionary:
	check(_do(sim, {"type": "hireManager", "person": who}).ok)
	var d := {}
	for id in sim.player().manager.duties:
		d[id] = duties.has(id)
	check(_do(sim, {"type": "setManager", "duties": d}).ok)
	return sim.player().manager


func _workshop(sim: Simulation, kind: String = "kitchen") -> Dictionary:
	var farm := sim.player()
	farm.buildings.append({"id": kind, "type": kind, "plotId": farm.plotId, "x": 30.0, "z": 30.0, "rot": 0.0, "level": 1.0})
	return farm.buildings.back()


## Przegląd komisji w ostatni dzień podanej pory roku (bez symulowania całej wsi).
func _review(sim: Simulation, season: float, year: float = 1.0) -> Array:
	sim.state.time.minute = ((year - 1.0) * 40.0 + season * 10.0 + 9.0) * 1440.0 + 17.0 * 60.0
	var ev: Array = []
	League.league_minute(sim.state, sim.data, sim.player(), ev, 17.0 * 60.0)
	return ev


# ---------- otwieranie ----------

func test_closed_until_level_or_story() -> void:
	var sim := _sim(false)
	var farm := sim.player()
	check_eq(_do(sim, {"type": "joinLeague"}).error, "leagueClosed")
	check_eq(_do(sim, {"type": "hireManager", "person": "zenon"}).error, "managerClosed")
	check_eq(_do(sim, {"type": "setManager", "keep": 5.0}).error, "managerClosed")
	check_eq(_do(sim, {"type": "fireManager"}).error, "noManager")
	var ev: Array = []
	Glory.glory_minute(sim.state, sim.data, ev, 480.0)
	check_eq(ev, [], "za niski poziom")
	TestUtil.set_level(farm, 8.0)
	Glory.glory_minute(sim.state, sim.data, ev, 480.0)
	check_eq(ev.map(func(e: Dictionary) -> String: return e.type), ["managerOpen", "leagueOpen"])
	# z fabułą czeka na rozdział
	var two := _sim(false, true)
	TestUtil.set_level(two.player(), 9.0)
	ev = []
	Glory.glory_minute(two.state, two.data, ev, 480.0)
	check_eq(ev, [])
	# piaskownica: zarządca tak, plebiscyt i zwycięstwa nie
	var box := _sim(false)
	TestUtil.set_level(box.player(), 9.0)
	box.state["mode"] = {"type": "sandbox"}
	Glory.glory_minute(box.state, box.data, [], 480.0)
	check(Manager.of(box.player()) != null and Glory.of(box.player()) == null and League.of(box.player()) == null)
	# wersja wzorcowa (bez regionu) nic o tym nie wie
	var bare := TestUtil.new_sim({"seed": 7.0})
	check_eq(_do(bare, {"type": "joinLeague"}).error, "leagueClosed")
	bare.advance(60)


# ---------- plebiscyt ----------

func test_points_follow_the_farm() -> void:
	var sim := _sim()
	var farm := sim.player()
	var rows := League.table(sim.state, sim.data, farm)
	check_eq(rows.size(), sim.state.farms.size() + sim.data.potega.league.champions.size())
	for r in rows:
		check_eq(r.pts.size(), 6)
		check(r.total >= 0.0 and r.total <= 100.0, "%s: %s" % [r.name, r.total])
	for i in range(1, rows.size()):
		check(rows[i - 1].total >= rows[i].total, "od najlepszego")
	var me := League.my_row(rows)
	check_eq(me.pts.trust, 0.0)
	check_eq(me.pts.made, 0.0)
	for v in sim.data.region.order:
		farm.region.trust[v] = 40.0
	farm.workshop.made["mayo"] = 60.0
	var now: Dictionary = League.my_row(League.table(sim.state, sim.data, farm)).pts
	check_eq([now.trust, now.made], [10.0, 10.0], "połowa celu to połowa punktów")
	farm.coops[0].dirt = 1.0
	farm.coops[0].water = 0.0
	check_eq(League.my_row(League.table(sim.state, sim.data, farm)).pts.order, 0.0)
	check_eq(League.weakest(sim.data, {"wealth": 20.0, "trust": 15.0, "made": 2.0, "variety": 10.0, "order": 0.0, "rep": 1.0}).id, "made")
	# wszystko na maksa = 100 punktów, nigdy więcej
	farm.cash = 1e6
	farm.reputation = 100.0
	farm.workshop.made["mayo"] = 1e5
	for v in sim.data.region.order:
		farm.region.trust[v] = 100.0
	farm.coops[0].dirt = 0.0
	farm.coops[0].water = 1.0
	check(League.my_row(League.table(sim.state, sim.data, farm)).total <= 100.0)


func test_made_counts_last_days_only() -> void:
	var sim := _sim()
	var farm := sim.player()
	farm.workshop.made["mayo"] = 50.0
	for d in 12:
		League.league_minute(sim.state, sim.data, farm, [], 0.0)
	check_eq(League.values(sim.state, sim.data, farm).made, 0.0, "dawne wyroby już się nie liczą")
	farm.workshop.made["mayo"] = 75.0
	check_eq(League.values(sim.state, sim.data, farm).made, 25.0)


func test_review_and_year_title() -> void:
	var sim := _sim()
	var farm := sim.player()
	check_eq(_review(sim, 0.0), [], "bez zgłoszenia komisja nie przyjeżdża")
	check(_do(sim, {"type": "joinLeague"}).ok)
	check_eq(_do(sim, {"type": "joinLeague"}).error, "alreadyJoined")
	farm.cash = 50000.0
	farm.reputation = 60.0
	farm.workshop.made["mayo"] = 500.0
	for v in sim.data.region.order:
		farm.region.trust[v] = 90.0
	var cash: float = farm.cash
	var ev := _review(sim, 0.0)
	check_eq(ev.size(), 1)
	check_eq([ev[0].type, ev[0].season, ev[0].place], ["leagueReview", "spring", 1.0])
	check_eq(farm.cash, cash + 250.0)
	check_eq(farm.reputation, 63.0)
	check_eq(farm.league.medals["1"], 1.0)
	for s in [1.0, 2.0]:
		check_eq(_review(sim, s).size(), 1)
	ev = _review(sim, 3.0)
	check_eq(ev.map(func(e: Dictionary) -> String: return e.type), ["leagueReview", "leagueYear"])
	check_eq(farm.league.titles, [1.0])
	check(Params.param(sim.data, farm, "regionPrice", 1.0) > 1.0, "nagroda na stałe")
	var mods: int = farm.mods.size()
	for s in 4:
		_review(sim, float(s), 2.0)
	check_eq(farm.league.titles, [1.0, 2.0])
	check_eq(farm.mods.size(), mods, "premia tylko za pierwszy tytuł")
	check_eq(farm.league.history.size(), 8)


func test_one_review_is_not_enough_for_title() -> void:
	var sim := _sim()
	_do(sim, {"type": "joinLeague"})
	sim.player().cash = 1e6
	check_eq(_review(sim, 3.0).size(), 1, "tytuł dopiero od dwóch przeglądów w roku")


func test_losing_costs_nothing() -> void:
	var sim := _sim()
	var farm := sim.player()
	_do(sim, {"type": "joinLeague"})
	farm.cash = 10.0
	farm.reputation = 20.0
	farm.coops[0].dirt = 1.0
	farm.league.smile = true
	var ev := _review(sim, 0.0)
	check(ev[0].place > 3.0 and ev[0].prize == null, str(ev[0].place))
	check_eq([farm.cash, farm.reputation], [10.0, 20.0])
	check(ev[0].rows.any(func(r: Dictionary) -> bool: return r.id == "smile"), "Farma Uśmiech też startuje")


func test_days_left() -> void:
	var sim := _sim()
	sim.state.time.minute = 8.0 * 60.0
	check_eq(League.days_left(sim.state, sim.data), 9.0)
	sim.state.time.minute = 9.0 * 1440.0 + 60.0
	check_eq(League.days_left(sim.state, sim.data), 0.0)
	sim.state.time.minute = 9.0 * 1440.0 + 18.0 * 60.0
	check_eq(League.days_left(sim.state, sim.data), 10.0, "po przeglądzie czekamy na następny")


# ---------- zarządca ----------

func test_hire_and_fire() -> void:
	var sim := _sim()
	var farm := sim.player()
	check_eq(_do(sim, {"type": "hireManager", "person": "nikt"}).error, "unknownManager")
	check(_do(sim, {"type": "hireManager", "person": "zenon"}).ok)
	check_eq(_do(sim, {"type": "hireManager", "person": "zenon"}).error, "alreadyManager")
	check_near(Params.param(sim.data, farm, "regionPrice", 1.0), 1.03, 1e-9)
	check(_do(sim, {"type": "hireManager", "person": "kalina"}).ok, "można zmienić osobę")
	check_eq(Params.param(sim.data, farm, "regionPrice", 1.0), 1.0, "zaleta poprzedniego znika")
	check_near(Params.param(sim.data, farm, "cropYield", 1.0), Params.param(sim.data, J.merged(farm, {"mods": []}), "cropYield", 1.0) * 1.08, 1e-9)
	check(_do(sim, {"type": "fireManager"}).ok)
	check(not farm.mods.any(func(m: Dictionary) -> bool: return m.get("src") == "manager"))
	check_eq(Manager.commands(sim.state, sim.data, farm, 7.0 * 60.0), [])
	# pani Sylwia została w AGROMAX-ie
	farm["story"] = {"on": false, "flags": {"sylwiaStays": true}}
	check_eq(_do(sim, {"type": "hireManager", "person": "sylwia"}).error, "unknownManager")


func test_settings_are_checked() -> void:
	var sim := _sim()
	for bad in [-1.0, NAN, INF, "dużo", null]:
		check_eq(_do(sim, {"type": "setManager", "keep": bad}).error, "badQty", str(bad))
	check_eq(_do(sim, {"type": "setManager", "duties": {"nicnierobienie": true}}).error, "badCommand")
	check_eq(_do(sim, {"type": "setManager", "duties": 5.0}).error, "badCommand")
	check(_do(sim, {"type": "setManager", "keep": 12.7, "limit": 33.0, "duties": {"sell": true}}).ok)
	var S: Dictionary = sim.player().manager
	check_eq([S.keep, S.limit, S.duties.sell, S.duties.round], [12.0, 33.0, true, true])


func test_wage_never_makes_debt() -> void:
	var sim := _sim()
	var farm := sim.player()
	var S := _hire(sim, [])
	farm.cash = 30.0
	var ev: Array = []
	Manager.manager_minute(sim.state, sim.data, ev, 0.0)
	check_eq([farm.cash, S.days, S.idle], [2.0, 1.0, false])
	Manager.manager_minute(sim.state, sim.data, ev, 0.0)
	check_eq([farm.cash, S.days, S.idle], [2.0, 1.0, true], "brak pieniędzy: nie pracuje, długu nie ma")
	check_eq(ev.map(func(e: Dictionary) -> String: return e.type), ["managerUnpaid"])
	check(not Manager.working(farm))
	Manager.manager_minute(sim.state, sim.data, ev, 0.0)
	check_eq(ev.size(), 1, "mówi o tym raz")
	farm.cash = 500.0
	Manager.manager_minute(sim.state, sim.data, ev, 0.0)
	check_eq([S.idle, S.days], [false, 1.0], "wraca do pracy")


func test_round_and_report() -> void:
	var sim := _sim()
	var farm := sim.player()
	_hire(sim, ["round"])
	farm.coops[0].water = 0.1
	farm.coops[0].dirt = 0.8
	var seen: Array = []
	sim.on("*", func(e: Dictionary, _s: Simulation) -> void: seen.append(e))
	TestUtil.advance_to(sim, 13.0)
	check(farm.coops[0].water > 0.9 and farm.coops[0].dirt < 0.2, "nakarmione i posprzątane")
	check(seen.any(func(e: Dictionary) -> bool: return e.type == "waterRefilled" and e.get("byManager") == true), "zdarzenia podpisane")
	check_eq(Automation.action_kind(sim.data, {"type": "refillWater", "byMachine": true, "byManager": true}), null, "to nie jest akcja gracza")
	TestUtil.advance_to(sim, 20.0)
	check(farm.manager.lastReport.done.round >= 2.0, str(farm.manager.lastReport))
	check(seen.any(func(e: Dictionary) -> bool: return e.type == "managerReport"))


func test_supply_keeps_to_the_limit() -> void:
	var sim := _sim()
	var farm := sim.player()
	_workshop(sim)
	_hire(sim, ["supply"])
	J.assign(farm.inventory, {"feed": 0.0, "jar": 0.0})
	_do(sim, {"type": "setManager", "limit": 9.0})
	TestUtil.advance_to(sim, 7.0)
	var r: Dictionary = farm.manager.report
	check(r.bought > 0.0 and r.bought <= 9.0, str(r))
	_do(sim, {"type": "setManager", "limit": 200.0})
	TestUtil.advance_to(sim, 7.0)
	check(farm.inventory.jar >= 12.0, "słoiki dla kuchni: %s" % farm.inventory.jar)
	check(farm.inventory.feed >= 1.0)
	# poniżej rezerwy niczego nie kupuje
	J.assign(farm.inventory, {"feed": 0.0, "jar": 0.0})
	_do(sim, {"type": "setManager", "reserve": 1e6})
	TestUtil.advance_to(sim, 7.0)
	check_eq(farm.inventory.jar, 0.0)


func test_field_sows_the_same_crop_again() -> void:
	var sim := _sim()
	var farm := sim.player()
	TestUtil.set_level(farm, 14.0)
	_hire(sim, ["field"])
	var bed := Fields.create_bed(sim.state, sim.data, farm.plotId, 20.0, 20.0, {"garden": true})
	var empty := Fields.create_bed(sim.state, sim.data, farm.plotId, 24.0, 20.0, {"garden": true})
	farm.beds = [bed, empty]
	J.assign(bed, {"crop": "radish", "soil": "sown", "growth": 1.0, "sownDay": 1.0})
	var had: float = J.nz(farm.inventory.get("radish"), 0.0)
	var n := 0
	while n < 1440 * 4 and not (bed.crop == "radish" and bed.growth < 1.0):
		sim.step()
		n += 1
	check(farm.inventory.get("radish", 0.0) > had, "zebrane")
	check_eq(bed.crop, "radish", "zasiane to samo")
	check_eq(empty.crop, null, "pustego zagonu nie rusza – to decyzja gracza")
	check(Manager.advice(sim.state, sim.data, farm).any(func(a: Dictionary) -> bool: return a.text.contains("Pusty zagon")))


func test_workshop_picks_a_recipe() -> void:
	var sim := _sim()
	var farm := sim.player()
	var b := _workshop(sim)
	_hire(sim, ["workshop"])
	J.assign(farm.inventory, {"egg": 40.0, "jar": 20.0})
	TestUtil.advance_to(sim, 8.0)
	check(b.slots[0].job != null and b.slots[0].plan == null, str(b.slots[0]))
	sim.advance(60 * 9)
	check(farm.inventory.get("mayo", 0.0) >= 4.0, "wyjęte i odstawione do spiżarni")
	# plan gracza („Powtarzaj”) zostaje nietknięty
	b.slots[0] = {"job": null, "plan": {"recipe": "sauerkraut", "n": 1.0}}
	sim.advance(120)
	check_eq(b.slots[0].plan.recipe, "sauerkraut")


func test_trips_go_to_the_best_village_and_keep_stock() -> void:
	var sim := _sim()
	var farm := sim.player()
	_hire(sim, ["trips"])
	farm.inventory["cheese"] = 60.0
	TestUtil.advance_to(sim, 8.25)
	check_eq(farm.region.trips.size(), 1, "jedzie wóz")
	var t: Dictionary = farm.region.trips[0]
	check_eq([t.vehicle, t.cargo.cheese], ["cart", 40.0], "20 sztuk zostaje w domu")
	TestUtil.advance_to(sim, 20.0)
	check(farm.manager.lastReport.earned >= t.total and t.total > 0.0, str(farm.manager.lastReport))
	# towar obiecany w umowie z inną wsią nie pojedzie gdzie indziej
	farm.region.contracts["mlynary"] = {"item": "cheese", "qty": 15.0, "times": 2.0, "every": 5.0, "price": 4.0, "bonus": 5.0, "start": 1.0, "k": 0.0, "delivered": 0.0, "due": 99.0, "late": false}
	check(not Manager.surplus(sim.data, farm).has("cheese"), str(Manager.surplus(sim.data, farm)))


func test_surplus_leaves_animal_feed() -> void:
	var sim := _sim()
	var farm := sim.player()
	Manager.of(farm).keep = 0.0
	farm.inventory["carrot"] = 50.0
	check_eq(Manager.surplus(sim.data, farm).get("carrot"), 50.0)
	farm.livestock = [{"id": "r1", "species": "rabbit"}]
	check(not Manager.surplus(sim.data, farm).has("carrot"), "marchew zjedzą króliki")


func test_sell_and_agro_duties() -> void:
	var sim := _sim()
	var farm := sim.player()
	Agromax.open_store(sim.state, sim.data, farm, [])
	_hire(sim, ["sell", "agro"])
	for v in sim.data.region.order:
		farm.region.agro.share[v] = 30.0
	farm.region.agro.share["debina"] = 60.0
	farm.inventory["bread"] = 70.0
	TestUtil.advance_to(sim, 9.25)
	check(farm.region.agro.tasted.has("debina"), "degustacja tam, gdzie najgorzej")
	check_eq(farm.inventory.bread, 65.0)
	TestUtil.advance_to(sim, 16.0)
	check_eq(farm.inventory.bread, 20.0, "nadwyżka w skupie, zapas w domu")


func test_manager_survives_save() -> void:
	var sim := _sim()
	_do(sim, {"type": "joinLeague"})
	_hire(sim, ["round", "trips"])
	sim.advance(1440)
	var r := Simulation.from_save(sim.to_save({}))
	var two: Simulation = r.sim
	two.enable_region(false)
	sim.advance(1440)
	two.advance(1440)
	check_eq(JSON.stringify(two.player().manager), JSON.stringify(sim.player().manager))
	check_eq(JSON.stringify(two.player().league), JSON.stringify(sim.player().league))
	check_eq(two.player().cash, sim.player().cash)


# ---------- drogi do potęgi ----------

func test_glory_steps_and_victory() -> void:
	var sim := _sim()
	var farm := sim.player()
	farm.glory.steps = {}
	var ev: Array = []
	farm.cash = 7000.0
	Glory._check(sim.state, sim.data, farm, ev)
	check(ev.any(func(e: Dictionary) -> bool: return e.type == "gloryStep" and e.step == "wealth1"), str(ev))
	farm.cash = 0.0
	ev = []
	Glory._check(sim.state, sim.data, farm, ev)
	check(ev.is_empty() and farm.glory.steps.has("wealth1"), "raz zaliczony krok zostaje")
	var items := ["mayo", "sauerkraut", "vegSalad", "bread", "pasta", "cheese", "jamPlum", "compote", "appleJuice", "pickledPears", "jamStrawberry", "butter"]
	for it in items:
		farm.workshop.made[it] = 40.0
	farm.region.soldCats["zdroj:homemade"] = 5000.0
	Glory._check(sim.state, sim.data, farm, ev)
	var won: Array = ev.filter(func(e: Dictionary) -> bool: return e.type == "gloryWon")
	check_eq(won.size(), 1)
	check_eq([won[0].road, won[0].count, won[0].all], ["brand", 1.0, false])
	check_eq(farm.cash, 500.0, "nagroda")
	Glory._check(sim.state, sim.data, farm, ev)
	check_eq(farm.cash, 500.0, "tylko raz")
	# pozostałe drogi
	farm.cash = 1e6
	for v in sim.data.region.order:
		farm.region.trust[v] = 100.0
		farm.region.done[v] = 2.0
	Agromax.open_store(sim.state, sim.data, farm, [])
	for v in sim.data.region.order:
		farm.region.agro.share[v] = 0.0
	J.assign(farm.league, {"reviews": 4.0, "medals": {"1": 1.0, "2": 0.0, "3": 0.0}, "titles": [1.0]})
	ev = []
	Glory._check(sim.state, sim.data, farm, ev)
	won = ev.filter(func(e: Dictionary) -> bool: return e.type == "gloryWon")
	check_eq(won.size(), 3)
	check_eq(won.back().all, true)
	for r in Glory.progress(sim.state, sim.data, farm):
		check(r.won and r.done == 4, r.def.id)
	sim.advance(60) # gra toczy się dalej


func test_old_progress_counts_silently() -> void:
	var sim := _sim(false)
	var farm := sim.player()
	farm.cash = 8000.0
	var ev: Array = []
	Glory.open(sim.state, sim.data, farm, ev)
	check_eq(ev.map(func(e: Dictionary) -> String: return e.type), ["leagueOpen"])
	check(farm.glory.steps.has("wealth1"))


func test_data_is_consistent() -> void:
	var d := SimData.full_data()
	var total := 0.0
	for c in d.potega.league.cats:
		total += c.max
		for r in d.potega.league.champions + d.potega.league.guests.values():
			check(r.pts.has(c.id) and r.pts[c.id] <= c.max, "%s: %s" % [r.id, c.id])
	check_eq(total, 100.0)
	var ids := {}
	for r in d.potega.glory.roads:
		check_eq(r.steps.size(), 4, r.id)
		for s in r.steps:
			check(not ids.has(s.id), s.id)
			ids[s.id] = true
			if s.metric == "kinds":
				check(s.goal <= d.processing.recipes.size())
			if s.metric == "trustAll" or s.metric == "own":
				check(s.goal <= d.region.order.size())
	for p in d.potega.manager.people:
		check(d.story.people.has(p.id), p.id)
