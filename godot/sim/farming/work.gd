class_name Work
extends RefCounted
## Kolejka prac polowych – odpowiednik src/sim/farming/work.js.
## Gracz (i bot) zleca prace przez polecenie fieldWork / mow – trafiają do kolejki.
## Pracują: gospodarz (zawsze, ręcznie albo ciągnikiem) i pomocnicy z grafikiem „pole”.
## Ręcznie wolno, ciągnikiem szybko (paliwo, zużycie, awarie). Prace idą tylko w godzinach pracy
## i nie zimą. Widok czyta zadania „running” (kto, gdzie, postęp) i odgrywa orkę / jazdę ciągnika.


static func _arr(v: Variant) -> Array:
	return v if v != null else []


static func create_work_state() -> Dictionary:
	return {"queue": [], "nextId": 1.0}


## Narzędzie potrzebne do pracy maszynowej (null = brak takiej możliwości).
static func machine_tool(data: Dictionary, action, bed) -> Variant:
	var w: Dictionary = data.machines.work[action]
	if J.eq(action, "harvest") and bed != null and J.truthy(bed.get("crop")):
		var c: Variant = Fields.crop_def(data, bed.crop)
		if c != null and J.truthy(c.get("grain")):
			return w.get("grainTool")
	return w.get("tool")


## Czas pracy w minutach (bez prędkości pracownika).
static func work_duration(state: Dictionary, data: Dictionary, farm, action, method, target) -> Variant:
	var w: Dictionary = data.machines.work[action]
	if J.eq(action, "mow"):
		var area: float = J.nz(target.get("area"), 0.0)
		return maxf(20.0, J.round(area * (w.machinePerM2 if J.eq(method, "machine") else w.handPerM2)))
	if J.eq(method, "machine"):
		return w.machine
	# grządka 2×2 w ogródku: ułamek czasu pracy na zagonie
	var bed: Variant = target.get("bed")
	if bed != null and J.truthy(bed.get("garden")):
		# bez konewki podlewa się wiadrem – wolniej (crops.json → garden.noCanWaterFactor)
		var can := 1.0
		var upgrades: Variant = farm.get("upgrades") if farm != null else null
		var has_can: bool = upgrades != null and J.truthy(upgrades.get("wateringCan"))
		if J.eq(action, "water") and not has_can:
			can = J.nz(data.crops.garden.get("noCanWaterFactor"), 1.0)
		return maxf(4.0, J.round(w.hand * data.crops.garden.workFactor * can))
	if J.eq(action, "harvest") and bed != null and J.truthy(bed.get("crop")):
		var c: Variant = Fields.crop_def(data, bed.crop)
		if c != null and J.truthy(c.get("grain")):
			return w.grainHand
	return w.hand


static func bed_task(farm, bed_id) -> Variant:
	var work: Variant = farm.get("work")
	if work == null:
		return null
	for t in work.queue:
		if J.eq(t.get("bedId"), bed_id):
			return t
	return null


## Sprawdzenie, czy praca na zagonie jest możliwa (bez kolejki i kosztów). Zwraca kod błędu albo null.
static func check_bed_action(state: Dictionary, data: Dictionary, bed, action, opts: Dictionary = {}) -> Variant:
	var crop: Variant = opts.get("crop")
	if not J.truthy(bed):
		return "unknownBed"
	match action:
		"plow":
			if J.truthy(bed.get("crop")):
				return "bedHasCrop"
			return null
		"sow":
			if J.truthy(bed.get("crop")):
				return "bedHasCrop"
			if bed.soil != "plowed":
				return "needPlow"
			var c: Variant = Fields.crop_def(data, crop)
			if c == null:
				return "unknownCrop"
			if J.truthy(bed.get("garden")) and J.truthy(c.get("fieldOnly")):
				return "fieldOnlyCrop"
			if not Fields.can_sow(state, data, crop, state.time.minute, bed):
				return "wrongSeason"
			return null
		"water":
			if not J.truthy(bed.get("garden")):
				return "gardenOnly"
			if bed.moisture >= 0.9:
				return "wetEnough"
			return null
		"fertilize":
			if bed.fertility >= data.crops.bed.maxFertility - 0.05:
				return "fertileEnough"
			return null
		"weed":
			if bed.weeds < 0.05:
				return "noWeeds"
			return null
		"harvest":
			if not Fields.is_ready(bed):
				return "notReady"
			return null
	return "badCommand"


## Pracownicy dostępni w tej minucie: gospodarz + pomocnicy z grafikiem „pole”.
static func workers_now(state: Dictionary, data: Dictionary, farm) -> Array:
	var mod: float = GameTime.minute_of_day(state.time.minute, data)
	var h: float = mod / 60.0
	var out: Array = [{"id": "farmer", "field": 1.0, "machines": 1.0}]
	# etap 5.1: pomocnik z zadaniem „field” i polem albo ogródkiem w rewirze – w swoich godzinach pracy
	for helper in _arr(farm.get("helpers")):
		Helpers.normalize_helper(data, farm, helper)
		if not J.includes(helper.tasks, "field"):
			continue
		var in_rewir := false
		for id in helper.rewir:
			if J.eq(id, "field") or J.eq(id, "garden"):
				in_rewir = true
				break
		if not in_rewir:
			continue
		if not J.truthy(Helpers.helper_works_at(data, helper, h)):
			continue
		out.append({"id": helper.name, "field": helper.skills.field, "machines": helper.skills.machines, "helper": helper})
	return out


static func _target_of(state: Dictionary, farm, task) -> Dictionary:
	var owner: Variant = SimState.find_farm(state, task.targetFarmId) if J.truthy(task.get("targetFarmId")) else farm
	return {
		"owner": owner,
		"bed": Fields.find_bed(owner, task.bedId) if J.truthy(task.get("bedId")) else null,
		"meadow": Fields.find_meadow(owner, task.plotId) if J.truthy(task.get("plotId")) else null,
	}


## Zimą (ziemia zamarznięta) można pracować tylko w szklarni.
static func _workable(state: Dictionary, farm, t, in_hours: bool) -> bool:
	if in_hours:
		return true
	if not J.truthy(t.get("bedId")):
		return false
	var b: Variant = Fields.find_bed(_target_of(state, farm, t).owner, t.bedId)
	return b != null and J.truthy(b.get("cover"))


static func _has_running_machine(q: Array) -> bool:
	for t in q:
		if t.status == "running" and t.method == "machine":
			return true
	return false


## Co minutę: przydział prac i postęp.
static func work_minute(state: Dictionary, data: Dictionary, farm, events) -> void:
	var work: Variant = farm.get("work")
	var q: Variant = work.get("queue") if work != null else null
	var mod: float = GameTime.minute_of_day(state.time.minute, data)
	var wh: Array = data.machines.workHours
	var from_h: float = wh[0]
	var to_h: float = wh[1]
	var hours: bool = mod >= from_h * 60.0 and mod < to_h * 60.0
	var in_hours: bool = hours and Fields.can_work_fields(state, data)
	var machines: Variant = farm.get("machines")
	if machines != null and J.truthy(machines.get("tractor")):
		_tractor_minute(state, data, farm, in_hours)
	if q == null or q.size() == 0:
		return
	# zimą (ziemia zamarznięta) można pracować tylko w szklarni
	var workers: Array = workers_now(state, data, farm) if hours else []
	var present := {}
	for w in workers:
		present[w.id] = true
	# pracownik zszedł z pola – jego praca czeka
	for t in q:
		if t.status == "running" and (not present.has(t.worker) or not _workable(state, farm, t, in_hours)):
			if t.method == "machine":
				_stop_tractor_midway(state, data, farm, t)
			t.status = "queued"
			t.worker = null
	if not hours:
		return
	for w in workers:
		var busy := false
		for t in q:
			if t.status == "running" and J.eq(t.worker, w.id):
				busy = true
				break
		if busy:
			continue
		var machine_busy := _has_running_machine(q)
		for t in q:
			if t.status != "queued" or not _workable(state, farm, t, in_hours):
				continue
			if t.method == "machine":
				if machine_busy or not J.truthy(Machines.tractor_ready(state, farm)) or J.truthy(farm.machines.tractor.get("trip")):
					continue
				if w.id != "farmer" and w.machines < data.machines.machineSkillToDrive:
					continue
				if not J.truthy(t.get("fuelPaid")):
					var need: float = J.nz(t.get("fuel"), 0.0)
					if J.nz(farm.inventory.get("fuel"), 0.0) < need:
						if not J.truthy(t.get("blocked")):
							events.append({"type": "workBlocked", "farmId": farm.id, "reason": "noFuel", "action": t.action})
						t.blocked = "noFuel"
						continue
					farm.inventory.fuel = J.round((farm.inventory.fuel - need) * 10.0) / 10.0
					t.fuelPaid = true
					if J.truthy(Machines.roll_breakdown(state, data, farm)):
						t.blocked = "broken"
						events.append({"type": "tractorBroken", "farmId": farm.id, "action": t.action, "bedId": t.get("bedId")})
						continue
			t.blocked = null
			if t.method == "machine":
				_start_drive(state, data, farm, t)
			t.status = "running"
			t.worker = w.id
			if t.get("startedAt") == null:
				t.startedAt = state.time.minute
			events.append({"type": "workStarted", "farmId": farm.id, "taskId": t.id, "action": t.action, "method": t.method, "worker": w.id, "bedId": t.get("bedId"), "plotId": t.get("plotId"), "targetFarmId": J.nz(t.get("targetFarmId"), farm.id)})
			break
	# postęp
	for t in q.duplicate():
		if t.status != "running":
			continue
		var w: Variant = null
		for x in workers:
			if J.eq(x.id, t.worker):
				w = x
				break
		# ciągnik najpierw dojeżdża drogami na pole
		if t.method == "machine" and t.get("travelLeft") != null and t.travelLeft > 0.0:
			t.travelLeft -= 1.0
			continue
		var speed: float
		var helper: bool = J.truthy(w.get("helper"))
		if t.method == "machine":
			var td: Variant = Machines.tractor_def(data, farm)
			var tspeed: float = J.nz(td.get("speed") if td != null else null, 1.0)
			speed = tspeed * (0.8 + 0.4 * w.machines if helper else 1.0)
		else:
			speed = Params.param(data, farm, "handWorkSpeed", 1.0) * (0.6 + 0.8 * w.field if helper else 1.0)
		t.left = maxf(0.0, t.left - speed)
		if t.left <= 0.0:
			finish_task(state, data, farm, t, w, events)


static func finish_task(state: Dictionary, data: Dictionary, farm, t, w, events) -> void:
	farm.work.queue = farm.work.queue.filter(func(x): return not is_same(x, t))
	var machines: Variant = farm.get("machines")
	if t.method == "machine" and machines != null and J.truthy(machines.get("tractor")) and t.get("travel") != null:
		# ciągnik zostaje na końcu „wężyka” – stąd pojedzie do następnej pracy albo wróci na podwórko
		var area: Variant = NavSites.work_area(data, _target_of(state, farm, t).owner, t)
		if J.truthy(area):
			var end: Variant = NavSites.serpentine_path(area).back()
			farm.machines.tractor.at = {"plotId": area.plotId, "x": end.x, "z": end.z}
	_finish_task_effect(state, data, farm, t, w, events)
	if J.truthy(t.get("service")):
		Orders.service_task_done(state, data, farm, t.service, events)


static func _finish_task_effect(state: Dictionary, data: Dictionary, farm, t, w, events) -> void:
	var tg := _target_of(state, farm, t)
	var owner: Variant = tg.owner
	var bed: Variant = tg.bed
	var meadow: Variant = tg.meadow
	var w_helper: Variant = w.get("helper") if w != null else null
	if J.truthy(w_helper):
		var area_k := "machines" if t.method == "machine" else "field"
		w_helper.skills[area_k] = minf(1.0, J.round((w_helper.skills[area_k] + data.balance.helper.skillPerTask * 3.0) * 1000.0) / 1000.0)
	var base := {"type": "fieldWorkDone", "farmId": farm.id, "targetFarmId": owner.id, "action": t.action, "method": t.method, "bedId": t.get("bedId"), "plotId": t.get("plotId"), "taskId": t.id, "byHelper": J.truthy(w_helper)}
	if t.action == "mow":
		if not J.truthy(meadow):
			return
		var ok: Dictionary = Fields.can_mow(state, data, owner, meadow)
		if not ok.ok and not J.eq(ok.get("reason"), "mownEnough"):
			events.append(J.merged(base, {"failed": ok.get("reason")}))
			return
		var bales: float = Fields.mow_yield(state, data, owner, meadow)
		var rainy: bool = J.truthy(Weather.is_rainy(data, Weather.today_weather(state).type))
		if rainy:
			bales = floorf(bales * (1.0 - data.crops.meadow.rainLoss))
		meadow.grass = 0.05
		meadow.cuts = J.nz(meadow.get("cuts"), 0.0) + 1.0
		var res: Variant = Storage.store_harvest(state, data, owner, "hay", bales)
		owner.stats.hayMown = J.nz(owner.stats.get("hayMown"), 0.0) + bales
		Stats.record_stat(state, data, owner, "hayMown", bales)
		Progression.add_xp(data, owner, "hayMown", 1.0, events)
		Progression.mark_first(data, owner, "mow", events)
		events.append(J.merged(J.merged(base, {"item": "hay", "qty": bales, "rainy": rainy}), res))
		return
	if not J.truthy(bed):
		return
	var err: Variant = check_bed_action(state, data, bed, t.action, {"crop": t.get("crop")})
	# siew opłacony przy zleceniu – przy błędzie (np. zmieniła się pora roku) zwracamy nasiona
	if J.truthy(err) and not (t.action == "fertilize" and J.eq(err, "fertileEnough")):
		if J.truthy(t.get("paid")):
			Economy.add_cash(farm, t.paid)
		if t.action == "fertilize" and J.truthy(t.get("fert")):
			farm.inventory[t.fert] = J.nz(farm.inventory.get(t.fert), 0.0) + 1.0
		events.append(J.merged(base, {"failed": err}))
		return
	Progression.add_xp(data, farm, "fieldWork", 1.0, events)
	match t.action:
		"plow":
			Fields.plow_bed(bed)
			Progression.mark_first(data, farm, "plowBed", events)
			events.append(base)
		"sow":
			Fields.sow_bed(state, data, bed, t.crop)
			Progression.add_xp(data, owner, "bedSown", 1.0, events)
			Progression.mark_first(data, owner, "sowBed", events)
			Stats.record_stat(state, data, owner, "bedsSown")
			events.append(J.merged(base, {"crop": t.crop}))
		"fertilize":
			Fields.fertilize_bed(state, data, bed, t.fert)
			Progression.mark_first(data, owner, "fertilize", events)
			events.append(J.merged(base, {"fert": t.fert}))
		"weed":
			Fields.weed_bed(bed)
			events.append(base)
		"water":
			bed.moisture = 1.0
			events.append(base)
		"harvest":
			var crop: Variant = bed.crop
			var out: Dictionary = Fields.harvest_bed(state, data, owner, bed)
			var res: Variant = Storage.store_harvest(state, data, owner, out.item, out.qty, {"weights": out.get("weights")})
			owner.stats.harvests = J.nz(owner.stats.get("harvests"), 0.0) + 1.0
			if J.eq(crop, "potato"):
				owner.stats.potatoesHarvested = J.nz(owner.stats.get("potatoesHarvested"), 0.0) + out.qty
			if J.truthy(bed.get("garden")) and not J.truthy(bed.get("patch")):
				owner.stats.gardenKg = J.nz(owner.stats.get("gardenKg"), 0.0) + out.qty
			if owner.stats.get("cropUnits") == null:
				owner.stats.cropUnits = {}
			owner.stats.cropUnits[out.item] = J.nz(owner.stats.cropUnits.get(out.item), 0.0) + out.qty
			Stats.record_stat(state, data, owner, "harvests")
			Stats.record_stat(state, data, owner, "harvest_" + J.str(out.item), out.qty)
			Stats.record_best(state, data, owner, "bestBed_" + J.str(crop), out.qty, Fields.crop_def(data, crop).name)
			var weights: Variant = out.get("weights")
			if weights != null and weights.size() > 0:
				Stats.record_best(state, data, owner, "biggestPumpkin", J.max_of(weights), "dynia")
			Progression.add_xp(data, owner, "bedHarvested", 1.0, events)
			Progression.mark_first(data, owner, "harvest", events)
			events.append(J.merged(J.merged(base, {"crop": crop, "item": out.item, "qty": out.qty}), res))


## Tworzy zadanie w kolejce.
static func enqueue_task(state: Dictionary, data: Dictionary, farm, opts: Dictionary) -> Dictionary:
	var action: Variant = opts.get("action")
	var method: Variant = opts.get("method")
	var area: float = J.nz(opts.get("area"), 0.0)
	var bed: Variant = opts.get("bed")
	var duration: Variant = work_duration(state, data, farm, action, method, {"bed": bed, "area": area})
	var w: Dictionary = data.machines.work[action]
	var fuel: Variant = 0.0
	if J.eq(method, "machine"):
		fuel = Machines.fuel_need(data, farm, area * w.fuelPerM2 if J.eq(action, "mow") else w.fuel)
	var task := {
		"id": "w" + J.str(farm.work.nextId), "action": action, "method": method,
		"bedId": opts.get("bedId"), "plotId": opts.get("plotId"), "crop": opts.get("crop"), "fert": opts.get("fert"),
		"targetFarmId": opts.get("targetFarmId"), "service": opts.get("service"), "paid": J.nz(opts.get("paid"), 0.0),
		"duration": duration, "left": duration, "fuel": fuel, "fuelPaid": false, "status": "queued", "worker": null, "startedAt": null, "blocked": null,
	}
	farm.work.nextId += 1.0
	farm.work.queue.append(task)
	return task


# ---------- dojazd ciągnika ----------
## Prędkość jazdy ciągnika drogą (m na minutę gry).
static func drive_speed(data: Dictionary, farm) -> float:
	var td: Variant = Machines.tractor_def(data, farm)
	return data.machines.travel.speed * J.nz(td.get("speed") if td != null else null, 1.0)


## Gdzie stoi ciągnik (podwórko, gdy nie wiadomo).
static func tractor_at(state: Dictionary, data: Dictionary, farm) -> Variant:
	var at: Variant = farm.machines.tractor.get("at")
	return at if at != null else NavSites.park_spot(state, data, farm)


## Trasa dojazdu do pracy (ta sama w widoku): z miejsca postoju na początek „wężyka”.
static func drive_route(state: Dictionary, data: Dictionary, farm, t, from = null) -> Variant:
	if from == null:
		from = t.get("from")
	var owner: Variant = _target_of(state, farm, t).owner
	var area: Variant = NavSites.work_area(data, owner, t)
	if not J.truthy(area) or not J.truthy(from):
		return null
	var start: Variant = NavSites.serpentine_path(area)[0]
	var bed_id: Variant = area.get("bedId")
	return NavRoutes.measured_route(state, data, from, {"plotId": area.plotId, "x": start.x, "z": start.z}, {"mode": "vehicle", "ignore": [bed_id] if J.truthy(bed_id) else []})


static func _start_drive(state: Dictionary, data: Dictionary, farm, t) -> void:
	if t.get("travel") != null:
		return
	t.from = tractor_at(state, data, farm)
	var r: Variant = drive_route(state, data, farm, t)
	t.travel = maxf(1.0, ceilf(NavRoutes.route_minutes(r.m, drive_speed(data, farm)))) if J.truthy(r) else 1.0
	t.travelLeft = t.travel


## Przerwana praca: ciągnik zostaje tam, gdzie dojechał; dojazd policzy się od nowa.
static func _stop_tractor_midway(state: Dictionary, data: Dictionary, farm, t) -> void:
	var tr: Dictionary = farm.machines.tractor
	var travel: Variant = t.get("travel")
	var travel_left: Variant = t.get("travelLeft")
	if J.truthy(travel) and travel_left != null and travel_left > 0.0:
		var r: Variant = drive_route(state, data, farm, t)
		if J.truthy(r):
			var p: Variant = NavGeom.point_at(r.m, (travel - travel_left) / travel)
			tr.at = {"x": J.round(p.x * 100.0) / 100.0, "z": J.round(p.z * 100.0) / 100.0}
	elif J.truthy(travel):
		var area: Variant = NavSites.work_area(data, _target_of(state, farm, t).owner, t)
		if J.truthy(area):
			var path: Variant = NavGeom.measure(NavSites.serpentine_path(area))
			var p: Variant = NavGeom.point_at(path, 1.0 - t.left / maxf(1.0, t.duration), false)
			tr.at = {"plotId": area.plotId, "x": J.round(p.x * 100.0) / 100.0, "z": J.round(p.z * 100.0) / 100.0}
	t.travel = null
	t.travelLeft = 0.0


## Powrót ciągnika na podwórko, gdy nie ma już pracy (albo po godzinach).
static func _tractor_minute(state: Dictionary, data: Dictionary, farm, in_hours: bool) -> void:
	var tr: Dictionary = farm.machines.tractor
	var now: float = state.time.minute
	if J.truthy(tr.get("trip")):
		if now >= tr.trip.end:
			tr.at = null
			tr.trip = null
		return
	if not J.truthy(tr.get("at")) or not J.truthy(Machines.tractor_ready(state, farm)):
		return
	var work: Variant = farm.get("work")
	var q: Array = _arr(work.get("queue") if work != null else null)
	if _has_running_machine(q):
		return
	var waiting := false
	if in_hours:
		for t in q:
			if t.status == "queued" and t.method == "machine" and not J.truthy(t.get("blocked")):
				waiting = true
				break
	if waiting:
		return
	var home: Variant = NavSites.park_spot(state, data, farm)
	if J.eq(tr.at.get("plotId"), home.get("plotId")) and J.hypot(tr.at.x - home.x, tr.at.z - home.z) < 0.5:
		tr.at = null
		return
	var r: Variant = NavRoutes.measured_route(state, data, tr.at, home, {"mode": "vehicle"})
	var minutes := maxf(1.0, ceilf(NavRoutes.route_minutes(r.m, drive_speed(data, farm))))
	tr.trip = {"from": tr.at, "to": home, "start": now, "end": now + minutes}
