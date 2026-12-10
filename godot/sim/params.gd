class_name Params
extends RefCounted
## Parametry symulacji z modyfikatorami – odpowiednik src/sim/params.js.
## Umiejętności (skills.json) i poziom trudności (difficulty.json) NIE są sprawdzane
## w kodzie przez if-y – zamiast tego każda liczba, którą mogą zmienić, przechodzi przez param().
## Przykład: param(data, farm, "layRate", 0.8) → 0.88, jeśli gospodarz ma „Dobrą nioskę”.


## Wszystkie efekty umiejętności danego gospodarstwa dla parametru `name`.
static func _skill_effects(data: Dictionary, farm: Variant, name: String) -> Array:
	var out: Array = []
	if not J.truthy(farm):
		return out
	for id in farm.skills:
		var node: Variant = null
		for n in data.skills.nodes:
			if n.id == id:
				node = n
				break
		if node == null:
			continue
		for e in node.effects:
			if J.eq(e.get("param"), name):
				out.append(e)
	# etap 5: szczeble drzewka rozwoju też mogą mieć efekty (np. „Tucz na skalę” – szybszy przyrost)
	var dev: Variant = farm.get("development")
	var owned: Array = dev.get("owned", []) if dev != null else []
	for id in owned:
		var dev_data: Variant = data.get("development")
		var branches: Array = dev_data.get("branches", []) if dev_data != null else []
		for br in branches:
			var r: Variant = null
			for x in br.rungs:
				if x.id == id:
					r = x
					break
			if r != null and r.get("effects") != null:
				for e in r.effects:
					if J.eq(e.get("param"), name):
						out.append(e)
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
