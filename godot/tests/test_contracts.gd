extends TestCase
## Etap 6.2: zaufanie wsi i umowy na dostawy (propozycje, podpis, dostawy, spóźnienia, stały kurs, zapis).

const P := TestUtil.P
const Region := preload("res://sim/region.gd")
const Contracts := preload("res://sim/contracts.gd")
const Deals := preload("res://sim/deals.gd")
const V := "mlynary"


func _sim(trust: float = 50.0) -> Simulation:
	var sim := TestUtil.new_sim({"seed": 11.0})
	sim.enable_region(false)
	var farm := TestUtil.player(sim)
	TestUtil.set_level(farm, 5.0)
	farm.cash = 1000.0
	farm.region.trust[V] = trust
	return sim


## Umowa na jajka o znanych warunkach (bez losowania).
func _sign(sim: Simulation, size: String = "normal", item: String = "egg") -> Dictionary:
	var farm := TestUtil.player(sim)
	farm.region.offers[V] = {"item": item, "qty": 20.0, "times": 2.0, "every": 4.0, "price": 2.5, "until": 99.0, "story": false}
	var r := sim.dispatch({"type": "signContract", "farmId": P, "village": V, "size": size})
	check(r.ok, str(r.get("error")))
	return farm.region.contracts.get(V, {})


func _trip(sim: Simulation, cargo: Dictionary) -> Dictionary:
	TestUtil.advance_to(sim, 7.0)
	var farm := TestUtil.player(sim)
	for i in cargo:
		farm.inventory[i] = cargo[i]
	var got := []
	var fn := func(e, _s) -> void: got.append(e.trip)
	sim.on("tripReturned", fn)
	var r := sim.dispatch({"type": "sendTrip", "farmId": P, "village": V, "vehicle": "bike", "cargo": cargo, "buy": {}})
	check(r.ok, str(r.get("error")))
	sim.advance(300)
	sim.listeners["tripReturned"].erase(fn)
	return got[0] if got.size() > 0 else {}


func _count(sim: Simulation, type: String) -> Array:
	var out := []
	sim.on(type, func(e, _s) -> void: out.append(e))
	return out


func test_trust_grows_and_gives_better_prices() -> void:
	var sim := _sim(0.0)
	var farm := TestUtil.player(sim)
	var tiers := _count(sim, "trustTier")
	var feed := Region.buy_price(sim.data, farm, V, "feed")
	for i in 3:
		_trip(sim, {"egg": 60.0})
	check(Deals.trust(farm, V) >= 10.0, "trzy porządne dostawy = znajoma twarz")
	check_eq(tiers.size(), 1)
	check_eq(Deals.trust(farm, "zdroj"), 0.0, "każda wieś osobno")
	var price := Region.fresh_price(sim.state, sim.data, farm, V, "egg")
	farm.region.trust[V] = 0.0
	check(Region.fresh_price(sim.state, sim.data, farm, V, "egg") < price, "znajomej twarzy płacą więcej")
	farm.region.trust[V] = 80.0
	check(Region.buy_price(sim.data, farm, V, "feed") < feed, "zakupy taniej dla swoich")


func test_old_region_save_keeps_deliveries() -> void:
	var sim := _sim()
	var farm := TestUtil.player(sim)
	for k in ["trust", "offers", "contracts", "done"]:
		farm.region.erase(k)
	farm.region.visits = {V: 4.0}
	farm.region.sold = {V: 200.0}
	sim.enable_region(false)
	check_near(Deals.trust(farm, V), 11.0, 0.01, "zaufanie z dawnych kursów")
	check_eq(farm.region.contracts, {})


func test_offers_need_trust_and_goods() -> void:
	var sim := _sim(0.0)
	var farm := TestUtil.player(sim)
	check(Contracts.make_offer(sim.state, sim.data, farm, V) == null, "obcemu wieś nie proponuje umowy")
	farm.region.trust[V] = 50.0
	farm.animals.clear()
	farm.inventory = {}
	check(Contracts.make_offer(sim.state, sim.data, farm, V) == null, "nie ma towaru – nie ma propozycji")
	check(Contracts.make_offer(sim.state, sim.data, farm, V, true) == null)
	farm.inventory = {"wheat": 100.0, "carrot": 200.0}
	for i in 30:
		var o: Dictionary = Contracts.make_offer(sim.state, sim.data, farm, V)
		check_eq(o.item, "wheat", "Młynary nie przepadają za marchwią")
		check(o.qty * o.times <= 100.0, "wystarczy tego, co leży w spichlerzu: %s" % str(o))
		for size in sim.data.region.contract.sizes.order:
			check(Contracts.terms(sim.data, farm, o, size).qty * o.times <= 100.0, "nawet z rozmachem")


func test_offers_appear_by_themselves() -> void:
	var sim := _sim()
	var got := _count(sim, "contractOffer")
	sim.advance(1440 * 15)
	check(got.size() >= 1, "przez dwa tygodnie ktoś się zgłosił")
	check(TestUtil.player(sim).region.contracts.is_empty(), "nic nie podpisuje się samo")


func test_contract_price_is_fixed_and_extra_goods_sell_normally() -> void:
	var sim := _sim()
	var farm := TestUtil.player(sim)
	var c := _sign(sim)
	sim.state.region.villages[V].factor["eggs"] = 0.5
	var plain: float = Region.quote(sim.state, sim.data, farm, V, {"egg": 10.0}).total
	check_near(plain, 10.0 * c.price, 0.011, "nasycenie nie rusza umowy")
	var q := Region.quote(sim.state, sim.data, farm, V, {"egg": 60.0})
	check_eq(q.deal.n, 40.0, "dwie dostawy po 20 sztuk")
	check(q.total > 40.0 * c.price and q.total < 60.0 * c.price, "reszta po zwykłej cenie")


func test_contract_from_sign_to_bonus() -> void:
	var sim := _sim()
	var farm := TestUtil.player(sim)
	var done := _count(sim, "contractDone")
	var part := _count(sim, "contractPart")
	var c := _sign(sim, "big")
	check_eq(c.qty, 30.0)
	check_near(c.price, 2.75, 0.001)
	check_eq(sim.dispatch({"type": "signContract", "farmId": P, "village": V}).error, "noOffer")
	_trip(sim, {"egg": 10.0})
	check_eq([part.size(), farm.region.contracts[V].k], [0, 0.0], "za mało na pierwszą dostawę")
	_trip(sim, {"egg": 20.0})
	check_eq([part.size(), farm.region.contracts[V].k], [1, 1.0])
	var before := Deals.trust(farm, V)
	var t := _trip(sim, {"egg": 30.0})
	check_eq(done.size(), 1)
	check(not farm.region.contracts.has(V))
	check_eq(farm.region.done[V], 1.0)
	check_near(t.total, 30.0 * 2.75 + c.bonus, 0.011, "ostatnia dostawa z premią")
	check(Deals.trust(farm, V) > before + 8.0)


func test_late_once_is_forgiven_then_broken() -> void:
	var sim := _sim()
	var farm := TestUtil.player(sim)
	var late := _count(sim, "contractLate")
	var broken := _count(sim, "contractBroken")
	var remind := _count(sim, "contractRemind")
	var cash: float = farm.cash
	_sign(sim)
	sim.advance(1440 * 5)
	check_eq([late.size(), broken.size()], [1, 0], "pierwsze spóźnienie: wieś czeka")
	check(remind.size() >= 1, "było przypomnienie")
	_trip(sim, {"egg": 20.0})
	check(not farm.region.contracts[V].late, "dostawa nadrobiona")
	sim.advance(1440 * 12)
	check_eq([late.size(), broken.size()], [2, 1])
	check(not farm.region.contracts.has(V) and not farm.region.done.has(V))
	check(farm.cash >= cash, "zerwana umowa nie zabiera pieniędzy")


func test_cancel_and_decline() -> void:
	var sim := _sim()
	var farm := TestUtil.player(sim)
	check_eq(sim.dispatch({"type": "cancelContract", "farmId": P, "village": V}).error, "noContract")
	check_eq(sim.dispatch({"type": "declineOffer", "farmId": P, "village": V}).error, "noOffer")
	_sign(sim)
	check(sim.dispatch({"type": "cancelContract", "farmId": P, "village": V}).ok)
	check_eq(Deals.trust(farm, V), 40.0)


func test_route_serves_contract() -> void:
	var sim := _sim()
	var farm := TestUtil.player(sim)
	check_eq(sim.dispatch({"type": "setRoute", "farmId": P, "vehicle": "bike", "route": {"village": V, "days": [0.0], "keep": {}}}).error, "routeEmpty")
	_sign(sim)
	var days := [0.0, 1.0, 2.0, 3.0, 4.0, 5.0, 6.0]
	check(sim.dispatch({"type": "setRoute", "farmId": P, "vehicle": "bike", "route": {"village": V, "days": days, "keep": {"egg": 50.0}}}).ok)
	farm.inventory.egg = 60.0
	var load := Region.route_cargo(sim.state, sim.data, farm, "bike", farm.region.routes.bike)
	check_eq(load, {"egg": 20.0}, "najpierw dostawa z umowy, zapas w domu zostaje")
	farm.inventory.egg = 90.0
	check_eq(Region.route_cargo(sim.state, sim.data, farm, "bike", farm.region.routes.bike), {"egg": 40.0})
	var done := _count(sim, "contractDone")
	for i in 6:
		farm.inventory.egg = 60.0
		sim.advance(1440)
	check_eq(done.size(), 1, "woźnica sam dotrzymał umowy")


func test_contract_survives_save() -> void:
	var sim := _sim()
	_sign(sim)
	var two := Simulation.from_save(sim.to_save({})).sim as Simulation
	two.enable_region(false)
	sim.advance(1440 * 8)
	two.advance(1440 * 8)
	check_eq(JSON.stringify(two.player().region), JSON.stringify(sim.player().region))


func test_texts_cover_villages() -> void:
	var d := SimData.game_data()
	for id in d.region.order:
		check(d.region.contract.texts[id].has("other"), id)
	var prev := -1.0
	for t in d.region.trust.tiers:
		check(t.min > prev)
		prev = t.min


func test_story_offer_is_renewed() -> void:
	var sim := _sim(0.0)
	var farm := TestUtil.player(sim)
	farm.story.on = true
	farm.story.chapter = "podpis"
	farm.story.phase = "goal"
	farm.story.base = 0.0
	farm.inventory = {"wheat": 80.0} # dwie kury to za mało na umowę na jajka
	TestUtil.advance_to(sim, 8.0)
	check(farm.region.offers.has(V), "fabuła nie czeka na zaufanie")
	farm.animals.clear()
	farm.inventory = {"wheat": 80.0}
	farm.region.offers[V] = {"item": "honeyLime", "qty": 5.0, "times": 2.0, "every": 4.0, "price": 20.0, "until": 2.0, "story": true}
	sim.advance(1440 * 2)
	check_eq(farm.region.offers[V].item, "wheat", "nowa propozycja na to, co jest w spichlerzu")
