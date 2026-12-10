class_name Orders
extends RefCounted
## Zamówienia od mieszkańców: szablony w data/orders.json – odpowiednik src/sim/orders.js.
## Kilka otwartych zamówień naraz; gospodarstwo może je przyjąć (rezerwacja) albo od razu zrealizować.
## Kto pierwszy, ten lepszy – boty też realizują zamówienia. Przyjęte i niezrealizowane = mniejsza reputacja.

## Towary z magazynu (nie zwierzęta i nie jajka) – od etapu 4.
const PRODUCE_ITEMS := [
	"milk", "potato", "cabbage", "pumpkin", "hay", "wheat", "barley",
	# etap 5: ogródek, sad, pasieka, obornik króliczy
	"radish", "carrot", "lettuce", "parsley", "strawberry", "apple", "pear", "plum", "cherry",
	"honeyRapeseed", "honeyLime", "honeyBuckwheat", "honeyAcacia", "honeyMulti", "honeyDew", "wax", "rabbitManure",
]

## Zamówienia na żywe zwierzęta z farm.livestock (etap 5): króliki i tuczniki.
const LIVESTOCK_ORDER_ITEMS := ["rabbit", "fattener"]


static func _find_farm(state: Dictionary, farm_id) -> Variant:
	for f in state.farms:
		if J.eq(f.id, farm_id):
			return f
	return null


## Tablica bez danego obiektu (JS: arr.filter((x) => x !== o)).
static func _without(arr: Array, o) -> Array:
	var out: Array = []
	for x in arr:
		if not is_same(x, o):
			out.append(x)
	return out


## Zagony, które gospodarstwo-zleceniodawca chce mieć zaorane (usługa).
static func _service_beds(state: Dictionary, farm_id) -> Array:
	var f: Variant = _find_farm(state, farm_id)
	if f == null or J.truthy(f.get("bankrupt")):
		return []
	var busy := {}
	var work: Variant = f.get("work")
	var queue: Variant = work.get("queue") if work != null else null
	for t in J.nz(queue, []):
		busy[J.str(t.get("bedId"))] = true
	for x in state.farms:
		var xw: Variant = x.get("work")
		var xq: Variant = xw.get("queue") if xw != null else null
		for t in J.nz(xq, []):
			if J.eq(t.get("targetFarmId"), farm_id):
				busy[J.str(t.get("bedId"))] = true
	var out: Array = []
	for b in J.nz(f.get("beds"), []):
		if not J.truthy(b.get("crop")) and not J.eq(b.get("soil"), "plowed") and not busy.has(J.str(b.id)):
			out.append(b)
	return out


static func _mpd(data: Dictionary) -> float:
	return data.balance.time.minutesPerDay


static func _holiday_within(data: Dictionary, minute: float, holiday_id, days: float) -> bool:
	var d := 0.0
	while d <= days:
		var cal := GameTime.calendar_of(minute + d * _mpd(data), data)
		if cal.holiday != null and J.eq(cal.holiday.get("id"), holiday_id):
			return true
		d += 1.0
	return false


static func _template_allowed(state: Dictionary, data: Dictionary, t) -> bool:
	var cal := GameTime.calendar_of(state.time.minute, data)
	if J.truthy(t.get("seasons")) and not J.includes(t.seasons, cal.season.id):
		return false
	if J.truthy(t.get("minDay")) and cal.day < t.minDay:
		return false
	if J.truthy(t.get("beforeHoliday")) and not _holiday_within(data, state.time.minute, t.beforeHoliday, t.days[1] + 1.0):
		return false
	for o in state.orders.active:
		if J.eq(o.get("templateId"), t.id):
			return false
	# zamówienia na płody i mleko pojawiają się dopiero, gdy ktoś we wsi może je spełnić
	if J.truthy(t.get("unlock")):
		var any := false
		for f in state.farms:
			if not J.truthy(f.get("bankrupt")) and J.truthy(Progression.is_unlocked(data, f, t.unlock)):
				any = true
				break
		if not any:
			return false
	if J.truthy(t.get("service")) and float(_service_beds(state, t.get("serviceFor")).size()) < t.qty[0]:
		return false
	return true


static func create_order(state: Dictionary, data: Dictionary, t) -> Dictionary:
	var qty := SimRng.random_int(state, t.qty[0], t.qty[1])
	var beds: Array = _service_beds(state, t.get("serviceFor")) if J.truthy(t.get("service")) else []
	if J.truthy(t.get("service")):
		qty = minf(qty, float(beds.size()))
	var days := SimRng.random_int(state, t.days[0], t.days[1])
	var deadline: float = state.time.minute + days * _mpd(data) - GameTime.minute_of_day(state.time.minute, data) + 18.0 * 60.0
	var urgent: bool = deadline - state.time.minute <= data.balance.orders.urgentHours * 60.0
	var items: Variant = state.market.get("items")
	var price_item: Variant = t.item if items != null and J.truthy(items.get(t.item)) else "egg"
	var unit: float
	if t.get("price") != null:
		unit = t.price
	else:
		unit = Economy.round_money(Market.market_price(state, data, price_item) * J.nz(t.get("priceFactor"), 1.3))
	if urgent:
		unit = Economy.round_money(unit * data.balance.orders.urgentBonus)
	var deadline_cal := GameTime.calendar_of(deadline, data)
	var id := "ord" + J.str(state.orders.nextId)
	state.orders.nextId += 1.0
	var order := {
		"id": id, "templateId": t.id, "client": t.get("client"), "icon": t.get("icon"),
		"text": J.fill_text(t.text, {"qty": J.str(qty)}), "item": t.item, "breed": t.get("breed"), "qty": qty,
		"unitPrice": unit, "total": Economy.round_money(unit * qty), "deadline": deadline,
		"deadlineText": String(deadline_cal.weekdayName).to_lower() + " (dzień " + J.str(deadline_cal.day) + ") 18:00",
		"urgent": urgent, "xp": t.get("xp"), "rep": t.get("rep"), "takenBy": null, "createdDay": GameTime.day_of(state.time.minute, data), "notFor": t.get("notFor"),
	}
	if J.truthy(t.get("subscription")):
		# dostawa codziennie przez kilka dni – termin liczony od przyjęcia
		order.subscription = t.subscription
		order.delivered = 0.0
		order.total = Economy.round_money(unit * qty * t.subscription)
		order.deliverHour = data.balance.orders.deliverHour
	if J.truthy(t.get("service")):
		order.service = t.service
		order.serviceFor = t.get("serviceFor")
		var ids: Array = []
		for b in beds.slice(0, int(qty)):
			ids.append(b.id)
		order.bedIds = ids
		order.done = 0.0
	state.orders.active.append(order)
	return order


## Codziennie rano: nowe zamówienia; co godzinę: przeterminowane.
static func orders_tick(state: Dictionary, data: Dictionary, events, mod) -> Variant:
	var cfg: Dictionary = data.balance.orders
	if fmod(mod, 60.0) == 0.0:
		for o in state.orders.active.duplicate():
			if state.time.minute < o.deadline:
				continue
			if J.truthy(o.get("takenBy")) and (J.truthy(o.get("subscription")) or J.truthy(o.get("service"))):
				continue # trwające dostawy i usługi kończą się same
			state.orders.active = _without(state.orders.active, o)
			if J.truthy(o.get("takenBy")):
				var farm: Variant = _find_farm(state, o.takenBy)
				if farm != null:
					farm.reputation = maxf(0.0, farm.reputation + cfg.failRep)
					farm.stats.ordersFailed += 1.0
				events.append({"type": "orderFailed", "farmId": o.takenBy, "orderId": o.id, "client": o.get("client")})
			else:
				events.append({"type": "orderExpired", "orderId": o.id, "client": o.get("client")})
	if mod == cfg.deliverHour * 60.0:
		_deliver_subscriptions(state, data, events)
	if mod != cfg.generateHour * 60.0:
		return null
	var guard := 0
	while true:
		var untaken := 0
		for o in state.orders.active:
			if not J.truthy(o.get("takenBy")):
				untaken += 1
		if not (float(untaken) < cfg.targetActive):
			break
		var g := guard
		guard += 1
		if not (g < 20):
			break
		var pool: Array = []
		for t in data.orders.templates:
			if _template_allowed(state, data, t):
				pool.append(t)
		if pool.is_empty():
			break
		var total := 0.0
		for t in pool:
			total = total + t.weight
		var r := SimRng.random(state) * total
		var picked: Variant = null
		for x in pool:
			r -= x.weight
			if r <= 0.0:
				picked = x
				break
		if picked == null:
			picked = pool[0]
		var o := create_order(state, data, picked)
		events.append({"type": "orderNew", "orderId": o.id, "client": o.client, "urgent": o.urgent})
	return null


## a || b dla wyniku porównania (0 i NaN – fałsz).
static func _or(a: float, b: Callable) -> float:
	return a if a != 0.0 and not is_nan(a) else b.call()


static func _rank(data: Dictionary, a) -> float:
	return Breeds.rarity_rank(data, a.get("breed"))


## Zwierzęta, które pasują do zamówienia (najpierw te „najmniej cenne”).
static func animals_for_order(data: Dictionary, farm, order) -> Array:
	if J.eq(order.item, "rabbit"):
		# najpierw podrośnięte młode, potem dorosłe – ale zostaje co najmniej jedna samica i jeden samiec do rozpłodu
		var rabbits: Array = []
		for a in J.nz(farm.get("livestock"), []):
			if J.eq(a.get("species"), "rabbit"):
				rabbits.append(a)
		var by_rank_age := func(x, y): return _or(_rank(data, x) - _rank(data, y), func(): return y.ageDays - x.ageDays)
		var kits: Array = []
		for a in rabbits:
			if J.eq(a.get("role"), "kit") and a.ageDays >= data.rabbits.shop.kitSellAgeDays:
				kits.append(a)
		J.sort(kits, by_rank_age)
		var spare := func(role: String) -> Array:
			var l: Array = []
			for a in rabbits:
				if J.eq(a.get("role"), role):
					l.append(a)
			J.sort(l, by_rank_age)
			return l.slice(1)
		var out: Array = kits.duplicate()
		out.append_array(spare.call("buck"))
		for a in spare.call("doe"):
			# JS: a.pregnantDays === null (brak pola to nie null)
			if a.has("pregnantDays") and a.pregnantDays == null:
				out.append(a)
		return out
	if J.eq(order.item, "fattener"):
		var min_w: float = data.livestock.pig.targetWeight * data.balance.orders.fattenerMinWeight
		var fat: Array = []
		for a in J.nz(farm.get("livestock"), []):
			if J.eq(a.get("species"), "pig") and J.eq(a.get("role"), "fattener") and a.weight >= min_w:
				fat.append(a)
		return J.sort(fat, func(x, y): return y.weight - x.weight)
	var list: Array = []
	for a in farm.animals:
		if not J.truthy(a.get("brood")) and not J.eq(a.get("activity"), "roof"):
			list.append(a)
	var breed: Variant = order.get("breed")
	match order.item:
		# zawsze najpierw zwierzęta zwykłych ras – rasowe oddajemy na końcu
		"chick":
			var ch: Array = list.filter(func(a): return J.eq(a.get("stage"), "chick"))
			return J.sort(ch, func(x, y): return _or(_rank(data, x) - _rank(data, y), func(): return x.ageDays - y.ageDays))
		"rooster":
			var r: Array = list.filter(func(a): return J.eq(a.get("stage"), "adult") and J.eq(a.get("sex"), "rooster") and (not J.truthy(breed) or J.eq(a.get("breed"), breed)))
			# potem koguty z kurników, w których jest więcej niż jeden
			var in_coop := func(a) -> float:
				var n := 0.0
				for b in list:
					if J.eq(b.get("coopId"), a.get("coopId")) and J.eq(b.get("sex"), "rooster") and J.eq(b.get("stage"), "adult"):
						n += 1.0
				return n
			return J.sort(r, func(x, y): return _or(_rank(data, x) - _rank(data, y), func(): return in_coop.call(y) - in_coop.call(x)))
		"hen":
			return list.filter(func(a): return J.eq(a.get("stage"), "adult") and J.eq(a.get("sex"), "hen") and (not J.truthy(breed) or J.eq(a.get("breed"), breed)))
		"oldHen":
			var oh: Array = list.filter(func(a): return J.eq(a.get("stage"), "adult") and J.eq(a.get("sex"), "hen"))
			return J.sort(oh, func(x, y): return _or(_rank(data, x) - _rank(data, y), func(): return _or((1.0 if J.truthy(Animals.is_old(data, y)) else 0.0) - (1.0 if J.truthy(Animals.is_old(data, x)) else 0.0), func(): return y.ageDays - x.ageDays)))
	return []


## Czy gospodarstwo ma czym zrealizować zamówienie.
static func can_fulfill(data: Dictionary, farm, order) -> bool:
	if J.truthy(order.get("service")):
		return can_do_service(farm, order)
	if J.truthy(order.get("subscription")):
		return J.nz(farm.inventory.get(order.item), 0.0) >= order.qty
	if J.eq(order.item, "egg") or J.eq(order.item, "eggPremium") or J.eq(order.item, "eggGolden") or J.includes(PRODUCE_ITEMS, order.item):
		return J.nz(farm.inventory.get(order.item), 0.0) >= order.qty
	return float(animals_for_order(data, farm, order).size()) >= order.qty


## Codzienne dostawy (np. mleko dla Pani Zosi): biorą towar z magazynu; brak = zerwana umowa.
static func _deliver_subscriptions(state: Dictionary, data: Dictionary, events) -> void:
	for o in state.orders.active.duplicate():
		if not J.truthy(o.get("subscription")) or not J.truthy(o.get("takenBy")):
			continue
		var farm: Variant = _find_farm(state, o.takenBy)
		if farm == null:
			continue
		if J.nz(farm.inventory.get(o.item), 0.0) < o.qty:
			state.orders.active = _without(state.orders.active, o)
			farm.reputation = maxf(0.0, farm.reputation + data.balance.orders.failRep * 2.0)
			farm.stats.ordersFailed += 1.0
			events.append({"type": "orderFailed", "farmId": farm.id, "orderId": o.id, "client": o.get("client"), "subscription": true})
			continue
		var pay := Economy.round_money(o.unitPrice * o.qty)
		take_produce(farm, o.item, o.qty)
		o.delivered += 1.0
		Economy.earn(farm, pay, "orders")
		if J.eq(o.item, "milk"):
			Stats.record_stat(state, data, farm, "milkSold", o.qty)
			farm.stats.milkSold = J.round((J.nz(farm.stats.get("milkSold"), 0.0) + o.qty) * 10.0) / 10.0
		events.append({"type": "orderDelivery", "farmId": farm.id, "orderId": o.id, "client": o.get("client"), "qty": o.qty, "item": o.item, "total": pay, "delivered": o.delivered, "of": o.subscription})
		if o.delivered >= o.subscription:
			complete_order(state, data, farm, o, events)


## Zabiera towar na zamówienie (mleko – najstarsze partie, dynie – najmniejsze).
static func take_produce(farm, item, qty) -> Variant:
	if J.eq(item, "milk"):
		return Livestock.take_milk(farm, qty).liters
	return Storage.take_item(farm, item, qty)


## Czy gospodarstwo może podjąć się usługi (np. orki u sąsiada).
static func can_do_service(farm, order) -> bool:
	if J.eq(order.get("service"), "plow"):
		return J.truthy(Machines.has_tractor(farm)) and J.truthy(Machines.has_tool(farm, "plow"))
	return false


## Koniec zamówienia (wypłata już była): reputacja, PD, statystyki, zdarzenie orderDone.
static func complete_order(state: Dictionary, data: Dictionary, farm, o, events) -> Variant:
	state.orders.active = _without(state.orders.active, o)
	farm.reputation = minf(100.0, farm.reputation + o.rep + data.balance.reputation.orderDone)
	farm.stats.ordersDone += 1.0
	Stats.record_stat(state, data, farm, "ordersDone")
	Stats.record_stat(state, data, farm, "villageActivity")
	Stats.record_best(state, data, farm, "biggestSale", o.total, o.get("client"))
	events.append({"type": "orderDone", "farmId": farm.id, "orderId": o.id, "client": o.get("client"), "total": o.total, "item": o.item, "qty": o.qty})
	Progression.add_xp(data, farm, "orderDone", 1.0, events)
	Progression.mark_first(data, farm, "order", events)
	return null


## Usługa (orka u sąsiada): po każdym skończonym zagonie. Na końcu płaci zleceniodawca.
static func service_task_done(state: Dictionary, data: Dictionary, farm, order_id, events) -> Variant:
	var o: Variant = null
	for x in state.orders.active:
		if J.eq(x.id, order_id):
			o = x
			break
	if o == null:
		return null
	o.done += 1.0
	if o.done < float(o.bedIds.size()):
		return null
	var client: Variant = _find_farm(state, o.serviceFor)
	if client != null:
		Economy.spend(client, o.total, "services")
	Economy.earn(farm, o.total, "services")
	farm.stats.servicesDone = J.nz(farm.stats.get("servicesDone"), 0.0) + 1.0
	Progression.add_xp(data, farm, "serviceDone", 1.0, events)
	complete_order(state, data, farm, o, events)
	return null
