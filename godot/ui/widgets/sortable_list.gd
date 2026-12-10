extends VBoxContainer
## Lista z przeciąganiem (sortable.js): każdy wiersz ma uchwyt ☰ (mysz i palec) oraz strzałki ↑ ↓.
## Przeciąganie przestawia wiersze na żywo; po puszczeniu – sygnał moved(from, to) (okno samo zapisuje nową kolejność).
## add_item(control) – dodaje wiersz (control = treść wiersza, np. HBox z nazwą zadania).

signal moved(from: int, to: int)

var _drag: Dictionary = {}


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 3)


func add_item(content: Control) -> PanelContainer:
	var wrap := PanelContainer.new()
	wrap.theme_type_variation = "Inset"
	wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", 6)
	wrap.add_child(r)
	var handle := Label.new()
	handle.text = "☰"
	handle.theme_type_variation = "Bold"
	handle.tooltip_text = "Przeciągnij, aby zmienić kolejność"
	handle.mouse_filter = Control.MOUSE_FILTER_STOP
	handle.mouse_default_cursor_shape = Control.CURSOR_DRAG
	handle.custom_minimum_size = Vector2(28, 28)
	handle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	handle.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	handle.gui_input.connect(_on_handle_input.bind(wrap))
	r.add_child(handle)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.add_child(content)
	var up := UIKit.button("↑", func() -> void: _step(wrap, -1), "tiny", "Wyżej (ważniejsze)")
	var down := UIKit.button("↓", func() -> void: _step(wrap, 1), "tiny", "Niżej")
	r.add_child(up)
	r.add_child(down)
	add_child(wrap)
	return wrap


func clear_items() -> void:
	UIKit.clear(self)


func _step(wrap: Control, d: int) -> void:
	var from := wrap.get_index()
	var to := clampi(from + d, 0, get_child_count() - 1)
	if to != from:
		move_child(wrap, to)
		moved.emit(from, to)


func _index_at(y_global: float) -> int:
	var n := get_child_count()
	for i in n:
		var c: Control = get_child(i)
		var r := c.get_global_rect()
		if y_global < r.position.y + r.size.y / 2.0:
			return i
	return n - 1


func _on_handle_input(event: InputEvent, wrap: Control) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var mb := event as InputEventMouseButton
		if mb.pressed:
			_drag = {"item": wrap, "from": wrap.get_index()}
			wrap.modulate = Color(1, 1, 1, 0.75)
			wrap.self_modulate = Color(1.0, 0.95, 0.8)
		elif not _drag.is_empty():
			var from: int = _drag.from
			var to := wrap.get_index()
			wrap.modulate = Color.WHITE
			wrap.self_modulate = Color.WHITE
			_drag = {}
			if to != from:
				moved.emit(from, to)
		accept_event()
	elif event is InputEventMouseMotion and not _drag.is_empty():
		var gy := (event as InputEventMouseMotion).global_position.y
		var to := _index_at(gy)
		if to != wrap.get_index():
			move_child(wrap, to)
		accept_event()
