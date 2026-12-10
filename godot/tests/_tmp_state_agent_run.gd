extends SceneTree
func _initialize() -> void:
	var data := SimData.game_data()
	for c in [{"seed": 7.0, "rivals": "classic"}, {"code": "ABC123", "start": "kurnik", "rivals": "random"}]:
		var s := SimState.create_new_game(data, c)
		for i in range(1, 1440 * 25 + 1):
			Rules.step_minute(s, data, func(_f, _a): return null)
			if i % 1440 == 0:
				print("JS ", i, " ", J.hash_of(s))
	quit(0)
