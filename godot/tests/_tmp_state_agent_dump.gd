extends SceneTree
func _initialize() -> void:
	var data := SimData.game_data()
	var n := int(OS.get_cmdline_user_args()[0])
	var s := SimState.create_new_game(data, J.parse_json(OS.get_cmdline_user_args()[1]))
	for i in range(1, n + 1):
		Rules.step_minute(s, data, func(_f, _a): return null)
	var ks: Array = s.keys(); ks.sort()
	for k in ks:
		print(k, " ", J.canon(s[k]))
	for f in s.farms:
		var fk: Array = f.keys(); fk.sort()
		for k in fk:
			if f[k] != null: print(f.id, " ", k, " ", J.canon(f[k]))
	quit(0)
