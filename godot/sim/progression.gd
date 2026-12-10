class_name Progression
extends RefCounted
## Doświadczenie (PD), poziomy, odblokowania i drzewko umiejętności – odpowiednik src/sim/progression.js.
## Liczby w src/data/progression.json i src/data/skills.json.


## Ile PD potrzeba, żeby z poziomu `level` wejść na następny.
static func xp_for_next_level(data: Dictionary, level) -> float:
	var c: Dictionary = data.progression.xpCurve
	return J.round(c.base * pow(level, c.exponent))


## Łączna liczba PD potrzebna do osiągnięcia poziomu `level` od zera.
static func total_xp_for_level(data: Dictionary, level) -> float:
	var sum := 0.0
	var l := 1.0
	while l < level:
		sum += xp_for_next_level(data, l)
		l += 1.0
	return sum


## Postęp w obrębie poziomu: { level, into, need }.
static func level_progress(data: Dictionary, farm) -> Dictionary:
	var base := total_xp_for_level(data, farm.level)
	return {"level": farm.level, "into": farm.xp - base, "need": xp_for_next_level(data, farm.level)}


## Na którym poziomie odblokowuje się dana rzecz (np. 'land'); null = od początku albo w drzewku rozwoju.
static func unlock_level(data: Dictionary, feature) -> Variant:
	for e in J.entries(data.progression.unlocks):
		if J.includes(e[1], feature):
			return J.num(e[0])
	return null


# ---------- drzewko rozwoju gospodarstwa (etap 5, src/data/development.json) ----------
static var _rung_index: Variant = null # dane są stałe – indeks liczymy raz (dla danych z testów – od nowa)


static func _index(data: Dictionary) -> Dictionary:
	var dev: Variant = data.get("development")
	if _rung_index != null and is_same(_rung_index.data, dev):
		return _rung_index
	var rungs := {}
	var by_feature := {}
	var branches: Array = dev.get("branches", []) if dev != null else []
	for br in branches:
		for i in br.rungs.size():
			var r: Dictionary = br.rungs[i]
			rungs[r.id] = J.merged(r, {"branch": br, "step": float(i)})
			for f in J.nz(r.get("unlocks"), []):
				if not by_feature.has(f):
					by_feature[f] = []
				by_feature[f].append(r.id)
	_rung_index = {"data": dev, "rungs": rungs, "byFeature": by_feature}
	return _rung_index


static func rung_def(data: Dictionary, id) -> Variant:
	if id == null:
		return null
	return _index(data).rungs.get(id)


## Szczeble, które odblokowują daną funkcję (pusta lista = funkcja spoza drzewka).
static func rungs_for(data: Dictionary, feature) -> Array:
	if feature == null:
		return []
	return J.nz(_index(data).byFeature.get(feature), [])


static func owns_rung(farm, id) -> bool:
	var dev: Variant = farm.get("development")
	return dev != null and J.includes(dev.owned, id)


## Czy funkcja jest dostępna: funkcje z drzewka rozwoju – po kupionym szczeblu (dowolnej gałęzi, która ją daje),
## pozostałe – od poziomu gospodarza (progression.json → unlocks).
static func is_unlocked(data: Dictionary, farm, feature) -> bool:
	if not J.truthy(feature) or J.truthy(farm.get("unlockAll")):
		return true # piaskownica: wszystko odblokowane
	var rungs := rungs_for(data, feature)
	if rungs.size() > 0:
		for id in rungs:
			if owns_rung(farm, id):
				return true
		return false
	var lvl: Variant = unlock_level(data, feature)
	return lvl == null or farm.level >= lvl


## Podpowiedź „skąd to wziąć” do okien: „Rozwój: Drób → Wylęg” albo „od poziomu 4”.
static func unlock_hint(data: Dictionary, feature) -> String:
	var id: Variant = J.at(rungs_for(data, feature), 0)
	if J.truthy(id):
		var r: Dictionary = rung_def(data, id)
		return "w Rozwoju: %s %s → %s" % [J.str(r.branch.get("icon")), J.str(r.branch.get("name")), J.str(r.get("name"))]
	var lvl: Variant = unlock_level(data, feature)
	return ("od poziomu " + J.str(lvl)) if J.truthy(lvl) else ""


## Czy spełniony jest jeden warunek szczebla: { rung } | { anyOf: [...] } | { item, qty }.
static func _requirement_met(farm, req) -> bool:
	if J.truthy(req.get("rung")):
		return owns_rung(farm, req.rung)
	if J.truthy(req.get("anyOf")):
		for r in req.anyOf:
			if _requirement_met(farm, r):
				return true
		return false
	if J.truthy(req.get("item")):
		return J.nz(farm.inventory.get(req.item), 0.0) >= J.nz(req.get("qty"), 1.0)
	return true


## Czy można kupić szczebel: { ok, reason }.
static func can_buy_rung(data: Dictionary, farm, id) -> Dictionary:
	var r: Variant = rung_def(data, id)
	if r == null:
		return {"ok": false, "reason": "unknownRung"}
	if owns_rung(farm, id):
		return {"ok": false, "reason": "rungOwned"}
	var prev: Variant = J.at(r.branch.rungs, int(r.step) - 1) if r.step >= 1.0 else null
	if prev != null and not owns_rung(farm, prev.id):
		return {"ok": false, "reason": "rungLocked"}
	for q in J.nz(r.get("requires"), []):
		if not _requirement_met(farm, q):
			return {"ok": false, "reason": "rungRequires"}
	var dev: Variant = farm.get("development")
	var points: Variant = dev.get("points") if dev != null else null
	if J.nz(points, 0.0) < J.nz(r.get("points"), 1.0):
		return {"ok": false, "reason": "noDevPoints"}
	if farm.cash + 1e-9 < J.nz(r.get("cash"), 0.0):
		return {"ok": false, "reason": "notEnoughCash"}
	return {"ok": true}


## Szczeble, które odpowiadają poziomowi ze starej drabiny (progression.json → legacyUnlocks):
## każda gałąź do ostatniego szczebla z funkcją odblokowaną na tym poziomie (z poprzednimi).
## Używa tego migracja starych zapisów (i testy, które ustawiają poziom wprost).
static func legacy_rungs(data: Dictionary, level) -> Array:
	var had := {}
	for e in J.entries(J.nz(data.progression.get("legacyUnlocks"), {})):
		if J.num(e[0]) <= level:
			for f in e[1]:
				had[f] = true
	var owned: Array = []
	for br in data.development.branches:
		var last := 0 if br.id == "poultry" else -1 # kurnik był zawsze
		for i in br.rungs.size():
			var r: Dictionary = br.rungs[i]
			for f in J.nz(r.get("unlocks"), []):
				if had.has(f):
					last = maxi(last, i)
					break
		for i in range(0, last + 1):
			owned.append(br.rungs[i].id)
	return owned


## Ustawia poziom gospodarza razem ze szczeblami ze starej drabiny (testy, panel F9).
static func set_legacy_level(data: Dictionary, farm, level) -> void:
	farm.level = level
	var owned: Array = []
	for id in farm.development.owned:
		if not J.includes(owned, id):
			owned.append(id)
	for id in legacy_rungs(data, level):
		if not J.includes(owned, id):
			owned.append(id)
	farm.development.owned = owned


## Pusty stan rozwoju (nowe gospodarstwo).
static func create_development(start = "kurnik", free_rungs = []) -> Dictionary:
	return {"start": start, "points": 0.0, "owned": free_rungs.duplicate()}


## Funkcje odblokowane przez szczebel (nazwy do okien).
static func rung_unlock_names(data: Dictionary, id) -> Array:
	var r: Variant = rung_def(data, id)
	var out: Array = []
	var list: Array = J.nz(r.get("unlocks"), []) if r != null else []
	for f in list:
		out.append(J.nz(data.progression.unlockNames.get(f), f))
	return out


## Odblokowania na danym poziomie (lista nazw).
static func unlocks_at(data: Dictionary, level) -> Array:
	var out: Array = []
	for id in J.nz(data.progression.unlocks.get(J.str(level)), []):
		out.append({"id": id, "name": J.nz(data.progression.unlockNames.get(id), id)})
	return out


## Dodaje PD (ilość = progression.json → xp[reason] × qty). Zwraca zdarzenia (awanse).
## reason – klucz z progression.json → xp, np. 'eggCollected'
static func add_xp(data: Dictionary, farm, reason, qty = 1.0, events = []) -> Array:
	if not data.progression.xp.has(reason):
		push_error("Nieznane źródło PD: %s" % J.str(reason))
		return events
	var per: Variant = data.progression.xp[reason]
	return add_xp_raw(data, farm, J.num(per) * qty, reason, events)


static func add_xp_raw(data: Dictionary, farm, amount, reason, events = []) -> Array:
	if amount <= 0.0:
		return events
	farm.xp += amount
	events.append({"type": "xpGained", "farmId": farm.id, "amount": amount, "reason": reason})
	while farm.level < data.progression.maxLevel and farm.xp >= total_xp_for_level(data, farm.level + 1.0):
		farm.level += 1.0
		farm.skillPoints += 1.0
		var dev_data: Variant = data.get("development")
		var dev: float = J.nz(dev_data.get("pointsPerLevel") if dev_data != null else null, 0.0)
		if J.truthy(farm.get("development")):
			farm.development.points += dev
		events.append({"type": "levelUp", "farmId": farm.id, "level": farm.level, "unlocks": unlocks_at(data, farm.level), "devPoints": dev})
	return events


## Premia za pierwszy raz (np. pierwsza sprzedaż na targu).
static func mark_first(data: Dictionary, farm, key, events = []) -> Array:
	if J.includes(farm.firsts, key):
		return events
	farm.firsts.append(key)
	events.append({"type": "firstTime", "farmId": farm.id, "key": key, "title": J.nz(data.progression.firsts.get(key), key)})
	return add_xp(data, farm, "firstTime", 1.0, events)


# ---------- umiejętności ----------
static func skill_node(data: Dictionary, id) -> Variant:
	return J.find(data.skills.nodes, func(n): return J.eq(n.id, id))


## Czy można wykupić umiejętność: { ok, reason }.
static func can_learn_skill(data: Dictionary, farm, id) -> Dictionary:
	var node: Variant = skill_node(data, id)
	if node == null:
		return {"ok": false, "reason": "unknownSkill"}
	if J.includes(farm.skills, id):
		return {"ok": false, "reason": "skillOwned"}
	if farm.skillPoints < node.cost:
		return {"ok": false, "reason": "noSkillPoints"}
	for r in node.requires:
		if not J.includes(farm.skills, r):
			return {"ok": false, "reason": "skillLocked"}
	return {"ok": true}
