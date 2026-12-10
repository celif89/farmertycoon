extends SceneTree
## Test zgodności: odtwarza złote przebiegi z wersji JS (scripts/parity/golden.js) i porównuje dzień po dniu.
##   godot --headless --path godot --script res://tests/parity_runner.gd -- <plik.json> [<plik.json>...]
## Wynik każdego przypadku: tests/parity/out/<id>.result.json, a przy rozbieżności także pełny stan
## z Godota z tego dnia: tests/parity/out/<id>.day<N>.json (npm run parity porówna go pole po polu z JS).
## Zwykle uruchamiane przez `npm run parity`, nie ręcznie.

const OUT_DIR := "res://tests/parity/out"

var exit_code := 1


func _initialize() -> void:
	_run()
	quit(exit_code)


func _run() -> void:
	var files := OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var failed := 0
	for path in files:
		var res := run_case(path)
		if not res.ok:
			failed += 1
	exit_code = 1 if failed > 0 else 0


func run_case(path: String) -> Dictionary:
	var t0 := Time.get_ticks_msec()
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		print("✗ brak pliku ", path)
		return {"ok": false}
	var golden: Dictionary = J.parse_json(f.get_as_text())
	f = null
	var id: String = golden.id
	var data := SimData.game_data()
	var mpd := int(data.balance.time.minutesPerDay)
	var autopilot := {"farmId": "farm1", "profile": golden.profile}
	var sim: Simulation
	if golden.get("startSave") != null:
		var loaded := Simulation.from_save(golden.startSave, data)
		if loaded.has("error"):
			return _finish(id, t0, false, 0, {"what": "wczytanie zapisu", "error": loaded.error})
		sim = loaded.sim
		sim.autopilot = autopilot
	else:
		sim = Simulation.new_game(golden.start.options, data, {"autopilot": autopilot})
	var res := {"ok": true}
	# stan początkowy (nowa gra albo wczytany zapis)
	var h0 := J.hash_of(sim.state)
	if h0 != golden.initial.hash:
		_dump(id, 0, sim.state)
		return _finish(id, t0, false, 0, {"what": "stan początkowy", "day": 0, "hashJs": golden.initial.hash, "hashGodot": h0, "parts": _diff_parts(_parts(sim.state), {})})
	var rec := {"cmds": [], "events": []}
	sim.on_dispatch = func(cmd: Dictionary, r: Dictionary) -> void:
		rec.cmds.append([sim.state.time.minute, J.canon(cmd), 1.0 if r.ok else 0.0])
	sim.on("*", func(e: Dictionary, _s: Simulation) -> void: rec.events.append([e.type, e.get("farmId")]))
	var days_ok := 0
	for g in golden.days:
		rec.cmds.clear()
		rec.events.clear()
		for m in mpd:
			sim.step()
		var snap := snapshot(sim, data, int(g.day), rec)
		var diff := compare(g, snap)
		if not diff.is_empty():
			_dump(id, int(g.day), sim.state)
			return _finish(id, t0, false, days_ok, diff)
		days_ok += 1
	return _finish(id, t0, true, days_ok, {})


func _finish(id: String, t0: int, ok: bool, days_ok: int, diff: Dictionary) -> Dictionary:
	var ms := Time.get_ticks_msec() - t0
	var res := {"id": id, "ok": ok, "daysOk": days_ok, "ms": ms, "diff": diff}
	var f := FileAccess.open(OUT_DIR.path_join(id + ".result.json"), FileAccess.WRITE)
	f.store_string(J.stringify(res))
	if ok:
		print("✓ %s – %d dni zgodnych (%.1f s)" % [id, days_ok, ms / 1000.0])
	else:
		print("✗ %s – rozbieżność w dniu %s: %s (%.1f s)" % [id, J.str(diff.get("day", days_ok + 1)), diff.get("what", "?"), ms / 1000.0])
	return res


func _dump(id: String, day: int, state: Dictionary) -> void:
	var f := FileAccess.open(OUT_DIR.path_join("%s.day%d.json" % [id, day]), FileAccess.WRITE)
	f.store_string(J.stringify(state))


## Skróty części stanu: każdy klucz stanu (poza farms) i każdy klucz każdego gospodarstwa.
static func _parts(st: Dictionary) -> Dictionary:
	var parts := {}
	for k in st.keys():
		if k != "farms":
			parts[k] = J.hash_of(st[k])
	for f in st.farms:
		for k in f.keys():
			parts["farms.%s.%s" % [f.id, k]] = J.hash_of(f[k])
	return parts


## Skrót dnia – IDENTYCZNY format jak snapshot() w scripts/parity/golden.js.
static func snapshot(sim: Simulation, data: Dictionary, day: int, rec: Dictionary) -> Dictionary:
	var st := sim.state
	var rank: Array = Ranking.ranking(st, data)
	var prices := {}
	for it in Goods.market_goods(data):
		prices[it] = Market.market_price(st, data, it)
	var farms := []
	for f in st.farms:
		var r: Variant = null
		for x in rank:
			if x.farm.id == f.id:
				r = x
				break
		farms.append({
			"id": f.id, "cash": f.cash, "xp": f.get("xp"), "level": f.get("level"),
			"animals": f.animals.size() if f.get("animals") != null else 0,
			"livestock": f.livestock.size() if f.get("livestock") != null else 0,
			"inventory": f.inventory, "wealth": r.get("wealth") if r != null else null, "position": r.get("position") if r != null else null,
		})
	return {
		"day": day, "minute": st.time.minute, "hash": J.hash_of(st), "parts": _parts(st), "farms": farms, "prices": prices,
		"cmdCount": rec.cmds.size(), "cmdHash": J.hash_of(rec.cmds), "cmds": rec.cmds,
		"eventCount": rec.events.size(), "eventHash": J.hash_of(rec.events),
	}


## Porównanie dnia: pusty słownik = zgodnie; inaczej opis PIERWSZEJ różnicy (i lista różniących się części stanu).
static func compare(g: Dictionary, s: Dictionary) -> Dictionary:
	if g.hash == s.hash and g.cmdHash == s.cmdHash and g.eventHash == s.eventHash:
		return {}
	var out := {"day": g.day, "what": "skrót stanu", "hashJs": g.hash, "hashGodot": s.hash}
	# 1. polecenia (pierwsze różne)
	if g.cmdHash != s.cmdHash:
		var n := maxi(g.cmds.size(), s.cmds.size())
		for i in n:
			var a: Variant = J.at(g.cmds, i)
			var b: Variant = J.at(s.cmds, i)
			if a == null or b == null or J.canon(a) != J.canon(b):
				out.what = "polecenia"
				out.cmdIndex = i
				out.cmdJs = a
				out.cmdGodot = b
				break
	# 2. kluczowe liczby gospodarstw
	var nums := []
	for i in maxi(g.farms.size(), s.farms.size()):
		var a: Variant = J.at(g.farms, i)
		var b: Variant = J.at(s.farms, i)
		if a == null or b == null:
			nums.append({"farm": i, "js": a, "godot": b})
			continue
		for k in a.keys():
			if J.canon(a.get(k)) != J.canon(b.get(k)):
				nums.append({"farm": a.id, "field": k, "js": a.get(k), "godot": b.get(k)})
	if not nums.is_empty():
		out.numbers = nums
		if out.what == "skrót stanu":
			out.what = "%s.%s" % [nums[0].get("farm"), nums[0].get("field", "?")]
	var prices := []
	for k in g.prices.keys():
		if J.canon(g.prices[k]) != J.canon(s.prices.get(k)):
			prices.append({"item": k, "js": g.prices[k], "godot": s.prices.get(k)})
	if not prices.is_empty():
		out.prices = prices
	if g.eventHash != s.eventHash:
		out.events = {"js": g.eventCount, "godot": s.eventCount}
	out.parts = _diff_parts(s.parts, g.parts)
	return out


static func _diff_parts(mine: Dictionary, theirs: Dictionary) -> Array:
	var null_hash := J.hash_of(null)
	var out := []
	for k in theirs.keys():
		var a: Variant = theirs[k]
		var b: Variant = mine.get(k, null_hash)
		if a != b:
			out.append(k)
	for k in mine.keys():
		if not theirs.has(k) and mine[k] != null_hash:
			out.append(k + " (tylko w Godocie)")
	out.sort()
	return out
