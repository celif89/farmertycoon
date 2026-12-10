extends TestCase
## Ceny, targ, sklep i skup – odpowiednik wybranych przypadków z tests/economy.test.js i tests/trade.test.js.

const P := TestUtil.P


## Przewija do otwarcia targu (dzień 3 = środa).
func _open_market(sim: Simulation) -> void:
	while not Market.is_market_open(sim.state):
		sim.step()


func _hutch_with(sim: Simulation, farm: Dictionary, n: int, role: String = "kit") -> Dictionary:
	farm.development.owned.append("rabbits1")
	farm["cash"] = farm.cash + 500.0
	var spot: Variant = Land.find_free_spot(sim.state, sim.data, farm, 1.0, "hutch")
	var cmd := {"type": "build", "farmId": P, "kind": "hutch"}
	cmd.merge(spot)
	check(sim.dispatch(cmd).ok, "budowa klatki")
	var h: Dictionary = farm.buildings.back()
	for i in n:
		var a: Dictionary = Rabbits.create_rabbit(sim.state, sim.data, farm, h.id, {"breed": "rabbitGrey", "role": role, "origin": "born"})
		a["ageDays"] = 30.0
	return h


func _sum_qty(events: Array, item: String) -> float:
	var s := 0.0
	for e in events:
		if e.item == item:
			s += e.qty
	return s


# ---- getPrice (economy.test.js) ----

func test_shop_buy_and_sell_prices() -> void:
	var sim := TestUtil.new_sim()
	var shop: Dictionary = sim.data.balance.shop
	check_eq(Economy.get_price(sim.state, sim.data, "shop", "egg", P, "sell"), shop.buys.egg, "skup jajek")
	check_eq(Economy.get_price(sim.state, sim.data, "shop", "feed", P, "buy"), shop.sells.feed, "pasza")
	check_eq(Economy.get_price(sim.state, sim.data, "shop", "hen", P, "buy"), shop.sells.hen, "kura")
	check(shop.villagerEggPrice > shop.buys.egg, "Krysia sprzedaje drożej, niż skupuje")


func test_market_price_season_and_skill() -> void:
	var sim := TestUtil.new_sim()
	var base := Market.market_price(sim.state, sim.data, "egg")
	check_near(base, sim.data.items.egg.trade.market.basePrice * sim.data.balance.time.seasons[0].eggPriceFactor, 0.005, "cena bazowa")
	TestUtil.player(sim).skills.append("marketWit")
	check_near(Economy.get_price(sim.state, sim.data, "market", "egg", P), base * 1.05, 0.005, "Targowy spryt")


# ---- sklep: limit skupu ----

func test_shop_daily_egg_limit() -> void:
	var sim := TestUtil.new_sim()
	var farm := TestUtil.player(sim)
	farm.inventory["egg"] = 100.0
	var room := Market.shop_egg_room(sim.state, sim.data, farm)
	check(room > 0.0, "limit > 0")
	check(sim.dispatch({"type": "sell", "farmId": P, "place": "shop", "item": "egg", "qty": 100.0}).ok, "sprzedaż")
	check_eq(farm.inventory.egg, 100.0 - room, "jajka po sprzedaży")
	check_eq(sim.dispatch({"type": "sell", "farmId": P, "place": "shop", "item": "egg", "qty": 1.0}).get("error"), "shopLimit", "ponad limit")
	# limit globalny: inne gospodarstwo dostaje tylko resztę
	var other: Dictionary = sim.farm("farm3")
	other.inventory["egg"] = 100.0
	sim.dispatch({"type": "sell", "farmId": "farm3", "place": "shop", "item": "egg", "qty": 100.0})
	check(sim.state.market.shop.eggsBoughtToday <= sim.data.balance.shop.eggDailyLimit, "limit globalny")
	# o północy limit się odnawia
	TestUtil.advance_to(sim, 0.0)
	check_eq(Market.shop_egg_room(sim.state, sim.data, farm), room, "limit po północy")
	# wyższa reputacja = większy limit u Krysi
	farm["reputation"] = 10.0
	var low := Market.shop_egg_room(sim.state, sim.data, farm)
	farm["reputation"] = 90.0
	check(Market.shop_egg_room(sim.state, sim.data, farm) > low, "reputacja zwiększa limit")


func test_feed_on_credit() -> void:
	var sim := TestUtil.new_sim()
	var farm := TestUtil.player(sim)
	farm["cash"] = 2.0
	check(sim.dispatch({"type": "buy", "farmId": P, "item": "feed", "qty": 1.0}).ok, "pasza na zeszyt")
	check(farm.cash < 0.0, "gotówka poniżej zera")
	check_eq(sim.dispatch({"type": "buy", "farmId": P, "item": "feed", "qty": 20.0}).get("error"), "notEnoughCash", "za duży dług")
	check_eq(sim.dispatch({"type": "buyHen", "farmId": P}).get("error"), "notEnoughCash", "kur na zeszyt nie ma")


# ---- targ: model ceny ----

func test_market_days_and_hours() -> void:
	var sim := TestUtil.new_sim()
	var farm := TestUtil.player(sim)
	farm.inventory["egg"] = 5.0
	var f: Variant = Market.forecast_price(sim.state, sim.data, "egg")
	check_eq(f.day, 3.0, "prognoza: dzień targu")
	check(f.price > 0.0, "prognoza: cena")
	_open_market(sim)
	check_eq(sim.calendar().weekdayName, "Środa", "dzień targu")
	check_near(sim.hour(), 6.0, 0.05, "godzina otwarcia")
	check(sim.dispatch({"type": "marketList", "farmId": P, "qty": 5.0}).ok, "wystawienie")
	TestUtil.advance_to(sim, 13.5)
	check(not Market.is_market_open(sim.state), "targ zamknięty po 13")


func test_oversupply_lowers_price_then_recovers() -> void:
	var sim := TestUtil.new_sim()
	var def: Dictionary = sim.data.items.egg.trade.market
	var farm := TestUtil.player(sim)
	TestUtil.set_level(farm, 5.0)
	_open_market(sim)
	var before := Market.market_price(sim.state, sim.data, "egg")
	farm.inventory["egg"] = 1000.0
	sim.dispatch({"type": "marketList", "farmId": P, "qty": 1000.0, "price": null})
	TestUtil.advance_to(sim, 13.2)
	var m: Dictionary = sim.state.market.items.egg
	check(m.factor < 1.0, "factor < 1")
	check(m.factor >= def.minFactor - 1e-9, "factor >= minFactor")
	check(Market.market_price(sim.state, sim.data, "egg") < before, "cena spadła")
	var low: float = m.factor
	TestUtil.advance_to(sim, 0.1)
	check_near(m.factor - low, (1.0 - low) * def.recoveryPerDay, 0.000005, "odbicie ceny")
	check(m.history.size() > 0, "historia ceny")


func test_buyers_choose_cheaper_stall() -> void:
	var sim := TestUtil.new_sim()
	var a := TestUtil.player(sim)
	var b: Dictionary = sim.farm("farm2")
	TestUtil.set_level(a, 3.0)
	TestUtil.set_level(b, 3.0)
	_open_market(sim)
	var p0 := Market.market_price(sim.state, sim.data, "egg")
	a.inventory["egg"] = 10.0
	b.inventory["egg"] = 10.0
	a["reputation"] = 50.0
	b["reputation"] = 50.0
	sim.dispatch({"type": "marketList", "farmId": P, "qty": 10.0, "price": p0 * 0.9})
	sim.dispatch({"type": "marketList", "farmId": "farm2", "qty": 10.0, "price": p0 * 1.1})
	sim.state.market.items.egg["demandToday"] = 10.0
	sim.state.market.items.egg["demandAcc"] = 0.0
	sim.state.market.session["openMinute"] = fmod(sim.state.time.minute, float(TestUtil.day())) - 30.0
	sim.state.market.session["closeMinute"] = sim.state.market.session.openMinute + 60.0
	Market.market_tick(sim.state, sim.data, [], func(_a, _b, _c): pass)
	check(J.nz(a.stall.goods.get("egg"), 0.0) < J.nz(b.stall.goods.get("egg"), 0.0), "tańszy stragan sprzedaje więcej")


# ---- skup (trade.test.js) ----

func test_skup_catalog_prices() -> void:
	var sim := TestUtil.new_sim()
	var farm := TestUtil.player(sim)
	for item in Goods.market_goods(sim.data):
		var def: Dictionary = sim.data.items[item].trade
		if J.truthy(def.get("skupRef")):
			continue # zwierzęta z indywidualną wyceną (waga) – osobny test
		check(def.skup >= 0.5 and def.skup <= 0.7, "%s: skup %s" % [item, J.str(def.skup)])
		check(Trade.skup_price(sim.state, sim.data, farm, item) < Market.market_price(sim.state, sim.data, item), "%s: skup tańszy niż targ" % item)
	for item in Goods.trade_goods(sim.data):
		check(J.truthy(sim.data.items[item].trade.get("cat")), "%s: kategoria" % item)


func test_skup_buys_every_good_anytime() -> void:
	var sim := TestUtil.new_sim()
	var farm := TestUtil.player(sim)
	# weekday 0, 23:00
	while sim.calendar().weekday != 0.0:
		sim.advance(TestUtil.day())
	TestUtil.advance_to(sim, 23.0)
	for item in Goods.trade_goods(sim.data):
		if J.truthy(sim.data.items[item].trade.get("animal")):
			continue
		farm.inventory[item] = 500.0
		if item == "pumpkin":
			var pumpkins: Array = []
			pumpkins.resize(500)
			pumpkins.fill(5.0)
			farm["pumpkins"] = pumpkins
		if item == "milk":
			farm.inventory["milk"] = 0.0
			Livestock.add_milk(sim.state, farm, 500.0)
		var cash: float = farm.cash
		var r := sim.dispatch({"type": "skupSell", "farmId": P, "item": item, "qty": 500.0})
		check(r.ok, "%s: %s" % [item, r.get("error")])
		check(farm.cash > cash, "%s: gotówka" % item)
		check_eq(floorf(J.nz(farm.inventory.get(item), 0.0)), 0.0, "%s: magazyn" % item)


func test_skup_buys_every_animal() -> void:
	var sim := TestUtil.new_sim()
	var farm := TestUtil.player(sim)
	farm.development.owned.append("rooster")
	var coop: Dictionary = farm.coops[0]
	SimState.create_animal(sim.state, sim.data, farm, coop.id, {"stage": "chick", "origin": "born"})
	SimState.create_animal(sim.state, sim.data, farm, coop.id, {"sex": "rooster", "origin": "shop"})
	_hutch_with(sim, farm, 2)
	for pair in [["pig", "piglet"], ["pig", "fattener"], ["cow", "cow"], ["cow", "calf"]]:
		var species: String = pair[0]
		var role: String = pair[1]
		var a: Dictionary = Livestock.create_beast(sim.state, sim.data, farm, "testShed", {"species": species, "role": role, "breed": "holstein" if species == "cow" else "whitePig"})
		a["nurseDays"] = 0.0
		if species == "pig":
			a["weight"] = 110.0 if role == "fattener" else 25.0
	for item in ["hen", "chick", "rooster", "rabbit", "piglet", "pig", "cow", "calf"]:
		var have := Trade.stock_of(sim.data, farm, item)
		check(have > 0.0, "%s: na stanie" % item)
		var price := Trade.skup_price(sim.state, sim.data, farm, item)
		check(price > 0.0, "%s: cena" % item)
		var cash: float = farm.cash
		var r := sim.dispatch({"type": "skupSell", "farmId": P, "item": item, "qty": 1.0})
		check(r.ok, "%s: %s" % [item, r.get("error")])
		check_near(farm.cash, cash + price, 0.005, "%s: zapłata" % item)
		check_eq(Trade.stock_of(sim.data, farm, item), have - 1.0, "%s: stan po sprzedaży" % item)


func test_skup_rabbits_kits_first() -> void:
	var sim := TestUtil.new_sim()
	var farm := TestUtil.player(sim)
	var h := _hutch_with(sim, farm, 0)
	for role in ["doe", "buck", "kit", "kit"]:
		var a: Dictionary = Rabbits.create_rabbit(sim.state, sim.data, farm, h.id, {"breed": "rabbitGrey", "role": role, "origin": "born"})
		a["ageDays"] = 30.0
	check(sim.dispatch({"type": "skupSell", "farmId": P, "item": "rabbit", "qty": 2.0}).ok, "sprzedaż królików")
	var roles: Array = Rabbits.rabbits_in(farm, h.id).map(func(a): return a.role)
	roles.sort()
	check_eq(roles, ["buck", "doe"], "para rozrodcza zostaje")


# ---- targ: każdy towar jak jajka ----

func test_stall_potatoes_and_rabbits() -> void:
	var sim := TestUtil.new_sim()
	var farm := TestUtil.player(sim)
	TestUtil.set_level(farm, 5.0)
	var h := _hutch_with(sim, farm, 3)
	_open_market(sim)
	farm.inventory["potato"] = 400.0 # po otwarciu targu (nadwyżkę ponad magazyn gra sprzedaje o północy)
	var pp := Market.market_price(sim.state, sim.data, "potato")
	check(sim.dispatch({"type": "marketList", "farmId": P, "item": "potato", "qty": 400.0, "price": J.round(pp * 0.95 * 100.0) / 100.0}).ok, "ziemniaki na stragan")
	check(sim.dispatch({"type": "marketList", "farmId": P, "item": "rabbit", "qty": 3.0}).ok, "króliki na stragan")
	check_eq(Goods.stall_qty(farm, "rabbit"), 3.0, "króliki na straganie")
	check_eq(Trade.stock_of(sim.data, farm, "rabbit"), 0.0, "króliki w zapasie")
	check_eq(sim.dispatch({"type": "marketList", "farmId": P, "item": "rabbit", "qty": 1.0}).get("error"), "notEnoughItems", "drugi raz")
	check_eq(farm.inventory.potato, 0.0, "ziemniaki w magazynie")
	var sold: Array = []
	sim.on("sold", func(e, _s) -> void:
		if e.get("farmId") == P:
			sold.append(e)
	)
	var cash: float = farm.cash
	TestUtil.advance_to(sim, 13.5)
	check(not Market.is_market_open(sim.state), "targ zamknięty")
	check(sold.any(func(e): return e.item == "potato"), "sprzedane ziemniaki")
	check(sold.any(func(e): return e.item == "rabbit"), "sprzedane króliki")
	check(farm.cash > cash, "gotówka")
	check_eq(float(Rabbits.rabbits_in(farm, h.id).size()), 3.0 - _sum_qty(sold, "rabbit"), "króliki po targu")
	# stragan pusty, reszta wróciła do magazynu
	check_eq(Goods.stall_qty(farm, "potato") + Goods.stall_qty(farm, "rabbit"), 0.0, "pusty stragan")
	check_eq(farm.inventory.potato, 400.0 - _sum_qty(sold, "potato"), "ziemniaki wróciły")
	# historia ceny – dla każdego towaru z targu
	sim.advance(TestUtil.day())
	for item in Goods.market_goods(sim.data):
		check(sim.state.market.items[item].history.size() > 0, "%s: historia" % item)


func test_overprice_scares_buyers() -> void:
	var sim := TestUtil.new_sim()
	var farm := TestUtil.player(sim)
	TestUtil.set_level(farm, 5.0)
	farm.inventory["carrot"] = 30.0
	_open_market(sim)
	var p0 := Market.market_price(sim.state, sim.data, "carrot")
	check(sim.dispatch({"type": "marketList", "farmId": P, "item": "carrot", "qty": 30.0, "price": J.round(p0 * 2.0 * 100.0) / 100.0}).ok, "wystawienie")
	sim.advance(120)
	check_eq(Goods.stall_qty(farm, "carrot"), 30.0, "za drogo – nic nie schodzi")
	check(sim.dispatch({"type": "marketSetPrice", "farmId": P, "item": "carrot", "price": null}).ok, "cena rynkowa")
	sim.advance(120)
	check(Goods.stall_qty(farm, "carrot") < 30.0, "cena rynkowa sprzedaje")
	# zabierz ze straganu jeden towar – reszta zostaje
	farm.inventory["apple"] = 10.0
	sim.dispatch({"type": "marketList", "farmId": P, "item": "apple", "qty": 10.0})
	var left := Goods.stall_qty(farm, "carrot")
	check(sim.dispatch({"type": "marketWithdraw", "farmId": P, "item": "apple"}).ok, "zabierz jabłka")
	check_eq(farm.inventory.apple, 10.0, "jabłka wróciły")
	check_eq(Goods.stall_qty(farm, "carrot"), left, "marchew została")


func test_auto_sell_to_skup_with_broker() -> void:
	var sim := TestUtil.new_sim()
	var farm := TestUtil.player(sim)
	farm.inventory["potato"] = 300.0
	check(sim.dispatch({"type": "setAutoSell", "farmId": P, "item": "potato", "keep": 50.0, "to": "skup"}).ok, "setAutoSell")
	var sold: Array = []
	sim.on("sold", func(e, _s) -> void:
		if e.get("farmId") == P:
			sold.append(e)
	)
	TestUtil.advance_to(sim, sim.data.balance.trade.autoSellHour + 0.1)
	check_eq(farm.inventory.potato, 50.0, "zostaw 50")
	if check(sold.size() > 0, "brak sprzedaży"):
		check_eq(sold[0].get("auto"), true, "auto")
		check_eq(sold[0].qty, 250.0, "ilość")
		check_near(sold[0].fee, sold[0].total * sim.data.balance.trade.brokerFee, 0.05, "prowizja")
	check(sim.dispatch({"type": "setAutoSell", "farmId": P, "item": "potato", "to": null}).ok, "wyłączenie")
	check(not farm.autoSell.has("potato"), "autoSell.potato usunięte")


func test_auto_sell_to_market() -> void:
	var sim := TestUtil.new_sim()
	var farm := TestUtil.player(sim)
	TestUtil.set_level(farm, 5.0)
	farm.inventory["egg"] = 0.0
	farm.inventory["honeyMulti"] = 20.0
	sim.dispatch({"type": "setAutoSell", "farmId": P, "item": "honeyMulti", "keep": 5.0, "to": "market"})
	_open_market(sim)
	sim.advance(30)
	check(Goods.stall_qty(farm, "honeyMulti") > 0.0, "miód na straganie")
	check(Goods.stall_qty(farm, "honeyMulti") + farm.inventory.honeyMulti <= 20.0, "nic nie przybyło")


## JS: 40 dni; tutaj 18 – przy tym ziarnie pierwsza sałata bota trafia na targ 17. dnia.
func test_bots_list_more_than_eggs() -> void:
	var sim := Simulation.new_game({"seed": 4.0, "start": "ogrodek", "code": "TARG01", "rivals": "classic"}, SimData.game_data())
	var items := {}
	sim.on("stallListed", func(e, _s) -> void:
		if e.farmId != P:
			items[e.item] = true
	)
	sim.advance(TestUtil.day() * 18)
	check(items.keys().filter(func(i): return i != "egg").size() > 0, "boty wystawiają tylko: %s" % [items.keys()])
