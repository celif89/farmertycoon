extends RefCounted
## Etap 6.1 (tylko Godot): region – sąsiednie wsie z własnymi cenami i transport towarów.
## Dane: region.json. Stan wspólny: state.region = { rng, villages: { id: { factor: {kategoria: 0..1}, need } } },
## stan gospodarstwa: farm.region = { vehicles, trips, routes, visits, sold, … }.
##
## Region włącza Game przez Simulation.enable_region(). Bez tego (test zgodności z JS, scenariusze, boty) nic tu nie działa
## i przebieg gry jest identyczny jak w wersji wzorcowej. Region losuje z WŁASNEGO generatora (state.region.rng),
## więc nie przesuwa losowości reszty gry.
##
## Model ceny (jak na targu: cena odniesienia × factor, minFactor, powrót co dobę):
##   cena = odniesienie (targ albo skup) × upodobanie wsi × „brakuje” × factor kategorii
##   sprzedaż za X zł (po cenie bez factor) mnoży factor przez e^(−X / purse) – im więcej wieziesz naraz, tym taniej idzie końcówka.
##
## Polecenia: sendTrip { village, vehicle, cargo: {towar: ile}, buy: {towar: ile} }, buyVehicle { vehicle },
##   setRoute { vehicle, route: { village, days: [0..6], keep: {towar: ile zostawić} } | null } – stały kurs z woźnicą.


const Deals := preload("res://sim/deals.gd") # etap 6.2: zaufanie i umowy
const Agromax := preload("res://sim/agromax.gd") # etap 7.2: konkurent we wsiach


static func handlers() -> Dictionary:
	return {"sendTrip": cmd_send_trip, "buyVehicle": cmd_buy_vehicle, "setRoute": cmd_set_route}


static func _fail(error: Variant, extra: Dictionary = {}) -> Dictionary:
	return J.merged({"ok": false, "error": error}, extra)


static func _is_count(n: Variant) -> bool:
	return J.is_number(n) and is_finite(float(n)) and floorf(float(n)) == float(n) and float(n) >= 0.0


# ---------- stan ----------

## Włącza region w grze (nowej albo wczytanej). Wołane wielokrotnie nic nie psuje; dopisuje też wsie z nowszych danych.
static func ensure(state: Dictionary, data: Dictionary) -> void:
	if not state.get("region") is Dictionary:
		state["region"] = {"rng": float(SimRng.seed_to_uint32("region:" + J.str(state.get("seed")))), "villages": {}}
	for id in data.region.order:
		if not state.region.villages.has(id):
			state.region.villages[id] = {"factor": {}, "need": null}
	for farm in state.farms:
		if J.eq(farm.get("ownerType"), "player") and not farm.get("region") is Dictionary:
			farm["region"] = {"vehicles": ["bike"], "trips": [], "routes": {}, "visits": {}, "sold": {}, "soldCats": {}, "nextTrip": 1.0}
		if farm.get("region") is Dictionary:
			Deals.ensure(farm, data)
			Agromax.ensure(farm, data)


static func active(state: Dictionary, farm: Variant) -> bool:
	return state.get("region") is Dictionary and farm is Dictionary and farm.get("region") is Dictionary


## Czy gospodarstwo może już wysyłać towar (poziom albo piaskownica).
static func is_open(state: Dictionary, data: Dictionary, farm: Dictionary) -> bool:
	return active(state, farm) and (J.truthy(farm.get("unlockAll")) or float(farm.level) >= float(data.region.openLevel))


static func village_def(data: Dictionary, id: Variant) -> Variant:
	return data.region.villages.get(id)


static func vehicle_def(data: Dictionary, id: Variant) -> Variant:
	return data.region.vehicles.get(id) if id is String and id != "order" and id != "_opis" else null


# ---------- towary i ceny ----------

## Towary, które można wieźć do wsi (wszystko z handlu poza zwierzętami i obornikiem).
static func goods(data: Dictionary) -> Array:
	var out: Array = []
	for item in Goods.trade_goods(data):
		if not J.includes(data.region.skipCategories, _cat(data, item)):
			out.append(item)
	return out


static func _cat(data: Dictionary, item: Variant) -> String:
	return str(Goods.trade_def(data, item).cat)


static func weight(data: Dictionary, item: Variant) -> float:
	var w: Dictionary = data.region.weights
	return float(w.get(item, w.default))


static func load_kg(data: Dictionary, cargo: Dictionary) -> float:
	var s := 0.0
	for item in cargo:
		s += weight(data, item) * float(cargo[item])
	return s


## Upodobanie wsi: konkretny towar, potem kategoria, potem reszta.
static func liking(data: Dictionary, village: String, item: Variant) -> float:
	var v: Dictionary = data.region.villages[village]
	return float(v.likes.get(item, v.likes.get(_cat(data, item), v.other)))


## Mnożnik „brakuje” (1, gdy wsi akurat niczego nie brakuje).
static func need_factor(state: Dictionary, data: Dictionary, village: String, item: Variant) -> float:
	var n: Variant = state.region.villages[village].get("need")
	return float(data.region.need.factor) if n is Dictionary and J.eq(n.get("item"), item) else 1.0


static func _factor(state: Dictionary, village: String, cat: String) -> float:
	return float(state.region.villages[village].factor.get(cat, 1.0))


## Cena bez nasycenia.
static func _base_price(state: Dictionary, data: Dictionary, farm: Dictionary, village: String, item: Variant) -> float:
	return Trade.reference_price(state, data, farm, item) * liking(data, village, item) * need_factor(state, data, village, item)


## Premie gospodarstwa: zaufanie wsi i fabuła (regionPrice – wszędzie, regionPrice:<wieś> – w jednej wsi).
static func _bonus(data: Dictionary, farm: Dictionary, village: String, item: Variant) -> float:
	var own: float = Params.param(data, farm, "homemadePrice", 1.0) if _cat(data, item) == "homemade" else 1.0 # etap 7.1: znak na własnych wyrobach
	return own * Params.param(data, farm, "regionPrice:" + village, Params.param(data, farm, "regionPrice", float(Deals.tier(data, farm, village).price)))


## Cena bez nasycenia i bez chwilowego „brakuje” – podstawa stałej ceny w umowie.
static func fresh_price(state: Dictionary, data: Dictionary, farm: Dictionary, village: String, item: Variant) -> float:
	return Trade.reference_price(state, data, farm, item) * liking(data, village, item) * _bonus(data, farm, village, item)


## Cena pierwszej sztuki dziś we wsi (z AGROMAX-em: klienci i promocja z gazetki; umów to nie dotyczy).
static func price(state: Dictionary, data: Dictionary, farm: Dictionary, village: String, item: Variant) -> float:
	return Economy.round_money(_base_price(state, data, farm, village, item) * _factor(state, village, _cat(data, item)) * _bonus(data, farm, village, item) * Agromax.price_factor(state, data, farm, village, _cat(data, item)))


## Wycena całego ładunku: { total, lines: { towar: zł }, factor: { kategoria: po sprzedaży }, deal }. Nic nie zmienia.
## deal – część ładunku na umowę (Deals.split): stała cena, nie zbija cen we wsi.
static func quote(state: Dictionary, data: Dictionary, farm: Dictionary, village: String, cargo: Dictionary, milk_quality: float = 1.0) -> Dictionary:
	var purse := float(data.region.villages[village].purse)
	var lo := float(data.region.minFactor)
	var factor := {}
	var lines := {}
	var total := 0.0
	var deal: Variant = Deals.split(farm, village, cargo, milk_quality)
	if deal != null:
		lines[deal.item] = deal.value
		total += deal.value
	for item in cargo:
		var qty := float(cargo[item]) - (float(deal.n) if deal != null and J.eq(deal.item, item) else 0.0)
		if qty <= 0.0:
			continue
		var cat := _cat(data, item)
		var f: float = factor.get(cat, _factor(state, village, cat))
		var x := _base_price(state, data, farm, village, item) * qty * (milk_quality if J.eq(item, "milk") else 1.0)
		# do progu minFactor cena spada wykładniczo, dalej jest stała
		var to_min := maxf(0.0, purse * log(f / lo)) if f > lo else 0.0
		var a := minf(x, to_min)
		var got := purse * f * (1.0 - exp(-a / purse)) + (x - a) * minf(f, lo)
		factor[cat] = maxf(minf(f, lo), f * exp(-a / purse))
		got = Economy.round_money(got * _bonus(data, farm, village, item) * Agromax.price_factor(state, data, farm, village, cat))
		lines[item] = Economy.round_money(J.nz(lines.get(item), 0.0) + got)
		total += got
	return {"total": Economy.round_money(total), "lines": lines, "factor": factor, "deal": deal}


## Cena zakupu towaru we wsi (powrotny ładunek).
static func buy_price(data: Dictionary, farm: Dictionary, village: String, item: Variant) -> float:
	return Economy.round_money(Params.param(data, farm, "regionBuy:" + village, float(data.region.villages[village].sells[item]) * float(Deals.tier(data, farm, village).buy)))


# ---------- pojazdy i czas ----------

static func owns(farm: Dictionary, vehicle: String) -> bool:
	return farm.region.vehicles.has(vehicle)


static func vehicle_price(data: Dictionary, farm: Dictionary, vehicle: String) -> float:
	return Economy.round_money(Params.param(data, farm, "vehiclePrice:" + vehicle, float(data.region.vehicles[vehicle].price)))


static func trip_of(farm: Dictionary, vehicle: String) -> Variant:
	for t in farm.region.trips:
		if t.vehicle == vehicle:
			return t
	return null


## Minuty jazdy w jedną stronę.
static func travel_minutes(data: Dictionary, village: String, vehicle: String) -> float:
	return J.round(float(data.region.villages[village].km) * float(data.region.vehicles[vehicle].minPerKm))


## Koszt kursu tam i z powrotem (owies, paliwo).
static func trip_cost(data: Dictionary, village: String, vehicle: String) -> float:
	return Economy.round_money(float(data.region.villages[village].km) * 2.0 * float(data.region.vehicles[vehicle].costPerKm))


static func hours_ok(state: Dictionary, data: Dictionary) -> bool:
	var h := GameTime.minute_of_day(state.time.minute, data) / 60.0
	return h >= float(data.region.departFrom) and h < float(data.region.departTo)


# ---------- kurs ----------

## Sprawdzenie i wysłanie kursu. auto = stały kurs (woźnica bierze dniówkę).
static func _depart(state: Dictionary, data: Dictionary, farm: Dictionary, village: String, vehicle: String, cargo_in: Dictionary, buy_in: Dictionary, auto: bool) -> Dictionary:
	if not is_open(state, data, farm):
		return _fail("regionClosed")
	if village_def(data, village) == null:
		return _fail("unknownVillage")
	if vehicle_def(data, vehicle) == null or not owns(farm, vehicle):
		return _fail("noVehicle")
	if trip_of(farm, vehicle) != null:
		return _fail("vehicleBusy")
	if not hours_ok(state, data):
		return _fail("regionNight")
	var allowed := goods(data)
	var cargo := {}
	for item in cargo_in:
		if not _is_count(cargo_in[item]):
			return _fail("badQty")
		if float(cargo_in[item]) <= 0.0:
			continue
		if not allowed.has(item):
			return _fail("cannotSell")
		if J.nz(farm.inventory.get(item), 0.0) + 1e-9 < float(cargo_in[item]):
			return _fail("notEnoughItems")
		cargo[item] = float(cargo_in[item])
	var sells: Dictionary = data.region.villages[village].sells
	var buy := {}
	var unit := {} # cena sztuki przy zakupie (do ewentualnego zwrotu)
	var buy_total := 0.0
	for item in buy_in:
		if not _is_count(buy_in[item]):
			return _fail("badQty")
		if float(buy_in[item]) <= 0.0:
			continue
		if not sells.has(item):
			return _fail("cannotBuy")
		if Storage.store_room(data, farm, item) + J.nz(cargo.get(item), 0.0) < float(buy_in[item]):
			return _fail("noStorageRoom")
		buy[item] = float(buy_in[item])
		unit[item] = buy_price(data, farm, village, item)
		buy_total += buy[item] * unit[item]
	if cargo.is_empty() and buy.is_empty():
		return _fail("tripEmpty")
	var cap := float(data.region.vehicles[vehicle].capacity)
	if load_kg(data, cargo) > cap + 1e-6 or load_kg(data, buy) > cap + 1e-6:
		return _fail("tripTooHeavy")
	var fee := float(data.region.route.driverFee) if auto else 0.0
	var cost := trip_cost(data, village, vehicle)
	buy_total = Economy.round_money(buy_total)
	if cost + fee + buy_total > 0.0 and not Economy.can_spend(data, farm, cost + fee + buy_total):
		return _fail("notEnoughCash")
	if cost > 0.0:
		Economy.spend(farm, cost, "fuel" if vehicle == "van" else "other")
	if fee > 0.0:
		Economy.spend(farm, fee, "helper")
	if buy_total > 0.0:
		Economy.spend(farm, buy_total, "feed")
	var milk_q := 1.0
	for item in cargo:
		if item == "milk":
			var taken: Dictionary = Livestock.take_milk(farm, cargo[item])
			milk_q = taken.value / maxf(0.1, taken.liters)
		else:
			Storage.take_item(farm, item, cargo[item])
	var now: float = state.time.minute
	var mins := travel_minutes(data, village, vehicle)
	var R: Dictionary = farm.region
	var trip := {"id": R.nextTrip, "village": village, "vehicle": vehicle, "cargo": cargo, "milkQ": milk_q, "buy": buy, "unit": unit, "buyTotal": buy_total,
		"cost": cost + fee, "start": now, "arrive": now + mins, "end": now + mins * 2.0, "arrived": false, "total": 0.0, "lines": {}, "auto": auto}
	R.nextTrip += 1.0
	R.trips.append(trip)
	return {"ok": true, "events": [{"type": "tripStarted", "farmId": farm.id, "trip": trip.duplicate(true)}]}


static func cmd_send_trip(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	if not active(state, farm):
		return _fail("regionClosed")
	var cargo: Variant = J.nz(cmd.get("cargo"), {})
	var buy: Variant = J.nz(cmd.get("buy"), {})
	if not cargo is Dictionary or not buy is Dictionary:
		return _fail("badQty")
	var res := _depart(state, data, farm, str(cmd.get("village")), str(cmd.get("vehicle")), cargo, buy, false)
	if res.ok and J.truthy(cmd.get("byManager")):
		farm.region.trips[-1]["mgr"] = true # etap 7.3: utarg z kursu zarządcy trafi do jego raportu
	return res


static func cmd_buy_vehicle(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var id := str(cmd.get("vehicle"))
	var def: Variant = vehicle_def(data, id)
	if not is_open(state, data, farm):
		return _fail("regionClosed")
	if def == null:
		return _fail("noVehicle")
	if owns(farm, id):
		return _fail("alreadyOwned")
	if not J.truthy(farm.get("unlockAll")) and float(farm.level) < float(def.level):
		return _fail("locked")
	var cost := vehicle_price(data, farm, id)
	if not Economy.can_spend(data, farm, cost):
		return _fail("notEnoughCash")
	Economy.spend(farm, cost, "machines")
	farm.region.vehicles.append(id)
	var events: Array = [{"type": "vehicleBought", "farmId": farm.id, "vehicle": id, "name": def.name, "price": cost}]
	Progression.add_xp(data, farm, "machineBought", 1.0, events)
	return {"ok": true, "events": events}


## Stały kurs: jeden na pojazd. keep – ile sztuk towaru zawsze zostaje w domu; towarów spoza listy woźnica nie rusza.
static func cmd_set_route(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	if not is_open(state, data, farm):
		return _fail("regionClosed")
	var vehicle := str(cmd.get("vehicle"))
	if vehicle_def(data, vehicle) == null or not owns(farm, vehicle):
		return _fail("noVehicle")
	var r: Variant = cmd.get("route")
	if r == null:
		farm.region.routes.erase(vehicle)
		return {"ok": true, "events": [{"type": "routeSet", "farmId": farm.id, "vehicle": vehicle, "village": null}]}
	if not r is Dictionary or village_def(data, r.get("village")) == null:
		return _fail("unknownVillage")
	var days: Array = []
	for d in J.nz(r.get("days"), []):
		if _is_count(d) and float(d) < 7.0 and not days.has(float(d)):
			days.append(float(d))
	var keep := {}
	var allowed := goods(data)
	for item in J.nz(r.get("keep"), {}):
		if allowed.has(item) and _is_count(r.keep[item]):
			keep[item] = float(r.keep[item])
	if days.is_empty() or (keep.is_empty() and Deals.contract_of(farm, r.village) == null):
		return _fail("routeEmpty")
	days.sort()
	farm.region.routes[vehicle] = {"village": r.village, "days": days, "keep": keep}
	return {"ok": true, "events": [{"type": "routeSet", "farmId": farm.id, "vehicle": vehicle, "village": r.village}]}


## Ładunek stałego kursu: najpierw najbliższa dostawa z umowy (nawet poniżej zapasu „w domu”), potem nadwyżki
## od najcenniejszych (zł za kg), aż pojazd będzie pełny.
static func route_cargo(state: Dictionary, data: Dictionary, farm: Dictionary, vehicle: String, route: Dictionary) -> Dictionary:
	var list: Array = []
	var left := float(data.region.vehicles[vehicle].capacity)
	var out := {}
	var c: Variant = Deals.contract_of(farm, route.village)
	if c != null:
		var k := minf(minf(floorf(J.nz(farm.inventory.get(c.item), 0.0)), Deals.left_now(c)), floorf(left / weight(data, c.item) + 1e-6))
		if k > 0.0:
			out[c.item] = k
			left -= k * weight(data, c.item)
	for item in route.keep:
		var n := floorf(J.nz(farm.inventory.get(item), 0.0) - float(J.nz(out.get(item), 0.0)) - float(route.keep[item]))
		if n > 0.0:
			list.append({"item": item, "n": n, "v": price(state, data, farm, route.village, item) / weight(data, item)})
	J.sort(list, func(a, b): return b.v - a.v)
	for e in list:
		var n := minf(e.n, floorf(left / weight(data, e.item) + 1e-6))
		if n > 0.0:
			out[e.item] = J.nz(out.get(e.item), 0.0) + n
			left -= n * weight(data, e.item)
	return out


# ---------- czas ----------

static func _arrive(state: Dictionary, data: Dictionary, farm: Dictionary, trip: Dictionary, events: Array) -> void:
	trip.arrived = true
	if trip.cargo.is_empty():
		return
	var q := quote(state, data, farm, trip.village, trip.cargo, trip.milkQ)
	# zaufanie: za sam przyjazd z towarem, za wartość i za trafienie w to, czego brakuje
	var T: Dictionary = data.region.trust
	var gain := minf(float(T.maxPerTrip), float(T.perTrip) + float(q.total) / float(T.zlPerPoint))
	for item in trip.cargo:
		if need_factor(state, data, trip.village, item) > 1.0:
			gain += float(T.need)
	Deals.add_trust(data, farm, trip.village, gain, events)
	if q.deal != null:
		var bonus := Deals.deliver(data, farm, trip.village, q.deal.n, events)
		trip["deal"] = q.deal
		if bonus > 0.0:
			trip["bonus"] = bonus
			q.lines[q.deal.item] = Economy.round_money(q.lines[q.deal.item] + bonus)
			q.total = Economy.round_money(q.total + bonus)
	J.assign(state.region.villages[trip.village].factor, q.factor)
	Agromax.visited(data, farm, trip.village, q.lines, q.total, q.deal != null, events)
	trip.total = q.total
	trip.lines = q.lines
	events.append({"type": "tripArrived", "farmId": farm.id, "trip": trip.duplicate(true)})


static func _return(state: Dictionary, data: Dictionary, farm: Dictionary, trip: Dictionary, events: Array) -> void:
	var R: Dictionary = farm.region
	R.trips.erase(trip)
	var cats := {}
	for item in trip.lines:
		var c: String = str(Trade.trade_income_category(data, item))
		cats[c] = J.nz(cats.get(c), 0.0) + float(trip.lines[item])
		var tc: String = trip.village + ":" + _cat(data, item)
		R.soldCats[tc] = Economy.round_money(J.nz(R.soldCats.get(tc), 0.0) + float(trip.lines[item]))
		FarmCommands.note_sold(data, farm, item, trip.cargo[item])
		Stats.record_stat(state, data, farm, "eggRevenue" if J.eq(item, "egg") else "cropRevenue", trip.lines[item])
	for c in cats:
		Economy.earn(farm, Economy.round_money(cats[c]), c)
	if trip.has("mgr") and farm.get("manager") is Dictionary and farm.manager.report != null:
		farm.manager.report.earned = Economy.round_money(farm.manager.report.earned + trip.total)
	# zakupy: co się nie zmieści w magazynie, wieś bierze z powrotem (zwrot pieniędzy)
	var refund := 0.0
	var got := {}
	for item in trip.buy:
		var n := minf(trip.buy[item], Storage.store_room(data, farm, item))
		if n > 0.0:
			farm.inventory[item] = J.nz(farm.inventory.get(item), 0.0) + n
			got[item] = n
		refund += (trip.buy[item] - n) * trip.unit[item]
	refund = Economy.round_money(refund)
	if refund > 0.0:
		Economy.earn(farm, refund, "other")
	R.visits[trip.village] = J.nz(R.visits.get(trip.village), 0.0) + 1.0
	R.sold[trip.village] = Economy.round_money(J.nz(R.sold.get(trip.village), 0.0) + trip.total)
	events.append({"type": "tripReturned", "farmId": farm.id, "trip": trip.duplicate(true), "got": got, "refund": refund})
	if trip.total > 0.0:
		var rd: Dictionary = data.region
		Progression.add_xp_raw(data, farm, J.round(minf(float(rd.xpMaxPerTrip), trip.total * float(rd.xpPerZl))), "regionTrip", events)
		Stats.record_best(state, data, farm, "biggestSale", trip.total, data.region.villages[trip.village].name)


## O północy: ceny wracają do normy, a wsiom od czasu do czasu czegoś brakuje.
static func _midnight(state: Dictionary, data: Dictionary, events: Array) -> void:
	var rd: Dictionary = data.region
	var day := GameTime.day_of(state.time.minute, data)
	var allowed := goods(data)
	for id in rd.order:
		var v: Dictionary = state.region.villages[id]
		for cat in v.factor.keys():
			v.factor[cat] += (1.0 - v.factor[cat]) * float(rd.recoveryPerDay)
			if v.factor[cat] > 0.995:
				v.factor.erase(cat)
		if v.need is Dictionary and day > float(v.need.until):
			v.need = null
		elif v.need == null and SimRng.random(state.region) < float(rd.need.chancePerDay):
			# połowa braków dotyczy tego, co gracz akurat ma – wieść ma być przydatna
			var pool := allowed
			var mine: Array = []
			for farm in state.farms:
				if farm.get("region") is Dictionary:
					mine = allowed.filter(func(i): return J.nz(farm.inventory.get(i), 0.0) >= 1.0)
			if mine.size() > 0 and SimRng.random(state.region) < 0.5:
				pool = mine
			v.need = {"item": SimRng.pick(state.region, pool), "until": day + SimRng.random_int(state.region, rd.need.days[0], rd.need.days[1])}
			for farm in state.farms:
				if is_open(state, data, farm):
					events.append({"type": "regionNeed", "farmId": farm.id, "village": id, "item": v.need.item, "until": v.need.until})


## Co minutę (z rules.gd). Bez włączonego regionu nic nie robi.
static func region_minute(state: Dictionary, data: Dictionary, events: Array, mod: float) -> void:
	if not state.get("region") is Dictionary:
		return
	if mod == 0.0:
		_midnight(state, data, events)
	var now: float = state.time.minute
	for farm in state.farms:
		if not farm.get("region") is Dictionary or J.truthy(farm.get("bankrupt")):
			continue
		for t in farm.region.trips.duplicate():
			if not t.arrived and now >= t.arrive:
				_arrive(state, data, farm, t, events)
			if now >= t.end:
				_return(state, data, farm, t, events)
		if mod == float(data.region.route.hour) * 60.0 and farm.region.routes.size() > 0:
			_run_routes(state, data, farm, events)


static func _run_routes(state: Dictionary, data: Dictionary, farm: Dictionary, events: Array) -> void:
	var weekday: float = GameTime.calendar_of(state.time.minute, data).weekday
	for vehicle in farm.region.routes:
		var r: Dictionary = farm.region.routes[vehicle]
		if not r.days.has(weekday) or trip_of(farm, vehicle) != null:
			continue
		var cargo := route_cargo(state, data, farm, vehicle, r)
		var gain: float = quote(state, data, farm, r.village, cargo).total - trip_cost(data, r.village, vehicle) - float(data.region.route.driverFee)
		# dostawa z umowy jedzie zawsze, zwykły kurs tylko wtedy, gdy się opłaca
		if cargo.is_empty() or (gain < float(data.region.route.minValue) and Deals.split(farm, r.village, cargo) == null):
			events.append({"type": "routeSkipped", "farmId": farm.id, "vehicle": vehicle, "village": r.village})
			continue
		var res := _depart(state, data, farm, r.village, vehicle, cargo, {}, true)
		if res.ok:
			events.append_array(res.events)
		else:
			events.append({"type": "routeSkipped", "farmId": farm.id, "vehicle": vehicle, "village": r.village, "error": res.error})
