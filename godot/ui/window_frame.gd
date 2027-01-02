extends Control
## Ramka okna („drewniana tablica”): nagłówek z tytułem i ×, papierowa treść (przewijana), uchwyty zmiany rozmiaru
## (prawa krawędź, dolna, róg ◢ – dwuklik w róg = rozmiar domyślny). Położeniem i rozmiarem rządzi UIWindows.

signal close_requested
signal drag_moved(delta: Vector2)
signal drag_ended
signal resize_moved(edge: String, delta: Vector2)
signal resize_ended(edge: String)
signal resize_reset

const ObjectTools := preload("res://ui/object_tools.gd")

var panel: UIPanel
var modal := false
var box: PanelContainer
var header: HBoxContainer
var title_label: Label
var close_btn: Button
var help_btn: Button
var paper: PanelContainer
var scroll: ScrollContainer
var body: VBoxContainer
var handles := {}
## Pasek „📍 Przestaw / 🗑️ Usuń” (tylko okna postawionych rzeczy – UIPanel.object_id).
var tools: HBoxContainer
var _drag_from := Vector2.ZERO
var _dragging := false
var _resizing := ""
var _resize_from := Vector2.ZERO


func setup(p: UIPanel, is_modal: bool) -> void:
	panel = p
	modal = is_modal
	name = "Window_" + p.panel_name
	mouse_filter = Control.MOUSE_FILTER_STOP
	box = PanelContainer.new()
	box.theme_type_variation = "WindowFrame"
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(box)
	var planks := _Planks.new()
	planks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(planks)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	box.add_child(v)
	header = HBoxContainer.new()
	header.mouse_filter = Control.MOUSE_FILTER_STOP
	header.mouse_default_cursor_shape = Control.CURSOR_MOVE if not modal else Control.CURSOR_ARROW
	header.gui_input.connect(_on_header_input)
	v.add_child(header)
	var pad := Control.new()
	pad.custom_minimum_size.x = 14
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(pad)
	title_label = Label.new()
	title_label.theme_type_variation = "Title"
	title_label.text = p.title()
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(title_label)
	help_btn = Button.new() # „?” – wyjaśnienie w 2–3 zdaniach (ui/help_texts.gd)
	help_btn.text = "?"
	help_btn.theme_type_variation = "WinClose"
	help_btn.focus_mode = Control.FOCUS_NONE
	help_btn.mouse_default_cursor_shape = Control.CURSOR_HELP
	help_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	help_btn.set_meta("help", true)
	help_btn.pressed.connect(func() -> void:
		if p.ui != null and p.ui.has_method("show_tip_of"):
			p.ui.show_tip_of(help_btn))
	header.add_child(help_btn)
	_update_help()
	close_btn = Button.new()
	close_btn.text = "×"
	close_btn.theme_type_variation = "WinClose"
	close_btn.tooltip_text = "Zamknij (Esc)"
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	close_btn.pressed.connect(func() -> void: close_requested.emit())
	close_btn.visible = not modal
	help_btn.custom_minimum_size = Vector2.ONE * (44.0 if p.ui != null and p.ui.get("touch") else 32.0)
	close_btn.custom_minimum_size = Vector2.ONE * (44.0 if p.ui != null and p.ui.get("touch") else 32.0) # okrągły, łatwo trafić
	close_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(close_btn)
	var pad2 := Control.new()
	pad2.custom_minimum_size.x = 8
	pad2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(pad2)
	paper = PanelContainer.new()
	paper.theme_type_variation = "Paper"
	paper.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(paper)
	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# RESERVE, nie AUTO: miejsce na pasek jest zawsze. Przy AUTO pasek raz był, raz nie (inna szerokość → inne zawijanie tekstu →
	# inna wysokość → pasek znika…) i układ okna liczył się bez końca – gra się zawieszała przy zmianie rozmiaru.
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	paper.add_child(scroll)
	_make_body()
	tools = HBoxContainer.new()
	tools.alignment = BoxContainer.ALIGNMENT_CENTER
	tools.add_theme_constant_override("separation", 8)
	tools.visible = false
	for b in ObjectTools.buttons(panel.ui, panel.object_id):
		tools.add_child(b)
	v.add_child(tools)
	if not modal:
		for edge in ["r", "b", "rb"]:
			var h := _Handle.new()
			h.edge = edge
			h.tooltip_text = "Przeciągnij, aby zmienić rozmiar (dwuklik w róg – rozmiar domyślny)"
			h.gui_input.connect(_on_handle_input.bind(edge))
			add_child(h)
			handles[edge] = h
	resized.connect(_place_handles)


func _update_help() -> void:
	help_btn.tooltip_text = UIKit.HelpTexts.of(panel.help_key())
	help_btn.visible = help_btn.tooltip_text != ""


func _make_body() -> void:
	body = VBoxContainer.new()
	body.name = "Body"
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 4)
	scroll.add_child(body)
	panel.body = body
	panel.frame = self


## Przebudowa treści okna (UIPanel.rebuild) – z zachowaniem przewinięcia.
func rebuild() -> void:
	var sv := scroll.scroll_vertical
	var old := body
	scroll.remove_child(old)
	old.queue_free()
	_make_body()
	panel._jobs.clear()
	panel._sigs.clear() # nowe kontenery są puste – wszystko trzeba wypełnić od nowa
	panel.build(body)
	title_label.text = panel.title()
	_update_help()
	panel.refresh()
	await get_tree().process_frame
	if is_instance_valid(scroll):
		scroll.scroll_vertical = sv


## Wysokość „ramki” bez treści (nagłówek, marginesy).
func chrome_height() -> float:
	var hb: StyleBox = box.get_theme_stylebox("panel")
	var pb: StyleBox = paper.get_theme_stylebox("panel")
	var sep := float(box.get_child(1).get_theme_constant("separation"))
	var h := hb.get_minimum_size().y + pb.get_minimum_size().y + header.get_combined_minimum_size().y + sep + 2.0
	return h + tools.get_combined_minimum_size().y + sep if tools.visible else h


## Najmniejsza szerokość, przy której treść się mieści (węziej gracz okna nie zwęzi – napisy nie są ucinane).
func content_width() -> float:
	var hb: StyleBox = box.get_theme_stylebox("panel")
	return maxf(paper.get_combined_minimum_size().x, tools.get_combined_minimum_size().x if tools.visible else 0.0) + hb.get_minimum_size().x


## Pasek narzędzi widać, gdy okno dotyczy istniejącej rzeczy gracza (UIWindows.refresh).
func refresh_tools() -> void:
	var on := ObjectTools.find(panel.object_id()) != null
	if tools.visible != on:
		tools.visible = on


func desired_height() -> float:
	return chrome_height() + body.get_combined_minimum_size().y


func _place_handles() -> void:
	var t := 10.0
	if handles.has("r"):
		(handles.r as Control).position = Vector2(size.x - t + 2, 24)
		(handles.r as Control).size = Vector2(t + 2, maxf(0.0, size.y - 48))
	if handles.has("b"):
		(handles.b as Control).position = Vector2(24, size.y - t + 2)
		(handles.b as Control).size = Vector2(maxf(0.0, size.x - 48), t + 2)
	if handles.has("rb"):
		(handles.rb as Control).position = size - Vector2(22, 22)
		(handles.rb as Control).size = Vector2(24, 24)


func _on_header_input(event: InputEvent) -> void:
	if modal:
		return
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var mb := event as InputEventMouseButton
		_dragging = mb.pressed
		_drag_from = mb.global_position
		if not mb.pressed:
			drag_ended.emit()
		accept_event()
	elif event is InputEventMouseMotion and _dragging:
		if not ((event as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT):
			_dragging = false # puszczenie przycisku zginęło (poza oknem przeglądarki)
			drag_ended.emit()
			return
		var mm := event as InputEventMouseMotion
		drag_moved.emit(mm.global_position - _drag_from)
		_drag_from = mm.global_position
		accept_event()


func _on_handle_input(event: InputEvent, edge: String) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var mb := event as InputEventMouseButton
		if mb.double_click and edge == "rb":
			resize_reset.emit()
		elif mb.pressed:
			_resizing = edge
			_resize_from = mb.global_position
		else:
			if _resizing != "":
				resize_ended.emit(edge)
			_resizing = ""
		accept_event()
	elif event is InputEventMouseMotion and _resizing == edge:
		if not ((event as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT):
			_resizing = ""
			resize_ended.emit(edge)
			return
		var mm := event as InputEventMouseMotion
		resize_moved.emit(edge, mm.global_position - _resize_from)
		_resize_from = mm.global_position
		accept_event()


## Deski i gwoździe na ramce (repeating-linear-gradient + .window-nails z CSS).
class _Planks extends Control:
	func _draw() -> void:
		var y := 30.0
		while y < size.y:
			draw_line(Vector2(-8, y), Vector2(size.x + 8, y), Color(0.27, 0.16, 0.08, 0.16), 2.0)
			y += 36.0
		for x in [2.0, size.x - 2.0]:
			var c := Vector2(x, 4)
			draw_circle(c + Vector2(0, 1), 5.5, Color(0, 0, 0, 0.3))
			draw_circle(c, 5.0, Color("#8a8070"))
			draw_circle(c - Vector2(1.2, 1.2), 3.2, Color("#e8e0d0"))


## Uchwyt zmiany rozmiaru (w rogu rysuje ◢).
class _Handle extends Control:
	var edge := "r"

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = {"r": Control.CURSOR_HSIZE, "b": Control.CURSOR_VSIZE, "rb": Control.CURSOR_FDIAGSIZE}[edge]

	func _draw() -> void:
		if edge != "rb":
			return
		var c := Color(1, 0.96, 0.89, 0.55)
		for i in 3:
			var o := 6.0 + i * 5.0
			draw_line(Vector2(size.x - 4, size.y - o), Vector2(size.x - o, size.y - 4), c, 2.0, true)
