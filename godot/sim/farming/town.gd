class_name Town
extends RefCounted
## Miasteczko gminne: skup zboża (cena zależy od pory roku i podaży – po żniwach tanio),
## skup żywca (cena za kg się waha), sklep z maszynami i paliwem, mechanik.
## Zlewnia mleka we wsi: wóz przyjeżdża rano i zabiera mleko z baniek przy drodze.
## Odpowiednik src/sim/farming/town.js.


## JS: createTownState(data)
static func create_town_state(data: Dictionary) -> Dictionary:
	var grain := {}
	for id in J.keys(data.town.grain):
		grain[id] = {"factor": 1.0, "soldToday": 0.0}
	return {"grain": grain, "pigPrice": data.town.pigPricePerKg, "dairyBonusUntil": 0.0, "history": []}


## JS: isTownOpen(state, data, minute = state.time.minute)
static func is_town_open(state: Dictionary, data: Dictionary, minute = null) -> bool:
	if minute == null:
		minute = state.time.minute
	var cal := GameTime.calendar_of(minute, data)
	var h := GameTime.minute_of_day(minute, data) / 60.0
	var o: float = data.town.openHours[0]
	var c: float = data.town.openHours[1]
	return h >= o and h < c and not J.includes(data.town.closedWeekdays, cal.weekday)


## Cena skupu zboża teraz (za kg).
static func grain_price(state: Dictionary, data: Dictionary, item, minute = null) -> float:
	if minute == null:
		minute = state.time.minute
	var def: Variant = data.town.grain.get(item)
	if def == null:
		return 0.0
	var season: String = GameTime.calendar_of(minute, data).season.id
	var g: Variant = state.town.grain.get(item)
	var factor: Variant = g.get("factor") if g != null else null
	return Economy.round_money(def.base * J.nz(data.town.grainSeason.get(season), 1.0) * J.nz(factor, 1.0) * 100.0) / 100.0


## Sprzedaż zboża: każdy kg obniża cenę (wszyscy sprzedają po żniwach naraz).
static func sell_grain(state: Dictionary, data: Dictionary, farm, item, qty) -> float:
	var T: Dictionary = data.town
	var total := 0.0
	var g: Dictionary = state.town.grain[item]
	# sprzedaż partiami po 10 kg – cena spada w trakcie
	var left: float = qty
	while left > 0.0:
		var n := minf(10.0, left)
		total += n * grain_price(state, data, item)
		g.factor = maxf(T.minSupplyFactor, g.factor * (1.0 - T.supplyDropPerKg * n))
		g.soldToday += n
		left -= n
	return Economy.round_money(total)


## JS: townMidnight(state, data)
static func town_midnight(state: Dictionary, data: Dictionary) -> void:
	var T: Dictionary = data.town
	var t: Dictionary = state.town
	for e in J.entries(t.grain):
		var id: String = e[0]
		var g: Dictionary = e[1]
		g.factor += (1.0 - g.factor) * T.supplyRecovery
		t.history.append({"day": GameTime.day_of(state.time.minute - 1.0, data), "item": id, "price": grain_price(state, data, id, state.time.minute - 1.0), "sold": g.soldToday})
		g.soldToday = 0.0
	# cena żywca: błądzenie losowe z powrotem do średniej
	var mean: float = T.pigPricePerKg
	var r := SimRng.random(state)
	t.pigPrice = Economy.round_money(maxf(mean * 0.7, minf(mean * 1.3, t.pigPrice + (mean - t.pigPrice) * T.pigReversion + (r - 0.5) * 2.0 * T.pigNoise * mean)))
	t.history.append({"day": GameTime.day_of(state.time.minute - 1.0, data), "item": "pig", "price": t.pigPrice})
	while t.history.size() > 60:
		t.history.pop_front()


## JS: dairyPrice(state, data)
static func dairy_price(state: Dictionary, data: Dictionary) -> float:
	var bonus: float = data.town.dairy.bonusFactor if state.town.dairyBonusUntil > state.time.minute else 1.0
	return Economy.round_money(data.town.dairy.pricePerLiter * bonus * 100.0) / 100.0


## Wóz ze zlewni: zabiera mleko ponad rezerwę (na zamówienia) i płaci od razu.
static func dairy_truck(state: Dictionary, data: Dictionary, events) -> void:
	var price := dairy_price(state, data)
	for farm in state.farms:
		if J.truthy(farm.get("bankrupt")):
			continue
		var reserve: float = J.nz(farm.get("dairyReserve"), 0.0)
		var avail: float = J.nz(farm.inventory.get("milk"), 0.0) - reserve
		if avail < 0.5:
			continue
		var taken: Dictionary = Livestock.take_milk(farm, floorf(avail * 10.0) / 10.0)
		var liters: float = taken.liters
		var total := Economy.round_money(taken.value * price)
		if total <= 0.0:
			continue
		Economy.earn(farm, total, "milk")
		farm.stats["milkSold"] = J.round((J.nz(farm.stats.get("milkSold"), 0.0) + liters) * 10.0) / 10.0
		Stats.record_stat(state, data, farm, "milkSold", liters)
		Stats.record_stat(state, data, farm, "milkRevenue", total)
		Progression.add_xp(data, farm, "milked", ceilf(liters / 10.0), events)
		Progression.mark_first(data, farm, "sellMilk", events)
		events.append({"type": "milkCollected", "farmId": farm.id, "liters": liters, "total": total, "price": price})
