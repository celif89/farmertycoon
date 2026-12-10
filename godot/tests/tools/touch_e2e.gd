extends SceneTree
## Test dotyku na prawdziwej scenie (odpowiednik `npm run e2e` z przeglądarki): stuknięcie w kurnik otwiera okno,
## stuknięcie w pustą mapę je zamyka, szczypanie i obrót dwoma palcami ruszają kamerą, a po geście
## stuknięcia dalej działają (błąd z etapu 4.2: „zawieszony palec” → nic nie dało się kliknąć).
## Uruchomienie (z godot/; potrzebny prawdziwy ekran – bez --headless, który ma okno 0×0):
##   xvfb-run -a -s "-screen 0 800x1280x24" godot --path . --audio-driver Dummy --rendering-driver vulkan --resolution 800x1280 --script res://tests/tools/touch_e2e.gd
## Wynik: „DOTYK OK” albo lista błędów i kod wyjścia 1.

var fails: Array = []
var main: Node
var view: Node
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


## Zdarzenia dotyku przychodzą we współrzędnych okna; gra (rozciąganie canvas_items) widzi je przeliczone
## na współrzędne obrazu – test podaje punkty w współrzędnych obrazu, więc przeliczamy je na okno.
func win(pos: Vector2) -> Vector2:
	return root.get_final_transform() * pos


func touch(idx: int, pos: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = idx
	e.position = win(pos)
	e.pressed = pressed
	Input.parse_input_event(e)


func drag(idx: int, pos: Vector2, rel: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = idx
	e.position = win(pos)
	e.relative = root.get_final_transform().basis_xform(rel)
	Input.parse_input_event(e)


## Krótkie stuknięcie: dotknięcie i puszczenie w tej samej klatce (programowa grafika rysuje ~1 klatkę/s –
## czekanie klatkę zrobiłoby z tego przytrzymanie palca).
func tap(pos: Vector2) -> void:
	touch(0, pos, true)
	touch(0, pos, false)
	await frames(4)


## Klikalne elementy interfejsu pod punktem (zasłaniają mapę).
func controls_at(n: Node, p: Vector2) -> Array:
	var out: Array = []
	if n is Control and (n as Control).is_visible_in_tree() and (n as Control).mouse_filter != Control.MOUSE_FILTER_IGNORE and (n as Control).get_global_rect().has_point(p):
		out.append(String(n.get_path()).replace(String(ui.get_path()), "") + "[" + n.get_class() + "]")
	for c in n.get_children():
		out.append_array(controls_at(c, p))
	return out


## Punkt pustej mapy: bez interfejsu nad nim i bez obiektu do wybrania (szukamy od dołu ekranu).
func empty_spot() -> Vector2:
	var sz := root.get_visible_rect().size
	var y := sz.y - 60.0
	while y > 120.0:
		var x := 120.0
		while x < sz.x - 60.0:
			var p := Vector2(x, y)
			if controls_at(ui, p).is_empty() and view.pick_at(p).is_empty():
				return p
			x += 37.0
		y -= 41.0
	return sz / 2.0


func coop_screen_pos() -> Vector2:
	var cid: String = root.get_node("Game").sim.player().coops[0].id
	var p: Vector3 = view.world_pos_of(cid)
	# dolna część kurnika (world_pos to już 1,5 m nad ziemią; dach może zasłaniać dymek samouczka – jak w przeglądarce)
	return view.camera.unproject_position(p + Vector3(0, -0.6, 0))


func _run() -> void:
	Input.emulate_mouse_from_touch = false
	var g: Node = root.get_node("Game")
	g.new_game({"start": "kurnik", "seed": 7.0})
	g.set_speed(0.0)
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await frames(20)
	view = main.get_node("World")
	ui = main.get_node("UI/UIRoot")
	ui.windows.close()
	if ui.get("tutorial") != null and ui.tutorial.has_method("stop"):
		ui.tutorial.stop()
	await frames(4)
	print("Dotyk:")
	# 1) stuknięcie w kurnik → okno kurnika
	await tap(coop_screen_pos())
	check(ui.windows.is_open("coop"), "stuknięcie w kurnik otwiera okno kurnika")
	# 2) stuknięcie w pustą mapę → zamyka okno
	await tap(empty_spot())
	check(ui.windows.current.is_empty(), "stuknięcie w pustą mapę zamyka okno")
	# 3) przesunięcie jednym palcem rusza kamerą i NIE jest kliknięciem
	var t0: Vector3 = view.camera.target
	var a := empty_spot()
	touch(0, a, true)
	for i in 10:
		a += Vector2(-12, -6)
		drag(0, a, Vector2(-12, -6))
		await frames(1)
	touch(0, a, false)
	await frames(4)
	check(view.camera.target.distance_to(t0) > 0.5, "przesunięcie palcem przesuwa mapę")
	check(ui.windows.current.is_empty(), "przesunięcie nie otwiera okna")
	# 4) szczypanie i obrót dwoma palcami
	var d0: float = view.camera.distance
	var p0 := empty_spot() + Vector2(-60, 0)
	var p1 := p0 + Vector2(120, 0)
	touch(0, p0, true)
	touch(1, p1, true)
	for i in 12:
		p0 += Vector2(-8, 3)
		p1 += Vector2(8, -3)
		drag(0, p0, Vector2(-8, 3))
		drag(1, p1, Vector2(8, -3))
		await frames(1)
	touch(1, p1, false)
	touch(0, p0, false)
	await frames(4)
	check(absf(view.camera.distance - d0) > 0.5, "szczypanie zmienia przybliżenie")
	# 5) gest „urwany” (system zabrał palec – brak puszczenia drugiego palca), potem zwykłe stuknięcie
	touch(0, Vector2(500, 300), true)
	touch(1, Vector2(650, 320), true)
	await frames(1)
	touch(0, Vector2(500, 300), false) # palec 1 nigdy nie wraca
	await frames(4)
	ui.windows.close()
	await frames(2)
	await tap(coop_screen_pos())
	check(ui.windows.is_open("coop"), "po urwanym geście stuknięcie dalej otwiera okno")
	# 6) okno mieści się na ekranie (tablet w pionie)
	var fr: Variant = ui.windows.current.get("frame")
	if fr is Control:
		var r: Rect2 = (fr as Control).get_global_rect()
		var vp := Rect2(Vector2.ZERO, root.get_visible_rect().size)
		check(vp.grow(1.0).encloses(r), "okno w całości na ekranie (%s w %s)" % [r, vp.size])
	print("DOTYK OK" if fails.is_empty() else "DOTYK: %d błędów" % fails.size())
	await frames(1)
	quit(0 if fails.is_empty() else 1)
