extends TestCase
## Etap 7.2: AGROMAX – klienci wsi, ceny, gazetka, autobus, degustacje, plakaty, festyn, „Krysia pilnuje”, zapis.

const P := TestUtil.P
const Agromax := preload("res://sim/agromax.gd")
const Region := preload("res://sim/region.gd")
const Contracts := preload("res://sim/contracts.gd")
const Deals := preload("res://sim/deals.gd")


func _sim(opened: bool = true) -> Simulation:
	var sim := TestUtil.new_sim({"seed": 7.0})
	sim.enable_region(false)
	var farm := TestUtil.player(sim)
	TestUtil.set_level(farm, 9.0 if opened else 7.0)
	farm.cash = 5000.0
	farm.region.vehicles = ["bike", "cart", "van"]
	if opened:
		Agromax.open_store(sim.state, sim.data, farm, [])
	return sim


func _do(sim: Simulation, cmd: Dictionary) -> Dictionary:
	return sim.dispatch(J.merged(cmd, {"farmId": P}))


func _types(ev: Array) -> Array:
	return ev.map(func(e: Dictionary) -> String: return e.type)


## Sam AGROMAX o podanej minucie doby (bez symulowania całej wsi).
func _tick(sim: Simulation, mod: float, days: float = 1.0) -> Array:
	var T := 1440.0
	sim.state.time.minute = (floorf(sim.state.time.minute / T) + days) * T + mod
	var ev: Array = []
	Agromax.agro_minute(sim.state, sim.data, ev, mod)
	return ev


func test_closed_has_no_effect() -> void:
	var sim := _sim(false)
	var farm := TestUtil.player(sim)
	check_eq(Agromax.of(farm), null)
	check_eq(Agromax.price_factor(sim.state, sim.data, farm, "mlynary", "eggs"), 1.0)
	check_eq(_do(sim, {"type": "agroTasting", "village": "mlynary"}).error, "agroClosed")
	check_eq(_tick(sim, 360.0), [], "za niski poziom")
	TestUtil.set_level(farm, 8.0)
	check_eq(_types(_tick(sim, 360.0)), ["agroOpen"], "bez fabuły otwiera się od poziomu")
	# wersja wzorcowa (bez regionu) nic o nim nie wie
	var bare := TestUtil.new_sim({"seed": 7.0})
	check_eq(_do(bare, {"type": "agroFest"}).error, "agroClosed")
	check_eq(Agromax.watch_commands(bare.state, bare.data, TestUtil.player(bare), 540.0, {}), [])


func test_story_opens_store() -> void:
	var sim := TestUtil.new_sim({"seed": 7.0})
	sim.enable_region(true)
	var farm := TestUtil.player(sim)
	TestUtil.set_level(farm, 9.0)
	check_eq(_tick(sim, 360.0), [], "z fabułą czeka na rozdział")
	farm.story.chapter = "grosze"
	farm.story.phase = "intro"
	var r := _do(sim, {"type": "storyNext"})
	check(r.ok and _types(r.events).has("agroOpen"))
	check(Agromax.of(farm) != null)
	check_eq(Agromax.own_villages(sim.data, farm), 0, "na starcie żadna wieś nie jest przekonana")


func test_prices_by_customers() -> void:
	var sim := _sim()
	var farm := TestUtil.player(sim)
	var A: Dictionary = farm.region.agro
	var last := INF
	for t in sim.data.agromax.tiers:
		A.share.mlynary = float(t.min)
		var p := Region.price(sim.state, sim.data, farm, "mlynary", "egg")
		check(p < last, "próg %s obniża cenę" % t.name)
		last = p
		check_near(Region.quote(sim.state, sim.data, farm, "mlynary", {"egg": 1.0}).total, p, 0.02)
	A.share.mlynary = 85.0
	var bread := Region.price(sim.state, sim.data, farm, "mlynary", "bread")
	var deal := Region.fresh_price(sim.state, sim.data, farm, "mlynary", "egg")
	A.share.mlynary = 15.0
	check_eq(bread, Region.price(sim.state, sim.data, farm, "mlynary", "bread"), "wyrobów nie dotyczy")
	check_eq(deal, Region.fresh_price(sim.state, sim.data, farm, "mlynary", "egg"), "ceny w umowach też nie")


func test_delivery_wins_customers_back() -> void:
	var sim := _sim()
	var farm := TestUtil.player(sim)
	TestUtil.advance_to(sim, 7.0)
	var before := Agromax.share(sim.data, farm, "mlynary")
	farm.inventory["egg"] = 100.0
	check(_do(sim, {"type": "sendTrip", "village": "mlynary", "vehicle": "van", "cargo": {"egg": 100.0}}).ok)
	sim.advance(60)
	var after := Agromax.share(sim.data, farm, "mlynary")
	check(after < before - 3.0, "%s → %s" % [before, after])
	check(Agromax.visit_points(sim.data, {"bread": 60.0}, false) > Agromax.visit_points(sim.data, {"egg": 60.0}, false), "wyroby przekonują bardziej")
	check(Agromax.visit_points(sim.data, {"egg": 9999.0}, false) <= float(sim.data.agromax.visit.max))


func test_growth_trust_and_posters() -> void:
	var sim := _sim()
	var farm := TestUtil.player(sim)
	var g := Agromax.growth(sim.state, sim.data, farm, "debina")
	check_near(g, float(sim.data.agromax.growPerDay), 1e-9)
	farm.region.trust.debina = 80.0
	var g2 := Agromax.growth(sim.state, sim.data, farm, "debina")
	check(g2 < g * 0.6, "zaufanie hamuje AGROMAX")
	var cash: float = farm.cash
	check(_do(sim, {"type": "agroPosters", "village": "debina"}).ok)
	check_eq(farm.cash, cash - float(sim.data.agromax.posters.cost))
	check(Agromax.growth(sim.state, sim.data, farm, "debina") < g2)
	check_eq(_do(sim, {"type": "agroPosters", "village": "debina"}).error, "agroPosted")
	check_eq(Agromax.posters_left(sim.state, sim.data, farm, "debina"), float(sim.data.agromax.posters.days))
	sim.state.time.minute += 1440.0 * float(sim.data.agromax.posters.days)
	check_eq(Agromax.posters_left(sim.state, sim.data, farm, "debina"), 0.0)
	# bez gracza klientów przybywa, ale tylko do max
	for i in 60:
		_tick(sim, 0.0)
	check_near(Agromax.share(sim.data, farm, "zdroj"), float(sim.data.agromax.max), 1e-9)
	farm.cash = 1.0
	check_eq(_do(sim, {"type": "agroPosters", "village": "zdroj"}).error, "notEnoughCash")


func test_promo_is_announced_and_ends() -> void:
	var sim := _sim()
	var farm := TestUtil.player(sim)
	var ev := _tick(sim, 360.0, float(sim.data.agromax.promo.first))
	check(_types(ev).has("agroPromo"))
	var p: Dictionary = farm.region.agro.promo
	check_eq(Agromax.promo_now(sim.state, sim.data, farm), null, "dziś tylko zapowiedź")
	var f := Agromax.price_factor(sim.state, sim.data, farm, "mlynary", p.cat)
	sim.state.time.minute += 1440.0
	check(Agromax.promo_now(sim.state, sim.data, farm) != null)
	check_near(Agromax.price_factor(sim.state, sim.data, farm, "mlynary", p.cat), f * float(sim.data.agromax.promo.factor), 1e-9)
	farm.region.agro.share.mlynary = 3.0
	check_near(Agromax.price_factor(sim.state, sim.data, farm, "mlynary", p.cat), float(sim.data.agromax.tiers[0].price), 1e-9, )
	sim.state.time.minute = float(p.until) * 1440.0 - 1440.0
	check(_types(_tick(sim, 0.0)).has("agroPromoEnd"), "gazetka się kończy")
	check_eq(farm.region.agro.promo, null)


func test_promo_list_matches_goods() -> void:
	var d := SimData.full_data()
	var cats: Array = d.balance.trade.categories.map(func(c: Dictionary) -> String: return c.id)
	for p in d.agromax.promo.list:
		check(cats.has(p.cat) and not d.agromax.immune.has(p.cat), str(p.cat))
	check(d.agromax.immune.has("homemade"))


func test_bus() -> void:
	var sim := _sim()
	var farm := TestUtil.player(sim)
	var ev: Array = []
	Agromax.ensure_bus(sim.state, sim.data, farm, ev)
	check_eq(_types(ev), ["agroBus"])
	var v: String = farm.region.agro.bus.village
	# mały kurs nie wystarczy, porządny – tak
	Agromax.visited(sim.data, farm, v, {"egg": 5.0}, 5.0, false, ev)
	check(farm.region.agro.bus != null)
	ev.clear()
	Agromax.visited(sim.data, farm, v, {"egg": 40.0}, 40.0, false, ev)
	check(_types(ev).has("agroBusEmpty"))
	check_eq(farm.region.agro.stopped, 1.0)
	# niezatrzymany zabiera klientów
	Agromax.start_bus(sim.state, sim.data, farm, [])
	v = farm.region.agro.bus.village
	var before := Agromax.share(sim.data, farm, v)
	sim.state.time.minute = float(farm.region.agro.bus.until) * 1440.0 - 1440.0
	check(_types(_tick(sim, 0.0)).has("agroBusGone"))
	check(Agromax.share(sim.data, farm, v) >= before + float(sim.data.agromax.bus.gain))


func test_tasting_and_fest() -> void:
	var sim := _sim()
	var farm := TestUtil.player(sim)
	check_eq(_do(sim, {"type": "agroTasting", "village": "zdroj"}).error, "needMade")
	check_eq(_do(sim, {"type": "agroTasting", "village": "x"}).error, "unknownVillage")
	farm.inventory["bread"] = 4.0
	farm.inventory["mayo"] = 3.0
	var s := Agromax.share(sim.data, farm, "zdroj")
	var t := Deals.trust(farm, "zdroj")
	var r := _do(sim, {"type": "agroTasting", "village": "zdroj"})
	check(r.ok, str(r.get("error")))
	check_eq(Agromax.made_count(sim.data, farm), 2.0, "pięć sztuk na stole")
	check_near(s - Agromax.share(sim.data, farm, "zdroj"), float(sim.data.agromax.tasting.cut), 1e-9)
	check(Deals.trust(farm, "zdroj") > t)
	farm.inventory["bread"] = 50.0
	check_eq(_do(sim, {"type": "agroTasting", "village": "zdroj"}).error, "agroWait")
	check(_do(sim, {"type": "agroTasting", "village": "debina"}).ok, "w innej wsi można")
	var rep: float = farm.reputation
	check(_do(sim, {"type": "agroFest"}).ok)
	check(farm.reputation > rep)
	check_eq(_do(sim, {"type": "agroFest"}).error, "agroWait")
	check_eq(farm.region.agro.fests, 1.0)
	sim.state.time.minute += 1440.0 * float(sim.data.agromax.fest.cooldown)
	farm.cash = 10.0
	check_eq(_do(sim, {"type": "agroFest"}).error, "notEnoughCash")


func test_watch_does_it_alone() -> void:
	var sim := _sim()
	var farm := TestUtil.player(sim)
	farm.inventory["bread"] = 60.0
	sim.advance(1440)
	check_eq(farm.region.agro.tastings, 0.0, "wyłączone nic nie robi")
	check_eq(_do(sim, {"type": "setAgroWatch", "on": true, "keep": 2.5}).error, "badQty")
	check(_do(sim, {"type": "setAgroWatch", "on": true, "keep": 50.0}).ok)
	var routine: float = farm.actions.routine if farm.get("actions") != null else 0.0
	sim.advance(1440 * 4)
	check_eq(farm.region.agro.tastings, 2.0, "zostawia zapas")
	check_eq(farm.inventory.bread, 50.0)
	check(not farm.has("actions") or farm.actions.routine <= routine, "nie liczy się jako klikanie gracza")


func test_contract_helps_and_save_keeps_state() -> void:
	var sim := _sim()
	var farm := TestUtil.player(sim)
	check(Agromax.visit_points(sim.data, {"egg": 20.0}, true) > Agromax.visit_points(sim.data, {"egg": 20.0}, false))
	Agromax.start_promo(sim.state, sim.data, farm, [])
	Agromax.start_bus(sim.state, sim.data, farm, [])
	var back := Simulation.from_save(sim.to_save())
	check(back.has("sim"))
	back.sim.enable_region(false)
	check_eq(JSON.stringify(TestUtil.player(back.sim).region.agro), JSON.stringify(farm.region.agro))
	# zapis sprzed 7.2: AGROMAX dopisuje się sam i czeka
	farm.region.erase("agro")
	var old := Simulation.from_save(sim.to_save())
	old.sim.enable_region(false)
	check_eq(Agromax.of(TestUtil.player(old.sim)), null)


## Gracz, który normalnie handluje (po kursie dziennie, na zmianę do każdej wsi), utrzymuje wsie po swojej stronie.
func test_normal_play_holds_agromax() -> void:
	var sim := _sim()
	var farm := TestUtil.player(sim)
	var order: Array = sim.data.region.order
	for v in order:
		farm.region.trust[v] = 40.0
	for i in 40:
		_tick(sim, 0.0)
		Agromax.visited(sim.data, farm, order[i % 4], {"egg": 90.0}, 90.0, false, [])
	for v in order:
		check(Agromax.tier_index(sim.data, farm, v) <= 1, "%s: %s" % [v, Agromax.share(sim.data, farm, v)])
