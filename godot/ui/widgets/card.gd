extends Button
## Karta-przycisk (wybór trybu, startu, trudności, scenariusza): duża, z ikoną, nazwą i opisem.
## Treść w `box` (VBoxContainer) – dodawaj do niego napisy. Zaznaczenie: set_selected(true) (zielona ramka).
## Użycie: var c := Card.new(); c.add_line("🐔", "Title"); c.add_line("Kurnik", "Bold"); c.pressed.connect(...)

var box: VBoxContainer
var _pad := 10.0


func _init() -> void:
	text = ""
	focus_mode = Control.FOCUS_NONE
	theme_type_variation = "Card"
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	clip_contents = false
	box = VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 3)
	box.alignment = BoxContainer.ALIGNMENT_BEGIN
	add_child(box)
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.offset_left = _pad
	box.offset_top = _pad
	box.offset_right = -_pad
	box.offset_bottom = -_pad
	box.minimum_size_changed.connect(_fit)
	box.child_entered_tree.connect(func(n: Node) -> void:
		if n is Control:
			(n as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		_fit.call_deferred())
	button_down.connect(func() -> void:
		pivot_offset = size / 2.0
		scale = Vector2(0.98, 0.98))
	button_up.connect(func() -> void: scale = Vector2.ONE)


## Dodaje wiersz (napis wyśrodkowany, zawijany). variant jak w UIKit.label. Zwraca Label.
func add_line(text_value: String, variant: String = "", font_size: int = 0, center: bool = true) -> Label:
	var l := UIKit.para(text_value, variant)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if center:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if font_size > 0:
		l.add_theme_font_size_override("font_size", font_size)
	box.add_child(l)
	return l


func set_selected(on: bool) -> void:
	var v := "CardSelected" if on else "Card"
	if theme_type_variation != v:
		theme_type_variation = v


func _fit() -> void:
	var m := box.get_combined_minimum_size()
	var want := Vector2(minf(m.x, 120.0) + _pad * 2.0, m.y + _pad * 2.0)
	if custom_minimum_size != want:
		custom_minimum_size = want
