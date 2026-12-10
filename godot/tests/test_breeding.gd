extends TestCase
## Rozród: kogut i zapłodnienie, owoskop, wylęg (kwoka/inkubator), króliki, krycie świń i krów.
## Odpowiednik wybranych przypadków z tests/flock.test.js, tests/branches.test.js (króliki) i tests/stage4.test.js.

const P := TestUtil.P


func _coop_of(sim: Simulation) -> Dictionary:
	return TestUtil.player(sim).coops[0]


func _no_broody(data: Dictionary) -> void:
	for s in data.balance.time.seasons:
		s["broodyChance"] = 0.0


func _build(sim: Simulation, kind: String) -> Dictionary:
	var farm := TestUtil.player(sim)
	var spot: Variant = Land.find_free_spot(sim.state, sim.data, farm, 1.0, kind)
	check(spot != null, "brak miejsca na " + kind)
	var cmd := {"type": "build", "farmId": P, "kind": kind}
	cmd.merge(spot)
	check(sim.dispatch(cmd).ok, "budowa " + kind)
	return farm.buildings.back()


func _nest(n: int, minute: float, fertile: bool, candled: bool) -> Array:
	var out: Array = []
	for i in n:
		out.append({"laidAt": minute, "fertile": fertile, "candled": candled})
	return out


# ---- jajka i kogut (flock.test.js) ----

func test_hen_goes_to_nest_before_egg() -> void:
	var sim := TestUtil.new_sim({"patch": _no_broody})
	var farm := TestUtil.player(sim)
	_coop_of(sim)["feeder"] = 100.0
	_coop_of(sim)["nest"] = []
	var seen: Array = []
	sim.on("*", func(e, _s) -> void:
		if ["henToNest", "henNesting", "eggLaid", "henLeftNest"].has(e.type):
			seen.append(e.type)
	)
	sim.advance(2 * TestUtil.day())
	check(seen.size() > 0, "brak zdarzeń kur")
	# kolejność dla każdej kury: do gniazda → siada → jajko → wychodzi
	var i := seen.find("eggLaid")
	check(i > 0 and seen.slice(0, i).has("henNesting"), "henNesting przed eggLaid")
	check(seen.find("henToNest") < seen.find("henNesting"), "henToNest przed henNesting")
	check_eq(farm.stats.eggsLaid, float(_coop_of(sim).nest.size()), "eggsLaid = gniazdo")


func test_no_rooster_no_fertile_eggs() -> void:
	var sim := TestUtil.new_sim({"seed": 5.0})
	_coop_of(sim)["feeder"] = 1e6
	# każde zniesione jajko sprawdzamy w zdarzeniu (kwoka albo zepsucie mogą opróżnić gniazdo)
	var laid: Array = []
	sim.on("eggLaid", func(e, _s) -> void:
		if e.farmId == P:
			laid.append(e)
	)
	sim.advance(3 * TestUtil.day()) # JS: 5 dni
	check(laid.size() > 0, "brak jajek")
	check(laid.all(func(e): return J.eq(e.get("fertile"), false)), "zapłodnione jajko bez koguta")


func test_rooster_fertilizes_about_70_percent() -> void:
	var sim := TestUtil.new_sim({"seed": 5.0})
	var farm := TestUtil.player(sim)
	TestUtil.set_level(farm, 3.0)
	farm["cash"] = 1000.0
	check(sim.dispatch({"type": "buyRooster", "farmId": P}).ok, "kupno koguta")
	check(Animals.has_rooster(farm, _coop_of(sim).id), "kogut w kurniku")
	for i in 3:
		sim.dispatch({"type": "buyHen", "farmId": P})
	_coop_of(sim)["feeder"] = 1e6
	var eggs: Array = []
	sim.on("dayStarted", func(_e, s) -> void:
		eggs.append_array(_coop_of(s).nest)
		_coop_of(s)["nest"] = []
	)
	sim.advance(10 * TestUtil.day()) # JS: 20 dni
	check(eggs.size() > 0, "brak jajek")
	var share := float(TestUtil.count(eggs, func(e): return J.truthy(e.get("fertile")))) / float(maxi(eggs.size(), 1))
	check(share > 0.55 and share < 0.85, "udział zapłodnionych %s z %d" % [share, eggs.size()])


func test_candling_and_broody_hatch() -> void:
	var sim := TestUtil.new_sim()
	var farm := TestUtil.player(sim)
	var coop := _coop_of(sim)
	var nest: Array = []
	for f in [true, false, true, false, false]:
		nest.append({"laidAt": sim.state.time.minute, "fertile": f, "candled": false})
	coop["nest"] = nest
	check_eq(sim.dispatch({"type": "candleEggs", "farmId": P, "coopId": coop.id}).get("error"), "noCandler", "bez owoskopu")
	farm.upgrades["candler"] = true
	var r := sim.dispatch({"type": "candleEggs", "farmId": P, "coopId": coop.id})
	check(r.ok, "owoskop")
	var ev: Dictionary = r.events[0]
	check_eq(ev.type, "eggsCandled", "zdarzenie")
	check_eq(ev.total, 5.0, "total")
	check_eq(ev.fertile, 2.0, "fertile")
	check(sim.dispatch({"type": "setForHatching", "farmId": P, "coopId": coop.id, "target": "broody"}).ok, "pod kwokę")
	var hen: Variant = J.find(farm.animals, func(a): return a.get("brood") != null)
	if check(hen != null, "brak kwoki"):
		check(hen.brood.eggs.all(func(e): return e.fertile == true), "tylko zapłodnione pod kwoką")
		check_eq(hen.brood.eggs.size(), 2, "jajka pod kwoką")
	check_eq(coop.nest.size(), 3, "niezapłodnione zostają do zebrania")


func test_hatch_rates() -> void:
	var sim := TestUtil.new_sim({"seed": 11.0})
	var farm := TestUtil.player(sim)
	# sama skuteczność wylęgu – kurnik „bez dna” (miejsca sprawdza test_capacity); dane są kopią
	sim.data.buildings.coop.levels[int(_coop_of(sim).level) - 1]["capacity"] = 1e6
	var eggs: Array = []
	for i in 2000:
		eggs.append({"fertile": true})
	var hatching: Dictionary = sim.data.balance.hatching
	var broody: Array = Animals.hatch_eggs(sim.state, sim.data, farm, eggs, hatching.broodyRate, _coop_of(sim).id, null, [])
	check_near(broody.size() / 2000.0, hatching.broodyRate, 0.05, "kwoka")
	farm["animals"] = farm.animals.filter(func(a): return a.stage != "chick")
	var inc: Array = Animals.hatch_eggs(sim.state, sim.data, farm, eggs, hatching.incubatorRate, _coop_of(sim).id, null, [])
	check_near(inc.size() / 2000.0, hatching.incubatorRate, 0.05, "inkubator")
	# jajka „w ciemno”: niezapłodnione się nie wyklują
	var blind: Array = Animals.hatch_eggs(sim.state, sim.data, farm, [{"fertile": false}, {"fertile": false}], 1.0, _coop_of(sim).id, null, [])
	check_eq(blind.size(), 0, "niezapłodnione")


func test_broody_three_days_chicks_grow() -> void:
	var sim := TestUtil.new_sim({"seed": 2.0})
	var farm := TestUtil.player(sim)
	var coop := _coop_of(sim)
	coop["feeder"] = 1e6
	coop["nest"] = _nest(5, sim.state.time.minute, true, true)
	check(sim.dispatch({"type": "setForHatching", "farmId": P, "coopId": coop.id, "target": "broody"}).ok, "pod kwokę")
	var mother: Dictionary = J.find(farm.animals, func(a): return a.get("brood") != null)
	var chicks_of := func() -> Array: return farm.animals.filter(func(a): return a.stage == "chick")
	sim.advance(3 * TestUtil.day() - 60)
	check_eq(chicks_of.call().size(), 0, "za wcześnie na pisklęta")
	sim.advance(120)
	var chicks: Array = chicks_of.call()
	check(chicks.size() > 0, "brak piskląt po 3 dniach")
	check(chicks.all(func(c): return J.eq(c.get("motherId"), mother.id)), "matka piskląt")
	check_eq(farm.stats.chicksHatched, float(chicks.size()), "stats.chicksHatched")
	sim.advance(8 * TestUtil.day())
	check_eq(chicks_of.call().size(), 0, "pisklęta dorosły")
	check_eq(farm.animals.size(), 2 + chicks.size(), "liczba kur")


func test_incubator_needs_purchase_and_power() -> void:
	var sim := TestUtil.new_sim()
	var farm := TestUtil.player(sim)
	var coop := _coop_of(sim)
	coop["nest"] = _nest(4, sim.state.time.minute, true, false)
	check_eq(sim.dispatch({"type": "setForHatching", "farmId": P, "coopId": coop.id, "target": "incubator"}).get("error"), "noIncubator", "bez inkubatora")
	TestUtil.set_level(farm, 6.0)
	farm["cash"] = 500.0
	check(sim.dispatch({"type": "buyUpgrade", "farmId": P, "item": "incubator"}).ok, "kupno inkubatora")
	check(sim.dispatch({"type": "setForHatching", "farmId": P, "coopId": coop.id, "target": "incubator"}).ok, "do inkubatora")
	var cash: float = farm.cash
	TestUtil.advance_to(sim, 0.1)
	check(farm.cash < cash, "prąd kosztuje")


# ---- króliki (branches.test.js) ----

func test_rabbits_multiply() -> void:
	var sim := TestUtil.new_sim({"seed": 2.0})
	var farm := TestUtil.player(sim)
	farm["cash"] = 5000.0
	farm.development.owned.append("rabbits1")
	var hutch := _build(sim, "hutch")
	for sex in ["f", "m", "f"]:
		check(sim.dispatch({"type": "buyRabbit", "farmId": P, "breed": "rabbitGrey", "sex": sex}).ok, "kupno królika")
	farm.inventory["hay"] = 400.0
	sim.on("dayStarted", func(_e, s) -> void:
		hutch["water"] = 1.0
		hutch["dirt"] = 0.0
		if hutch.trough < 2.0:
			s.dispatch({"type": "feedTrough", "farmId": P, "buildingId": hutch.id, "item": "hay", "qty": 12.0})
	)
	sim.dispatch({"type": "feedTrough", "farmId": P, "buildingId": hutch.id, "item": "hay", "qty": 3.0})
	sim.advance(TestUtil.day() * 10)
	var kits := TestUtil.count(farm.livestock, func(a): return a.species == "rabbit" and a.role == "kit")
	check(kits > 2, "młode króliki: %d" % kits)
	check_eq(sim.dispatch({"type": "buyRabbit", "farmId": P, "breed": "rabbitGolden"}).get("error"), "locked", "Złotouch nie w sklepie")


# ---- świnie i krowy (krycie, poród) ----

func test_sow_bred_and_farrows() -> void:
	var sim := TestUtil.new_sim({"seed": 6.0})
	var farm := TestUtil.player(sim)
	farm["cash"] = 20000.0
	farm.development.owned.append_array(["pigs1", "pigs2", "pigs3"])
	var sty := _build(sim, "pigsty")
	check(sim.dispatch({"type": "upgradeBuilding", "farmId": P, "buildingId": sty.id}).ok, "rozbudowa chlewika")
	check(sim.dispatch({"type": "buyLivestock", "farmId": P, "kind": "sow", "buildingId": sty.id}).ok, "kupno maciory")
	var sow: Dictionary = J.find(farm.livestock, func(a): return a.role == "sow")
	var L: Dictionary = sim.data.livestock.pig
	var cash: float = farm.cash
	var r := sim.dispatch({"type": "breedAnimal", "farmId": P, "animalId": sow.id})
	check(r.ok, "krycie: %s" % [r.get("error")])
	check_near(farm.cash, cash - L.boarServiceCost, 0.005, "opłata za knura")
	var bred: Dictionary = r.events[0]
	check_eq(bred.type, "animalBred", "zdarzenie")
	if bred.success:
		check_eq(sow.pregnantDays, L.pregnancyDays, "ciąża")
		check_eq(sim.dispatch({"type": "breedAnimal", "farmId": P, "animalId": sow.id}).get("error"), "alreadyPregnant", "już kryta")
	# poród: jutro
	sow["pregnantDays"] = 1.0
	sim.on("dayStarted", func(_e, _s) -> void:
		for b in farm.buildings:
			b["water"] = 1.0
			b["dirt"] = 0.0
			b["trough"] = 1000.0
			b["troughQ"] = 1.0
	)
	var born: Array = []
	sim.on("pigletsBorn", func(e, _s) -> void: born.append(e))
	sim.advance(TestUtil.day() + 10)
	if check_eq(born.size(), 1, "pigletsBorn"):
		var n: float = born[0].count
		check(n >= L.litter[0] and n <= L.litter[1], "miot %s" % J.str(n))
		check_eq(farm.stats.pigletsBorn, n, "stats.pigletsBorn")
		check_eq(float(TestUtil.count(farm.livestock, func(a): return a.role == "piglet" and J.eq(a.get("motherId"), sow.id))), n, "prosięta z matką")
	check(sow.get("pregnantDays") == null, "po porodzie")
	check(Capacity.used_places(farm, sty) <= Capacity.capacity_of(sim.data, sty), "miejsca w chlewiku")


func test_cow_inseminated_and_calves() -> void:
	var sim := TestUtil.new_sim({"seed": 8.0})
	var farm := TestUtil.player(sim)
	TestUtil.set_level(farm, 14.0)
	farm["cash"] = 5000.0
	farm.inventory["hay"] = 500.0
	var shed := _build(sim, "cowshed")
	check(sim.dispatch({"type": "buyLivestock", "farmId": P, "kind": "cow", "breed": "holstein", "buildingId": shed.id}).ok, "kupno krowy")
	var cow: Dictionary = J.find(farm.livestock, func(a): return a.role == "cow")
	check_eq(sim.dispatch({"type": "breedAnimal", "farmId": P, "animalId": "nieMaTakiej"}).get("error"), "unknownAnimal", "nieznane zwierzę")
	var r := sim.dispatch({"type": "breedAnimal", "farmId": P, "animalId": cow.id})
	check(r.ok, "inseminacja: %s" % [r.get("error")])
	if r.events[0].success:
		check_eq(cow.pregnantDays, sim.data.livestock.cow.pregnancyDays, "ciąża")
	cow["pregnantDays"] = 1.0
	sim.on("dayStarted", func(_e, _s) -> void:
		shed["water"] = 1.0
		shed["dirt"] = 0.0
		shed["trough"] = 1000.0
		shed["troughQ"] = 1.0
	)
	var born: Array = []
	sim.on("calfBorn", func(e, _s) -> void: born.append(e))
	sim.advance(TestUtil.day() + 10)
	if check_eq(born.size(), 1, "calfBorn"):
		check_eq(born[0].motherId, cow.id, "matka cielęcia")
		var calf: Variant = J.find(farm.livestock, func(a): return a.id == born[0].animalId)
		check(calf != null and calf.role == "calf" and calf.species == "cow", "cielę w stadzie")
		check_eq(farm.stats.calvesBorn, 1.0, "stats.calvesBorn")
	check(cow.get("pregnantDays") == null, "po porodzie")
