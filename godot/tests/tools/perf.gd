extends SceneTree
## Płynność bez karty graficznej: ile milisekund zajmują skrypty w klatce i co powoduje przycięcia (świat, okna, symulacja).
##   godot --headless --path godot --script res://tests/tools/perf.gd -- [big=1] [speed=1] [panel=stats] [frames=600]

var acc := {} # nazwa → [suma, maksimum, ile]


func _initialize() -> void:
	_run.call_deferred()


func _t(name: String, f: Callable) -> void:
	var t := Time.get_ticks_usec()
	f.call()
	var ms := (Time.get_ticks_usec() - t) / 1000.0
	var a: Array = acc.get(name, [0.0, 0.0, 0])
	acc[name] = [a[0] + ms, maxf(a[1], ms), a[2] + 1]


func _run() -> void:
	var a := {}
	for s in OS.get_cmdline_user_args():
		var kv := s.split("=", true, 1)
		a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var g: Node = root.get_node("Game")
	g.new_game({"start": "kurnik", "seed": 7.0})
	if a.has("big"):
		DebugTools.big_farm(g)
		DebugTools.all_branches(g)
	DebugTools.skip_time(g, 4 * 60)
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var ui: Node = main.get_node("UI/UIRoot")
	var view: Node = main.get_node("World")
	if a.has("panel"):
		ui.open_panel(a.panel)
	for i in 5:
		await process_frame
	g.set_speed(float(a.get("speed", "1")))
	for n in [g, view, ui, view.camera, ui.hud, ui.attention_layer, ui.tutorial]:
		n.set_process(false)
	var dt := 1.0 / 60.0
	var frames := int(a.get("frames", "600"))
	var total: Array = []
	for i in frames:
		var t0 := Time.get_ticks_usec()
		_t("symulacja (Game)", func() -> void: g._process(dt))
		_t("kamera", func() -> void: view.camera._process(dt))
		view.time += dt
		var ctx: Dictionary = view._make_ctx(dt)
		view.frame_ctx = ctx
		_t("niebo", func() -> void: view.day_night.update_sky(ctx.hour, view.camera.target, view.camera.distance * 0.75, ctx.season, view.camera.distance))
		if i % 15 == 0:
			for l in view.layers:
				_t("sync " + l.layer_name, func() -> void: l.sync(ctx.state))
		for l in view.layers:
			_t("update " + l.layer_name, func() -> void: l.update(ctx))
		_t("UI: okna", func() -> void: ui._process(dt))
		for n in ["hud", "attention_layer", "tutorial"]:
			if ui.get(n).has_method("_process"):
				_t("UI: " + n, func() -> void: ui.get(n)._process(dt))
		if i % 7 == 0:
			_t("podpowiedź (pick_at)", func() -> void: view.pick_at(Vector2(600, 400)))
		total.append((Time.get_ticks_usec() - t0) / 1000.0)
		await process_frame
	total.sort()
	print("KLATKA skryptów: średnio %.2f ms, mediana %.2f, 95%% %.2f, 99%% %.2f, najgorsza %.2f" % [total.reduce(func(x: float, y: float) -> float: return x + y) / frames,
		total[frames / 2], total[int(frames * 0.95)], total[int(frames * 0.99)], total[-1]])
	var keys := acc.keys()
	keys.sort_custom(func(x: String, y: String) -> bool: return acc[x][0] > acc[y][0])
	for k in keys:
		print("  %-24s średnio %6.3f ms  najgorzej %7.2f ms  × %d" % [k, acc[k][0] / acc[k][2], acc[k][1], acc[k][2]])
	quit()
