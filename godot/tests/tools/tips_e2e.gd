extends SceneTree
## Test dymków na samym interfejsie (bez świata 3D): wyszarzony przycisk mówi, czego brakuje, „?” wyjaśnia okno –
## po stuknięciu palcem i po najechaniu myszą; przytrzymanie palca czyta opis i nie naciska przycisku.
## Uruchomienie (z godot/):  godot --headless --path . -s tests/tools/tips_e2e.gd
## Wynik: „DYMKI OK” albo lista błędów i kod wyjścia 1.

var fails: Array = []
var ui: Node


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, msg: String) -> void:
	print(("  ✓ " if ok else "  ✗ ") + msg)
	if not ok:
		fails.append(msg)


func frames(n: int) -> void:
	for i in n:
		await process_frame


func win(pos: Vector2) -> Vector2:
	return root.get_final_transform() * pos


func touch(idx: int, pos: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = idx
	e.position = win(pos)
	e.pressed = pressed
	Input.parse_input_event(e)


func tap(pos: Vector2) -> void:
	touch(0, pos, true)
	touch(0, pos, false)
	await frames(4)


func _run() -> void:
	root.get_window().size = Vector2i(800, 1280)
	var g: Node = root.get_node("Game")
	g.new_game({"start": "kurnik", "seed": 7.0})
	g.set_speed(0.0)
	ui = load("res://ui/ui_root.gd").new()
	root.add_child(ui)
	await frames(6)
	print("Dymki:")
	# wyszarzony przycisk po stuknięciu mówi, czego brakuje; „?” wyjaśnia okno; przytrzymanie tylko czyta opis
	Input.emulate_mouse_from_touch = true
	var farm: Dictionary = g.sim.player()
	farm.cash = 1.0
	ui.open_panel("coop", {"id": farm.coops[0].id, "tab": "breed"})
	await frames(6)
	var coop: Node = ui.windows.current.panel
	await tap(coop.rooster_btn.get_global_rect().get_center())
	check(ui.tooltip.shown and ui.tooltip.label.text.contains("Brakuje"), "stuknięcie w wyszarzony przycisk mówi, ile brakuje („%s”)" % ui.tooltip.label.text)
	await tap(ui.windows.current.frame.title_label.get_global_rect().get_center())
	check(not ui.tooltip.shown, "następne dotknięcie chowa dymek")
	await tap(ui.windows.current.frame.help_btn.get_global_rect().get_center())
	check(ui.tooltip.shown and ui.tooltip.label.text.contains("jajka"), "„?” pokazuje wyjaśnienie okna")
	var on_screen := Rect2(Vector2.ZERO, root.get_visible_rect().size).grow(1.0).encloses(ui.tooltip.panel.get_global_rect())
	check(on_screen, "dymek w całości na ekranie (%s)" % ui.tooltip.panel.get_global_rect())
	var c := ui.windows.current.frame.close_btn.get_global_rect().get_center() as Vector2
	touch(0, c, true)
	var t1 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t1 < 900:
		await frames(1)
	check(ui.tooltip.shown and ui.tooltip.label.text.contains("Zamknij"), "przytrzymanie palca pokazuje opis przycisku")
	touch(0, c, false)
	await frames(3)
	check(ui.windows.is_open("coop"), "po przytrzymaniu puszczenie palca nie naciska przycisku")
	# mysz: najechanie na wyszarzony przycisk i zjechanie z niego
	var m := InputEventMouseMotion.new()
	m.position = win(coop.rooster_btn.get_global_rect().get_center())
	m.global_position = m.position
	var mb := InputEventMouseButton.new() # klik myszą obok = tryb myszy
	mb.button_index = MOUSE_BUTTON_MIDDLE
	mb.pressed = true
	mb.position = m.position
	mb.global_position = m.position
	Input.parse_input_event(mb)
	mb = mb.duplicate()
	mb.pressed = false
	Input.parse_input_event(mb)
	Input.parse_input_event(m)
	t1 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t1 < 900:
		await frames(1)
	check(ui.tooltip.shown and ui.tooltip.label.text.contains("Brakuje"), "najechanie myszą na wyszarzony przycisk pokazuje powód")
	m = m.duplicate()
	m.position = win(ui.windows.current.frame.title_label.get_global_rect().get_center())
	m.global_position = m.position
	Input.parse_input_event(m)
	t1 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t1 < 500:
		await frames(1)
	check(not ui.tooltip.shown, "po zjechaniu myszą dymek znika")
	print("DYMKI OK" if fails.is_empty() else "DYMKI: %d błędów" % fails.size())
	quit(0 if fails.is_empty() else 1)
