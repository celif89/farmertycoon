extends TestCase
## Etap 6.1: region (ceny sąsiednich wsi, kursy, stały kurs) i fabuła „Zeszyt dziadka”.

const P := TestUtil.P
const Region := preload("res://sim/region.gd")
const Story := preload("res://sim/story.gd")


func _sim(level: float = 5.0, story: bool = false) -> Simulation:
	var sim := TestUtil.new_sim({"seed": 11.0})
	sim.enable_region(story)
	var farm := TestUtil.player(sim)
	TestUtil.set_level(farm, level)
	farm["cash"] = 1000.0
	return sim


func _send(sim: Simulation, village: String, cargo: Dictionary, vehicle: String = "bike", buy: Dictionary = {}) -> Dictionary:
	return sim.dispatch({"type": "sendTrip", "farmId": P, "village": village, "vehicle": vehicle, "cargo": cargo, "buy": buy})


## Odporny kurs: kury mogą w międzyczasie znieść jajka, więc sprawdzamy pieniądze z pozycji kursu.
func _finish_trip(sim: Simulation) -> Dictionary:
	var got := []
	var fn := func(e, _s) -> void: got.append(e)
	sim.on("tripReturned", fn)
	var n := 0
	while got.is_empty() and n < 2000:
		sim.step()
		n += 1
	sim.listeners["tripReturned"].erase(fn)
	check(got.size() == 1, "kurs wrócił")
	return got[0].trip if got.size() > 0 else {}


func test_off_by_default_and_without_side_effects() -> void:
	var a := TestUtil.new_sim({"seed": 3.0, "events": true})
	var b := TestUtil.new_sim({"seed": 3.0, "events": true})
	b.enable_region(false)
	check(not a.state.has("region"), "bez enable_region nie ma regionu")
	check_eq(a.dispatch({"type": "sendTrip", "farmId": P, "village": "mlynary", "vehicle": "bike", "cargo": {"egg": 1.0}}).error, "regionClosed")
	a.advance(1440 * 12)
	b.advance(1440 * 12)
	check_eq(a.state.rng, b.state.rng, "region ma własną losowość")
	check_eq(a.state.farms[0].cash, b.state.farms[0].cash)
	check_eq(JSON.stringify(a.state.farms[1]), JSON.stringify(b.state.farms[1]), "boty bez zmian")


func test_scenario_has_no_region() -> void:
	var sim := Simulation.new_game({"mode": "scenario", "scenario": SimData.game_data().scenarios.order[0], "seed": 1.0})
	sim.enable_region()
	check(not sim.state.has("region"))


func test_every_good_has_price_and_weight() -> void:
	var sim := _sim()
	var farm := TestUtil.player(sim)
	var goods := Region.goods(sim.data)
	check(goods.size() > 20, "dużo towarów")
	check(not goods.has("cow") and not goods.has("manure"), "bez zwierząt i obornika")
	for v in sim.data.region.order:
		for item in goods:
			check(Region.price(sim.state, sim.data, farm, v, item) > 0.0, "%s w %s" % [item, v])
			check(Region.weight(sim.data, item) > 0.0, item)
		for item in sim.data.region.villages[v].sells:
			check(sim.data.items.has(item), "towar " + item)
			# przywożenie z jednej wsi i sprzedawanie w innej nie może być maszynką do pieniędzy
			if goods.has(item):
				for w in sim.data.region.order:
					check(Region.price(sim.state, sim.data, farm, w, item) <= Region.buy_price(sim.data, farm, v, item) * 1.0 + 1e-9, "handel w kółko: %s %s→%s" % [item, v, w])


func test_quote_falls_with_quantity() -> void:
	var sim := _sim()
	var farm := TestUtil.player(sim)
	var one: float = Region.quote(sim.state, sim.data, farm, "mlynary", {"egg": 1.0}).total
	var many: Dictionary = Region.quote(sim.state, sim.data, farm, "mlynary", {"egg": 150.0})
	check_near(one, Region.price(sim.state, sim.data, farm, "mlynary", "egg"), 0.02)
	check(many.total < one * 150.0 and many.total > one * 150.0 * 0.6, "taniej, ale nie za darmo: %s" % many.total)
	var split := Region.quote(sim.state, sim.data, farm, "mlynary", {"egg": 2000.0})
	check_near(split.factor.eggs, sim.data.region.minFactor, 1e-6, "najniższa cena")


func test_trip_sells_and_brings_goods() -> void:
	var sim := _sim()
	var farm := TestUtil.player(sim)
	TestUtil.advance_to(sim, 8.0)
	farm.inventory.egg = 40.0
	farm.inventory.feed = 0.0
	var cash: float = farm.cash
	var r := _send(sim, "mlynary", {"egg": 30.0}, "bike", {"feed": 1.0})
	check(r.ok, str(r.get("error")))
	check_eq(farm.inventory.egg, 10.0)
	check_near(farm.cash, cash - 6.4, 1e-6, "pasza zapłacona z góry, rower za darmo")
	check_eq(_send(sim, "debina", {"egg": 5.0}).error, "vehicleBusy")
	var trip := _finish_trip(sim)
	check_eq(sim.state.time.minute, trip.start + 96.0, "6 km × 8 min × 2")
	check(trip.total > 40.0, "jajka sprzedane: %s" % trip.total)
	check_near(farm.cash, cash - 6.4 + trip.total, 0.011)
	check_eq(farm.inventory.feed, 1.0)
	check_eq(farm.region.visits.mlynary, 1.0)
	check_near(farm.region.sold.mlynary, trip.total, 1e-6)
	check(Region.price(sim.state, sim.data, farm, "mlynary", "egg") < trip.total / 30.0 + 0.05, "nasycenie")
	check(farm.region.trips.is_empty())


func test_prices_recover() -> void:
	var sim := _sim()
	sim.state.region.villages.zdroj.factor["eggs"] = 0.5
	sim.advance(1440 * 10)
	check(sim.state.region.villages.zdroj.factor.get("eggs", 1.0) > 0.93, "cena wraca")


func test_trip_rules() -> void:
	var sim := _sim()
	var farm := TestUtil.player(sim)
	TestUtil.advance_to(sim, 8.0)
	farm.inventory.egg = 500.0
	check_eq(_send(sim, "mlynary", {"egg": 200.0}).error, "tripTooHeavy")
	check_eq(_send(sim, "mlynary", {}).error, "tripEmpty")
	check_eq(_send(sim, "mlynary", {"egg": 600.0}).error, "notEnoughItems")
	check_eq(_send(sim, "mlynary", {"egg": -1.0}).error, "badQty")
	check_eq(_send(sim, "mlynary", {"cow": 1.0}).error, "cannotSell")
	check_eq(_send(sim, "nigdzie", {"egg": 1.0}).error, "unknownVillage")
	check_eq(_send(sim, "mlynary", {"egg": 1.0}, "van").error, "noVehicle")
	check_eq(_send(sim, "mlynary", {"egg": 1.0}, "order").error, "noVehicle")
	check_eq(_send(sim, "mlynary", {"egg": 1.0}, "bike", {"hay": 1.0}).error, "cannotBuy")
	check_eq(farm.inventory.egg, 500.0, "błąd niczego nie zabiera")
	TestUtil.advance_to(sim, 20.0)
	check_eq(_send(sim, "mlynary", {"egg": 1.0}).error, "regionNight")


func test_vehicles() -> void:
	var sim := _sim(3.0)
	var farm := TestUtil.player(sim)
	check_eq(sim.dispatch({"type": "buyVehicle", "farmId": P, "vehicle": "van"}).error, "locked")
	check_eq(sim.dispatch({"type": "buyVehicle", "farmId": P, "vehicle": "bike"}).error, "alreadyOwned")
	check(sim.dispatch({"type": "buyVehicle", "farmId": P, "vehicle": "cart"}).ok)
	check_eq(farm.cash, 580.0)
	check(Ranking.farm_wealth(sim.data, farm, sim.state) > 580.0 + 200.0)


func test_route_sends_surplus() -> void:
	var sim := _sim()
	var farm := TestUtil.player(sim)
	farm.inventory.egg = 100.0
	check_eq(sim.dispatch({"type": "setRoute", "farmId": P, "vehicle": "bike", "route": {"village": "mlynary", "days": [], "keep": {"egg": 1.0}}}).error, "routeEmpty")
	check(sim.dispatch({"type": "setRoute", "farmId": P, "vehicle": "bike", "route": {"village": "mlynary", "days": [0, 1, 2, 3, 4, 5, 6], "keep": {"egg": 10}}}).ok)
	var trip := _finish_trip(sim)
	check(trip.auto == true and trip.cargo.egg >= 90.0, "nadwyżka ponad 10: %s" % str(trip.cargo))
	check(farm.inventory.egg >= 10.0)
	check(sim.dispatch({"type": "setRoute", "farmId": P, "vehicle": "bike", "route": null}).ok)
	check(farm.region.routes.is_empty())


func test_save_in_the_middle_of_a_trip() -> void:
	var sim := _sim(5.0, true)
	var farm := TestUtil.player(sim)
	TestUtil.advance_to(sim, 8.0)
	farm.inventory.egg = 40.0
	check(_send(sim, "zdroj", {"egg": 40.0}).ok)
	sim.advance(100)
	var r := Simulation.from_save(sim.to_save({}))
	check(not r.has("error"), str(r.get("error")))
	var two: Simulation = r.sim
	two.enable_region()
	sim.advance(1440)
	two.advance(1440)
	check_eq(two.player().cash, sim.player().cash, "wczytana gra toczy się tak samo")
	check_eq(two.player().region.visits.zdroj, 1.0)
	check_eq(JSON.stringify(two.state.region), JSON.stringify(sim.state.region))


# ---------- fabuła ----------

func _talk(sim: Simulation, phase: String) -> bool:
	var S: Dictionary = sim.player().story
	var n := 0
	while S.phase != phase and n < 1440 * 4:
		sim.step()
		n += 1
	return check(S.phase == phase, "faza %s rozdziału %s" % [phase, S.chapter])


func test_story_from_start_to_end() -> void:
	for pick in [0, 1]:
		var sim := _sim(4.0, true)
		var farm := TestUtil.player(sim)
		var rep: float = farm.reputation
		for ch in sim.data.story.chapters:
			if not _talk(sim, "intro"):
				return
			check_eq(farm.story.chapter, ch.id)
			if ch.has("choice"):
				check_eq(sim.dispatch({"type": "storyNext", "farmId": P}).error, "needChoice")
			var cmd := {"type": "storyNext", "farmId": P}
			if ch.has("choice"):
				cmd["choice"] = ch.choice.options[pick].id
			var r := sim.dispatch(cmd)
			check(r.ok, str(r.get("error")))
			if ["trip", "sell", "contract", "contractAny", "bill", "tour", "make", "sellMade", "agroStop", "agroTasting", "agroFest", "leagueJoin", "leagueWin", "managerDays"].has(ch.goal.type):
				check_eq(Story.goal_progress(sim.data, farm).value, 0.0, "postęp od zera")
			# wóz jajek aż do skutku
			var tries := 0
			while farm.story.phase == "goal" and tries < 30:
				tries += 1
				TestUtil.advance_to(sim, 7.0)
				farm.inventory.egg = 150.0
				if ch.goal.type == "account":
					check(sim.dispatch({"type": "openAccount", "farmId": P}).ok)
					sim.advance(10)
					continue
				if ch.goal.type == "bill":
					farm.cash = 1000.0
					var want: float = ch.choice.options[pick].bill
					check_eq(Story.goal_progress(sim.data, farm).target, want, "kwota z decyzji")
					check(sim.dispatch({"type": "payBill", "farmId": P, "amount": 5000.0}).ok)
					check_near(farm.cash, 1000.0 - want, 0.011)
					sim.advance(10)
					continue
				# etap 7.1: warsztat i wyroby
				if ch.goal.type == "workshop":
					farm.buildings.append({"id": "kuchnia", "type": "kitchen", "plotId": farm.plotId, "x": 30.0, "z": 30.0, "rot": 0.0, "level": 1.0})
				elif ch.goal.type == "make":
					farm.workshop.made["mayo"] = J.nz(farm.workshop.made.get("mayo"), 0.0) + ch.goal.amount
				elif ch.goal.type == "makeKinds":
					farm.workshop.made.merge({"bread": 1.0, "pasta": 1.0})
				elif ch.goal.type == "agroTasting":
					farm.inventory["bread"] = 20.0
					for w in sim.data.region.order:
						sim.dispatch({"type": "agroTasting", "farmId": P, "village": w})
				elif ch.goal.type == "agroFest":
					farm.inventory["bread"] = 20.0
					farm.cash = maxf(farm.cash, 1000.0)
					check(sim.dispatch({"type": "agroFest", "farmId": P}).ok)
				# etap 7.3: plebiscyt, zarządca, drogi do potęgi
				elif ch.goal.type == "leagueJoin":
					check(sim.dispatch({"type": "joinLeague", "farmId": P}).ok)
				elif ch.goal.type == "managerDays":
					farm.cash = maxf(farm.cash, 1000.0)
					sim.dispatch({"type": "hireManager", "farmId": P, "person": "zenon"})
				elif ["leaguePoints", "glorySteps", "leagueWin"].has(ch.goal.type):
					farm.cash = 40000.0
					farm.workshop.made["mayo"] = J.nz(farm.workshop.made.get("mayo"), 0.0) + 100.0
					for w in sim.data.region.order:
						farm.region.trust[w] = 90.0
				elif ch.goal.type == "agroOwn":
					# po kursie do każdej wsi, a w środku tygodnia degustacje
					farm.inventory["bread"] = 20.0
					for w in sim.data.region.order:
						sim.dispatch({"type": "agroTasting", "farmId": P, "village": w})
					farm.region.vehicles = ["bike", "cart", "van"]
					var w1: String = sim.data.region.order[tries % 4]
					check(_send(sim, w1, {"egg": 120.0}, "van").ok)
					_finish_trip(sim)
				if Story.goal_village(sim.data, farm, ch.goal) == "":
					sim.advance(60) # plebiscyt liczy punkty co godzinę
					continue
				var v: String = Story.goal_progress(sim.data, farm).village
				sim.advance(10) # czas na propozycję umowy
				if ch.goal.type.begins_with("contract") and farm.region.offers.has(v):
					check(sim.dispatch({"type": "signContract", "farmId": P, "village": v, "size": "small"}).ok)
				var load := {"egg": 100.0}
				if ch.goal.type == "sellMade":
					farm.inventory["cheese"] = 15.0
					load = {"cheese": 15.0}
				var c: Variant = farm.region.contracts.get(v)
				if c != null and c.item != "egg":
					farm.inventory[c.item] = 200.0
					load = {c.item: minf(c.qty * c.times, floorf(15.0 / Region.weight(sim.data, c.item)))}
				check(_send(sim, v, load).ok)
				_finish_trip(sim)
				sim.advance(10)
			check(tries <= (3 if ["trip", "sell", "contract", "account", "bill", "workshop", "make", "makeKinds", "sellMade", "agroStop", "agroTasting", "agroFest"].has(ch.goal.type) else 20), "rozdział %s: %d kursów" % [ch.id, tries])
			check_eq(farm.story.phase, "outro")
			check(Story.lines(sim.data, farm.story, ch.outro).size() >= 2)
			check(sim.dispatch({"type": "storyNext", "farmId": P}).ok)
		check_eq(farm.story.phase, "end")
		check_eq(farm.story.done.size(), sim.data.story.chapters.size())
		check(farm.reputation > rep, "nagrody z reputacją")
		check(Params.param(sim.data, farm, "feedUse", 1.0) < 1.0, "śruta dziadka działa")
		check(farm.animals.any(func(a): return a.origin == "gift" and a.breed == "greenleg") or farm.story.done.has("okiennice"))
		check_eq(sim.dispatch({"type": "storyNext", "farmId": P}).error, "noTalk")


func test_story_can_be_switched_off() -> void:
	var sim := _sim(5.0, false)
	sim.advance(1440 * 3)
	check_eq(sim.player().story.phase, "wait")
	check(sim.dispatch({"type": "setStory", "farmId": P, "on": true}).ok)
	_talk(sim, "intro")


func test_old_save_joins() -> void:
	var old := TestUtil.new_sim({"seed": 2.0})
	old.advance(1440)
	var r := Simulation.from_save(old.to_save({}))
	r.sim.enable_region()
	check(r.sim.state.region.villages.size() == 4)
	check_eq(r.sim.player().story.on, true)


func test_story_data_is_consistent() -> void:
	var d := SimData.game_data()
	var flags := {}
	for ch in d.story.chapters:
		var texts: Array = ch.intro + ch.outro
		if ch.has("choice"):
			check(ch.choice.options.size() == 2)
			for o in ch.choice.options:
				flags[o.flag] = true
				texts.append(o.reply)
		for l in texts:
			check(d.story.people.has(l.who), "osoba " + str(l.who))
			check(not l.has("if") or flags.has(l["if"]), "nieznana decyzja")
			check(str(l.text).length() < 260, "za długa kwestia: " + str(l.text))
		check(["trustAll", "account", "bill", "contractAny", "tour", "workshop", "make", "makeKinds", "agroOwn", "agroStop", "agroTasting", "agroFest", "leagueJoin", "leaguePoints", "leagueWin", "managerDays", "glorySteps"].has(ch.goal.type) or d.region.villages.has(ch.goal.village), ch.id)
		check(ch.has("page") and ch.reward.has("text"), ch.id)
