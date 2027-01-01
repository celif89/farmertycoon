extends SceneTree
## Zrzut ekranu głównej sceny gry (narzędzie do sprawdzania wyglądu, także w CI bez monitora).
##
## Uruchomienie (z folderu godot/, Linux bez monitora – xvfb + Vulkan programowy „lavapipe”):
##   xvfb-run -a -s "-screen 0 1280x800x24" godot --path . --audio-driver Dummy --rendering-driver vulkan \
##     --resolution 1280x800 --script res://tests/tools/shot.gd -- out=/tmp/a.png hour=10 big=1
## Na Macu/Windows: to samo bez xvfb-run.
##
## Parametry (klucz=wartość, wszystkie opcjonalne):
##   out=plik.png   start=kurnik|ogrodek|swinka|pasieka   seed=7   mode=free|sandbox   code=KOD
##   season=0..3 (wiosna…zima)  day=1..10 (dzień pory roku)  hour=10.5   days=N (symuluj N dni przed zrzutem – boty rosną)
##   big=1 (DebugTools.big_farm)  branches=1 (DebugTools.all_branches)  tractor=1  grow=0.7  weather=rain|storm|hail|snow…
##   x= z= dist= (punkt i odległość kamery; domyślnie dom gracza)  rot=N (obrót kamery o N ćwiartek)
##   frames=40 (klatki przed zrzutem)  run=0 (minuty gry „na żywo” przy ×1 przed zrzutem – kury chodzą)
##   ui=0 (ukryj interfejs)

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var a := {}
	for s in OS.get_cmdline_user_args():
		var kv := s.split("=", true, 1)
		a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var out: String = a.get("out", "user://shot.png")
	var g: Node = root.get_node("Game")
	var opts := {"start": a.get("start", "kurnik"), "seed": float(a.get("seed", "7")), "mode": a.get("mode", "free")}
	if a.has("code"):
		opts["code"] = a.code
	g.new_game(opts)
	g.set_speed(0.0)
	if a.has("days"):
		DebugTools.skip_time(g, int(a.days) * int(g.data.balance.time.minutesPerDay))
	if a.has("big"):
		DebugTools.big_farm(g)
	if a.has("branches"):
		DebugTools.all_branches(g)
	if a.has("agromax"): # etap 7.2: sklep, gazetka z promocją od dziś
		DebugTools.agromax(g)
	if a.has("potega"): # etap 7.3: plebiscyt, zarządca i pomnik (potega=N – tyle wygranych dróg)
		DebugTools.potega(g)
		for i in int(a.potega):
			g.sim.player().glory.roads[g.data.potega.glory.roads[i].id] = 1.0
	if a.has("tractor"):
		DebugTools.give_tractor(g)
	if a.has("grow"):
		DebugTools.grow(g, float(a.grow))
	var hour := float(a.get("hour", "10"))
	if a.has("season") or a.has("day"):
		DebugTools.skip_to_season_day(g, int(a.get("season", "0")), int(a.get("day", "1")), hour)
	else:
		var mpd := float(g.data.balance.time.minutesPerDay)
		var m := float(g.sim.state.time.minute)
		var target := floorf(m / mpd) * mpd + hour * 60.0
		if target < m:
			target += mpd
		DebugTools.skip_time(g, int(target - m))
	if a.has("weather"):
		DebugTools.weather(g, a.weather)
	var pl: Dictionary = g.sim.player()
	print("Gracz: kurników %d, kur %d, budynków %d, zagonów %d, zwierząt gosp. %d, ul/drzew %d/%d" % [pl.coops.size(), pl.animals.size(),
		pl.get("buildings", []).size(), pl.get("beds", []).size(), pl.get("livestock", []).size(), pl.get("hives", []).size(), pl.get("trees", []).size()])
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var view: Node = main.get_node("World")
	if a.has("x") and a.has("z"):
		view.camera.set_home(Vector3(float(a.x), 0, float(a.z)), float(a.get("dist", "40")))
	elif a.has("dist"):
		view.camera.set_home(view.camera.target, float(a.dist))
	if a.has("rot"):
		view.camera.rotate_by(int(a.rot))
	if a.get("ui", "1") == "0":
		var ui: Node = main.get_node_or_null("UI")
		if ui != null:
			ui.visible = false
	view.sync_all()
	if a.has("run"):
		g.set_speed(1.0)
		var secs: float = float(a.run) * float(g.data.balance.time.realSecondsPerDayAtSpeed1) / float(g.data.balance.time.minutesPerDay)
		var t0 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t0 < secs * 1000.0:
			await process_frame
		g.set_speed(0.0)
	for i in int(a.get("frames", "40")):
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(out)
	print("ZAPISANO ", out, "  (", Engine.get_frames_per_second(), " FPS)")
	print("Rysowanie: wywołań %d, obiektów %d, trójkątów %d, pamięć grafiki %.0f MB, węzłów %d" % [
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0,
		root.get_tree().get_node_count()])
	# wyjście dopiero w następnej klatce – quit() wprost z frame_post_draw zawieszał Godota przy zamykaniu
	await process_frame
	quit()
