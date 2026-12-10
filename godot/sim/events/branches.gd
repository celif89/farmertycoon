class_name BranchEvents
extends RefCounted
## Zdarzenia losowe etapu 5 (gałęzie: ogródek, króliki, pasieka, sad) – odpowiednik src/sim/events/branches.js.
## Definicje i teksty – src/data/events.json.
## Ten moduł dokłada do silnika z events/events.gd: warunki (requires), szanse, odpalenie, decyzje i wygaśnięcie.
## Zdarzenia: szerszenie, kuna, lis przy wybiegu królików, ucieczka królika, święto miodu, Dziadek Józek,
## urodzaj w sadzie, przymrozek na kwiaty. Rójka i ślimaki są mechaniką gałęzi (apiary.gd, village.gd).
##
## ctx w fire_branch to słownik: { "emit": Callable(state, data, item, farm, text, extra) -> Dictionary,
## "resolve": Callable(state, data, farm, event_id, choice, events), "sev": float, "farmGen": Callable(farm) -> String }.
## log w branch_minute to Callable(state, data, entry).

## Lista identyfikatorów zdarzeń obsługiwanych przez ten moduł.
const BRANCH_EVENTS := ["hornets", "marten", "rabbitFox", "rabbitEscape", "honeyFestival", "dziadekJozek", "orchardBumper", "blossomFrost"]


static func _clamp_rep(v: float) -> float:
	return maxf(0.0, minf(100.0, J.round(v * 100.0) / 100.0))


static func _has_hives(farm: Dictionary) -> bool:
	return J.nz(farm.get("hives"), []).size() > 0


static func _has_rabbits(farm: Dictionary) -> bool:
	for a in Rabbits.all_rabbits(farm):
		if not J.truthy(a.get("escaped")):
			return true
	return false


static func _has_run(data: Dictionary, farm: Dictionary) -> bool:
	for b in J.nz(farm.get("buildings"), []):
		var bd: Variant = data.buildings.get(b.type)
		if bd != null and J.eq(bd.get("species"), "rabbit"):
			var lvl: Variant = J.at(bd.levels, int(b.level - 1.0))
			if lvl != null and J.truthy(lvl.get("run")):
				return true
	return false


static func _fruit_trees(data: Dictionary, farm: Dictionary) -> Array:
	var out: Array = []
	for t in J.nz(farm.get("trees"), []):
		var k: Variant = Orchard.tree_kind(data, t.kind)
		if k != null and J.truthy(k.get("yieldKg")) and t.age >= Orchard.tree_kind(data, t.kind).matureDays:
			out.append(t)
	return out


static func _any_farm(state: Dictionary, fn: Callable) -> bool:
	for f in state.farms:
		if not J.truthy(f.get("bankrupt")) and fn.call(f):
			return true
	return false


## Warunek z events.json → requires (dla scope: village farm = null).
static func branch_requirement(state: Dictionary, data: Dictionary, def, farm) -> Variant:
	match def.get("requires"):
		"hives":
			return _has_hives(farm) if farm != null else _any_farm(state, func(f): return _has_hives(f))
		"rabbits":
			return _has_rabbits(farm) if farm != null else _any_farm(state, func(f): return _has_rabbits(f))
		"rabbitRun":
			return (_has_rabbits(farm) and _has_run(data, farm)) if farm != null else false
		"rabbitsOrHives":
			return (_has_rabbits(farm) or _has_hives(farm)) if farm != null else false
		"fruitTrees":
			return _any_farm(state, func(f): return _fruit_trees(data, f).size() > 0)
		"blossoms":
			return _any_farm(state, func(f): return _fruit_trees(data, f).size() > 0 or _has_strawberry_open(f))
		"honey":
			return _any_farm(state, func(f): return J.keys(J.nz(f.get("honeyTypes"), {})).size() > 0 or _has_hives(f))
		"branches":
			if farm == null:
				return false
			var dev: Variant = farm.get("development")
			var owned: Array = J.nz(dev.get("owned"), []) if dev != null else []
			for id in owned:
				if not String(id).begins_with("poultry"):
					return true
			return false
	return null # nie nasze – decyduje silnik


static func _has_strawberry_open(f: Dictionary) -> bool:
	for b in J.nz(f.get("beds"), []):
		if J.eq(b.get("crop"), "strawberry") and not J.truthy(b.get("cover")):
			return true
	return false


## Mnożnik szansy zdarzenia gałęzi (umiejętności, ulepszenia).
static func branch_chance(state: Dictionary, data: Dictionary, def_id, farm, c) -> Variant:
	c = Params.param(data, farm, "eventChance_" + J.str(def_id), c) # świat: skraj lasu, położenie działki
	if J.eq(def_id, "marten") or J.eq(def_id, "rabbitFox"):
		c = Params.param(data, farm, "rabbitThreat", c)
	if J.eq(def_id, "rabbitEscape") and _has_run(data, farm):
		c *= data.events.defs.rabbitEscape.params.runFactor
	if J.eq(def_id, "dziadekJozek") and J.includes(J.nz(farm.get("firsts"), []), "jozek"):
		c *= data.events.defs.dziadekJozek.params.repeatFactor
	return c


static func _happened(state: Dictionary, data: Dictionary, item: Variant, farm: Variant, text: Variant, extra: Dictionary, emit: Callable) -> Variant:
	return emit.call(state, data, item, farm, text, extra)


## Odpalenie zdarzenia gałęzi. Zwraca true, gdy obsłużone.
static func fire_branch(state: Dictionary, data: Dictionary, item, events, ctx) -> Variant:
	var emit: Callable = ctx.emit
	var resolve: Callable = ctx.resolve
	var sev: float = ctx.sev
	var farm_gen: Callable = ctx.farmGen
	var def: Dictionary = data.events.defs[item.defId]
	var farm: Variant = null
	if J.truthy(item.get("farmId")):
		for f in state.farms:
			if J.eq(f.id, item.farmId):
				farm = f
				break
	var now: float = state.time.minute
	var P: Variant = def.get("params")
	var is_ai: bool = farm != null and J.eq(farm.get("ownerType"), "ai")
	match item.defId:
		"hornets":
			if not _has_hives(farm):
				return true
			var act := {"id": item.id, "defId": "hornets", "farmId": farm.id, "expiresAt": now + def.expiresHours * 60.0, "choices": ["trap", "reduce", "wait"]}
			state.events.active.append(act)
			var text := J.fill_text(def.texts.happenedAi if is_ai else def.texts.happened, {"price": J.str(P.trapPrice) + " zł", "farmGen": farm_gen.call(farm)})
			events.append(_happened(state, data, item, farm, text, {"choices": act.choices, "price": P.trapPrice}, emit))
			if is_ai:
				resolve.call(state, data, farm, act.id, "trap" if farm.cash > P.trapPrice * 4.0 else "reduce", events)
			return true
		"marten":
			# kuna: w klatkach dusi króliki, w pasiece wyjada zapasy z ula
			var rabbits: Array = []
			for a in Rabbits.all_rabbits(farm):
				if not J.truthy(a.get("escaped")):
					rabbits.append(a)
			var hall := false
			for b in J.nz(farm.get("buildings"), []):
				var bd: Variant = data.buildings.get(b.type)
				if bd != null and J.eq(bd.get("species"), "rabbit") and b.level >= P.safeLevel:
					hall = true
					break
			if rabbits.size() > 0 and not (hall and SimRng.random(state) < P.hallSafe):
				var n: float = minf(float(rabbits.size()), maxf(1.0, J.round((P.minKill + SimRng.random(state) * (P.maxKill - P.minKill)) * sev)))
				var victims: Array = []
				var i := 0.0
				while i < n:
					victims.append(J.splice(rabbits, int(floorf(SimRng.random(state) * float(rabbits.size()))), 1)[0])
					i += 1.0
				for v in victims:
					Rabbits.remove_rabbit(state, data, farm, v, "marten")
				Stats.record_stat(state, data, farm, "villageActivity")
				var names := PackedStringArray()
				for v in victims:
					names.append(J.str(v.name))
				var text := J.fill_text(def.texts.happenedAi if is_ai else def.texts.rabbits, {"count": "1 królika" if n == 1.0 else J.str(n) + " króliki", "names": " i ".join(names), "farmGen": farm_gen.call(farm)})
				var ids: Array = []
				for v in victims:
					ids.append(v.id)
				var first: Variant = J.at(victims, 0)
				events.append(_happened(state, data, item, farm, text, {"victims": ids, "buildingId": first.get("buildingId") if first != null else null}, emit))
			elif _has_hives(farm):
				var h: Dictionary = SimRng.pick(state, farm.hives)
				h.stores = maxf(0.0, J.round((h.stores - P.hiveStores * sev) * 1000.0) / 1000.0)
				h["mood"] = maxf(0.0, J.nz(h.get("mood"), 0.8) - 0.3)
				events.append(_happened(state, data, item, farm, J.fill_text(def.texts.happenedAi if is_ai else def.texts.hive, {"farmGen": farm_gen.call(farm)}), {"minor": true, "hiveId": h.id}, emit))
			else:
				events.append(_happened(state, data, item, farm, def.texts.noVictims, {"minor": true}, emit))
			return true
		"rabbitFox":
			var in_run: Array = []
			for a in Rabbits.all_rabbits(farm):
				if not J.truthy(a.get("escaped")) and not J.eq(a.get("role"), "kit"):
					in_run.append(a)
			if in_run.size() == 0 or not _has_run(data, farm):
				return true
			var upg: Variant = farm.get("upgrades")
			if upg != null and J.truthy(upg.get("fenceUpgrade")) and SimRng.random(state) < P.fenceSafe:
				events.append(_happened(state, data, item, farm, def.texts.fence, {"minor": true}, emit))
				return true
			var v: Dictionary = SimRng.pick(state, in_run)
			Rabbits.remove_rabbit(state, data, farm, v, "fox")
			Stats.record_stat(state, data, farm, "foxes")
			events.append(_happened(state, data, item, farm, J.fill_text(def.texts.happenedAi if is_ai else def.texts.happened, {"name": v.name, "farmGen": farm_gen.call(farm)}), {"victims": [v.id], "buildingId": v.get("buildingId")}, emit))
			return true
		"rabbitEscape":
			var candidates: Array = []
			for a in Rabbits.all_rabbits(farm):
				if not J.truthy(a.get("escaped")) and not J.eq(a.get("role"), "kit"):
					candidates.append(a)
			if candidates.size() == 0:
				return true
			var r: Dictionary = SimRng.pick(state, candidates)
			var house: Variant = SimRng.pick(state, P.houses)
			r["escaped"] = {"at": now, "house": house}
			var act := {"id": item.id, "defId": "rabbitEscape", "farmId": farm.id, "animalId": r.id, "house": house, "expiresAt": now + def.expiresHours * 60.0, "choices": ["catch", "pay", "ignore"], "fine": J.round(P.fine * sev)}
			state.events.active.append(act)
			var text := J.fill_text(def.texts.happenedAi if is_ai else def.texts.happened, {"name": r.name, "fine": J.str(act.fine) + " zł", "farmGen": farm_gen.call(farm)})
			events.append(_happened(state, data, item, farm, text, {"animalId": r.id, "house": house, "choices": act.choices, "fine": act.fine}, emit))
			if is_ai:
				resolve.call(state, data, farm, act.id, "catch", events)
			return true
		"honeyFestival":
			# święto miodu: na najbliższym targu miód schodzi jak świeże bułeczki + konkurs na najlepszy miód
			var day := GameTime.day_of(now, data)
			state.market["boost"] = {"fromDay": day, "items": P.items, "factor": P.demandFactor}
			var day_start: float = GameTime.day_start_minute(day, data)
			var act := {"id": item.id, "defId": "honeyFestival", "farmId": null, "entrants": [], "contestAt": day_start + P.contestHour * 60.0, "expiresAt": day_start + P.contestHour * 60.0 + 1.0, "choices": ["enter", "skip"]}
			for f in state.farms:
				if J.eq(f.ownerType, "ai") and not J.truthy(f.get("bankrupt")) and J.keys(J.nz(f.get("honeyTypes"), {})).size() > 0:
					act.entrants.append(f.id)
			state.events.active.append(act)
			events.append(_happened(state, data, item, null, def.texts.happened, {"choices": act.choices}, emit))
			return true
		"dziadekJozek":
			# stary sąsiad przychodzi z radą i drobnym prezentem dopasowanym do tego, co hodujesz
			var dev: Variant = farm.get("development")
			var owned: Array = J.nz(dev.get("owned"), []) if dev != null else []
			var gifts: Array = []
			for gg in P.gifts:
				if not J.truthy(gg.get("requires")) or J.includes(owned, gg.requires):
					gifts.append(gg)
			var g: Dictionary = SimRng.pick(state, gifts if gifts.size() > 0 else P.gifts)
			farm.inventory[g.item] = J.nz(farm.inventory.get(g.item), 0.0) + g.qty
			farm.reputation = _clamp_rep(farm.reputation + P.rep)
			Progression.add_xp_raw(data, farm, P.xp, "dziadekJozek", events)
			if not J.includes(J.nz(farm.get("firsts"), []), "jozek"):
				farm.firsts.append("jozek")
			var text := J.fill_text(g.text, {"qty": g.qty})
			events.append(_happened(state, data, item, farm, J.str(def.texts.happened) + " " + text, {"minor": true, "item": g.item, "qty": g.qty}, emit))
			return true
		"orchardBumper":
			var hit := 0.0
			for f in state.farms:
				for t in _fruit_trees(data, f):
					if t.fruit > 0.0 and not J.truthy(t.get("picked")):
						t.fruit = J.round(t.fruit * P.factor * 100.0) / 100.0
						hit += 1.0
			if hit == 0.0:
				return true
			events.append(_happened(state, data, item, null, def.texts.happened, {"minor": true}, emit))
			return true
		"blossomFrost":
			var hit := 0.0
			for f in state.farms:
				if J.truthy(f.get("bankrupt")):
					continue
				hit += Orchard.blossom_frost(state, data, f, P.loss * sev)
				# truskawki kwitnące na grządkach bez tunelu też marzną
				var r: Dictionary = Fields.damage_beds(state, data, f, [P.bedDamage[0] * sev, P.bedDamage[1] * sev], func(b): return J.eq(b.get("crop"), "strawberry") and not J.truthy(b.get("cover")) and b.growth > 0.2 and b.growth < 0.9)
				hit += float(r.beds.size())
			if hit == 0.0:
				return true
			events.append(_happened(state, data, item, null, def.texts.happened, {}, emit))
			return true
	return false


## Co minutę: konkurs miodów.
static func branch_minute(state: Dictionary, data: Dictionary, act, events, log) -> Variant:
	if not J.eq(act.defId, "honeyFestival") or J.truthy(act.get("contestDone")) or state.time.minute < act.contestAt:
		return null
	act["contestDone"] = true
	var def: Dictionary = data.events.defs.honeyFestival
	var P: Dictionary = def.params
	var entrants: Array = []
	for id in act.entrants:
		var f: Variant = null
		for x in state.farms:
			if J.eq(x.id, id):
				f = x
				break
		if f == null:
			continue
		var has_honey := false
		for i in P.items:
			if J.nz(f.inventory.get(i), 0.0) > 0.0:
				has_honey = true
				break
		if has_honey:
			entrants.append(f)
	var active: Array = []
	for a in state.events.active:
		if not is_same(a, act):
			active.append(a)
	state.events.active = active
	if entrants.size() == 0:
		events.append({"type": "eventExpired", "defId": "honeyFestival", "eventId": act.id, "farmId": null, "text": def.texts.noEntrants})
		return null
	# ocena: liczba rodzajów miodu (×2) + słoiki w magazynie (do 10) + los
	var scored: Array = []
	for f in entrants:
		var jars := 0.0
		for i in P.items:
			jars += J.nz(f.inventory.get(i), 0.0)
		var s: float = float(J.keys(J.nz(f.get("honeyTypes"), {})).size()) * 2.0 + minf(10.0, jars) / 2.0 + SimRng.random(state) * 2.0
		scored.append({"f": f, "s": s})
	J.sort(scored, func(a, b): return b.s - a.s)
	var best: Dictionary = scored[0].f
	Economy.earn(best, P.prize, "prizes")
	best.stats["honeyWins"] = J.nz(best.stats.get("honeyWins"), 0.0) + 1.0
	best.reputation = _clamp_rep(best.reputation + P.rep)
	Stats.record_stat(state, data, best, "contestsWon")
	Progression.add_xp(data, best, "contestWin", 1.0, events)
	var owner: Variant = "Ty" if J.eq(best.ownerType, "player") else J.nz(best.get("owner"), best.get("name"))
	var text := J.fill_text(def.texts.winner, {"owner": owner, "prize": J.str(P.prize) + " zł"})
	log.call(state, data, {"defId": "honeyFestival", "farmId": best.id, "text": text})
	var player: Variant = null
	for f in state.farms:
		if J.eq(f.ownerType, "player"):
			player = f
			break
	events.append({
		"type": "contestResult", "defId": "honeyFestival", "farmId": best.id, "winnerId": best.id, "winnerFarmId": best.id, "prize": P.prize, "text": text,
		"title": "Konkurs miodów", "icon": "🍯", "playerEntered": player != null and J.includes(act.entrants, player.id),
	})
	return null


## Wygaśnięcie zdarzenia bez decyzji. Zwraca true, gdy obsłużone.
static func expire_branch(state: Dictionary, data: Dictionary, act, events, farm) -> Variant:
	var def: Variant = data.events.defs.get(act.defId)
	if J.eq(act.defId, "hornets"):
		if farm != null:
			_hornet_loss(data, farm, def.params.loss)
		events.append({"type": "eventExpired", "defId": act.defId, "eventId": act.id, "farmId": act.farmId, "text": def.texts.expired})
		return true
	if J.eq(act.defId, "rabbitEscape"):
		var r: Variant = Livestock.find_beast(farm, act.animalId) if farm != null else null
		if r != null and J.truthy(r.get("escaped")):
			Rabbits.remove_rabbit(state, data, farm, r, "escaped")
		if farm != null:
			farm.reputation = _clamp_rep(farm.reputation + def.params.rep)
		var rname: Variant = r.get("name") if r != null else null
		events.append({"type": "eventExpired", "defId": act.defId, "eventId": act.id, "farmId": act.farmId, "animalId": act.animalId, "text": J.fill_text(def.texts.expired, {"name": J.nz(rname, "Królik")})})
		return true
	return J.includes(BRANCH_EVENTS, act.defId)


static func _hornet_loss(data: Dictionary, farm: Dictionary, loss: float) -> void:
	for h in J.nz(farm.get("hives"), []):
		h.strength = J.round(h.strength * (1.0 - loss) * 1000.0) / 1000.0


## Decyzja gracza/bota. Zwraca { text } albo { error } albo null (nie nasze zdarzenie).
static func resolve_branch(state: Dictionary, data: Dictionary, farm, act, choice, events) -> Variant:
	var def: Variant = data.events.defs.get(act.defId)
	var P: Variant = def.get("params") if def != null else null
	match act.defId:
		"hornets":
			if J.eq(choice, "trap"):
				if not Economy.can_spend(data, farm, P.trapPrice):
					return {"error": "notEnoughCash"}
				Economy.spend(farm, P.trapPrice, "animals")
			elif J.eq(choice, "reduce"):
				for h in J.nz(farm.get("hives"), []):
					h["entranceReduced"] = true
				_hornet_loss(data, farm, P.loss * P.reduceFactor)
			else:
				_hornet_loss(data, farm, P.loss)
			Progression.add_xp(data, farm, "eventResolved", 1.0, events)
			return {"text": def.texts.get(choice) if choice != null else null}
		"rabbitEscape":
			var r: Variant = Livestock.find_beast(farm, act.animalId)
			var rname: Variant = r.get("name") if r != null else null
			if J.eq(choice, "catch"):
				if r != null:
					r.escaped = null
				farm.reputation = _clamp_rep(farm.reputation + P.repGood)
				Progression.add_xp(data, farm, "miniTask", 1.0, events)
				Stats.record_stat(state, data, farm, "miniTasks")
				events.append({"type": "rabbitCaught", "farmId": farm.id, "animalId": act.animalId, "name": rname})
			elif J.eq(choice, "pay"):
				if not Economy.can_spend(data, farm, act.fine):
					return {"error": "notEnoughCash"}
				Economy.spend(farm, act.fine, "other")
				if r != null:
					r.escaped = null # sąsiad sam odniósł uciekiniera
				events.append({"type": "rabbitCaught", "farmId": farm.id, "animalId": act.animalId, "name": rname})
			else:
				if r != null:
					Rabbits.remove_rabbit(state, data, farm, r, "escaped")
				farm.reputation = _clamp_rep(farm.reputation + P.rep)
			Progression.add_xp(data, farm, "eventResolved", 1.0, events)
			var tmpl: Variant = def.texts.get(choice) if choice != null else null
			return {"text": J.fill_text(tmpl, {"name": J.nz(rname, "Królik")})}
		"honeyFestival":
			if J.eq(choice, "enter") and not J.includes(act.entrants, farm.id):
				act.entrants.append(farm.id)
			if J.eq(choice, "skip"):
				var kept: Array = []
				for id in act.entrants:
					if not J.eq(id, farm.id):
						kept.append(id)
				act.entrants = kept
			var decided: Array = J.nz(act.get("decided"), []).duplicate()
			decided.append(farm.id)
			act["decided"] = decided
			return {"text": def.texts.entered if J.eq(choice, "enter") else def.texts.skipped, "keep": true}
	return null
