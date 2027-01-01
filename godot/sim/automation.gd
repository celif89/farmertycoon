class_name Automation
extends RefCounted
## Etap 5.1 (4a, 4c, 4d): automatyzacja rutyny – odpowiednik src/sim/automation.js.
## - Sprzęt automatyzujący (automation.json → devices): urządzenie należy do miejsca – kurnika (coop.auto),
##   budynku ze zwierzętami (b.auto) albo do całego ogródka / pola / pasieki (farm.auto[kind]).
##   Działa przez współczynniki (autoFactor: pojemność zasobnika, brud, chwasty, rójki) albo przez
##   polecenia „byMachine” (taśma na jajka, dojarka przewodowa, wóz paszowy, podkarmiaczki) i proste
##   doglądanie co godzinę (poidła z zaworem, linia kroplująca). Opłaty dzienne – o północy.
## - Obchód gospodarza (farmRound): jednym kliknięciem proste czynności w miejscach bez pomocnika.
## - Ikony uwagi (attentionList): co wymaga ręki gospodarza i jaka akcja to załatwia.
## - Pomiar rutyny (countAction): udział czynności rutynowych w akcjach gracza i botów.

const Processing := preload("res://sim/processing.gd") # etap 7.1: warsztaty (tylko Godot)
const Agromax := preload("res://sim/agromax.gd") # etap 7.2: „Krysia pilnuje” (tylko Godot)


static func _fail(error: String, extra: Dictionary = {}) -> Dictionary:
	return J.merged({"ok": false, "error": error}, extra)


static func _r3(x: float) -> float:
	return J.round(x * 1000.0) / 1000.0


static func device_def(data: Dictionary, id) -> Variant:
	return data.automation.devices.get(id)


## Rodzaj miejsca dla sprzętu: coop | hutch | pig | cowshed (budynek) albo garden | field | apiary.
static func place_kind(data: Dictionary, place) -> Variant:
	if not J.truthy(place):
		return null
	if typeof(place.get("nest")) == TYPE_ARRAY:
		return "coop"
	var sp: Variant = Livestock.species_of(data, place.get("type"))
	if J.eq(sp, "rabbit"):
		return "hutch"
	if J.eq(sp, "pig"):
		return "pig"
	if J.eq(sp, "cow"):
		return "cowshed"
	return "workshop" if Processing.is_workshop(data, place) else null


## Urządzenia, które pasują do rodzaju miejsca: [[id, def]].
static func devices_for(data: Dictionary, kind) -> Array:
	var out: Array = []
	for e in J.entries(data.automation.devices):
		if J.eq(e[1].get("place"), kind):
			out.append(e)
	return out


## Obiekt z urządzeniami miejsca (place = kurnik/budynek albo nazwa: garden | field | apiary).
static func devices_of(farm, place) -> Dictionary:
	if typeof(place) == TYPE_STRING or typeof(place) == TYPE_STRING_NAME:
		var fa: Variant = farm.get("auto")
		var v: Variant = fa.get(place) if fa != null else null
		return v if v != null else {}
	if place == null:
		return {}
	var a: Variant = place.get("auto")
	return a if a != null else {}


static func has_device(farm, place, id) -> bool:
	return J.truthy(devices_of(farm, place).get(id))


## Iloczyn współczynnika (capacityFactor, dirtFactor, weedsFactor, swarmFactor) z urządzeń miejsca.
static func auto_factor(data: Dictionary, auto, key) -> float:
	var f := 1.0
	for e in J.entries(auto if auto != null else {}):
		var v: Variant = null
		if J.truthy(e[1]):
			var d: Variant = data.automation.devices.get(e[0])
			v = d.get(key) if d != null else null
		if J.is_number(v):
			f *= v
	return f


## Najmniejsza wilgotność ziemi z linii kroplującej / deszczowni (0 = brak).
static func auto_moisture(data: Dictionary, auto) -> float:
	var m := 0.0
	for e in J.entries(auto if auto != null else {}):
		if J.truthy(e[1]):
			var d: Variant = data.automation.devices.get(e[0])
			var v: Variant = d.get("moistureMin") if d != null else null
			m = maxf(m, v if v != null else 0.0)
	return m


## Urządzenie miejsca wykonujące daną czynność (np. 'water'), albo null.
static func device_for(data: Dictionary, farm, place, task) -> Variant:
	for e in J.entries(devices_of(farm, place)):
		if not J.truthy(e[1]):
			continue
		var d: Variant = data.automation.devices.get(e[0])
		if d != null and J.eq(d.get("task"), task):
			return e[0]
	return null


## Wszystkie miejsca pracy gospodarstwa (rewir pomocnika, obchód, ikony uwagi).
static func work_places(data: Dictionary, farm) -> Array:
	var P: Dictionary = data.automation.places
	var out: Array = []
	var n_coops: int = farm.coops.size()
	for i in n_coops:
		var c: Dictionary = farm.coops[i]
		out.append({"id": c.id, "kind": "coop", "obj": c, "icon": P.coop.icon, "name": (P.coop.name + " " + J.str(float(i + 1))) if n_coops > 1 else P.coop.name})
	var counts := {}
	for b in J.nz(farm.get("buildings"), []):
		var kind: Variant = place_kind(data, b)
		if not J.truthy(kind) or J.eq(kind, "workshop"):
			continue # warsztaty nie należą do rewiru pomocników – ma je urządzenie i obchód
		counts[kind] = J.nz(counts.get(kind), 0.0) + 1.0
		var bdef: Variant = data.buildings.get(b.type)
		var icon: Variant = bdef.get("icon") if bdef != null else null
		if icon == null:
			icon = P[kind].icon
		var bname: Variant = bdef.get("name") if bdef != null else null
		if bname == null:
			bname = P[kind].name
		out.append({"id": b.id, "kind": kind, "obj": b, "icon": icon, "name": J.str(bname) + ((" " + J.str(counts[kind])) if counts[kind] > 1.0 else "")})
	var beds: Array = J.nz(farm.get("beds"), [])
	var has_garden := false
	var has_field := false
	for b in beds:
		if J.truthy(b.get("garden")):
			has_garden = true
		else:
			has_field = true
	if has_garden:
		out.append({"id": "garden", "kind": "garden", "icon": P.garden.icon, "name": P.garden.name})
	if has_field:
		out.append({"id": "field", "kind": "field", "icon": P.field.icon, "name": P.field.name})
	if J.nz(farm.get("hives"), []).size() > 0:
		out.append({"id": "apiary", "kind": "apiary", "icon": P.apiary.icon, "name": P.apiary.name})
	return out


static func find_work_place(data: Dictionary, farm, id) -> Variant:
	for p in work_places(data, farm):
		if J.eq(p.id, id):
			return p
	var w: Variant = Livestock.find_building(farm, id)
	if Processing.is_workshop(data, w):
		return {"id": w.id, "kind": "workshop", "obj": w, "icon": data.buildings[w.type].icon, "name": data.buildings[w.type].name}
	return null


# ---------- zakup sprzętu ----------
## Zakup urządzenia do miejsca: { placeId, device }.
static func cmd_buy_device(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var place_id: Variant = cmd.get("placeId")
	var device: Variant = cmd.get("device")
	var def: Variant = device_def(data, device)
	if def == null:
		return _fail("unknownDevice")
	var place: Variant = find_work_place(data, farm, place_id)
	if place == null or not J.eq(place.kind, def.get("place")):
		return _fail("wrongPlace")
	if not J.truthy(Progression.is_unlocked(data, farm, def.get("unlock"))):
		return _fail("locked")
	var target: Variant = place.get("obj")
	if has_device(farm, target if target != null else place_id, device):
		return _fail("alreadyOwned")
	if not Economy.can_spend(data, farm, def.cost):
		return _fail("notEnoughCash", {"needed": def.cost})
	Economy.spend(farm, def.cost, "upgrades")
	if target != null:
		var na := J.merged(target.get("auto"), {})
		na[device] = true
		target["auto"] = na
	else:
		if farm.get("auto") == null:
			farm["auto"] = {}
		var na := J.merged(farm.auto.get(place_id), {})
		na[device] = true
		farm.auto[place_id] = na
	return {"ok": true, "events": [{"type": "deviceBought", "farmId": farm.id, "placeId": place_id, "device": device}]}


## JS: export const automationHandlers = { buyDevice }
static func handlers() -> Dictionary:
	return {"buyDevice": cmd_buy_device}


# ---------- działanie urządzeń ----------
## Co godzinę: poidła z zaworem, linia kroplująca / deszczownia, poidło dla pszczół.
static func automation_hourly(state: Dictionary, data: Dictionary, farm) -> void:
	for c in farm.coops:
		if device_for(data, farm, c, "water") != null:
			c.water = 1.0
	for b in J.nz(farm.get("buildings"), []):
		if b.get("auto") != null and device_for(data, farm, b, "water") != null:
			b.water = 1.0
	var fa: Variant = farm.get("auto")
	if fa != null and J.truthy(fa.get("apiary")) and device_for(data, farm, "apiary", "water") != null and J.nz(farm.get("hives"), []).size() > 0:
		farm.beeWater = 1.0
	for kind in ["garden", "field"]:
		var dev: Variant = device_for(data, farm, kind, "water")
		if dev == null:
			continue
		var mm: Variant = device_def(data, dev).get("moistureMin")
		var min_v: float = mm if mm != null else 0.5
		for bed in J.nz(farm.get("beds"), []):
			if J.truthy(bed.get("garden")) == (kind == "garden") and bed.moisture < min_v:
				bed.moisture = min_v


## Suma opłat urządzeń dopisywana do bieżącej sumy (ta sama kolejność dodawania co w JS).
static func _add_fees(data: Dictionary, auto, total: float) -> float:
	for e in J.entries(auto if auto != null else {}):
		if J.truthy(e[1]):
			var d: Variant = data.automation.devices.get(e[0])
			var fee: Variant = d.get("fee") if d != null else null
			total += fee if fee != null else 0.0
	return total


## O północy: opłaty dzienne za prąd, wodę i paliwo urządzeń.
static func automation_midnight(state: Dictionary, data: Dictionary, farm, events) -> float:
	var total := 0.0
	for c in farm.coops:
		total = _add_fees(data, c.get("auto"), total)
	for b in J.nz(farm.get("buildings"), []):
		total = _add_fees(data, b.get("auto"), total)
	for auto in J.values(J.nz(farm.get("auto"), {})):
		total = _add_fees(data, auto, total)
	total = Economy.round_money(total)
	if total > 0.0:
		Economy.spend(farm, total, "power")
		farm.autoFeesYesterday = total
	else:
		farm.autoFeesYesterday = 0.0
	return total


## Ile paszy zmieści koryto/karmnik z zasobnikiem (do planu karmienia: „do pełna”).
static func fill_days(data: Dictionary, b) -> float:
	var auto: Variant = b.get("auto") if b != null else null
	return 30.0 if auto_factor(data, auto, "capacityFactor") > 1.0 else 1.3


static func _any_lactating_unmilked(farm, building_id, win_id) -> bool:
	for a in Livestock.beasts_in(farm, building_id):
		if J.truthy(Livestock.is_lactating(a)) and not J.truthy(a.milked.get(win_id)):
			return true
	return false


## Polecenia urządzeń w tej minucie (przez zwykły dispatch, z byMachine): taśma na jajka, dojarka przewodowa,
## wóz paszowy (o 6:00 z zapasów) i podkarmiaczki (jesienią o 9:00). plan_feed – Helpers.feed_plan (Callable).
static func device_commands(state: Dictionary, data: Dictionary, farm, mod, plan_feed) -> Array:
	var cmds: Array = []
	var fid: Variant = farm.id
	var by := {"byMachine": true}
	if fmod(mod, 60.0) == 20.0:
		for c in farm.coops:
			if c.nest.size() > 0 and device_for(data, farm, c, "eggs") != null:
				cmds.append(J.merged({"type": "collectEggs", "farmId": fid, "coopId": c.id}, by))
	if fmod(mod, 30.0) == 25.0:
		cmds.append_array(Processing.collect_commands(state, data, farm, true, by))
	cmds.append_array(Agromax.watch_commands(state, data, farm, mod, by))
	for b in J.nz(farm.get("buildings"), []):
		if b.get("auto") == null:
			continue
		if b.type == "cowshed" and device_for(data, farm, b, "milk") != null:
			var win: Variant = null
			for m in data.livestock.cow.milkings:
				if J.round(m.from * 60.0) + 5.0 == mod:
					win = m
					break
			if win != null and _any_lactating_unmilked(farm, b.id, win.id):
				cmds.append(J.merged({"type": "milk", "farmId": fid, "buildingId": b.id}, by))
		if mod == 6.0 * 60.0 and J.truthy(b.auto.get("feedWagon")):
			for p in plan_feed.call(data, farm, b, fill_days(data, b)):
				cmds.append(J.merged({"type": "feedTrough", "farmId": fid, "buildingId": b.id, "item": p.item, "qty": p.qty}, by))
	if mod == 9.0 * 60.0 and J.nz(farm.get("hives"), []).size() > 0 and device_for(data, farm, "apiary", "feedBees") != null:
		var F: Dictionary = data.bees.feeding
		if J.includes(F.seasons, GameTime.calendar_of(state.time.minute, data).season.id):
			var low := false
			for h in farm.hives:
				if h.stores < F.winterNeed:
					low = true
					break
			if low:
				cmds.append(J.merged({"type": "feedBees", "farmId": fid, "hiveId": null, "portions": 1.0}, by))
	return cmds


# ---------- obchód gospodarza ----------
## Miejsca, którymi zajmuje się dziś któryś z pomocników (obchód je pomija). Zbiór = słownik { id: true }.
static func helper_covered_places(farm) -> Dictionary:
	var s := {}
	for h in J.nz(farm.get("helpers"), []):
		if J.truthy(h.get("absentToday")):
			continue
		for id in J.nz(h.get("rewir"), []):
			s[id] = true
	return s


## farm.work?.queue?.some((t) => t.bedId === bedId)
static func _queued(farm, bed_id) -> bool:
	var w: Variant = farm.get("work")
	var q: Variant = w.get("queue") if w != null else null
	if q == null:
		return false
	for t in q:
		if J.eq(t.get("bedId"), bed_id):
			return true
	return false


## Grządki ogródka do podlania: z rośliną, sucha ziemia, bez zadania w kolejce.
static func _dry_garden_beds(farm) -> Array:
	var dry: Array = []
	for b in J.nz(farm.get("beds"), []):
		if J.truthy(b.get("garden")) and J.truthy(b.get("crop")) and b.moisture < 0.3 and not _queued(farm, b.id):
			dry.append(b)
	return dry


## Lista prostych poleceń obchodu (bez decyzji: nie sprzedaje, nie sieje, nie rozmnaża).
## Zwraca { cmds, notes } – notes: czego nie dało się zrobić (np. brak paszy).
static func round_commands(state: Dictionary, data: Dictionary, farm, plan_feed, opts: Dictionary = {}) -> Dictionary:
	var skip: Variant = opts.get("skip")
	if skip == null:
		skip = helper_covered_places(farm)
	var R: Dictionary = data.automation.round
	var cmds: Array = []
	var notes := {}
	var fid: Variant = farm.id
	var by := {"byRound": true}
	var per_bag: float = data.balance.feed.portionsPerBag
	var feed_bags: float = J.nz(farm.inventory.get("feed"), 0.0)
	for c in farm.coops:
		if skip.has(c.id):
			continue
		if c.nest.size() > 0:
			cmds.append(J.merged({"type": "collectEggs", "farmId": fid, "coopId": c.id}, by))
		if c.water < R.waterBelow:
			cmds.append(J.merged({"type": "refillWater", "farmId": fid, "coopId": c.id}, by))
		if c.dirt > R.cleanAbove:
			cmds.append(J.merged({"type": "cleanCoop", "farmId": fid, "coopId": c.id}, by))
		var fit := floorf((Animals.feeder_capacity(data, farm, c) - c.feeder) / per_bag + 1e-9)
		if fit > 0.0 and c.feeder < Animals.feeder_capacity(data, farm, c) * 0.7:
			if feed_bags > 0.0:
				var bags := minf(fit, feed_bags)
				feed_bags -= bags
				cmds.append(J.merged({"type": "fillFeeder", "farmId": fid, "coopId": c.id, "bags": bags}, by))
			else:
				notes["noFeed"] = true
	for b in J.nz(farm.get("buildings"), []):
		if skip.has(b.id) or not J.truthy(place_kind(data, b)):
			continue
		var herd: Array = Rabbits.rabbits_in(farm, b.id) if J.eq(Livestock.species_of(data, b.type), "rabbit") else Livestock.beasts_in(farm, b.id)
		if herd.size() == 0:
			continue
		if b.type == "cowshed" and J.truthy(Livestock.milking_window(state, data)) and not J.truthy(Machines.has_tool(farm, "milker")) and device_for(data, farm, b, "milk") == null:
			var lact := false
			for a in herd:
				if J.truthy(Livestock.is_lactating(a)):
					lact = true
					break
			if lact:
				cmds.append(J.merged({"type": "milk", "farmId": fid, "buildingId": b.id}, by))
		if b.water < R.waterBelow:
			cmds.append(J.merged({"type": "waterBuilding", "farmId": fid, "buildingId": b.id}, by))
		if b.dirt > R.cleanAbove:
			cmds.append(J.merged({"type": "cleanBuilding", "farmId": fid, "buildingId": b.id}, by))
		var need: float = Livestock.daily_need(data, farm, b)
		if need > 0.0 and b.trough < minf(Livestock.trough_capacity(data, b), need * 1.3) * 0.7:
			var plan: Array = plan_feed.call(data, farm, b, fill_days(data, b))
			if plan.size() == 0:
				notes["noFeed"] = true
			for p in plan:
				cmds.append(J.merged({"type": "feedTrough", "farmId": fid, "buildingId": b.id, "item": p.item, "qty": p.qty}, by))
	var sc: Variant = farm.get("scraps")
	if sc != null and J.truthy(sc.get("buckets")):
		var all_skipped := true
		for b in J.nz(farm.get("buildings"), []):
			if not (not J.eq(Livestock.species_of(data, b.type), "pig") or skip.has(b.id)):
				all_skipped = false
				break
		if not all_skipped:
			cmds.append(J.merged({"type": "collectScraps", "farmId": fid}, by))
	if J.nz(farm.get("hives"), []).size() > 0 and not skip.has("apiary") and J.nz(farm.get("beeWater"), 1.0) < R.waterBelow:
		cmds.append(J.merged({"type": "waterBees", "farmId": fid}, by))
	if not skip.has("garden"):
		var dry := _dry_garden_beds(farm)
		if dry.size() > 0:
			var ids: Array = []
			for b in dry:
				ids.append(b.id)
			cmds.append(J.merged({"type": "fieldWork", "farmId": fid, "bedIds": ids, "action": "water", "method": "hand"}, by))
	cmds.append_array(Processing.collect_commands(state, data, farm, false, by))
	return {"cmds": cmds, "notes": notes.keys()}


## Puste koryto liczy się tylko wtedy, gdy w magazynie jest czym je napełnić.
static func _can_feed(data: Dictionary, farm, place_id) -> bool:
	var b: Variant = null
	for x in J.nz(farm.get("buildings"), []):
		if J.eq(x.id, place_id):
			b = x
			break
	if b == null:
		return false
	var feeds: Variant = Livestock.feeds_of(data, Livestock.species_of(data, b.type))
	for it in J.keys(feeds if feeds != null else {}):
		if J.nz(farm.inventory.get(it), 0.0) > 0.0:
			return true
	return false


## Czy obchód ma sens (dla botów – jak gracz, który rusza się, gdy widzi ikonę „!”): coś wymaga uwagi
## w miejscu bez pomocnika, czekają resztki od sąsiadów albo trzeba podlać ogródek.
static func needs_round(state: Dictionary, data: Dictionary, farm) -> bool:
	var skip := helper_covered_places(farm)
	for a in attention_list(state, data, farm):
		if not skip.has(a.placeId) and (a.get("action") != null or (a.reason == "feed" and _can_feed(data, farm, a.placeId))):
			return true
	var sc: Variant = farm.get("scraps")
	if sc != null and J.truthy(sc.get("buckets")):
		for b in J.nz(farm.get("buildings"), []):
			if J.eq(Livestock.species_of(data, b.type), "pig") and not skip.has(b.id):
				return true
	if J.nz(farm.get("hives"), []).size() > 0 and not skip.has("apiary") and J.nz(farm.get("beeWater"), 1.0) < data.automation.round.waterBelow:
		return true
	return not skip.has("garden") and _dry_garden_beds(farm).size() > 0


## Polecenie „farmRound”: apply – Callable wykonujący pojedyncze polecenie (applyCommand).
static func run_farm_round(state: Dictionary, data: Dictionary, farm, apply, plan_feed) -> Dictionary:
	if not J.truthy(Progression.is_unlocked(data, farm, data.automation.round.unlock)):
		return _fail("locked")
	var rc := round_commands(state, data, farm, plan_feed)
	var cmds: Array = rc.cmds
	var notes: Array = rc.notes
	var events: Array = []
	var done := 0.0
	for c in cmds:
		var r: Variant = apply.call(c)
		if J.truthy(r.get("ok")):
			done += 1.0
			events.append_array(r.events)
	if done == 0.0 and notes.size() == 0:
		return _fail("nothingToDo")
	events.append({"type": "farmRoundDone", "farmId": farm.id, "done": done, "notes": notes})
	return {"ok": true, "events": events}


# ---------- ikony uwagi ----------
## Co wymaga ręki gospodarza: [{ placeId, icon, reason, text, action }] – action to polecenie,
## które załatwia sprawę jednym stuknięciem (albo null – wtedy UI otwiera okno miejsca).
static func attention_list(state: Dictionary, data: Dictionary, farm) -> Array:
	var A: Dictionary = data.automation.attention
	var out: Array = []
	var season: Variant = GameTime.calendar_of(state.time.minute, data).season
	var fid: Variant = farm.id
	for c in farm.coops:
		var need := 0.0
		for a in farm.animals:
			if J.eq(a.get("coopId"), c.id) and not J.truthy(a.get("escaped")):
				need = need + Animals.daily_feed_need(data, farm, a, season)
		if float(c.nest.size()) >= maxf(4.0, SimState.coop_level_def(data, c).nestCapacity * A.nestShare) and device_for(data, farm, c, "eggs") == null:
			out.append({"placeId": c.id, "icon": "🥚", "reason": "nest", "text": "%d jajek w gniazdach" % c.nest.size(), "action": {"type": "collectEggs", "farmId": fid, "coopId": c.id}})
		if need > 0.0 and c.feeder < need * A.feedDays:
			var feed_inv: Variant = farm.inventory.get("feed")
			out.append({"placeId": c.id, "icon": "🌾", "reason": "feed", "text": "Pusty karmnik", "action": {"type": "fillFeeder", "farmId": fid, "coopId": c.id} if (feed_inv != null and feed_inv > 0.0) else null})
		if c.water < A.water:
			out.append({"placeId": c.id, "icon": "💧", "reason": "water", "text": "Brak wody", "action": {"type": "refillWater", "farmId": fid, "coopId": c.id}})
		if c.dirt >= A.dirt:
			out.append({"placeId": c.id, "icon": "🧹", "reason": "dirty", "text": "Brudno", "action": {"type": "cleanCoop", "farmId": fid, "coopId": c.id}})
	for b in J.nz(farm.get("buildings"), []):
		if not J.truthy(place_kind(data, b)):
			continue
		var herd: Array = Rabbits.rabbits_in(farm, b.id) if J.eq(Livestock.species_of(data, b.type), "rabbit") else Livestock.beasts_in(farm, b.id)
		if herd.size() == 0:
			continue
		var need: float = Livestock.daily_need(data, farm, b)
		if need > 0.0 and b.trough < need * A.feedDays:
			out.append({"placeId": b.id, "icon": "🌾", "reason": "feed", "text": "Puste koryto", "action": null})
		if b.water < A.water:
			out.append({"placeId": b.id, "icon": "💧", "reason": "water", "text": "Brak wody", "action": {"type": "waterBuilding", "farmId": fid, "buildingId": b.id}})
		if b.dirt >= A.dirt:
			out.append({"placeId": b.id, "icon": "🧹", "reason": "dirty", "text": "Brudno", "action": {"type": "cleanBuilding", "farmId": fid, "buildingId": b.id}})
		if b.type == "cowshed" and J.truthy(Livestock.milking_window(state, data)) and not J.truthy(Machines.has_tool(farm, "milker")) and device_for(data, farm, b, "milk") == null:
			var win: Variant = Livestock.milking_window(state, data)
			var any := false
			for a in herd:
				var milked: Variant = a.get("milked")
				if J.truthy(Livestock.is_lactating(a)) and not (milked != null and J.truthy(milked.get(win.id))):
					any = true
					break
			if any:
				out.append({"placeId": b.id, "icon": "🥛", "reason": "milk", "text": "Czas doić", "action": {"type": "milk", "farmId": fid, "buildingId": b.id}})
		if Capacity.used_places(farm, b) >= Capacity.capacity_of(data, b):
			out.append({"placeId": b.id, "icon": "🚧", "reason": "full", "text": "Pełna zagroda", "action": null})
	out.append_array(Processing.attention(state, data, farm))
	return out


# ---------- pomiar: rutyna vs decyzje ----------
## 'routine' | 'decision' | null (polecenie nie jest akcją gracza: pomocnik, maszyna, obchód, ustawienia).
static func action_kind(data: Dictionary, cmd) -> Variant:
	if cmd == null or J.truthy(cmd.get("byHelper")) or J.truthy(cmd.get("byMachine")) or J.truthy(cmd.get("byRound")) or J.truthy(cmd.get("auto")):
		return null
	var R: Dictionary = data.automation.routine
	if J.includes(R.ignore, cmd.get("type")):
		return null
	if J.eq(cmd.get("type"), "fieldWork"):
		return "routine" if J.includes(R.routineFieldActions, cmd.get("action")) else "decision"
	return "routine" if J.includes(R.commands, cmd.get("type")) else "decision"


## Licznik akcji gospodarstwa: farm.actions = { day, routine, decision, log: [{ day, routine, decision }] }.
static func count_action(state: Dictionary, data: Dictionary, farm, cmd) -> void:
	var kind: Variant = action_kind(data, cmd)
	if kind == null:
		return
	var day := GameTime.day_of(state.time.minute, data)
	if farm.get("actions") == null:
		farm["actions"] = {"day": day, "routine": 0.0, "decision": 0.0, "log": []}
	var a: Dictionary = farm.actions
	if not J.eq(a.day, day):
		a.log.append({"day": a.day, "routine": a.routine, "decision": a.decision})
		if a.log.size() > data.automation.routine.historyDays:
			a.log.pop_front()
		a.day = day
		a.routine = 0.0
		a.decision = 0.0
	a[kind] += 1.0
	var year := J.str(GameTime.calendar_of(state.time.minute, data).year)
	if a.get("byYear") == null:
		a["byYear"] = {}
	if a.byYear.get(year) == null:
		a.byYear[year] = {"routine": 0.0, "decision": 0.0, "days": 0.0, "lastDay": null}
	var y: Dictionary = a.byYear[year]
	y[kind] += 1.0
	if kind == "routine":
		# które czynności są najczęstszą rutyną (raport balansu: npm run sim -- --start all)
		if y.get("types") == null:
			y["types"] = {}
		var t: String = J.str(cmd.type)
		y.types[t] = J.nz(y.types.get(t), 0.0) + 1.0
	if not J.eq(y.get("lastDay"), day):
		y.days += 1.0
		y.lastDay = day


## Udział rutyny w akcjach z ostatnich dni (lub z podanego zakresu dni).
static func routine_share(farm, from_day = null, to_day = null) -> Dictionary:
	if from_day == null:
		from_day = -INF
	if to_day == null:
		to_day = INF
	var a: Variant = farm.get("actions")
	if a == null:
		return {"routine": 0.0, "decision": 0.0, "share": 0.0, "days": 0.0}
	var all_rows: Array = a.log.duplicate()
	all_rows.append({"day": a.day, "routine": a.routine, "decision": a.decision})
	var rows: Array = []
	for r in all_rows:
		if r.day >= from_day and r.day <= to_day:
			rows.append(r)
	var routine := 0.0
	for r in rows:
		routine = routine + r.routine
	var decision := 0.0
	for r in rows:
		decision = decision + r.decision
	var share := _r3(routine / (routine + decision)) if routine + decision != 0.0 else 0.0
	return {"routine": routine, "decision": decision, "share": share, "days": float(rows.size())}
