extends TestCase
## Zdarzenia losowe i sezonowe – odpowiednik tests/events.test.js i „zdarzeń etapu 4” z tests/stage4.test.js.

const P := TestUtil.P
const STAGE4 := ["cowEscape", "boars", "drought", "harvestBreakdown", "dozynki", "dairyBonus", "flies"]


func _happened(events: Array) -> Variant:
	return J.find(events, func(x): return x.type == "eventHappened")


## Gospodarz na wysokim poziomie, z pieniędzmi – żeby testować mechanikę, nie postęp.
func _rich_farm(sim: Simulation, level: float = 14.0) -> Dictionary:
	var farm := TestUtil.player(sim)
	TestUtil.set_level(farm, level)
	farm["cash"] = 5000.0
	return farm


func _event_log(seed: float, days: int) -> Array:
	var sim := TestUtil.new_sim({"seed": seed, "events": true})
	var list: Array = []
	sim.on("eventHappened", func(e, s) -> void: list.append("%s:%s:%s" % [J.str(s.day()), e.defId, J.str(e.get("farmId"))]))
	sim.advance(days * TestUtil.day())
	return list


func test_same_seed_same_events() -> void:
	# JS: 28 dni; tutaj 6 (w tym czasie zdarzeń jest już kilka)
	var a := _event_log(99.0, 6)
	check(a.size() > 1, "za mało zdarzeń: %s" % [a])
	check_eq(_event_log(99.0, 6), a, "te same zdarzenia")


func test_fox_takes_hens() -> void:
	var sim := TestUtil.new_sim()
	var farm := TestUtil.player(sim)
	var before: int = farm.animals.size()
	var e: Variant = _happened(sim.force_event("fox", P))
	if not check(e != null, "brak eventHappened"):
		return
	check_eq(e.defId, "fox", "defId")
	check(farm.animals.size() < before, "lis nie porwał kury")
	check(farm.stats.hensLost > 0.0, "stats.hensLost")


func test_disease_and_vet() -> void:
	var sim := TestUtil.new_sim()
	var farm := TestUtil.player(sim)
	farm["cash"] = 100.0
	var e: Dictionary = _happened(sim.force_event("disease", P))
	var coop: Dictionary = farm.coops[0]
	var sick_until: float = coop.sickUntil
	check(sick_until > sim.state.time.minute, "kurnik chory")
	var r := sim.dispatch({"type": "eventChoice", "farmId": P, "eventId": e.eventId, "choice": "vet"})
	check(r.ok, "weterynarz: %s" % [r.get("error")])
	check(coop.sickUntil < sick_until, "weterynarz skraca chorobę")
	check_eq(farm.cash, 100.0 - sim.data.balance.shop.vetPrice, "koszt weterynarza")


func test_roof_hen_rescue() -> void:
	var sim := TestUtil.new_sim()
	var farm := TestUtil.player(sim)
	var e: Dictionary = _happened(sim.force_event("roofHen", P))
	var hen: Dictionary = J.find(farm.animals, func(a): return a.id == e.henId)
	check_eq(hen.activity, "roof", "kura na dachu")
	var rep: float = farm.reputation
	check(sim.dispatch({"type": "eventChoice", "farmId": P, "eventId": e.eventId, "choice": "rescue"}).ok, "ratunek")
	check(farm.reputation > rep, "reputacja")
	check_eq(hen.activity, "out", "kura zeszła")


func test_wholesaler_needs_stock() -> void:
	var sim := TestUtil.new_sim()
	var farm := TestUtil.player(sim)
	var e: Dictionary = _happened(sim.force_event("wholesaler", P))
	check_eq(sim.dispatch({"type": "eventChoice", "farmId": P, "eventId": e.eventId, "choice": "accept"}).get("error"), "notEnoughItems", "bez zapasu")
	farm.inventory["egg"] = e.qty
	var cash: float = farm.cash
	check(sim.dispatch({"type": "eventChoice", "farmId": P, "eventId": e.eventId, "choice": "accept"}).ok, "z zapasem")
	check_near(farm.cash, cash + e.qty * e.price, 0.005, "zapłata hurtownika")


func test_festival_contest_has_winner() -> void:
	var sim := TestUtil.new_sim()
	var e: Dictionary = _happened(sim.force_event("festival"))
	sim.dispatch({"type": "eventChoice", "farmId": P, "eventId": e.eventId, "choice": "enter"})
	var result: Array = []
	sim.on("contestResult", func(r, _s) -> void: result.append(r))
	sim.advance(TestUtil.day())
	check(result.size() > 0, "brak wyniku konkursu")


func test_frost_spares_insulated_coop() -> void:
	var sim := TestUtil.new_sim()
	var farm := TestUtil.player(sim)
	farm.coops[0]["insulated"] = true
	sim.force_event("frost")
	check_eq(farm.coops[0].frostUntil, 0.0, "ocieplony kurnik")
	check(sim.farm("farm2").coops[0].frostUntil > 0.0, "nieocieplony kurnik")


# ---- zdarzenia etapu 4: pory roku ----

func test_stage4_events_have_season_or_holiday() -> void:
	var sim := TestUtil.new_sim()
	for id in STAGE4:
		var def: Variant = sim.data.events.defs.get(id)
		if not check(def != null, "brak definicji " + id):
			continue
		check(def.has("seasons") or J.truthy(def.get("holiday")), "%s: pora roku albo święto" % id)
	check(not J.includes(sim.data.events.defs.boars.seasons, "winter"), "dziki zimą")
	check_eq(sim.data.events.defs.flies.seasons, ["summer"], "muchy tylko latem")


func test_events_only_in_their_season() -> void:
	var patch := func(d: Dictionary) -> void:
		for id in STAGE4:
			d.events.defs[id]["chance"] = 1.0
	var sim := TestUtil.new_sim({"events": true, "patch": patch})
	var farm := _rich_farm(sim)
	farm.livestock.append({"id": "cowX", "species": "cow", "role": "cow", "breed": "holstein", "milked": {}, "lactation": 1.0, "pregnantDays": null, "buildingId": null, "name": "Mućka"})
	var fired: Array = []
	sim.on("eventHappened", func(e, s) -> void:
		if J.includes(STAGE4, e.defId):
			fired.append({"id": e.defId, "season": s.calendar().season.id})
	)
	sim.advance(9 * TestUtil.day()) # wiosna
	for f in fired:
		var seasons: Variant = sim.data.events.defs[f.id].get("seasons")
		if seasons != null:
			check(J.includes(seasons, f.season), "%s poza porą: %s" % [f.id, f.season])
	check(not fired.any(func(f): return f.id == "flies" or f.id == "boars"), "muchy albo dziki wiosną")


func test_cow_in_cabbage_pay_or_reputation() -> void:
	var sim := TestUtil.new_sim()
	var farm := _rich_farm(sim)
	TestUtil.advance_to(sim, 8.0)
	var spot: Variant = Land.find_free_spot(sim.state, sim.data, farm, 1.0, "cowshed")
	var cmd := {"type": "build", "farmId": P, "kind": "cowshed"}
	cmd.merge(spot)
	check(sim.dispatch(cmd).ok, "budowa obory")
	sim.dispatch({"type": "buyLivestock", "farmId": P, "kind": "cow"})
	var ev: Dictionary = _happened(sim.force_event("cowEscape", P))
	check(J.includes(ev.choices, "pay"), "wybór „pay”")
	var cash: float = farm.cash
	check(sim.dispatch({"type": "eventChoice", "farmId": P, "eventId": ev.eventId, "choice": "pay"}).ok, "płacę")
	check(farm.cash < cash, "zapłacone")
	var ev2: Dictionary = _happened(sim.force_event("cowEscape", P))
	var rep: float = farm.reputation
	sim.dispatch({"type": "eventChoice", "farmId": P, "eventId": ev2.eventId, "choice": "ignore"})
	check(farm.reputation < rep, "reputacja spada")


func test_boars_damage_potatoes() -> void:
	var sim := TestUtil.new_sim()
	_rich_farm(sim)
	var r := sim.dispatch({"type": "layoutField", "farmId": P, "plotId": TestUtil.player(sim).plotId})
	check(r.ok, "layoutField")
	var beds: Array = TestUtil.player(sim).beds
	for b in beds:
		b["crop"] = "potato"
		b["growth"] = 0.6
		b["soil"] = "sown"
	sim.force_event("boars", P)
	check(beds.any(func(b): return J.nz(b.get("damage"), 0.0) > 0.0), "dziki nie zryły")
