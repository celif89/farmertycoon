class_name Helpers
extends RefCounted
## Pomocnicy ze wsi – odpowiednik src/sim/helpers.js.
##
## Pomocnicy ze wsi (kilku – limit zależy od poziomu). Każdy ma umiejętności (drób, obora, pole, maszyny),
## które rosną z doświadczeniem, dniówkę i zadowolenie (za niska dniówka → odchodzi, czasem do konkurencji).
## Etap 5.1: gracz wskazuje każdemu REWIR (kurniki, budynki, ogródek, pole, pasieka), ZADANIA w kolejności ważności
## (szablony: Drobiarz, Oborowy, Ogrodnik, Pszczelarz, Złota rączka) i GODZINY (rano / po południu / cały dzień).
## Pomocnik ma budżet minut na dzień (rośnie z umiejętnością – szybciej pracuje); czego nie zdąży, trafia do
## raportu dnia z powodem (brak czasu, paszy, umiejętności). Urządzenia (automation.gd) zdejmują mu pracę.
## Pomocnik pracuje PRZEZ TE SAME POLECENIA co gracz (dispatch z byHelper: true). Na polu bierze zadania z kolejki
## (farming/work.gd), gdy ma zadanie „field” i pole/ogródek w rewirze.

const ABSENT_REASONS := ["zaspał", "poszedł na urodziny babci", "pomaga ojcu przy sianie", "złapał katar", "pojechał do miasteczka", "ma wesele w rodzinie"]
const AREAS := ["poultry", "barn", "field", "machines"]
const HELPER_AREAS := AREAS


static func helper_candidates(state: Dictionary, data: Dictionary) -> Array:
	var taken := {}
	for f in state.farms:
		var hs: Variant = f.get("helpers")
		if hs == null:
			continue
		for h in hs:
			taken[h.name] = true
	var out: Array = []
	for n in data.balance.helper.names:
		if not taken.has(n):
			out.append(n)
	return out


## Ilu pomocników może zatrudnić gospodarstwo (odblokowania: helper, helper2, helper3).
static func helper_slots(data: Dictionary, farm) -> float:
	var n := 0.0
	for f in ["helper", "helper2", "helper3"]:
		if J.truthy(Progression.is_unlocked(data, farm, f)):
			n += 1.0
	return n


static func avg_skill(h) -> float:
	var s := 0.0
	var skills: Variant = h.get("skills")
	for a in AREAS:
		var v: Variant = skills.get(a) if skills != null else null
		s = s + (v if v != null else 0.0)
	return s / float(AREAS.size())


## Dniówka, jakiej pomocnik oczekuje (rośnie z umiejętnościami).
static func expected_wage(data: Dictionary, h) -> float:
	var c: Dictionary = data.balance.helper
	# pół dnia = mniejsza dniówka
	var hrs: Variant = c.get("hours")
	var hd: Variant = null
	if hrs != null:
		hd = hrs.get(h.get("hours"))
		if hd == null:
			hd = hrs.get("day")
	var factor: float = 1.0
	if hd != null and hd.get("wageFactor") != null:
		factor = hd.wageFactor
	return J.round((c.wageBase + c.satisfaction.expectedPerSkill * avg_skill(h) + c.wagePerSkill * avg_skill(h) * 0.5) * factor * 100.0) / 100.0


## Zgodność ze starym API: dniówka pomocnika.
static func helper_wage(data: Dictionary, h) -> float:
	if h.get("wage") != null:
		return h.wage
	return expected_wage(data, h)


static func find_helper(farm, name) -> Variant:
	var hs: Variant = farm.get("helpers")
	if hs == null:
		return null
	for h in hs:
		if J.eq(h.name, name):
			return h
	return null


## Kandydat: umiejętności „losowe, ale stałe” dla imienia (żeby okno zatrudnienia nie zmieniało się co klatkę).
static func candidate_skills(state: Dictionary, data: Dictionary, name) -> Dictionary:
	var base: float = data.balance.helper.startSkill
	var h := 0
	var seed_text: String = J.str(state.seed) if state.has("seed") else "undefined"
	var text: String = J.str(name) + seed_text
	for ch in text:
		var code := ch.unicode_at(0)
		if code > 0xFFFF:
			code = 0xD800 + ((code - 0x10000) >> 10) # JS: charCodeAt(0) – pierwsza połówka pary UTF-16
		h = (h * 31 + code) & 0xFFFFFFFF
	var skills := {}
	for i in AREAS.size():
		var r: float = float((h >> (i * 5)) % 23) / 100.0 # 0..0.22
		skills[AREAS[i]] = J.round((base - 0.12 + r) * 100.0) / 100.0
	var special: String = AREAS[h % AREAS.size()]
	skills[special] = minf(0.8, J.round((skills[special] + 0.25) * 100.0) / 100.0)
	# pasieka – osobna umiejętność (nie liczy się do dniówki); co piąty kandydat to „pszczelarz”
	var bonus: float = data.balance.helper.beekeeperBonus if h % 5 == 0 else 0.0
	var bees: float = base - 0.12 + float((h >> 20) % 23) / 100.0 + bonus
	skills["bees"] = minf(0.85, J.round(bees * 100.0) / 100.0)
	return skills


static func create_helper(state: Dictionary, data: Dictionary, name, farm = null) -> Dictionary:
	var cfg: Dictionary = data.balance.helper
	var plan: Variant
	if farm != null:
		plan = template_plan(data, farm, "zlota")
	else:
		plan = {"tasks": cfg.templates.zlota.tasks.duplicate(), "rewir": []}
	var known: Array = []
	if farm != null:
		for p in Automation.work_places(data, farm):
			known.append(p.id)
	var h := {
		"name": name,
		"skills": candidate_skills(state, data, name),
		"hours": "day",
		"tasks": plan.tasks,
		"rewir": plan.rewir,
		"template": "zlota",
		"known": known,
		"trade": true,
		"report": null,
		"lastReport": null,
		"buyFeed": false,
		"hiredDay": GameTime.day_of(state.time.minute, data),
		"absentToday": false,
		"absentReason": "",
		"daysWorked": 0.0,
		"satisfaction": cfg.satisfaction.start,
		"wage": 0.0,
	}
	h.wage = expected_wage(data, h)
	return h


## O północy: dniówki za wczoraj, zadowolenie, odejścia, nieobecności. pay(farm, amount).
static func helper_midnight(state: Dictionary, data: Dictionary, farm, events, pay) -> void:
	var hs: Variant = farm.get("helpers")
	if hs == null or hs.size() == 0:
		return
	var cfg: Dictionary = data.balance.helper
	var S: Dictionary = cfg.satisfaction
	var festival := J.eq(state.events.get("festivalDay"), GameTime.day_of(state.time.minute, data))
	for h in farm.helpers.duplicate():
		normalize_helper(data, farm, h)
		if not J.truthy(h.get("absentToday")):
			pay.call(farm, h.wage)
			h.daysWorked += 1.0
		# raport dnia (etap 5.1): co zrobił i czego nie zdążył – z powodem
		if h.get("report") != null and not J.truthy(h.get("absentToday")):
			h.lastReport = h.report
			var missed := J.values(h.report.missed)
			events.append({"type": "helperReport", "farmId": farm.id, "name": h.name, "done": h.report.done, "missed": missed})
		h["report"] = null
		h["doing"] = null
		var expected := expected_wage(data, h)
		if h.wage < expected * S.lowWage:
			h.satisfaction = maxf(0.0, h.satisfaction - S.dropPerDay * (1.0 - h.wage / expected) * 3.0)
		else:
			h.satisfaction = minf(1.0, h.satisfaction + S.riseDaily)
		h.satisfaction = J.round(h.satisfaction * 1000.0) / 1000.0
		if h.satisfaction < S.quitBelow:
			var kept: Array = []
			for x in farm.helpers:
				if not is_same(x, h):
					kept.append(x)
			farm.helpers = kept
			# odchodzi do konkurencji, jeśli ktoś ma wolne miejsce
			var rival: Variant = null
			for f in state.farms:
				if is_same(f, farm) or J.truthy(f.get("bankrupt")) or not J.eq(f.get("ownerType"), "ai"):
					continue
				var fh: Variant = f.get("helpers")
				var cnt: float = float(fh.size()) if fh != null else 0.0
				if not (cnt < helper_slots(data, f)):
					continue
				var prof: Variant = data.ai.profiles.get(J.str(f.get("profile")))
				if prof != null and J.truthy(prof.get("helper")):
					rival = f
					break
			if rival != null:
				h.satisfaction = S.start
				h.wage = J.round(expected * 1.1 * 100.0) / 100.0
				var rk: Array = []
				for p in Automation.work_places(data, rival):
					rk.append(p.id)
				J.assign(h, template_plan(data, rival, "zlota"))
				J.assign(h, {"template": "zlota", "known": rk, "hours": "day"})
				rival.helpers.append(h)
			events.append({"type": "helperQuit", "farmId": farm.id, "name": h.name, "toFarmId": rival.id if rival != null else null})
			continue
		var chance: float = cfg.festivalAbsent if festival else cfg.absentBase * (1.0 - avg_skill(h))
		h.absentToday = SimRng.random(state) < chance
		h.absentReason = "poszedł na festyn" if festival else SimRng.pick(state, ABSENT_REASONS)
		if h.absentToday:
			events.append({"type": "helperAbsent", "farmId": farm.id, "name": h.name, "reason": h.absentReason})


## Plan karmienia budynku z zapasów: lista { item, qty } (najpierw własne pasze).
static func feed_plan(data: Dictionary, farm, b, days = 1.3) -> Array:
	var sp: Variant = Livestock.species_of(data, b.type)
	var graze: float = 1.0
	if J.eq(sp, "cow"):
		graze = 1.0 - minf(0.9, J.nz(farm.get("grazeShare"), 0.0))
	var need: float = Livestock.daily_need(data, farm, b) * days * graze
	var missing: float = minf(Livestock.trough_capacity(data, b), need) - b.trough
	var plan: Array = []
	if missing <= 0.5:
		return plan
	var order: Array
	if J.eq(sp, "cow"):
		order = ["silage", "hay", "barley", "feed"]
	elif J.eq(sp, "rabbit"):
		order = data.rabbits.feedOrder
	else:
		order = ["potato", "barley", "wheat", "silage", "feed"]
	var feeds: Variant = Livestock.feeds_of(data, sp)
	for item in order:
		if missing <= 0.5:
			break
		var have: float = J.nz(farm.inventory.get(item), 0.0)
		if have <= 0.0:
			continue
		var per: float = feeds[item].value
		var qty: float = minf(have, ceilf(missing / per))
		if qty <= 0.0:
			continue
		plan.append({"item": item, "qty": qty})
		missing -= qty * per
	return plan


## Czy pomocnik jest „pszczelarzem” (umiejętność pasieki co najmniej beekeeperSkill).
static func is_beekeeper(data: Dictionary, h) -> bool:
	var skills: Variant = h.get("skills")
	var v: Variant = skills.get("bees") if skills != null else null
	return J.nz(v, 0.0) >= data.balance.helper.beekeeperSkill


# ---------- etap 5.1: rewir, zadania, godziny, raport dnia ----------
## Godziny pracy pomocnika: { name, from, to, wageFactor }.
static func helper_hours(data: Dictionary, h) -> Dictionary:
	var H: Dictionary = data.balance.helper.hours
	var v: Variant = H.get(h.get("hours"))
	return v if v != null else H.day


## Czy pomocnik pracuje o tej godzinie (wg godzin pracy i obecności).
static func helper_works_at(data: Dictionary, h, hour) -> bool:
	if J.truthy(h.get("absentToday")):
		return false
	var hrs := helper_hours(data, h)
	return hour >= hrs.from and hour < hrs.to


## Ile minut pracy dziennie daje pomocnik (budżet czasu).
static func helper_capacity(data: Dictionary, h) -> float:
	var hrs := helper_hours(data, h)
	return J.round((hrs.to - hrs.from) * 60.0 * data.balance.helper.workShare)


## Umiejętność pomocnika w danym rodzaju miejsca (kurnik → drób, obora → obora…).
static func _skill_for(data: Dictionary, h, kind) -> float:
	var area: Variant = J.nz(data.balance.helper.areaByKind.get(kind), "barn")
	var skills: Variant = h.get("skills")
	var v: Variant = skills.get(area) if skills != null else null
	return J.nz(v, 0.0)


## Minuty na zadanie (wolniej, gdy pomocnik mało umie).
static func _task_minutes(data: Dictionary, h, kind, task, units: float = 1.0) -> float:
	var def: Dictionary = data.balance.helper.taskDefs[task]
	return J.round((def.minutes * units) / (0.5 + _skill_for(data, h, kind)))


## Szablon → { tasks, rewir } (rewir = wszystkie obecne miejsca rodzajów z szablonu).
static func template_plan(data: Dictionary, farm, template_id) -> Variant:
	var t: Variant = data.balance.helper.templates.get(template_id)
	if t == null:
		return null
	var rewir: Array = []
	for p in Automation.work_places(data, farm):
		if J.includes(t.kinds, p.kind):
			rewir.append(p.id)
	return {"tasks": t.tasks.duplicate(), "rewir": rewir}


## Uzupełnia pola etapu 5.1 (zapisy sprzed rewiru i boty): godziny z grafiku rano/po południu,
## zadania i rewir ze starych zajęć (kury → Drobiarz, obora → Oborowy, pole → Ogrodnik, pasieka → Pszczelarz).
static func normalize_helper(data: Dictionary, farm, h) -> Variant:
	if typeof(h.get("tasks")) == TYPE_ARRAY and typeof(h.get("rewir")) == TYPE_ARRAY and J.truthy(h.get("hours")):
		return h
	var H: Dictionary = data.balance.helper
	var sch: Variant = h.get("schedule")
	if sch == null:
		sch = {"morning": "poultry", "afternoon": "poultry"}
	var m: bool = J.truthy(sch.get("morning")) and not J.eq(sch.get("morning"), "none")
	var a: bool = J.truthy(sch.get("afternoon")) and not J.eq(sch.get("afternoon"), "none")
	if h.get("hours") == null:
		h["hours"] = "day" if (m and a) else ("morning" if m else ("afternoon" if a else "day"))
	var duties: Array = []
	for d in [sch.get("morning"), sch.get("afternoon")]:
		if J.truthy(d) and not J.eq(d, "none") and not J.includes(duties, d):
			duties.append(d)
	var templates: Array = []
	for d in duties:
		var t: Variant = H.dutyTemplate.get(d)
		if J.truthy(t):
			templates.append(t)
	var tasks: Array = []
	var kinds := {}
	for id in (templates if templates.size() > 0 else ["drobiarz"]):
		for t in H.templates[id].tasks:
			if not J.includes(tasks, t):
				tasks.append(t)
		for k in H.templates[id].kinds:
			kinds[k] = true
	if h.get("tasks") == null:
		h["tasks"] = tasks
	if h.get("rewir") == null:
		var rewir: Array = []
		for p in Automation.work_places(data, farm):
			if kinds.has(p.kind):
				rewir.append(p.id)
		h["rewir"] = rewir
	if h.get("template") == null:
		h["template"] = templates[0] if templates.size() == 1 else null
	if h.get("known") == null:
		var known: Array = []
		for p in Automation.work_places(data, farm):
			known.append(p.id)
		h["known"] = known
	if h.get("trade") == null:
		h["trade"] = true
	if h.get("report") == null:
		h["report"] = null
	if h.get("lastReport") == null:
		h["lastReport"] = null
	h.erase("schedule")
	return h


## Nowe miejsca (zbudowane po ustawieniu szablonu) trafiają do rewiru pomocnika z tym szablonem.
static func adopt_new_places(data: Dictionary, farm, h) -> void:
	var places: Array = Automation.work_places(data, farm)
	var known: Array = J.nz(h.get("known"), [])
	var kinds: Array = []
	if J.truthy(h.get("template")):
		var t: Variant = data.balance.helper.templates.get(h.template)
		if t != null and t.get("kinds") != null:
			kinds = t.kinds
	for p in places:
		if J.includes(known, p.id):
			continue
		if J.includes(kinds, p.kind) and not J.includes(h.rewir, p.id):
			h.rewir.append(p.id)
	var ids: Array = []
	for p in places:
		ids.append(p.id)
	var kept: Array = []
	for id in h.rewir:
		if J.includes(ids, id):
			kept.append(id) # zburzone / sprzedane miejsca wypadają
	h.rewir = kept
	h.known = ids.duplicate()


static func _report(state: Dictionary, data: Dictionary, h) -> Dictionary:
	var day := GameTime.day_of(state.time.minute, data)
	if h.get("report") == null or not J.eq(h.report.get("day"), day):
		h["report"] = {"day": day, "done": {}, "missed": {}, "minutes": 0.0}
	return h.report


static func _note_missed(rep: Dictionary, task, place_id, reason) -> void:
	rep.missed[J.str(task) + ":" + J.str(place_id)] = {"task": task, "placeId": place_id, "reason": reason}


## Próba wykonania: koszt w minutach; brak czasu → raport. (JS: tryDo w helperRound – budżet w ctx,
## bo lambdy GDScript kopiują zmienne lokalne.) Polecenia `make` dopisuje do `cmds`.
static func _try_do(ctx: Dictionary, task, place_id, minutes: float, make: Array, cmds: Array) -> bool:
	var rep: Dictionary = ctx.rep
	if minutes > ctx.budget + 0.01:
		_note_missed(rep, task, place_id, "noTime")
		return false
	cmds.append_array(make)
	ctx.budget -= minutes
	rep.minutes += minutes
	rep.done[task] = J.nz(rep.done.get(task), 0.0) + 1.0
	rep.missed.erase(J.str(task) + ":" + J.str(place_id))
	ctx.doing.append({"task": task, "placeId": place_id})
	return true


static func _queued(farm, bed_id) -> bool:
	var w: Variant = farm.get("work")
	var q: Variant = w.get("queue") if w != null else null
	if q == null:
		return false
	for t in q:
		if J.eq(t.get("bedId"), bed_id):
			return true
	return false


## Obchód pomocników (godziny z balance.json → helper.rounds): każdy przechodzi swoje zadania w kolejności
## ważności po miejscach z rewiru, dopóki starcza mu czasu na ten obchód. Zwraca polecenia (dispatch z byHelper).
static func helper_round(state: Dictionary, data: Dictionary, farm) -> Array:
	var hs: Variant = farm.get("helpers")
	if hs == null or hs.size() == 0:
		return []
	var cfg: Dictionary = data.balance.helper
	var cmds: Array = []
	var fid: Variant = farm.id
	var hour := floorf(GameTime.minute_of_day(state.time.minute, data) / 60.0)
	var per_bag: float = data.balance.feed.portionsPerBag
	var season: Variant = GameTime.calendar_of(state.time.minute, data).season.id
	var B: Dictionary = data.bees
	for h in farm.helpers:
		normalize_helper(data, farm, h)
		if not helper_works_at(data, h, hour):
			continue
		adopt_new_places(data, farm, h)
		var rep := _report(state, data, h)
		var hrs := helper_hours(data, h)
		var rounds_left := 0.0
		for r in cfg.rounds:
			if r >= hour and r >= hrs.from and r < hrs.to:
				rounds_left += 1.0
		if rounds_left == 0.0:
			rounds_left = 1.0
		var doing: Array = []
		var ctx := {"budget": maxf(0.0, (helper_capacity(data, h) - rep.minutes) / rounds_left), "rep": rep, "doing": doing}
		var by := {"byHelper": true, "helperName": h.name}
		var places: Array = []
		for p in Automation.work_places(data, farm):
			if J.includes(h.rewir, p.id):
				places.append(p)
		var feed_bags: float = J.nz(farm.inventory.get("feed"), 0.0)
		for task in h.tasks:
			var def: Variant = cfg.taskDefs.get(task)
			if def == null:
				continue
			for place in places:
				if not J.includes(def.kinds, place.kind):
					continue
				var o: Variant = place.get("obj")
				if task == "eggs" and o.nest.size() > 0 and Automation.device_for(data, farm, o, "eggs") == null:
					_try_do(ctx, task, place.id, _task_minutes(data, h, place.kind, task), [J.merged({"type": "collectEggs", "farmId": fid, "coopId": o.id}, by)], cmds)
				elif task == "water" and o != null and Automation.device_for(data, farm, o, "water") == null and o.water < 0.6:
					var c: Dictionary
					if place.kind == "coop":
						c = J.merged({"type": "refillWater", "farmId": fid, "coopId": o.id}, by)
					else:
						c = J.merged({"type": "waterBuilding", "farmId": fid, "buildingId": o.id}, by)
					_try_do(ctx, task, place.id, _task_minutes(data, h, place.kind, task), [c], cmds)
				elif task == "clean" and o != null and o.dirt > 0.5:
					var c: Dictionary
					if place.kind == "coop":
						c = J.merged({"type": "cleanCoop", "farmId": fid, "coopId": o.id}, by)
					else:
						c = J.merged({"type": "cleanBuilding", "farmId": fid, "buildingId": o.id}, by)
					_try_do(ctx, task, place.id, _task_minutes(data, h, place.kind, task), [c], cmds)
				elif task == "feed" and place.kind == "coop":
					var cap: float = Animals.feeder_capacity(data, farm, o)
					if o.feeder >= cap * 0.7:
						continue
					var fit := floorf((cap - o.feeder) / per_bag + 1e-9)
					if fit <= 0.0:
						continue
					if feed_bags <= 0.0 and J.truthy(h.get("buyFeed")):
						cmds.append(J.merged({"type": "buy", "farmId": fid, "item": "feed", "qty": fit}, by))
						feed_bags += fit # jeśli zakup się nie uda (brak pieniędzy), fillFeeder zwróci noFeed
					if feed_bags <= 0.0:
						_note_missed(rep, task, place.id, "noFeed")
						continue
					var bags := minf(fit, feed_bags)
					if _try_do(ctx, task, place.id, _task_minutes(data, h, place.kind, task), [J.merged({"type": "fillFeeder", "farmId": fid, "coopId": o.id, "bags": bags}, by)], cmds):
						feed_bags -= bags
				elif task == "feed" and o != null:
					var oa: Variant = o.get("auto")
					if oa != null and J.truthy(oa.get("feedWagon")):
						continue # wóz paszowy robi to sam
					var herd: Array = Rabbits.rabbits_in(farm, o.id) if place.kind == "hutch" else Livestock.beasts_in(farm, o.id)
					if herd.size() == 0:
						continue
					var need: float = Livestock.daily_need(data, farm, o)
					if need <= 0.0 or o.trough >= minf(Livestock.trough_capacity(data, o), need * 1.3) * 0.7:
						continue
					var plan: Array = feed_plan(data, farm, o, Automation.fill_days(data, o))
					if plan.size() == 0:
						_note_missed(rep, task, place.id, "noFeed")
						continue
					var made: Array = []
					for p in plan:
						made.append(J.merged({"type": "feedTrough", "farmId": fid, "buildingId": o.id, "item": p.item, "qty": p.qty}, by))
					_try_do(ctx, task, place.id, _task_minutes(data, h, place.kind, task), made, cmds)
				elif task == "milk" and place.kind == "cowshed":
					if not J.truthy(Livestock.milking_window(state, data)) or J.truthy(Machines.has_tool(farm, "milker")) or Automation.device_for(data, farm, o, "milk") != null:
						continue
					var win: Variant = Livestock.milking_window(state, data)
					var cows: Array = []
					for a in Livestock.beasts_in(farm, o.id):
						var milked: Variant = a.get("milked")
						if J.truthy(Livestock.is_lactating(a)) and not (milked != null and J.truthy(milked.get(win.id))):
							cows.append(a)
					if cows.size() == 0:
						continue
					_try_do(ctx, task, place.id, _task_minutes(data, h, place.kind, task, float(cows.size())), [J.merged({"type": "milk", "farmId": fid, "buildingId": o.id}, by)], cmds)
				elif task == "scraps" and place.kind == "pig" and farm.get("scraps") != null and J.truthy(farm.scraps.get("buckets")):
					_try_do(ctx, task, place.id, _task_minutes(data, h, place.kind, task), [J.merged({"type": "collectScraps", "farmId": fid, "buildingId": o.id}, by)], cmds)
				elif task == "gardenWater" and place.kind == "garden" and Automation.device_for(data, farm, "garden", "water") == null:
					var dry: Array = []
					for b in J.nz(farm.get("beds"), []):
						if J.truthy(b.get("garden")) and J.truthy(b.get("crop")) and b.moisture < 0.3 and not _queued(farm, b.id):
							dry.append(b.id)
					if dry.size() > 0:
						_try_do(ctx, task, place.id, _task_minutes(data, h, place.kind, task, float(dry.size())), [J.merged({"type": "fieldWork", "farmId": fid, "bedIds": dry, "action": "water", "method": "hand"}, by)], cmds)
				elif task == "bees" and place.kind == "apiary":
					_bee_tasks(state, data, farm, h, season, B, ctx, place, cmds, by)
		h["doing"] = {"at": state.time.minute, "list": doing}
	return cmds


## JS: tryDo z beeTasks – czas liczony dla zadania „bees” (units = ile uli / sztuk pracy).
static func _bee_try(ctx: Dictionary, data: Dictionary, h, place, units: float, make: Dictionary, cmds: Array) -> bool:
	return _try_do(ctx, "bees", place.id, _task_minutes(data, h, place.kind, "bees", units), [make], cmds)


## Zadania przy pasiece (rój, miodobranie, dokarmianie, wylotki, leczenie). Bez stroju – odmowa.
static func _bee_tasks(state: Dictionary, data: Dictionary, farm, h, season, B: Dictionary, ctx: Dictionary, place, cmds: Array, by: Dictionary) -> void:
	var fid: Variant = farm.id
	var up: Variant = farm.get("upgrades")
	if not (up != null and J.truthy(up.get("beeSuit"))):
		cmds.append(J.merged({"type": "helperRefuse", "farmId": fid, "reason": "noBeeSuit"}, by))
		_note_missed(ctx.rep, "bees", place.id, "noSuit")
		return
	if J.truthy(farm.get("swarm")):
		_bee_try(ctx, data, h, place, 2.0, J.merged({"type": "catchSwarm", "farmId": fid}, by), cmds)
	if J.includes(B.harvest.seasons, season):
		var any_full := false
		for x in farm.hives:
			if Apiary.hive_honey(x) >= B.harvest.minKg * 2.0:
				any_full = true
				break
		if any_full and J.nz(farm.inventory.get("jar"), 0.0) >= 1.0:
			_bee_try(ctx, data, h, place, float(farm.hives.size()), J.merged({"type": "harvestHoney", "farmId": fid, "hiveId": null}, by), cmds)
	if J.includes(B.feeding.seasons, season) and Automation.device_for(data, farm, "apiary", "feedBees") == null:
		for x in farm.hives:
			if x.stores < B.feeding.winterNeed:
				_bee_try(ctx, data, h, place, 1.0, J.merged({"type": "feedBees", "farmId": fid, "hiveId": x.id, "portions": 1.0}, by), cmds)
	if J.nz(farm.get("beeWater"), 1.0) < 0.6 and Automation.device_for(data, farm, "apiary", "water") == null:
		_bee_try(ctx, data, h, place, 0.5, J.merged({"type": "waterBees", "farmId": fid}, by), cmds)
	if J.includes(B.threats.miceSeasons, season):
		for x in farm.hives:
			if not J.truthy(x.get("entranceReduced")):
				_bee_try(ctx, data, h, place, 0.3, J.merged({"type": "setEntrance", "farmId": fid, "hiveId": x.id, "reduced": true}, by), cmds)
	for x in farm.hives:
		if x.sickUntil <= state.time.minute:
			continue
		if is_beekeeper(data, h):
			_bee_try(ctx, data, h, place, 1.0, J.merged({"type": "treatBees", "farmId": fid, "hiveId": x.id}, by), cmds)
		else:
			_note_missed(ctx.rep, "bees", place.id, "noSkill")


## Obciążenie pomocnika: ile minut pracy dziennie potrzeba w jego rewirze (bez tego, co robią urządzenia)
## vs ile daje radę. Do paska „ile pracy vs ile pracownik daje radę”.
static func helper_load(state: Dictionary, data: Dictionary, farm, h) -> Dictionary:
	normalize_helper(data, farm, h)
	var cfg: Dictionary = data.balance.helper
	var need := 0.0
	var places: Array = []
	for p in Automation.work_places(data, farm):
		if J.includes(h.rewir, p.id):
			places.append(p)
	for task in h.tasks:
		var def: Variant = cfg.taskDefs.get(task)
		if def == null:
			continue
		for p in places:
			if not J.includes(def.kinds, p.kind):
				continue
			var units := 1.0
			var per_day: float = def.perDay
			var o: Variant = p.get("obj")
			var o_auto: Variant = o.get("auto") if o != null else null
			if task == "eggs" and Automation.device_for(data, farm, o, "eggs") != null:
				continue
			if task == "water" and Automation.device_for(data, farm, o, "water") != null:
				continue
			if task == "clean":
				per_day *= Automation.auto_factor(data, o_auto, "dirtFactor")
			if task == "feed":
				if o_auto != null and J.truthy(o_auto.get("feedWagon")):
					continue
				per_day /= Automation.auto_factor(data, o_auto, "capacityFactor")
				if p.kind == "coop":
					per_day *= 0.3 # karmnik kurnika mieści paszę na kilka dni
				var herd := 1
				if p.kind != "coop":
					herd = (Rabbits.rabbits_in(farm, o.id) if p.kind == "hutch" else Livestock.beasts_in(farm, o.id)).size()
				if herd == 0:
					continue
			if task == "milk":
				if J.truthy(Machines.has_tool(farm, "milker")) or Automation.device_for(data, farm, o, "milk") != null:
					continue
				var n := 0
				for a in Livestock.beasts_in(farm, o.id):
					if J.truthy(Livestock.is_lactating(a)):
						n += 1
				units = float(n)
			if task == "scraps" and not J.truthy(farm.get("scraps")):
				continue
			if task == "gardenWater":
				if Automation.device_for(data, farm, "garden", "water") != null:
					continue
				var n := 0
				for b in J.nz(farm.get("beds"), []):
					if J.truthy(b.get("garden")) and J.truthy(b.get("crop")):
						n += 1
				units = float(n)
			if task == "bees":
				units = float(J.nz(farm.get("hives"), []).size())
			need += _task_minutes(data, h, p.kind, task, units) * per_day
	return {"need": J.round(need), "capacity": helper_capacity(data, h)}


## Po każdej akcji gospodarza: nowe / zburzone miejsca w rewirach pomocników.
static func sync_helper_places(data: Dictionary, farm) -> void:
	for h in J.nz(farm.get("helpers"), []):
		normalize_helper(data, farm, h)
		adopt_new_places(data, farm, h)


## Co pomocnik robi teraz (dla widoku: dokąd idzie i jaka ikonka nad głową).
static func helper_now(state: Dictionary, data: Dictionary, farm, h) -> Dictionary:
	normalize_helper(data, farm, h)
	var hour := floorf(GameTime.minute_of_day(state.time.minute, data) / 60.0)
	var working := helper_works_at(data, h, hour)
	var doing: Variant = h.get("doing")
	var recent: Array = doing.list if (doing != null and state.time.minute - doing.at < 150.0) else []
	return {"working": working, "list": recent, "rewir": h.rewir, "tasks": h.tasks}


## Po wykonanym poleceniu pomocnik się uczy.
static func helper_learn(data: Dictionary, farm, name, area) -> void:
	var h: Variant = find_helper(farm, name)
	if h == null or not (J.includes(AREAS, area) or J.eq(area, "bees")):
		return
	h.skills[area] = J.nz(h.skills.get(area), 0.0)
	h.skills[area] = minf(1.0, J.round((h.skills[area] + data.balance.helper.skillPerTask) * 1000.0) / 1000.0)


## Dojarka (maszyna): pół godziny po rozpoczęciu dojenia doi wszystkie obory gospodarstwa.
static func machine_round(state: Dictionary, data: Dictionary, farm, mod) -> Array:
	var bs: Variant = farm.get("buildings")
	if not J.truthy(Machines.has_tool(farm, "milker")) or bs == null or bs.size() == 0:
		return []
	var win: Variant = null
	for m in data.livestock.cow.milkings:
		if J.round(m.from * 60.0) + 30.0 == mod:
			win = m
			break
	if win == null:
		return []
	var out: Array = []
	for b in bs:
		if b.type != "cowshed":
			continue
		var any := false
		for a in Livestock.beasts_in(farm, b.id):
			if J.truthy(Livestock.is_lactating(a)) and not J.truthy(a.milked.get(win.id)):
				any = true
				break
		if any:
			out.append({"type": "milk", "farmId": farm.id, "buildingId": b.id, "byMachine": true})
	return out
