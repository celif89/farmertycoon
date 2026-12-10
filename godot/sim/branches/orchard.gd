class_name Orchard
extends RefCounted
## Sad (etap 5) – odpowiednik src/sim/branches/orchard.js: drzewa owocowe, lipy i akacje na działce (farm.trees[]).
## Drzewa rosną latami, kwitną wiosną (lipa latem – miód lipowy), owoce dojrzewają i trzeba je zebrać, zanim spadną.
## Przycinanie zimą/wiosną daje większy plon, przymrozek w czasie kwitnienia go zmniejsza, pszczoły zwiększają.
## Liczby: src/data/orchard.json.


static func _r2(v: float) -> float:
	return J.round(v * 100.0) / 100.0


static func _clamp(v: float, a: float, b: float) -> float:
	return maxf(a, minf(b, v))


static func tree_kind(data: Dictionary, kind) -> Variant:
	if kind == null:
		return null
	return data.orchard.kinds.get(kind)


static func find_tree(farm, id) -> Variant:
	for t in J.nz(farm.get("trees"), []):
		if J.eq(t.id, id):
			return t
	return null


static func create_tree(state: Dictionary, data: Dictionary, farm, opts: Dictionary) -> Variant:
	var tid: Variant = SimState.next_id(state, "tree")
	var t := {
		"id": tid, "kind": opts.get("kind"), "plotId": opts.get("plotId"), "x": opts.get("x"), "z": opts.get("z"),
		"age": opts.get("age", 0.0), "old": opts.get("old", false),
		"fruit": 0.0, "ripe": 0.0, "set": 0.0, "pruned": null, "frost": 0.0, "seed": fmod(state.nextId, 97.0),
	}
	if farm.get("trees") == null:
		farm["trees"] = []
	farm.trees.append(t)
	return t


## Ile owoców (kg) drzewo może dać w pełni sezonu: wiek, stare drzewo, przycięcie, zapylenie.
static func tree_potential(data: Dictionary, farm, t, year) -> Variant:
	var K: Variant = tree_kind(data, t.kind)
	var O: Dictionary = data.orchard
	if K == null or not J.truthy(K.get("yieldKg")) or t.age < K.matureDays:
		return 0.0
	var grown := _clamp((t.age - K.matureDays) / maxf(1.0, K.fullDays - K.matureDays), 0.2, 1.0)
	var old: float = O.oldTreeYield if J.truthy(t.get("old")) else 1.0
	var pruned: float = 1.0 + O.pruneBonus if J.eq(t.get("pruned"), year) else 1.0
	var bees: float = 1.0 + data.bees.pollinationBonus * J.nz(farm.get("pollination"), 0.0)
	return K.yieldKg * grown * old * pruned * bees * (1.0 - J.nz(t.get("frost"), 0.0))


## Czy drzewo kwitnie (dla widoku i pszczół).
static func is_blooming(data: Dictionary, t, season) -> Variant:
	var K: Variant = tree_kind(data, t.kind)
	return K != null and J.eq(K.get("bloom"), season) and t.age >= K.matureDays * 0.6


## Owoce gotowe do zbioru.
static func is_ripe(t) -> Variant:
	return t.fruit > 0.0 and t.ripe >= 1.0


# ---------- doba ----------
static func orchard_midnight(state: Dictionary, data: Dictionary, farm, events) -> Variant:
	var trees: Variant = farm.get("trees")
	if trees == null or trees.size() == 0:
		return null
	var O: Dictionary = data.orchard
	var prev: Dictionary = GameTime.calendar_of(state.time.minute - 1.0, data)
	var cal: Dictionary = GameTime.calendar_of(state.time.minute, data)
	var season: Variant = prev.season.id
	for t in trees:
		var K: Variant = tree_kind(data, t.kind)
		if K == null:
			continue
		t.age = _r2(t.age + Params.param(data, farm, "treeGrowth", J.nz(O.growth.get(season), 1.0)))
		# nowy rok: drzewo zaczyna od nowa (kwiaty → owoce)
		if not J.eq(t.get("year"), cal.year):
			t["year"] = cal.year
			t.fruit = 0.0
			t.ripe = 0.0
			t.frost = 0.0
			t["picked"] = false
		if not J.truthy(K.get("yieldKg")) or J.truthy(t.get("picked")):
			continue
		# po kwitnieniu zawiązują się owoce i dojrzewają od pory ripenFrom
		var seasons: Array = []
		for s in data.balance.time.seasons:
			seasons.append(s.id)
		var after := J.index_of(seasons, season) >= J.index_of(seasons, K.get("ripenFrom"))
		if not J.eq(season, "winter") and after and t.age >= K.matureDays:
			if t.fruit == 0.0:
				t.fruit = _r2(tree_potential(data, farm, t, cal.year))
			if t.fruit > 0.0 and t.ripe < 1.0:
				t.ripe = _r2(minf(1.0, t.ripe + 1.0 / K.ripeDays))
				if t.ripe >= 1.0:
					t["ripeDay"] = cal.day
					events.append({"type": "fruitRipe", "farmId": farm.id, "treeId": t.id, "kind": t.kind})
			elif t.ripe >= 1.0 and cal.day - J.nz(t.get("ripeDay"), cal.day) > O.overripeDays:
				# przejrzałe owoce spadają
				t.fruit = _r2(t.fruit * (1.0 - O.dropPerDay))
		if J.eq(season, "winter") and t.fruit > 0.0:
			t.fruit = 0.0
	return null


## Przymrozek w czasie kwitnienia (zdarzenie): część kwiatów przemarza.
static func blossom_frost(state: Dictionary, data: Dictionary, farm, loss) -> Variant:
	var season: Variant = GameTime.calendar_of(state.time.minute, data).season.id
	var hit := 0.0
	for t in J.nz(farm.get("trees"), []):
		var K: Variant = tree_kind(data, t.kind)
		if not is_blooming(data, t, season) or K == null or not J.truthy(K.get("yieldKg")):
			continue
		t["frost"] = _r2(minf(0.9, 1.0 - (1.0 - J.nz(t.get("frost"), 0.0)) * (1.0 - loss)))
		hit += 1.0
	return hit


## Zbiór owoców z dojrzałych drzew: { item: kg }.
static func pick_fruit(state: Dictionary, data: Dictionary, farm, trees) -> Variant:
	var out := {}
	for t in trees:
		if not is_ripe(t):
			continue
		var item: Variant = tree_kind(data, t.kind).item
		var kg := J.round(t.fruit * (0.9 + SimRng.random(state) * 0.2))
		out[item] = J.nz(out.get(item), 0.0) + kg
		farm.inventory[item] = J.nz(farm.inventory.get(item), 0.0) + kg
		t.fruit = 0.0
		t["picked"] = true
		Stats.record_best(state, data, farm, "bestTree", kg, tree_kind(data, t.kind).name)
	var total := 0.0
	for v in J.values(out):
		total += v
	if total != 0.0:
		farm.stats["fruitKg"] = J.nz(farm.stats.get("fruitKg"), 0.0) + total
		Stats.record_stat(state, data, farm, "fruitKg", total)
	return out
