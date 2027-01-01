extends RefCounted
## Etap 6.2 (tylko Godot): umowy na dostawy – propozycje wsi, podpisywanie i terminy. Zaufanie i rozliczanie dostaw: deals.gd.
## Propozycja (farm.region.offers[wieś]): { item, qty, times, every, price, until, story } – story: z fabuły, po terminie przychodzi nowa.
##
## Polecenia: signContract { village, size: small|normal|big }, declineOffer { village }, cancelContract { village }.
## Zdarzenia: contractOffer, contractSigned, contractPart, contractDone, contractRemind, contractLate, contractBroken.

const Region := preload("res://sim/region.gd")
const Deals := preload("res://sim/deals.gd")


static func handlers() -> Dictionary:
	return {"signContract": cmd_sign, "declineOffer": cmd_decline, "cancelContract": cmd_cancel}


static func _fail(error: Variant) -> Dictionary:
	return {"ok": false, "error": error}


# ---------- propozycje ----------

## Ładna, okrągła liczba sztuk (w dół, ale nie mniej niż minimum).
static func _nice(data: Dictionary, n: float) -> float:
	var step := 10.0 if n >= 60.0 else (5.0 if n >= 20.0 else (2.0 if n >= 10.0 else 1.0))
	return maxf(float(data.region.contract.minQty), floorf(n / step + 1e-6) * step)


## Ile sztuk na jedną dostawę gospodarstwo jest w stanie dać bez cudów.
static func _supply(data: Dictionary, farm: Dictionary, item: String, every: float, times: float) -> float:
	var C: Dictionary = data.region.contract
	if item == "egg":
		var hens := 0.0
		for a in farm.animals:
			if J.eq(a.sex, "hen") and J.eq(a.stage, "adult"):
				hens += 1.0
		return hens * float(C.hensPerDay) * every
	if item == "milk":
		var l := 0.0
		for a in farm.livestock:
			l += float(J.nz(a.get("yieldToday"), 0.0))
		return l * float(C.milkShare)
	return float(J.nz(farm.inventory.get(item), 0.0)) * float(C.stockShare) / times


static func _capacity(data: Dictionary, farm: Dictionary) -> float:
	var cap := 0.0
	for v in farm.region.vehicles:
		cap = maxf(cap, float(data.region.vehicles[v].capacity))
	return cap


## Propozycja umowy. force: czeka na nią fabuła (krótsza, bez progu zaufania, dowolny towar). null = gospodarstwo nie ma teraz dość towaru.
static func make_offer(state: Dictionary, data: Dictionary, farm: Dictionary, village: String, force: bool = false) -> Variant:
	var C: Dictionary = data.region.contract
	var value := float(Deals.tier(data, farm, village).value)
	if force:
		value = maxf(value, float(data.region.trust.tiers[1].value))
	if value <= 0.0:
		return null
	var every := SimRng.random_int(state.region, C.every[0], C.every[1])
	var steady_times := SimRng.random_int(state.region, C.timesSteady[0], C.timesSteady[1])
	var times := SimRng.random_int(state.region, C.times[0], C.times[1])
	if force:
		every = float(C.story.every)
		steady_times = float(C.story.times)
		times = steady_times
	var pool: Array = []
	for item in Region.goods(data):
		if not force and Region.liking(data, village, item) < 1.0:
			continue
		var steady: bool = C.steady.has(item)
		var t := steady_times if steady else times
		var unit := Region.fresh_price(state, data, farm, village, item) * float(C.factor)
		if unit <= 0.0:
			continue
		var n := minf(minf(_supply(data, farm, item, every, t), value / unit), _capacity(data, farm) * float(C.loadShare) / Region.weight(data, item))
		if n >= float(C.minQty):
			pool.append({"item": item, "qty": _nice(data, n), "times": t, "price": Economy.round_money(unit)})
	if pool.is_empty():
		return null
	var day := GameTime.day_of(state.time.minute, data)
	var o: Dictionary = SimRng.pick(state.region, pool)
	return J.merged(o, {"every": every, "until": day + SimRng.random_int(state.region, C.offerDays[0], C.offerDays[1]), "story": force})


static func _offer(state: Dictionary, data: Dictionary, farm: Dictionary, village: String, force: bool, events: Array) -> void:
	var o: Variant = make_offer(state, data, farm, village, force)
	if o != null:
		farm.region.offers[village] = o
		events.append({"type": "contractOffer", "farmId": farm.id, "village": village, "item": o.item, "story": force})


## Fabuła czeka na umowę z tą wsią: dopilnuj, żeby była propozycja albo trwająca umowa.
static func ensure_offer(state: Dictionary, data: Dictionary, farm: Dictionary, village: String, events: Array) -> void:
	if Deals.contract_of(farm, village) != null:
		return
	if farm.region.offers.has(village):
		farm.region.offers[village].story = true
	elif Region.hours_ok(state, data):
		_offer(state, data, farm, village, true, events)


## Warunki wybranego wariantu: { qty, price, total, bonus }.
static func terms(data: Dictionary, farm: Dictionary, o: Dictionary, size: String) -> Dictionary:
	var C: Dictionary = data.region.contract
	var s: Dictionary = C.sizes[size]
	var qty := _nice(data, float(o.qty) * float(s.qty))
	var price := Economy.round_money(Params.param(data, farm, "contractPrice", float(o.price) * float(s.price)))
	var total := Economy.round_money(qty * float(o.times) * price)
	return {"qty": qty, "price": price, "total": total, "bonus": Economy.round_money(total * float(C.bonusShare))}


# ---------- polecenia ----------

static func cmd_sign(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	if not Region.is_open(state, data, farm):
		return _fail("regionClosed")
	var village := str(cmd.get("village"))
	var o: Variant = farm.region.offers.get(village)
	if o == null:
		return _fail("noOffer")
	if Deals.contract_of(farm, village) != null:
		return _fail("contractActive")
	var size := str(J.nz(cmd.get("size"), "normal"))
	if not data.region.contract.sizes.order.has(size):
		return _fail("noOffer")
	var t := terms(data, farm, o, size)
	var day := GameTime.day_of(state.time.minute, data)
	farm.region.offers.erase(village)
	farm.region.contracts[village] = {"item": o.item, "qty": t.qty, "times": o.times, "every": o.every, "price": t.price,
		"bonus": t.bonus, "start": day, "k": 0.0, "delivered": 0.0, "due": day + float(o.every), "late": false}
	return {"ok": true, "events": [{"type": "contractSigned", "farmId": farm.id, "village": village, "contract": farm.region.contracts[village].duplicate()}]}


static func cmd_decline(state: Dictionary, _data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	if not Region.active(state, farm) or not farm.region.offers.has(str(cmd.get("village"))):
		return _fail("noOffer")
	farm.region.offers.erase(str(cmd.village))
	return {"ok": true, "events": []}


static func cmd_cancel(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var village := str(cmd.get("village"))
	if not Region.active(state, farm) or Deals.contract_of(farm, village) == null:
		return _fail("noContract")
	var events: Array = []
	_break(data, farm, village, events)
	return {"ok": true, "events": events}


static func _break(data: Dictionary, farm: Dictionary, village: String, events: Array) -> void:
	farm.region.contracts.erase(village)
	Deals.add_trust(data, farm, village, float(data.region.trust.broken), events)
	events.append({"type": "contractBroken", "farmId": farm.id, "village": village})


# ---------- czas ----------

## Co minutę (z rules.gd, po region_minute). O północy terminy i nowe propozycje, rano przypomnienia.
static func contracts_minute(state: Dictionary, data: Dictionary, events: Array, mod: float) -> void:
	if not state.get("region") is Dictionary:
		return
	var C: Dictionary = data.region.contract
	if mod != 0.0 and mod != float(C.remindHour) * 60.0:
		return
	var day := GameTime.day_of(state.time.minute, data)
	for farm in state.farms:
		if not Region.is_open(state, data, farm) or J.truthy(farm.get("bankrupt")):
			continue
		for id in data.region.order:
			var c: Variant = Deals.contract_of(farm, id)
			if mod != 0.0:
				if c != null and day >= float(c.due) - 1.0:
					events.append({"type": "contractRemind", "farmId": farm.id, "village": id, "item": c.item, "left": Deals.left_now(c), "today": day >= float(c.due)})
				continue
			if c != null:
				if day > float(c.due):
					if J.truthy(c.late):
						_break(data, farm, id, events)
					else:
						# pierwsze spóźnienie: wieś trochę poczeka
						c.late = true
						c.due = day + float(C.graceDays) - 1.0
						Deals.add_trust(data, farm, id, float(data.region.trust.late), events)
						events.append({"type": "contractLate", "farmId": farm.id, "village": id, "due": c.due})
				continue
			var o: Variant = farm.region.offers.get(id)
			if o != null:
				# propozycja z fabuły też się odświeża: story.gd zaraz poprosi o nową, dopasowaną do zapasów
				if day > float(o.until):
					farm.region.offers.erase(id)
			elif float(Deals.tier(data, farm, id).value) > 0.0 and SimRng.random(state.region) < float(C.chancePerDay):
				_offer(state, data, farm, id, false, events)
