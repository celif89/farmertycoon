extends TestCase
## Pomocnicy (rewir, zadania, godziny, raport, obciążenie), obchód gospodarza i pomiar rutyny.
## Odpowiednik tests/automation.test.js (część o pracownikach i obchodzie) i „pomocników” z tests/stage4.test.js.

const P := TestUtil.P


func _coop_of(sim: Simulation) -> Dictionary:
	return TestUtil.player(sim).coops[0]


## Nowa gra z jednym zatrudnionym pomocnikiem (obecnym dziś).
func _with_helper() -> Dictionary:
	var sim := TestUtil.new_sim()
	var farm := TestUtil.player(sim)
	TestUtil.set_level(farm, 6.0)
	farm["cash"] = 500.0
	check(sim.dispatch({"type": "hireHelper", "farmId": P}).ok, "zatrudnienie")
	var h: Dictionary = farm.helpers[0]
	h["absentToday"] = false
	return {"sim": sim, "farm": farm, "h": h}


func _missed(h: Dictionary, pred: Callable) -> bool:
	for m in J.values(h.report.missed):
		if pred.call(m):
			return true
	return false


func test_new_helper_template_and_hours() -> void:
	var w := _with_helper()
	var sim: Simulation = w.sim
	var h: Dictionary = w.h
	check_eq(h.template, "zlota", "szablon")
	check_eq(h.rewir, Automation.work_places(sim.data, w.farm).map(func(p): return p.id), "rewir = całe gospodarstwo")
	var wage: float = h.wage
	check(sim.dispatch({"type": "setHelperTasks", "farmId": P, "name": h.name, "template": "drobiarz", "hours": "morning"}).ok, "drobiarz rano")
	check_eq(h.tasks, sim.data.balance.helper.templates.drobiarz.tasks, "zadania drobiarza")
	check(h.wage < wage, "niższa dniówka za pół dnia")
	check(sim.dispatch({"type": "setHelperTasks", "farmId": P, "name": h.name, "tasks": ["water", "eggs"]}).ok, "własne zadania")
	check_eq(h.tasks, ["water", "eggs"], "zadania")
	check(h.template == null, "bez szablonu")
	check_eq(sim.dispatch({"type": "setHelperTasks", "farmId": P, "name": h.name, "tasks": ["dance"]}).get("error"), "unknownTask", "nieznane zadanie")
	check_eq(sim.dispatch({"type": "setHelperTasks", "farmId": P, "name": h.name, "rewir": ["nope"]}).get("error"), "unknownPlace", "nieznane miejsce")


func test_helper_works_only_in_rewir_and_reports() -> void:
	var w := _with_helper()
	var sim: Simulation = w.sim
	var farm: Dictionary = w.farm
	var h: Dictionary = w.h
	var coop := _coop_of(sim)
	# pusty rewir – nic nie robi
	sim.dispatch({"type": "setHelperTasks", "farmId": P, "name": h.name, "rewir": []})
	var by_helper: Array = []
	sim.on("*", func(e, _s) -> void:
		if J.truthy(e.get("byHelper")):
			by_helper.append(e.type)
	)
	TestUtil.advance_to(sim, 11.0)
	check_eq(by_helper, [], "pomocnik bez rewiru pracował")
	# rewir z kurnikiem, ale bez paszy w magazynie → „brak paszy”
	sim.dispatch({"type": "setHelperTasks", "farmId": P, "name": h.name, "template": "drobiarz"})
	farm.inventory["feed"] = 0.0
	coop["feeder"] = 0.0
	TestUtil.advance_to(sim, 14.5)
	check(_missed(h, func(m): return m.task == "feed" and m.reason == "noFeed"), "raport: brak paszy")
	# za mało czasu: krótki dzień pracy (dane są kopią)
	sim.data.balance.helper["workShare"] = 0.001
	coop["water"] = 0.1
	TestUtil.advance_to(sim, 18.5)
	check(_missed(h, func(m): return m.reason == "noTime"), "raport: brak czasu")
	var reports: Array = []
	sim.on("helperReport", func(e, _s) -> void: reports.append(e))
	TestUtil.advance_to(sim, 0.1)
	if check_eq(reports.size(), 1, "helperReport"):
		check(reports[0].missed.size() > 0, "raport z pominięciami")
	check(h.get("lastReport") != null, "lastReport")


func test_devices_reduce_load_and_round_skips_helper_places() -> void:
	var w := _with_helper()
	var sim: Simulation = w.sim
	var farm: Dictionary = w.farm
	var h: Dictionary = w.h
	farm.development.owned.append_array(["poultry2", "poultry3", "poultry4"])
	var before: float = Helpers.helper_load(sim.state, sim.data, farm, h).need
	for d in ["coopValve", "eggBelt"]:
		sim.dispatch({"type": "buyDevice", "farmId": P, "placeId": _coop_of(sim).id, "device": d})
	var after: Dictionary = Helpers.helper_load(sim.state, sim.data, farm, h)
	check(after.need < before, "automaty zmniejszają pracę")
	check(after.capacity > 0.0, "budżet minut")
	_coop_of(sim)["water"] = 0.1
	# kurnik jest w rewirze pomocnika
	check_eq(sim.dispatch({"type": "farmRound", "farmId": P}).get("error"), "nothingToDo", "obchód pomija rewir")


func test_old_schedule_migrates_to_hours_tasks_rewir() -> void:
	var sim := TestUtil.new_sim()
	var farm := TestUtil.player(sim)
	var old := {"name": "Zośka", "skills": {"poultry": 0.4, "barn": 0.3, "field": 0.3, "machines": 0.2}, "schedule": {"morning": "barn", "afternoon": "none"}, "wage": 4.0, "satisfaction": 0.7, "daysWorked": 3.0, "absentToday": false}
	farm["helpers"] = [old]
	var save := {"version": 7.0, "state": J.clone(sim.state)}
	for f in save.state.farms:
		f["stall"] = {"egg": 0.0, "price": null}
		f.erase("holding")
		f.erase("autoSell")
	var s: Dictionary = SaveGame.migrate_v7to_v8(save, sim.data)
	var h: Dictionary = J.find(s.state.farms, func(f): return f.id == P).helpers[0]
	check_eq(h.hours, "morning", "godziny")
	check_eq(h.tasks, sim.data.balance.helper.templates.oborowy.tasks, "zadania oborowego")
	check(not h.has("schedule"), "bez starego grafiku")
	check(h.get("rewir") is Array, "rewir")
	# normalizeHelper jest idempotentne
	check(is_same(Helpers.normalize_helper(sim.data, farm, h), h), "normalize_helper idempotentne")


func test_farm_round_from_level_4() -> void:
	var sim := TestUtil.new_sim()
	var farm := TestUtil.player(sim)
	var coop := _coop_of(sim)
	TestUtil.advance_to(sim, 18.0)
	coop["water"] = 0.2
	coop["dirt"] = 0.8
	check_eq(sim.dispatch({"type": "farmRound", "farmId": P}).get("error"), "locked", "obchód przed poz. 4")
	TestUtil.set_level(farm, 4.0)
	# ikony uwagi: woda i brud (z akcją jednym stuknięciem)
	var att: Array = Automation.attention_list(sim.state, sim.data, farm)
	check(att.any(func(x): return x.reason == "water" and x.get("action") != null and x.action.type == "refillWater"), "uwaga: woda")
	check(att.any(func(x): return x.reason == "dirty" and x.get("action") != null and x.action.type == "cleanCoop"), "uwaga: brud")
	var actions: Variant = farm.get("actions")
	var r0: float = J.nz(actions.get("routine"), 0.0) if actions != null else 0.0
	var r := sim.dispatch({"type": "farmRound", "farmId": P})
	check(r.ok, "obchód: %s" % [r.get("error")])
	check_eq(coop.water, 1.0, "woda")
	check(coop.dirt < 0.3, "czysto")
	check_eq(coop.nest.size(), 0, "jajka zebrane")
	check_eq(farm.actions.routine - r0, 1.0, "jedna akcja rutynowa")
	check_eq(r.events.back().type, "farmRoundDone", "ostatnie zdarzenie")
	check_eq(sim.dispatch({"type": "farmRound", "farmId": P}).get("error"), "nothingToDo", "drugi obchód")


func test_routine_vs_decision() -> void:
	var sim := TestUtil.new_sim()
	var d := sim.data
	check_eq(Automation.action_kind(d, {"type": "collectEggs"}), "routine", "collectEggs")
	check_eq(Automation.action_kind(d, {"type": "fieldWork", "action": "water"}), "routine", "podlewanie")
	check_eq(Automation.action_kind(d, {"type": "fieldWork", "action": "sow"}), "decision", "siew")
	check_eq(Automation.action_kind(d, {"type": "sell"}), "decision", "sprzedaż")
	check(Automation.action_kind(d, {"type": "collectEggs", "byHelper": true}) == null, "akcja pomocnika")
	check(Automation.action_kind(d, {"type": "setHelperTasks"}) == null, "setHelperTasks")
	TestUtil.advance_to(sim, 18.0)
	sim.dispatch({"type": "collectEggs", "farmId": P, "coopId": _coop_of(sim).id})
	sim.dispatch({"type": "buy", "farmId": P, "item": "feed", "qty": 1.0})
	var s: Dictionary = Automation.routine_share(TestUtil.player(sim))
	check_eq(s.routine, 1.0, "rutyna")
	check_eq(s.decision, 1.0, "decyzje")
	check_eq(s.share, 0.5, "udział")


func test_several_helpers_and_field_schedule() -> void:
	var sim := TestUtil.new_sim()
	var farm := TestUtil.player(sim)
	TestUtil.set_level(farm, 13.0)
	farm["cash"] = 5000.0
	for i in 3:
		check(sim.dispatch({"type": "hireHelper", "farmId": P}).ok, "zatrudnienie %d" % i)
	check_eq(sim.dispatch({"type": "hireHelper", "farmId": P}).get("error"), "tooManyHelpers", "limit pomocników")
	var h: Dictionary = farm.helpers[0]
	for x in farm.helpers:
		x["absentToday"] = false
	check(sim.dispatch({"type": "setHelperTasks", "farmId": P, "name": h.name, "morning": "field", "afternoon": "field"}).ok, "grafik „pole”")
	for x in farm.helpers.slice(1):
		sim.dispatch({"type": "setHelperTasks", "farmId": P, "name": x.name, "template": "drobiarz"})
	var r := sim.dispatch({"type": "layoutField", "farmId": P, "plotId": farm.plotId})
	check(r.ok, "layoutField")
	var beds: Array = farm.beds
	sim.dispatch({"type": "fieldWork", "farmId": P, "bedIds": beds.map(func(b): return b.id), "action": "plow"})
	var workers := {}
	sim.on("workStarted", func(e, _s) -> void: workers[J.str(e.get("worker"))] = true)
	TestUtil.advance_to(sim, 12.0)
	check(workers.has(h.name), "pomocnik orze (pracowali: %s)" % [workers.keys()])
	check(sim.dispatch({"type": "setHelperWage", "farmId": P, "name": h.name, "wage": h.wage + 2.0}).ok, "podwyżka")


func test_low_wage_helper_quits() -> void:
	var sim := TestUtil.new_sim()
	var farm := TestUtil.player(sim)
	TestUtil.set_level(farm, 9.0)
	farm["cash"] = 5000.0
	sim.dispatch({"type": "hireHelper", "farmId": P})
	farm.helpers[0]["wage"] = 1.0
	var quit: Array = []
	sim.on("helperQuit", func(e, _s) -> void: quit.append(e))
	sim.advance(10 * TestUtil.day())
	check_eq(quit.size(), 1, "helperQuit")
	check_eq(farm.helpers.size(), 0, "brak pomocników")
