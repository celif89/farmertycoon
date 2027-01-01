extends RefCounted
## Etap 7.3 (tylko Godot): zarządca – ostatni krok automatyzacji. Dane: potega.json → manager.
## Stan: farm.manager = { person: id | null, since, days (przepracowane), idle (wczoraj zabrakło na dniówkę),
##   duties: {obowiązek: bool}, limit, reserve, keep, crops: {zagon: ostatnia uprawa}, report, lastReport }.
##   raport: { day, done: {obowiązek: ile}, bought (zakupy, liczą się do limitu), spent, earned, notes: [kod] }.
##
## Zarządca nie ma żadnych skrótów: wydaje zwykłe polecenia (Simulation.run_manager → dispatch, z byMachine i byManager), więc obowiązują go
## te same ceny, czas i magazyny co gracza. Robi to, co powtarzalne. Decyzje (umowy, budowa, zwierzęta, kredyt) zostawia graczowi – advice().
##
## Polecenia: hireManager { person }, fireManager, setManager { duties?, limit?, reserve?, keep? }.
## Zdarzenia: managerOpen, managerHired, managerFired, managerSet, managerReport { report }, managerUnpaid.

const Region := preload("res://sim/region.gd")
const Deals := preload("res://sim/deals.gd")
const Agromax := preload("res://sim/agromax.gd")
const Processing := preload("res://sim/processing.gd")


static func handlers() -> Dictionary:
	return {"hireManager": cmd_hire, "fireManager": cmd_fire, "setManager": cmd_set}


static func _fail(error: Variant) -> Dictionary:
	return {"ok": false, "error": error}


static func cfg(data: Dictionary) -> Dictionary:
	return data.potega.manager


# ---------- stan ----------

static func of(farm: Variant) -> Variant:
	return farm.manager if farm is Dictionary and farm.get("manager") is Dictionary else null


static func open(data: Dictionary, farm: Dictionary, events: Array) -> void:
	if of(farm) != null:
		return
	var M := cfg(data)
	var duties := {}
	for d in M.duties:
		duties[d.id] = J.truthy(d.on)
	farm["manager"] = {"person": null, "since": 0.0, "days": 0.0, "idle": false, "duties": duties, "limit": float(M.limit), "reserve": float(M.reserve),
		"keep": float(M.keep), "crops": {}, "report": null, "lastReport": null}
	events.append({"type": "managerOpen", "farmId": farm.id})


## Kandydaci na zarządcę (pani Sylwia tylko wtedy, gdy w opowieści nie została w AGROMAX-ie).
static func people(data: Dictionary, farm: Dictionary) -> Array:
	var flags: Dictionary = farm.story.flags if farm.get("story") is Dictionary else {}
	return cfg(data).people.filter(func(p: Dictionary) -> bool: return not (p.has("hideFlag") and J.truthy(flags.get(p.hideFlag))))


static func person(data: Dictionary, farm: Variant) -> Variant:
	var S: Variant = of(farm)
	return null if S == null or S.person == null else J.find(cfg(data).people, func(p: Dictionary) -> bool: return J.eq(p.id, S.person))


static func working(farm: Variant) -> bool:
	var S: Variant = of(farm)
	return S != null and S.person != null and not J.truthy(S.idle)


# ---------- polecenia gracza ----------

static func _drop_mods(farm: Dictionary) -> void:
	if farm.get("mods") != null:
		farm.mods = farm.mods.filter(func(m: Dictionary) -> bool: return not J.eq(m.get("src"), "manager"))


static func cmd_hire(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var S: Variant = of(farm)
	if S == null:
		return _fail("managerClosed")
	var p: Variant = J.find(people(data, farm), func(x: Dictionary) -> bool: return J.eq(x.id, cmd.get("person")))
	if p == null:
		return _fail("unknownManager")
	if J.eq(S.person, p.id):
		return _fail("alreadyManager")
	if not Economy.can_spend(data, farm, float(p.wage)):
		return _fail("notEnoughCash")
	_drop_mods(farm)
	if farm.get("mods") == null:
		farm["mods"] = []
	for m in p.mods:
		farm.mods.append(J.merged(m, {"src": "manager"}))
	S.person = p.id
	S.since = GameTime.day_of(state.time.minute, data)
	S.idle = false
	S.report = null
	return {"ok": true, "events": [{"type": "managerHired", "farmId": farm.id, "person": p.id}]}


static func cmd_fire(_state: Dictionary, data: Dictionary, farm: Dictionary, _cmd: Dictionary) -> Dictionary:
	var p: Variant = person(data, farm)
	if p == null:
		return _fail("noManager")
	_drop_mods(farm)
	farm.manager.person = null
	farm.manager.report = null
	return {"ok": true, "events": [{"type": "managerFired", "farmId": farm.id, "person": p.id}]}


static func _amount_ok(v: Variant) -> bool:
	return J.is_number(v) and is_finite(float(v)) and float(v) >= 0.0


static func cmd_set(_state: Dictionary, _data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var S: Variant = of(farm)
	if S == null:
		return _fail("managerClosed")
	for k in ["limit", "reserve", "keep"]:
		if cmd.has(k) and not _amount_ok(cmd[k]):
			return _fail("badQty")
	if cmd.has("duties"):
		if not cmd.duties is Dictionary:
			return _fail("badCommand")
		for d in cmd.duties:
			if not S.duties.has(d):
				return _fail("badCommand")
		for d in cmd.duties:
			S.duties[d] = J.truthy(cmd.duties[d])
	for k in ["limit", "reserve", "keep"]:
		if cmd.has(k):
			S[k] = floorf(float(cmd[k]))
	return {"ok": true, "events": [{"type": "managerSet", "farmId": farm.id}]}


# ---------- plan pracy ----------

static func _report(state: Dictionary, data: Dictionary, farm: Dictionary) -> Dictionary:
	var S: Dictionary = farm.manager
	var day := GameTime.day_of(state.time.minute, data)
	if S.report == null or not J.eq(S.report.day, day):
		S.report = {"day": day, "done": {}, "bought": 0.0, "spent": 0.0, "earned": 0.0, "notes": []}
	return S.report


static func _note(state: Dictionary, data: Dictionary, farm: Dictionary, code: String) -> void:
	var r := _report(state, data, farm)
	if not r.notes.has(code):
		r.notes.append(code)


## Ile zarządca może jeszcze dziś wydać na zakupy.
static func budget(state: Dictionary, data: Dictionary, farm: Dictionary) -> float:
	var S: Dictionary = farm.manager
	return maxf(0.0, minf(float(S.limit) - float(_report(state, data, farm).bought), float(farm.cash) - float(S.reserve)))


static func _stock(farm: Dictionary, item: String) -> float:
	return float(J.nz(farm.inventory.get(item), 0.0))


## Polecenia zarządcy w tej minucie. Najwyżej jeden obowiązek naraz – następny widzi już skutki poprzedniego.
static func commands(state: Dictionary, data: Dictionary, farm: Dictionary, mod: float) -> Array:
	if not working(farm) or fmod(mod, 5.0) != 0.0:
		return []
	var M := cfg(data)
	var D: Dictionary = farm.manager.duties
	var out: Array = []
	var duty := ""
	var hour := floorf(mod / 60.0)
	if J.truthy(D.supply) and mod == float(M.supplyHour) * 60.0:
		duty = "supply"
		out = _supply(state, data, farm)
	elif J.truthy(D.round) and fmod(mod, 60.0) == 0.0 and J.includes(M.roundHours, hour):
		duty = "round"
		var r := Automation.round_commands(state, data, farm, Helpers.feed_plan)
		out = r.cmds.filter(func(c: Dictionary) -> bool: return c.type != "collectBatch")
		if r.notes.has("noFeed"):
			_note(state, data, farm, "noFeed")
	elif J.truthy(D.field) and J.includes(M.fieldHours, hour) and [15.0, 20.0, 25.0].has(fmod(mod, 60.0)):
		duty = "field"
		out = _field(state, data, farm, int(fmod(mod, 60.0)))
	elif J.truthy(D.workshop) and hour >= float(M.workshopFrom) and hour < float(M.workshopTo) and Processing.active(farm) and [35.0, 40.0].has(fmod(mod, 60.0)):
		duty = "workshop"
		out = _collect(state, data, farm) if fmod(mod, 60.0) == 35.0 else _start(state, data, farm)
	elif J.truthy(D.trips) and J.includes(M.tripHours, hour) and fmod(mod, 60.0) == 10.0:
		duty = "trips"
		out = _trip(state, data, farm)
	elif J.truthy(D.agro) and mod == float(M.agroHour) * 60.0 + 5.0:
		duty = "agro"
		var v := Agromax.tasting_target(state, data, farm, float(farm.manager.keep))
		if v != "":
			out = [{"type": "agroTasting", "village": v}]
	elif J.truthy(D.sell) and mod == float(M.sellHour) * 60.0 + 30.0:
		duty = "sell"
		out = _sell(data, farm)
	return out.map(func(c: Dictionary) -> Dictionary:
		var m := J.merged(c, {"farmId": farm.id, "byMachine": true, "byManager": true, "duty": duty})
		m.erase("byRound")
		return m)


## Po wykonaniu polecenia: wpis do raportu dnia (pieniądze z różnicy gotówki).
static func after(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary, result: Dictionary, cash_before: float) -> void:
	if of(farm) == null or not J.truthy(result.get("ok")):
		return
	var r := _report(state, data, farm)
	# zakup w sklepie to część „Zakupów”, a nie osobna robota – liczymy czynności, nie sztuki
	r.done[cmd.duty] = float(J.nz(r.done.get(cmd.duty), 0.0)) + 1.0
	var d := Economy.round_money(float(farm.cash) - cash_before)
	if d < 0.0:
		r.spent = Economy.round_money(r.spent - d)
		if cmd.duty == "supply" or cmd.duty == "field":
			r.bought = Economy.round_money(r.bought - d)
	else:
		r.earned = Economy.round_money(r.earned + d)


## Pasza na kilka dni, słoiki dla kuchni i paliwo do ciągnika – w granicach dziennego limitu.
static func _supply(state: Dictionary, data: Dictionary, farm: Dictionary) -> Array:
	var M := cfg(data)
	var out: Array = []
	var left := budget(state, data, farm)
	var season: Dictionary = GameTime.calendar_of(state.time.minute, data).season
	var bags := 0.0
	for a in farm.animals:
		bags += Animals.daily_feed_need(data, farm, a, season)
	bags *= float(M.feedDays) / float(data.balance.feed.portionsPerBag)
	for b in J.nz(farm.get("buildings"), []):
		var sp: Variant = Livestock.species_of(data, b.type)
		if not J.truthy(sp):
			continue
		var feeds: Dictionary = Livestock.feeds_of(data, sp)
		var have := 0.0
		for item in feeds:
			if item != "feed" and item != "scraps":
				have += _stock(farm, item) * float(feeds[item].value)
		bags += maxf(0.0, Livestock.daily_need(data, farm, b) * float(M.feedDays) - have - float(b.trough)) / float(feeds.feed.value)
	var want: Array = []
	want.append(["feed", ceilf(bags - _stock(farm, "feed") - 1e-6)])
	for item in data.processing.packaging:
		if _needs(data, farm, item) and _stock(farm, item) < float(M.jars[0]):
			want.append([item, float(M.jars[1]) - floorf(_stock(farm, item))])
	if Machines.has_tractor(farm) and _stock(farm, "fuel") < float(M.fuel[0]):
		want.append(["fuel", ceilf(float(M.fuel[1]) - _stock(farm, "fuel"))])
	for w in want:
		if w[1] <= 0.0:
			continue
		var unit := float(data.balance.shop.sells[w[0]])
		var n := minf(w[1], floorf(left / unit + 1e-6))
		if n < w[1]:
			_note(state, data, farm, "limit")
		if n >= 1.0:
			out.append({"type": "buy", "item": w[0], "qty": n})
			left -= n * unit
	return out


## Czy któryś warsztat gospodarstwa używa tego składnika.
static func _needs(data: Dictionary, farm: Dictionary, item: String) -> bool:
	if not Processing.active(farm):
		return false
	for b in Processing.workshops(data, farm):
		for id in Processing.recipes_for(data, b.type):
			if float(data.processing.recipes[id].level) <= float(b.level) and data.processing.recipes[id]["in"].has(item):
				return true
	return false


## Ręcznie albo maszyną, jeśli jest sprawny ciągnik, narzędzie i paliwo.
static func _method(state: Dictionary, data: Dictionary, farm: Dictionary, action: String, bed: Variant) -> String:
	if bed is Dictionary and J.truthy(bed.get("garden")):
		return "hand"
	var tool_v: Variant = Work.machine_tool(data, action, bed)
	return "machine" if Machines.tractor_ready(state, farm) and J.truthy(Machines.has_tool(farm, tool_v)) and _stock(farm, "fuel") >= 5.0 else "hand"


## Pole i ogródek: o :15 zbiór, koszenie i pielenie, o :20 orka, o :25 siew tego samego co ostatnio.
static func _field(state: Dictionary, data: Dictionary, farm: Dictionary, phase: int) -> Array:
	var S: Dictionary = farm.manager
	var beds: Array = J.nz(farm.get("beds"), [])
	var out: Array = []
	var groups := {}
	var left := budget(state, data, farm)
	for b in beds:
		if J.truthy(b.get("crop")):
			S.crops[b.id] = b.crop
		if J.truthy(Work.bed_task(farm, b.id)) or not J.truthy(Fields.can_work_bed(state, data, b)):
			continue
		var action := ""
		var crop: Variant = null
		if phase == 15:
			if Fields.is_ready(b):
				action = "harvest"
			elif J.truthy(b.get("crop")) and float(b.weeds) > float(cfg(data).weedAbove):
				action = "weed"
		elif not J.truthy(b.get("crop")) and S.crops.has(b.id) and J.truthy(Fields.can_sow(state, data, S.crops[b.id], null, b)):
			if phase == 20 and b.soil != "plowed":
				action = "plow"
			elif phase == 25 and b.soil == "plowed":
				var cost := float(Fields.seed_cost_for(data, b, S.crops[b.id]))
				if cost > left:
					_note(state, data, farm, "limit")
					continue
				left -= cost
				action = "sow"
				crop = S.crops[b.id]
		if action == "":
			continue
		var key := "%s:%s:%s" % [action, crop, _method(state, data, farm, action, b)]
		if not groups.has(key):
			groups[key] = {"type": "fieldWork", "bedIds": [], "action": action, "method": key.get_slice(":", 2)}
			if crop != null:
				groups[key]["crop"] = crop
		groups[key].bedIds.append(b.id)
	out = groups.values()
	if phase == 15:
		for m in J.nz(farm.get("meadows"), []):
			if float(m.grass) >= 0.8 and J.truthy(Fields.can_mow(state, data, farm, m).ok):
				out.append({"type": "mow", "plotId": m.plotId, "method": _method(state, data, farm, "mow", null)})
	# zagony, których już nie ma
	for id in S.crops.keys():
		if Fields.find_bed(farm, id) == null:
			S.crops.erase(id)
	return out


static func _collect(state: Dictionary, data: Dictionary, farm: Dictionary) -> Array:
	return Processing.collect_commands(state, data, farm, false, {})


## Wolne stanowisko (bez „Powtarzaj”) dostaje przepis, na którym najwięcej się zarobi. To, czego w spiżarni już dużo, schodzi na dalszy plan.
static func _start(state: Dictionary, data: Dictionary, farm: Dictionary) -> Array:
	var out: Array = []
	for b in Processing.workshops(data, farm):
		var slots := Processing.slots_of(data, b)
		var slot := -1
		for i in slots.size():
			if slots[i].job == null and slots[i].plan == null:
				slot = i
				break
		if slot < 0:
			continue
		var best := ""
		var top := 0.0
		var many := 0.0
		for id in Processing.recipes_for(data, b.type):
			if float(data.processing.recipes[id].level) > float(b.level):
				continue
			var n := Processing.max_batches(data, farm, b, id, float(J.nz(b.get("keep"), 0.0)))
			var w := Processing.worth(state, data, farm, id)
			var v: float = (w.value - w.cost) * n / (1.0 + _stock(farm, Processing.output_of(data, id)) / 20.0)
			if n >= 1.0 and v > top:
				top = v
				best = id
				many = n
		if best != "":
			out.append({"type": "startBatch", "buildingId": b.id, "slot": float(slot), "recipe": best, "n": many})
		elif slots.all(func(s: Dictionary) -> bool: return s.job == null):
			_note(state, data, farm, "noIngredients")
	return out


## Towary, które zarządca może sprzedać: { towar: ile ponad zapas }. Nie rusza paszy swoich zwierząt ani tego, co czeka na umowy.
static func surplus(data: Dictionary, farm: Dictionary, except_village: String = "") -> Dictionary:
	var eaten := {}
	for a in J.nz(farm.get("livestock"), []):
		for item in Livestock.feeds_of(data, a.species):
			eaten[item] = true
	var out := {}
	for item in data.items:
		var def: Variant = Goods.trade_def(data, item)
		if not J.truthy(def) or eaten.has(item) or not J.includes(cfg(data).tripCats, def.cat):
			continue
		var n := floorf(_stock(farm, item)) - float(farm.manager.keep)
		for v in farm.region.contracts:
			if v != except_village and farm.region.contracts[v] != null and J.eq(farm.region.contracts[v].item, item):
				n -= Deals.left_now(farm.region.contracts[v])
		if n > 0.0:
			out[item] = n
	return out


## Kurs: największy wolny pojazd jedzie tam, gdzie dziś zarobi najwięcej (wieś, do której wybiera się autobus AGROMAX-u, ma pierwszeństwo).
static func _trip(state: Dictionary, data: Dictionary, farm: Dictionary) -> Array:
	if not Region.is_open(state, data, farm) or not Region.hours_ok(state, data):
		return []
	var order: Array = data.region.vehicles.order.duplicate()
	order.reverse()
	for vehicle in order:
		if not Region.owns(farm, vehicle) or Region.trip_of(farm, vehicle) != null or farm.region.routes.has(vehicle):
			continue
		var best := {}
		var top := float(cfg(data).tripMin)
		for v in data.region.order:
			var keep := {}
			var over := surplus(data, farm, v)
			for item in over:
				keep[item] = _stock(farm, item) - float(over[item])
			var cargo := Region.route_cargo(state, data, farm, vehicle, {"village": v, "keep": keep})
			if cargo.is_empty():
				continue
			var q := Region.quote(state, data, farm, v, cargo)
			var gain: float = q.total - Region.trip_cost(data, v, vehicle)
			var A: Variant = Agromax.of(farm)
			if A != null and A.bus != null and A.bus.village == v:
				gain *= 1.5
			if q.deal != null:
				gain += float(cfg(data).tripMin) # dostawa z umowy nie czeka
			if gain > top:
				top = gain
				best = {"type": "sendTrip", "village": v, "vehicle": vehicle, "cargo": cargo}
		if not best.is_empty():
			return [best]
	return []


static func _sell(data: Dictionary, farm: Dictionary) -> Array:
	var out: Array = []
	var over := surplus(data, farm)
	for item in over:
		if _stock(farm, item) >= maxf(1.0, float(farm.manager.keep)) * float(cfg(data).sellTimes):
			out.append({"type": "skupSell", "item": item, "qty": over[item]})
	return out


# ---------- rady ----------

## Sprawy, których zarządca sam nie załatwi: [{ icon, text, panel, args }] – najwyżej kilka najważniejszych.
static func advice(state: Dictionary, data: Dictionary, farm: Dictionary) -> Array:
	var out: Array = []
	for v in data.region.order:
		if farm.region.offers.get(v) != null:
			out.append({"icon": "🤝", "text": "%s proponuje umowę. Decyzja należy do ciebie." % data.region.villages[v].name, "panel": "region", "args": {"village": v}})
	for a in Automation.attention_list(state, data, farm):
		if a.reason == "full":
			var p: Variant = Automation.find_work_place(data, farm, a.placeId)
			out.append({"icon": "🚧", "text": "%s: nie ma już wolnego miejsca. Rozbudować albo sprzedać kilka sztuk." % (p.name if p != null else "Zagroda"), "panel": "building", "args": {"id": a.placeId}})
	if J.nz(farm.get("holding"), []).size() > 0:
		out.append({"icon": "🐾", "text": "W kojcu czekają zwierzęta bez miejsca.", "panel": "holding", "args": {}})
	for b in Processing.workshops(data, farm):
		if J.truthy(farm.manager.duties.workshop) and Processing.slots_of(data, b).all(func(s: Dictionary) -> bool: return s.job == null):
			out.append({"icon": data.buildings[b.type].icon, "text": "%s stoi, bo brakuje składników." % data.buildings[b.type].name, "panel": "workshop", "args": {"id": b.id}})
	for b in J.nz(farm.get("beds"), []):
		if not J.truthy(b.get("crop")) and not farm.manager.crops.has(b.id) and J.truthy(Fields.can_work_bed(state, data, b)):
			out.append({"icon": "🌱", "text": "Pusty zagon. Zasiej raz to, co chcesz, a dalej zajmie się nim zarządca.", "panel": "garden" if J.truthy(b.get("garden")) else "field", "args": {}})
			break
	return out.slice(0, 5)


# ---------- czas ----------

static func manager_minute(state: Dictionary, data: Dictionary, events: Array, mod: float) -> void:
	if not state.get("region") is Dictionary or (mod != 0.0 and mod != float(cfg(data).reportHour) * 60.0):
		return
	for farm in state.farms:
		var p: Variant = person(data, farm)
		if p == null or J.truthy(farm.get("bankrupt")):
			continue
		var S: Dictionary = farm.manager
		if mod == 0.0:
			var was: bool = S.idle
			if Economy.can_spend(data, farm, float(p.wage)):
				if not was:
					S.days += 1.0
				Economy.spend(farm, float(p.wage), "helper")
				S.idle = false
			else:
				S.idle = true
				if not was:
					events.append({"type": "managerUnpaid", "farmId": farm.id, "person": p.id, "wage": p.wage})
		elif working(farm):
			S.lastReport = _report(state, data, farm).duplicate(true)
			events.append({"type": "managerReport", "farmId": farm.id, "person": p.id, "report": S.lastReport})
