class_name Events
extends RefCounted
## System zdarzeń losowych – odpowiednik src/sim/events/index.js.
## System zdarzeń losowych. Definicje (szanse, teksty, parametry) – src/data/events.json.
## Zdarzenie dotyczy jednego gospodarstwa (scope: farm) albo całej wsi (scope: village).
## Przebieg: o północy losujemy → (zapowiedź dzień wcześniej) → o ustalonej godzinie zdarzenie
## się dzieje → jeśli wymaga decyzji, trafia do state.events.active aż do wyboru albo wygaśnięcia.


static func _mpd(data: Dictionary) -> float:
	return data.balance.time.minutesPerDay


## Podstawia {klucze} w tekście. (Liczby zamieniamy jak String(x) w JS: 5 → „5”, nie „5.0”.)
static func fill_text(text, vars) -> String:
	var v2 := {}
	for k in vars:
		var v: Variant = vars[k]
		v2[String(k)] = null if v == null else J.str(v)
	return J.fill_text(text, v2)


static func _farm_gen(farm) -> String:
	return "twojego gospodarstwa" if farm.ownerType == "player" else J.replace_first(farm.name, "Gospodarstwo", "gospodarstwa")


static func _log(state: Dictionary, data: Dictionary, entry) -> void:
	state.events.log.append(J.merged({"day": GameTime.day_of(state.time.minute, data)}, entry))
	while state.events.log.size() > 40:
		state.events.log.pop_front()


## JS: alreadyPending(state, defId, farmId) – bez farmId (undefined) pasuje każde gospodarstwo: any_farm = true.
static func _already_pending(state: Dictionary, def_id, farm_id = null, any_farm := true) -> bool:
	for e in state.events.scheduled:
		if J.eq(e.defId, def_id) and (any_farm or J.eq(e.get("farmId"), farm_id)):
			return true
	for e in state.events.active:
		if J.eq(e.defId, def_id) and (any_farm or J.eq(e.get("farmId"), farm_id)):
			return true
	return false


static func _has_cows(farm) -> bool:
	for a in J.nz(farm.get("livestock"), []):
		if a.species == "cow" and a.role == "cow":
			return true
	return false


static func _grain_ready(data: Dictionary, farm) -> Array:
	var out: Array = []
	for b in J.nz(farm.get("beds"), []):
		if J.truthy(b.get("crop")) and J.truthy(Fields.crop_def(data, b.crop).get("grain")) and b.growth >= 0.9:
			out.append(b)
	return out


static func _drought_beds(_state: Dictionary, farm) -> Array:
	var out: Array = []
	for b in J.nz(farm.get("beds"), []):
		if J.truthy(b.get("crop")) and b.growth < 1.0 and b.moisture < 0.35:
			out.append(b)
	return out


static func _adult_hens(farm) -> Array:
	var out: Array = []
	for a in farm.animals:
		if a.stage == "adult" and a.sex == "hen":
			out.append(a)
	return out


static func _has_adult(farm) -> bool:
	for a in farm.animals:
		if a.stage == "adult":
			return true
	return false


## Warunki zdarzeń etapu 4 (events.json → requires).
static func _requirement_met(state: Dictionary, data: Dictionary, def, farm) -> bool:
	var req: Variant = def.get("requires")
	if not def.has("requires"):
		return true
	match req:
		"cows":
			return _has_cows(farm)
		"anyCows":
			for f in state.farms:
				if not J.truthy(f.get("bankrupt")) and _has_cows(f):
					return true
			return false
		"rootCrops":
			for b in J.nz(farm.get("beds"), []):
				if J.truthy(b.get("crop")) and J.includes(def.params.crops, b.crop) and b.growth >= 0.3:
					return true
			return false
		"drought":
			var w: Variant = state.get("weather")
			var today: Variant = w.get("today") if w != null else null
			var type: Variant = today.get("type") if today != null else null
			return J.eq(type, "drought") and _drought_beds(state, farm).size() > 0
		"harvestTractor":
			return J.truthy(Machines.has_tractor(farm)) and not J.truthy(farm.machines.tractor.get("broken")) and _grain_ready(data, farm).size() > 0
	return J.truthy(J.nz(BranchEvents.branch_requirement(state, data, def, farm), false))


## Szansa zdarzenia dla gospodarstwa (z umiejętnościami, ulepszeniami i poziomem trudności).
static func _farm_chance(state: Dictionary, data: Dictionary, def, def_id, farm) -> float:
	var c: float = def.chance * Params.difficulty_param(state, "eventFrequency")
	if not _requirement_met(state, data, def, farm):
		return 0.0
	var now: float = state.time.minute
	if def_id == "boars" and J.truthy(Machines.has_tool(farm, "electricFence")):
		c *= def.params.fenceFactor
	if def_id == "flies":
		for b in J.nz(farm.get("buildings"), []):
			if b.type == "cowshed" and J.nz(b.get("dirt"), 0.0) > 0.5:
				c *= def.params.dirtyFactor
				break
		if J.truthy(Machines.has_tool(farm, "ventilation")):
			c *= def.params.ventilationFactor
		var fu: Variant = farm.get("fliesUntil")
		if fu != null and fu > now:
			c = 0.0
	if def_id == "drought":
		c = def.chance # susza to pogoda – poziom trudności jej nie zmienia
	if def_id == "fox":
		c = Params.param(data, farm, "foxChance", c)
		if J.truthy(farm.upgrades.get("fenceUpgrade")):
			c *= def.params.fenceFactor
		if not _has_adult(farm):
			c = 0.0
	if def_id == "disease":
		c = Params.param(data, farm, "diseaseChance", c)
		# zaniedbane (głodne) stado i brudny kurnik chorują częściej, rasy odporne – rzadziej
		for a in farm.animals:
			var hd: Variant = a.get("hungryDays")
			if hd != null and hd > 0.0:
				c *= data.events.defs.disease.params.hungryFactor
				break
		for co in farm.coops:
			if J.truthy(Animals.is_coop_dirty(data, co)):
				c *= data.balance.coopCare.dirtyDiseaseFactor
				break
		var adults: Array = farm.animals.filter(func(a): return a.stage == "adult")
		if adults.size() > 0:
			var sum := 0.0
			for a in adults:
				sum += Breeds.breed_def(data, a.breed).health
			c /= sum / float(adults.size())
		var vu: Variant = farm.get("vaccinatedUntil")
		var sick: bool = vu != null and vu > now
		if not sick:
			for co in farm.coops:
				if J.truthy(Animals.is_coop_sick(co, now)):
					sick = true
					break
		if sick:
			c = 0.0
	if def_id == "roofHen" and (_already_pending(state, "roofHen") or _adult_hens(farm).size() == 0):
		c = 0.0
	if (def_id == "kidsVisit" or def_id == "doubleYolk") and _adult_hens(farm).size() == 0:
		c = 0.0
	return BranchEvents.branch_chance(state, data, def_id, farm, c)


static func _schedule(state: Dictionary, data: Dictionary, def_id, farm_id, opts: Dictionary, events) -> Dictionary:
	var forewarn: Variant = opts.get("forewarn")
	var fire_at: float = opts.fireAt
	var extra: Variant = opts.get("extra", {})
	var def: Dictionary = data.events.defs[def_id]
	var item := J.merged({"id": "ev" + J.str(state.events.nextEventId), "defId": def_id, "farmId": farm_id, "fireAt": fire_at, "forewarned": false}, extra)
	state.events.nextEventId += 1.0
	state.events.scheduled.append(item)
	if J.truthy(def.get("festival")):
		state.events["festivalDay"] = GameTime.day_of(fire_at, data)
	var fw: bool = J.eq(def.get("forewarn"), "always") or (J.truthy(def.get("forewarn")) and J.truthy(forewarn) and SimRng.random(state) < Params.difficulty_param(state, "forewarnChance"))
	if fw and J.truthy(def.texts.get("forewarn")):
		item["forewarned"] = true
		var farm: Variant = SimState.find_farm(state, farm_id) if J.truthy(farm_id) else null
		var owner: Variant = SimRng.pick(state, ["Sołtys", "Pan Mietek", "Babcia Jadzia", "Listonosz"])
		var text := fill_text(def.texts.forewarn, {"owner": owner, "farmGen": _farm_gen(farm) if farm != null else "wsi"})
		var rumors: Array = J.nz(state.events.get("rumors"), []).duplicate()
		rumors.append({"text": text, "untilDay": GameTime.day_of(fire_at, data)})
		state.events["rumors"] = rumors
		events.append({"type": "eventForewarned", "defId": def_id, "farmId": farm_id, "title": def.get("title"), "icon": def.get("icon"), "text": text, "eventId": item.id})
	return item


## O północy: losowanie nowych zdarzeń i rozprzestrzenianie choroby.
static func events_midnight(state: Dictionary, data: Dictionary, events) -> void:
	var cal: Dictionary = GameTime.calendar_of(state.time.minute, data)
	var today: float = cal.day
	state.events["rumors"] = J.nz(state.events.get("rumors"), []).filter(func(r): return r.untilDay >= today)
	var fd: Variant = state.events.get("festivalDay")
	if J.truthy(fd) and fd < today:
		state.events["festivalDay"] = 0.0
	for entry in J.entries(data.events.defs):
		var def_id: String = entry[0]
		var def: Dictionary = entry[1]
		if today < J.nz(def.get("minDay"), 0.0):
			continue
		var fire_day: float = today + 1.0 if J.truthy(def.get("forewarn")) else today
		# pora roku liczy się w dniu, w którym zdarzenie NASTĄPI (zapowiedź może być jeszcze w poprzedniej porze)
		var fire_season: Variant = GameTime.calendar_of(GameTime.day_start_minute(fire_day, data), data).season.id
		if J.truthy(def.get("seasons")) and not J.includes(def.seasons, fire_season):
			continue
		var fire_at: float = GameTime.day_start_minute(fire_day, data) + J.round(J.num(def.get("hour")) * 60.0) if def.has("hour") else NAN
		# święta (dożynki) – zawsze w swoim dniu kalendarza
		if J.truthy(def.get("holiday")):
			var ch: Variant = def.get("chance")
			if not (ch != null and ch > 0.0):
				continue # wyłączone (np. w testach)
			var fire_cal: Dictionary = GameTime.calendar_of(GameTime.day_start_minute(fire_day, data), data)
			var hol: Variant = fire_cal.get("holiday")
			if J.eq(hol.get("id") if hol != null else null, def.holiday) and not _already_pending(state, def_id):
				_schedule(state, data, def_id, null, {"forewarn": true, "fireAt": fire_at}, events)
			continue
		if def.get("scope") == "village":
			if not _requirement_met(state, data, def, null):
				continue
			if _already_pending(state, def_id):
				continue
			if SimRng.random(state) < def.chance * Params.difficulty_param(state, "eventFrequency"):
				_schedule(state, data, def_id, null, {"forewarn": true, "fireAt": fire_at}, events)
		else:
			for farm in state.farms:
				if J.truthy(farm.get("bankrupt")) or _already_pending(state, def_id, farm.id, false):
					continue
				if SimRng.random(state) < _farm_chance(state, data, def, def_id, farm):
					_schedule(state, data, def_id, farm.id, {"forewarn": true, "fireAt": fire_at}, events)
	# choroba przenosi się na inne gospodarstwa
	var now: float = state.time.minute
	var spread: float = data.events.defs.disease.params.spreadChance
	var sick_farms: Array = []
	for f in state.farms:
		for c in f.coops:
			if J.truthy(Animals.is_coop_sick(c, now)):
				sick_farms.append(f)
				break
	if sick_farms.size() > 0:
		for farm in state.farms:
			if J.includes(sick_farms, farm) or J.truthy(farm.get("bankrupt")) or _already_pending(state, "disease", farm.id, false):
				continue
			var vu: Variant = farm.get("vaccinatedUntil")
			if vu != null and vu > now:
				continue
			if SimRng.random(state) < Params.param(data, farm, "diseaseChance", spread):
				_schedule(state, data, "disease", farm.id, {"forewarn": false, "fireAt": GameTime.day_start_minute(today, data) + 8.0 * 60.0, "extra": {"spread": true}}, events)


## Co minutę: odpalanie zaplanowanych zdarzeń, wygasanie, decyzje botów.
static func events_minute(state: Dictionary, data: Dictionary, events, ai_decide) -> void:
	var now: float = state.time.minute
	var due: Array = state.events.scheduled.filter(func(e): return e.fireAt <= now)
	if due.size() > 0:
		state.events["scheduled"] = state.events.scheduled.filter(func(e): return e.fireAt > now)
		var season: Variant = GameTime.calendar_of(now, data).season.id
		for item in due:
			var def: Variant = data.events.defs.get(item.defId)
			# zabezpieczenie: nigdy nie odpalamy zdarzenia poza jego porą roku
			if def != null and J.truthy(def.get("seasons")) and not J.includes(def.seasons, season):
				continue
			_fire(state, data, item, events, ai_decide)
	for act in state.events.active.duplicate():
		if act.defId == "festival" and not J.truthy(act.get("contestDone")) and now >= act.contestAt:
			_run_contest(state, data, act, events)
		if act.defId == "dozynki" and not J.truthy(act.get("contestDone")) and now >= act.contestAt:
			_run_harvest_contests(state, data, act, events)
		BranchEvents.branch_minute(state, data, act, events, _log)
		if not J.includes(state.events.active, act):
			continue
		if act.defId == "roofHen" and not J.truthy(act.get("aiChecked")) and now >= act.aiRescueAt:
			act["aiChecked"] = true
			var farm: Variant = SimState.find_farm(state, act.farmId)
			if farm != null and farm.get("ownerType") == "ai":
				var profile: Variant = data.ai.profiles.get(farm.get("profile"))
				var rc: Variant = profile.get("roofRescueChance") if profile != null else null
				if SimRng.random(state) < J.nz(rc, 0.5):
					resolve_event(state, data, farm, act.id, "rescue", events)
		var exp_at: Variant = act.get("expiresAt")
		if J.truthy(exp_at) and now >= exp_at and J.includes(state.events.active, act):
			_expire(state, data, act, events)


## Natychmiastowe wywołanie zdarzenia (panel testowy F9).
static func force_event(state: Dictionary, data: Dictionary, def_id = null, farm_id = null, events = []) -> Variant:
	var def: Dictionary = data.events.defs[def_id]
	var fid: Variant = null
	if def.get("scope") != "village":
		fid = farm_id if farm_id != null else SimState.player_farm(state).id
	var item := {"id": "ev" + J.str(state.events.nextEventId), "defId": def_id, "farmId": fid, "fireAt": state.time.minute, "forewarned": false}
	state.events.nextEventId += 1.0
	if J.truthy(def.get("festival")):
		state.events["festivalDay"] = GameTime.day_of(state.time.minute, data)
	_fire(state, data, item, events, null)
	return events


static func _emit_happened(state: Dictionary, data: Dictionary, item, farm, text, extra = {}) -> Dictionary:
	var def: Dictionary = data.events.defs[item.defId]
	var fid: Variant = farm.id if farm != null else null
	_log(state, data, {"defId": item.defId, "farmId": fid, "text": text})
	return J.merged({"type": "eventHappened", "defId": item.defId, "eventId": item.id, "farmId": fid, "title": def.get("title"), "icon": def.get("icon"), "text": text}, extra)


static func _fire(state: Dictionary, data: Dictionary, item, events, ai_decide) -> void:
	var def: Dictionary = data.events.defs[item.defId]
	var farm: Variant = SimState.find_farm(state, item.farmId) if J.truthy(item.get("farmId")) else null
	var sev: float = Params.difficulty_param(state, "eventSeverity")
	var now: float = state.time.minute
	var MPD := _mpd(data)
	if farm != null and J.truthy(farm.get("bankrupt")):
		return
	match item.defId:
		"fox":
			var candidates: Array = farm.animals.filter(func(a): return a.stage == "adult" and a.get("activity") != "roof")
			var count: float = maxf(1.0, J.round(SimRng.random_int(state, def.params.minKill, def.params.maxKill) * sev))
			if J.truthy(farm.upgrades.get("fenceUpgrade")) and SimRng.random(state) < 0.5:
				count = 0.0
			var victims: Array = []
			var i := 0.0
			while i < count and candidates.size() > 0:
				var v: Variant = J.splice(candidates, int(floorf(SimRng.random(state) * candidates.size())), 1)[0]
				victims.append(v)
				i += 1.0
			for v in victims:
				SimState.remove_animal(state, data, farm, v, "fox")
			farm.stats.hensLost += float(victims.size())
			Stats.record_stat(state, data, farm, "foxes")
			Stats.record_stat(state, data, farm, "villageActivity")
			var name_list := PackedStringArray()
			for v in victims:
				name_list.append(J.str(v.name))
			var names := " i ".join(name_list)
			var text: String
			if victims.size() == 0:
				text = def.texts.noVictims
			elif farm.ownerType == "player":
				text = fill_text(def.texts.happened, {"names": names})
			else:
				text = fill_text(def.texts.happenedAi, {"farmAcc": J.replace_first(farm.name, "Gospodarstwo", "gospodarstwo"), "count": "1 kurę" if victims.size() == 1 else J.str(float(victims.size())) + " kury"})
			var victim_ids: Array = []
			for v in victims:
				victim_ids.append(v.id)
			var coop_id: Variant = victims[0].get("coopId") if victims.size() > 0 else null
			if coop_id == null:
				var c0: Variant = J.at(farm.coops, 0)
				coop_id = c0.get("id") if c0 != null else null
			events.append(_emit_happened(state, data, item, farm, text, {"victims": victim_ids, "coopId": coop_id}))
		"disease":
			var coops: Array = []
			for c in farm.coops:
				for a in farm.animals:
					if J.eq(a.get("coopId"), c.id):
						coops.append(c)
						break
			if coops.size() == 0:
				return
			var coop: Dictionary = coops[int(floorf(SimRng.random(state) * coops.size()))]
			coop["sickUntil"] = now + J.round(def.params.days * sev * MPD)
			Stats.record_stat(state, data, farm, "diseases")
			Stats.record_stat(state, data, farm, "villageActivity")
			var text: String = def.texts.happened if farm.ownerType == "player" else fill_text(def.texts.happenedAi, {"farmGen": _farm_gen(farm)})
			var act := {"id": item.id, "defId": "disease", "farmId": farm.id, "coopId": coop.id, "expiresAt": coop.sickUntil, "choices": ["vet", "wait"]}
			state.events.active.append(act)
			events.append(_emit_happened(state, data, item, farm, text, {"coopId": coop.id, "choices": act.choices, "vetPrice": data.balance.shop.vetPrice}))
			if farm.ownerType == "ai":
				var choice: Variant = null
				if ai_decide is Callable and ai_decide.is_valid():
					choice = ai_decide.call(farm, act)
				resolve_event(state, data, farm, act.id, J.nz(choice, "wait"), events)
		"roofHen":
			var hens: Array = farm.animals.filter(func(a): return a.stage == "adult" and a.sex == "hen" and not J.truthy(a.get("brood")) and a.get("activity") != "nesting")
			if hens.size() == 0:
				return
			var hen: Dictionary = hens[int(floorf(SimRng.random(state) * hens.size()))]
			hen["activity"] = "roof"
			hen["layAt"] = null
			var day_start := GameTime.day_start_minute(GameTime.day_of(now, data), data)
			var act := {"id": item.id, "defId": "roofHen", "farmId": farm.id, "henId": hen.id, "expiresAt": maxf(now + 120.0, day_start + def.expiresHour * 60.0), "aiRescueAt": day_start + def.params.aiRescueHour * 60.0, "choices": ["rescue"]}
			state.events.active.append(act)
			var text := fill_text(def.texts.happened if farm.ownerType == "player" else def.texts.happenedAi, {"name": hen.name, "farmGen": _farm_gen(farm)})
			events.append(_emit_happened(state, data, item, farm, text, {"henId": hen.id}))
		"wholesaler":
			var qty: float = J.round(SimRng.random_int(state, def.params.minQty, def.params.maxQty) / 5.0) * 5.0
			var price: float = Economy.round_money(Market.market_price(state, data, "egg") * def.params.priceFactor)
			var act := {"id": item.id, "defId": "wholesaler", "farmId": farm.id, "qty": qty, "price": price, "expiresAt": now + def.expiresHours * 60.0, "choices": ["accept", "reject"]}
			state.events.active.append(act)
			var text := fill_text(def.texts.happened, {"qty": qty, "price": J.replace_first(J.to_fixed(price, 2), ".", ",") + " zł"})
			events.append(_emit_happened(state, data, item, farm, text, {"qty": qty, "price": price, "choices": act.choices}))
			if farm.ownerType == "ai":
				resolve_event(state, data, farm, act.id, "accept" if farm.inventory.egg >= qty else "reject", events)
		"festival":
			var day_start := GameTime.day_start_minute(GameTime.day_of(now, data), data)
			state.events["festivalDay"] = GameTime.day_of(now, data)
			var act := {"id": item.id, "defId": "festival", "farmId": null, "entrants": [], "contestAt": day_start + def.params.contestHour * 60.0, "expiresAt": day_start + def.params.contestHour * 60.0 + 1.0, "choices": ["enter", "skip"]}
			for f in state.farms:
				if f.ownerType == "ai" and not J.truthy(f.get("bankrupt")):
					var prof: Variant = data.ai.profiles.get(f.get("profile"))
					if prof != null and J.truthy(prof.get("contest")):
						act.entrants.append(f.id)
			state.events.active.append(act)
			events.append(_emit_happened(state, data, item, null, def.texts.happened, {"choices": act.choices}))
		"frost":
			for f in state.farms:
				var hit := false
				for c in f.coops:
					if J.truthy(c.get("insulated")):
						continue
					c["frostUntil"] = now + J.round(def.params.days * sev * MPD)
					hit = true
				if f.ownerType == "player":
					events.append(_emit_happened(state, data, item, f, def.texts.happened if hit else def.texts.insulated))
		"collector":
			var day_start := GameTime.day_start_minute(GameTime.day_of(now, data), data)
			var cfg: Dictionary = data.balance.collector
			var pool: Array = []
			for o in cfg.sells:
				if not o.has("chance") or SimRng.random(state) < J.num(o.chance):
					pool.append(o)
			var offers: Array = []
			var i := 0
			while i < cfg.offersPerVisit and pool.size() > 0:
				var o: Dictionary = J.splice(pool, int(floorf(SimRng.random(state) * pool.size())), 1)[0]
				offers.append({"id": "of" + J.str(i), "breed": o.get("breed"), "sex": o.get("sex"), "price": o.get("price"), "sold": false})
				i += 1
			var act := {"id": item.id, "defId": "collector", "farmId": null, "offers": offers, "expiresAt": day_start + cfg.closeHour * 60.0, "choices": []}
			state.events.active.append(act)
			events.append(_emit_happened(state, data, item, null, def.texts.happened, {"offers": offers}))
		"catThief":
			var coop: Variant = J.find(farm.coops, func(c): return c.nest.size() > 0)
			if coop == null:
				return
			var n: float = minf(float(coop.nest.size()), SimRng.random_int(state, def.params.min, def.params.max))
			J.splice(coop.nest, 0, int(n))
			Stats.record_stat(state, data, farm, "eggsStolen", n)
			events.append(_emit_happened(state, data, item, farm, fill_text(def.texts.happened, {"count": "1 jajko" if n == 1.0 else J.str(n) + " jajka"}), {"minor": true, "coopId": coop.id}))
		"kidsVisit":
			var hen: Variant = SimRng.pick(state, _adult_hens(farm))
			farm["reputation"] = minf(100.0, farm.reputation + def.params.rep)
			Progression.add_xp_raw(data, farm, def.params.xp, "kidsVisit", events)
			Stats.record_stat(state, data, farm, "villageActivity")
			events.append(_emit_happened(state, data, item, farm, fill_text(def.texts.happened, {"name": J.nz(hen.get("name") if hen != null else null, "Kura")}), {"minor": true}))
		"doubleYolk":
			var hen: Variant = SimRng.pick(state, _adult_hens(farm))
			var hen_coop: Variant = hen.get("coopId") if hen != null else null
			var coop: Variant = J.find(farm.coops, func(c): return J.eq(c.id, hen_coop))
			if hen == null or coop == null:
				return
			coop.nest.append({"laidAt": now, "fertile": false, "candled": false, "breed": hen.breed, "sire": null, "motherId": hen.id, "fatherId": null})
			Progression.add_xp_raw(data, farm, def.params.xp, "doubleYolk", events)
			events.append(_emit_happened(state, data, item, farm, fill_text(def.texts.happened, {"name": hen.name}), {"minor": true, "coopId": coop.id}))
		"cowEscape":
			var cows: Array = J.nz(farm.get("livestock"), []).filter(func(a): return a.species == "cow" and a.role == "cow")
			if cows.size() == 0:
				return
			var cow: Dictionary = SimRng.pick(state, cows)
			var fine: float = J.round(def.params.fine * sev)
			var act := {"id": item.id, "defId": "cowEscape", "farmId": farm.id, "animalId": cow.id, "fine": fine, "expiresAt": now + def.expiresHours * 60.0, "choices": ["pay", "crop", "ignore"]}
			state.events.active.append(act)
			var text := fill_text(def.texts.happened if farm.ownerType == "player" else def.texts.happenedAi, {"name": cow.name, "fine": J.str(fine) + " zł", "farmGen": _farm_gen(farm)})
			events.append(_emit_happened(state, data, item, farm, text, {"animalId": cow.id, "choices": act.choices, "fine": fine}))
			if farm.ownerType == "ai":
				var choice := "ignore"
				if farm.cash > fine * 3.0:
					choice = "pay"
				elif J.nz(farm.inventory.get("cabbage"), 0.0) >= def.params.cropQty or J.nz(farm.inventory.get("potato"), 0.0) >= def.params.altQty:
					choice = "crop"
				resolve_event(state, data, farm, act.id, choice, events)
		"boars":
			if J.truthy(Machines.has_tool(farm, "electricFence")) and SimRng.random(state) < 0.7:
				events.append(_emit_happened(state, data, item, farm, def.texts.fence, {"minor": true}))
				return
			var dmg: Array = []
			for x in data.crops.bed.boarDamage:
				dmg.append(x * sev)
			var crops: Array = def.params.crops
			var res: Dictionary = Fields.damage_beds(state, data, farm, dmg, func(b): return J.includes(crops, b.get("crop")) and b.growth >= 0.3)
			if res.beds.size() == 0:
				return
			Stats.record_stat(state, data, farm, "villageActivity")
			var count: String = "jeden zagon" if res.beds.size() == 1 else J.str(float(res.beds.size())) + " zagony"
			var text := fill_text(def.texts.happened if farm.ownerType == "player" else def.texts.happenedAi, {"count": count, "farmGen": _farm_gen(farm)})
			events.append(_emit_happened(state, data, item, farm, text, {"beds": res.beds, "lost": res.get("lost")}))
		"drought":
			var beds: Array = _drought_beds(state, farm)
			if beds.size() == 0:
				return
			var price: float = Economy.round_money(float(beds.size()) * data.weather.waterTanker.costPerBed)
			var bed_ids: Array = []
			for b in beds:
				bed_ids.append(b.id)
			var act := {"id": item.id, "defId": "drought", "farmId": farm.id, "price": price, "beds": bed_ids, "expiresAt": now + def.expiresHours * 60.0, "choices": ["tanker", "wait"]}
			state.events.active.append(act)
			var text := fill_text(def.texts.happened, {"price": J.str(price) + " zł", "beds": "jednego zagonu" if beds.size() == 1 else J.str(float(beds.size())) + " zagonów"})
			events.append(_emit_happened(state, data, item, farm, text, {"choices": act.choices, "price": price}))
			if farm.ownerType == "ai":
				resolve_event(state, data, farm, act.id, "tanker" if farm.cash > price * 4.0 else "wait", events)
		"harvestBreakdown":
			var machines: Variant = farm.get("machines")
			var t: Variant = machines.get("tractor") if machines != null else null
			if not J.truthy(t) or J.truthy(t.get("broken")):
				return
			t["broken"] = true
			t["brokenUntil"] = float((1 << 53) - 1) # Number.MAX_SAFE_INTEGER
			for task in farm.work.queue:
				if task.get("method") == "machine" and task.get("status") == "running":
					task["status"] = "queued"
					task["worker"] = null
			var R: Dictionary = data.machines.repair
			var act := {"id": item.id, "defId": "harvestBreakdown", "farmId": farm.id, "expiresAt": now + def.expiresHours * 60.0, "choices": ["mechanic", "slow", "combine"]}
			state.events.active.append(act)
			var text := fill_text(def.texts.happened, {"fast": J.str(R.fast.price) + " zł", "slow": J.str(R.slow.price) + " zł"})
			events.append(_emit_happened(state, data, item, farm, text, {"choices": act.choices}))
			events.append({"type": "tractorBroken", "farmId": farm.id, "action": "harvest"})
			if farm.ownerType == "ai":
				resolve_event(state, data, farm, act.id, "mechanic" if farm.cash > R.fast.price * 3.0 else "slow", events)
		"dozynki":
			var day_start := GameTime.day_start_minute(GameTime.day_of(now, data), data)
			state.events["festivalDay"] = GameTime.day_of(now, data)
			var act := {"id": item.id, "defId": "dozynki", "farmId": null, "entrants": [], "contestAt": day_start + def.params.contestHour * 60.0, "expiresAt": day_start + def.params.contestHour * 60.0 + 1.0, "choices": ["enter", "skip"]}
			for f in state.farms:
				if f.ownerType == "ai" and not J.truthy(f.get("bankrupt")):
					act.entrants.append(f.id)
			# wieniec dożynkowy: każdy, kto ma pole, dostaje odrobinę reputacji
			for f in state.farms:
				if not J.truthy(f.get("bankrupt")) and J.nz(f.get("beds"), []).size() > 0:
					f["reputation"] = minf(100.0, f.reputation + def.params.wreathRep)
			state.events.active.append(act)
			events.append(_emit_happened(state, data, item, null, def.texts.happened, {"choices": act.choices}))
		"dairyBonus":
			state.town["dairyBonusUntil"] = now + def.params.days * MPD
			events.append(_emit_happened(state, data, item, null, def.texts.happened, {"minor": true}))
		"flies":
			farm["fliesUntil"] = now + J.round(def.params.days * sev * MPD)
			var act := {"id": item.id, "defId": "flies", "farmId": farm.id, "expiresAt": now + def.expiresHours * 60.0, "choices": ["spray", "wait"]}
			state.events.active.append(act)
			events.append(_emit_happened(state, data, item, farm, fill_text(def.texts.happened, {"price": J.str(def.params.sprayPrice) + " zł"}), {"choices": act.choices}))
			if farm.ownerType == "ai":
				resolve_event(state, data, farm, act.id, "spray" if farm.cash > 200.0 else "wait", events)
		"fairAnnounce":
			state.market["fair"] = {"day": GameTime.day_of(now, data) + def.params.inDays, "factor": def.params.demandFactor}
			events.append(_emit_happened(state, data, item, null, def.texts.happened, {"minor": true}))
		_:
			BranchEvents.fire_branch(state, data, item, events, {"emit": _emit_happened, "resolve": resolve_event, "sev": sev, "farmGen": _farm_gen})


## Uroda kury na konkursie: contestBonus rasy albo ranga rzadkości × 8.
static func _hen_beauty(data: Dictionary, hen) -> float:
	return J.nz(Breeds.breed_def(data, hen.breed).get("contestBonus"), Breeds.rarity_rank(data, hen.breed) * 8.0)


static func _run_contest(state: Dictionary, data: Dictionary, act, events) -> void:
	act["contestDone"] = true
	var def: Dictionary = data.events.defs.festival
	var best: Variant = null
	for fid in act.entrants:
		var f: Variant = SimState.find_farm(state, fid)
		var hens: Array = _adult_hens(f) if f != null else []
		if hens.size() == 0:
			continue
		var healthy := 10.0
		for c in f.coops:
			if J.truthy(Animals.is_coop_sick(c, state.time.minute)):
				healthy = 0.0
				break
		# na konkurs idzie najpiękniejsza kura gospodarstwa (rzadkie rasy mają przewagę)
		var hen: Dictionary = J.sorted(hens, func(x, y): return _hen_beauty(data, y) - _hen_beauty(data, x))[0]
		var beauty := _hen_beauty(data, hen)
		var score: float = f.reputation + minf(30.0, float(hens.size()) * 1.5) + healthy + beauty + SimRng.random(state) * 35.0
		Progression.add_xp(data, f, "contestEntry", 1.0, events)
		if best == null or score > best.score:
			best = {"f": f, "score": score, "hen": hen}
	if best == null:
		return
	var bf: Dictionary = best.f
	bf.stats["henWins"] = J.nz(bf.stats.get("henWins"), 0.0) + 1.0
	Economy.earn(bf, def.params.prize, "prizes")
	bf["reputation"] = minf(100.0, bf.reputation + def.params.rep)
	Stats.record_stat(state, data, bf, "contestsWon")
	Stats.record_stat(state, data, bf, "villageActivity")
	Stats.animal_award(state, data, bf, best.hen.id, "Najpiękniejsza kura festynu 🏆")
	Progression.add_xp(data, bf, "contestWin", 1.0, events)
	var vars := {"name": best.hen.name, "farm": "twojego" if bf.ownerType == "player" else J.replace_first(bf.name, "Gospodarstwo ", ""), "prize": J.str(def.params.prize) + " zł"}
	var player: Dictionary = SimState.player_farm(state)
	var entered := J.includes(act.entrants, player.id)
	var text := fill_text(def.texts.won if J.eq(bf.id, player.id) else def.texts.lost, vars)
	_log(state, data, {"defId": "festival", "farmId": bf.id, "text": text})
	events.append({"type": "contestResult", "winnerFarmId": bf.id, "henName": best.hen.name, "text": text, "playerEntered": entered, "title": "Konkurs na najładniejszą kurę", "icon": "🏆"})


static func _contest_farm_name(f) -> String:
	return "twojego" if f.ownerType == "player" else J.replace_first(f.name, "Gospodarstwo ", "")


## Konkursy dożynkowe: największa dynia (waga) i najpiękniejsza krowa (rasa, mleko, reputacja, los).
static func _run_harvest_contests(state: Dictionary, data: Dictionary, act, events) -> void:
	act["contestDone"] = true
	var def: Dictionary = data.events.defs.dozynki
	var player: Dictionary = SimState.player_farm(state)
	var pump: Variant = null
	var cow: Variant = null
	for fid in act.entrants:
		var f: Variant = SimState.find_farm(state, fid)
		if f == null or J.truthy(f.get("bankrupt")):
			continue
		var pumpkins: Variant = f.get("pumpkins")
		var kg: float = J.nz(J.at(pumpkins, 0) if pumpkins != null else null, 0.0)
		if kg > 0.0 and (pump == null or kg > pump.kg):
			pump = {"f": f, "kg": kg}
		var cows: Array = J.nz(f.get("livestock"), []).filter(func(a): return a.species == "cow" and a.role == "cow")
		for a in cows:
			var b: Variant = Livestock.beast_breed(data, a.breed)
			var bonus: Variant = b.get("contestBonus") if b != null else null
			var score: float = Livestock.rarity_rank_of(data, a.breed) * 15.0 + J.nz(bonus, 0.0) + J.nz(a.get("lactation"), 0.5) * 20.0 + f.reputation * 0.3 + SimRng.random(state) * 25.0
			if cow == null or score > cow.score:
				cow = {"f": f, "a": a, "score": score}
		Progression.add_xp(data, f, "contestEntry", 1.0, events)
	var results := PackedStringArray()
	if pump != null:
		var pf: Dictionary = pump.f
		Economy.earn(pf, def.params.pumpkinPrize, "prizes")
		pf["reputation"] = minf(100.0, pf.reputation + def.params.rep)
		pf.stats["pumpkinWins"] = J.nz(pf.stats.get("pumpkinWins"), 0.0) + 1.0
		Stats.record_stat(state, data, pf, "contestsWon")
		Stats.record_best(state, data, pf, "contestPumpkin", pump.kg, "dożynki")
		Progression.add_xp(data, pf, "contestWinPumpkin", 1.0, events)
		results.append(fill_text(def.texts.pumpkinWon, {"kg": J.replace_first(J.to_fixed(pump.kg, 1), ".", ","), "farm": _contest_farm_name(pf), "prize": J.str(def.params.pumpkinPrize) + " zł"}))
	if cow != null:
		var cf: Dictionary = cow.f
		Economy.earn(cf, def.params.cowPrize, "prizes")
		cf["reputation"] = minf(100.0, cf.reputation + def.params.rep)
		cf.stats["cowWins"] = J.nz(cf.stats.get("cowWins"), 0.0) + 1.0
		Stats.record_stat(state, data, cf, "contestsWon")
		Records.beast_award(state, data, cf, cow.a.id, "Najpiękniejsza krowa dożynek 🏆")
		Progression.add_xp(data, cf, "contestWin", 1.0, events)
		results.append(fill_text(def.texts.cowWon, {"name": cow.a.name, "farm": _contest_farm_name(cf), "prize": J.str(def.params.cowPrize) + " zł"}))
	if results.size() == 0:
		return
	var text := " ".join(results)
	_log(state, data, {"defId": "dozynki", "farmId": null, "text": text})
	var pump_id: Variant = pump.f.id if pump != null else null
	var cow_id: Variant = cow.f.id if cow != null else null
	events.append({
		"type": "contestResult", "title": "Konkursy dożynkowe", "icon": "🌾", "text": text, "playerEntered": J.includes(act.entrants, player.id),
		"winnerFarmId": J.nz(pump_id, cow_id), "pumpkinWinner": pump_id, "cowWinner": cow_id,
	})


static func _remove_active(state: Dictionary, act) -> void:
	state.events["active"] = state.events.active.filter(func(a): return not is_same(a, act))


static func _expire(state: Dictionary, data: Dictionary, act, events) -> void:
	var def: Dictionary = data.events.defs[act.defId]
	var farm: Variant = SimState.find_farm(state, act.farmId) if J.truthy(act.get("farmId")) else null
	_remove_active(state, act)
	if act.defId == "roofHen":
		var hen: Variant = J.find(farm.animals, func(a): return J.eq(a.id, act.henId)) if farm != null else null
		if hen != null:
			hen["activity"] = "sleeping"
		events.append({"type": "eventExpired", "defId": act.defId, "eventId": act.id, "farmId": act.farmId, "text": fill_text(def.texts.expired, {"name": J.nz(hen.get("name") if hen != null else null, "Kura")})})
	elif act.defId == "cowEscape":
		if farm != null:
			farm["reputation"] = maxf(0.0, farm.reputation + def.params.rep)
		events.append({"type": "eventExpired", "defId": act.defId, "eventId": act.id, "farmId": act.farmId, "text": def.texts.expired})
	elif J.includes(["drought", "flies", "harvestBreakdown"], act.defId):
		var machines: Variant = farm.get("machines") if farm != null else null
		var t: Variant = machines.get("tractor") if machines != null else null
		if act.defId == "harvestBreakdown" and t != null and J.truthy(t.get("broken")):
			# bez decyzji – mechanik przyjedzie „po taniości”, ale i tak trzeba zapłacić
			var r: Dictionary = data.machines.repair.slow
			Economy.spend(farm, r.price, "machines")
			t["broken"] = false
			t["brokenUntil"] = state.time.minute + r.hours * 60.0
			for task in farm.work.queue:
				if task.get("blocked") == "broken":
					task["blocked"] = null
			events.append({"type": "eventExpired", "defId": act.defId, "eventId": act.id, "farmId": act.farmId, "text": def.texts.slow})
	elif act.defId == "wholesaler":
		events.append({"type": "eventExpired", "defId": act.defId, "eventId": act.id, "farmId": act.farmId, "text": def.texts.expired})
	else:
		BranchEvents.expire_branch(state, data, act, events, farm)


## Decyzja w zdarzeniu (gracz przez polecenie eventChoice, bot – automatycznie).
## Zwraca { ok, error? } i dopisuje zdarzenia do `events`.
static func resolve_event(state: Dictionary, data: Dictionary, farm, event_id, choice, events) -> Variant:
	var act: Variant = J.find(state.events.active, func(a): return J.eq(a.id, event_id))
	if act == null:
		return {"ok": false, "error": "unknownEvent"}
	if J.truthy(act.get("farmId")) and not J.eq(act.farmId, farm.id):
		return {"ok": false, "error": "notYourEvent"}
	if not J.includes(act.choices, choice):
		return {"ok": false, "error": "badChoice"}
	var def: Dictionary = data.events.defs[act.defId]
	var now: float = state.time.minute
	var text: Variant = ""
	match act.defId:
		"disease":
			if choice == "vet":
				var price: float = data.balance.shop.vetPrice
				if not Economy.can_spend(data, farm, price):
					return {"ok": false, "error": "notEnoughCash"}
				Economy.spend(farm, price, "vet")
				var coop: Variant = J.find(farm.coops, func(c): return J.eq(c.id, act.coopId))
				if coop != null:
					coop["sickUntil"] = minf(coop.sickUntil, now + J.round(def.params.vetDays * _mpd(data)))
				text = def.texts.vet
			else:
				text = def.texts.wait
			Progression.add_xp(data, farm, "eventResolved", 1.0, events)
			_remove_active(state, act)
		"roofHen":
			var hen: Variant = J.find(farm.animals, func(a): return J.eq(a.id, act.henId))
			if hen != null:
				hen["activity"] = "out"
			farm["reputation"] = minf(100.0, farm.reputation + def.params.rep)
			Progression.add_xp(data, farm, "miniTask", 1.0, events)
			Stats.record_stat(state, data, farm, "miniTasks")
			Stats.record_stat(state, data, farm, "villageActivity")
			text = fill_text(def.texts.rescued, {"name": J.nz(hen.get("name") if hen != null else null, "Kura")})
			_remove_active(state, act)
		"wholesaler":
			if choice == "accept":
				if farm.inventory.egg < act.qty:
					return {"ok": false, "error": "notEnoughItems"}
				var total: float = Economy.round_money(act.qty * act.price)
				farm.inventory.egg -= act.qty
				Economy.earn(farm, total, "eggs")
				farm.stats.eggsSoldWholesale += act.qty
				Stats.record_stat(state, data, farm, "soldCollector", act.qty)
				Stats.record_stat(state, data, farm, "eggRevenue", total)
				Progression.add_xp(data, farm, "eggSoldWholesale", act.qty, events)
				Progression.add_xp(data, farm, "eventResolved", 1.0, events)
				text = fill_text(def.texts.accepted, {"total": J.replace_first(J.to_fixed(total, 2), ".", ",") + " zł"})
				events.append({"type": "sold", "farmId": farm.id, "item": "egg", "qty": act.qty, "total": total, "place": "wholesale"})
			else:
				text = def.texts.rejected
			_remove_active(state, act)
		"cowEscape":
			var P: Dictionary = def.params
			if choice == "pay":
				if not Economy.can_spend(data, farm, act.fine):
					return {"ok": false, "error": "notEnoughCash"}
				Economy.spend(farm, act.fine, "other")
				farm["reputation"] = minf(100.0, farm.reputation + P.repGood)
				text = def.texts.pay
			elif choice == "crop":
				if J.nz(farm.inventory.get(P.cropItem), 0.0) >= P.cropQty:
					Storage.take_item(farm, P.cropItem, P.cropQty)
				elif J.nz(farm.inventory.get(P.altItem), 0.0) >= P.altQty:
					Storage.take_item(farm, P.altItem, P.altQty)
				else:
					return {"ok": false, "error": "notEnoughItems"}
				farm["reputation"] = minf(100.0, farm.reputation + P.repGood)
				text = def.texts.crop
			else:
				farm["reputation"] = maxf(0.0, farm.reputation + P.rep)
				text = def.texts.ignore
			Progression.add_xp(data, farm, "eventResolved", 1.0, events)
			_remove_active(state, act)
		"drought":
			if choice == "tanker":
				if not Economy.can_spend(data, farm, act.price):
					return {"ok": false, "error": "notEnoughCash"}
				Economy.spend(farm, act.price, "crops")
				for b in J.nz(farm.get("beds"), []):
					if J.includes(act.beds, b.id):
						b["moisture"] = maxf(b.moisture, data.weather.waterTanker.moisture)
				text = def.texts.tanker
			else:
				text = def.texts.wait
			Progression.add_xp(data, farm, "eventResolved", 1.0, events)
			_remove_active(state, act)
		"harvestBreakdown":
			var R: Dictionary = data.machines.repair
			var t: Dictionary = farm.machines.tractor
			if choice == "mechanic" or choice == "slow":
				var r: Dictionary = R.fast if choice == "mechanic" else R.slow
				if not Economy.can_spend(data, farm, r.price):
					return {"ok": false, "error": "notEnoughCash"}
				Economy.spend(farm, r.price, "machines")
				t["broken"] = false
				t["brokenUntil"] = now + r.hours * 60.0
				text = def.texts.mechanic if choice == "mechanic" else def.texts.slow
			else:
				var ready: Array = _grain_ready(data, farm).filter(func(b): return b.growth >= 1.0)
				var price: float = maxf(1.0, float(ready.size())) * data.machines.combineRental.pricePerBed
				if not Economy.can_spend(data, farm, price):
					return {"ok": false, "error": "notEnoughCash"}
				Economy.spend(farm, price, "machines")
				var bed_ids: Array = []
				for b in _grain_ready(data, farm):
					bed_ids.append(b.id)
				farm.machines["combineRental"] = {"day": GameTime.day_of(now, data) + 1.0, "beds": bed_ids}
				# ciągnik i tak trzeba kiedyś naprawić – tanio, za dwa dni
				t["broken"] = false
				t["brokenUntil"] = now + R.slow.hours * 60.0
				text = def.texts.combine
			for task in farm.work.queue:
				if task.get("blocked") == "broken":
					task["blocked"] = null
			Progression.add_xp(data, farm, "eventResolved", 1.0, events)
			_remove_active(state, act)
		"flies":
			if choice == "spray":
				if not Economy.can_spend(data, farm, def.params.sprayPrice):
					return {"ok": false, "error": "notEnoughCash"}
				Economy.spend(farm, def.params.sprayPrice, "vet")
				farm["fliesUntil"] = now
				text = def.texts.spray
			else:
				text = def.texts.wait
			Progression.add_xp(data, farm, "eventResolved", 1.0, events)
			_remove_active(state, act)
		"dozynki", "festival":
			if choice == "enter" and not J.includes(act.entrants, farm.id):
				act.entrants.append(farm.id)
			if choice == "skip":
				act["entrants"] = act.entrants.filter(func(id): return not J.eq(id, farm.id))
			var decided: Array = J.nz(act.get("decided"), []).duplicate()
			decided.append(farm.id)
			act["decided"] = decided
			if act.defId == "dozynki":
				text = "Zgłoszono największą dynię i najpiękniejszą krowę. Wyniki o 15:00!" if choice == "enter" else "Tym razem tylko oglądasz."
			else:
				text = "Zgłoszono kurę do konkursu. Wyniki o 16:00!" if choice == "enter" else "Tym razem bez konkursu."
		_:
			var r: Variant = BranchEvents.resolve_branch(state, data, farm, act, choice, events)
			if not J.truthy(r):
				return {"ok": false, "error": "badChoice"}
			if J.truthy(r.get("error")):
				return {"ok": false, "error": r.error}
			text = r.get("text")
			if not J.truthy(r.get("keep")):
				_remove_active(state, act)
	_log(state, data, {"defId": act.defId, "farmId": farm.id, "text": text})
	events.append({"type": "eventResolved", "defId": act.defId, "eventId": act.id, "farmId": farm.id, "choice": choice, "text": text})
	return {"ok": true}
