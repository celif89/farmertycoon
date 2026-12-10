extends SceneTree
## Zrzuty okien P2 (pole, ogródek, budynki, karta zwierzęcia, miasteczko, budowa, tryb budowy) na prawdziwym stanie gry.
## Z folderu godot/:
##   xvfb-run -a -s "-screen 0 1440x1440x24" godot --path . --audio-driver Dummy --rendering-driver vulkan --resolution 1280x800 \
##     --script res://tests/ui/p2_shot.gd -- out=/tmp/p2 shots=field,garden,cowshed,pigsty,barn,beast,town,build,buildmode sizes=1280x800,800x1280
## touch=1 – tryb dotykowy.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var a := {}
	for s in OS.get_cmdline_user_args():
		var kv := s.split("=", true, 1)
		a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var out: String = a.get("out", "user://p2")
	DirAccess.make_dir_recursive_absolute(out)
	var g: Node = root.get_node("Game")
	g.new_game({"start": "kurnik", "seed": 7.0, "mode": "free"})
	g.set_speed(0.0)
	DebugTools.big_farm(g)
	DebugTools.all_branches(g)
	DebugTools.give_tractor(g)
	DebugTools.skip_to_season_day(g, 1, 2, 9.0)
	DebugTools.grow(g, 0.7)
	var p: Dictionary = g.sim.player()
	DebugTools.unlock_tree(g)
	p["cash"] = float(p.cash) + 20000.0
	for k in ["barn", "hutch", "pigPen", "greenhouse"]:
		var spot: Variant = Land.find_free_spot(g.sim.state, g.data, p, 1.0, k)
		if spot != null:
			g.sim.dispatch({"type": "build", "farmId": p.id, "kind": k, "plotId": spot.plotId, "x": spot.x, "z": spot.z, "rot": J.nz(spot.get("rot"), 0.0)})
	p.inventory["hay"] = 35.0
	p.inventory["straw"] = 12.0
	# kilka zagonów gotowych, kilka suchych grządek – żeby było widać wszystkie stany kafelków
	var i := 0
	for b in p.beds:
		if b.get("crop") != null and i % 4 == 0:
			b["growth"] = 1.0
		if J.truthy(b.get("garden")) and i % 3 == 0:
			b["moisture"] = 0.15
		if i % 5 == 1:
			b["weeds"] = 0.5
		i += 1
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var ui: Node = main.get_node("UI/UIRoot")
	ui.set_quality("fast")
	if a.has("touch"):
		ui.touch = true
		ui.call("_rebuild_theme")
	var shots: PackedStringArray = str(a.get("shots", "field")).split(",")
	for size_s in str(a.get("sizes", "1280x800")).split(","):
		var wh := size_s.split("x")
		var sz := Vector2i(int(wh[0]), int(wh[1]))
		root.get_window().size = sz
		for k in 3:
			await process_frame
		for shot in shots:
			var BM: Script = load("res://ui/panels/p2_build_mode.gd")
			BM.call("exit", ui)
			ui.windows.close(true)
			var name := str(shot)
			var tab := ""
			if name.contains(":"):
				tab = name.split(":")[1]
				name = name.split(":")[0]
			match name:
				"field":
					var bed: Dictionary = p.beds[2]
					ui.open_panel("field", {"plotId": bed.plotId, "bedId": bed.id})
				"garden":
					var gb: Variant = null
					for b in p.beds:
						if J.truthy(b.get("garden")) and b.get("crop") != null:
							gb = b
					ui.open_panel("garden", {"bedId": gb.id} if gb != null else {})
				"beast":
					ui.open_panel("beast", {"id": p.livestock[0].id})
				"town", "build":
					ui.open_panel(name, {"tab": tab} if tab != "" else {})
				"buildmode":
					BM.call("enter", ui, "cowshed" if tab == "" else tab)
				_:
					# typ budynku: cowshed, pigsty, barn…
					for b in p.buildings:
						if b.type == name:
							ui.open_panel("building", {"id": b.id, "tab": tab} if tab != "" else {"id": b.id})
							break
			for k in int(a.get("frames", "14")):
				await process_frame
			await RenderingServer.frame_post_draw
			var img := root.get_viewport().get_texture().get_image()
			var path := "%s/%s-%dx%d%s.png" % [out, str(shot).replace(":", "_"), sz.x, sz.y, "-touch" if a.has("touch") else ""]
			img.save_png(path)
			print("ZAPISANO ", path, " problemów: ", g.problems.size())
	for pr in g.problems:
		print("  PROBLEM: ", pr)
	quit()
