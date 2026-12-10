extends TestCase
## Etap 5.1: pojemność budynków to twardy limit – odpowiednik tests/capacity.test.js.
## Błąd z etapu 5: w klatce na 6 miejsc było 26 królików (narodziny nie sprawdzały miejsca).
## Godot jest wolniejszy od Node – długie przebiegi są skrócone (asercje nadal te same).

const P := TestUtil.P


func _farm_with(sim: Simulation, rungs: Array) -> Dictionary:
	var farm := TestUtil.player(sim)
	farm["cash"] = 20000.0
	farm.development.owned.append_array(rungs)
	return farm


func _build(sim: Simulation, kind: String) -> Dictionary:
	var farm := TestUtil.player(sim)
	var spot: Variant = Land.find_free_spot(sim.state, sim.data, farm, 1.0, kind)
	check(spot != null, "brak miejsca na " + kind)
	var cmd := {"type": "build", "farmId": P, "kind": kind}
	cmd.merge(spot)
	var r := sim.dispatch(cmd)
	check(r.ok, "build %s: %s" % [kind, r.get("error")])
	return farm.buildings.back()


## Karmi, poi i sprząta wszystkie budynki co rano (testujemy rozród, nie głód).
func _care_every_day(sim: Simulation, farm: Dictionary) -> void:
	sim.on("dayStarted", func(_e, _s) -> void:
		for b in farm.buildings:
			b["water"] = 1.0
			b["dirt"] = 0.0
			b["trough"] = 1000.0
			b["troughQ"] = 1.0
	)


## Sprawdza wszystkie kurniki i budynki: zajęte miejsca ≤ pojemność. Zwraca opis przepełnienia albo "".
func _over_capacity(sim: Simulation) -> String:
	for farm in sim.state.farms:
		for place in Capacity.animal_places(sim.data, farm):
			var used: float = Capacity.used_places(farm, place)
			var cap: float = Capacity.capacity_of(sim.data, place)
			if used > cap:
				return "%s %s %s: %s > %s (dzień %s)" % [farm.id, "kurnik" if Capacity.is_coop_place(place) else place.type, place.id, J.str(used), J.str(cap), J.str(sim.day())]
	return ""


func _buy_rabbit(sim: Simulation, sex: String, building_id: Variant = null) -> Dictionary:
	var cmd := {"type": "buyRabbit", "farmId": P, "breed": "rabbitGrey", "sex": sex}
	if building_id != null:
		cmd["buildingId"] = building_id
	return sim.dispatch(cmd)


func test_rabbits_never_over_capacity() -> void:
	var sim := TestUtil.new_sim({"seed": 3.0})
	var farm := _farm_with(sim, ["rabbits1"])
	var hutch := _build(sim, "hutch")
	for sex in ["f", "m", "f"]:
		check(_buy_rabbit(sim, sex).ok, "kupno królika " + sex)
	_care_every_day(sim, farm)
	var paused: Array = []
	var crowded: Array = []
	var over: Array = []
	sim.on("breedingPaused", func(e, _s) -> void: paused.append(e))
	sim.on("placeCrowded", func(e, _s) -> void: crowded.append(e))
	sim.on("dayStarted", func(_e, s) -> void:
		var msg := _over_capacity(s)
		if msg != "":
			over.append(msg)
	)
	# JS: 60 dni; tutaj 12 (ciąża 3 dni – klatka zapełnia się i rozród wstrzymuje już ok. 5. dnia)
	sim.advance(TestUtil.day() * 12)
	check(over.is_empty(), "przepełnienie: %s" % [over])
	check(Rabbits.rabbits_in(farm, hutch.id).size() <= Capacity.capacity_of(sim.data, hutch), "klatka ponad miejsca")
	check(paused.size() > 0, "brak breedingPaused")
	if paused.size() > 0:
		check_eq(paused[0].buildingId, hutch.id, "breedingPaused.buildingId")
	# „ciasno” ostrzega zawczasu (raz, a nie co godzinę)
	check(crowded.size() > 0, "brak placeCrowded")
	check(crowded.size() < 10, "za dużo placeCrowded: %d" % crowded.size())
	if crowded.size() > 0:
		check_eq(crowded[0].placeId, hutch.id, "placeCrowded.placeId")
	check_eq(farm.holding.size(), 0, "kojec") # limit działa u źródła


func test_separate_buck_stops_breeding() -> void:
	var sim := TestUtil.new_sim({"seed": 5.0})
	var farm := _farm_with(sim, ["rabbits1", "rabbits2"])
	var hutch := _build(sim, "hutch")
	check(sim.dispatch({"type": "upgradeBuilding", "farmId": P, "buildingId": hutch.id}).ok, "rozbudowa klatki")
	for sex in ["f", "m", "f"]:
		check(_buy_rabbit(sim, sex).ok, "kupno królika " + sex)
	_care_every_day(sim, farm)
	check(sim.dispatch({"type": "setBreeding", "farmId": P, "buildingId": hutch.id, "on": false}).ok, "oddziel samca")
	# JS: 2 × 12 dni; tutaj 2 × 7 (ciąża królicy trwa 3 dni)
	sim.advance(TestUtil.day() * 7)
	check(not farm.livestock.any(func(a): return a.get("pregnantDays") != null), "ciąża mimo oddzielenia")
	check_eq(TestUtil.count(farm.livestock, func(a): return a.role == "kit"), 0, "młode mimo oddzielenia")
	check(sim.dispatch({"type": "setBreeding", "farmId": P, "buildingId": hutch.id, "on": true}).ok, "połącz parę")
	sim.advance(TestUtil.day() * 7)
	check(TestUtil.count(farm.livestock, func(a): return a.role == "kit" or a.ageDays < 20.0) > 0, "brak młodych po połączeniu")


func test_buy_and_move_into_full_hutch_refused() -> void:
	var sim := TestUtil.new_sim({"seed": 2.0})
	var farm := _farm_with(sim, ["rabbits1"])
	var h1 := _build(sim, "hutch")
	var cap: float = Capacity.capacity_of(sim.data, h1)
	for i in int(cap):
		check(_buy_rabbit(sim, "f", h1.id).ok, "kupno %d" % i)
	check_eq(_buy_rabbit(sim, "f", h1.id).get("error"), "shedFull", "kupno do pełnej klatki")
	var h2 := _build(sim, "hutch")
	check(_buy_rabbit(sim, "f", h2.id).ok, "kupno do drugiej klatki")
	var r: Dictionary = Rabbits.rabbits_in(farm, h2.id)[0]
	check_eq(sim.dispatch({"type": "moveLivestock", "farmId": P, "animalId": r.id, "buildingId": h1.id}).get("error"), "shedFull", "przeniesienie")


func test_chicks_take_places() -> void:
	var sim := TestUtil.new_sim({"seed": 4.0})
	var farm := TestUtil.player(sim)
	var coop: Dictionary = farm.coops[0]
	var cap: float = Capacity.capacity_of(sim.data, coop)
	var free: float = cap - Capacity.used_places(farm, coop)
	var eggs: Array = []
	for i in 40:
		eggs.append({"fertile": true})
	var born: Array = Animals.hatch_eggs(sim.state, sim.data, farm, eggs, 1.0, coop.id, null, [])
	check_eq(float(born.size()), free, "wyklute pisklęta")
	check_eq(Capacity.used_places(farm, coop), cap, "zajęte miejsca")
	farm["cash"] = 1000.0
	check_eq(sim.dispatch({"type": "buyHen", "farmId": P}).get("error"), "coopFull", "kupno kury")
	var events: Array = []
	Animals.hatch_eggs(sim.state, sim.data, farm, [{"fertile": true}], 1.0, coop.id, null, events)
	check(events.any(func(e): return e.type == "youngNoRoom" and J.eq(e.get("lost"), 1.0)), "youngNoRoom lost=1")


func test_sow_needs_room_for_litter() -> void:
	var sim := TestUtil.new_sim({"seed": 6.0})
	var farm := _farm_with(sim, ["pigs1", "pigs2", "pigs3"])
	var sty := _build(sim, "pigsty")
	check(sim.dispatch({"type": "buyLivestock", "farmId": P, "kind": "sow", "buildingId": sty.id}).ok, "kupno maciory")
	var sow: Variant = J.find(farm.livestock, func(a): return a.role == "sow")
	var litter0: float = sim.data.livestock.pig.litter[0]
	# chlewik poz. 1: 4 miejsca, najmniejszy miot 6 → odmowa
	check(Capacity.capacity_of(sim.data, sty) < 1.0 + litter0, "chlewik poz. 1 za mały")
	check_eq(sim.dispatch({"type": "breedAnimal", "farmId": P, "animalId": sow.id}).get("error"), "noRoomForYoung", "krycie")
	# poród przy braku miejsca: tylu prosiąt, ile się zmieści
	sim.dispatch({"type": "upgradeBuilding", "farmId": P, "buildingId": sty.id})
	check(Capacity.capacity_of(sim.data, sty) >= 1.0 + litter0, "chlewik poz. 2")
	sow["pregnantDays"] = 1.0
	for i in 3:
		Livestock.create_beast(sim.state, sim.data, farm, sty.id, {"species": "pig", "role": "fattener", "breed": "whitePig", "origin": "town", "weight": 40.0})
	_care_every_day(sim, farm)
	var lost: Array = []
	sim.on("youngNoRoom", func(e, _s) -> void: lost.append(e))
	sim.advance(TestUtil.day() + 10)
	check(Capacity.used_places(farm, sty) <= Capacity.capacity_of(sim.data, sty), "chlewik przepełniony")
	check_eq(lost.size(), 1, "youngNoRoom")


func test_bull_breeds_only_with_room() -> void:
	var sim := TestUtil.new_sim({"seed": 8.0})
	var farm := _farm_with(sim, ["garden3", "dairy1", "dairy2"])
	farm.inventory["hay"] = 500.0
	var shed := _build(sim, "cowshed")
	var cap: float = Capacity.capacity_of(sim.data, shed)
	check(sim.dispatch({"type": "buyLivestock", "farmId": P, "kind": "bull", "buildingId": shed.id}).ok, "kupno byka")
	for i in int(cap) - 1:
		check(sim.dispatch({"type": "buyLivestock", "farmId": P, "kind": "cow", "buildingId": shed.id}).ok, "kupno krowy")
	_care_every_day(sim, farm)
	var paused: Array = []
	var over: Array = []
	sim.on("breedingPaused", func(e, _s) -> void: paused.append(e))
	sim.on("dayStarted", func(_e, s) -> void:
		var msg := _over_capacity(s)
		if msg != "":
			over.append(msg)
	)
	sim.advance(TestUtil.day() * 10) # JS: 20 dni
	check(over.is_empty(), "przepełnienie: %s" % [over])
	check(not farm.livestock.any(func(a): return a.get("pregnantDays") != null), "krowa cielna mimo braku miejsca")
	check_eq(paused.size(), 1, "breedingPaused")
	check_eq(Capacity.free_places(sim.data, farm, shed), 0.0, "wolne miejsca")


func test_old_overfull_save_goes_to_holding() -> void:
	var sim := TestUtil.new_sim({"seed": 9.0})
	var farm := _farm_with(sim, ["rabbits1"])
	var hutch := _build(sim, "hutch")
	for i in 26:
		Rabbits.create_rabbit(sim.state, sim.data, farm, hutch.id, {"breed": "rabbitGrey", "role": "doe" if i % 2 == 1 else "kit", "origin": "born"})
	var save: Dictionary = J.parse_json(SaveGame.serialize_save(sim.state))
	save["version"] = 6.0 # zapis sprzed etapu 5.1
	for f in save.state.farms:
		f.erase("holding")
	var res := Simulation.from_save(J.stringify(save), sim.data)
	if not check(not res.has("error"), "wczytanie: %s" % [res.get("error")]):
		return
	var loaded: Simulation = res.sim
	var f: Dictionary = loaded.farm(P)
	var cap: float = Capacity.capacity_of(loaded.data, J.find(f.buildings, func(b): return b.id == hutch.id))
	check_eq(float(Rabbits.rabbits_in(f, hutch.id).size()), cap, "króliki w klatce")
	check_eq(float(f.holding.size()), 26.0 - cap, "kojec")
	check_eq(f.get("holdingNotice"), 26.0 - cap, "holdingNotice")
	# kojec: przeniesienie do nowej klatki i sprzedaż reszty
	var spot: Variant = Land.find_free_spot(loaded.state, loaded.data, f, 1.0, "hutch")
	var cmd := {"type": "build", "farmId": P, "kind": "hutch"}
	cmd.merge(spot)
	check(loaded.dispatch(cmd).ok, "budowa drugiej klatki")
	var h2: Dictionary = f.buildings.back()
	var first: String = f.holding[0].animal.id
	check(loaded.dispatch({"type": "holdingPlace", "farmId": P, "animalId": first, "placeId": h2.id}).ok, "holdingPlace")
	check(Rabbits.rabbits_in(f, h2.id).any(func(a): return a.id == first), "królik w nowej klatce")
	var cash: float = f.cash
	var r := loaded.dispatch({"type": "holdingSell", "farmId": P, "all": true})
	check(r.ok, "holdingSell")
	check_eq(f.holding.size(), 0, "pusty kojec")
	check(f.cash > cash, "gotówka po sprzedaży")
	check_eq(loaded.dispatch({"type": "holdingSell", "farmId": P, "all": true}).get("error"), "holdingEmpty", "pusty kojec – błąd")


## JS: każdy z 4 startów przez 60 dni. Tutaj dwa starty po 12 dni (pełne przebiegi pilnuje test zgodności i JS).
func test_starts_with_bots_within_capacity() -> void:
	for start in ["kurnik", "swinka"]:
		var sim := Simulation.new_game({"seed": 21.0, "start": start, "code": "POJEM1", "rivals": "classic"}, SimData.game_data(), {"autopilot": {"farmId": P, "profile": "allround"}})
		var held := [0.0]
		sim.on("holdingPen", func(e, _s) -> void: held[0] += e.count)
		for d in 12:
			sim.advance(TestUtil.day())
			var msg := _over_capacity(sim)
			if not check(msg == "", "start %s: %s" % [start, msg]):
				break
		check_eq(held[0], 0.0, "start %s: holdingPen" % start)
		for f in sim.state.farms:
			check_eq(f.holding.size(), 0, "start %s: kojec %s" % [start, f.id])
