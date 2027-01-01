extends RefCounted
## Etap 7.1 (tylko Godot): warsztaty i własne wyroby – kuchnia przetworów, piekarnia, serowarnia. Dane: processing.json.
## Warsztat to zwykły budynek (farm.buildings) ze stanowiskami:
##   b.slots = [{ job: { recipe, n, at, done, rung } | null, plan: { recipe, n } | null }], b.keep = ile składników zostawić w spiżarni.
## job – porcja w robocie (done = minuta gry, w której będzie gotowa), plan – „Powtarzaj”: ten sam przepis nastawi się od nowa
## przy odbiorze. Odbiera gracz (okno, ikona nad warsztatem, obchód) albo urządzenie „Budzik i wózek” – wtedy warsztat chodzi sam.
## Licznik wyrobów: farm.workshop = { made: { towar: ile od początku gry } } (cele fabuły, okno).
##
## Polecenia: startBatch { buildingId, recipe, n, slot?, repeat? }, collectBatch { buildingId },
##   cancelBatch { buildingId, slot } (składniki wracają), setBatchPlan { buildingId, slot, repeat } albo { buildingId, keep }.

const TICK_MIN := 10.0 # co ile minut gry sprawdzamy, czy coś jest gotowe


static func handlers() -> Dictionary:
	return {"startBatch": cmd_start, "collectBatch": cmd_collect, "cancelBatch": cmd_cancel, "setBatchPlan": cmd_plan}


static func _fail(error: Variant, extra: Dictionary = {}) -> Dictionary:
	return J.merged({"ok": false, "error": error}, extra)


# ---------- stan ----------

static func ensure(state: Dictionary, data: Dictionary, farm: Dictionary) -> void:
	if not farm.get("workshop") is Dictionary:
		farm["workshop"] = {"made": {}}
	# nowe towary na targu (stary zapis albo świeża gra z danych wspólnych)
	for item in Goods.market_goods(data):
		if not state.market.items.has(item):
			state.market.items[item] = Market.fresh_market_item(data, item)


static func active(farm: Variant) -> bool:
	return farm is Dictionary and farm.get("workshop") is Dictionary


static func is_workshop(data: Dictionary, b: Variant) -> bool:
	return b is Dictionary and J.truthy(J.nz(data.buildings.get(b.get("type")), {}).get("workshop"))


static func workshops(data: Dictionary, farm: Dictionary) -> Array:
	return farm.buildings.filter(func(b: Dictionary) -> bool: return is_workshop(data, b))


static func level_def(data: Dictionary, b: Dictionary) -> Dictionary:
	return data.buildings[b.type].levels[int(b.level) - 1]


## Stanowiska warsztatu (po rozbudowie dokłada brakujące).
static func slots_of(data: Dictionary, b: Dictionary) -> Array:
	if not b.get("slots") is Array:
		b["slots"] = []
	while b.slots.size() < int(level_def(data, b).slots):
		b.slots.append({"job": null, "plan": null})
	return b.slots


static func recipe_def(data: Dictionary, id: Variant) -> Variant:
	return data.processing.recipes.get(id) if id is String else null


## Przepisy warsztatu danego rodzaju, w kolejności z danych.
static func recipes_for(data: Dictionary, type: String) -> Array:
	return data.processing.recipes.keys().filter(func(id: String) -> bool: return data.processing.recipes[id].workshop == type)


## Wyrób przepisu (każdy przepis daje jeden towar).
static func output_of(data: Dictionary, recipe: String) -> String:
	return data.processing.recipes[recipe].out.keys()[0]


static func stock(farm: Dictionary, item: String) -> float:
	return float(J.nz(farm.inventory.get(item), 0.0))


## Na ile porcji wystarczy składników (najwyżej tyle, ile mieści stanowisko).
static func max_batches(data: Dictionary, farm: Dictionary, b: Dictionary, recipe: String, keep: float = 0.0) -> float:
	var n := float(level_def(data, b).size)
	var inp: Dictionary = data.processing.recipes[recipe]["in"]
	for item in inp:
		var left := 0.0 if data.processing.packaging.has(item) else keep
		n = minf(n, floorf((stock(farm, item) - left) / float(inp[item]) + 1e-9))
	return maxf(0.0, n)


## Ile minut gry trwa przepis w tym warsztacie (nie zależy od liczby porcji – kocioł jest jeden).
static func minutes(data: Dictionary, b: Dictionary, recipe: String) -> float:
	return J.round(float(data.processing.recipes[recipe].hours) * 60.0 / float(level_def(data, b).speed))


static func is_ready(state: Dictionary, slot: Dictionary) -> bool:
	return slot.job != null and float(state.time.minute) >= float(slot.job.done)


static func ready_slots(state: Dictionary, data: Dictionary, b: Dictionary) -> Array:
	return slots_of(data, b).filter(func(s: Dictionary) -> bool: return is_ready(state, s))


static func has_timer(data: Dictionary, farm: Dictionary, b: Dictionary) -> bool:
	return Automation.device_for(data, farm, b, "collect") != null


## Ile sztuk wyrobów zrobiło gospodarstwo od początku gry (items – tylko wybrane).
static func made_total(farm: Dictionary, items: Variant = null) -> float:
	var s := 0.0
	for item in farm.workshop.made:
		if items == null or items.has(item):
			s += float(farm.workshop.made[item])
	return s


## Wartość składników i wyrobu jednej porcji (do okna): { cost, value }.
static func worth(state: Dictionary, data: Dictionary, farm: Dictionary, recipe: String) -> Dictionary:
	var r: Dictionary = data.processing.recipes[recipe]
	var out := {"cost": 0.0, "value": 0.0}
	for item in r["in"]:
		var unit := Trade.reference_price(state, data, farm, item)
		if data.processing.packaging.has(item):
			unit = float(data.balance.shop.sells[item])
		elif item == "milk":
			unit = Town.dairy_price(state, data) # mleko zabiera zlewnia, nie skup
		out.cost += unit * float(r["in"][item])
	for item in r.out:
		out.value += Trade.reference_price(state, data, farm, item) * float(r.out[item])
	return {"cost": Economy.round_money(out.cost), "value": Economy.round_money(out.value)}


# ---------- robota ----------

static func _take(farm: Dictionary, item: String, qty: float) -> void:
	if item == "milk":
		Livestock.take_milk(farm, qty)
	else:
		Storage.take_item(farm, item, qty)


static func _begin(state: Dictionary, data: Dictionary, farm: Dictionary, b: Dictionary, i: int, recipe: String, n: float, events: Array) -> void:
	var r: Dictionary = data.processing.recipes[recipe]
	for item in r["in"]:
		_take(farm, item, float(r["in"][item]) * n)
	var now: float = state.time.minute
	slots_of(data, b)[i].job = {"recipe": recipe, "n": n, "at": now, "done": now + minutes(data, b, recipe), "rung": false}
	events.append({"type": "batchStarted", "farmId": farm.id, "buildingId": b.id, "slot": float(i), "recipe": recipe, "n": n})


## Składniki niedokończonej roboty wracają do spiżarni (mleko z datą, z którą je wzięto – nie odświeża się).
static func _give_back(data: Dictionary, farm: Dictionary, job: Dictionary) -> void:
	var inp: Dictionary = data.processing.recipes[job.recipe]["in"]
	for item in inp:
		var qty := float(inp[item]) * float(job.n)
		if item == "milk":
			if farm.get("milk") == null:
				farm["milk"] = []
			farm.milk.append({"l": qty, "q": 1.0, "at": job.at})
		farm.inventory[item] = J.round((stock(farm, item) + qty) * 100.0) / 100.0


## Wyjmuje gotowe wyroby. Zwraca { towar: ile }.
static func _take_out(state: Dictionary, data: Dictionary, farm: Dictionary, b: Dictionary, events: Array) -> Dictionary:
	var got := {}
	var xp := 0.0
	for s in slots_of(data, b):
		if not is_ready(state, s):
			continue
		var r: Dictionary = data.processing.recipes[s.job.recipe]
		for item in r.out:
			got[item] = float(got.get(item, 0.0)) + float(r.out[item]) * float(s.job.n)
		xp += float(r.xp) * float(s.job.n)
		s.job = null
	for item in got:
		farm.inventory[item] = J.round((stock(farm, item) + got[item]) * 100.0) / 100.0
		farm.workshop.made[item] = float(J.nz(farm.workshop.made.get(item), 0.0)) + got[item]
	if xp > 0.0:
		Progression.add_xp_raw(data, farm, xp, "batch", events)
		Progression.mark_first(data, farm, "firstMade", events)
	return got


## Wolne stanowiska z „Powtarzaj” – nastawia od nowa, jeśli są składniki. Zwraca, ile ruszyło.
static func _refill(state: Dictionary, data: Dictionary, farm: Dictionary, b: Dictionary, events: Array, dry: bool = false) -> int:
	var started := 0
	var list := slots_of(data, b)
	for i in list.size():
		var s: Dictionary = list[i]
		if s.job != null or s.plan == null:
			continue
		var n := minf(float(s.plan.n), max_batches(data, farm, b, s.plan.recipe, float(J.nz(b.get("keep"), 0.0))))
		if n < 1.0:
			continue
		started += 1
		if dry:
			return started
		_begin(state, data, farm, b, i, s.plan.recipe, n, events)
	return started


## Czy odbiór ma teraz sens: coś gotowe albo można ruszyć powtarzany przepis (obchód, urządzenie).
static func can_collect(state: Dictionary, data: Dictionary, farm: Dictionary, b: Dictionary) -> bool:
	return not ready_slots(state, data, b).is_empty() or _refill(state, data, farm, b, [], true) > 0


# ---------- czas ----------

static func processing_minute(state: Dictionary, data: Dictionary, events: Array) -> void:
	if fmod(float(state.time.minute), TICK_MIN) != 0.0:
		return
	for farm in state.farms:
		if not active(farm):
			continue
		for b in workshops(data, farm):
			for s in slots_of(data, b):
				if is_ready(state, s) and not s.job.rung:
					s.job.rung = true
					if not has_timer(data, farm, b):
						events.append({"type": "batchReady", "farmId": farm.id, "buildingId": b.id, "recipe": s.job.recipe, "n": s.job.n})


## Ikony uwagi nad warsztatami (Automation.attention_list).
static func attention(state: Dictionary, data: Dictionary, farm: Dictionary) -> Array:
	var out: Array = []
	if not active(farm):
		return out
	for b in workshops(data, farm):
		var list := ready_slots(state, data, b)
		if not list.is_empty() and not has_timer(data, farm, b):
			var item: String = output_of(data, list[0].job.recipe)
			out.append({"placeId": b.id, "icon": data.items[item].icon, "reason": "ready", "text": "Gotowe: %s" % str(data.items[item].name).to_lower(),
				"action": {"type": "collectBatch", "farmId": farm.id, "buildingId": b.id}})
	return out


## Warsztaty, w których jest co odebrać: cmds dla obchodu (timer = false) i urządzeń (timer = true).
static func collect_commands(state: Dictionary, data: Dictionary, farm: Dictionary, timer: bool, by: Dictionary) -> Array:
	var out: Array = []
	if active(farm):
		for b in workshops(data, farm):
			if has_timer(data, farm, b) == timer and can_collect(state, data, farm, b):
				out.append(J.merged({"type": "collectBatch", "farmId": farm.id, "buildingId": b.id}, by))
	return out


## Rozbiórka warsztatu: gotowe wyroby i składniki z niedokończonej roboty wracają do spiżarni.
static func empty_out(state: Dictionary, data: Dictionary, farm: Dictionary, b: Dictionary, events: Array) -> void:
	_take_out(state, data, farm, b, events)
	for s in slots_of(data, b):
		if s.job != null:
			_give_back(data, farm, s.job)
			s.job = null


# ---------- polecenia ----------

static func _find(data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Variant:
	var b: Variant = Livestock.find_building(farm, cmd.get("buildingId"))
	return b if active(farm) and is_workshop(data, b) else null


static func _slot_index(data: Dictionary, b: Dictionary, v: Variant) -> int:
	if not J.is_number(v) or not is_finite(float(v)) or floorf(float(v)) != float(v) or float(v) < 0.0 or float(v) >= slots_of(data, b).size():
		return -1
	return int(v)


static func cmd_start(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var b: Variant = _find(data, farm, cmd)
	if b == null:
		return _fail("unknownBuilding")
	var id: Variant = cmd.get("recipe")
	var r: Variant = recipe_def(data, id)
	if r == null or r.workshop != b.type:
		return _fail("unknownRecipe")
	if float(r.level) > float(b.level):
		return _fail("recipeLocked")
	var list := slots_of(data, b)
	var i := -1
	if cmd.get("slot") == null:
		for k in list.size():
			if list[k].job == null:
				i = k
				break
		if i < 0:
			return _fail("slotBusy")
	else:
		i = _slot_index(data, b, cmd.slot)
		if i < 0:
			return _fail("badCommand")
	if list[i].job != null:
		return _fail("slotBusy")
	var n: Variant = J.nz(cmd.get("n"), 1.0)
	if not J.is_number(n) or not is_finite(float(n)) or floorf(float(n)) != float(n) or float(n) < 1.0 or float(n) > float(level_def(data, b).size):
		return _fail("badQty")
	if max_batches(data, farm, b, id) < float(n):
		return _fail("noIngredients")
	var events: Array = []
	_begin(state, data, farm, b, i, id, float(n), events)
	list[i].plan = {"recipe": id, "n": float(n)} if J.truthy(cmd.get("repeat")) else null
	return {"ok": true, "events": events}


static func cmd_collect(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var b: Variant = _find(data, farm, cmd)
	if b == null:
		return _fail("unknownBuilding")
	var events: Array = []
	var got := _take_out(state, data, farm, b, events)
	var again := _refill(state, data, farm, b, events)
	if got.is_empty() and again == 0:
		return _fail("nothingReady")
	if not got.is_empty():
		events.push_front({"type": "batchCollected", "farmId": farm.id, "buildingId": b.id, "got": got, "again": float(again), "byMachine": J.truthy(cmd.get("byMachine"))})
	return {"ok": true, "events": events}


static func cmd_cancel(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var b: Variant = _find(data, farm, cmd)
	if b == null:
		return _fail("unknownBuilding")
	var i := _slot_index(data, b, cmd.get("slot"))
	if i < 0:
		return _fail("badCommand")
	var s: Dictionary = b.slots[i]
	if s.job == null or is_ready(state, s):
		return _fail("nothingToDo")
	var job: Dictionary = s.job
	_give_back(data, farm, job)
	s.job = null
	s.plan = null
	return {"ok": true, "events": [{"type": "batchCancelled", "farmId": farm.id, "buildingId": b.id, "recipe": job.recipe}]}


static func cmd_plan(_state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var b: Variant = _find(data, farm, cmd)
	if b == null:
		return _fail("unknownBuilding")
	if cmd.has("keep"):
		if not J.is_number(cmd.keep) or not is_finite(float(cmd.keep)) or float(cmd.keep) < 0.0:
			return _fail("badQty")
		b["keep"] = floorf(float(cmd.keep))
	else:
		var i := _slot_index(data, b, cmd.get("slot"))
		if i < 0:
			return _fail("badCommand")
		var s: Dictionary = b.slots[i]
		if not J.truthy(cmd.get("repeat")):
			s.plan = null
		elif s.job != null:
			s.plan = {"recipe": s.job.recipe, "n": s.job.n}
		else:
			return _fail("nothingToDo")
	return {"ok": true, "events": [{"type": "batchPlanSet", "farmId": farm.id, "buildingId": b.id}]}
