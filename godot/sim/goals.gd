class_name Goals
extends RefCounted
## Cele gracza w HUD (po kolei) – odpowiednik src/sim/goals.js.
## Własne cele startu (starts.json → goals), potem wspólne (balance.json → goals, lista starts.json → then).


## Wartości celów (JS: goalChecks[goal.type]). Zwraca null, gdy typ celu nieznany.
static func _goal_check(state: Dictionary, data: Dictionary, farm, goal) -> Variant:
	match goal.get("type"):
		"henCount":
			var n := 0.0
			for a in farm.animals:
				if a.get("stage") == "adult" and a.get("sex") == "hen":
					n += 1.0
			return n
		"stat":
			return J.nz(farm.stats.get(goal.get("stat")), 0.0)
		"inventory":
			return floorf(J.nz(farm.inventory.get(goal.get("item")), 0.0))
		"coopLevel":
			var levels: Array = [0.0]
			for c in farm.coops:
				levels.append(c.level)
			return J.max_of(levels)
		"wealthAbove":
			var other: Variant = SimState.find_farm(state, goal.get("farmId"))
			return 1.0 if other != null and Ranking.farm_wealth(data, farm, state) > Ranking.farm_wealth(data, other, state) else 0.0
		"gardenBeds":
			var n := 0.0
			for b in J.nz(farm.get("beds"), []):
				if J.truthy(b.get("garden")) and not J.truthy(b.get("cover")) and not J.truthy(b.get("patch")):
					n += 1.0
			return n
		"pigWeight":
			var weights: Array = [0.0]
			for a in J.nz(farm.get("livestock"), []):
				if a.get("species") == "pig":
					weights.append(J.nz(a.get("weight"), 0.0))
			return floorf(J.max_of(weights))
		"hiveCount":
			return float(J.nz(farm.get("hives"), []).size())
		"honeyTypes":
			return float(J.keys(J.nz(farm.get("honeyTypes"), {})).size())
		"rabbitCount":
			var n := 0.0
			for a in J.nz(farm.get("livestock"), []):
				if a.get("species") == "rabbit":
					n += 1.0
			return n
		"bookRarity":
			var goal_rank: Variant = null
			for r in data.breeds.rarities:
				if J.eq(r.id, goal.get("rarity")):
					goal_rank = r.get("rank")
					break
			var goal_rank_v: float = J.nz(goal_rank, 9.0)
			var n := 0.0
			for b in J.keys(J.nz(farm.get("book"), {})):
				var bdef: Variant = data.breeds.breeds.get(b)
				var rarity: Variant = bdef.get("rarity") if bdef != null else null
				if J.eq(rarity, goal.get("rarity")):
					n += 1.0
					continue
				var rank: Variant = null
				for r in data.breeds.rarities:
					if J.eq(r.id, rarity):
						rank = r.get("rank")
						break
				if J.nz(rank, 0.0) >= goal_rank_v:
					n += 1.0
			return n
	return null


## Lista celów gospodarstwa: cele startu + wybrane wspólne.
static func goal_list(data: Dictionary, farm) -> Array:
	var start: Variant = null
	var starts_data: Variant = data.get("starts")
	var starts: Variant = starts_data.get("starts") if starts_data != null else null
	var dev: Variant = farm.get("development")
	if starts != null:
		start = starts.get(dev.get("start") if dev != null else null)
	if start == null:
		return data.balance.goals
	var common: Array = []
	for id in J.nz(start.get("then"), []):
		var g: Variant = J.find(data.balance.goals, func(x): return J.eq(x.id, id))
		if J.truthy(g):
			common.append(g)
	return J.nz(start.get("goals"), []) + common


static func current_goal(farm, data: Dictionary) -> Variant:
	return J.find(goal_list(data, farm), func(g): return not J.includes(farm.goals.completed, g.id))


## Wartość dowolnego celu (też dla scenariuszy).
static func goal_value(state: Dictionary, data: Dictionary, farm, goal) -> Variant:
	return J.nz(_goal_check(state, data, farm, goal), 0.0)


static func goal_progress(state: Dictionary, data: Dictionary, farm, goal = null) -> Variant:
	if goal == null:
		goal = current_goal(farm, data)
	if not J.truthy(goal):
		return null
	var value: float = goal_value(state, data, farm, goal)
	return {"goal": goal, "value": minf(value, goal.target), "target": goal.target, "done": value >= goal.target}


## Sprawdza bieżący cel każdego gospodarstwa gracza (cele są po kolei).
static func update_goals(state: Dictionary, data: Dictionary) -> Array:
	var events: Array = []
	for farm in state.farms:
		var mode: Variant = state.get("mode")
		if not J.eq(farm.get("ownerType"), "player") or (mode != null and not J.eq(mode.get("type"), "free")):
			continue # scenariusz i piaskownica mają własne cele
		var g: Variant = current_goal(farm, data)
		while g != null and goal_progress(state, data, farm, g).done:
			farm.goals.completed.append(g.id)
			events.append({"type": "goalCompleted", "farmId": farm.id, "goalId": g.id, "title": g.get("title"), "message": g.get("message")})
			Progression.add_xp(data, farm, "goalCompleted", 1.0, events)
			g = current_goal(farm, data)
	return events
