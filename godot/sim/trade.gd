class_name Trade
extends RefCounted
## Handel (etap 5.1): jeden sposób sprzedaży dla wszystkich towarów – odpowiednik src/sim/trade.js.
##
## - SKUP w miasteczku kupuje KAŻDY towar i każde zwierzę – zawsze (bez godzin otwarcia) i bez limitu,
##   ale taniej: items.json → trade.skup × cena targowa (albo skupPrice / skupRef dla towarów spoza targu).
##   To „siatka bezpieczeństwa”: nie ma towaru, którego nie da się sprzedać.
## - TARG: każdy towar z trade.market ma swój stragan (ilość i własna cena gracza) – kupujący jak przy jajkach
##   (market.gd → market_tick). Zwierzęta na straganie to lista id; zostają w budynku, dopóki ktoś ich nie kupi.
## - AUTOMATYCZNA SPRZEDAŻ NADWYŻEK (`farm.autoSell[item] = { keep, to: 'skup' | 'market' }`): codziennie
##   o trade.autoSellHour nadwyżka ponad „keep” idzie do skupu, a w dzień targowy – na stragan po cenie rynkowej.
##   Robi to pomocnik (za darmo), a gdy go nie ma – pośrednik za prowizję (trade.brokerFee, brokerMarketFee).


static func _fail(error: String) -> Dictionary:
	return {"ok": false, "error": error}


## Number.isInteger(n) && n > 0
static func _is_positive_int(n) -> bool:
	return J.is_number(n) and is_finite(float(n)) and float(n) == floorf(float(n)) and float(n) > 0.0


## n > 0 (wartość spoza liczb – fałsz)
static func _gt0(n) -> bool:
	return J.is_number(n) and float(n) > 0.0


static func _r2(v: float) -> float:
	return J.round(v * 100.0) / 100.0


# ---------- zwierzęta jako towar ----------
const HEN_GOODS := ["chick", "hen", "rooster"]


static func _held_ids(farm, item) -> Dictionary:
	var out := {}
	var s: Variant = farm.get("stall")
	var animals: Variant = s.get("animals") if s != null else null
	var list: Variant = animals.get(item) if animals != null else null
	if list != null:
		for id in list:
			out[J.str(id)] = true
	return out


static func _free(a, listed: Dictionary) -> bool:
	return not listed.has(J.str(a.id)) and not J.truthy(a.get("trip")) and not J.truthy(a.get("escaped"))


static func _by_age(x, y) -> float:
	return J.nz(y.get("ageDays"), 0.0) - J.nz(x.get("ageDays"), 0.0)


static func _rabbit_rank(a) -> float:
	if a.role == "kit":
		return 0.0
	if a.role == "buck" and not J.truthy(a.get("keepBuck")):
		return 1.0
	if a.role == "doe":
		return 2.0
	return 3.0


## Zwierzęta, które można sprzedać jako dany towar – w kolejności sprzedaży
## (najpierw te, których najmniej szkoda: podrośnięte młode, nadmiarowe samce, najstarsze sztuki).
static func animals_for_sale(data: Dictionary, farm, item) -> Array:
	var kind: Variant = Goods.animal_good(data, item)
	if not J.truthy(kind):
		return []
	var listed := _held_ids(farm, item)
	if J.includes(HEN_GOODS, kind):
		var hens: Array = []
		for a in farm.animals:
			if not (_free(a, listed) and not J.truthy(a.get("brood")) and not J.eq(a.get("activity"), "roof")):
				continue
			var ok: bool
			if kind == "chick":
				ok = J.eq(a.get("stage"), "chick")
			else:
				ok = J.eq(a.get("stage"), "adult") and J.eq(a.get("sex"), "hen" if kind == "hen" else "rooster")
			if ok:
				hens.append(a)
		return J.sort(hens, _by_age)
	var herd: Array = []
	for a in J.nz(farm.get("livestock"), []):
		if _free(a, listed):
			herd.append(a)
	if kind == "rabbit":
		var R: Dictionary = data.rabbits.shop
		var list: Array = []
		for a in herd:
			if J.eq(a.get("species"), "rabbit") and (not J.eq(a.get("role"), "kit") or a.ageDays >= R.kitSellAgeDays):
				list.append(a)
		# młode → nadmiarowe samce (pierwszy samiec w każdej klatce zostaje na koniec) → samice → ostatni samce
		var first_buck := {}
		for a in list:
			var bkey := J.str(a.get("buildingId"))
			if a.role == "buck" and not first_buck.has(bkey):
				first_buck[bkey] = true
				a.keepBuck = true
		var out: Array = J.sort(list, func(x, y):
			var r := _rabbit_rank(x) - _rabbit_rank(y)
			return r if r != 0.0 and not is_nan(r) else _by_age(x, y))
		for a in out:
			a.erase("keepBuck")
		return out
	if kind == "piglet":
		var pl: Array = []
		for a in herd:
			var nd: Variant = a.get("nurseDays")
			if J.eq(a.get("species"), "pig") and J.eq(a.get("role"), "piglet") and not (nd != null and nd > 0.0):
				pl.append(a)
		return J.sort(pl, _by_age)
	# tuczniki (najcięższe najpierw); maciory i knury sprzedaje się pojedynczo z okna chlewika (też do skupu)
	if kind == "pig":
		var pg: Array = []
		for a in herd:
			if J.eq(a.get("species"), "pig") and J.eq(a.get("role"), "fattener"):
				pg.append(a)
		return J.sort(pg, func(x, y): return J.nz(y.get("weight"), 0.0) - J.nz(x.get("weight"), 0.0))
	if kind == "calf":
		var cl: Array = []
		for a in herd:
			if J.eq(a.get("species"), "cow") and J.eq(a.get("role"), "calf"):
				cl.append(a)
		return J.sort(cl, _by_age)
	if kind == "cow":
		var cw: Array = []
		for a in herd:
			if J.eq(a.get("species"), "cow") and not J.eq(a.get("role"), "calf"):
				cw.append(a)
		return J.sort(cw, _by_age)
	return []


static func _find_any_animal(farm, id) -> Variant:
	for a in farm.animals:
		if J.eq(a.id, id):
			return a
	for a in J.nz(farm.get("livestock"), []):
		if J.eq(a.id, id):
			return a
	return null


## Zwierzę sprzedane (skup albo targ): zdejmujemy je z gospodarstwa właściwą drogą (statystyki, Księga).
static func _remove_sold(state: Dictionary, data: Dictionary, farm, a, price: float) -> void:
	if J.includes(farm.animals, a):
		SimState.remove_animal(state, data, farm, a, "sold", price)
	elif J.eq(a.get("species"), "rabbit"):
		Rabbits.remove_rabbit(state, data, farm, a, "sold", price)
	else:
		Livestock.remove_beast(state, data, farm, a, "sold", price)
	farm.stats.animalsSold = J.nz(farm.stats.get("animalsSold"), 0.0) + 1.0
	if J.eq(a.get("species"), "rabbit"):
		farm.stats.rabbitsSold = J.nz(farm.stats.get("rabbitsSold"), 0.0) + 1.0
	if J.eq(a.get("species"), "pig") and J.eq(a.get("role"), "fattener"):
		farm.stats.pigsSold = J.nz(farm.stats.get("pigsSold"), 0.0) + 1.0


## Kategoria przychodu w statystykach (stats.json → income).
static func trade_income_category(data: Dictionary, item) -> Variant:
	var kind: Variant = Goods.animal_good(data, item)
	if J.eq(kind, "rabbit"):
		return "rabbits"
	if J.eq(kind, "pig") or J.eq(kind, "piglet") or J.eq(kind, "cow") or J.eq(kind, "calf"):
		return "livestock"
	if J.truthy(kind):
		return "animals"
	if J.eq(item, "egg") or J.eq(item, "eggPremium") or J.eq(item, "eggGolden"):
		return "eggs"
	if J.eq(item, "milk"):
		return "milk"
	return FarmCommands.income_category(data, item)


# ---------- ile mam ----------
## Ile sztuk towaru gospodarstwo może teraz sprzedać (magazyn albo zwierzęta, bez tego, co już leży na straganie).
static func stock_of(data: Dictionary, farm, item) -> float:
	if J.truthy(Goods.animal_good(data, item)):
		return float(animals_for_sale(data, farm, item).size())
	if J.eq(item, "milk"):
		return floorf(J.nz(farm.inventory.get("milk"), 0.0) * 10.0) / 10.0
	return floorf(J.nz(farm.inventory.get(item), 0.0))


# ---------- ceny ----------
## Cena w skupie za 1 sztukę.
static func skup_price(state: Dictionary, data: Dictionary, farm, item, animal = null) -> float:
	var def: Variant = Goods.trade_def(data, item)
	if not J.truthy(def):
		return 0.0
	var ref: Variant = def.get("skupRef")
	# zwierzęta z indywidualną wyceną (skup żywca: waga, rasa) – za pierwszą sztukę w kolejce albo `animal`
	if J.eq(ref, "beast") or J.eq(ref, "rabbit"):
		var a: Variant = animal if animal != null else J.at(animals_for_sale(data, farm, item), 0)
		if not J.truthy(a):
			return 0.0
		var base: float = Rabbits.rabbit_sale_price(state, data, farm, a, "town") if J.eq(ref, "rabbit") else Livestock.beast_sale_price(state, data, a)
		return _r2(base * data.balance.trade.beastSkup)
	if J.eq(ref, "grain"):
		return Town.grain_price(state, data, item)
	if J.eq(ref, "milk"):
		return _r2(def.skup * Town.dairy_price(state, data))
	if J.truthy(def.get("market")):
		return _r2(def.skup * Market.market_price(state, data, item))
	return J.nz(def.get("skupPrice"), 0.0)


## Cena odniesienia (targ, a dla towarów spoza targu – skup).
static func reference_price(state: Dictionary, data: Dictionary, farm, item) -> float:
	return Market.market_price(state, data, item) if J.truthy(Goods.market_def(data, item)) else skup_price(state, data, farm, item)


# ---------- skup ----------
## Sprzedaż do skupu – zawsze możliwa, bez limitu. Zwraca { ok, qty, total, events }.
static func sell_to_skup(state: Dictionary, data: Dictionary, farm, item, qty, opts: Dictionary = {}) -> Dictionary:
	var fee: float = opts.get("fee", 0.0)
	var auto: bool = opts.get("auto", false)
	if not J.truthy(Goods.trade_def(data, item)):
		return _fail("cannotSell")
	if not _gt0(qty):
		return _fail("badQty")
	var total := 0.0
	var n := 0.0
	if J.truthy(Goods.animal_good(data, item)):
		if not _is_positive_int(qty):
			return _fail("badQty")
		var list: Array = animals_for_sale(data, farm, item).slice(0, int(qty))
		if list.is_empty():
			return _fail("notEnoughItems")
		for a in list:
			var price := skup_price(state, data, farm, item, a)
			_remove_sold(state, data, farm, a, price)
			total += price
			n += 1.0
	elif J.eq(item, "milk"):
		if J.nz(farm.inventory.get("milk"), 0.0) + 1e-9 < qty:
			return _fail("notEnoughItems")
		var taken: Dictionary = Livestock.take_milk(farm, qty)
		total = taken.value * skup_price(state, data, farm, item)
		n = taken.liters
	else:
		if not _is_positive_int(qty):
			return _fail("badQty")
		if J.nz(farm.inventory.get(item), 0.0) < qty:
			return _fail("notEnoughItems")
		if J.eq(Goods.trade_def(data, item).get("skupRef"), "grain"):
			total = Town.sell_grain(state, data, farm, item, qty)
		else:
			total = qty * skup_price(state, data, farm, item)
		n = Storage.take_item(farm, item, qty)
		FarmCommands.note_sold(data, farm, item, n)
	total = Economy.round_money(total)
	var cut := Economy.round_money(total * fee)
	Economy.earn(farm, total, trade_income_category(data, item))
	if cut > 0.0:
		Economy.spend(farm, cut, "helper")
	Stats.record_stat(state, data, farm, "eggRevenue" if J.eq(item, "egg") else "cropRevenue", total)
	var it: Variant = data.items.get(item)
	var label: Variant = it.get("name") if it != null else null
	Stats.record_best(state, data, farm, "biggestSale", total, label if label != null else item)
	var events: Array = [{"type": "sold", "farmId": farm.id, "place": "skup", "item": item, "qty": n, "total": total, "fee": cut, "auto": auto}]
	Progression.mark_first(data, farm, "sellSkup", events)
	return {"ok": true, "events": events, "qty": n, "total": total}


# ---------- targ: stragan ----------
static func _set_price(state: Dictionary, data: Dictionary, farm, item, price) -> Dictionary:
	if price == null:
		farm.stall.prices.erase(item)
		return {"ok": true}
	var P := Market.market_price(state, data, item)
	if not J.is_number(price) or not (float(price) > 0.0) or float(price) > maxf(20.0, P * data.balance.trade.maxPriceFactor):
		return _fail("badPrice")
	farm.stall.prices[item] = Economy.round_money(price)
	if J.eq(item, "egg") and price < P * data.balance.market.dumpThreshold:
		farm.reputation = maxf(0.0, farm.reputation - 1.0)
	return {"ok": true}


## Wystawia towar (albo zwierzęta) na stragan.
static func list_on_stall(state: Dictionary, data: Dictionary, farm, item, qty) -> Dictionary:
	if not J.truthy(Goods.market_def(data, item)):
		return _fail("cannotSell")
	if not _is_positive_int(qty):
		return _fail("badQty")
	var s: Dictionary = farm.stall
	if J.truthy(Goods.animal_good(data, item)):
		var list: Array = animals_for_sale(data, farm, item).slice(0, int(qty))
		if list.size() < qty:
			return _fail("notEnoughItems")
		if s.animals.get(item) == null:
			s.animals[item] = []
		for a in list:
			s.animals[item].append(a.id)
	else:
		if J.nz(farm.inventory.get(item), 0.0) < qty:
			return _fail("notEnoughItems")
		if J.eq(item, "pumpkin"):
			if s.get("pumpkinWeights") == null:
				s.pumpkinWeights = []
			s.pumpkinWeights.append_array(_take_pumpkins_for_stall(farm, qty))
		else:
			Storage.take_item(farm, item, qty)
		s.goods[item] = J.nz(s.goods.get(item), 0.0) + qty
	return {"ok": true}


static func _take_pumpkins_for_stall(farm, qty) -> Array:
	var list: Array = J.nz(farm.get("pumpkins"), [])
	var taken := J.splice(list, int(maxf(0.0, list.size() - qty)), int(qty))
	farm.inventory.pumpkin = float(list.size())
	return taken


## Rozliczenie partii sprzedanej na targu (wołane z market.gd → market_tick przez rules.gd).
## rec: { qty, total, ask, animalIds } – zwierzęta zdejmujemy dopiero teraz.
static func settle_market_sale(state: Dictionary, data: Dictionary, farm, item, rec, events) -> Variant:
	var total := Economy.round_money(Params.param(data, farm, "marketPrice", rec.total))
	var qty: float = rec.qty
	if rec.animalIds.size() > 0:
		var unit: float = rec.total / rec.qty
		for id in rec.animalIds:
			var a: Variant = _find_any_animal(farm, id)
			if a != null:
				_remove_sold(state, data, farm, a, unit)
			else:
				# zwierzę zniknęło z gospodarstwa w trakcie targu (padło, uciekło) – kupujący nie płaci
				total = Economy.round_money(total - Params.param(data, farm, "marketPrice", unit))
				qty -= 1.0
		if qty <= 0.0:
			return null
	if J.eq(item, "pumpkin"):
		var pw: Variant = farm.stall.get("pumpkinWeights")
		if pw != null:
			J.splice(pw, 0, int(qty))
	Economy.earn(farm, total, trade_income_category(data, item))
	if J.eq(farm.get("ownerType"), "player") and J.truthy(state.get("playerStats")):
		state.playerStats.today.marketRevenue += total
	if J.eq(item, "egg"):
		farm.stats.eggsSoldMarket += qty
		farm.stats.weekMarketSold += qty
		Stats.record_stat(state, data, farm, "soldMarket", qty)
		Stats.record_stat(state, data, farm, "eggRevenue", total)
		var P := Market.market_price(state, data, "egg")
		var r: Dictionary = data.balance.reputation
		var rep := 0.0
		if rec.ask >= P * data.balance.market.fairThreshold:
			rep += r.fairSalePerEgg * qty
		if rec.ask < P * data.balance.market.dumpThreshold:
			rep += r.dumpPerEgg * qty
		var sick := false
		for c in farm.coops:
			if J.truthy(Animals.is_coop_sick(c, state.time.minute)):
				sick = true
				break
		if sick:
			rep += r.sickSalePerEgg * qty
		farm.reputation = maxf(0.0, minf(100.0, farm.reputation + rep))
		Progression.add_xp(data, farm, "eggSoldMarket", qty, events)
		Progression.mark_first(data, farm, "sellMarket", events)
	else:
		FarmCommands.note_sold(data, farm, item, qty)
		Stats.record_stat(state, data, farm, "cropRevenue", total)
		Progression.add_xp(data, farm, "eggSoldMarket", maxf(1.0, J.round(total / 2.0)), events)
	var it: Variant = data.items.get(item)
	var name: Variant = it.get("name") if it != null else null
	Stats.record_best(state, data, farm, "biggestSale", total, J.str(name if name != null else item) + " na targu")
	events.append({"type": "sold", "farmId": farm.id, "place": "market", "item": item, "qty": qty, "total": total})
	return null


# ---------- polecenia ----------
## tradeHandlers z JS.
static func handlers() -> Dictionary:
	return {
		"skupSell": cmd_skup_sell,
		"marketList": cmd_market_list,
		"marketSetPrice": cmd_market_set_price,
		"marketWithdraw": cmd_market_withdraw,
		"setAutoSell": cmd_set_auto_sell,
	}


## Skup w miasteczku: dowolny towar albo zwierzę, zawsze, bez limitu.
static func cmd_skup_sell(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	return sell_to_skup(state, data, farm, cmd.get("item"), cmd.get("qty"))


## Wystawienie na stragan (domyślnie jajka – zgodnie z etapem 2). price: liczba, null = rynkowa, brak = bez zmian.
static func cmd_market_list(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var item: Variant = cmd.get("item", "egg")
	var qty: Variant = cmd.get("qty")
	if not J.truthy(Progression.is_unlocked(data, farm, "market")):
		return _fail("locked")
	if not Market.is_market_open(state):
		return _fail("marketClosed")
	if not J.truthy(Goods.market_def(data, item)):
		return _fail("cannotSell")
	if cmd.has("price"):
		var r := _set_price(state, data, farm, item, cmd.price)
		if not r.ok:
			return r
	var r2 := list_on_stall(state, data, farm, item, qty)
	if not r2.ok:
		return r2
	return {"ok": true, "events": [{"type": "stallListed", "farmId": farm.id, "item": item, "qty": qty, "price": farm.stall.prices.get(item)}]}


static func cmd_market_set_price(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var item: Variant = cmd.get("item", "egg")
	if not J.truthy(Progression.is_unlocked(data, farm, "market")):
		return _fail("locked")
	if not J.truthy(Goods.market_def(data, item)):
		return _fail("cannotSell")
	# JS: brak `price` (undefined) to nie to samo co null – undefined nie jest liczbą → badPrice
	if not cmd.has("price"):
		return _fail("badPrice")
	var r := _set_price(state, data, farm, item, cmd.price)
	if not r.ok:
		return r
	return {"ok": true, "events": [{"type": "stallPrice", "farmId": farm.id, "item": item, "price": farm.stall.prices.get(item)}]}


## Zabierz ze straganu: jeden towar (item) albo wszystko.
static func cmd_market_withdraw(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var item: Variant = cmd.get("item")
	var empty: bool
	if J.truthy(item):
		empty = Goods.stall_qty(farm, item) <= 0.0
	else:
		empty = farm.stall.goods.is_empty() and farm.stall.animals.is_empty()
	if empty:
		return _fail("stallEmpty")
	var events: Array = []
	Market.return_stall(farm, events, item)
	return {"ok": true, "events": events}


## Automatyczna sprzedaż nadwyżek: { item, keep, to: 'skup' | 'market' }; to: null – wyłącz.
## Pomocnik robi to za darmo, inaczej pośrednik (prowizja – balance.trade).
static func cmd_set_auto_sell(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var item: Variant = cmd.get("item")
	var keep: Variant = cmd.get("keep", 0.0)
	if keep == null:
		keep = 0.0 # JS: Number(null) = 0
	var to: Variant = cmd.get("to", "skup")
	if not J.truthy(Goods.trade_def(data, item)):
		return _fail("cannotSell")
	if farm.get("autoSell") == null:
		farm.autoSell = {}
	if to == null:
		farm.autoSell.erase(item)
		return {"ok": true, "events": [{"type": "autoSellSet", "farmId": farm.id, "item": item, "to": null}]}
	if not J.includes(["skup", "market"], to) or (J.eq(to, "market") and not J.truthy(Goods.market_def(data, item))):
		return _fail("cannotSell")
	if not J.is_number(keep) or not (float(keep) >= 0.0) or float(keep) > 100000.0:
		return _fail("badQty")
	farm.autoSell[item] = {"keep": floorf(keep), "to": to}
	return {"ok": true, "events": [{"type": "autoSellSet", "farmId": farm.id, "item": item, "keep": floorf(keep), "to": to}]}


# ---------- automatyczna sprzedaż ----------
## Czy sprzedaż robi pomocnik (bez prowizji), czy pośrednik.
static func auto_sell_by_helper(farm) -> bool:
	return J.nz(farm.get("helpers"), []).size() > 0


## Raz na godzinę: o trade.autoSellHour – nadwyżki do skupu; na otwarciu targu – nadwyżki „na targ” na stragan.
## Gdy targ jest dziś zamknięty, towar „na targ” czeka (nie idzie do skupu).
static func auto_sell_tick(state: Dictionary, data: Dictionary, events, mod) -> Variant:
	var T: Dictionary = data.balance.trade
	var skup_time: bool = mod == T.autoSellHour * 60.0
	var market_time: bool = Market.is_market_open(state) and mod == state.market.session.openMinute + 15.0
	if not skup_time and not market_time:
		return null
	for farm in state.farms:
		if J.truthy(farm.get("bankrupt")) or not J.truthy(farm.get("autoSell")):
			continue
		var by_helper := auto_sell_by_helper(farm)
		var listed_something := false
		for e in J.entries(farm.autoSell):
			var item: String = e[0]
			var rule: Dictionary = e[1]
			var surplus := floorf(stock_of(data, farm, item) - rule.keep)
			if surplus <= 0.0:
				continue
			if J.eq(rule.get("to"), "skup") and skup_time:
				var r := sell_to_skup(state, data, farm, item, surplus, {"fee": 0.0 if by_helper else T.brokerFee, "auto": true})
				if r.ok:
					events.append_array(r.events)
			elif J.eq(rule.get("to"), "market") and market_time and J.truthy(Progression.is_unlocked(data, farm, "market")):
				var r := list_on_stall(state, data, farm, item, surplus)
				if r.ok:
					listed_something = true
					events.append({"type": "stallListed", "farmId": farm.id, "item": item, "qty": surplus, "price": farm.stall.prices.get(item), "auto": true})
		if listed_something and not by_helper and T.brokerMarketFee > 0.0:
			Economy.spend(farm, T.brokerMarketFee, "helper")
	return null


## Wiersze handlu dla interfejsu (jeden komponent dla targu i skupu).
static func trade_rows(state: Dictionary, data: Dictionary, farm) -> Array:
	var rows: Array = []
	for item in J.keys(data.items):
		var def: Variant = Goods.trade_def(data, item)
		if not J.truthy(def):
			continue
		var on_market := J.truthy(def.get("market"))
		var m: Variant = state.market.items.get(item) if on_market else null
		var auto: Variant = null
		if farm.get("autoSell") != null:
			auto = farm.autoSell.get(item)
		rows.append({
			"item": item,
			"cat": def.get("cat"),
			"animal": Goods.animal_good(data, item),
			"have": stock_of(data, farm, item),
			"onStall": Goods.stall_qty(farm, item),
			"market": Market.market_price(state, data, item) if on_market else null,
			"ask": Market.stall_ask(state, data, farm, item) if on_market else null,
			"ownPrice": farm.stall.prices.get(item),
			"skup": skup_price(state, data, farm, item),
			"history": m.history if m != null else [],
			"demandLeft": maxf(0.0, ceilf(m.demandToday - m.soldToday)) if m != null and Market.is_market_open(state) else null,
			"auto": auto,
		})
	return rows
