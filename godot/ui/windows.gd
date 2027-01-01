class_name UIWindows
extends Control
## Menedżer okien (odpowiednik WindowManager z src/ui/windows.js, etap 4.2 / 5.1):
## - naraz JEDNO okno (`current`); inne czekają w JEDNEJ kolejce (`enqueue(factory, is_valid)`) i otwierają się po kolei,
## - okno zawsze w całości na ekranie (fit po otwarciu, przeciągnięciu, zmianie rozmiaru i co 0,25 s), × zawsze widoczny,
##   przewija się tylko treść,
## - zamykanie: ×, Esc (UIRoot), stuknięcie w puste miejsce mapy (UIRoot ← view.ground_clicked),
## - położenie i rozmiar pamiętane osobno dla każdego rodzaju okna (user://ui.json → "windows"),
## - okno nie odświeża się, gdy palec/mysz jest na nim wciśnięta (`pressed`) – przycisk pod palcem nie znika.

const UISettings := preload("res://ui/settings.gd")
const WindowFrame := preload("res://ui/window_frame.gd")

const MARGIN := 6.0
const MIN_W := 300.0
const MIN_H := 180.0

## Bieżące okno: {"panel": UIPanel, "frame": WindowFrame, "key": String, "pos": Vector2, "w": float, "h": float (0 = auto)}
var current: Dictionary = {}
## Kolejka: [{"factory": Callable → UIPanel, "is_valid": Callable → bool}]
var queue: Array = []
## Czy wolno teraz pokazać okno z kolejki (np. nie w trybie budowy) – ustawia UIRoot.
var can_show_queued: Callable = func() -> bool: return true
## Po zamknięciu okna przez gracza (nie przy podmianie) – UIRoot pokazuje następne z kolejki.
var on_any_close: Callable = Callable()
## Górna krawędź obszaru okien (pod paskiem HUD) – ustawia UIRoot.
var top_inset := 70.0

var _layout: Dictionary = {}
var _pressed_at := 0
var _released_at := 0
var _backdrop: ColorRect
var _timer := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l: Variant = UISettings.get_value("windows", {})
	_layout = (l as Dictionary).duplicate(true) if l is Dictionary else {}
	_backdrop = ColorRect.new()
	_backdrop.name = "Backdrop"
	_backdrop.color = Color(0.235, 0.157, 0.098, 0.0)
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_backdrop)
	get_viewport().size_changed.connect(func() -> void: fit())


## Blokada wejścia – tylko okno modalne blokuje resztę gry.
var blocking: bool:
	get:
		return not current.is_empty() and current.panel.modal()


## Okno do kolejki: otworzy się, gdy nic innego nie będzie otwarte. is_valid() – czy wciąż aktualne.
func enqueue(factory: Callable, is_valid: Callable = Callable()) -> void:
	queue.append({"factory": factory, "is_valid": is_valid})
	show_next()


## Otwiera następne okno z kolejki (jeśli można). true = coś otwarto.
func show_next() -> bool:
	if not current.is_empty() or not can_show_queued.call():
		return false
	while not queue.is_empty():
		var item: Dictionary = queue.pop_front()
		var valid: Callable = item.is_valid
		if valid.is_valid() and not valid.call():
			continue
		var p: Variant = (item.factory as Callable).call()
		if p is UIPanel:
			open(p)
			return true
	return false


## Otwiera okno (zamyka bieżące). Panel musi mieć ustawione ui/args/panel_name (robi to UIRoot.make_panel).
func open(panel: UIPanel) -> void:
	close(true)
	var frame: Control = WindowFrame.new()
	frame.call("setup", panel, panel.modal())
	frame.add_child(panel) # węzeł panelu żyje razem z oknem (timery, sygnały)
	var key := panel.layout_key()
	var saved: Dictionary = _layout.get(key, {}) if not panel.modal() else {}
	var entry := {"panel": panel, "frame": frame, "key": key, "pos": Vector2(-1, -1), "w": 0.0, "h": 0.0}
	if saved.has("x") and saved.has("y"):
		entry.pos = Vector2(float(saved.x), float(saved.y))
	if saved.has("w"):
		entry.w = float(saved.w)
	if saved.has("h"):
		entry.h = float(saved.h)
	current = entry
	frame.connect("close_requested", func() -> void: close())
	frame.connect("drag_moved", func(d: Vector2) -> void: _on_drag(entry, d))
	frame.connect("drag_ended", func() -> void: _remember(entry))
	frame.connect("resize_moved", func(edge: String, d: Vector2) -> void: _on_resize(entry, edge, d))
	frame.connect("resize_ended", func(_edge: String) -> void: _remember(entry, true))
	frame.connect("resize_reset", func() -> void: _reset_size(entry))
	add_child(frame)
	panel.build(panel.body)
	panel.refresh() # treść od razu (bez tego okno było puste do najbliższego odświeżenia)
	if current.is_empty() or not is_same(current.frame, frame):
		return # okno samo się zamknęło
	frame.call("refresh_tools")
	(frame.get("title_label") as Label).text = panel.title()
	# zasłona tylko pod oknem modalnym (zwykłe okno nie zasłania mapy – stuknięcie w mapę je zamyka)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP if panel.modal() else Control.MOUSE_FILTER_IGNORE
	var tw0 := _backdrop.create_tween()
	tw0.tween_property(_backdrop, "color:a", 0.28 if panel.modal() else 0.0, 0.2)
	move_child(_backdrop, get_child_count() - 2)
	fit(entry, true)
	# wejście: lekkie powiększenie ze sprężystym końcem (cubic-bezier(.3,1.6,.5,1) z CSS)
	frame.pivot_offset = Vector2(frame.size.x / 2.0, 20.0)
	frame.scale = Vector2(0.92, 0.92)
	frame.modulate.a = 0.0
	var tw := frame.create_tween().set_parallel(true)
	tw.tween_property(frame, "scale", Vector2.ONE, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(frame, "modulate:a", 1.0, 0.15)
	panel.on_open()
	# treść (np. zawijane napisy) zna swój rozmiar dopiero po klatce – dopasuj jeszcze raz
	await get_tree().process_frame
	if not current.is_empty() and is_same(current.frame, frame):
		fit(entry, true)


## Zamyka bieżące okno. replacing = podmiana na inne (nie pokazujemy wtedy kolejki).
func close(replacing: bool = false) -> void:
	if current.is_empty():
		return
	var entry := current
	current = {}
	var frame: Control = entry.frame
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.set_meta("closing_at", Time.get_ticks_msec())
	_disable_input(frame)
	var tw := frame.create_tween().set_parallel(true)
	tw.tween_property(frame, "modulate:a", 0.0, 0.14)
	tw.tween_property(frame, "scale", Vector2(0.96, 0.96), 0.14)
	tw.chain().tween_callback(frame.queue_free)
	if not replacing:
		var tw0 := _backdrop.create_tween()
		tw0.tween_property(_backdrop, "color:a", 0.0, 0.18)
		_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(entry.panel as UIPanel)._jobs.clear()
	(entry.panel as UIPanel).on_close()
	if not replacing and on_any_close.is_valid():
		on_any_close.call()


func _disable_input(n: Node) -> void:
	if n is Control:
		(n as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c in n.get_children():
		_disable_input(c)


## Czy otwarte jest okno danego rodzaju ("menu", "coop:coop1") albo nazwy ("coop").
func is_open(kind_or_name: String) -> bool:
	if current.is_empty():
		return false
	var p: UIPanel = current.panel
	return p.kind() == kind_or_name or p.panel_name == kind_or_name


func current_panel() -> UIPanel:
	return null if current.is_empty() else current.panel


## Czy palec/mysz jest teraz na oknie (albo właśnie z niego zszedł) – wtedy okno się nie przebudowuje.
var pressed: bool:
	get:
		var now := Time.get_ticks_msec()
		return (_pressed_at > 0 and now - _pressed_at < 3000) or (_released_at > 0 and now - _released_at < 400)


func _input(event: InputEvent) -> void:
	var is_press := false
	var is_release := false
	var pos := Vector2.ZERO
	if event is InputEventMouseButton:
		is_press = event.pressed
		is_release = not event.pressed
		pos = event.position
	elif event is InputEventScreenTouch:
		is_press = event.pressed
		is_release = not event.pressed
		pos = event.position
	else:
		return
	if is_press and not current.is_empty() and (current.frame as Control).get_global_rect().has_point(pos):
		_pressed_at = Time.get_ticks_msec()
		_released_at = 0
	elif is_release and _pressed_at > 0:
		_released_at = Time.get_ticks_msec()
		_pressed_at = 0


## Odświeżenie bieżącego okna (pomijane, gdy palec jest na oknie).
func refresh(force: bool = false) -> void:
	if current.is_empty() or (pressed and not force):
		return
	(current.panel as UIPanel).refresh()
	if current.is_empty(): # okno samo się zamknęło (np. zniknęło to, co pokazywało)
		return
	current.frame.call("refresh_tools")
	var t: Label = current.frame.get("title_label")
	var tt := (current.panel as UIPanel).title()
	if t.text != tt:
		t.text = tt


## Co klatkę (UIRoot): co 0,25 s sprzątanie, odświeżenie i dopasowanie do ekranu.
func tick(dt: float) -> void:
	_timer -= dt
	if _timer > 0.0:
		return
	_timer = 0.25
	sweep()
	refresh()


## Sprzątanie: usuwa osierocone okna (zamykane zbyt długo albo nie-bieżące) i dopasowuje bieżące do ekranu.
func sweep() -> void:
	var now := Time.get_ticks_msec()
	for c in get_children():
		if c == _backdrop or (not current.is_empty() and c == current.frame):
			continue
		var at: int = c.get_meta("closing_at", 0)
		if at == 0 or now - at > 1000:
			c.queue_free()
	fit()


# ---------- położenie i rozmiar ----------

func _area() -> Vector2:
	return get_viewport_rect().size


## Domyślna szerokość okna (szerokie: ~88% dużego ekranu).
func default_width(panel: UIPanel) -> float:
	var vw := _area().x
	if panel.wide():
		return minf(1120.0, vw * 0.88) if vw >= 1100.0 else minf(940.0, vw - 24.0)
	return panel.width()


## Wpycha okno w granice ekranu (po przeciągnięciu, obrocie tabletu, zmianie skali, urośnięciu treści).
func fit(entry: Dictionary = {}, _first: bool = false) -> void:
	if entry.is_empty():
		entry = current
	if entry.is_empty() or not is_instance_valid(entry.frame):
		return
	var frame: Control = entry.frame
	var vp := _area()
	var panel: UIPanel = entry.panel
	var max_w := maxf(200.0, vp.x - 2.0 * MARGIN)
	var w := float(entry.w) if float(entry.w) > 0.0 else default_width(panel)
	w = clampf(w, minf(maxf(MIN_W, frame.call("content_width")), max_w), max_w)
	var top := top_inset + 8.0
	if vp.y - top - MARGIN < 320.0:
		top = MARGIN
	var desired: float = frame.call("desired_height")
	var h := float(entry.h) if float(entry.h) > 0.0 else desired
	var max_h := vp.y - 2.0 * MARGIN
	if float(entry.h) <= 0.0:
		max_h = vp.y - top - MARGIN
	h = clampf(h, minf(MIN_H, max_h), max_h)
	var pos: Vector2 = entry.pos
	if pos.x < -0.5 and pos.y < -0.5:
		pos = Vector2((vp.x - w) / 2.0, top)
	pos.x = clampf(pos.x, MARGIN, maxf(MARGIN, vp.x - MARGIN - w))
	pos.y = clampf(pos.y, MARGIN, maxf(MARGIN, vp.y - MARGIN - h))
	if entry.pos.x >= -0.5:
		entry.pos = pos
	frame.position = pos.round()
	frame.size = Vector2(w, h).round()
	frame.pivot_offset = Vector2(frame.size.x / 2.0, 20.0)


func _on_drag(entry: Dictionary, d: Vector2) -> void:
	var frame: Control = entry.frame
	entry.pos = frame.position + d
	fit(entry)


func _on_resize(entry: Dictionary, edge: String, d: Vector2) -> void:
	var frame: Control = entry.frame
	if entry.pos.x < -0.5:
		entry.pos = frame.position
	if edge.contains("r"):
		entry.w = maxf(MIN_W, frame.size.x + d.x)
	if edge.contains("b"):
		entry.h = maxf(MIN_H, frame.size.y + d.y)
	fit(entry)


func _reset_size(entry: Dictionary) -> void:
	entry.w = 0.0
	entry.h = 0.0
	entry.pos = Vector2(-1, -1)
	var l: Dictionary = _layout.get(entry.key, {})
	l.erase("w")
	l.erase("h")
	l.erase("x")
	l.erase("y")
	_layout[entry.key] = l
	_save_layout()
	fit(entry)


func _remember(entry: Dictionary, size_too: bool = false) -> void:
	if (entry.panel as UIPanel).modal():
		return
	var frame: Control = entry.frame
	entry.pos = frame.position
	var l: Dictionary = _layout.get(entry.key, {})
	l["x"] = roundf(frame.position.x)
	l["y"] = roundf(frame.position.y)
	if size_too:
		if float(entry.w) > 0.0:
			l["w"] = roundf(frame.size.x)
		if float(entry.h) > 0.0:
			l["h"] = roundf(frame.size.y)
	_layout[entry.key] = l
	_save_layout()


func _save_layout() -> void:
	UISettings.set_value("windows", _layout)


## Menu → „Przywróć układ okien”.
func reset_layout() -> void:
	_layout = {}
	_save_layout()
	if not current.is_empty():
		current.pos = Vector2(-1, -1)
		current.w = 0.0
		current.h = 0.0
		fit()
