class_name Market
extends RefCounted
## Rynek: sklep „U Krysi” (stała, niska cena, dzienny limit skupu) i targ (żywa cena) – odpowiednik src/sim/market.js.
##
## Etap 5.1: KAŻDY towar z targu działa jak jajka – ten sam model ceny, własny stragan i własna cena gracza.
## Parametry towaru: items.json → trade.market (marketDef), ogólne: balance.json → market.
## Model ceny na targu:
##   cena = basePrice × mnożnik pory roku/święta × factor × (1 + szum)
##   - każda sztuka sprzedana ponad dzisiejszy popyt obniża factor o dropPerUnit (min. minFactor),
##   - po zamknięciu targu factor przesuwa się w stronę średniej ceny transakcji (zbijanie ceny ją obniża),
##   - każdego dnia factor wraca w stronę 1 o recoveryPerDay różnicy.
## Kupujący wybierają stragan z najniższą ceną (z premią za reputację – „jajka pierwszej jakości”).


static func _round2(v: float) -> float:
	return J.round(v * 100.0) / 100.0


static func create_market_state(data: Dictionary) -> Dictionary:
	var items := {}
	for id in Goods.market_goods(data):
		items[id] = fresh_market_item(data, id)
	return {
		"shop": {"eggsBoughtToday": 0.0, "byFarm": {}},
		"items": items,
		"session": {"open": false, "day": 0.0, "openMinute": 0.0, "closeMinute": 0.0, "festival": false},
	}


## Stan ceny jednego towaru na targu (nowy towar w starym zapisie też dostaje taki).
static func fresh_market_item(data: Dictionary, id) -> Dictionary:
	return {"factor": 1.0, "noise": 0.0, "soldToday": 0.0, "demandToday": 0.0, "demandAcc": 0.0, "revenueToday": 0.0, "history": [], "lastPrice": Goods.market_def(data, id).basePrice}


## Mnożnik pory roku i świąt dla danego dnia.
static func seasonal_price_factor(data: Dictionary, minute, item = "egg") -> float:
	var cal := GameTime.calendar_of(minute, data)
	# etap 5: towar może mieć własne mnożniki pór roku (truskawki, miód) – items.json → trade.market.seasonFactors
	var own: Variant = null
	var def: Variant = Goods.market_def(data, item)
	if def != null and def.get("seasonFactors") != null:
		own = def.seasonFactors.get(cal.season.id)
	var holiday: Variant = cal.holiday
	var hf: Variant = holiday.get("eggPriceFactor") if holiday != null else null
	return (own if own != null else cal.season.eggPriceFactor) * (hf if hf != null else 1.0)


static func seasonal_demand_factor(data: Dictionary, minute) -> float:
	var cal := GameTime.calendar_of(minute, data)
	var holiday: Variant = cal.holiday
	var hf: Variant = holiday.get("demandFactor") if holiday != null else null
	return cal.season.demandFactor * (hf if hf != null else 1.0)


## Aktualna cena rynkowa (bez umiejętności gospodarstwa).
static func market_price(state: Dictionary, data: Dictionary, item, minute = null) -> float:
	if minute == null:
		minute = state.time.minute
	var def: Variant = Goods.market_def(data, item)
	var m: Dictionary = state.market.items[item]
	return _round2(def.basePrice * seasonal_price_factor(data, minute, item) * m.factor * (1.0 + m.noise))


## Czy danego dnia jest targ (środa, sobota albo festyn).
static func is_market_day(state: Dictionary, data: Dictionary, day = null) -> bool:
	if day == null:
		day = GameTime.day_of(state.time.minute, data)
	var cal := GameTime.calendar_of((day - 1.0) * data.balance.time.minutesPerDay, data)
	return J.includes(data.balance.market.openWeekdays, cal.weekday) or J.eq(_festival_day(state), day)


static func _festival_day(state: Dictionary) -> Variant:
	var ev: Variant = state.get("events")
	var fd: Variant = ev.get("festivalDay") if ev != null else null
	return fd if fd != null else 0.0


## Godziny targu danego dnia: { open, close } albo null.
static func market_hours(state: Dictionary, data: Dictionary, day = null) -> Variant:
	if day == null:
		day = GameTime.day_of(state.time.minute, data)
	if J.eq(_festival_day(state), day):
		var p: Dictionary = data.events.defs.festival.params
		return {"open": p.openHour, "close": p.closeHour, "festival": true}
	if not is_market_day(state, data, day):
		return null
	return {"open": data.balance.market.openHour, "close": data.balance.market.closeHour, "festival": false}


static func is_market_open(state: Dictionary) -> bool:
	return state.market.session.open


## Najbliższy dzień targowy (od dziś włącznie, jeśli targ jeszcze się nie skończył).
static func next_market_day(state: Dictionary, data: Dictionary) -> Variant:
	var today := GameTime.day_of(state.time.minute, data)
	var hour := GameTime.minute_of_day(state.time.minute, data) / 60.0
	var d := today
	while d < today + 8.0:
		var h: Variant = market_hours(state, data, d)
		if h != null and (d > today or hour < h.close):
			return d
		d += 1.0
	return null


## Prognoza ceny na najbliższy targ (umiejętność „Czytanie rynku”).
static func forecast_price(state: Dictionary, data: Dictionary, item) -> Variant:
	var day: Variant = next_market_day(state, data)
	if not J.truthy(day):
		return null
	var def: Variant = Goods.market_def(data, item)
	var today := GameTime.day_of(state.time.minute, data)
	var f: float = state.market.items[item].factor
	var d := today
	while d < day:
		f += (1.0 - f) * def.recoveryPerDay
		d += 1.0
	return {"day": day, "price": _round2(def.basePrice * seasonal_price_factor(data, (day - 1.0) * data.balance.time.minutesPerDay + 9.0 * 60.0, item) * f)}


# ---------- sklep ----------
## Ile jajek sklep jeszcze dziś skupi od tego gospodarstwa.
static func shop_egg_room(state: Dictionary, data: Dictionary, farm) -> float:
	var shop: Dictionary = data.balance.shop
	var global_v: float = shop.eggDailyLimit - state.market.shop.eggsBoughtToday
	var farm_limit := J.round(Params.param(data, farm, "shopLimit", shop.farmLimitBase + farm.reputation * shop.farmLimitPerRep))
	var mine: float = farm_limit - J.nz(state.market.shop.byFarm.get(farm.id), 0.0)
	return maxf(0.0, minf(global_v, mine))


static func shop_farm_limit(data: Dictionary, farm) -> float:
	var shop: Dictionary = data.balance.shop
	return J.round(Params.param(data, farm, "shopLimit", shop.farmLimitBase + farm.reputation * shop.farmLimitPerRep))


static func record_shop_eggs(state: Dictionary, farm, qty) -> Variant:
	state.market.shop.eggsBoughtToday += qty
	state.market.shop.byFarm[farm.id] = J.nz(state.market.shop.byFarm.get(farm.id), 0.0) + qty
	return null


# ---------- doba ----------
## O północy: historia ceny, powrót ceny do bazowej, szum, reset limitu sklepu.
static func market_midnight(state: Dictionary, data: Dictionary) -> Variant:
	var vol: Variant = Params.difficulty_param(state, "priceVolatility")
	for e in J.entries(state.market.items):
		var id: String = e[0]
		var m: Dictionary = e[1]
		var def: Variant = Goods.market_def(data, id)
		if def == null:
			continue
		m.history.append({"day": GameTime.day_of(state.time.minute - 1.0, data), "price": market_price(state, data, id, state.time.minute - 1.0), "sold": m.soldToday})
		while m.history.size() > data.balance.market.historyDays:
			m.history.pop_front()
		m.factor += (1.0 - m.factor) * def.recoveryPerDay
		# wyroby z warsztatów (etap 7.1) losują z generatora regionu – reszta wsi gra tak samo jak bez nich
		m.noise = (SimRng.random(state.region if J.truthy(data.items[id].get("made")) else state) - 0.5) * 2.0 * vol
		m.soldToday = 0.0
		m.revenueToday = 0.0
		m.demandToday = 0.0
	state.market.shop = {"eggsBoughtToday": 0.0, "byFarm": {}}
	return null


## Otwarcie i zamknięcie targu – wołane co minutę z rules.gd.
static func market_clock(state: Dictionary, data: Dictionary, events, hooks = {}) -> Variant:
	if hooks == null:
		hooks = {}
	var day := GameTime.day_of(state.time.minute, data)
	var mod := GameTime.minute_of_day(state.time.minute, data)
	var hours: Variant = market_hours(state, data, day)
	var session: Dictionary = state.market.session
	if hours != null and not session.open and not J.eq(session.day, day) and mod >= J.round(hours.open * 60.0) and mod < J.round(hours.close * 60.0):
		J.assign(session, {"open": true, "day": day, "openMinute": mod, "closeMinute": J.round(hours.close * 60.0), "festival": hours.festival})
		for e in J.entries(state.market.items):
			var id: String = e[0]
			var m: Dictionary = e[1]
			var def: Variant = Goods.market_def(data, id)
			if def == null:
				continue
			var festival: float = data.events.defs.festival.params.demandFactor if hours.festival else 1.0
			# pierwszy targ po jarmarku w sąsiedniej wsi – kupcy z daleka
			var fair_d: Variant = state.market.get("fair")
			var fair: float = fair_d.factor if fair_d != null and day >= fair_d.day else 1.0
			# święto miodu (events/branches.gd): pierwszy targ od ogłoszenia – większy popyt na miód
			var boost_d: Variant = state.market.get("boost")
			var boost: float = boost_d.factor if boost_d != null and day >= boost_d.fromDay and J.includes(boost_d.items, id) else 1.0
			m.demandToday = def.demand * seasonal_demand_factor(data, state.time.minute) * festival * fair * boost
			m.demandAcc = 0.0
			m.soldToday = 0.0
			m.revenueToday = 0.0
		if state.market.get("fair") != null and day >= state.market.fair.day:
			state.market.fair = null
		if state.market.get("boost") != null and day >= state.market.boost.fromDay:
			state.market.boost = null
		events.append({"type": "marketOpened", "day": day, "festival": hours.festival})
	elif session.open and mod == session.closeMinute:
		_close_market(state, data, events, hooks)
	elif session.open and fmod(mod - session.openMinute, data.balance.market.batchMinutes) == 0.0:
		market_tick(state, data, events, hooks.get("onSale"))
	return null


static func _close_market(state: Dictionary, data: Dictionary, events, hooks) -> void:
	market_tick(state, data, events, hooks.get("onSale"))
	state.market.session.open = false
	# cena rynkowa idzie w stronę średniej ceny transakcji
	for e in J.entries(state.market.items):
		var id: String = e[0]
		var m: Dictionary = e[1]
		var def: Variant = Goods.market_def(data, id)
		if m.soldToday > 0.0 and def != null:
			var avg: float = m.revenueToday / m.soldToday
			var ref: float = def.basePrice * seasonal_price_factor(data, state.time.minute, id)
			var target := maxf(def.minFactor, minf(1.5, avg / ref))
			m.factor = maxf(def.minFactor, m.factor * 0.5 + target * 0.5)
	# niesprzedany towar wraca do magazynu, zwierzęta zostają w budynkach (zdejmujemy je ze straganu)
	for farm in state.farms:
		return_stall(farm, events)
	events.append({"type": "marketClosed"})


## Zdejmuje wszystko ze straganu (koniec targu, bankructwo, „Zabierz”). item = tylko ten towar.
static func return_stall(farm, events = [], item = null) -> float:
	if events == null:
		events = []
	var s: Dictionary = farm.stall
	var total := 0.0
	for e in J.entries(s.goods):
		var id: String = e[0]
		var qty: float = e[1]
		if J.truthy(item) and not J.eq(id, item):
			continue
		var pw: Variant = s.get("pumpkinWeights")
		if id == "pumpkin" and pw != null and pw.size() > 0:
			# dynie mają wagę (konkurs dożynkowy) – wracają na listę
			var list: Array = []
			if farm.get("pumpkins") != null:
				list.append_array(farm.pumpkins)
			list.append_array(pw)
			farm.pumpkins = list
			farm.inventory.pumpkin = float(list.size())
			s.pumpkinWeights = []
			events.append({"type": "stallReturned", "farmId": farm.id, "item": id, "qty": qty})
			total += qty
		elif qty > 0.0:
			farm.inventory[id] = J.round((J.nz(farm.inventory.get(id), 0.0) + qty) * 100.0) / 100.0
			events.append({"type": "stallReturned", "farmId": farm.id, "item": id, "qty": qty})
			total += qty
		s.goods.erase(id)
	for e in J.entries(s.animals):
		var id: String = e[0]
		var list: Array = e[1]
		if J.truthy(item) and not J.eq(id, item):
			continue
		if list.size() > 0:
			events.append({"type": "stallReturned", "farmId": farm.id, "item": id, "qty": float(list.size())})
		total += float(list.size())
		s.animals.erase(id)
	return total


## Cena, jaką gospodarstwo ma na straganie dla towaru (null w ustawieniach = rynkowa).
static func stall_ask(state: Dictionary, data: Dictionary, farm, item = "egg") -> float:
	var own: Variant = Goods.stall_price_of(farm, item)
	return _round2(own if own != null else market_price(state, data, item))


static func _effective(state: Dictionary, data: Dictionary, farm, item, cfg: Dictionary) -> float:
	return stall_ask(state, data, farm, item) / (1.0 + farm.reputation * cfg.qualityRepWeight)


## Jedna sprzedana sztuka (JS: sell w marketTick). sales = tablica par [farm, rec] w kolejności dodania (jak Map).
static func _sell(sales: Array, m: Dictionary, item, farm, ask: float) -> void:
	var rec: Variant = null
	for pair in sales:
		if is_same(pair[0], farm):
			rec = pair[1]
			break
	var is_new := rec == null
	if is_new:
		rec = {"qty": 0.0, "total": 0.0, "ask": ask, "animalIds": []}
	var animals: Variant = farm.stall.animals.get(item)
	if animals != null and animals.size() > 0:
		rec.animalIds.append(animals.pop_front())
	else:
		farm.stall.goods[item] -= 1.0
	m.soldToday += 1.0
	m.revenueToday += ask
	rec.qty += 1.0
	rec.total += ask
	if is_new:
		sales.append([farm, rec])


## Jedna „partia” kupujących (co batchMinutes minut) – osobno dla każdego towaru na targu.
## Zwykli kupujący biorą do wysokości dziennego popytu, łowcy okazji – ponad popyt,
## ale tylko z tanich straganów, a każda taka sztuka obniża cenę.
static func market_tick(state: Dictionary, data: Dictionary, events, on_sale) -> Variant:
	var cfg: Dictionary = data.balance.market
	var s: Dictionary = state.market.session
	var batches := maxf(1.0, (s.closeMinute - s.openMinute) / cfg.batchMinutes)
	var mod := GameTime.minute_of_day(state.time.minute, data)
	var batches_left := maxf(1.0, (s.closeMinute - mod) / cfg.batchMinutes)
	var all: Array = []
	for item in Goods.market_goods(data):
		var m: Variant = state.market.items.get(item)
		if m == null:
			continue
		m.demandAcc += m.demandToday / batches
		var regular := floorf(m.demandAcc)
		m.demandAcc -= regular
		var sellers: Array = []
		for f in state.farms:
			if not J.truthy(f.get("bankrupt")) and _stall_units(f, item) > 0.0:
				sellers.append(f)
		if sellers.is_empty():
			continue
		var def: Dictionary = Goods.market_def(data, item)
		var sales: Array = []
		# zwykli kupujący
		while regular > 0.0:
			var P := market_price(state, data, item)
			var open: Array = []
			for f in sellers:
				if _stall_units(f, item) > 0.0 and _effective(state, data, f, item, cfg) <= P * def.maxOverPrice:
					open.append(f)
			if open.is_empty():
				break
			var best: Variant = open[0]
			for f in open:
				if _effective(state, data, f, item, cfg) < _effective(state, data, best, item, cfg) - 1e-9 or (absf(_effective(state, data, f, item, cfg) - _effective(state, data, best, item, cfg)) < 1e-9 and SimRng.random(state) < 0.5):
					best = f
			_sell(sales, m, item, best, stall_ask(state, data, best, item))
			regular -= 1.0
		# łowcy okazji: tylko gdy popyt już wyczerpany, tylko z tanich straganów, każda sztuka zbija cenę
		var remaining := 0.0
		for f in sellers:
			remaining += _stall_units(f, item)
		var demand_left := maxf(0.0, m.demandToday - m.soldToday)
		if remaining > demand_left:
			var bargains := ceilf(((remaining - demand_left) * def.overflowShare) / batches_left)
			while bargains > 0.0:
				var P := market_price(state, data, item)
				var cheap: Array = []
				for f in sellers:
					if _stall_units(f, item) > 0.0 and stall_ask(state, data, f, item) <= P + 1e-9:
						cheap.append(f)
				if cheap.is_empty():
					break
				var f: Variant = cheap[int(floorf(SimRng.random(state) * cheap.size()))]
				_sell(sales, m, item, f, stall_ask(state, data, f, item))
				m.factor = maxf(def.minFactor, m.factor * (1.0 - def.dropPerUnit))
				bargains -= 1.0
		for f in sellers:
			var g: Variant = f.stall.goods.get(item)
			if g != null and g <= 0.0:
				f.stall.goods.erase(item)
			var an: Variant = f.stall.animals.get(item)
			if an != null and an.size() == 0:
				f.stall.animals.erase(item)
		for pair in sales:
			var farm: Dictionary = pair[0]
			var rec: Dictionary = pair[1]
			if on_sale is Callable and on_sale.is_valid():
				on_sale.call(farm, item, rec)
			all.append({"farmId": farm.id, "item": item, "qty": rec.qty, "total": _round2(rec.total)})
	if all.size() > 0:
		events.append({"type": "marketBatch", "sales": all})
	return null


## Ile sztuk towaru gospodarstwo ma teraz na straganie (towar + zwierzęta).
static func _stall_units(farm, item) -> float:
	var g: Variant = farm.stall.goods.get(item)
	var an: Variant = farm.stall.animals.get(item)
	return (g if g != null else 0.0) + (float(an.size()) if an != null else 0.0)
