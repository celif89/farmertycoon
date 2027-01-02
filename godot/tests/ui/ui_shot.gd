extends SceneTree
## Zrzuty ekranu interfejsu (HUD, okna, ekran nowej gry) w kilku rozmiarach okna – do sprawdzania wyglądu bez monitora.
##
## Uruchomienie (z folderu godot/):
##   xvfb-run -a -s "-screen 0 1440x1440x24" godot --path . --audio-driver Dummy --rendering-driver vulkan \
##     --resolution 1280x800 --script res://tests/ui/ui_shot.gd -- out=/tmp/ui shots=hud,menu,newgame sizes=1280x800,1024x1366
##
## Parametry: out=folder (pliki <out>/<shot>-<WxH>.png), shots=lista (hud | <nazwa okna> | newgame | first – ekran pierwszego
## uruchomienia), sizes=lista WxH, start=kurnik…, touch=1 (tryb dotykowy), frames=12 (klatki przed zrzutem), big=1, branches=1,
## tip=tekst (dymek przycisku z tym napisem, np. tip=?), toast=1 (kilka komunikatów), quality=fast (szybciej na programowym Vulkanie).

const PANEL_ARGS := {
	"newgame": {"first": false},
	"levelup": {"e": {"type": "levelUp", "level": 3.0, "devPoints": 1.0, "unlocks": [{"name": "Targ w środy i soboty"}, {"name": "Kogut i wylęg"}]}},
	"event": {"e": {"type": "eventHappened", "defId": "fox", "eventId": "x1", "title": "Lis w kurniku!", "icon": "🦊", "text": "W nocy lis podkopał się pod płotem i porwał kurę. Trzeba wzmocnić ogrodzenie."}},
	"message": {"title": "🎉 Cel osiągnięty!", "text": "Masz 6 kur! Odblokowano targ – w środy i soboty sprzedasz jajka drożej.", "button": "Hura!"},
	"league_review": {"e": {"type": "leagueReview", "place": 2.0, "prize": {"cash": 150.0, "rep": 2.0}, "rows": [{"id": "a", "name": "Pan Leopold", "icon": "🎩", "me": false, "total": 68.4, "place": 1.0}, {"id": "farm1", "name": "Ty", "icon": "🏡", "me": true, "total": 61.0, "place": 2.0}, {"id": "b", "name": "Farma Uśmiech", "icon": "🙂", "me": false, "total": 59.2, "place": 3.0}, {"id": "c", "name": "Jadwiga", "icon": "👵", "me": false, "total": 58.0, "place": 4.0}]}},
	"glory_won": {"road": "friends", "all": false},
	"confirm": {"title": "🍲 Na rosół?", "text": "Halinka jest jeszcze młoda i dobrze się niesie. Na pewno sprzedać ją za grosze na rosół?"},
}


func _initialize() -> void:
	_run.call_deferred()


## Okna jednego miejsca (kurnik, budynek) – pierwszy z gospodarstwa.
func _args(g: Node, shot: String) -> Dictionary:
	var farm: Dictionary = g.sim.player()
	var list: Array = farm.coops if shot == "coop" else (farm.buildings if shot == "building" else [])
	if shot == "rabbits":
		list = farm.buildings.filter(func(b: Dictionary) -> bool: return b.type == "hutch" or b.type == "rabbitPen")
	return {"id": list[0].id} if not list.is_empty() else PANEL_ARGS.get(shot, {})


func _find_tip(n: Node, text: String) -> Control:
	var c := n as Control
	if c != null and c.is_visible_in_tree() and load("res://ui/why.gd").tip_of(c) != "" and ((c is Button and str(c.text).contains(text)) or (c is PanelContainer and c.get_child(0) is Label and c.get_child(0).text.contains(text))):
		return c
	for x in n.get_children():
		var f := _find_tip(x, text)
		if f != null:
			return f
	return null


func _run() -> void:
	var a := {}
	for s in OS.get_cmdline_user_args():
		var kv := s.split("=", true, 1)
		a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var out: String = a.get("out", "user://ui")
	DirAccess.make_dir_recursive_absolute(out)
	var g: Node = root.get_node("Game")
	var shots: PackedStringArray = str(a.get("shots", "hud")).split(",")
	var first_screen := shots.has("first")
	if not first_screen:
		g.new_game({"start": a.get("start", "kurnik"), "seed": 7.0, "mode": a.get("mode", "free")})
		g.set_speed(0.0)
		if a.has("big"):
			DebugTools.big_farm(g)
	if a.has("agromax"): # etap 7.2
		DebugTools.agromax(g)
		if a.has("branches"):
			DebugTools.all_branches(g)
		DebugTools.skip_time(g, 4 * 60)
	if a.has("potega"): # etap 7.3
		DebugTools.potega(g)
		DebugTools.skip_time(g, int(a.potega) * 60)
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var ui: Node = main.get_node("UI/UIRoot")
	ui.set_quality(a.get("quality", "fast"))
	if a.has("touch"):
		ui.touch = true
		ui.call("_rebuild_theme")
	if a.has("toast"):
		ui.toast("🌾 Wsypano 1 worek paszy do karmnika.", "good")
		ui.toast("⚠️ Za mało pieniędzy.", "error")
	if a.has("run"):
		# gra „na żywo” (×8) – sprawdza reakcje interfejsu na zdarzenia symulacji
		g.set_speed(8.0)
		var t0 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t0 < int(float(a.run) * 1000.0):
			await process_frame
		g.set_speed(0.0)
		print("Po biegu: dzień %s, %s, toastów w historii %d, okien w kolejce %d, problemów %d" % [g.sim.day(), g.sim.clock(), ui.toasts.history.size(), ui.windows.queue.size(), g.problems.size()])
		for pr in g.problems:
			print("  PROBLEM: ", pr)
	var frames := int(a.get("frames", "12"))
	for size_s in str(a.get("sizes", "1280x800")).split(","):
		var wh := size_s.split("x")
		var sz := Vector2i(int(wh[0]), int(wh[1]))
		root.get_window().size = sz
		for i in 3:
			await process_frame
		for shot in shots:
			if shot == "first":
				pass
			elif shot == "hud":
				ui.windows.close(true)
			elif shot == "queue":
				ui.windows.close(true)
				ui.message("🧪 Test", "Pierwsze okno w kolejce.", "OK", Callable(), true)
				ui.message("🧪 Test 2", "Drugie okno w kolejce.", "OK", Callable(), true)
			elif shot == "bell":
				ui.windows.close(true)
				ui.hud.call("_toggle_bell")
			elif shot == "skip":
				ui.windows.close(true)
				ui.hud.bell.visible = false
				ui.hud.call("_toggle_popup", ui.hud.skip_menu, ui.hud.btns.skip)
			elif shot == "attn":
				ui.windows.close(true)
				ui.hud.skip_menu.visible = false
				ui.attention_layer.set_filter(true)
			else:
				ui.windows.close(true)
				ui.open_panel(shot, {"tab": a.tab} if a.has("tab") else _args(g, shot))
			for i in frames:
				await process_frame
			if a.has("tip"): # tip=? albo fragment napisu na przycisku: dymek „?” / „czego brakuje” tej kontrolki
				ui.touch = true
				var c := _find_tip(ui.windows, str(a.tip))
				if c != null:
					ui.show_tip_of(c)
				for i in 4:
					await process_frame
			await RenderingServer.frame_post_draw
			var img := root.get_viewport().get_texture().get_image()
			var path := "%s/%s-%dx%d.png" % [out, shot, sz.x, sz.y]
			img.save_png(path)
			print("ZAPISANO %s  ui=%s hud=%s bar=%s side=%s okno=%s" % [path, str(ui.size), str(ui.hud.size), str(ui.hud.bar.get_rect()), str(ui.hud.side.get_rect()),
				str(ui.windows.current.get("frame").get_rect()) if not ui.windows.current.is_empty() else "-"])
	# wyjście w następnej klatce – quit() zaraz po frame_post_draw zawieszał Godota
	await process_frame
	quit()
