class_name Machines
extends RefCounted
## Maszyny: ciągnik (stary albo nowy), narzędzia, paliwo, zużycie, awarie i naprawy u mechanika.
## Kombajn można wynająć od sąsiada na żniwa (usługa za opłatą za zagon).
## Odpowiednik src/sim/farming/machines.js.

## Number.MAX_SAFE_INTEGER (2^53 - 1) – liczone, bo Godot źle czyta taki literał.
const MAX_SAFE_INTEGER := float((1 << 53) - 1)


## JS: createMachinesState()
static func create_machines_state() -> Dictionary:
	return {"tractor": null, "tools": {}, "combineRental": null}


static func _tractor(farm: Variant) -> Variant:
	var m: Variant = farm.get("machines")
	return m.get("tractor") if m != null else null


## JS: hasTractor(farm)
static func has_tractor(farm) -> bool:
	return J.truthy(_tractor(farm))


## JS: hasTool(farm, tool)
static func has_tool(farm, tool_v) -> bool:
	var m: Variant = farm.get("machines")
	if m == null or m.get("tools") == null:
		return false
	return J.truthy(m.tools.get(tool_v))


## JS: tractorReady(state, farm)
static func tractor_ready(state: Dictionary, farm) -> bool:
	var t: Variant = _tractor(farm)
	if not J.truthy(t):
		return false
	var bu: Variant = t.get("brokenUntil")
	return not (bu != null and bu > state.time.minute)


## JS: tractorDef(data, farm)
static func tractor_def(data: Dictionary, farm) -> Variant:
	var t: Variant = _tractor(farm)
	return data.machines.tractors.get(t.model) if J.truthy(t) else null


## Paliwo potrzebne na pracę (z umiejętnością „Oszczędny traktorzysta”).
static func fuel_need(data: Dictionary, farm, base) -> float:
	return J.round(Params.param(data, farm, "fuelUse", base) * 10.0) / 10.0


## Czy ciągnik zepsuje się przy tej pracy. Zużycie zawsze.
static func roll_breakdown(state: Dictionary, data: Dictionary, farm) -> bool:
	var t: Dictionary = farm.machines.tractor
	var def: Dictionary = data.machines.tractors[t.model]
	var chance: float = Params.param(data, farm, "breakChance", def.breakChance * (1.5 - t.condition))
	t.condition = maxf(0.1, J.round((t.condition - def.wear) * 1000.0) / 1000.0)
	t["hours"] = J.nz(t.get("hours"), 0.0) + 1.0
	if SimRng.random(state) < chance:
		t["broken"] = true
		t["brokenUntil"] = MAX_SAFE_INTEGER
		return true
	return false


## Wartość maszyn do rankingu (część ceny zakupu).
static func machines_value(data: Dictionary, farm) -> float:
	var m: Variant = farm.get("machines")
	if not J.truthy(m):
		return 0.0
	var v := 0.0
	if J.truthy(m.get("tractor")):
		var def: Dictionary = data.machines.tractors[m.tractor.model]
		v += def.price * def.value * (0.5 + 0.5 * m.tractor.condition)
	for e in J.entries(J.nz(m.get("tools"), {})):
		if J.truthy(e[1]):
			var td: Variant = data.machines.tools.get(e[0])
			var price: Variant = td.get("price") if td != null else null
			v += J.nz(price, 0.0) * 0.6
	return v
