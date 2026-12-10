extends SceneTree
## Raport balansu w Godocie (bez okna) – odpowiednik `npm run sim -- --start all --scenario all`.
##   godot --headless --path godot --script res://tests/balance_report.gd -- --runs 3 --days 40
## Wypisuje tabelę i linie „RESULT {json}” (każdy przebieg) – scripts/godot-sim.js porównuje je z JS.

var exit_code := 1
var args := {}


func _initialize() -> void:
	_run()
	quit(exit_code)


func arg(name: String, fallback: String) -> String:
	return args.get(name, fallback)


func _run() -> void:
	var raw := OS.get_cmdline_user_args()
	for i in raw.size():
		if raw[i].begins_with("--") and i + 1 < raw.size():
			args[raw[i].substr(2)] = raw[i + 1]
	var data := SimData.game_data()
	var mpd := int(data.balance.time.minutesPerDay)
	var runs := int(arg("runs", "3"))
	var days := int(arg("days", J.str(GameTime.days_per_year(data))))
	var seed0 := int(arg("seed", "500"))
	var difficulty := arg("difficulty", "normal")
	var strategy := arg("strategy", "careful")
	var rivals := arg("rivals", "classic")
	var starts: Array = data.starts.order if arg("start", "all") == "all" else Array(arg("start", "").split(","))
	var scenarios: Array = data.scenarios.order if arg("scenario", "all") == "all" else ([] if arg("scenario", "") == "none" else Array(arg("scenario", "").split(",")))
	print("🌱 STARTY (Godot) – %d przebieg(ów), %d dni, trudność %s, gracz-bot „%s”" % [runs, days, difficulty, strategy])
	print("| Start | Majątek (mediana) | Średni | Poziom na koniec (mediana) | Wygrane z botami | Bankructwa |")
	print("|---|---|---|---|---|---|")
	for st in starts:
		var rows := []
		for r in runs:
			var seed := seed0 + r * 13
			var code: String = Worldgen.code_from_number(data, float(seed * 7919 + String(st).length()))
			var sim := Simulation.new_game({"seed": float(seed), "difficulty": difficulty, "start": st, "code": code, "rivals": rivals}, data, {"autopilot": {"farmId": "farm1", "profile": strategy}})
			for d in days:
				for m in mpd:
					sim.step()
			var rank: Array = Ranking.ranking(sim.state, data)
			var me: Dictionary = J.find(rank, func(x): return x.farm.id == "farm1")
			var p := sim.player()
			var row := {"kind": "start", "start": st, "seed": seed, "wealth": me.wealth, "pos": me.get("position", rank.find(me) + 1), "level": p.level, "bankrupt": J.truthy(p.get("bankrupt")), "cash": p.cash}
			print("RESULT " + J.stringify(row))
			rows.append(row)
		var w := rows.map(func(x): return x.wealth)
		var lv := rows.map(func(x): return x.level)
		var wins := rows.filter(func(x): return x.pos == 1.0).size()
		var bk := rows.filter(func(x): return x.bankrupt).size()
		print("| %s | %s zł | %s zł | %s | %d%% | %d |" % [data.starts.starts[st].name, J.to_fixed(_median(w), 0), J.to_fixed(J.sum(w) / w.size(), 0), J.to_fixed(_median(lv), 1), roundi(100.0 * wins / rows.size()), bk])
	if not scenarios.is_empty():
		print("\n📜 SCENARIUSZE (Godot)")
		print("| Scenariusz | Wygrane | Dzień końca (mediana) |")
		print("|---|---|---|")
	for id in scenarios:
		var def: Dictionary = data.scenarios.scenarios[id]
		var rows := []
		for r in runs:
			var seed := seed0 + r * 13
			var sim := Simulation.new_game({"seed": float(seed), "playSeed": float(seed), "difficulty": difficulty, "mode": "scenario", "scenario": id, "rivals": "classic"}, data, {"autopilot": {"farmId": "farm1", "profile": strategy}})
			for d in int(def.days) + 1:
				for m in mpd:
					sim.step()
				if sim.state.scenario.get("result") != null:
					break
			var s: Dictionary = sim.state.scenario
			var end_day: float = s.endedDay if s.get("endedDay") != null else sim.day()
			var row := {"kind": "scenario", "scenario": id, "seed": seed, "result": J.nz(s.get("result"), "none"), "stars": s.get("stars"), "day": end_day - s.startDay + 1.0}
			print("RESULT " + J.stringify(row))
			rows.append(row)
		var wins := rows.filter(func(x): return x.result == "win").size()
		print("| %s | %d%% | %s |" % [def.name, roundi(100.0 * wins / rows.size()), J.to_fixed(_median(rows.map(func(x): return x.day)), 0)])
	exit_code = 0


static func _median(xs: Array) -> float:
	var s := xs.duplicate()
	s.sort()
	return s[s.size() / 2] if s.size() > 0 else NAN
