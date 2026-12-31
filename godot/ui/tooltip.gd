extends Control
## Dymek podpowiedzi nad światem (src/ui/feedback.js → Tooltip): treść BBCode (z world_tips.gd), pozycja przy kursorze,
## ta sama treść = nic się nie dzieje (bez migania), krótkie opóźnienie chowania. Nie łapie myszy.

var panel: PanelContainer
var label: RichTextLabel
var shown := false
var _text := ""
var _hide_at := 0
var _pos := Vector2.ZERO
var _follow := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel = PanelContainer.new()
	panel.theme_type_variation = "TipPanel"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.visible = false
	add_child(panel)
	label = RichTextLabel.new()
	label.bbcode_enabled = true
	label.fit_content = true
	label.scroll_active = false
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.custom_minimum_size.x = 240
	label.add_theme_font_size_override("normal_font_size", 13)
	label.add_theme_font_size_override("bold_font_size", 14)
	panel.add_child(label)


## Pokazuje dymek z treścią BBCode przy punkcie. follow = dymek jedzie za kursorem w KAŻDEJ klatce
## (treść odświeża się rzadziej, ale położenie nie może skakać).
func show_tip(text: String, at: Vector2, follow: bool = false) -> void:
	_hide_at = 0
	_follow = follow
	_pos = at
	if text != _text:
		_text = text
		label.text = text
		label.custom_minimum_size.x = minf(280.0, size.x - 40.0)
		panel.reset_size()
	if not shown:
		shown = true
		panel.visible = true
		panel.modulate.a = 0.0
		var tw := panel.create_tween()
		tw.tween_property(panel, "modulate:a", 1.0, 0.12)
	_place()


func hide_tip(immediate: bool = false) -> void:
	if not shown:
		return
	if immediate:
		_do_hide()
	elif _hide_at == 0:
		_hide_at = Time.get_ticks_msec() + 90


func _do_hide() -> void:
	shown = false
	_text = ""
	_hide_at = 0
	panel.visible = false


func _place() -> void:
	var s := panel.get_combined_minimum_size()
	panel.size = s
	var x := _pos.x + 18.0
	var y := _pos.y + 20.0
	x = minf(x, size.x - s.x - 8.0) # przy prawym brzegu dymek się zatrzymuje, zamiast przeskakiwać na drugą stronę
	if y + s.y > size.y - 8.0:
		y = _pos.y - s.y - 14.0
	panel.position = Vector2(maxf(8.0, roundf(x)), maxf(8.0, roundf(y)))


func _process(_dt: float) -> void:
	if _hide_at > 0 and Time.get_ticks_msec() >= _hide_at:
		_do_hide()
	elif shown:
		if _follow:
			_pos = get_viewport().get_mouse_position()
		_place()
