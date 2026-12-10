extends SceneTree
func _initialize() -> void:
	var data := SimData.game_data()
	var cases := [
		{"start": "kurnik", "code": "ABCDEF", "rivals": "classic"},
		{"start": "ogrodek", "code": "KOKO22", "rivals": "random"},
		{"start": "swinka", "code": "ZZZZZZ", "rivals": "classic"},
		{"start": "pasieka", "code": "H3H3H3", "rivals": "classic"},
		{"scenario": "spadek"}, {"scenario": "miasto"}, {"scenario": "zima"}, {"scenario": "dozynki"}, {"scenario": "pszczelarz"},
	]
	for o in cases:
		var s = SimState.create_new_game(data, o)
		print("H ", J.hash_of(s))
		var ev := []
		for i in 1440 * 40:
			if i % (1440 * 5) == 0: print("D ", J.hash_of(s))
			Rules.step_minute(s, data, func(_f, _a): return null)
		print("H3 ", J.hash_of(s), " ", J.stringify(Scenarios.scenario_status(s, data)))
	quit(0)
