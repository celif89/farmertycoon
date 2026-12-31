class_name Params
extends RefCounted
## Parametry symulacji z modyfikatorami – odpowiednik src/sim/params.js.
## Umiejętności (skills.json) i poziom trudności (difficulty.json) NIE są sprawdzane
## w kodzie przez if-y – zamiast tego każda liczba, którą mogą zmienić, przechodzi przez param().
## Przykład: param(data, farm, "layRate", 0.8) → 0.88, jeśli gospodarz ma „Dobrą nioskę”.


## Indeks efektów: parametr → { id umiejętności: [efekty] } i parametr → { id szczebla: [efekty] }. Budowany raz z danych –
## param() woła się tysiące razy na dzień gry, a przeszukiwanie całego drzewka za każdym razem przycinało grę.
static var _src_skills: Variant = null
static var _src_dev: Variant = null
static var _by_skill := {}
static var _by_rung := {}


static func _put(index: Dictionary, id: Variant, effects: Variant) -> void:
	if effects == null:
		return
	for e in effects:
		var p: Variant = e.get("param")
		if not index.has(p):
			index[p] = {}
		if not index[p].has(id):
			index[p][id] = []
		index[p][id].append(e)


static func _build_index(data: Dictionary) -> void:
	_src_skills = data.skills
	_src_dev = data.get("development")
	_by_skill = {}
	_by_rung = {}
	var seen := {}
	for n in data.skills.nodes:
		if not seen.has(n.id): # jak „znajdź pierwszy” w JS
			seen[n.id] = true
			_put(_by_skill, n.id, n.effects)
	for br in (_src_dev.get("branches", []) if _src_dev != null else []):
		var in_branch := {}
		for r in br.rungs:
			if not in_branch.has(r.id):
				in_branch[r.id] = true
				_put(_by_rung, r.id, r.get("effects"))


## Wszystkie efekty umiejętności danego gospodarstwa dla parametru `name` (kolejność jak w JS: umiejętności, szczeble, modyfikatory).
static func _skill_effects(data: Dictionary, farm: Variant, name: Variant) -> Array:
	var out: Array = []
	if not J.truthy(farm):
		return out
	if not is_same(_src_skills, data.skills) or not is_same(_src_dev, data.get("development")):
		_build_index(data)
	var skills: Variant = _by_skill.get(name)
	if skills != null:
		for id in farm.skills:
			if skills.has(id):
				out.append_array(skills[id])
	# etap 5: szczeble drzewka rozwoju też mogą mieć efekty (np. „Tucz na skalę” – szybszy przyrost)
	var rungs: Variant = _by_rung.get(name)
	if rungs != null:
		var dev: Variant = farm.get("development")
		for id in (dev.get("owned", []) if dev != null else []):
			if rungs.has(id):
				out.append_array(rungs[id])
	# modyfikatory gospodarstwa: start, scenariusz, gleba (zwykła lista { param, op, value } w stanie)
	var mods: Variant = farm.get("mods")
	if mods != null:
		for e in mods:
			if J.eq(e.get("param"), name):
				out.append(e)
	return out


## Wartość parametru po zastosowaniu umiejętności gospodarstwa.
static func param(data: Dictionary, farm: Variant = null, name: Variant = null, base: Variant = 0.0) -> Variant:
	var value: Variant = base
	for e in _skill_effects(data, farm, name):
		if e.op == "mul":
			value *= e.value
		elif e.op == "add":
			value += e.value
	return value


## Parametr poziomu trudności (gotówka startowa, częstość zdarzeń, agresja botów...).
static func difficulty_param(state: Dictionary, name: String) -> Variant:
	return state.settings.difficulty.params.get(name)


## Rozwiązuje ustawienia trudności: preset albo własne ustawienia.
static func resolve_difficulty(data: Dictionary, level: Variant = null, custom: Variant = null) -> Dictionary:
	if level == null:
		level = data.difficulty.default
	var preset: Variant = null
	for l in data.difficulty.levels:
		if J.eq(l.id, level):
			preset = l
			break
	if preset == null:
		for l in data.difficulty.levels:
			if l.id == data.difficulty.default:
				preset = l
				break
	if J.eq(level, "custom") and J.truthy(custom):
		var base: Variant = null
		for l in data.difficulty.levels:
			if l.id == data.difficulty.default:
				base = l
				break
		return {"level": "custom", "rank": 3.0, "params": J.merged(base.params, custom)}
	return {"level": preset.id, "rank": preset.rank, "params": preset.params.duplicate()}
