extends RefCounted
## Etap 7.3 (tylko Godot): drogi do potęgi, czyli warunki zwycięstwa. Dane: potega.json → glory.
## Stan: farm.glory = { steps: {id kroku: dzień zaliczenia}, roads: {id drogi: dzień zwycięstwa}, all: dzień | null }.
##
## Krok zalicza się sam, gdy gracz osiągnie liczbę, i zostaje na zawsze (majątek może potem spaść). Cztery kroki drogi = zwycięstwo.
## Tu jest też wspólne otwieranie „potęgi” i jej zegar: plebiscyt (league.gd), zarządca (manager.gd), kroki.
##
## Zdarzenia: gloryStep { step, road }, gloryWon { road, count, all }.

const League := preload("res://sim/league.gd")
const Manager := preload("res://sim/manager.gd")
const Deals := preload("res://sim/deals.gd")
const Agromax := preload("res://sim/agromax.gd")
const Processing := preload("res://sim/processing.gd")


static func of(farm: Variant) -> Variant:
	return farm.glory if farm is Dictionary and farm.get("glory") is Dictionary else null


## Otwiera plebiscyt i drogi do potęgi. Kroki zrobione wcześniej zaliczają się od razu, po cichu.
static func open(state: Dictionary, data: Dictionary, farm: Dictionary, events: Array) -> void:
	if of(farm) != null:
		return
	League.open(state, data, farm, events)
	farm["glory"] = {"steps": {}, "roads": {}, "all": null}
	_check(state, data, farm, [])


static func road_def(data: Dictionary, id: Variant) -> Variant:
	return J.find(data.potega.glory.roads, func(r: Dictionary) -> bool: return J.eq(r.id, id))


## Obecna wartość miary kroku.
static func metric(state: Dictionary, data: Dictionary, farm: Dictionary, step: Dictionary) -> float:
	var L: Dictionary = farm.league
	match step.metric:
		"reviews":
			return float(L.reviews)
		"podium":
			return float(L.medals["1"]) + float(L.medals["2"]) + float(L.medals["3"])
		"wins":
			return float(L.medals["1"])
		"titles":
			return float(L.titles.size())
		"wealth":
			return maxf(0.0, Ranking.farm_wealth(data, farm, state))
		"trustAll":
			return float(data.region.order.filter(func(v: String) -> bool: return Deals.trust(farm, v) + 1e-6 >= float(step.min)).size())
		"contracts":
			var n := 0.0
			for v in farm.region.done:
				n += float(farm.region.done[v])
			return n
		"own":
			return float(Agromax.own_villages(data, farm))
		"made":
			return Processing.made_total(farm)
		"kinds":
			return float(farm.workshop.made.size())
		"sold":
			var s := 0.0
			for v in data.region.order:
				s += float(J.nz(farm.region.soldCats.get("%s:homemade" % v), 0.0))
			return s
	return 0.0


## Drogi z postępem: [{ def, done, won, steps: [{ def, done, value }] }] – dla okna.
static func progress(state: Dictionary, data: Dictionary, farm: Dictionary) -> Array:
	var G: Dictionary = farm.glory
	var out: Array = []
	for r in data.potega.glory.roads:
		var steps: Array = []
		for s in r.steps:
			var done: bool = G.steps.has(s.id)
			steps.append({"def": s, "done": done, "value": float(s.goal) if done else minf(float(s.goal), metric(state, data, farm, s))})
		out.append({"def": r, "done": steps.filter(func(s: Dictionary) -> bool: return s.done).size(), "won": G.roads.has(r.id), "steps": steps})
	return out


static func _check(state: Dictionary, data: Dictionary, farm: Dictionary, events: Array) -> void:
	var G: Dictionary = farm.glory
	var day := GameTime.day_of(state.time.minute, data)
	var seen := {}
	for r in data.potega.glory.roads:
		var left := 0
		for s in r.steps:
			if G.steps.has(s.id):
				continue
			if not seen.has(s.metric) or s.has("min"):
				seen[s.metric] = metric(state, data, farm, s)
			if float(seen[s.metric]) + 1e-6 >= float(s.goal):
				G.steps[s.id] = day
				events.append({"type": "gloryStep", "farmId": farm.id, "road": r.id, "step": s.id})
			else:
				left += 1
		if left == 0 and not G.roads.has(r.id):
			G.roads[r.id] = day
			if float(r.cash) > 0.0:
				Economy.earn(farm, float(r.cash), "prizes")
			farm.reputation = clampf(float(farm.reputation) + float(J.nz(r.get("rep"), 0.0)), 0.0, 100.0)
			var all: bool = G.roads.size() == data.potega.glory.roads.size()
			if all:
				G.all = day
			events.append({"type": "gloryWon", "farmId": farm.id, "road": r.id, "count": float(G.roads.size()), "all": all})


## Co minutę (z rules.gd).
static func glory_minute(state: Dictionary, data: Dictionary, events: Array, mod: float) -> void:
	if not state.get("region") is Dictionary or (mod != 0.0 and fmod(mod, 30.0) != 0.0):
		return
	for farm in state.farms:
		if not farm.get("region") is Dictionary or J.truthy(farm.get("bankrupt")):
			continue
		# bez fabuły wszystko otwiera się samo, od ustalonego poziomu (w piaskownicy tylko zarządca)
		var S: Variant = farm.get("story")
		if not (S is Dictionary and J.truthy(S.on)) and mod == 480.0 and float(farm.level) >= float(data.potega.openLevel):
			Manager.open(data, farm, events)
			if not J.eq(J.nz(state.get("mode"), {}).get("type"), "sandbox"):
				open(state, data, farm, events)
		League.league_minute(state, data, farm, events, mod)
		if of(farm) != null and fmod(mod, 60.0) == 0.0:
			_check(state, data, farm, events)
