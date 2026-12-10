extends Control
## Etap 5.1: ikony uwagi nad budynkami gracza (src/ui/attention.js) – „❗” z ikonką powodu (brak paszy, pełne gniazdo,
## brudno, brak wody, czas doić, pełna zagroda). Stuknięcie = od razu właściwa akcja (to samo polecenie co w oknie budynku);
## gdy jednym stuknięciem nie da się tego załatwić, otwiera się okno budynku.
## Filtr mapy („Co wymaga uwagi”) przyciemnia świat (osobna zasłona POD paskiem HUD), żeby ikony były dobrze widoczne.
## To KLIKALNA warstwa (tylko same ikony łapią dotyk).

var ui: Node
var items: Array = []
var bubbles := {} # placeId → Button
var filter := false
var dim: ColorRect
var _timer := 0.0
var _t := 0.0


func _ready() -> void:
	ui = get_parent()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim = ColorRect.new()
	dim.name = "AttentionDim"
	dim.color = Color(0.16, 0.12, 0.10, 0.0)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.visible = false
	var add := func() -> void:
		ui.add_child(dim)
		ui.move_child(dim, 0)
	add.call_deferred()


func reset() -> void:
	items = []
	for id in bubbles:
		(bubbles[id] as Node).queue_free()
	bubbles.clear()
	_timer = 0.0


## Lista uwag pogrupowana po miejscach: [{placeId, list}].
func groups() -> Array:
	var order: Array = []
	var map := {}
	for a in items:
		if not map.has(a.placeId):
			map[a.placeId] = []
			order.append(a.placeId)
		map[a.placeId].append(a)
	var out: Array = []
	for id in order:
		out.append({"placeId": id, "list": map[id]})
	return out


func count() -> int:
	return groups().size()


func set_filter(on: bool) -> void:
	filter = on
	dim.visible = true
	var tw := dim.create_tween()
	tw.tween_property(dim, "color:a", 0.38 if on else 0.0, 0.3)
	if not on:
		tw.tween_callback(func() -> void: dim.visible = false)


func _hidden() -> bool:
	if Game.sim == null or ui.view == null:
		return true
	return ui.windows.blocking or ui.build_mode


func _process(dt: float) -> void:
	_t += dt
	_timer -= dt
	var hidden := _hidden()
	visible = not hidden
	if hidden:
		return
	if _timer <= 0.0:
		_timer = 0.5
		_refresh_list()
	var bob := sin(_t * TAU / 1.6) * 2.0 - 2.0
	for id in bubbles:
		var b: Button = bubbles[id]
		var p: Variant = ui.screen_pos(id)
		if not (p is Dictionary) or not p.visible:
			b.visible = false
			continue
		b.visible = true
		b.size = b.get_combined_minimum_size()
		# z boku dachu: ikona nie może zasłaniać budynku ani dymków nad nim (stuknięcie w kurnik ma otwierać kurnik)
		var pos: Vector2 = p.pos + Vector2(78, -34 + bob) - b.size / 2.0
		b.position = pos.round()


func _refresh_list() -> void:
	items = Automation.attention_list(Game.sim.state, Game.data, Game.sim.player())
	var gs := groups()
	var ids := {}
	for g in gs:
		ids[g.placeId] = true
	for id in bubbles.keys():
		if not ids.has(id):
			(bubbles[id] as Node).queue_free()
			bubbles.erase(id)
	for g in gs:
		var id: String = g.placeId
		var b: Button = bubbles.get(id)
		if b == null:
			b = _make_bubble(id)
			bubbles[id] = b
			add_child(b)
		var icons := ""
		var texts: Array = []
		var any_action := false
		for a in g.list:
			icons += str(a.icon)
			texts.append(a.text)
			any_action = any_action or a.get("action") != null
		UIKit.set_text(b, "❗" + icons)
		b.tooltip_text = "%s – stuknij, żeby %s" % [", ".join(texts), "od razu załatwić" if any_action else "otworzyć"]
		b.add_theme_font_size_override("font_size", 16 if ui.touch or filter else 14)
		b.custom_minimum_size = Vector2(44, 40) if ui.touch else Vector2.ZERO


func _make_bubble(id: String) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var sb: StyleBox = get_theme_stylebox("panel", "AttnBubble")
	var hov: StyleBox = sb.duplicate()
	if hov is StyleBoxFlat:
		(hov as StyleBoxFlat).bg_color = Color("#ffe6c2")
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", hov)
	b.add_theme_stylebox_override("pressed", hov)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_color_override("font_color", Color("#a8452f"))
	b.add_theme_color_override("font_hover_color", Color("#a8452f"))
	b.add_theme_color_override("font_pressed_color", Color("#a8452f"))
	b.add_theme_font_override("font", UITheme.font("extrabold"))
	b.pressed.connect(func() -> void: act(id))
	return b


## Stuknięcie w ikonę: wszystkie akcje z listy (np. zbierz jajka), a gdy żadnej – okno miejsca.
func act(place_id: String) -> void:
	var done := 0
	for a in items:
		if a.placeId != place_id or a.get("action") == null:
			continue
		var cmd: Dictionary = (a.action as Dictionary).duplicate()
		cmd.erase("farmId")
		if ui.dispatch(cmd).get("ok", false):
			done += 1
	_timer = 0.0
	if done > 0:
		return
	var p: Dictionary = Game.sim.player()
	var is_coop := false
	for c in p.coops:
		if c.id == place_id:
			is_coop = true
	ui.on_world_click({"type": "coop" if is_coop else "building", "id": place_id, "farmId": p.id})
