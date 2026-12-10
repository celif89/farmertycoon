class_name FarmTick
extends RefCounted
## Etap 4 w pętli symulacji – odpowiednik src/sim/farming/tick.js.
## Co dzieje się o północy i co minutę na polu, łące, w oborze i chlewiku. Wołane z rules.gd.


## Czy gospodarstwo ma ubezpieczenie upraw na bieżącą porę roku.
static func is_insured(state: Dictionary, data: Dictionary, farm) -> bool:
	var cal := GameTime.calendar_of(state.time.minute, data)
	return J.eq(farm.get("insurance"), J.str(cal.year) + "-" + J.str(cal.seasonIndex))


## Wartość zagonów (oczekiwany plon × cena szybkiej sprzedaży) – do wypłaty odszkodowania.
static func _beds_value(state: Dictionary, data: Dictionary, farm, beds: Array) -> float:
	var v := 0.0
	for bed in beds:
		if not J.truthy(bed.get("crop")):
			continue
		var c: Variant = Fields.crop_def(data, bed.crop)
		var full: float = Fields.expected_yield(state, data, farm, J.merged(bed, {"growth": 1.0, "damage": 0.0}))
		v += full * Storage.quick_sale_price(state, data, c.item)
	return v


static func _frost_filter(data: Dictionary, bed) -> bool:
	return not J.truthy(Fields.crop_def(data, bed.crop).get("winterHardy")) and bed.growth < data.crops.bed.frostMaxGrowth


static func _hail_filter(data: Dictionary, bed) -> bool:
	return bed.growth >= data.crops.bed.hailMinGrowth


## Szkoda pogodowa na polach (przymrozek, grad). Ubezpieczony gospodarz dostaje część strat.
## Zwraca zdarzenie albo null.
static func weather_damage(state: Dictionary, data: Dictionary, farm, kind) -> Variant:
	var B: Dictionary = data.crops.bed
	var filters := {
		"frost": func(bed): return _frost_filter(data, bed),
		"hail": func(bed): return _hail_filter(data, bed),
	}
	var ranges := {"frost": B.frostDamage, "hail": B.hailDamage}
	var before := {}
	var beds: Variant = farm.get("beds")
	for b in (beds if beds != null else []):
		before[b.id] = b.damage
	var res: Dictionary = Fields.damage_beds(state, data, farm, ranges[kind], filters[kind], "frostDamage" if kind == "frost" else null)
	if res.beds.size() == 0:
		return null
	var lost_value := 0.0
	for id in res.beds:
		var bed: Variant = Fields.find_bed(farm, id)
		var share: float = bed.damage - J.nz(before.get(id), 0.0)
		lost_value += share * _beds_value(state, data, farm, [bed.duplicate()])
	var payout := 0.0
	if is_insured(state, data, farm) and J.includes(data.weather.insurance.covers, kind):
		payout = Economy.round_money(lost_value * data.weather.insurance.payout)
		if payout > 0.0:
			Economy.earn(farm, payout, "insurance")
	return {"type": "weatherDamage", "farmId": farm.id, "kind": kind, "beds": res.beds, "lost": res.lost, "lostValue": Economy.round_money(lost_value), "payout": payout}


## O północy (po kurach i pomocnikach).
static func farming_midnight(state: Dictionary, data: Dictionary, events) -> void:
	var yesterday: Variant = state.weather.get("today")
	Weather.weather_midnight(state, data, events)
	Town.town_midnight(state, data)
	var y_type: Variant = yesterday.get("type") if yesterday != null else null
	var rainy: bool = J.truthy(Weather.is_rainy(data, y_type))
	for farm in state.farms:
		if J.truthy(farm.get("bankrupt")):
			continue
		# susza: ubezpieczenie wypłaca za każdy suchy dzień na zagonach
		if J.eq(y_type, "drought"):
			var any_crop := false
			var beds: Variant = farm.get("beds")
			for b in (beds if beds != null else []):
				if J.truthy(b.get("crop")):
					any_crop = true
					break
			if any_crop and is_insured(state, data, farm) and J.includes(data.weather.insurance.covers, "drought"):
				var dry: Array = farm.beds.filter(func(b): return J.truthy(b.get("crop")) and b.moisture + data.weather.types.drought.moisture < data.crops.bed.dryThreshold)
				var payout: float = Economy.round_money(_beds_value(state, data, farm, dry) * data.crops.bed.dryDayLoss * data.weather.insurance.payout)
				if payout > 0.0:
					Economy.earn(farm, payout, "insurance")
					events.append({"type": "insurancePaid", "farmId": farm.id, "kind": "drought", "payout": payout})
		Fields.beds_midnight(state, data, farm, yesterday, events)
		Fields.meadows_midnight(state, data, farm)
		Livestock.livestock_midnight(state, data, farm, events)
		# etap 5: króliki, sad, pasieka (po zagonach – kwitnienie), ślimaki po deszczu
		Rabbits.rabbits_midnight(state, data, farm, events)
		Orchard.orchard_midnight(state, data, farm, events)
		Apiary.apiary_midnight(state, data, farm, events, yesterday)
		Village.slugs_midnight(state, data, farm, yesterday, events)
		Storage.storage_midnight(state, data, farm, {"rainy": rainy})


## Co minutę: prace polowe, mleko, wóz ze zlewni, przymrozek i grad, wynajęty kombajn.
static func farming_minute(state: Dictionary, data: Dictionary, events, mod) -> void:
	for farm in state.farms:
		if J.truthy(farm.get("bankrupt")):
			continue
		Work.work_minute(state, data, farm, events)
		Herd.herd_minute(state, data, farm, events)
		Village.scraps_minute(state, data, farm, events)
		Village.stand_minute(state, data, farm, events)
		Apiary.apiary_minute(state, data, farm, events)
		var milk: Variant = farm.get("milk")
		if fmod(mod, 60.0) == 0.0 and milk != null and milk.size() > 0:
			var lost: float = Livestock.spoil_milk(state, data, farm)
			if lost > 0.0:
				events.append({"type": "milkSpoiled", "farmId": farm.id, "liters": lost})
	if mod == J.round(data.town.dairy.truckHour * 60.0):
		Town.dairy_truck(state, data, events)
	var w: Variant = Weather.today_weather(state)
	if (J.eq(w.get("type"), "frost") and mod == 5.0 * 60.0) or (J.truthy(w.get("hail")) and mod == 15.0 * 60.0):
		var kind := "frost" if J.eq(w.get("type"), "frost") else "hail"
		for farm in state.farms:
			var fb: Variant = farm.get("beds")
			if J.truthy(farm.get("bankrupt")) or fb == null or fb.size() == 0:
				continue
			var e: Variant = weather_damage(state, data, farm, kind)
			if e != null:
				events.append(e)
	if mod == data.machines.combineRental.hour * 60.0:
		var day: float = GameTime.calendar_of(state.time.minute, data).day
		for farm in state.farms:
			var machines: Variant = farm.get("machines")
			var r: Variant = machines.get("combineRental") if machines != null else null
			if not J.truthy(r) or not J.eq(r.get("day"), day):
				continue
			farm.machines.combineRental = null
			var done := 0.0
			for id in r.beds:
				var bed: Variant = Fields.find_bed(farm, id)
				if bed == null or not Fields.is_ready(bed):
					continue
				# jeśli zagon czekał w kolejce na żniwa ręczne – kombajn je przejmuje
				farm.work.queue = farm.work.queue.filter(func(t): return not J.eq(t.get("bedId"), id))
				var t: Dictionary = Work.enqueue_task(state, data, farm, {"action": "harvest", "method": "machine", "bedId": id, "bed": bed})
				Work.finish_task(state, data, farm, t, null, events)
				done += 1.0
			events.append({"type": "combineDone", "farmId": farm.id, "beds": done})
